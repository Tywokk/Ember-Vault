extends CharacterBody2D

signal dashed

const MOVE_SPEED := 190.0
var facing := Vector2.RIGHT
var dash_time := 0.0
var dash_cooldown := 0.0
var dash_recharge := 1.5
var dash_direction := Vector2.RIGHT

@onready var sprite: AnimatedSprite2D = $Knight
@onready var hurtbox: CollisionShape2D = $Hurtbox/Shape


func _physics_process(delta: float) -> void:
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	if direction != Vector2.ZERO:
		facing = direction
	dash_time = maxf(0.0, dash_time - delta)
	dash_cooldown = maxf(0.0, dash_cooldown - delta)
	if Input.is_action_just_pressed(&"dash") and dash_cooldown == 0.0:
		dash_direction = facing
		dash_time = 0.18
		dash_cooldown = dash_recharge
		dashed.emit()
	velocity = dash_direction * 520.0 if dash_time > 0.0 else direction * MOVE_SPEED
	move_and_slide()
	if get_real_velocity().length_squared() > 1.0:
		sprite.play(&"walk")
	else:
		sprite.play(&"idle")

	if not is_zero_approx(direction.x):
		sprite.flip_h = direction.x < 0.0
