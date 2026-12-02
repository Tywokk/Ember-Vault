extends Node2D

const WALL := Vector2i(2, 0)
const BRAZIER := Vector2i(4, 1)
const CHEST := Vector2i(19, 25)
const CRATE := Vector2i(18, 26)
const COLUMN := Vector2i(5, 5)
const MAP_SIZE := Vector2i(50, 29)
const DOOR := preload("res://scenes/door.tscn")

@onready var walls: TileMapLayer = $WallsAndProps
@onready var floor_layer: TileMapLayer = $Floor
@onready var player: CharacterBody2D = $Player


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	generate(rng)


func generate(rng: RandomNumberGenerator) -> void:
	var interior := Rect2i(Vector2i.ZERO, MAP_SIZE).grow(-1)
	walls.clear()
	for door in $Doors.get_children():
		$Doors.remove_child(door)
		door.queue_free()
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			var cell := Vector2i(x, y)
			var variation := rng.randi_range(0, 15)
			var tile_x := 1
			if variation < 3:
				tile_x = 2 + variation % 2
			floor_layer.set_cell(cell, 0, Vector2i(tile_x, 4))
			if not interior.has_point(cell):
				walls.set_cell(cell, 0, WALL)

	var middle := rng.randi_range(12, 16)
	var passages := [rng.randi_range(5, 9), rng.randi_range(40, 43)]
	for x in range(interior.position.x, interior.end.x):
		if not passages.has(x) and not passages.has(x - 1):
			var tile := BRAZIER if passages.has(x + 1) or passages.has(x - 2) else WALL
			walls.set_cell(Vector2i(x, middle), 0, tile)
	for passage: int in passages:
		var door := DOOR.instantiate() as StaticBody2D
		$Doors.add_child(door)
		door.global_position = walls.to_global(walls.map_to_local(Vector2i(passage, middle)) + Vector2(8, 8))

	build_row(interior, interior.position.y, middle, rng)
	build_row(interior, middle + 1, interior.end.y, rng)
	var start := Vector2i(interior.position.x + 3, interior.end.y - 2)
	player.global_position = walls.to_global(walls.map_to_local(start))
	var camera: Camera2D = player.get_node("Camera2D")
	camera.limit_left = int(walls.position.x)
	camera.limit_top = int(walls.position.y)
	camera.limit_right = camera.limit_left + MAP_SIZE.x * 32
	camera.limit_bottom = camera.limit_top + MAP_SIZE.y * 32
	camera.reset_smoothing()


func build_row(interior: Rect2i, top: int, bottom: int, rng: RandomNumberGenerator) -> void:
	var left := interior.position.x
	var boundaries := [left + rng.randi_range(13, 17)]
	if rng.randf() < 0.75:
		boundaries.append(interior.end.x - rng.randi_range(13, 17))
	boundaries.append(interior.end.x)

	for right: int in boundaries:
		var prop_cell := Vector2i(rng.randi_range(left + 2, right - 3), top + 2)
		var props := [CRATE, COLUMN, CHEST]
		walls.set_cell(prop_cell, 0, props[rng.randi_range(0, props.size() - 1)])
		if right < interior.end.x:
			var opening := rng.randi_range(top + 1, bottom - 3)
			for y in range(top, bottom):
				if y != opening and y != opening + 1:
					walls.set_cell(Vector2i(right, y), 0, WALL)
		left = right + 1
