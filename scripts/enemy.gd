extends CharacterBody2D

enum Kind { SKELETON, IMP, MAGE }

signal struck_player
signal defeated
signal cast_bolt(origin: Vector2, direction: Vector2)

@export var kind: Kind
var hp: int
var recovery := 0.0
var windup := 0.0
var charge_left := 0.0
var aim := Vector2.RIGHT
var hit_flash := 0.0
var melee_shape := CircleShape2D.new()
@onready var hurtbox: CollisionShape2D = $Hurtbox/Shape


func reset_at(point: Vector2) -> void:
	global_position = point
	hp = 3 if kind == Kind.MAGE else 2
	windup = 0.0
	charge_left = 0.0
	recovery = 0.0
	hit_flash = 0.0
	melee_shape.radius = 15.0
	collision_layer = 4
	modulate = Color.WHITE
	show()
	var regions := [Rect2(368, 88, 16, 16), Rect2(368, 64, 16, 16), Rect2(128, 140, 16, 20)]
	$Sprite.region_rect = regions[kind]
	$Sprite.position.y = -regions[kind].size.y
	var body_height := [28.0, 24.0, 38.0]
	hurtbox.shape.height = body_height[kind]
	hurtbox.position.y = -hurtbox.shape.height * 0.5


func hit(damage: int, direction: Vector2) -> void:
	hp = maxi(0, hp - damage)
	windup = 0.0
	charge_left = 0.0
	recovery = 0.24
	hit_flash = 0.13
	modulate = Color.SALMON
	if hp == 0:
		hide()
		collision_layer = 0
		defeated.emit()
	else:
		move_and_collide(direction * 12.0)


func sees(target: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(global_position, target, 1)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func advance(player: CharacterBody2D, delta: float) -> void:
	if hp == 0:
		return
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta)
		if hit_flash == 0.0:
			modulate = Color.WHITE
	var toward := player.global_position - global_position
	var distance := toward.length()
	if charge_left > 0.0:
		charge_left -= delta
		var start := hurtbox.global_transform
		var from_feet := global_position
		var contact := move_and_collide(aim * 330.0 * delta)
		var target: CollisionShape2D = player.hurtbox
		var touched := hurtbox.shape.collide_with_motion(start, global_position - from_feet, target.shape, target.global_transform, Vector2.ZERO)
		var hit_player := (touched and sees(player.global_position)) or (contact and contact.get_collider() == player)
		if contact or hit_player:
			charge_left = 0.0
			if hit_player:
				struck_player.emit()
		if charge_left <= 0.0:
			recovery = 0.8
		return
	if recovery > 0.0:
		recovery -= delta
		return
	if windup > 0.0:
		windup -= delta
		if windup <= 0.0:
			modulate = Color.WHITE
			recovery = 0.95
			match kind:
				Kind.IMP: charge_left = 0.33
				Kind.MAGE: cast_bolt.emit(hurtbox.global_position, aim)
				Kind.SKELETON:
					var target: CollisionShape2D = player.hurtbox
					var strike := Transform2D(0.0, hurtbox.global_position + aim * 17.0)
					if melee_shape.collide(strike, target.shape, target.global_transform) and sees(player.global_position):
						struck_player.emit()
		return
	if distance > 240.0 or not sees(player.global_position):
		return
	aim = toward.normalized()
	if kind == Kind.MAGE:
		aim = hurtbox.global_position.direction_to(player.hurtbox.global_position)
	$Sprite.flip_h = aim.x < 0
	var reach := 26.0
	if kind == Kind.IMP:
		reach = 102.0
	elif kind == Kind.MAGE:
		reach = 205.0
	if distance > reach:
		velocity = aim * (130.0 if kind == Kind.IMP else 95.0)
		move_and_slide()
	else:
		windup = 0.34 if kind == Kind.SKELETON else 0.58
		modulate = Color.CORAL
