class_name DownhillCloudBaker
extends RefCounted
## Bakes a DownhillCloudData: scatters cloud blobs from a seed, splats them into a
## base density volume, builds a periodic signed distance field with a
## separable exact Euclidean distance transform, and generates tileable detail
## noise.
##
## Runs as a coroutine: pass a SceneTree and a frame budget so it yields every
## few milliseconds (needed on single-threaded web exports, where a long loop
## would freeze the page). Pass no tree to run in one go (offline baking).

signal progress_changed(strStage: String, fltProgress: float)

const fltBig := 1.0e20

var nodTree: SceneTree
## Milliseconds of work per frame before yielding (0 = never yield).
var intFrameBudgetMsec: int = 12
var strStage: String = ""
var fltProgress: float = 0.0

var _intLastYieldMsec: int = 0
var _intLastLogMsec: int = 0


func _init(nodSceneTree: SceneTree = null, intBudgetMsec: int = 12) -> void:
	nodTree = nodSceneTree
	intFrameBudgetMsec = intBudgetMsec


## Fills resData in place. Await it: `await resBaker.bake(resData)`.
func bake(resData: DownhillCloudData) -> void:
	var intStartMsec := Time.get_ticks_msec()
	_intLastYieldMsec = intStartMsec
	var intCount := resData.intSizeX * resData.intSizeY * resData.intSizeZ
	print("[DownhillClouds] Bake start: seed %d, volume %dx%dx%d (%d voxels), tile %.0f m" % [resData.intSeed, resData.intSizeX, resData.intSizeY, resData.intSizeZ, intCount, resData.fltTileSize])

	var fltFieldArray := PackedFloat32Array()
	fltFieldArray.resize(intCount)
	fltFieldArray.fill(0.0)

	var vc3CloudArray := await _scatter_and_splat(resData, fltFieldArray)
	await _build_centre_map(resData, vc3CloudArray)
	await _add_deck(resData, fltFieldArray)
	await _build_sdf(resData, fltFieldArray)
	await _build_detail_noise(resData)

	resData.resShapeTexture = null
	resData.resDetailLowTexture = null
	resData.resDetailHighTexture = null
	_set_progress("Done", 1.0, true)
	print("[DownhillClouds] Bake finished in %.1f s" % ((Time.get_ticks_msec() - intStartMsec) / 1000.0))


# ---------------------------------------------------------------------------
# Stage 1: cloud blobs
# ---------------------------------------------------------------------------

