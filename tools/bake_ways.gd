extends Node
## Works out where bots can walk on Gannet Island, square by square, and saves it. Takes about a minute.
## Run after changing anything solid there: godot --headless --path . res://tools/bake_ways.tscn

const OUT := "res://models/island_ways.res"


func _ready() -> void:
	var level: Level = Levels.make("island")
	add_child(level)
	await get_tree().physics_frame
	var began := Time.get_ticks_msec()
	var ways := Ways.new()
	ways.stamp = Ways.stamp_of(level)
	var nav := _plan()
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav, source, level)
	var n := ceili(level.half.x / Ways.SQUARE)
	var todo: Array[NavigationMesh] = []
	for x in range(-n, n):
		for z in range(-n, n):
			var m := _plan()
			var at := Vector3(x * Ways.SQUARE, -.8, z * Ways.SQUARE)
			var land := false
			for i in 25:
				land = land or level.inland(at + Vector3((i % 5) * Ways.SQUARE / 4, 0, (i / 5) * Ways.SQUARE / 4)) > -6.0
			if land:
				m.border_size = 2.0
				m.filter_baking_aabb = AABB(at - Vector3(2, 0, 2), Vector3(Ways.SQUARE + 4, 80, Ways.SQUARE + 4))
				todo.append(m)
	var job := WorkerThreadPool.add_group_task(func(i: int) -> void: NavigationServer3D.bake_from_source_geometry_data(todo[i], source), todo.size())
	WorkerThreadPool.wait_for_group_task_completion(job)
	var cut := await _only_joined(todo, level)
	var polygons := 0
	for m in todo:
		if m.get_polygon_count():
			polygons += m.get_polygon_count()
			ways.sections.append(m)
	ResourceSaver.save(ways, OUT, ResourceSaver.FLAG_COMPRESS)
	print("cut %d polygons nobody can walk to" % cut)
	print("built %d squares, %d polygons, %d kB, %.1f s" % [ways.sections.size(), polygons, FileAccess.get_file_as_bytes(OUT).size() / 1024, (Time.get_ticks_msec() - began) / 1000.0])
	get_tree().quit()


## Takes away roofs and the like. Looking for a way to them would mean trying the whole island first.
func _only_joined(all: Array[NavigationMesh], level: Level) -> int:
	var map := get_viewport().world_3d.navigation_map
	NavigationServer3D.map_set_cell_size(map, .1)
	for old in level.find_children("*", "NavigationRegion3D", true, false):
		old.free()  # the ways as they were
	for m in all:
		var r := NavigationRegion3D.new()
		r.navigation_mesh = m
		add_child(r)
	# The server joins the squares in the background: wait until it can find a way from the town to the woods.
	var far: Vector3 = level.names()[1][1]
	for i in 6000:
		await get_tree().physics_frame
		if i > 400 and i % 50 == 0 and not NavigationServer3D.map_get_path(map, level.names()[0][1], far, false).is_empty():
			break
	print("%d regions" % NavigationServer3D.map_get_regions(map).size())
	var town: Vector3 = level.names()[0][1]
	var ask := NavigationPathQueryParameters3D.new()
	ask.map = map
	ask.start_position = town
	ask.path_search_max_polygons = 0  # all of them
	var answer := NavigationPathQueryResult3D.new()
	var cut := 0
	for m in all:
		var at := m.vertices
		var part := range(m.get_polygon_count())  # each polygon's piece, named after one of its polygons
		var find := func(i: int) -> int:
			while part[i] != i:
				i = part[i]
			return i
		var first := {}
		for i in part.size():
			for v in m.get_polygon(i):
				if first.has(v):
					part[find.call(i)] = find.call(first[v])
				first[v] = i
		var joined := {}
		var keep: Array[PackedInt32Array] = []
		for i in part.size():
			var piece: int = find.call(i)
			if not joined.has(piece):
				var middle := Vector3.ZERO
				for v in m.get_polygon(i):
					middle += at[v] / m.get_polygon(i).size()
				ask.target_position = middle
				NavigationServer3D.query_path(ask, answer)
				var path := answer.path
				joined[piece] = path.size() > 0 and path[-1].distance_to(middle) < .3
			if joined[piece]:
				keep.append(m.get_polygon(i))
		cut += part.size() - keep.size()
		m.clear_polygons()
		for p in keep:
			m.add_polygon(p)
	return cut


func _plan() -> NavigationMesh:
	var nav := NavigationMesh.new()
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav.geometry_collision_mask = Soldier.LAYER_WORLD
	nav.cell_size = .1
	nav.cell_height = .1
	nav.agent_radius = .4
	nav.agent_height = 1.8
	nav.agent_max_climb = .3
	nav.agent_max_slope = 44
	nav.edge_max_error = 1.6
	nav.region_min_size = 12
	nav.region_merge_size = 120
	nav.edge_max_length = 40.0
	nav.detail_sample_max_error = 3.0  # with 1 there are twice as many polygons
	return nav
