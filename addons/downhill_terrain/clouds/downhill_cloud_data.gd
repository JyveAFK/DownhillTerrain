class_name DownhillCloudData
extends Resource
## Baked cloud volume for DownhillClouds (a modified copy of WebCloudData from WebSDFCloud,
## MIT, see LICENSE). Heights are metres above the terrain's slope. Added: cloud layers, and
## the cloud centre map (so each cloud keeps a level base on the slope).
##
## One periodic tile of cloud shape (tiles endlessly in X and Z) stored as a
## small 3D texture: R = signed distance to the nearest cloud (for empty-space
## skipping and rough depth), G = base density. Plus two tileable detail noise
## volumes that erode the base shape in the shader.
##
## Everything is plain bytes so the resource saves, loads and exports to the web
## without needing Texture3D serialisation. Textures are rebuilt on load.

## Random seed for the cloud layout; change it and re-bake for a different sky.
@export var intSeed: int = 1

@export_group("Generation")
## 0..1, how much of the sky is covered by cumulus.
@export_range(0.0, 1.0) var fltCoverage: float = 0.3
## 0..1 chance that a cumulus cluster grows into a tall tower.
@export_range(0.0, 1.0) var fltTowerChance: float = 0.04
## 0..1 amount of the thin mid-level deck ("between the layers"). Off by default here: with
## level (stepped) clouds the deck, which belongs to no single cloud, gets torn at the steps.
@export_range(0.0, 1.0) var fltDeckAmount: float = 0.0
## Cumulus base height (metres above the slope), used when fltLayerBaseArray is empty.
@export var fltCumulusBase: float = 1000.0
## Random variation of each cloud's base above its layer height (metres).
@export var fltCumulusBaseVariation: float = 250.0
## Scattered layers: each cloud picks one of these base heights (metres above the slope), so
## clouds gather at a few levels with clear air between. Empty = one layer at fltCumulusBase.
@export var fltLayerBaseArray: PackedFloat32Array = PackedFloat32Array([900.0, 2500.0, 4300.0])
## Clear air kept between neighbouring clouds (metres): each cloud stands alone, so on a slope
## each gets its own level and the steps between levels fall in the gaps. Clouds that find no
## clear spot are left out.
@export var fltCloudGap: float = 250.0
## Share of the clouds in each layer (same order; missing entries count as 1).
@export var fltLayerShareArray: PackedFloat32Array = PackedFloat32Array([0.5, 0.3, 0.2])
## Mid-level deck base height and maximum thickness (metres).
@export var fltDeckBase: float = 3400.0
## Maximum thickness of the mid-level deck (metres).
@export var fltDeckThickness: float = 450.0

@export_group("Shape volume")
## Voxel counts of the shape volume (X and Z are horizontal and wrap).
@export var intSizeX: int = 128
## Voxel count of the shape volume vertically.
@export var intSizeY: int = 48
## Voxel count of the shape volume along Z (wraps).
@export var intSizeZ: int = 128
## World size of one tile in metres (X and Z).
@export var fltTileSize: float = 20000.0
## Cloud slab, world Y in metres.
@export var fltCloudBottom: float = 600.0
## Top of the cloud slab, world Y in metres.
@export var fltCloudTop: float = 6600.0
## Distances are stored in R8 covering -range..+range metres.
@export var fltSdfRange: float = 2500.0
## RG8 bytes, x fastest, then y, then z.
@export var intShapeByteArray: PackedByteArray
## Base density above which the eroded cloud is usually visible (about half the
## renderer's fltErosion). Used for the CPU-only "visual" distance field.
@export_range(0.0, 1.0) var fltVisualThreshold: float = 0.3
## R8 signed distance to the visual surface (CPU only, same layout and range).
@export var intVisualSdfByteArray: PackedByteArray

@export_group("Detail noise")
## Voxels along each side of the two detail noise cubes.
@export var intDetailSize: int = 64
## L8 bytes for the low-frequency (billow) noise.
@export var intDetailLowByteArray: PackedByteArray
## L8 bytes for the high-frequency (wisp) noise.
@export var intDetailHighByteArray: PackedByteArray

@export_group("Cloud centres")
## Texels along each side of the cloud centre map.
@export var intCentreSize: int = 128
## For each texel of the tile: the (x, z) offset in metres from that spot to the middle of the
## cloud it belongs to (blended in the clear air between clouds; 0 far from any cloud).
## The renderer drops each cloud by the slope at its middle, so every cloud keeps a level
## base and the step down to the next cloud happens in the gaps.
@export var fltCentreOffsetArray: PackedFloat32Array
## Per texel: (steadiness 0..1, metres to the nearest step band). Steadiness is 1 inside a
## single cloud and 0 in the bands where one cloud's level hands over to the next; the shader
## fades cloud out there and never skips across a band (see the baker's _build_steadiness).
@export var fltCentreSteadyArray: PackedFloat32Array
## Longest centre offset in the map (metres): how far the stepped clouds can sit from the
## smooth slope, sideways.
@export var fltCentreReachMax: float = 0.0