## Returns each cloud's middle and reach as Vector3(x, z, reach), for the centre map.
func _scatter_and_splat(resData: DownhillCloudData, fltFieldArray: PackedFloat32Array) -> Array[Vector3]:
	_set_progress("Scattering cloud points", 0.0, true)
	var resRng := RandomNumberGenerator.new()
	resRng.seed = resData.intSeed

	# Seamless coverage map decides where clouds may grow (period ~8 km).
	var resNoise := FastNoiseLite.new()
	resNoise.seed = resData.intSeed
	resNoise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	resNoise.frequency = 0.02
	resNoise.fractal_octaves = 3
	var imgCoverage := resNoise.get_seamless_image(128, 128)

	# Each sphere: Vector4(x, y, z, radius) plus its flat base height.
	var vc4SphereArray: Array[Vector4] = []
	var fltBaseArray: PackedFloat32Array = PackedFloat32Array()

	var intClusterCount := roundi(lerpf(25.0, 150.0, resData.fltCoverage))
	var intSmallCount := roundi(lerpf(60.0, 320.0, resData.fltCoverage))
	var intTowerCount := 0
	var intSkipped := 0
	var vc3CloudArray: Array[Vector3] = []
	for intCluster in intClusterCount + intSmallCount:
		var bolSmall := intCluster >= intClusterCount
		# Build the cloud around (0, 0) first, so its reach is known before it is placed.
		var vc4LocalArray: Array[Vector4] = []
		var fltBaseY := _pick_layer(resData, resRng) + resRng.randf() * resData.fltCumulusBaseVariation
		if bolSmall:
			var fltSmallRadius := resRng.randf_range(220.0, 520.0)
			for intLump in resRng.randi_range(1, 3):
				var vc2Offset := Vector2(resRng.randf_range(-1.0, 1.0), resRng.randf_range(-1.0, 1.0)) * fltSmallRadius * 0.7
				var fltR := fltSmallRadius * resRng.randf_range(0.6, 1.0)
				vc4LocalArray.append(Vector4(vc2Offset.x, fltBaseY + fltR * 0.45, vc2Offset.y, fltR))
		else:
			var fltRadius := resRng.randf_range(500.0, 1400.0)
			# Main body, then lumps around and on top (cauliflower).
			vc4LocalArray.append(Vector4(0.0, fltBaseY + fltRadius * 0.5, 0.0, fltRadius))
			for intLump in resRng.randi_range(6, 12):
				var fltAngle := resRng.randf() * TAU
				var fltDist := fltRadius * resRng.randf_range(0.3, 0.95)
				var fltR := fltRadius * resRng.randf_range(0.35, 0.7)
				# Lumps near the middle sit higher: a domed, cauliflower top.
				var fltLift := (1.0 - fltDist / fltRadius) * fltRadius * resRng.randf_range(0.4, 0.9)
				var fltY := fltBaseY + fltR * 0.55 + fltLift
				vc4LocalArray.append(Vector4(cos(fltAngle) * fltDist, fltY, sin(fltAngle) * fltDist, fltR))
			# Some clusters grow into towers: a wide column built from lumpy levels.
			if resRng.randf() < resData.fltTowerChance:
				intTowerCount += 1
				var vc3Top := Vector3(0.0, fltBaseY + fltRadius * 0.7, 0.0)
				var fltR := fltRadius * 0.9
				for intLevel in resRng.randi_range(4, 9):
					vc3Top += Vector3(resRng.randf_range(-0.2, 0.2) * fltR, fltR * resRng.randf_range(0.55, 0.8), resRng.randf_range(-0.2, 0.2) * fltR)
					if vc3Top.y + fltR > resData.fltCloudTop - 200.0:
						break
					vc4LocalArray.append(Vector4(vc3Top.x, vc3Top.y, vc3Top.z, fltR))
					for intSide in resRng.randi_range(2, 4):
						var fltAngle := resRng.randf() * TAU
						var fltSideR := fltR * resRng.randf_range(0.5, 0.75)
						var fltSideDist := fltR * resRng.randf_range(0.45, 0.75)
						vc4LocalArray.append(Vector4(vc3Top.x + cos(fltAngle) * fltSideDist, vc3Top.y + resRng.randf_range(-0.3, 0.3) * fltR, vc3Top.z + sin(fltAngle) * fltSideDist, fltSideR))
					fltR *= resRng.randf_range(0.86, 0.97)
		var fltReach := _cloud_reach(Vector2.ZERO, vc4LocalArray, 0).z
		# Place it where it is clear of every cloud already placed (with a gap), so each cloud
		# stands alone: on a slope each one gets its own level, and the step between levels
		# then falls in clear air. Skipped if no clear spot is found.
		var vc2Pos := Vector2.ZERO
		var bolPlaced := false
		for intTry in 60:
			vc2Pos = _pick_position(resData, resRng, imgCoverage)
			if _is_clear(resData, vc3CloudArray, vc2Pos, fltReach):
				bolPlaced = true
				break
		if not bolPlaced:
			intSkipped += 1
			continue
		for vc4Local in vc4LocalArray:
			vc4SphereArray.append(Vector4(vc4Local.x + vc2Pos.x, vc4Local.y, vc4Local.z + vc2Pos.y, vc4Local.w))
			fltBaseArray.append(fltBaseY)
		vc3CloudArray.append(Vector3(vc2Pos.x, vc2Pos.y, fltReach))
		if intCluster % 32 == 0:
			_set_progress("Scattering cloud points", float(intCluster) / float(intClusterCount + intSmallCount))
			await _maybe_yield()
	if intSkipped > 0:
		print("[DownhillClouds]   %d clouds left out: no clear spot for them (each cloud keeps clear of the others)" % intSkipped)
	print("[DownhillClouds]   %d clouds placed (%d towers), %d spheres" % [vc3CloudArray.size(), intTowerCount, vc4SphereArray.size()])

	_set_progress("Building base density", 0.0, true)
	for intSphere in vc4SphereArray.size():
		_splat_sphere(resData, fltFieldArray, vc4SphereArray[intSphere], fltBaseArray[intSphere])
		if intSphere % 16 == 0:
			_set_progress("Building base density", float(intSphere) / vc4SphereArray.size())
			await _maybe_yield()
	return vc3CloudArray


## True if a cloud of this reach at vc2Pos keeps clear of every placed cloud (wrapping round
## the tile), with fltCloudGap metres of clear air between their outer edges.
func _is_clear(resData: DownhillCloudData, vc3CloudArray: Array[Vector3], vc2Pos: Vector2, fltReach: float) -> bool:
	var fltTile := resData.fltTileSize
	for vc3Cloud in vc3CloudArray:
		var vc2D := Vector2(vc3Cloud.x - vc2Pos.x, vc3Cloud.y - vc2Pos.y)
		vc2D.x -= roundf(vc2D.x / fltTile) * fltTile
		vc2D.y -= roundf(vc2D.y / fltTile) * fltTile
		if vc2D.length() < vc3Cloud.z + fltReach + resData.fltCloudGap:
			return false
	return true


