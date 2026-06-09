@tool
extends Control

# ========================================
# RELAY PANEL — Bottom panel
# Handles: Mode selection, provider, server, Groq key
# Does NOT handle AI prompting (use the Tool Window for that)
# ========================================

const CONFIG_PATH      = "res://addons/godotassistant/config.cfg"
const LOCAL_WS_PORT    = 9999
const JOB_TIMEOUT_MS   = 30000
const BOTFORGE_URL     = "https://aiagentbotsm.onrender.com/execute-js-direct"

# ── Shared static state (accessible across instances) ────────────────────────
static var relay_provider:     String = "claude"
static var is_relay_mode:      bool   = false
static var relay_is_connected: bool   = false
static var is_botforge_mode:   bool   = false
static var botforge_api_key:   String = ""

static var _server:      WebSocketMultiplayerPeer = null
static var _ext_peer_id: int        = 0
static var _pending:     Dictionary = {}
static var _job_counter: int        = 0

# ── Cached reference to the floating tool panel ──────────────────────────────
var _tool_panel: Object = null  # set by godotassistant.gd after both are created

const PROVIDERS = ["claude", "deepseek", "chatgpt", "gemini", "qwen", "kimi"]

static var PROVIDER_ACTION: Dictionary = {
	"claude":   "prompt",
	"deepseek": "prompt",
	"chatgpt":  "prompt",
	"gemini":   "prompt",
	"qwen":     "prompt",
	"kimi":     "prompt",
}

# ── UI node references (built in script, no TSCN needed for bottom panel) ────
var _mode_toggle:       OptionButton
var _relay_col:         VBoxContainer
var _provider_option:   OptionButton
var _connect_btn:       Button
var _status_label:      Label
var _port_label:        Label
var _groq_col:          VBoxContainer
var _groq_key_field:    LineEdit
var _botforge_col:      VBoxContainer
var _botforge_key_field: LineEdit
var _botforge_provider_option: OptionButton
var _fetch_output:      Label

# ========================================
# LIFECYCLE
# ========================================

func _ready() -> void:
	_build_ui()
	_load_config()
	_refresh_status()
	_update_mode_ui()
	if is_relay_mode:
		_start_server()
	add_to_group("relay_panel")
	var mode_str = "BotForge" if is_botforge_mode else ("Relay" if is_relay_mode else "Groq")
	print("[RelayPanel] Ready — mode=%s" % mode_str)

