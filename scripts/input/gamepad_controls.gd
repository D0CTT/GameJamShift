extends RefCounted
## Standard SDL gamepad mappings (Xbox layout / DualSense / mapped generic pads).
## The input map is patched at runtime, preserving keyboard/mouse settings.
## LevelManager initializes this before gameplay and records the last input method.

static var last_gamepad_input: bool = false
static var last_gamepad_id: int = -1
static var _installed: bool = false

static func install() -> void:
    if _installed:
        return
    _installed = true
    _axis(&"move_left", JOY_AXIS_LEFT_X, -1.0)
    _axis(&"move_right", JOY_AXIS_LEFT_X, 1.0)
    _axis(&"move_forward", JOY_AXIS_LEFT_Y, -1.0)
    _axis(&"move_backward", JOY_AXIS_LEFT_Y, 1.0)
    _button(&"move_left", JOY_BUTTON_DPAD_LEFT)
    _button(&"move_right", JOY_BUTTON_DPAD_RIGHT)
    _button(&"move_forward", JOY_BUTTON_DPAD_UP)
    _button(&"move_backward", JOY_BUTTON_DPAD_DOWN)
    _axis(&"pad_look_left", JOY_AXIS_RIGHT_X, -1.0)
    _axis(&"pad_look_right", JOY_AXIS_RIGHT_X, 1.0)
    _axis(&"pad_look_up", JOY_AXIS_RIGHT_Y, -1.0)
    _axis(&"pad_look_down", JOY_AXIS_RIGHT_Y, 1.0)
    # Xbox SDL layout: X = DualSense Square; A = Cross; B = Circle.
    _button(&"interact", JOY_BUTTON_X)  # Square / X: interact, place, reload.
    _button(&"drop_item", JOY_BUTTON_B)  # Circle / B: drop held objects.
    _button(&"jump", JOY_BUTTON_A)  # Cross / A: jump.
    _axis(&"chain_pull_left", JOY_AXIS_TRIGGER_LEFT, 1.0)  # L2 / LT.
    _axis(&"chain_pull_right", JOY_AXIS_TRIGGER_RIGHT, 1.0)  # R2 / RT.
    _button(&"sprint", JOY_BUTTON_LEFT_STICK)
    _mouse_button(&"primary_action", MOUSE_BUTTON_LEFT)  # Keep original PC attacks.
    _axis(&"primary_action", JOY_AXIS_TRIGGER_RIGHT, 1.0)  # R2/RT.
    _button(&"primary_action", JOY_BUTTON_RIGHT_SHOULDER)  # R1/RB fallback.
    _button(&"pause_game", JOY_BUTTON_START)  # Options/Menu.
    _button(&"retry_game", JOY_BUTTON_Y)  # Triangle/Y.
    # The standard ui_* actions are built in; add D-pad support explicitly.
    _button(&"ui_up", JOY_BUTTON_DPAD_UP)
    _button(&"ui_down", JOY_BUTTON_DPAD_DOWN)
    _button(&"ui_left", JOY_BUTTON_DPAD_LEFT)
    _button(&"ui_right", JOY_BUTTON_DPAD_RIGHT)
    _button(&"ui_accept", JOY_BUTTON_X)  # Square / X also confirms menus.
    _button(&"ui_cancel", JOY_BUTTON_B)

static func _ensure(action: StringName) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action, 0.22)

static func _button(action: StringName, button_index: int) -> void:
    _ensure(action)
    for existing in InputMap.action_get_events(action):
        if existing is InputEventJoypadButton and existing.button_index == button_index:
            return
    var e := InputEventJoypadButton.new()
    e.device = -1
    e.button_index = button_index
    InputMap.action_add_event(action, e)

static func _mouse_button(action: StringName, mouse_button: int) -> void:
    _ensure(action)
    for existing in InputMap.action_get_events(action):
        if existing is InputEventMouseButton and existing.button_index == mouse_button:
            return
    var e := InputEventMouseButton.new()
    e.device = -1
    e.button_index = mouse_button
    InputMap.action_add_event(action, e)

static func _axis(action: StringName, axis_index: int, axis_value: float) -> void:
    _ensure(action)
    for existing in InputMap.action_get_events(action):
        if existing is InputEventJoypadMotion and existing.axis == axis_index and signf(existing.axis_value) == signf(axis_value):
            return
    var e := InputEventJoypadMotion.new()
    e.device = -1
    e.axis = axis_index
    e.axis_value = axis_value
    InputMap.action_add_event(action, e)

static func record_event(event: InputEvent) -> void:
    if event is InputEventJoypadButton and event.pressed:
        last_gamepad_input = true
        last_gamepad_id = event.device
    elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.38:
        last_gamepad_input = true
        last_gamepad_id = event.device
    elif event is InputEventKey and event.pressed:
        last_gamepad_input = false
    elif event is InputEventMouseButton and event.pressed:
        last_gamepad_input = false
    elif event is InputEventMouseMotion and event.relative.length_squared() > 25.0:
        last_gamepad_input = false

static func using_gamepad() -> bool:
    return last_gamepad_input and not Input.get_connected_joypads().is_empty()

static func is_playstation() -> bool:
    if not using_gamepad():
        return false
    var ids: Array[int] = Input.get_connected_joypads()
    var device_id: int = last_gamepad_id if last_gamepad_id in ids else ids[0]
    var label: String = Input.get_joy_name(device_id).to_lower()
    for word in ["dualsense", "dualshock", "playstation", "ps4", "ps5", "sony", "wireless controller"]:
        if word in label:
            return true
    return false

static func confirm_name() -> String:
    return "SQUARE" if is_playstation() else "X"

static func drop_name() -> String:
    return "CIRCLE" if is_playstation() else "B"

static func jump_name() -> String:
    return "CROSS" if is_playstation() else "A"

static func chain_left_name() -> String:
    return "L2" if is_playstation() else "LT"

static func chain_right_name() -> String:
    return "R2" if is_playstation() else "RT"

static func fire_name() -> String:
    return "R2" if is_playstation() else "RT"

static func retry_name() -> String:
    return "TRIANGLE" if is_playstation() else "Y"