## Vector3(middle x, middle z, reach): how far the cloud's spheres spread sideways.
func _cloud_reach(vc2Pos: Vector2, vc4SphereArray: Array[Vector4], intFirst: int) -> Vector3:
	var fltReach := 0.0
	for intSphere in range(intFirst, vc4SphereArray.size()):
		var vc4S := vc4SphereArray[intSphere]
		fltReach = maxf(fltReach, Vector2(vc4S.x - vc2Pos.x, vc4S.z - vc2Pos.y).length() + vc4S.w)
	return Vector3(vc2Pos.x, vc2Pos.y, fltReach)


## The cloud centre map: for each texel, the offset to the middle of the cloud that covers it.
## Where clouds overlap or in the gaps between them, the middles are blended by how deep inside
## each cloud the spot is, so the offset changes smoothly in clear air and stays exact inside a
## lone cloud (a level base). Clouds are bucketed so each texel only checks its neighbours.
func _build_centre_map(resData: DownhillCloudData, vc3CloudArray: Array[Vector3]) -> void:
	_set_progress("Building cloud centre map", 0.0, true)
	var intSize := resData.intCentreSize
	var fltTile := resData.fltTileSize
	var fltTexel := fltTile / float(intSize)
	var fltReachMax := 0.0
	for vc3Cloud in vc3CloudArray:
		fltReachMax = maxf(fltReachMax, vc3Cloud.z)
	var intBuckets := maxi(floori(fltTile / maxf(fltReachMax, 1.0)), 1)
	var fltBucket := fltTile / float(intBuckets)
	var dicBucketArray := {}
	for intCloud in vc3CloudArray.size():
		var vc3Cloud := vc3CloudArray[intCloud]
		var vc2iKey := Vector2i(posmod(floori(vc3Cloud.x / fltBucket), intBuckets), posmod(floori(vc3Cloud.y / fltBucket), intBuckets))
		if not dicBucketArray.has(vc2iKey):
			dicBucketArray[vc2iKey] = []
		dicBucketArray[vc2iKey].append(intCloud)
	var fltOffsetArray := PackedFloat32Array()
	fltOffsetArray.resize(intSize * intSize * 2)
	var bolOwnedArray: Array[bool] = []
	bolOwnedArray.resize(intSize * intSize)
	var fltLongest := 0.0
	for intZ in intSize:
		for intX in intSize:
			var vc2P := Vector2((float(intX) + 0.5) * fltTexel, (float(intZ) + 0.5) * fltTexel)
			var intBx := floori(vc2P.x / fltBucket)
			var intBz := floori(vc2P.y / fltBucket)
			var vc2Sum := Vector2.ZERO
			var fltWeightSum := 0.0
			for intDz in range(-1, 2):
				for intDx in range(-1, 2):
					var vc2iKey := Vector2i(posmod(intBx + intDx, intBuckets), posmod(intBz + intDz, intBuckets))
					if not dicBucketArray.has(vc2iKey):
						continue
					for intCloud in dicBucketArray[vc2iKey]:
						var vc3Cloud := vc3CloudArray[intCloud]
						# Offset to the cloud's middle, by the shortest way round the tile.
						var vc2D := Vector2(vc3Cloud.x - vc2P.x, vc3Cloud.y - vc2P.y)
						vc2D.x -= roundf(vc2D.x / fltTile) * fltTile
						vc2D.y -= roundf(vc2D.y / fltTile) * fltTile
						var fltInside := 1.0 - vc2D.length() / (vc3Cloud.z * 1.1)
						if fltInside <= 0.0:
							continue
						# Steep weighting: where clouds overlap, the deeper one wins quickly, so
						# each cloud stays level and the blend is a narrow band.
						var fltW := pow(fltInside, 12.0)
						vc2Sum += vc2D * fltW
						fltWeightSum += fltW
			var vc2Offset := vc2Sum / fltWeightSum if fltWeightSum > 1.0e-20 else Vector2.ZERO
			var intI := (intZ * intSize + intX) * 2
			fltOffsetArray[intI] = vc2Offset.x
			fltOffsetArray[intI + 1] = vc2Offset.y
			bolOwnedArray[intZ * intSize + intX] = fltWeightSum > 1.0e-20
			fltLongest = maxf(fltLongest, vc2Offset.length())
		if intZ % 8 == 0:
			_set_progress("Building cloud centre map", float(intZ) / float(intSize))
			await _maybe_yield()
	resData.fltCentreOffsetArray = fltOffsetArray
	resData.fltCentreReachMax = fltLongest
	await _build_steadiness(resData, fltOffsetArray, bolOwnedArray)
	resData.resCentreTexture = null
	print("[DownhillClouds]   cloud centre map %dx%d, %d clouds, longest offset %.0f m" % [intSize, intSize, vc3CloudArray.size(), fltLongest])