# ========================================
# UI BUILDER
# ========================================

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size = Vector2(0, 160)

	var vroot = VBoxContainer.new()
	vroot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vroot.add_theme_constant_override("separation", 6)
	add_child(vroot)

	# ── Row 1: Mode + Relay controls + Groq key ──────────────────────────────
	var row1 = HBoxContainer.new()
	row1.add_theme_constant_override("separation", 12)
	vroot.add_child(row1)

	# Mode column
	var mode_col = VBoxContainer.new()
	mode_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row1.add_child(mode_col)

	var mode_lbl = Label.new()
	mode_lbl.text = "AI Mode:"
	mode_col.add_child(mode_lbl)

	_mode_toggle = OptionButton.new()
	_mode_toggle.add_item("⚡ Groq (Direct API)")
	_mode_toggle.add_item("🔗 Relay (Browser Extension)")
	_mode_toggle.add_item("🤖 BotForge (HTTP)")
	_mode_toggle.custom_minimum_size.x = 200
	_mode_toggle.item_selected.connect(_on_mode_changed)
	mode_col.add_child(_mode_toggle)

	var refresh_btn = Button.new()
	refresh_btn.text = "🔄 Refresh Status"
	refresh_btn.pressed.connect(_on_refresh_pressed)
	mode_col.add_child(refresh_btn)

	# Relay column (shown only in relay mode)
	_relay_col = VBoxContainer.new()
	_relay_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(_relay_col)

	var prov_row = HBoxContainer.new()
	prov_row.add_theme_constant_override("separation", 8)
	_relay_col.add_child(prov_row)

	var prov_lbl = Label.new()
	prov_lbl.text = "Provider:"
	prov_row.add_child(prov_lbl)

	_provider_option = OptionButton.new()
	for p in PROVIDERS:
		_provider_option.add_item(p)
	_provider_option.item_selected.connect(_on_provider_changed)
	prov_row.add_child(_provider_option)

	_connect_btn = Button.new()
	_connect_btn.text = "Start Server"
	_connect_btn.pressed.connect(_on_connect_pressed)
	prov_row.add_child(_connect_btn)

	_status_label = Label.new()
	_status_label.text = "○ Server stopped"
	_status_label.add_theme_color_override("font_color", Color(0.8, 0.3, 0.3))
	prov_row.add_child(_status_label)

	_port_label = Label.new()
	_port_label.text = "Point extension relay URL to:  ws://localhost:%d" % LOCAL_WS_PORT
	_port_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
	_relay_col.add_child(_port_label)

	# Groq column (shown only in groq mode)
	_groq_col = VBoxContainer.new()
	_groq_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(_groq_col)

	var groq_title = Label.new()
	groq_title.text = "Groq API Key:"
	_groq_col.add_child(groq_title)

	var key_row = HBoxContainer.new()
	key_row.add_theme_constant_override("separation", 6)
	_groq_col.add_child(key_row)

	_groq_key_field = LineEdit.new()
	_groq_key_field.placeholder_text = "gsk_..."
	_groq_key_field.secret = true
	_groq_key_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key_row.add_child(_groq_key_field)

	var groq_save_btn = Button.new()
	groq_save_btn.text = "💾 Save Key"
	groq_save_btn.pressed.connect(_save_groq_key)
	key_row.add_child(groq_save_btn)

	# BotForge column (shown only in botforge mode)
	_botforge_col = VBoxContainer.new()
	_botforge_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(_botforge_col)

	var bf_title = Label.new()
	bf_title.text = "BotForge API Key:"
	_botforge_col.add_child(bf_title)

	var bf_key_row = HBoxContainer.new()
	bf_key_row.add_theme_constant_override("separation", 6)
	_botforge_col.add_child(bf_key_row)

	_botforge_key_field = LineEdit.new()
	_botforge_key_field.placeholder_text = "your-botforge-api-key"
	_botforge_key_field.secret = true
	_botforge_key_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bf_key_row.add_child(_botforge_key_field)

	var bf_save_btn = Button.new()
	bf_save_btn.text = "💾 Save Key"
	bf_save_btn.pressed.connect(_save_botforge_key)
	bf_key_row.add_child(bf_save_btn)

	var bf_prov_row = HBoxContainer.new()
	bf_prov_row.add_theme_constant_override("separation", 8)
	_botforge_col.add_child(bf_prov_row)

	var bf_prov_lbl = Label.new()
	bf_prov_lbl.text = "Provider:"
	bf_prov_row.add_child(bf_prov_lbl)

	_botforge_provider_option = OptionButton.new()
	for p in PROVIDERS:
		_botforge_provider_option.add_item(p)
	_botforge_provider_option.item_selected.connect(_on_botforge_provider_changed)
	bf_prov_row.add_child(_botforge_provider_option)

	# ── Row 2: Load active script utility ────────────────────────────────────
	vroot.add_child(HSeparator.new())

	var fetch_row = HBoxContainer.new()
	fetch_row.add_theme_constant_override("separation", 8)
	vroot.add_child(fetch_row)

	var fetch_btn = Button.new()
	fetch_btn.text = "📄 Copy Active Script to Clipboard"
	fetch_btn.pressed.connect(_fetch_active_script)
	fetch_row.add_child(fetch_btn)

	_fetch_output = Label.new()
	_fetch_output.text = "No file loaded"
	_fetch_output.clip_text = true
	_fetch_output.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fetch_row.add_child(_fetch_output)

	var hint = Label.new()
	hint.text = "💡 Open Tools → Godot Assistant for the AI panel"
	hint.add_theme_color_override("font_color", Color(0.5, 0.75, 0.9))
	vroot.add_child(hint)

