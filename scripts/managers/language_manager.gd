extends CanvasLayer
## Autoload: LanguageManager. All gameplay labels use English source strings.
signal language_changed(locale: String)

const SETTINGS_PATH := "user://makeshift_language.cfg"
const TEXT_ES := {
	"B - Simulate descent (test only)": "B - Simular descenso (solo pruebas)",
	"Language": "Idioma",
	"F2 - Language": "F2 - Idioma",
	"Back to game": "Volver al juego",
	"Choose your language": "Elige tu idioma",
	"You need the Christmas lights to cross the forest.": "Necesitas las luces navideñas para cruzar el bosque.",
	"Pick up the lights before continuing.": "Recupera las luces antes de continuar.",
	"Level 1 complete - Cabin reached (prototype)": "Nivel 1 completado - Llegada a la cabaña (prototipo)",
	"Cabin prototype · Follow the lantern to the right of the cabin.": "Cabaña provisional · Sigue el farol a la derecha de la cabaña.",
	"Follow the snowy path back to the woods.": "Vuelve al bosque por el sendero nevado.",
	"Follow the lanterns uphill.": "Sigue los faroles ladera arriba.",
	"RUN · Shift to sprint · Space to jump": "CORRE · Shift para esprintar · Espacio para saltar",
	"E · Look at the sleigh and push.": "E · Mira el trineo y empújalo.",
	"Follow the blue lights to the summit.": "Sigue los faroles azules hacia la cima.",
	"Everything is fine.": "Todo está bien.",
	"Caught by the elf.\n\nR · Try again": "El elfo te alcanzó.\n\nR · Reintentar",
	"You fell into the ravine.\n\nR · Try again": "Caíste al barranco.\n\nR · Reintentar",
	"Destroy the snowmen · %d/%d · Left click": "Rompe los muñecos de nieve · %d/%d · Clic izquierdo",
	"Return to the cabin below.": "Regresa a la cabaña al pie de la ladera.",
	"E: place the Christmas lights on the pine tree to begin.": "E: coloca las luces navideñas en el pino para comenzar.",
	"Pick up a stocking and hang it on any empty hook.": "Recoge una bota y cuélgala en cualquier gancho libre.",
	"First decorate the pine with the Christmas lights.": "Primero decora el pino con las luces navideñas.",
	"The rain has just started. Look at your hands...": "Acaba de comenzar la lluvia. Mira tus manos...",
	"The Christmas tree is already decorated.": "El árbol de Navidad ya está decorado.",
	"Bring the glowing Christmas lights from the forest.": "Trae las luces encendidas del bosque.",
	"A shadow in the window... Was somebody watching?": "Una sombra en la ventana... ¿Había alguien mirando?",
	"The rain has washed the red paint away. Your skin is green.": "La lluvia ha borrado la pintura roja. Ahora tu piel es verde.",
	"A key was hidden beneath the wreath. Hang the wreath first.": "Había una llave debajo de la corona. Primero cuelga la corona.",
	"The wreath is already hanging.": "La corona ya está colgada.",
	"Pick up the wreath from the doormat.": "Recoge la corona del felpudo.",
	"Three knocks from inside. Take the key to open the door.": "Tres golpes desde el interior. Usa la llave para abrir.",
	"The cabin door is already open.": "La puerta de la cabaña ya está abierta.",
	"The empty door needs a Christmas wreath.": "La puerta necesita una corona navideña.",
	"Find the key hidden under the wreath.": "Busca la llave oculta bajo la corona.",
	"Inside, three stockings lie scattered by the fireplace.": "Dentro hay tres botas navideñas repartidas junto a la chimenea.",
	"Hang all three stockings by the fireplace first.": "Primero cuelga las tres botas en la chimenea.",
	"Something terrible happened here. Examine the clothes.": "Aquí ha pasado algo terrible. Examina la ropa.",
	"This stocking is already hanging.": "Esta bota ya está colgada.",
	"The passage has opened. What is behind that door?": "El pasillo se ha abierto. ¿Qué habrá tras esa puerta?",
	"Blood on the elves' clothes... The back door leads uphill.": "Sangre en la ropa de los elfos... La puerta trasera conduce montaña arriba.",
	"Bloodstained elf clothing. Your friends were here. Find the back door!": "Ropa de elfos ensangrentada. Tus amigos estuvieron aquí. ¡Busca la puerta trasera!",
	"Follow the path out to the mountain.": "Sigue el camino hacia la montaña.",
	"Follow the path towards the mountain. Something is waiting.": "Sigue el sendero de la montaña. Hay algo esperando.",
	"Smash the glowing Christmas decorations · Left click": "Rompe las decoraciones navideñas iluminadas · Clic izquierdo",
	"Destroy every red-glowing decoration. Left click to punch.": "Destruye todas las decoraciones marcadas en rojo. Clic izquierdo para golpear.",
	"The Christmas decorations are gone. Return through the forest.": "Ya no queda decoración navideña. Regresa por el bosque.",

	"The summit is silent. Return downhill along the center of the trail.": "La cima quedó en silencio. Baja por el centro del sendero.",
}
var current_locale: String = "en"
var menu: Control
var english_button: Button
var spanish_button: Button
var previous_mouse_mode: int = Input.MOUSE_MODE_CAPTURED
var previously_paused := false
var menu_open := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	var spanish := Translation.new()
	spanish.locale = "es"
	for source in TEXT_ES:
		spanish.add_message(StringName(source), StringName(TEXT_ES[source]))
	TranslationServer.add_translation(spanish)
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		current_locale = String(config.get_value("language", "locale", "en"))
	if current_locale not in ["en", "es"]:
		current_locale = "en"
	TranslationServer.set_locale(current_locale)
	_build_menu()
	_update_buttons()