var resShapeTexture: ImageTexture3D
var resCentreTexture: ImageTexture
var resDetailLowTexture: ImageTexture3D
var resDetailHighTexture: ImageTexture3D


func is_baked() -> bool:
	return intShapeByteArray.size() == intSizeX * intSizeY * intSizeZ * 2 \
		and intDetailLowByteArray.size() == intDetailSize * intDetailSize * intDetailSize


func get_voxel_size() -> Vector3:
	return Vector3(fltTileSize / intSizeX, (fltCloudTop - fltCloudBottom) / intSizeY, fltTileSize / intSizeZ)


## Safety margin for sphere tracing: about one voxel diagonal (trilinear filtering
## can spread density up to one voxel past the baked surface) plus R8 rounding.
func get_sdf_margin() -> float:
	return get_voxel_size().length() * 0.9 + fltSdfRange / 127.0


## Builds (or returns cached) GPU textures.
func get_shape_texture() -> ImageTexture3D:
	if resShapeTexture == null:
		resShapeTexture = _build_texture_3d(intShapeByteArray, intSizeX, intSizeY, intSizeZ, Image.FORMAT_RG8, 2)
	return resShapeTexture


## True if the bake included the cloud centre map (older bakes did not).
func has_centre_map() -> bool:
	return fltCentreOffsetArray.size() == intCentreSize * intCentreSize * 2 \
		and fltCentreSteadyArray.size() == intCentreSize * intCentreSize * 2


## The cloud centre map as a texture, wrapping with the tile, RGBA half floats:
## RG = offset to the cloud's middle (m), B = steadiness, A = metres to the nearest step band.
func get_centre_texture() -> ImageTexture:
	if resCentreTexture == null and has_centre_map():
		var imgCentre := Image.create(intCentreSize, intCentreSize, false, Image.FORMAT_RGBAH)
		for intZ in intCentreSize:
			for intX in intCentreSize:
				var intI := (intZ * intCentreSize + intX) * 2
				imgCentre.set_pixel(intX, intZ, Color(fltCentreOffsetArray[intI], fltCentreOffsetArray[intI + 1], fltCentreSteadyArray[intI], fltCentreSteadyArray[intI + 1]))
		resCentreTexture = ImageTexture.create_from_image(imgCentre)
	return resCentreTexture


## The offset (x, z) to the middle of the cloud at a tile position (bilinear, wraps), as the
## shader reads it.
func get_centre_offset(vc2TilePos: Vector2) -> Vector2:
	return _centre_lookup(fltCentreOffsetArray, vc2TilePos)


## Steadiness (0 in the step bands between clouds, 1 inside a cloud) at a tile position.
func get_centre_steadiness(vc2TilePos: Vector2) -> float:
	return _centre_lookup(fltCentreSteadyArray, vc2TilePos).x


func _centre_lookup(fltArray: PackedFloat32Array, vc2TilePos: Vector2) -> Vector2:
	if not has_centre_map():
		return Vector2.ZERO
	var fltTexel := fltTileSize / float(intCentreSize)
	var fltX := vc2TilePos.x / fltTexel - 0.5
	var fltZ := vc2TilePos.y / fltTexel - 0.5
	var intX0 := floori(fltX)
	var intZ0 := floori(fltZ)
	var fltTx := fltX - float(intX0)
	var fltTz := fltZ - float(intZ0)
	var vc2Sum := Vector2.ZERO
	for intDz in 2:
		for intDx in 2:
			var intI := (posmod(intZ0 + intDz, intCentreSize) * intCentreSize + posmod(intX0 + intDx, intCentreSize)) * 2
			var fltW := (fltTx if intDx == 1 else 1.0 - fltTx) * (fltTz if intDz == 1 else 1.0 - fltTz)
			vc2Sum += Vector2(fltArray[intI], fltArray[intI + 1]) * fltW
	return vc2Sum


func get_detail_low_texture() -> ImageTexture3D:
	if resDetailLowTexture == null:
		resDetailLowTexture = _build_texture_3d(intDetailLowByteArray, intDetailSize, intDetailSize, intDetailSize, Image.FORMAT_L8, 1)
	return resDetailLowTexture


