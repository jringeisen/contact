class_name Ways
extends Resource
## Where bots can walk on a level too large to work that out when it is built: a navigation mesh for each
## square of it, made by tools/bake_ways.tscn. Make them again whenever something solid on the level changes;
## `stamp` tells tests/royale whether that was forgotten.

const SQUARE := 80.0
const SEARCH := 9000  ## polygons looked at for one path. Godot's own 4096 gives up on far places once there are woods between

@export var sections: Array[NavigationMesh] = []
@export var stamp := 0


## A number that follows from everything solid on the level that people walk against.
static func stamp_of(level: Level) -> int:
	var all := []
	for body in level.find_children("*", "StaticBody3D", true, false):
		if not body.collision_layer & Soldier.LAYER_WORLD:
			continue
		for c in body.get_children():
			if c is CollisionShape3D:
				var at: Transform3D = level.global_transform.affine_inverse() * c.global_transform
				var size: Variant = c.shape.size if c.shape is BoxShape3D else c.shape.get_class()
				all.append(hash([at.origin.snappedf(.05), at.basis.z.snappedf(.05), size]))
	all.sort()
	return hash(all)


## The way from one place to another, or as near to it as one gets.
static func path(map: RID, from: Vector3, to: Vector3) -> PackedVector3Array:
	var ask := NavigationPathQueryParameters3D.new()
	ask.map = map
	ask.start_position = from
	ask.target_position = to
	ask.path_search_max_polygons = SEARCH
	ask.metadata_flags = NavigationPathQueryParameters3D.PATH_METADATA_INCLUDE_NONE
	var answer := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(ask, answer)
	return answer.path


## A way being looked for beside the game, which can take several frames' time on a large level.
class Asked extends RefCounted:
	var goal: Vector3
	var _box := [PackedVector3Array()]
	var _task := -1

	func _init(map: RID, from: Vector3, to: Vector3) -> void:
		goal = to
		var box := _box
		_task = WorkerThreadPool.add_task(func() -> void: box[0] = Ways.path(map, from, to))

	func done() -> bool:
		return _task < 0 or WorkerThreadPool.is_task_completed(_task)

	func path() -> PackedVector3Array:
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
		return _box[0]

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)


## One region for each square, to be put under the level.
func regions() -> Array[NavigationRegion3D]:
	var out: Array[NavigationRegion3D] = []
	for mesh in sections:
		var r := NavigationRegion3D.new()
		r.navigation_mesh = mesh
		out.append(r)
	return out
