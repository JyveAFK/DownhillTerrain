// Closes the cracks between cells of different detail (from NoisyTerrain), for the ground shaders.
// Where the cell next door is coarser, its edge is a straight line between wider-spaced points, so
// this cell's edge points in between sit above or below it. DownhillTerrain stores, per edge point,
// how far it has to move to lie on that line when the neighbour is 1 to 4 levels coarser (CUSTOM0)
// and which edge it is on (UV.x: 1 z-, 2 z+, 3 x-, 4 x+), and sets edge_drop per shown cell.

// How many levels coarser the shown cell across each edge is (z-, z+, x-, x+).
instance uniform vec4 edge_drop = vec4(0.0);

// Metres to move this point up. Call it from vertex(): edge_stitch(UV.x, CUSTOM0).
float edge_stitch(float edge_id, vec4 moves) {
	int edge = int(edge_id + 0.5);
	if (edge < 1) {
		return 0.0;
	}
	float d = edge == 1 ? edge_drop.x : (edge == 2 ? edge_drop.y : (edge == 3 ? edge_drop.z : edge_drop.w));
	return d < 0.5 ? 0.0 : (d < 1.5 ? moves.x : (d < 2.5 ? moves.y : (d < 3.5 ? moves.z : moves.w)));
}