func get_detail_high_texture() -> ImageTexture3D:
	if resDetailHighTexture == null:
		resDetailHighTexture = _build_texture_3d(intDetailHighByteArray, intDetailSize, intDetailSize, intDetailSize, Image.FORMAT_L8, 1)
	return resDetailHighTexture


func _build_texture_3d(intByteArray: PackedByteArray, intWidth: int, intHeight: int, intDepth: int, intFormat: int, intChannels: int) -> ImageTexture3D:
	var intSliceBytes := intWidth * intHeight * intChannels
	var resImageArray: Array[Image] = []
	for intSlice in intDepth:
		var intStart := intSlice * intSliceBytes
		resImageArray.append(Image.create_from_data(intWidth, intHeight, false, intFormat, intByteArray.slice(intStart, intStart + intSliceBytes)))
	var resTexture := ImageTexture3D.new()
	var intError := resTexture.create(intFormat, intWidth, intHeight, intDepth, false, resImageArray)
	if intError != OK:
		push_error("DownhillCloudData: could not create 3D texture (error %d)" % intError)
	return resTexture


# ---------------------------------------------------------------------------
# CPU queries for gameplay (rough, base shape only, no detail erosion).
# ---------------------------------------------------------------------------

## Signed distance in metres to the nearest visible cloud surface: negative
## inside. Pass bolConservative = true for the (larger) skip boundary instead.
func get_signed_distance(vc3WorldPos: Vector3, bolConservative: bool = false) -> float:
	var bolVisual := not bolConservative and intVisualSdfByteArray.size() * 2 == intShapeByteArray.size()
	var fltRaw := _sample_bytes(intVisualSdfByteArray, 1, 0, vc3WorldPos) if bolVisual else _sample_bytes(intShapeByteArray, 2, 0, vc3WorldPos)
	var fltSampled := (fltRaw * 2.0 - 1.0) * fltSdfRange
	var fltOutsideSlab := maxf(fltCloudBottom - vc3WorldPos.y, vc3WorldPos.y - fltCloudTop)
	if fltOutsideSlab > 0.0:
		# Above or below the slab: combine the vertical gap with the distance
		# measured at the slab edge (exact for a point straight over the edge).
		var fltSide := maxf(fltSampled, 0.0)
		return sqrt(fltOutsideSlab * fltOutsideSlab + fltSide * fltSide)
	return fltSampled


## Rough visible density 0..1 (0 = clear air), matching the visual surface.
func get_density(vc3WorldPos: Vector3) -> float:
	if vc3WorldPos.y < fltCloudBottom or vc3WorldPos.y > fltCloudTop:
		return 0.0
	var fltBase := _sample_bytes(intShapeByteArray, 2, 1, vc3WorldPos)
	return clampf((fltBase - fltVisualThreshold) / maxf(1.0 - fltVisualThreshold, 0.01), 0.0, 1.0)


## Trilinear sample of one channel of a byte volume, wrapping in X/Z and clamping in Y.
func _sample_bytes(intByteArray: PackedByteArray, intChannels: int, intChannel: int, vc3WorldPos: Vector3) -> float:
	if intByteArray.is_empty():
		return 0.0 if intChannel == 1 else 1.0
	var vc3Voxel := get_voxel_size()
	var fltX := vc3WorldPos.x / vc3Voxel.x - 0.5
	var fltY := clampf((vc3WorldPos.y - fltCloudBottom) / vc3Voxel.y - 0.5, 0.0, intSizeY - 1.0)
	var fltZ := vc3WorldPos.z / vc3Voxel.z - 0.5
	var intX0 := floori(fltX)
	var intY0 := floori(fltY)
	var intZ0 := floori(fltZ)
	var fltFx := fltX - intX0
	var fltFy := fltY - intY0
	var fltFz := fltZ - intZ0
	var fltResult := 0.0
	for intCorner in 8:
		var intDx := intCorner & 1
		var intDy := (intCorner >> 1) & 1
		var intDz := (intCorner >> 2) & 1
		var intXi := posmod(intX0 + intDx, intSizeX)
		var intYi := mini(intY0 + intDy, intSizeY - 1)
		var intZi := posmod(intZ0 + intDz, intSizeZ)
		var fltWeight := (fltFx if intDx == 1 else 1.0 - fltFx) * (fltFy if intDy == 1 else 1.0 - fltFy) * (fltFz if intDz == 1 else 1.0 - fltFz)
		fltResult += fltWeight * intByteArray[((intZi * intSizeY + intYi) * intSizeX + intXi) * intChannels + intChannel] / 255.0
	return fltResult