## A base height from the layers, weighted by their shares.
func _pick_layer(resData: DownhillCloudData, resRng: RandomNumberGenerator) -> float:
	var intCount := resData.fltLayerBaseArray.size()
	if intCount == 0:
		return resData.fltCumulusBase
	var fltTotal := 0.0
	for intLayer in intCount:
		fltTotal += resData.fltLayerShareArray[intLayer] if intLayer < resData.fltLayerShareArray.size() else 1.0
	var fltPick := resRng.randf() * fltTotal
	for intLayer in intCount:
		fltPick -= resData.fltLayerShareArray[intLayer] if intLayer < resData.fltLayerShareArray.size() else 1.0
		if fltPick <= 0.0:
			return resData.fltLayerBaseArray[intLayer]
	return resData.fltLayerBaseArray[intCount - 1]


func _pick_position(resData: DownhillCloudData, resRng: RandomNumberGenerator, imgCoverage: Image) -> Vector2:
	var vc2Best := Vector2.ZERO
	for intTry in 24:
		var vc2Pos := Vector2(resRng.randf(), resRng.randf())
		vc2Best = vc2Pos
		var fltCov := imgCoverage.get_pixel(int(vc2Pos.x * 127.99), int(vc2Pos.y * 127.99)).r
		if resRng.randf() < smoothstep(0.3, 0.75, fltCov):
			break
	return vc2Best * resData.fltTileSize


func _splat_sphere(resData: DownhillCloudData, fltFieldArray: PackedFloat32Array, vc4Sphere: Vector4, fltBaseY: float) -> void:
	var vc3Voxel := resData.get_voxel_size()
	var fltR := vc4Sphere.w
	var intX0 := floori((vc4Sphere.x - fltR) / vc3Voxel.x)
	var intX1 := ceili((vc4Sphere.x + fltR) / vc3Voxel.x)
	var intZ0 := floori((vc4Sphere.z - fltR) / vc3Voxel.z)
	var intZ1 := ceili((vc4Sphere.z + fltR) / vc3Voxel.z)
	var intY0 := maxi(floori((maxf(vc4Sphere.y - fltR, fltBaseY) - resData.fltCloudBottom) / vc3Voxel.y), 0)
	var intY1 := mini(ceili((vc4Sphere.y + fltR - resData.fltCloudBottom) / vc3Voxel.y), resData.intSizeY - 1)
	var fltInvR := 1.0 / fltR
	for intZ in range(intZ0, intZ1 + 1):
		var fltDz := (intZ + 0.5) * vc3Voxel.z - vc4Sphere.z
		var intZw := posmod(intZ, resData.intSizeZ)
		for intY in range(intY0, intY1 + 1):
			var fltY := resData.fltCloudBottom + (intY + 0.5) * vc3Voxel.y
			if fltY < fltBaseY:
				continue
			var fltDy := fltY - vc4Sphere.y
			# Flat cloud base: fade in over one voxel above the base height.
			var fltBaseFade := minf((fltY - fltBaseY) / vc3Voxel.y, 1.0)
			var intRow := (intZw * resData.intSizeY + intY) * resData.intSizeX
			for intX in range(intX0, intX1 + 1):
				var fltDx := (intX + 0.5) * vc3Voxel.x - vc4Sphere.x
				var fltValue := (1.0 - sqrt(fltDx * fltDx + fltDy * fltDy + fltDz * fltDz) * fltInvR) * fltBaseFade
				if fltValue <= 0.0:
					continue
				var intIndex := intRow + posmod(intX, resData.intSizeX)
				if fltValue > fltFieldArray[intIndex]:
					fltFieldArray[intIndex] = fltValue


