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
@onready var seal: Sprite2D = $Seal
@onready var exit_gate: Sprite2D = $Exit
@onready var objective: Label = $HUD/Objective
@onready var result: PanelContainer = $HUD/Result
@onready var skeleton: CharacterBody2D = $Skeleton
@onready var sword: Sprite2D = $Player/Sword

var has_seal := false
var health := 3
var skeleton_health := 2
var attack_cooldown := 0.0
var hurt_cooldown := 0.0
var windup := 0.0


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
	var seal_cell := Vector2i(rng.randi_range(43, 46), rng.randi_range(22, 25))
	seal.global_position = walls.to_global(walls.map_to_local(seal_cell))
	skeleton.global_position = seal.global_position + Vector2(-64, 0)
	skeleton.show()
	skeleton_health = 2
	health = 3
	attack_cooldown = 0.0
	hurt_cooldown = 0.0
	windup = 0.0
	skeleton.modulate = Color.WHITE
	exit_gate.region_rect.position.x = 32
	sword.hide()
	skeleton.collision_layer = 4
	update_hearts()
	exit_gate.global_position = walls.to_global(walls.map_to_local(Vector2i(5, 1)))
	has_seal = false
	seal.show()
	result.hide()
	objective.show()
	objective.text = "Найди золотую печать в восточном крыле"
	player.set_physics_process(true)


func _physics_process(delta: float) -> void:
	if result.visible:
		return
	update_combat(delta)
	if health == 0:
		finish_run("Рыцарь пал в подземелье")
		return
	var near_seal := player.global_position.distance_to(seal.global_position) < 24
	if not has_seal and near_seal and skeleton_health == 0:
		has_seal = true
		seal.hide()

	var near_gate := player.global_position.distance_to(exit_gate.global_position) < 45
	if near_gate and has_seal:
		objective.text = "E — открыть северные ворота"
		if not Input.is_action_just_pressed(&"interact"):
			return
		exit_gate.region_rect.position.x = 80
		finish_run("Ты выбрался из хранилища!")
	elif near_gate:
		objective.text = "Ворота заперты. Печать в восточном крыле"
	elif has_seal:
		objective.text = "Печать у тебя. Иди к северным воротам"
	elif skeleton_health > 0 and player.global_position.distance_to(skeleton.global_position) < 145.0:
		objective.text = "Печать охраняет скелет. Пробел — удар"
	else:
		objective.text = "Найди золотую печать в восточном крыле"


func update_combat(delta: float) -> void:
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	hurt_cooldown = maxf(0.0, hurt_cooldown - delta)
	player.sprite.modulate = Color.SALMON if hurt_cooldown > 0.65 else Color.WHITE
	sword.visible = attack_cooldown > 0.21
	var to_enemy := skeleton.global_position - player.global_position
	var distance := to_enemy.length()
	var clear_path := false
	if skeleton_health > 0 and distance < 145.0:
		var ray := PhysicsRayQueryParameters2D.create(player.global_position, skeleton.global_position, 1)
		clear_path = get_world_2d().direct_space_state.intersect_ray(ray).is_empty()

	if Input.is_action_pressed(&"attack") and attack_cooldown == 0.0:
		var direction: Vector2 = player.facing
		var input_direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
		if input_direction != Vector2.ZERO:
			direction = input_direction
		attack_cooldown = 0.35
		sword.position = direction * 24.0 + Vector2(0, -12)
		sword.rotation = direction.angle() + PI / 2.0
		sword.show()
		if clear_path and distance < 52.0 and direction.dot(to_enemy.normalized()) > 0.15:
			skeleton_health -= 1
			skeleton.visible = skeleton_health > 0
			if skeleton_health == 0:
				skeleton.collision_layer = 0
			else:
				skeleton.move_and_collide(to_enemy.normalized() * 12.0)
				windup = 0.0
				skeleton.modulate = Color.WHITE
				return

	if not clear_path or distance > 25.0:
		windup = 0.0
		skeleton.modulate = Color.WHITE
	if not clear_path or skeleton_health == 0:
		return
	if distance > 25.0:
		skeleton.get_node("Sprite").flip_h = to_enemy.x > 0.0
		skeleton.velocity = -to_enemy.normalized() * 95.0
		skeleton.move_and_slide()
	elif hurt_cooldown == 0.0:
		windup += delta
		skeleton.modulate = Color.CORAL
		if windup < 0.32:
			return
		windup = 0.0
		skeleton.modulate = Color.WHITE
		hurt_cooldown = 0.85
		health -= 1
		update_hearts()


func update_hearts() -> void:
	for heart: Sprite2D in $HUD/Health.get_children():
		heart.region_rect.position.x = 288 if heart.get_index() < health else 320


func finish_run(message: String) -> void:
	player.set_physics_process(false)
	player.get_node("Knight").play(&"idle")
	sword.hide()
	objective.hide()
	%Title.text = message
	result.show()
	%Restart.grab_focus()


func _restart() -> void:
	get_tree().reload_current_scene()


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
