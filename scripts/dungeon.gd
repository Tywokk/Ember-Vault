extends Node2D

const WALL := Vector2i(2, 0)
const BRAZIER := Vector2i(4, 1)
const CHEST := Vector2i(19, 25)
const CRATE := Vector2i(18, 26)
const COLUMN := Vector2i(5, 5)
const MAP_SIZE := Vector2i(50, 29)
const DOOR := preload("res://scenes/door.tscn")
const BOLT := preload("res://scenes/mage_bolt.tscn")
const SWING_DURATION := 0.19
const SWING_ARC := 0.85
const NOVA_DURATION := 0.18
const NOVA_RADIUS := 96.0

@onready var walls: TileMapLayer = $WallsAndProps
@onready var floor_layer: TileMapLayer = $Floor
@onready var player: CharacterBody2D = $Player
@onready var seal: Sprite2D = $Seal
@onready var exit_gate: Sprite2D = $Exit
@onready var objective: Label = $HUD/Objective
@onready var result: PanelContainer = $HUD/Result
@onready var skeleton: CharacterBody2D = $Enemies/Skeleton
@onready var sword: Sprite2D = $Player/Sword

var has_seal := false
var health := 3
var nova_cooldown := 0.0
var swing_angle := 0.0
var swing_elapsed := SWING_DURATION
var swing_hits: Array[Node] = []
var blade := RectangleShape2D.new()
var nova_elapsed := NOVA_DURATION
var nova_origin := Vector2.ZERO
var nova_feet := Vector2.ZERO
var nova_hits: Array[Node] = []
var wave := CircleShape2D.new()
var attack_cooldown := 0.0
var attack_buffer := 0.0
var hurt_cooldown := 0.0



func _ready() -> void:
	blade.size = Vector2(12, 30)
	for enemy in $Enemies.get_children():
		enemy.struck_player.connect(take_damage)
		enemy.cast_bolt.connect(spawn_bolt)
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
	skeleton.reset_at(seal.global_position + Vector2(-64, 0))
	$Enemies/Imp.reset_at(cell_center(Vector2i(9, middle + 4)))
	$Enemies/Mage.reset_at(cell_center(Vector2i(25, 5)))
	$Enemies/NorthernImp.reset_at(cell_center(Vector2i(39, middle - 3)))
	$Potion.position = cell_center(Vector2i(24, middle + 5))
	$Potion.show()
	for bolt in $Bolts.get_children():
		$Bolts.remove_child(bolt)
		bolt.queue_free()
	health = 3
	attack_cooldown = 0.0
	attack_buffer = 0.0
	swing_elapsed = SWING_DURATION
	nova_elapsed = NOVA_DURATION
	swing_hits.clear()
	nova_hits.clear()
	hurt_cooldown = 0.0
	nova_cooldown = 0.0
	player.dash_cooldown = 0.0
	player.dash_time = 0.0
	$HUD/Abilities.show()
	exit_gate.region_rect.position.x = 32
	sword.hide()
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
	if not has_seal and near_seal and skeleton.hp == 0:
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
	elif skeleton.hp > 0 and player.global_position.distance_to(skeleton.global_position) < 145.0:
		objective.text = "Печать охраняет скелет. Пробел — удар"
	else:
		objective.text = "Найди золотую печать в восточном крыле"


func update_combat(delta: float) -> void:
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	hurt_cooldown = maxf(0.0, hurt_cooldown - delta)
	nova_cooldown = maxf(0.0, nova_cooldown - delta)
	var dash_label := cooldown_label(player.dash_cooldown)
	var nova_label := cooldown_label(nova_cooldown)
	$HUD/Abilities.text = "Shift · Рывок %s     Q · Вихрь %s" % [dash_label, nova_label]
	player.sprite.modulate = Color.SALMON if hurt_cooldown > 0.65 else Color.WHITE
	if hurt_cooldown > 0.0:
		player.sprite.modulate.a = 0.65 + 0.2 * cos(hurt_cooldown * 32.0)
	if player.dash_time > 0.0:
		player.sprite.modulate = Color.AQUAMARINE

	var nova := Input.is_action_just_pressed(&"nova") and nova_cooldown == 0.0
	attack_buffer = maxf(0.0, attack_buffer - delta)
	if Input.is_action_just_pressed(&"attack"):
		attack_buffer = 0.1
	var slash := attack_cooldown == 0.0 and (Input.is_action_pressed(&"attack") or attack_buffer > 0.0)
	if nova:
		nova_cooldown = 4.0
		nova_elapsed = 0.0
		nova_origin = player.hurtbox.global_position
		nova_feet = player.global_position
		nova_hits.clear()
		show_embers()
	if slash:
		attack_buffer = 0.0
		swing_angle = player.facing.angle()
		swing_elapsed = 0.0
		swing_hits.clear()
		attack_cooldown = 0.35
	sword.visible = swing_elapsed < SWING_DURATION
	if sword.visible:
		update_swing(delta)
	if nova_elapsed < NOVA_DURATION:
		nova_elapsed = minf(nova_elapsed + delta, NOVA_DURATION)
		wave.radius = NOVA_RADIUS * nova_elapsed / NOVA_DURATION
		for enemy in $Enemies.get_children():
			if enemy.hp == 0 or enemy in nova_hits:
				continue
			var target: CollisionShape2D = enemy.hurtbox
			if wave.collide(Transform2D(0.0, nova_origin), target.shape, target.global_transform) and enemy.sees(nova_feet):
				nova_hits.append(enemy)
				enemy.hit(2, nova_feet.direction_to(enemy.global_position))
	for enemy in $Enemies.get_children():
		enemy.advance(player, delta)
	update_bolts(delta)
	if health > 0 and health < 3 and $Potion.visible and player.position.distance_to($Potion.position) < 24:
		health += 1
		$Potion.hide()
		update_hearts()