func set_language(locale: String) -> void:
	if locale not in ["en", "es"]:
		return
	current_locale = locale
	TranslationServer.set_locale(locale)
	_update_buttons()
	var config := ConfigFile.new()
	config.set_value("language", "locale", locale)
	var result := config.save(SETTINGS_PATH)
	if result != OK:
		push_warning("Could not save language setting: " + error_string(result))
	language_changed.emit(locale)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F2:
			get_viewport().set_input_as_handled()
			if menu_open:
				_close_menu()
			else:
				_open_menu()
		elif menu_open and event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close_menu()

func _open_menu() -> void:
	if menu_open:
		return
	previously_paused = get_tree().paused
	previous_mouse_mode = Input.mouse_mode
	menu_open = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.show()
	if current_locale == "en":
		english_button.grab_focus()
	else:
		spanish_button.grab_focus()

func _close_menu() -> void:
	if not menu_open:
		return
	menu.hide()
	menu_open = false
	get_tree().paused = previously_paused
	Input.mouse_mode = previous_mouse_mode as Input.MouseMode

func _update_buttons() -> void:
	if not is_instance_valid(english_button) or not is_instance_valid(spanish_button):
		return
	english_button.set_pressed_no_signal(current_locale == "en")
	spanish_button.set_pressed_no_signal(current_locale == "es")

func _build_menu() -> void:
	var shortcut := Label.new()
	add_child(shortcut)
	shortcut.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	shortcut.offset_left = -200
	shortcut.offset_top = -42
	shortcut.offset_right = -18
	shortcut.offset_bottom = -12
	shortcut.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	shortcut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shortcut.add_theme_color_override("font_shadow_color", Color.BLACK)
	shortcut.add_theme_constant_override("shadow_offset_x", 2)
	shortcut.add_theme_constant_override("shadow_offset_y", 2)
	shortcut.text = "F2 - Language"

	menu = Control.new()
	add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	menu.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.035, 0.055, 0.075, 0.89)
	var center := CenterContainer.new()
	menu.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.13, 0.16)
	style.border_color = Color(0.42, 0.58, 0.62)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	panel.add_child(column)
	column.custom_minimum_size.x = 260
	column.add_theme_constant_override("separation", 12)
	var title := Label.new()
	column.add_child(title)
	title.text = "Language"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	var subtitle := Label.new()
	column.add_child(subtitle)
	subtitle.text = "Choose your language"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var group := ButtonGroup.new()
	english_button = Button.new()
	column.add_child(english_button)
	english_button.text = "English"
	english_button.custom_minimum_size.y = 42
	english_button.toggle_mode = true
	english_button.button_group = group
	english_button.pressed.connect(set_language.bind("en"))
	spanish_button = Button.new()
	column.add_child(spanish_button)
	spanish_button.text = "Español"
	spanish_button.custom_minimum_size.y = 42
	spanish_button.toggle_mode = true
	spanish_button.button_group = group
	spanish_button.pressed.connect(set_language.bind("es"))
	var back := Button.new()
	column.add_child(back)
	back.text = "Back to game"
	back.custom_minimum_size.y = 42
	back.pressed.connect(_close_menu)
	menu.hide()
