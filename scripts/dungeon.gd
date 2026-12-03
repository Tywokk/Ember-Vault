extends Node2D

const WALL := Vector2i(2, 0)
const BRAZIER := Vector2i(4, 1)
const CHEST := Vector2i(19, 25)
const OPEN_CHEST := Vector2i(21, 25)
enum Weapon { SWORD, DAGGER, HAMMER }
const WEAPON_NAMES := ["Меч", "Кинжал", "Молот"]
const WEAPON_REGIONS := [Rect2(304, 8, 16, 18), Rect2(288, 9, 16, 15), Rect2(304, 38, 16, 26)]
var weapons: Array[int] = [Weapon.SWORD]
var equipped := Weapon.SWORD
var chest_loot: Dictionary[Vector2i, int] = {}
const FLASK := -1
const KNIVES := -2
const THROWING_KNIFE := preload("res://scenes/throwing_knife.tscn")
const KNIFE_RANGE := 270.0
var knife_count := 0
var knives_in_flight: Array[ShapeCast2D] = []
var has_flask := false
var notice_time := 0.0
const CRATE := Vector2i(18, 26)
const COLUMN := Vector2i(5, 5)
const MAP_SIZE := Vector2i(50, 29)
const DOOR := preload("res://scenes/door.tscn")
const ENEMY := preload("res://scenes/enemy.tscn")
const RELICS := ["Точильный камень · +1 к урону оружия", "Искра горнила · вихрь каждые 5,5 с", "Сапоги гонца · рывок каждые 0,9 с", "Руна стали · на 25% короче пауза между ударами"]
var rooms: Array[Rect2i] = []
var relics: Array[int] = []
var offers: Array[int] = []
var kills := 0
const FLOOR_NAMES := ["Старые казармы", "Зольные катакомбы", "Сердце горнила"]
const FLOOR_TINTS := [Color("#f3efe5"), Color("#c4d8eb"), Color("#f4c4ab")]
const SWING_SOUND := preload("res://assets/audio/swing.wav")
const HIT_SOUND := preload("res://assets/audio/impact.wav")
const HURT_SOUND := preload("res://assets/audio/hurt.wav")
const NOVA_SOUND := preload("res://assets/audio/nova.wav")
const CHIME := preload("res://assets/audio/chime.wav")
const DASH_SOUND := preload("res://assets/audio/dash.wav")
var depth := 1
var sword_damage := 1
var sword_delay := 0.35
var nova_delay := 8.0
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
const MAX_ARMOR := 2
const ARMOR_DELAY := 7.0
const ARMOR_CHARGE_TIME := 3.5
var armor := MAX_ARMOR
var armor_wait := 0.0
var armor_charge := 0.0
var armor_hit := false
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
	player.dashed.connect(func(): play_sound(DASH_SOUND, -15))
	var shimmer := seal.create_tween().set_loops()
	shimmer.tween_property(seal, "modulate", Color(1.3, 1.15, 0.75), 0.65)
	shimmer.tween_property(seal, "modulate", Color.WHITE, 0.65)
	for enemy in $Enemies.get_children():
		connect_enemy(enemy)
	%FirstRelic.pressed.connect(choose_relic.bind(0))
	%SecondRelic.pressed.connect(choose_relic.bind(1))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	generate(rng)


