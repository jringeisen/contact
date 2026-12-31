class_name IslandPlants
extends Resource
## Where everything grows on Gannet Island, worked out beforehand by tools/plant_island.tscn, so that the island is
## quick to load and the same on every computer. Make it again after changing anything solid there, or the paths;
## `stamp` tells tests/island whether that was forgotten.

const PATH := "res://models/island_plants.res"

@export var near: Array = []  ## for each kind and square: [kind, places as MultiMesh.buffer has them]
@export var far: Array = []  ## for each sheet of pictures and larger square: [sheet, places, each with four numbers: see Growth.far_mesh]
@export var things: Array = []  ## fallen trunks, stumps and sticks: [kind in Props, places]
@export var cover := PackedByteArray()  ## the picture that IslandCover reads
@export var shade := PackedByteArray()  ## a picture of where buildings and trees keep the sun off the ground
@export var stamp := 0


## A number that follows from whatever plants have to keep clear of.
static func stamp_of(level: GannetIsland) -> int:
	var all := []
	for h: Array in level.houses:
		all.append((h[0] as Transform3D).origin.snappedf(.1))
	for r in level._taken:
		all.append(Vector4(r.position.x, r.position.y, r.size.x, r.size.y).snappedf(.1))
	return hash([all, IslandCover.PATHS, IslandCover.TRACKS, IslandGround.ROADS, IslandGround.COAST, IslandGround.PLACES])


## Appends a place to a list of them.
static func write(to: PackedFloat32Array, xf: Transform3D) -> void:
	var b := xf.basis
	var o := xf.origin
	to.append_array([b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z])


static func read(from: PackedFloat32Array, at: int) -> Transform3D:
	return Transform3D(Vector3(from[at], from[at + 4], from[at + 8]), Vector3(from[at + 1], from[at + 5], from[at + 9]),
			Vector3(from[at + 2], from[at + 6], from[at + 10]), Vector3(from[at + 3], from[at + 7], from[at + 11]))