## Marks the bands where one cloud's level hands over to the next. There the drop changes
## fast from texel to texel (by up to tan(tilt) x the distance between cloud middles), which
## on steep slopes stretches any cloud in the band into streaks. Per texel:
##  - steadiness: 1 where the neighbours all point at the same cloud middle, 0 in a band
##    (the shader fades cloud out there, so clouds part cleanly instead of smearing);
##  - distance in metres to the nearest band (the shader never skips further than this
##    sideways, so it cannot jump into a cloud at a different level).
func _build_steadiness(resData: DownhillCloudData, fltOffsetArray: PackedFloat32Array, bolOwnedArray: Array[bool]) -> void:
	_set_progress("Finding the steps between clouds", 0.0, true)
	var intSize := resData.intCentreSize
	var fltTexel := resData.fltTileSize / float(intSize)
	var fltSteadyArray := PackedFloat32Array()
	fltSteadyArray.resize(intSize * intSize * 2)
	var fltDistArray := PackedFloat32Array()
	fltDistArray.resize(intSize * intSize)
	var intBandCount := 0
	for intZ in intSize:
		for intX in intSize:
			var intT := intZ * intSize + intX
			var fltJump := 0.0
			for intDz in range(-1, 2):
				for intDx in range(-1, 2):
					if intDx == 0 and intDz == 0:
						continue
					var intN := posmod(intZ + intDz, intSize) * intSize + posmod(intX + intDx, intSize)
					var bolA := bolOwnedArray[intT]
					var bolB := bolOwnedArray[intN]
					if not bolA and not bolB:
						continue # Open air on both sides: plain slope, no step.
					# Where each texel's cloud middle is (relative to this texel).
					var vc2A := Vector2(fltOffsetArray[intT * 2], fltOffsetArray[intT * 2 + 1]) if bolA else Vector2.ZERO
					var vc2B := Vector2(float(intDx), float(intDz)) * fltTexel
					if bolB:
						vc2B += Vector2(fltOffsetArray[intN * 2], fltOffsetArray[intN * 2 + 1])
					fltJump = maxf(fltJump, vc2A.distance_to(vc2B))
			var fltSteady := 1.0 - smoothstep(25.0, 120.0, fltJump)
			fltSteadyArray[intT * 2] = fltSteady
			if fltSteady < 0.5:
				intBandCount += 1
				fltDistArray[intT] = 0.0
			else:
				fltDistArray[intT] = 1.0e9
		if intZ % 16 == 0:
			_set_progress("Finding the steps between clouds", float(intZ) / float(intSize) * 0.5)
			await _maybe_yield()
	# Distance to the nearest band: chamfer passes, repeated so distances carry round the wrap.
	var fltDiag := fltTexel * sqrt(2.0)
	for intRound in 2:
		for intZ in intSize:
			for intX in intSize:
				var intT := intZ * intSize + intX
				var fltBest := fltDistArray[intT]
				fltBest = minf(fltBest, fltDistArray[intZ * intSize + posmod(intX - 1, intSize)] + fltTexel)
				fltBest = minf(fltBest, fltDistArray[posmod(intZ - 1, intSize) * intSize + intX] + fltTexel)
				fltBest = minf(fltBest, fltDistArray[posmod(intZ - 1, intSize) * intSize + posmod(intX - 1, intSize)] + fltDiag)
				fltBest = minf(fltBest, fltDistArray[posmod(intZ - 1, intSize) * intSize + posmod(intX + 1, intSize)] + fltDiag)
				fltDistArray[intT] = fltBest
		for intZ in range(intSize - 1, -1, -1):
			for intX in range(intSize - 1, -1, -1):
				var intT := intZ * intSize + intX
				var fltBest := fltDistArray[intT]
				fltBest = minf(fltBest, fltDistArray[intZ * intSize + posmod(intX + 1, intSize)] + fltTexel)
				fltBest = minf(fltBest, fltDistArray[posmod(intZ + 1, intSize) * intSize + intX] + fltTexel)
				fltBest = minf(fltBest, fltDistArray[posmod(intZ + 1, intSize) * intSize + posmod(intX + 1, intSize)] + fltDiag)
				fltBest = minf(fltBest, fltDistArray[posmod(intZ + 1, intSize) * intSize + posmod(intX - 1, intSize)] + fltDiag)
				fltDistArray[intT] = fltBest
		_set_progress("Finding the steps between clouds", 0.5 + 0.25 * float(intRound + 1))
		await _maybe_yield()
	for intT in intSize * intSize:
		# Measured between texel middles: keep a texel's margin so bilinear reads stay safe.
		fltSteadyArray[intT * 2 + 1] = clampf(fltDistArray[intT] - fltTexel, 0.0, 60000.0)
	resData.fltCentreSteadyArray = fltSteadyArray
	print("[DownhillClouds]   steps between clouds: %d of %d texels are step bands (%.0f%%)" % [intBandCount, intSize * intSize, 100.0 * intBandCount / float(intSize * intSize)])