func generate(rng: RandomNumberGenerator) -> void:
	rooms.clear()
	chest_loot.clear()
	for knife in knives_in_flight:
		knife.queue_free()
	knives_in_flight.clear()
	notice_time = 0.0
	%LootNotice.hide()
	for extra in $Enemies.get_children():
		if extra.is_in_group(&"room_enemy"):
			$Enemies.remove_child(extra)
			extra.queue_free()
	floor_layer.modulate = FLOOR_TINTS[depth - 1]
	walls.modulate = FLOOR_TINTS[depth - 1]
	update_progress()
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
	populate_rooms(rng)
	for bolt in $Bolts.get_children():
		$Bolts.remove_child(bolt)
		bolt.queue_free()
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
	$HUD/GearPanel.show()
	update_armor_display()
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
	notice_time = maxf(0.0, notice_time - delta)
	%LootNotice.visible = notice_time > 0.0
	if Input.is_action_just_pressed(&"cycle_weapon") and weapons.size() > 1:
		equip(weapons[(weapons.find(equipped) + 1) % weapons.size()])
	update_combat(delta)
	if health == 0:
		finish_run("Рыцарь пал в подземелье")
		return
	var near_seal := player.global_position.distance_to(seal.global_position) < 24
	if not has_seal and near_seal and skeleton.hp == 0:
		has_seal = true
		play_sound(CHIME, -12)
		sparks(seal.global_position, Color.GOLD)
		seal.hide()

	var near_gate := player.global_position.distance_to(exit_gate.global_position) < 45
	if near_gate and has_seal:
		objective.text = "E — открыть северные ворота"
		if not Input.is_action_just_pressed(&"interact"):
			return
		exit_gate.region_rect.position.x = 80
		play_sound(CHIME, -9)
		if depth == FLOOR_NAMES.size():
			finish_run("Ты выбрался из хранилища!")
		else:
			offer_relics()
	elif near_gate:
		objective.text = "Ворота заперты. Печать в восточном крыле"
	elif interact_with_chest():
		return
	elif has_seal:
		objective.text = "Печать у тебя. Иди к северным воротам"
	elif skeleton.hp > 0 and player.global_position.distance_to(skeleton.global_position) < 145.0:
		objective.text = "Печать охраняет скелет. ЛКМ — удар"
	else:
		objective.text = "Найди золотую печать в восточном крыле"


func update_combat(delta: float) -> void:
	recharge_armor(delta)
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	hurt_cooldown = maxf(0.0, hurt_cooldown - delta)
	nova_cooldown = maxf(0.0, nova_cooldown - delta)
	var dash_label := cooldown_label(player.dash_cooldown)
	var nova_label := cooldown_label(nova_cooldown)
	$HUD/Abilities.text = "Shift · Рывок %s     Q · Вихрь %s" % [dash_label, nova_label]
	player.sprite.modulate = Color.WHITE
	if hurt_cooldown > 0.65:
		player.sprite.modulate = Color.SKY_BLUE if armor_hit else Color.SALMON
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
		play_sound(NOVA_SOUND, -10)
		nova_cooldown = nova_delay
		nova_elapsed = 0.0
		nova_origin = player.hurtbox.global_position
		nova_feet = player.global_position
		nova_hits.clear()
		show_embers()
	if knife_count > 0 and Input.is_action_just_pressed(&"throw_knife"):
		throw_knife()
	advance_knives(delta)
	if slash:
		play_sound(SWING_SOUND, -17)
		attack_buffer = 0.0
		swing_angle = player.facing.angle()
		swing_elapsed = 0.0
		swing_hits.clear()
		attack_cooldown = sword_delay * [1.0, 0.75, 1.65][equipped]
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
		play_sound(CHIME, -13)
		sparks(player.hurtbox.global_position, Color.PALE_GREEN)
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
		var reach: float = [22.0, 17.0, 27.0][equipped]
		sword.position = Vector2(0, -12) + Vector2.from_angle(angle) * reach
		sword.rotation = angle + PI / 2.0
		# The atlas is displayed at 2x. The blade shape already uses world pixels.
		var strike := Transform2D(sword.global_rotation, sword.global_position)
		for enemy in $Enemies.get_children():
			if enemy.hp == 0 or enemy in swing_hits:
				continue
			var target: CollisionShape2D = enemy.hurtbox
			if blade.collide(strike, target.shape, target.global_transform) and enemy.sees(player.global_position):
				swing_hits.append(enemy)
				play_sound(HIT_SOUND, -12)
				sparks(target.global_position, Color.WHEAT)
				enemy.hit(sword_damage + int(equipped == Weapon.HAMMER), player.global_position.direction_to(enemy.global_position))