# ========================================
# PUBLIC API (called by godotassistant.gd and plugin_m.gd)
# ========================================

func set_tool_panel(panel: Object) -> void:
	_tool_panel = panel
	print("[RelayPanel] Tool panel linked")

func is_relay_active() -> bool:
	return is_relay_mode

func is_botforge_active() -> bool:
	return is_botforge_mode

func get_relay_connection_status() -> bool:
	return relay_is_connected

# ========================================
# SERVER LIFECYCLE
# ========================================

func _start_server() -> void:
	if _server != null:
		print("[RelayPanel] Server already running on port %d" % LOCAL_WS_PORT)
		return

	_server = WebSocketMultiplayerPeer.new()
	var err = _server.create_server(LOCAL_WS_PORT)
	if err != OK:
		_server = null
		_set_status("✗ Port %d in use — try restarting editor" % LOCAL_WS_PORT, false)
		print("[RelayPanel] ERROR: Failed to start server (error %d)" % err)
		return

	_server.peer_connected.connect(_on_peer_connected)
	_server.peer_disconnected.connect(_on_peer_disconnected)
	set_process(true)
	_connect_btn.text = "Stop Server"
	_set_status("○ Waiting for extension...", false)
	print("[RelayPanel] WS server started on ws://localhost:%d" % LOCAL_WS_PORT)

func _stop_server() -> void:
	if _server:
		_server.close()
		_server = null
	_ext_peer_id = 0
	relay_is_connected = false
	set_process(false)
	_connect_btn.text = "Start Server"
	_set_status("○ Server stopped", false)
	print("[RelayPanel] WS server stopped")
	for job_id in _pending.keys():
		var entry = _pending[job_id]
		_pending.erase(job_id)
		entry["callback"].call(false, "", "Server stopped")
	_notify_tool_panel()

func _on_peer_connected(peer_id: int) -> void:
	_ext_peer_id = peer_id
	relay_is_connected = true
	_set_status("● Extension connected (peer %d)" % peer_id, true)
	_connect_btn.text = "Stop Server"
	print("[RelayPanel] Extension connected — peer_id=%d" % peer_id)
	_notify_tool_panel()

func _on_peer_disconnected(peer_id: int) -> void:
	print("[RelayPanel] Extension disconnected — peer_id=%d" % peer_id)
	if peer_id == _ext_peer_id:
		_ext_peer_id = 0
		relay_is_connected = false
		_set_status("○ Extension disconnected — waiting...", false)
		for job_id in _pending.keys():
			var entry = _pending[job_id]
			_pending.erase(job_id)
			entry["callback"].call(false, "", "Extension disconnected")
		_notify_tool_panel()

func _process(_delta: float) -> void:
	if not _server:
		return
	_server.poll()

	while _server.get_available_packet_count() > 0:
		var pkt  = _server.get_packet()
		var text = pkt.get_string_from_utf8()
		print("[RelayPanel] ← Received: %s" % text)
		_handle_message(text)

	var now = Time.get_ticks_msec()
	for job_id in _pending.keys():
		var entry = _pending[job_id]
		if now - entry["timestamp_ms"] > JOB_TIMEOUT_MS:
			print("[RelayPanel] ⏱ Job %s timed out" % job_id)
			_pending.erase(job_id)
			entry["callback"].call(false, "", "Timeout — extension did not respond in %ds" % (JOB_TIMEOUT_MS / 1000))

func _handle_message(text: String) -> void:
	var json = JSON.new()
	if json.parse(text) != OK:
		print("[RelayPanel] ERROR: Could not parse JSON: %s" % text)
		return
	var msg    = json.get_data()
	var job_id = msg.get("jobId", "")
	if job_id.is_empty() or not _pending.has(job_id):
		print("[RelayPanel] WARNING: Unknown jobId: '%s'" % job_id)
		return
	var entry = _pending[job_id]
	_pending.erase(job_id)
	entry["callback"].call(msg.get("success", false), msg.get("result", ""), msg.get("error", ""))