# ---------------------------------------------------------------------------
# Stage 2: thin mid-level deck
# ---------------------------------------------------------------------------

func _add_deck(resData: DownhillCloudData, fltFieldArray: PackedFloat32Array) -> void:
	if resData.fltDeckAmount <= 0.0:
		return
	_set_progress("Adding cloud deck", 0.0, true)
	var resNoise := FastNoiseLite.new()
	resNoise.seed = resData.intSeed + 101
	resNoise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	resNoise.frequency = 0.035
	resNoise.fractal_octaves = 4
	var imgDeck := resNoise.get_seamless_image(resData.intSizeX, resData.intSizeZ)
	var vc3Voxel := resData.get_voxel_size()
	var fltThreshold := 1.0 - resData.fltDeckAmount
	for intZ in resData.intSizeZ:
		for intX in resData.intSizeX:
			var fltCov := (imgDeck.get_pixel(intX, intZ).r - fltThreshold) / maxf(resData.fltDeckAmount, 0.01)
			if fltCov <= 0.0:
				continue
			var fltThick := resData.fltDeckThickness * clampf(fltCov * 1.5, 0.0, 1.0)
			var fltTop := resData.fltDeckBase + fltThick
			for intY in resData.intSizeY:
				var fltY := resData.fltCloudBottom + (intY + 0.5) * vc3Voxel.y
				var fltInside := minf(fltY - resData.fltDeckBase, fltTop - fltY)
				if fltInside <= -vc3Voxel.y:
					continue
				var fltValue := clampf(0.5 + fltInside / vc3Voxel.y, 0.0, 1.0) * clampf(fltCov * 2.0, 0.0, 0.7)
				var intIndex := (intZ * resData.intSizeY + intY) * resData.intSizeX + intX
				if fltValue > fltFieldArray[intIndex]:
					fltFieldArray[intIndex] = fltValue
		if intZ % 8 == 0:
			_set_progress("Adding cloud deck", float(intZ) / resData.intSizeZ)
			await _maybe_yield()


# ---------------------------------------------------------------------------
# Stage 3: signed distance field (exact EDT, Felzenszwalb & Huttenlocher)
# ---------------------------------------------------------------------------

func _build_sdf(resData: DownhillCloudData, fltFieldArray: PackedFloat32Array) -> void:
	var intCount := fltFieldArray.size()
	# Base density as stored (and as the shader sees it).
	var fltDensityArray := PackedFloat32Array()
	fltDensityArray.resize(intCount)
	for intIndex in intCount:
		fltDensityArray[intIndex] = clampf(fltFieldArray[intIndex] * 1.6, 0.0, 1.0)

	# Conservative field: any density counts as cloud. Safe for sphere tracing
	# because the shader's noise only erodes the base shape, never grows it.
	var fltSkipArray := await _signed_distance(resData, fltDensityArray, 0.0, "skip SDF")
	# Visual field: the surface where the eroded cloud usually becomes visible.
	# CPU only (gameplay queries, placing things relative to clouds).
	var fltVisualArray := await _signed_distance(resData, fltDensityArray, resData.fltVisualThreshold, "visual SDF")

	_set_progress("Packing shape volume", 0.0, true)
	var intByteArray := PackedByteArray()
	intByteArray.resize(intCount * 2)
	var intVisualByteArray := PackedByteArray()
	intVisualByteArray.resize(intCount)
	for intIndex in intCount:
		intByteArray[intIndex * 2] = _encode_distance(fltSkipArray[intIndex], resData.fltSdfRange)
		intByteArray[intIndex * 2 + 1] = clampi(roundi(fltDensityArray[intIndex] * 255.0), 0, 255)
		intVisualByteArray[intIndex] = _encode_distance(fltVisualArray[intIndex], resData.fltSdfRange)
	resData.intShapeByteArray = intByteArray
	resData.intVisualSdfByteArray = intVisualByteArray


func _encode_distance(fltSigned: float, fltRange: float) -> int:
	return clampi(roundi((clampf(fltSigned / fltRange, -1.0, 1.0) * 0.5 + 0.5) * 255.0), 0, 255)