func cooldown_label(seconds: float) -> String:
	return "(%d с)" % ceili(seconds) if seconds > 0.0 else "✓"


func take_damage() -> void:
	if hurt_cooldown > 0.0 or player.dash_time > 0.0:
		return
	hurt_cooldown = 0.85
	armor_wait = ARMOR_DELAY
	armor_charge = 0.0
	armor_hit = armor > 0
	if armor_hit:
		armor -= 1
		update_armor_display()
		play_sound(HIT_SOUND, -10)
		sparks(player.hurtbox.global_position, Color.SKY_BLUE)
		return
	update_armor_display()
	health = maxi(0, health - 1)
	if health == 0 and has_flask:
		has_flask = false
		health = 1
		announce("Запасной эликсир спас рыцаря")
		play_sound(CHIME, -12)
		update_progress()
	play_sound(HURT_SOUND, -9)
	sparks(player.hurtbox.global_position, Color.SALMON)
	update_hearts()


func ember_sprite() -> Sprite2D:
	var ember := Sprite2D.new()
	ember.texture = seal.texture
	ember.region_enabled = true
	ember.region_rect = Rect2(288, 384, 10, 9)
	ember.modulate = Color.CORAL
	ember.scale = Vector2(1.5, 1.5)
	return ember


func play_sound(stream: AudioStream, volume: float) -> void:
	var sound := AudioStreamPlayer.new()
	sound.process_mode = Node.PROCESS_MODE_ALWAYS
	sound.stream = stream
	sound.volume_db = volume
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()


