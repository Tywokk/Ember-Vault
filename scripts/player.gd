extends CharacterBody2D

const MOVE_SPEED := 190.0

@onready var sprite: AnimatedSprite2D = $Knight


func _physics_process(_delta: float) -> void:
	var direction := Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	velocity = direction * MOVE_SPEED
	move_and_slide()
	if get_real_velocity().length_squared() > 1.0:
		sprite.play(&"walk")
	else:
		sprite.play(&"idle")

	if not is_zero_approx(direction.x):
		sprite.flip_h = direction.x < 0.0
