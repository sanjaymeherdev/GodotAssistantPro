@tool
extends EditorPlugin

var _window:               Window
var _panel:                Control   # plugin_m instance (tool window)
var _bottom_panel:         Control   # relay_panel instance (bottom panel)
var _bottom_panel_button:  Button

func _enter_tree() -> void:
	print("🚀 GodotAssistant - Initializing...")

	# ── Tool window (plugin_m.tscn) ───────────────────────────────────────────
	var scene = load("res://addons/godotassistantpro/plugin_m.tscn")
	_panel = scene.instantiate()

	_window = Window.new()
	_window.title = "Godot Assistant"
	_window.size = Vector2i(1100, 750)
	_window.wrap_controls = true
	_window.exclusive = false
	_window.visible = false
	_window.close_requested.connect(_on_close_requested)
	_window.add_child(_panel)
	EditorInterface.get_base_control().add_child(_window)
	add_tool_menu_item("Godot Assistant", _open_window)

	# ── Bottom panel (relay_panel.gd) ─────────────────────────────────────────
	_bottom_panel = preload("res://addons/godotassistantpro/relay_panel.gd").new()
	_bottom_panel.name = "GodotAssistant"
	_bottom_panel_button = add_control_to_bottom_panel(_bottom_panel, "AI Assistant")

	# ── Link them together so they share state without polling ────────────────
	# Wait one frame so both panels have finished _ready()
	await get_tree().process_frame
	_bottom_panel.set_tool_panel(_panel)
	_panel.set_relay_panel(_bottom_panel)

	print("🚀 GodotAssistant - Ready")

func _exit_tree() -> void:
	remove_tool_menu_item("Godot Assistant")
	if _window:
		_window.queue_free()
	if _bottom_panel:
		remove_control_from_bottom_panel(_bottom_panel)
		_bottom_panel.queue_free()
	print("🔌 GodotAssistant - Shut down.")

func _open_window() -> void:
	if _window:
		_window.popup_centered()

func _on_close_requested() -> void:
	_window.visible = false