func sparks(point: Vector2, tint: Color) -> void:
	for i in 5:
		var spark := ember_sprite()
		add_child(spark)
		spark.global_position = point
		spark.z_index = 2
		spark.modulate = tint
		spark.scale = Vector2.ONE * 0.8
		var offset := Vector2.from_angle(i * TAU / 5 + randf_range(-0.3, 0.3)) * randf_range(10, 24)
		var tween := spark.create_tween().set_parallel()
		tween.tween_property(spark, "position", spark.position + offset, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(spark, "modulate:a", 0.0, 0.2)
		tween.chain().tween_callback(spark.queue_free)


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


func throw_knife() -> void:
	knife_count -= 1
	update_progress()
	var knife := THROWING_KNIFE.instantiate() as ShapeCast2D
	add_child(knife)
	knife.global_position = player.global_position
	knife.rotation = knife_direction().angle()
	knife.get_node("Sprite").global_position += Vector2(0, -14)
	knife.get_node("Sprite").rotation = PI / 2
	knife.set_meta(&"range_left", KNIFE_RANGE)
	knives_in_flight.append(knife)
	play_sound(SWING_SOUND, -14)


func knife_direction() -> Vector2:
	var direction: Vector2 = player.facing
	var nearest_squared := KNIFE_RANGE * KNIFE_RANGE
	for enemy in $Enemies.get_children():
		if enemy.hp <= 0:
			continue
		var offset: Vector2 = enemy.global_position - player.global_position
		var distance_squared := offset.length_squared()
		if distance_squared <= nearest_squared and not offset.is_zero_approx() and enemy.sees(player.global_position):
			nearest_squared = distance_squared
			direction = offset.normalized()
	return direction


func advance_knives(delta: float) -> void:
	for i in range(knives_in_flight.size() - 1, -1, -1):
		var knife := knives_in_flight[i]
		var remaining: float = knife.get_meta(&"range_left")
		var step := minf(remaining, 460.0 * delta)
		knife.target_position = Vector2.RIGHT * step
		knife.force_shapecast_update()
		if knife.is_colliding():
			var target: Object = knife.get_collider(0)
			if target is CharacterBody2D and target.hp > 0:
				target.hit(1, Vector2.from_angle(knife.rotation))
				target.recovery = 1.0
				sparks(target.hurtbox.global_position, Color.WHEAT)
				play_sound(HIT_SOUND, -12)
		else:
			knife.global_position = knife.to_global(knife.target_position)
			if step < remaining:
				knife.set_meta(&"range_left", remaining - step)
				continue
		knives_in_flight.remove_at(i)
		knife.queue_free()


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


func recharge_armor(delta: float) -> void:
	if armor == MAX_ARMOR:
		return
	var waiting := minf(armor_wait, delta)
	armor_wait -= waiting
	armor_charge += delta - waiting
	while armor_charge >= ARMOR_CHARGE_TIME and armor < MAX_ARMOR:
		armor_charge -= ARMOR_CHARGE_TIME
		armor += 1
	if armor == MAX_ARMOR:
		armor_charge = 0.0
	update_armor_display()


func update_armor_display() -> void:
	%ArmorMeter.value = armor + armor_charge / ARMOR_CHARGE_TIME
	%ArmorText.text = "Броня   %d/%d" % [armor, MAX_ARMOR]
	if armor_wait > 0.0:
		%ArmorText.text += "   ·   %d с" % ceili(armor_wait)
	elif armor < MAX_ARMOR:
		%ArmorText.text += "   ↑"


func finish_run(message: String) -> void:
	player.set_physics_process(false)
	player.get_node("Knight").play(&"idle")
	sword.hide()
	objective.hide()
	$HUD/Abilities.hide()
	$HUD/GearPanel.hide()
	%Title.text = "%s\nЭтаж %d из %d   ·   Побеждено врагов: %d" % [message, depth, FLOOR_NAMES.size(), kills]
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
	var treasure_room: int = boundaries[rng.randi_range(0, boundaries.size() - 1)]

	for right: int in boundaries:
		rooms.append(Rect2i(left, top, right - left, bottom - top))
		var prop_cell := Vector2i(rng.randi_range(left + 2, right - 3), top + 2)
		var props := [CRATE, COLUMN, CHEST]
		var prop: Vector2i = CHEST if right == treasure_room else props[rng.randi_range(0, props.size() - 1)]
		walls.set_cell(prop_cell, 0, prop)
		if prop == CHEST:
			# Each floor has an armory in the north and a supply chest in the south.
			var loot := FLASK if right == treasure_room and top != interior.position.y else KNIVES
			if right == treasure_room and top == interior.position.y:
				var missing: Array[int] = []
				for weapon in [Weapon.DAGGER, Weapon.HAMMER]:
					if weapon not in weapons:
						missing.append(weapon)
				if not missing.is_empty():
					loot = missing[rng.randi_range(0, missing.size() - 1)]
			chest_loot[prop_cell] = loot
		if right < interior.end.x:
			var opening := rng.randi_range(top + 1, bottom - 3)
			for y in range(top, bottom):
				if y != opening and y != opening + 1:
					walls.set_cell(Vector2i(right, y), 0, WALL)
		left = right + 1


func connect_enemy(enemy: CharacterBody2D) -> void:
	enemy.struck_player.connect(take_damage)
	enemy.cast_bolt.connect(spawn_bolt)
	enemy.defeated.connect(on_enemy_defeated)


func populate_rooms(rng: RandomNumberGenerator) -> void:
	for room in rooms:
		var candidates: Array[Vector2i] = []
		for y in range(room.position.y + 2, room.end.y - 2):
			for x in range(room.position.x + 2, room.end.x - 2):
				var cell := Vector2i(x, y)
				var point := cell_center(cell)
				if walls.get_cell_source_id(cell) == -1 and point.distance_to(player.global_position) > 250 and point.distance_to($Potion.position) > 48 and point.distance_to(seal.position) > 64:
					candidates.append(cell)
		var count := rng.randi_range(2, 3) if depth == 1 else rng.randi_range(depth + 1, depth + 2)
		var has_mage := false
		for resident in $Enemies.get_children():
			if room.has_point(walls.local_to_map(walls.to_local(resident.position))):
				count -= 1
				has_mage = has_mage or resident.kind == 2
		while count > 0 and not candidates.is_empty():
			var point := cell_center(candidates.pop_at(rng.randi_range(0, candidates.size() - 1)))
			var crowded := false
			for other in $Enemies.get_children():
				if point.distance_to(other.position) < 90:
					crowded = true
					break
			if crowded:
				continue
			var enemy := ENEMY.instantiate()
			enemy.kind = rng.randi_range(0, 1 if has_mage or depth == 1 else 2)
			has_mage = has_mage or enemy.kind == 2
			$Enemies.add_child(enemy)
			enemy.add_to_group(&"room_enemy")
			connect_enemy(enemy)
			enemy.reset_at(point)
			count -= 1


func on_enemy_defeated() -> void:
	kills += 1


func update_progress() -> void:
	var weapon_hint := WEAPON_NAMES[equipped] as String
	if weapons.size() > 1:
		weapon_hint += " [R]"
	%WeaponName.text = weapon_hint
	%WeaponIcon.region_rect = WEAPON_REGIONS[equipped]
	%WeaponIcon.scale = Vector2.ONE * (1.5 if equipped == Weapon.HAMMER else 2.0)
	%FlaskIcon.visible = has_flask
	%KnifeStock.text = "F  ·  Ножи ×%d" % knife_count
	%KnifeStock.visible = knife_count > 0
	%Progress.text = "%d/%d   ·   %s   ·   Реликвии: %d" % [depth, FLOOR_NAMES.size(), FLOOR_NAMES[depth - 1], relics.size()]


func interact_with_chest() -> bool:
	for cell in chest_loot:
		var point := cell_center(cell)
		if player.global_position.distance_to(point) > 44:
			continue
		var loot: int = chest_loot[cell]
		if loot == FLASK and has_flask:
			loot = KNIVES
		objective.text = "E — открыть сундук"
		if Input.is_action_just_pressed(&"interact"):
			chest_loot.erase(cell)
			walls.set_cell(cell, 0, OPEN_CHEST)
			if loot == FLASK:
				has_flask = true
				announce("Запасной эликсир защитит от смертельного удара")
				update_progress()
			elif loot == KNIVES:
				knife_count += 2
				announce("Два метательных ножа   ·   F — бросить")
				update_progress()
			else:
				weapons.append(loot)
				knife_count += 1
				equip(loot)
				announce("%s и метательный нож   ·   R — сменить оружие" % WEAPON_NAMES[loot])
			play_sound(CHIME, -10)
			sparks(point, Color.GOLD)
		return true
	return false


func equip(weapon: Weapon) -> void:
	equipped = weapon
	swing_elapsed = SWING_DURATION
	sword.hide()
	sword.region_rect = WEAPON_REGIONS[weapon]
	blade.size = [Vector2(12, 30), Vector2(8, 23), Vector2(16, 48)][weapon]
	update_progress()


func announce(message: String) -> void:
	%LootNotice.text = message
	notice_time = 2.4
	%LootNotice.show()


func offer_relics() -> void:
	%RewardHeading.text = "Этаж %d пройден" % depth
	offers.clear()
	for index in RELICS.size():
		if index not in relics:
			offers.append(index)
	offers.shuffle()
	%FirstRelic.text = RELICS[offers[0]]
	%SecondRelic.visible = offers.size() > 1
	if offers.size() > 1:
		%SecondRelic.text = RELICS[offers[1]]
	get_tree().paused = true
	%Reward.show()
	%FirstRelic.grab_focus()


func choose_relic(slot: int) -> void:
	if not %Reward.visible:
		return
	var id := offers[slot]
	relics.append(id)
	match id:
		0: sword_damage = 2
		1: nova_delay = 5.5
		2: player.dash_recharge = 0.9
		3: sword_delay = 0.2625
	depth += 1
	health = mini(3, health + 1)
	%Reward.hide()
	get_tree().paused = false
	generate(RandomNumberGenerator.new())