## Signed distance (metres) to the surface density == fltThreshold: negative inside.
func _signed_distance(resData: DownhillCloudData, fltDensityArray: PackedFloat32Array, fltThreshold: float, strName: String) -> PackedFloat32Array:
	var intCount := fltDensityArray.size()
	var vc3Voxel := resData.get_voxel_size()
	# Squared distance to the nearest cloud voxel (outside) and to the nearest
	# clear voxel (inside).
	var fltOutsideArray := PackedFloat32Array()
	var fltInsideArray := PackedFloat32Array()
	fltOutsideArray.resize(intCount)
	fltInsideArray.resize(intCount)
	var intCloudVoxels := 0
	for intIndex in intCount:
		var bolCloud := fltDensityArray[intIndex] > fltThreshold
		fltOutsideArray[intIndex] = 0.0 if bolCloud else fltBig
		fltInsideArray[intIndex] = fltBig if bolCloud else 0.0
		if bolCloud:
			intCloudVoxels += 1
	print("[DownhillClouds]   %s: %d cloud voxels of %d (%.1f%%)" % [strName, intCloudVoxels, intCount, 100.0 * intCloudVoxels / intCount])

	# Wrap padding only needs to reach as far as the stored distance range.
	var intPadX := mini(ceili(resData.fltSdfRange / vc3Voxel.x) + 1, resData.intSizeX)
	var intPadZ := mini(ceili(resData.fltSdfRange / vc3Voxel.z) + 1, resData.intSizeZ)
	var intPassIndex := 0
	for fltDistArray in [fltOutsideArray, fltInsideArray]:
		var strSide: String = "outside" if intPassIndex == 0 else "inside"
		var bolInsideField := intPassIndex == 1
		await _edt_pass(resData, fltDistArray, 0, intPadX, vc3Voxel.x, "%s %s: X pass" % [strName, strSide], bolInsideField)
		await _edt_pass(resData, fltDistArray, 2, intPadZ, vc3Voxel.z, "%s %s: Z pass" % [strName, strSide], bolInsideField)
		await _edt_pass(resData, fltDistArray, 1, 0, vc3Voxel.y, "%s %s: Y pass" % [strName, strSide], bolInsideField)
		intPassIndex += 1

	var fltSignedArray := PackedFloat32Array()
	fltSignedArray.resize(intCount)
	for intIndex in intCount:
		fltSignedArray[intIndex] = sqrt(fltOutsideArray[intIndex]) - sqrt(fltInsideArray[intIndex])
	return fltSignedArray


## One separable EDT pass along an axis (0 = x, 1 = y, 2 = z) over every line.
## X and Z wrap (periodic tile) using intPad voxels of padding; Y does not wrap,
## and outside the slab counts as clear air (bolInsideField: the field measuring
## distance to clear air, so the virtual end voxels are features).
func _edt_pass(resData: DownhillCloudData, fltDistArray: PackedFloat32Array, intAxis: int, intPad: int, fltSpacing: float, strStageName: String, bolInsideField: bool) -> void:
	_set_progress(strStageName, 0.0, true)
	var intSizeArray := PackedInt32Array([resData.intSizeX, resData.intSizeY, resData.intSizeZ])
	var intStrideArray := PackedInt32Array([1, resData.intSizeX, resData.intSizeX * resData.intSizeY])
	var intN := intSizeArray[intAxis]
	var intStride := intStrideArray[intAxis]
	# The two other axes enumerate the lines.
	var intAxisA := 1 if intAxis == 0 else 0
	var intAxisB := 1 if intAxis == 2 else 2
	var intLineCount := intSizeArray[intAxisA] * intSizeArray[intAxisB]
	var bolWrap := intAxis != 1
	# Y lines get one virtual voxel at each end so the inside field sees the slab edge.
	var intEndPad := 1 if not bolWrap else 0
	var intLen := intN + 2 * (intPad if bolWrap else intEndPad)

	var fltLineArray := PackedFloat32Array()
	fltLineArray.resize(intLen)
	var fltOutArray := PackedFloat32Array()
	fltOutArray.resize(intLen)
	var intVArray := PackedInt32Array()
	intVArray.resize(intLen)
	var fltZArray := PackedFloat32Array()
	fltZArray.resize(intLen + 1)

	for intLine in intLineCount:
		var intA := intLine % intSizeArray[intAxisA]
		var intB := floori(float(intLine) / float(intSizeArray[intAxisA]))
		var intBase := intA * intStrideArray[intAxisA] + intB * intStrideArray[intAxisB]
		if bolWrap:
			for intJ in intLen:
				fltLineArray[intJ] = fltDistArray[intBase + posmod(intJ - intPad, intN) * intStride]
		else:
			fltLineArray[0] = 0.0 if bolInsideField else fltBig
			fltLineArray[intLen - 1] = 0.0 if bolInsideField else fltBig
			for intJ in intN:
				fltLineArray[intJ + 1] = fltDistArray[intBase + intJ * intStride]
		_edt_1d(fltLineArray, fltOutArray, intVArray, fltZArray, intLen, fltSpacing)
		var intOffset := intPad if bolWrap else intEndPad
		for intJ in intN:
			fltDistArray[intBase + intJ * intStride] = fltOutArray[intJ + intOffset]
		if intLine % 64 == 0:
			_set_progress(strStageName, float(intLine) / intLineCount)
			await _maybe_yield()


