extends SceneTree
# Headless gameplay smoke test: starts a match, fires, hurts, pauses and wins.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var scn = load("res://main.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	await process_frame
	await physics_frame
	print("AUTOTEST start state=", scn.state)
	scn._start_game()
	await process_frame
	await physics_frame
	scn.player.fire_shot()
	await physics_frame
	scn.player.fire_shot()
	scn.player.take_damage(10.0)
	scn._pause_game()
	await process_frame
	scn._resume_game()
	await physics_frame
	scn.player.start_reload()
	await process_frame
	for e in scn.enemies:
		if e != null and is_instance_valid(e) and e.alive:
			e.take_damage(999.0, e.global_position, Vector3(1, 0, 0))
			await process_frame
	await process_frame
	await process_frame
	print("AUTOTEST end state=", scn.state, " killed=", scn.enemies_killed, " hp=", scn.player.health)
	quit(0)