# ========================================
# PUBLIC RELAY SEND API
# ========================================

static func send_relay(provider: String, message: String, callback: Callable) -> void:
	var action = PROVIDER_ACTION.get(provider, "prompt")
	send_relay_custom(provider, action, message, callback)

static func send_relay_custom(provider: String, action: String, message: String, callback: Callable) -> void:
	if not relay_is_connected or _server == null or _ext_peer_id == 0:
		callback.call(false, "", "Extension not connected — start server and connect extension")
		return

	_job_counter += 1
	var job_id = "godot_%d" % _job_counter
	_pending[job_id] = { "callback": callback, "timestamp_ms": Time.get_ticks_msec() }

	var payload = JSON.stringify({
		"jobId":      job_id,
		"provider":   provider,
		"actionType": action,
		"params":     { "message": message }
	})

	print("[RelayPanel] → Sending job %s (provider=%s action=%s)" % [job_id, provider, action])
	var ws_peer: WebSocketPeer = _server.get_peer(_ext_peer_id)
	ws_peer.send_text(payload)

# ── BotForge HTTP send ────────────────────────────────────────────────────────
# Uses an HTTPRequest node — must be called on an instance, not statically.
func send_botforge(provider: String, message: String, callback: Callable) -> void:
	if botforge_api_key.is_empty():
		callback.call(false, "", "BotForge API key not set — add it in the bottom panel")
		return

	var http = HTTPRequest.new()
	add_child(http)

	var body = JSON.stringify({
		"runMode": "provider",
		"context": {
			"provider": provider,
			"command":  "prompt",
			"prompt":   message
		}
	})

	var headers = [
		"Content-Type: application/json",
		"x-api-key: " + botforge_api_key
	]

	print("[RelayPanel] → BotForge request (provider=%s)" % provider)
	var err = http.request(BOTFORGE_URL, headers, HTTPClient.METHOD_POST, body)
	if err != OK:
		http.queue_free()
		callback.call(false, "", "BotForge HTTP request failed (error %d)" % err)
		return

	http.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, resp_body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS:
			callback.call(false, "", "BotForge transport error: %d" % result)
			return
		if response_code != 200:
			callback.call(false, "", "BotForge API error %d" % response_code)
			return
		var json = JSON.new()
		if json.parse(resp_body.get_string_from_utf8()) != OK:
			callback.call(false, "", "BotForge returned invalid JSON")
			return
		var data = json.get_data()
		var output = data.get("result", data.get("output", ""))
		if output.is_empty():
			callback.call(false, "", "BotForge returned empty result")
			return
		print("[RelayPanel] ← BotForge result (%d chars)" % output.length())
		callback.call(true, output, "")
	)

# ========================================
# CONFIG
# ========================================

func _load_config() -> void:
	var cfg = ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	relay_provider    = cfg.get_value("relay", "relay_provider",    "claude")
	is_relay_mode     = cfg.get_value("relay", "is_relay_mode",     false)
	is_botforge_mode  = cfg.get_value("relay", "is_botforge_mode",  false)
	botforge_api_key  = cfg.get_value("keys",  "botforge_api_key",  "")

	# Only one mode active at a time
	if is_botforge_mode: is_relay_mode = false

	var pidx = PROVIDERS.find(relay_provider)
	if _provider_option and pidx >= 0:
		_provider_option.selected = pidx
	if _botforge_provider_option and pidx >= 0:
		_botforge_provider_option.selected = pidx
	if _mode_toggle:
		if is_botforge_mode:
			_mode_toggle.selected = 2
		elif is_relay_mode:
			_mode_toggle.selected = 1
		else:
			_mode_toggle.selected = 0

	var groq_key = cfg.get_value("keys", "groq_api_key", "")
	if _groq_key_field and not groq_key.is_empty():
		_groq_key_field.text = groq_key
	if _botforge_key_field and not botforge_api_key.is_empty():
		_botforge_key_field.text = botforge_api_key

