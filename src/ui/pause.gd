extends CanvasLayer
## Pause menu: the pause action freezes the tree and opens it; ui_cancel or
## Resume closes it. Runs while paused.

var menu: Menu


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS


func _unhandled_input(event: InputEvent) -> void:
	if menu == null and event.is_action_pressed("pause") and not get_tree().paused:
		get_viewport().set_input_as_handled()
		open()


func is_open() -> bool:
	return menu != null


func open() -> void:
	get_tree().paused = true
	menu = Menu.new()
	add_child(menu)
	menu.backed_out.connect(resume)
	var has_save := FileAccess.file_exists(SaveSystem.path_for("quick"))
	menu.push("Paused", [
		{"label": "Resume", "press": resume},
		{"label": "Save game", "press": func(): resume(); SaveSystem.save()},
		{"label": "Load game", "press": func(): resume(); SaveSystem.load_slot(), "enabled": has_save},
		{"label": "Settings", "press": menu.push_settings},
		{"label": "Quit to title", "press": func(): resume(); Front.to_title(get_tree())},
	])


func resume() -> void:
	if menu == null:
		return
	menu.queue_free()
	menu = null
	get_tree().paused = false