func cell_center(cell: Vector2i) -> Vector2:
	return walls.to_global(walls.map_to_local(cell))


func update_swing(delta: float) -> void:
	var previous := swing_elapsed
	swing_elapsed = minf(swing_elapsed + delta, SWING_DURATION)
	var start := swing_angle + lerpf(-SWING_ARC, SWING_ARC, previous / SWING_DURATION)
	var end := swing_angle + lerpf(-SWING_ARC, SWING_ARC, swing_elapsed / SWING_DURATION)
	var steps := maxi(1, ceili((end - start) / 0.12))
	for sample in range(steps + 1):
		var angle := lerpf(start, end, float(sample) / steps)
		sword.position = Vector2(0, -12) + Vector2.from_angle(angle) * 22.0
		sword.rotation = angle + PI / 2.0
		# The atlas is displayed at 2x. The blade shape already uses world pixels.
		var strike := Transform2D(sword.global_rotation, sword.global_position)
		for enemy in $Enemies.get_children():
			if enemy.hp == 0 or enemy in swing_hits:
				continue
			var target: CollisionShape2D = enemy.hurtbox
			if blade.collide(strike, target.shape, target.global_transform) and enemy.sees(player.global_position):
				swing_hits.append(enemy)
				enemy.hit(1, player.global_position.direction_to(enemy.global_position))


func cooldown_label(seconds: float) -> String:
	return "(%d с)" % ceili(seconds) if seconds > 0.0 else "✓"


func take_damage() -> void:
	if hurt_cooldown > 0.0 or player.dash_time > 0.0:
		return
	hurt_cooldown = 0.85
	health = maxi(0, health - 1)
	update_hearts()


func ember_sprite() -> Sprite2D:
	var ember := Sprite2D.new()
	ember.texture = seal.texture
	ember.region_enabled = true
	ember.region_rect = Rect2(288, 384, 10, 9)
	ember.modulate = Color.CORAL
	ember.scale = Vector2(1.5, 1.5)
	return ember


func show_embers() -> void:
	for index in 12:
		var ember := ember_sprite()
		add_child(ember)
		ember.global_position = nova_origin
		var end := ember.position + Vector2.from_angle(index * TAU / 12) * NOVA_RADIUS
		var tween := ember.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		tween.tween_property(ember, "position", end, NOVA_DURATION)
		tween.parallel().tween_property(ember, "modulate:a", 0.0, 0.24)
		tween.tween_callback(ember.queue_free)


func spawn_bolt(origin: Vector2, direction: Vector2) -> void:
	var bolt := BOLT.instantiate() as ShapeCast2D
	$Bolts.add_child(bolt)
	bolt.global_position = origin
	bolt.rotation = direction.angle()


func update_bolts(delta: float) -> void:
	for bolt: ShapeCast2D in $Bolts.get_children():
		bolt.target_position = Vector2.RIGHT * 200.0 * delta
		bolt.force_shapecast_update()
		if not bolt.is_colliding():
			bolt.global_position = bolt.to_global(bolt.target_position)
			continue
		var hit_player := true
		for index in bolt.get_collision_count():
			if bolt.get_collider(index) != player.hurtbox.get_parent():
				hit_player = false
		if hit_player:
			take_damage()
		bolt.queue_free()


func update_hearts() -> void:
	for heart: Sprite2D in $HUD/Health.get_children():
		heart.region_rect.position.x = 288 if heart.get_index() < health else 320


func finish_run(message: String) -> void:
	player.set_physics_process(false)
	player.get_node("Knight").play(&"idle")
	sword.hide()
	objective.hide()
	$HUD/Abilities.hide()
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