func _save_config() -> void:
	if _provider_option:
		relay_provider = PROVIDERS[_provider_option.selected]
	var cfg = ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value("relay", "relay_provider",   relay_provider)
	cfg.set_value("relay", "is_relay_mode",    is_relay_mode)
	cfg.set_value("relay", "is_botforge_mode", is_botforge_mode)
	cfg.save(CONFIG_PATH)
	print("[RelayPanel] Config saved — mode=%s provider=%s" % [is_relay_mode, relay_provider])

func _save_groq_key() -> void:
	if not _groq_key_field: return
	var key = _groq_key_field.text.strip_edges()
	var cfg = ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value("keys", "groq_api_key", key)
	cfg.save(CONFIG_PATH)
	print("[RelayPanel] Groq key saved")

func _save_botforge_key() -> void:
	if not _botforge_key_field: return
	botforge_api_key = _botforge_key_field.text.strip_edges()
	var cfg = ConfigFile.new()
	cfg.load(CONFIG_PATH)
	cfg.set_value("keys", "botforge_api_key", botforge_api_key)
	cfg.save(CONFIG_PATH)
	print("[RelayPanel] BotForge key saved")

# ========================================
# UI HELPERS
# ========================================

func _update_mode_ui() -> void:
	if _relay_col:
		_relay_col.visible     = is_relay_mode
	if _groq_col:
		_groq_col.visible      = not is_relay_mode and not is_botforge_mode
	if _botforge_col:
		_botforge_col.visible  = is_botforge_mode

func _on_mode_changed(index: int) -> void:
	is_relay_mode    = (index == 1)
	is_botforge_mode = (index == 2)
	_update_mode_ui()
	_save_config()
	if is_relay_mode:
		_start_server()
	else:
		_stop_server()
	var mode_str = "BotForge" if is_botforge_mode else ("Relay" if is_relay_mode else "Groq")
	print("[RelayPanel] Mode switched to: %s" % mode_str)
	_notify_tool_panel()

func _on_provider_changed(index: int) -> void:
	relay_provider = PROVIDERS[index]
	_notify_tool_panel()

func _on_botforge_provider_changed(index: int) -> void:
	relay_provider = PROVIDERS[index]
	_notify_tool_panel()

func _on_connect_pressed() -> void:
	if _server != null:
		_stop_server()
	else:
		_start_server()

func _on_refresh_pressed() -> void:
	print("[RelayPanel] Manual refresh")
	_refresh_status()
	_notify_tool_panel()

func _refresh_status() -> void:
	if not _status_label: return
	if relay_is_connected:
		_set_status("● Extension connected", true)
		if _connect_btn: _connect_btn.text = "Stop Server"
	elif _server != null:
		_set_status("○ Waiting for extension...", false)
		if _connect_btn: _connect_btn.text = "Stop Server"
	else:
		_set_status("○ Server stopped", false)
		if _connect_btn: _connect_btn.text = "Start Server"

func _set_status(text: String, ok: bool) -> void:
	if not _status_label: return
	_status_label.text = text
	_status_label.add_theme_color_override("font_color",
		Color(0.3, 0.8, 0.4) if ok else Color(0.8, 0.3, 0.3))

# Notify the floating tool panel so it can update its status label immediately
func _notify_tool_panel() -> void:
	if _tool_panel and _tool_panel.has_method("on_relay_status_changed"):
		_tool_panel.on_relay_status_changed(is_relay_mode, relay_is_connected, relay_provider, is_botforge_mode)

func _fetch_active_script() -> void:
	var script_editor = EditorInterface.get_script_editor()
	if not script_editor:
		_fetch_output.text = "Script editor not open"
		return
	var current = script_editor.get_current_script()
	if not current:
		var scene_root = EditorInterface.get_edited_scene_root()
		if scene_root and scene_root.get_script():
			current = scene_root.get_script()
	if not current:
		_fetch_output.text = "No active script"
		return
	var path = current.resource_path
	_fetch_output.text = "✓ " + path.get_file()
	DisplayServer.clipboard_set(FileAccess.get_file_as_string(path))
	print("[RelayPanel] Copied to clipboard: %s" % path)