## 1D squared distance transform of sampled function fltIn (positions j * spacing).
func _edt_1d(fltInArray: PackedFloat32Array, fltOutArray: PackedFloat32Array, intVArray: PackedInt32Array, fltZArray: PackedFloat32Array, intN: int, fltSpacing: float) -> void:
	var intK := -1
	for intQ in intN:
		var fltFq := fltInArray[intQ]
		if fltFq >= fltBig:
			continue
		var fltQPos := intQ * fltSpacing
		if intK < 0:
			intK = 0
			intVArray[0] = intQ
			fltZArray[0] = -fltBig
			fltZArray[1] = fltBig
			continue
		var fltS := 0.0
		while true:
			var intVk := intVArray[intK]
			var fltVPos := intVk * fltSpacing
			fltS = ((fltFq + fltQPos * fltQPos) - (fltInArray[intVk] + fltVPos * fltVPos)) / (2.0 * (fltQPos - fltVPos))
			if fltS <= fltZArray[intK] and intK > 0:
				intK -= 1
			else:
				break
		if fltS <= fltZArray[intK]:
			# Only possible when intK == 0: the new parabola replaces the first one.
			intVArray[0] = intQ
			fltZArray[0] = -fltBig
			fltZArray[1] = fltBig
			continue
		intK += 1
		intVArray[intK] = intQ
		fltZArray[intK] = fltS
		fltZArray[intK + 1] = fltBig
	if intK < 0:
		for intQ in intN:
			fltOutArray[intQ] = fltBig
		return
	intK = 0
	for intQ in intN:
		var fltQPos := intQ * fltSpacing
		while fltZArray[intK + 1] < fltQPos:
			intK += 1
		var fltD := (intQ - intVArray[intK]) * fltSpacing
		fltOutArray[intQ] = fltD * fltD + fltInArray[intVArray[intK]]


# ---------------------------------------------------------------------------
# Stage 4: tileable detail noise
# ---------------------------------------------------------------------------

func _build_detail_noise(resData: DownhillCloudData) -> void:
	var intSize := resData.intDetailSize
	_set_progress("Detail noise: billows", 0.0, true)
	await _maybe_yield(true)
	var resNoise := FastNoiseLite.new()
	resNoise.seed = resData.intSeed + 7
	resNoise.noise_type = FastNoiseLite.TYPE_CELLULAR
	resNoise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	resNoise.fractal_type = FastNoiseLite.FRACTAL_FBM
	resNoise.fractal_octaves = 3
	resNoise.frequency = 4.0 / intSize
	resData.intDetailLowByteArray = _images_to_bytes(resNoise.get_seamless_image_3d(intSize, intSize, intSize, true, 0.15))

	_set_progress("Detail noise: wisps", 0.5, true)
	await _maybe_yield(true)
	resNoise.seed = resData.intSeed + 13
	resNoise.fractal_octaves = 2
	resNoise.frequency = 8.0 / intSize
	resData.intDetailHighByteArray = _images_to_bytes(resNoise.get_seamless_image_3d(intSize, intSize, intSize, true, 0.15))


func _images_to_bytes(resImageArray: Array) -> PackedByteArray:
	var intByteArray := PackedByteArray()
	for imgSlice: Image in resImageArray:
		if imgSlice.get_format() != Image.FORMAT_L8:
			imgSlice.convert(Image.FORMAT_L8)
		intByteArray.append_array(imgSlice.get_data())
	return intByteArray


# ---------------------------------------------------------------------------

func _set_progress(strNewStage: String, fltNewProgress: float, bolForceLog: bool = false) -> void:
	strStage = strNewStage
	fltProgress = fltNewProgress
	progress_changed.emit(strStage, fltProgress)
	var intNow := Time.get_ticks_msec()
	if bolForceLog or intNow - _intLastLogMsec > 1000:
		_intLastLogMsec = intNow
		print("[DownhillClouds]   %s... %d%%" % [strStage, roundi(fltProgress * 100.0)])


func _maybe_yield(bolForce: bool = false) -> void:
	if nodTree == null or intFrameBudgetMsec <= 0:
		return
	if bolForce or Time.get_ticks_msec() - _intLastYieldMsec >= intFrameBudgetMsec:
		await nodTree.process_frame
		_intLastYieldMsec = Time.get_ticks_msec()
