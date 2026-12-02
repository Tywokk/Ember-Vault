extends StaticBody2D


func _on_approach_body_entered(body: Node2D) -> void:
	if body is CharacterBody2D:
		$Sprite2D.region_rect.position.x = 80
		$Blocker.set_deferred("disabled", true)
		$Approach.set_deferred("monitoring", false)
