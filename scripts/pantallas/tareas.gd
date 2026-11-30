extends "res://scripts/pantallas/pantalla.gd"
## Misiones reales: Hoy · Semana · Acción (enfoque y entrenamiento).
## Diseño inspirado en "Cazador de hábitos", adaptado al estilo de Héroe del Rock (horizontal).

const ANCHO_LATERAL := 330

var pestana := "hoy"          # hoy | semana | accion
var sub_accion := "enfoque"   # enfoque | entreno
var expandida := ""           # misión abierta en la lista de Hoy
var ver_hechas := false
var enfoque_min := 25
var enfoque_tipo := "practica"
var enfoque_mision := ""
var descanso_min := 5

var btn_pestanas := {}
var lateral: VBoxContainer
var contenido: VBoxContainer
var scroll: ScrollContainer
## Etiquetas o botones que se actualizan cada segundo: [nodo, Callable que devuelve el texto]
var vivos: Array = []
var anillo: Control
var reloj := 0.0
## Desplazamiento táctil propio: funciona aunque el dedo empiece sobre un botón o tarjeta
var desplazables: Array = []
var toque := {}
var inercia := {}
const UMBRAL_ARRASTRE := 12.0


func _ready() -> void:
	Estado.revisar_dia()
	pestana = String(params.get("pestana", "hoy"))
	UI.fondo(self, Datos.textura("escenarios", "esc_centro_mando"), 0.55)
	var mc := UI.margen(self, 16)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	mc.add_child(v)
	# Encabezado con pestañas
	var cab := UI.encabezado("Misiones", volver_centro)
	var esp := Control.new()
	esp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cab.add_child(esp)
	for t in [["hoy", "HOY"], ["semana", "SEMANA"], ["accion", "ACCIÓN"]]:
		var b := UI.boton(t[1], _ir_pestana.bind(t[0]), Vector2(150, 56))
		b.add_theme_font_override("font", UI.FUENTE_ROCK)
		b.add_theme_font_size_override("font_size", 28)
		btn_pestanas[t[0]] = b
		cab.add_child(b)
	v.add_child(cab)
	# Cuerpo: panel lateral + contenido con scroll
	var cuerpo := HBoxContainer.new()
	cuerpo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cuerpo.add_theme_constant_override("separation", 14)
	v.add_child(cuerpo)
	var pl := UI.panel_color(Color(0.06, 0.03, 0.1, 0.9), Color("#ff3a5e66"))
	pl.custom_minimum_size = Vector2(ANCHO_LATERAL, 0)
	cuerpo.add_child(pl)
	var sl := ScrollContainer.new()
	sl.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pl.add_child(sl)
	_registrar_desplazable(sl)
	lateral = VBoxContainer.new()
	lateral.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lateral.add_theme_constant_override("separation", 10)
	sl.add_child(lateral)
	scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cuerpo.add_child(scroll)
	_registrar_desplazable(scroll)
	contenido = VBoxContainer.new()
	contenido.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contenido.add_theme_constant_override("separation", 12)
	scroll.add_child(contenido)
	Misiones.enfoque_terminado.connect(_al_terminar_enfoque)
	_refrescar()
	# Si un enfoque terminó con el juego cerrado, mostrar el resultado
	var ult: Dictionary = Misiones.enfoque()["ultimo"]
	if not ult.is_empty() and not bool(ult.get("visto", false)):
		ult["visto"] = true
		_mostrar_resultado_enfoque(ult)


func _ir_pestana(p: String) -> void:
	pestana = p
	scroll.scroll_vertical = 0
	_refrescar()


func _process(delta: float) -> void:
	_mover_inercia(delta)
	reloj += delta
	if reloj < 0.5:
		return
	reloj = 0.0
	for par in vivos:
		if is_instance_valid(par[0]):
			par[0].text = par[1].call()
	if anillo and is_instance_valid(anillo):
		anillo.queue_redraw()


# =====================================================================
# Desplazamiento táctil
# =====================================================================

## El ScrollContainer de Godot solo se arrastra si el dedo empieza en una zona libre;
## aquí casi todo son tarjetas y botones, así que el arrastre se maneja a mano.
func _registrar_desplazable(sc: ScrollContainer) -> void:
	sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.scroll_deadzone = 1000
	desplazables.append(sc)


func _hay_modal() -> Control:
	for c in get_children():
		if c is Control and c.mouse_filter == Control.MOUSE_FILTER_STOP and c.visible and not c.is_queued_for_deletion():
			return c
	return null


func _desplazable_en(pos: Vector2) -> ScrollContainer:
	var modal := _hay_modal()
	for i in range(desplazables.size() - 1, -1, -1):
		var sc = desplazables[i]
		if not is_instance_valid(sc) or not sc.is_visible_in_tree():
			continue
		if modal != null and not modal.is_ancestor_of(sc):
			continue
		if sc.get_global_rect().has_point(pos):
			return sc
	return null


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.index == 0:
		if event.pressed:
			inercia = {}
			var sc := _desplazable_en(event.position)
			toque = {} if sc == null else {"sc": sc, "y0": event.position.y, "v0": sc.scroll_vertical, "mueve": false, "vel": 0.0}
		else:
			if not toque.is_empty() and toque["mueve"] and abs(float(toque["vel"])) > 120.0:
				inercia = {"sc": toque["sc"], "vel": -float(toque["vel"])}
			toque = {}
	elif event is InputEventScreenDrag and event.index == 0 and not toque.is_empty():
		var dy: float = event.position.y - float(toque["y0"])
		if not toque["mueve"] and abs(dy) > UMBRAL_ARRASTRE:
			toque["mueve"] = true
			_cancelar_toque_de_boton()
		if toque["mueve"]:
			var sc: ScrollContainer = toque["sc"]
			if is_instance_valid(sc):
				sc.scroll_vertical = int(float(toque["v0"]) - dy)
			toque["vel"] = event.velocity.y
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
		# Rueda del mouse (al probar en computadora)
		var sc2 := _desplazable_en(event.position)
		if sc2:
			sc2.scroll_vertical += -60 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 60


## Al empezar a arrastrar, el botón que estaba bajo el dedo no debe activarse:
## se le envía una "suelta" fuera de pantalla para que la descarte.
func _cancelar_toque_de_boton() -> void:
	# Godot activa el botón si el puntero sigue "dentro" al soltar, y eso se decide con
	# el movimiento: primero se mueve el puntero lejos y luego se suelta allí.
	var lejos := Vector2(-5000, -5000)
	var mov := InputEventMouseMotion.new()
	mov.position = lejos
	mov.global_position = lejos
	mov.button_mask = MOUSE_BUTTON_MASK_LEFT
	var suelta := InputEventMouseButton.new()
	suelta.button_index = MOUSE_BUTTON_LEFT
	suelta.pressed = false
	suelta.position = lejos
	suelta.global_position = lejos
	get_viewport().push_input(mov)
	get_viewport().push_input(suelta)


func _mover_inercia(delta: float) -> void:
	if inercia.is_empty():
		return
	var sc = inercia["sc"]
	if not is_instance_valid(sc):
		inercia = {}
		return
	var v: float = inercia["vel"]
	var antes: int = sc.scroll_vertical
	sc.scroll_vertical = int(antes + v * delta)
	v *= pow(0.04, delta)
	inercia["vel"] = v
	if abs(v) < 30.0 or sc.scroll_vertical == antes:
		inercia = {}


# =====================================================================
# Construcción
# =====================================================================

func _refrescar() -> void:
	vivos.clear()
	anillo = null
	for c in lateral.get_children():
		c.queue_free()
	for c in contenido.get_children():
		c.queue_free()
	for k in btn_pestanas:
		var b: Button = btn_pestanas[k]
		b.modulate = Color.WHITE if k == pestana else Color(0.7, 0.7, 0.75)
		b.add_theme_color_override("font_color", UI.ORO if k == pestana else UI.TEXTO)
	match pestana:
		"hoy":
			_lateral_hoy()
			_contenido_hoy()
		"semana":
			_lateral_semana()
			_contenido_semana()
		"accion":
			_lateral_accion()
			if sub_accion == "enfoque":
				_contenido_enfoque()
			else:
				_contenido_entreno()


# ---------------------------------------------------------------------
# Piezas reutilizables
# ---------------------------------------------------------------------

func _titulo(texto: String, extra := "") -> Control:
	var h := HBoxContainer.new()
	var l := UI.etiqueta(texto, 30, UI.ORO)
	l.add_theme_font_override("font", UI.FUENTE_ROCK)
	h.add_child(l)
	if extra != "":
		var e := UI.etiqueta(extra, 17, UI.TENUE)
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		e.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(e)
	return h


func _pastilla(texto: String, color := UI.TENUE) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(color, 0.16)
	s.border_color = Color(color, 0.7)
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 1
	s.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", s)
	p.add_child(UI.etiqueta(texto, 15, color))
	return p


func _chip(texto: String, activo: bool, cb: Callable, tam := Vector2(0, 50)) -> Button:
	var b := UI.boton(texto, cb, tam)
	if activo:
		var s := StyleBoxFlat.new()
		s.bg_color = Color("#ff3a5e")
		s.border_color = UI.ORO
		s.set_border_width_all(2)
		s.set_corner_radius_all(24)
		s.content_margin_left = 18
		s.content_margin_right = 18
		b.add_theme_stylebox_override("normal", s)
		b.add_theme_stylebox_override("hover", s)
	else:
		var s2 := StyleBoxFlat.new()
		s2.bg_color = Color("#2a1838")
		s2.border_color = Color("#ff3a5e88")
		s2.set_border_width_all(2)
		s2.set_corner_radius_all(24)
		s2.content_margin_left = 18
		s2.content_margin_right = 18
		b.add_theme_stylebox_override("normal", s2)
	return b


## Tarjeta con franja de color a la izquierda. Devuelve el HBox interior.
func _tarjeta(padre: Control, color: Color, apagada := false) -> HBoxContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.09, 0.05, 0.13, 0.94) if not apagada else Color(0.06, 0.05, 0.08, 0.85)
	s.border_color = color if not apagada else Color(color, 0.35)
	s.border_width_left = 6
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.set_corner_radius_all(12)
	s.content_margin_left = 14
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", s)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	padre.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	p.add_child(h)
	return h


func _icono(tex: Texture2D, tam := 56.0) -> TextureRect:
	var r := UI.imagen(tex, Vector2(tam, tam))
	r.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _grilla(columnas := 2) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columnas
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	return g


func _dato(padre: Control, nombre: String, valor: String, color := UI.TEXTO) -> Label:
	var h := HBoxContainer.new()
	var a := UI.etiqueta(nombre, 18, UI.TENUE)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	var b := UI.etiqueta(valor, 20, color)
	h.add_child(b)
	padre.add_child(h)
	return b


var _casillas := {}


## Casilla de paso: borde claro (sin marcar) o relleno verde con visto (marcada).
func _casilla(marcada: bool) -> Texture2D:
	if _casillas.has(marcada):
		return _casillas[marcada]
	var t := 26
	var img := Image.create(t, t, false, Image.FORMAT_RGBA8)
	var borde := Color("#3ae889") if marcada else Color("#d9cde8")
	for y in t:
		for x in t:
			var en_borde := x < 3 or y < 3 or x >= t - 3 or y >= t - 3
			if en_borde:
				img.set_pixel(x, y, borde)
			elif marcada:
				img.set_pixel(x, y, Color("#3ae889"))
	if marcada:
		for i in 7:
			for g in 3:
				img.set_pixel(6 + i, 12 + i / 2 + g, Color("#120d1a"))
		for i in 11:
			for g in 3:
				img.set_pixel(12 + i / 2, 16 - i + g, Color("#120d1a"))
	_casillas[marcada] = ImageTexture.create_from_image(img)
	return _casillas[marcada]


func _dias(n: int) -> String:
	return "%d día" % n if n == 1 else "%d días" % n


func _recompensa(titulo: String, msgs: Array) -> void:
	if msgs.is_empty():
		return
	_toast(titulo, msgs)
	_refrescar()


## Aviso corto abajo que se desvanece solo.
func _toast(titulo: String, msgs: Array) -> void:
	var p := UI.panel_color(Color(0.1, 0.05, 0.14, 0.97), UI.ORO)
	p.z_index = 20
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	p.add_child(v)
	var t := UI.etiqueta(titulo, 26, UI.ORO)
	t.add_theme_font_override("font", UI.FUENTE_ROCK)
	v.add_child(t)
	v.add_child(UI.etiqueta(" · ".join(msgs), 18, UI.TEXTO, true))
	p.custom_minimum_size = Vector2(min(820, size.x - 80), 0)
	add_child(p)
	await get_tree().process_frame
	p.position = Vector2((size.x - p.size.x) / 2.0, size.y - p.size.y - 24)
	p.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)


# =====================================================================
# HOY
# =====================================================================

func _lateral_hoy() -> void:
	var lista := Misiones.lista_hoy()
	var hechas := 0
	for x in lista:
		if x["hecha"]:
			hechas += 1
	# Anillo de progreso del día
	var anillo_dia := Control.new()
	anillo_dia.custom_minimum_size = Vector2(0, 210)
	anillo_dia.draw.connect(func():
		var c := anillo_dia
		var centro := c.size / 2.0
		var r: float = min(c.size.x, c.size.y) / 2.0 - 14.0
		c.draw_arc(centro, r, 0, TAU, 96, Color(1, 1, 1, 0.08), 16.0, true)
		if hechas > 0:
			c.draw_arc(centro, r, -PI / 2.0, -PI / 2.0 + TAU * float(hechas) / max(1, lista.size()), 96, Color("#3ae889"), 16.0, true)
		var f: Font = UI.FUENTE_ROCK
		var t := "%d/%d" % [hechas, lista.size()]
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		c.draw_string(f, centro + Vector2(-w / 2.0, 14), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, UI.TEXTO)
		var sub := "HECHAS HOY"
		var w2 := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		c.draw_string(f, centro + Vector2(-w2 / 2.0, 46), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UI.TENUE))
	lateral.add_child(anillo_dia)
	# Cadena completa: los 4 tipos
	var d := Estado.d
	var completa: bool = d["hoy"]["cadena_completa"]
	var cap := UI.etiqueta("CADENA COMPLETA" if not completa else "¡CADENA COMPLETA!", 18, Color("#3ae889") if completa else UI.ORO)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lateral.add_child(cap)
	var cats := HBoxContainer.new()
	cats.alignment = BoxContainer.ALIGNMENT_CENTER
	cats.add_theme_constant_override("separation", 10)
	var hechas_cat := Estado.categorias_hechas_hoy()
	for c in Datos.tareas["categorias"]:
		var ic := _icono(Misiones.icono_categoria(c), 46)
		ic.modulate = Color.WHITE if c in hechas_cat else Color(1, 1, 1, 0.22)
		cats.add_child(ic)
	lateral.add_child(cats)
	var rt: Dictionary = Datos.reglas["tareas"]
	var premio := UI.etiqueta("Una de cada tipo: +%d energía y 1 Púa" % int(rt["energia_cadena_completa"]), 15, UI.TENUE, true)
	premio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lateral.add_child(premio)
	var esp := Control.new()
	esp.custom_minimum_size = Vector2(0, 6)
	lateral.add_child(esp)
	_dato(lateral, "Racha", _dias(int(d["racha"])), UI.ORO)
	_dato(lateral, "XP de tareas hoy", "%d/%d" % [int(d["hoy"]["xp"]), int(rt["xp_tope_diario"])])


func _contenido_hoy() -> void:
	# Franja superior: micro-órdenes compactas y botón para crear
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	for r in Datos.misiones["recurrentes"]:
		fila.add_child(_chip_recurrente(r))
	var esp := Control.new()
	esp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(esp)
	fila.add_child(UI.boton("+ Nueva", _formulario.bind(""), Vector2(150, 54)))
	contenido.add_child(fila)
	# Lista: pendientes; las hechas se agrupan abajo
	var pendientes := []
	var hechas := []
	for mi in Misiones.lista_hoy():
		(hechas if mi["hecha"] else pendientes).append(mi)
	if pendientes.is_empty():
		var l := UI.etiqueta("¡Todo hecho por hoy! Descansa y prepara el próximo show.", 22, UI.ORO, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		contenido.add_child(l)
	for mi in pendientes:
		_fila_mision(mi)
	if not hechas.is_empty():
		var bh := _chip("%s Hechas (%d)" % ["Ocultar" if ver_hechas else "Ver", hechas.size()], false, func():
			ver_hechas = not ver_hechas
			_refrescar(), Vector2(0, 46))
		bh.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		contenido.add_child(bh)
		if ver_hechas:
			for mi in hechas:
				_fila_mision(mi)
	# Programadas para otro momento: solo un enlace discreto
	var ocultas := 0
	for p in Misiones.m()["propias"]:
		if Misiones.programada(p) and not Misiones.propia_visible(p):
			ocultas += 1
	if ocultas > 0:
		var bp := UI.boton("%d programada%s para otro momento" % [ocultas, "" if ocultas == 1 else "s"], _ver_programadas, Vector2(0, 44))
		bp.flat = true
		bp.add_theme_color_override("font_color", UI.TENUE)
		bp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		contenido.add_child(bp)


## Fila de misión: ícono, nombre, una línea suave y un círculo para completar.
## Al tocar la fila se despliegan los detalles (descripción, pasos y acciones).
func _fila_mision(mi: Dictionary) -> void:
	var hecha: bool = mi["hecha"]
	var abierta: bool = expandida == mi["id"] and not hecha
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(1, 1, 1, 0.045) if not abierta else Color(1, 1, 1, 0.08)
	s.border_color = Color(Misiones.color_categoria(mi["categoria"]), 0.9 if not hecha else 0.3)
	s.border_width_left = 4
	s.set_corner_radius_all(14)
	s.content_margin_left = 14
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", s)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	contenido.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	var ic := _icono(Misiones.icono_categoria(mi["categoria"]), 42)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if hecha:
		ic.modulate = Color(1, 1, 1, 0.35)
	h.add_child(ic)
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 0)
	h.add_child(tv)
	tv.add_child(UI.etiqueta(mi["nombre"], 22, UI.TENUE if hecha else UI.TEXTO))
	var sub := [Misiones.nombre_categoria(mi["categoria"]), "+%d XP" % int(mi["xp"])]
	if not mi["pasos"].is_empty() and not hecha:
		var nh := 0
		for ps in mi["pasos"]:
			if ps["hecho"]:
				nh += 1
		sub.append("%d/%d pasos" % [nh, mi["pasos"].size()])
	if mi["propia"] and mi["prioridad"] == "alta" and not hecha:
		sub.append("prioridad alta")
	tv.add_child(UI.etiqueta(" · ".join(sub), 16, UI.TENUE))
	# Círculo para completar
	if hecha:
		h.add_child(_icono(Datos.textura("ui", "mis_hecha"), 46))
	else:
		var b := Button.new()
		b.custom_minimum_size = Vector2(54, 54)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.tooltip_text = "Completar"
		for est in [["normal", UI.TENUE, 0.0], ["hover", UI.ORO, 0.0], ["pressed", Color("#3ae889"), 0.5]]:
			var c := StyleBoxFlat.new()
			c.bg_color = Color(est[1], est[2])
			c.border_color = est[1]
			c.set_border_width_all(3)
			c.set_corner_radius_all(27)
			b.add_theme_stylebox_override(est[0], c)
		b.pressed.connect(func(): _recompensa("¡Misión cumplida!", Misiones.completar(mi["id"])))
		h.add_child(b)
	# Tocar la fila abre o cierra los detalles
	p.gui_input.connect(func(ev):
		if hecha or not (ev is InputEventMouseButton) or ev.button_index != MOUSE_BUTTON_LEFT:
			return
		if ev.pressed:
			p.set_meta("tocada", true)
			return
		# Solo cuenta si el toque empezó en esta fila y no se convirtió en arrastre
		var valida: bool = p.get_meta("tocada", false)
		p.set_meta("tocada", false)
		if valida and Rect2(Vector2.ZERO, p.size).has_point(ev.position):
			expandida = "" if expandida == mi["id"] else mi["id"]
			_refrescar())
	if not abierta:
		return
	# Detalles
	if String(mi["desc"]) != "":
		v.add_child(UI.etiqueta(mi["desc"], 17, UI.TENUE, true))
	for i in mi["pasos"].size():
		var ps: Dictionary = mi["pasos"][i]
		var cb := CheckBox.new()
		cb.text = ps["t"]
		cb.button_pressed = ps["hecho"]
		cb.add_theme_font_size_override("font_size", 18)
		for est in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			cb.add_theme_stylebox_override(est, StyleBoxEmpty.new())
		cb.add_theme_color_override("font_color", UI.TEXTO)
		cb.add_theme_color_override("font_pressed_color", Color("#3ae889"))
		cb.add_theme_color_override("font_hover_color", UI.ORO)
		cb.add_theme_color_override("font_hover_pressed_color", Color("#3ae889"))
		cb.add_theme_icon_override("unchecked", _casilla(false))
		cb.add_theme_icon_override("checked", _casilla(true))
		cb.toggled.connect(func(_on):
			var msgs := Misiones.alternar_paso(mi["id"], i)
			if not msgs.is_empty():
				expandida = ""
				_recompensa("¡Misión cumplida!", msgs)
			else:
				_refrescar())
		v.add_child(cb)
	var acciones := HBoxContainer.new()
	acciones.add_theme_constant_override("separation", 10)
	if mi["categoria"] in ["practica", "trabajo"] or mi["propia"]:
		acciones.add_child(_boton_suave("Enfocar", func():
			enfoque_mision = mi["id"]
			if mi["categoria"] in ["practica", "trabajo"]:
				enfoque_tipo = mi["categoria"]
			sub_accion = "enfoque"
			_ir_pestana("accion")))
	if mi["id"] == "d_ejercicio":
		acciones.add_child(_boton_suave("Ir a la rutina", func():
			sub_accion = "entreno"
			_ir_pestana("accion")))
	if mi["propia"]:
		acciones.add_child(_boton_suave("Editar", _formulario.bind(mi["id"])))
		acciones.add_child(_boton_suave("Borrar", _confirmar_borrar.bind(mi["id"])))
	if acciones.get_child_count() > 0:
		v.add_child(acciones)


func _boton_suave(texto: String, cb: Callable) -> Button:
	var b := UI.boton(texto, cb, Vector2(0, 44))
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1, 1, 1, 0.06)
	st.set_corner_radius_all(22)
	st.content_margin_left = 18
	st.content_margin_right = 18
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_font_size_override("font_size", 18)
	return b


## Micro-orden compacta: lista → se completa; esperando → muestra la cuenta y abre sus ajustes.
func _chip_recurrente(r: Dictionary) -> Button:
	var id: String = r["id"]
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 54)
	b.icon = Datos.textura("ui", r["icono"])
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 30)
	b.add_theme_font_size_override("font_size", 18)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1, 1, 1, 0.06)
	st.border_color = Color("#3a8ff0")
	st.set_border_width_all(2)
	st.set_corner_radius_all(27)
	st.content_margin_left = 14
	st.content_margin_right = 18
	b.add_theme_stylebox_override("normal", st)
	var corto := "Agua" if id == "agua" else "Pausa activa"
	var f_txt := func():
		var seg := Misiones.segundos_recurrente(id)
		return "%s  +%d XP" % [corto, int(r["xp"])] if seg <= 0 else "%s  %s" % [corto, Estado.formato_tiempo(seg)]
	b.text = f_txt.call()
	vivos.append([b, f_txt])
	b.pressed.connect(func():
		if Misiones.segundos_recurrente(id) <= 0:
			_recompensa("¡Bien hecho!", Misiones.completar_recurrente(id))
		else:
			_ajustes_recurrente(r))
	return b


func _ajustes_recurrente(r: Dictionary) -> void:
	var id: String = r["id"]
	var capa := UI.capa_modal(self)
	var v := UI.centrado(capa, 640)
	v.add_child(UI.etiqueta(r["nombre"], 28, UI.ORO))
	v.add_child(UI.etiqueta(String(r["desc"]), 18, UI.TENUE, true))
	v.add_child(UI.etiqueta("Disponible otra vez en " + Estado.formato_tiempo(Misiones.segundos_recurrente(id)), 20))
	v.add_child(UI.etiqueta("Repetir cada:", 18, UI.TENUE))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var actual := int(Misiones.recurrente(id)["cada"])
	for hr in Datos.misiones["horas_recurrentes"]:
		h.add_child(_chip("%d h" % int(hr), int(hr) == actual, func():
			Misiones.cambiar_intervalo(id, int(hr))
			capa.queue_free()
			_refrescar(), Vector2(70, 48)))
	v.add_child(h)
	v.add_child(UI.boton("Cerrar", func(): capa.queue_free(), Vector2(0, 52)))


func _ver_programadas() -> void:
	var capa := UI.capa_modal(self)
	var v := UI.centrado(capa, 760)
	v.add_child(UI.etiqueta("PROGRAMADAS", 28, UI.ORO))
	for p in Misiones.m()["propias"]:
		if not Misiones.programada(p):
			continue
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var vv := VBoxContainer.new()
		vv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vv.add_child(UI.etiqueta(p["nombre"], 20))
		var cuando: String = Misiones.texto_dias(p.get("dias", []))
		if String(p.get("hora", "")) != "":
			cuando += " · desde las " + String(p["hora"])
		vv.add_child(UI.etiqueta(cuando, 16, UI.TENUE))
		h.add_child(vv)
		h.add_child(_boton_suave("Editar", func():
			capa.queue_free()
			_formulario(p["id"])))
		v.add_child(h)
	v.add_child(UI.boton("Cerrar", func(): capa.queue_free(), Vector2(0, 52)))


func _extra() -> void:
	_toast("Ejercicio extra", [Estado.registrar_ejercicio_extra()])
	_refrescar()


func _confirmar_borrar(id: String) -> void:
	var p := Misiones.propia(id)
	var capa := UI.capa_modal(self)
	var v := UI.centrado(capa, 620)
	v.add_child(UI.etiqueta("¿Borrar la misión?", 28, UI.ORO))
	v.add_child(UI.etiqueta(String(p.get("nombre", "")), 22, UI.TEXTO, true))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(UI.boton("Cancelar", func(): capa.queue_free(), Vector2(200, 56)))
	h.add_child(UI.boton("Borrar", func():
		Misiones.borrar_propia(id)
		capa.queue_free()
		_refrescar(), Vector2(200, 56)))
	v.add_child(h)


# ---------------------------------------------------------------------
# Formulario de misión propia
# ---------------------------------------------------------------------

func _formulario(id: String) -> void:
	var p := Misiones.propia(id)
	var datos := {
		"categoria": p.get("categoria", "trabajo"), "prioridad": p.get("prioridad", "media"),
		"dias": p.get("dias", []).duplicate(), "hora": p.get("hora", ""),
	}
	var capa := UI.capa_modal(self)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	capa.add_child(cc)
	var pan := UI.panel_color(Color(0.08, 0.04, 0.12, 0.98), Color("#ff3a5e"))
	pan.custom_minimum_size = Vector2(min(1080, size.x - 60), min(660, size.y - 40))
	cc.add_child(pan)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pan.add_child(sc)
	_registrar_desplazable(sc)
	var raiz := VBoxContainer.new()
	raiz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	raiz.add_theme_constant_override("separation", 10)
	sc.add_child(raiz)
	raiz.add_child(_titulo("EDITAR MISIÓN" if id != "" else "NUEVA MISIÓN"))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 20)
	raiz.add_child(cols)
	# Columna izquierda: textos
	var izq := VBoxContainer.new()
	izq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	izq.add_theme_constant_override("separation", 8)
	cols.add_child(izq)
	izq.add_child(UI.etiqueta("Nombre", 18, UI.TENUE))
	var nombre := LineEdit.new()
	nombre.text = p.get("nombre", "")
	nombre.placeholder_text = "Ej.: 30 sentadillas, estudiar 1 hora..."
	nombre.max_length = 60
	nombre.custom_minimum_size = Vector2(0, 52)
	izq.add_child(nombre)
	izq.add_child(UI.etiqueta("Descripción (opcional)", 18, UI.TENUE))
	var desc := LineEdit.new()
	desc.text = p.get("desc", "")
	desc.max_length = 120
	desc.custom_minimum_size = Vector2(0, 52)
	izq.add_child(desc)
	izq.add_child(UI.etiqueta("Pasos (opcional, uno por línea · al marcar todos se completa)", 18, UI.TENUE, true))
	var pasos := TextEdit.new()
	pasos.text = "\n".join(p.get("pasos", []))
	pasos.custom_minimum_size = Vector2(0, 150)
	pasos.add_theme_stylebox_override("normal", UI._caja(Color("#1a1022"), UI.ORO, 2))
	izq.add_child(pasos)
	# Columna derecha: opciones
	var der := VBoxContainer.new()
	der.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	der.add_theme_constant_override("separation", 8)
	cols.add_child(der)
	der.add_child(UI.etiqueta("Tipo (define la recompensa en el juego)", 18, UI.TENUE, true))
	var fila_cat := HFlowContainer.new()
	fila_cat.add_theme_constant_override("h_separation", 8)
	fila_cat.add_theme_constant_override("v_separation", 8)
	der.add_child(fila_cat)
	var efecto := UI.etiqueta("", 16, UI.ORO, true)
	var fila_pr := HBoxContainer.new()
	fila_pr.add_theme_constant_override("separation", 8)
	var fila_dias := HBoxContainer.new()
	fila_dias.add_theme_constant_override("separation", 6)
	var prog := CheckButton.new()
	prog.text = "Programar días y hora"
	prog.button_pressed = not datos["dias"].is_empty() or datos["hora"] != ""
	var caja_prog := VBoxContainer.new()
	var hora := OptionButton.new()
	var minuto := OptionButton.new()
	var ref := {}
	ref["f"] = func():
		for c in fila_cat.get_children():
			c.queue_free()
		for c in Datos.tareas["categorias"]:
			fila_cat.add_child(_chip(Misiones.nombre_categoria(c), datos["categoria"] == c, func():
				datos["categoria"] = c
				ref["f"].call(), Vector2(0, 46)))
		efecto.text = "Recompensa: " + String(Datos.tareas["categorias"][datos["categoria"]]["efecto"])
		for c in fila_pr.get_children():
			c.queue_free()
		for k in ["alta", "media", "baja"]:
			fila_pr.add_child(_chip(Datos.misiones["prioridades"][k]["nombre"], datos["prioridad"] == k, func():
				datos["prioridad"] = k
				ref["f"].call(), Vector2(110, 46)))
		for c in fila_dias.get_children():
			c.queue_free()
		for par in [[1, "L"], [2, "M"], [3, "X"], [4, "J"], [5, "V"], [6, "S"], [0, "D"]]:
			var dd: int = par[0]
			fila_dias.add_child(_chip(par[1], dd in datos["dias"], func():
				if dd in datos["dias"]:
					datos["dias"].erase(dd)
				else:
					datos["dias"].append(dd)
				ref["f"].call(), Vector2(52, 46)))
		caja_prog.visible = prog.button_pressed
	der.add_child(efecto)
	der.add_child(UI.etiqueta("Prioridad", 18, UI.TENUE))
	der.add_child(fila_pr)
	der.add_child(prog)
	der.add_child(caja_prog)
	caja_prog.add_child(UI.etiqueta("Días (ninguno = todos los días)", 16, UI.TENUE))
	caja_prog.add_child(fila_dias)
	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 8)
	fh.add_child(UI.etiqueta("Aparece desde las", 18, UI.TENUE))
	hora.custom_minimum_size = Vector2(100, 46)
	minuto.custom_minimum_size = Vector2(100, 46)
	var hm: Array = ["8", "0"]
	if String(datos["hora"]) != "":
		hm = Array(String(datos["hora"]).split(":"))
	for hh in 24:
		hora.add_item("%02d" % hh)
	hora.select(int(hm[0]))
	var minutos := [0, 15, 30, 45]
	for i in minutos.size():
		minuto.add_item("%02d" % minutos[i])
		if int(hm[1]) == minutos[i]:
			minuto.select(i)
	fh.add_child(hora)
	fh.add_child(UI.etiqueta(":", 20))
	fh.add_child(minuto)
	caja_prog.add_child(fh)
	prog.toggled.connect(func(_on): ref["f"].call())
	ref["f"].call()
	# Botones
	var aviso := UI.etiqueta("", 17, UI.ACENTO)
	raiz.add_child(aviso)
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 12)
	bot.alignment = BoxContainer.ALIGNMENT_END
	raiz.add_child(bot)
	bot.add_child(UI.boton("Cancelar", func(): capa.queue_free(), Vector2(180, 56)))
	bot.add_child(UI.boton("Guardar", func():
		if nombre.text.strip_edges() == "":
			aviso.text = "Ponle un nombre a la misión."
			return
		var lineas := []
		for l in pasos.text.split("\n"):
			lineas.append(l)
		var programar := prog.button_pressed
		Misiones.guardar_propia({
			"nombre": nombre.text, "desc": desc.text, "categoria": datos["categoria"],
			"prioridad": datos["prioridad"], "pasos": lineas,
			"dias": datos["dias"] if programar else [],
			"hora": ("%02d:%02d" % [hora.selected, minutos[minuto.selected]]) if programar else "",
		}, id)
		capa.queue_free()
		_toast("Misión actualizada" if id != "" else "Nueva misión creada", [nombre.text.strip_edges()])
		_refrescar(), Vector2(200, 56)))


# =====================================================================
# SEMANA
# =====================================================================

func _lateral_semana() -> void:
	lateral.add_child(_titulo("TU SEMANA"))
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 4)
	var nombres := ["L", "M", "X", "J", "V", "S", "D"]
	var dias := Misiones.dias_semana()
	for i in 7:
		var di: Dictionary = dias[i]
		var col := Color("#3ae889") if di["activo"] else (Color("#2a1838") if not di["futuro"] else Color("#160d1e"))
		var p := UI.panel_color(col if di["activo"] else Color(col, 0.9), UI.ORO if di["hoy"] else Color("#ff3a5e44"))
		p.custom_minimum_size = Vector2(38, 54)
		var l := UI.etiqueta(nombres[i], 18, Color("#120d1a") if di["activo"] else UI.TEXTO)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.add_child(l)
		fila.add_child(p)
	lateral.add_child(fila)
	var s := Misiones.semana()
	_dato(lateral, "Días activos", "%d/7" % s["dias"].size(), UI.ORO)
	_dato(lateral, "Racha", _dias(int(Estado.d["racha"])), UI.ORO)
	_dato(lateral, "Misiones completadas", str(int(Misiones.m()["total_misiones"])))
	_dato(lateral, "Entrenamientos", str(int(Misiones.entreno()["total"])))
	_dato(lateral, "Sesiones de enfoque", str(int(Misiones.enfoque()["sesiones"])))
	_dato(lateral, "Minutos enfocados", str(int(Misiones.enfoque()["minutos"])))
	lateral.add_child(UI.etiqueta("Un día cuenta como activo si completas al menos una misión, micro-orden, rutina o sesión de enfoque.", 15, UI.TENUE, true))


func _contenido_semana() -> void:
	contenido.add_child(_titulo("RETOS SEMANALES", "Se renuevan cada lunes"))
	var s := Misiones.semana()
	for r in s["retos"]:
		var prog := Misiones.progreso_reto(r)
		var meta := int(r["meta"])
		var listo := prog >= meta
		var reclamado: bool = s["reclamado"].has(r["id"])
		var h := _tarjeta(contenido, UI.ORO if listo else Color("#9c72ff"), reclamado)
		h.add_child(_icono(Datos.textura("ui", "mis_reto"), 60))
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 6)
		h.add_child(v)
		v.add_child(UI.etiqueta(Misiones.nombre_reto(r), 22))
		v.add_child(UI.barra(prog, meta, UI.ORO if listo else Color("#9c72ff"), 14))
		v.add_child(UI.etiqueta("%d / %d   ·   Premio: %s" % [prog, meta, Misiones.texto_premio(r["premio"])], 17, UI.TENUE, true))
		var b := UI.boton("Reclamado" if reclamado else ("¡Reclamar!" if listo else "En curso"), func():
			_recompensa("¡Reto semanal cumplido!", Misiones.reclamar_reto(r["id"])), Vector2(170, 56))
		b.disabled = reclamado or not listo
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
	contenido.add_child(UI.etiqueta("Los retos dan Púas Espectrales (suben la probabilidad de Despertar) o energía para combatir, además de XP.", 17, UI.TENUE, true))


# =====================================================================
# ACCIÓN
# =====================================================================

func _lateral_accion() -> void:
	lateral.add_child(_titulo("ACCIÓN"))
	for t in [["enfoque", "Enfoque", "mis_enfoque"], ["entreno", "Entrenamiento", "mis_ejercicio"]]:
		var b := _chip(t[1], sub_accion == t[0], func():
			sub_accion = t[0]
			_refrescar(), Vector2(0, 60))
		b.icon = Datos.textura("ui", t[2])
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 36)
		lateral.add_child(b)
	if sub_accion == "enfoque":
		var e := Misiones.enfoque()
		_dato(lateral, "Sesiones totales", str(int(e["sesiones"])), UI.ORO)
		_dato(lateral, "Minutos enfocados", str(int(e["minutos"])), UI.ORO)
		var cfg: Dictionary = Datos.misiones["enfoque"]
		_dato(lateral, "XP de enfoque hoy", "%d/%d" % [Misiones.xp_enfoque_hoy(), int(cfg["xp_tope_diario"])])
		lateral.add_child(UI.etiqueta("Enfocarte %d minutos o más en Práctica o en Trabajo cuenta como tarea real de ese tipo. Si es práctica, también habilita el Ensayo real." % int(cfg["minimo_para_tarea"]), 15, UI.TENUE, true))
	else:
		var t := Misiones.entreno()
		_dato(lateral, "Rutina de hoy", Misiones.tipo_rutina(), UI.ORO)
		_dato(lateral, "Entrenamientos", str(int(t["total"])), UI.ORO)
		lateral.add_child(UI.etiqueta("Alterna las rutinas A y B, 2 o 3 días por semana. Al terminar cuenta como tarea de Ejercicio (suma para el jefe y te da vida y ataque).", 15, UI.TENUE, true))
		var extra := _boton_suave("+ Ejercicio extra", _extra)
		extra.tooltip_text = "Suma al acumulado de ejercicio y quita 1 minuto de Desafinados"
		lateral.add_child(extra)


# ---------------------------------------------------------------------
# Enfoque
# ---------------------------------------------------------------------

func _contenido_enfoque() -> void:
	var cfg: Dictionary = Datos.misiones["enfoque"]
	if Misiones.enfoque_activo():
		var a: Dictionary = Misiones.enfoque()["activo"]
		var p := UI.panel_color(Color(0.09, 0.05, 0.13, 0.94), Color("#9c72ff"))
		contenido.add_child(p)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 10)
		p.add_child(v)
		var titulo := UI.etiqueta("DESCANSO" if bool(a["descanso"]) else "SESIÓN DE ENFOQUE · " + _nombre_tipo(a["tipo"]).to_upper(), 24, UI.ORO)
		titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(titulo)
		anillo = Control.new()
		anillo.custom_minimum_size = Vector2(0, 300)
		anillo.draw.connect(_dibujar_anillo.bind(anillo))
		v.add_child(anillo)
		var mid: String = a.get("mision", "")
		if mid != "":
			var mi := Misiones._buscar_hoy(mid)
			if not mi.is_empty():
				var lm := UI.etiqueta("Trabajando en: " + String(mi["nombre"]), 20, UI.TEXTO)
				lm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				v.add_child(lm)
		var lc := UI.etiqueta("Puedes salir del juego: el tiempo sigue corriendo.", 17, UI.TENUE)
		lc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(lc)
		var bc := UI.boton("Cancelar", func():
			Misiones.cancelar_enfoque()
			_refrescar(), Vector2(220, 56))
		bc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(bc)
		return
	# Preparar sesión
	var p2 := UI.panel_color(Color(0.09, 0.05, 0.13, 0.94), Color("#9c72ff"))
	contenido.add_child(p2)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 10)
	p2.add_child(v2)
	v2.add_child(_titulo("MODO ENFOQUE", "+%s XP por minuto · tope %d por día" % [str(cfg["xp_por_minuto"]), int(cfg["xp_tope_diario"])]))
	v2.add_child(UI.etiqueta("¿Cuánto vas a concentrarte?", 20))
	var fm := HBoxContainer.new()
	fm.add_theme_constant_override("separation", 10)
	for mn in cfg["minutos"]:
		fm.add_child(_chip("%d min" % int(mn), enfoque_min == int(mn), func():
			enfoque_min = int(mn)
			_refrescar(), Vector2(120, 54)))
	v2.add_child(fm)
	v2.add_child(UI.etiqueta("¿En qué?", 20))
	var ft := HBoxContainer.new()
	ft.add_theme_constant_override("separation", 10)
	for t in cfg["tipos"]:
		ft.add_child(_chip(t["nombre"], enfoque_tipo == t["id"], func():
			enfoque_tipo = t["id"]
			_refrescar(), Vector2(0, 54)))
	v2.add_child(ft)
	var fmis := HBoxContainer.new()
	fmis.add_theme_constant_override("separation", 10)
	fmis.add_child(UI.etiqueta("Misión (opcional)", 18, UI.TENUE))
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(420, 50)
	ob.add_item("Sin misión específica")
	var ids := [""]
	for mi in Misiones.pendientes_hoy():
		ob.add_item(mi["nombre"])
		ids.append(mi["id"])
		if mi["id"] == enfoque_mision:
			ob.select(ids.size() - 1)
	ob.item_selected.connect(func(i): enfoque_mision = ids[i])
	fmis.add_child(ob)
	v2.add_child(fmis)
	var bi := UI.boton("INICIAR ENFOQUE DE %d MIN" % enfoque_min, func():
		Misiones.iniciar_enfoque(enfoque_min, enfoque_tipo, enfoque_mision)
		_refrescar(), Vector2(0, 64))
	bi.add_theme_font_override("font", UI.FUENTE_ROCK)
	bi.add_theme_font_size_override("font_size", 30)
	v2.add_child(bi)
	# Descanso
	var p3 := UI.panel_color(Color(0.09, 0.05, 0.13, 0.94), Color("#3ae88966"))
	contenido.add_child(p3)
	var h3 := HBoxContainer.new()
	h3.add_theme_constant_override("separation", 10)
	p3.add_child(h3)
	h3.add_child(UI.etiqueta("DESCANSO", 22, UI.ORO))
	for mn in cfg["descanso"]:
		h3.add_child(_chip("%d min" % int(mn), descanso_min == int(mn), func():
			descanso_min = int(mn)
			_refrescar(), Vector2(110, 50)))
	var esp := Control.new()
	esp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h3.add_child(esp)
	h3.add_child(UI.boton("Iniciar descanso", func():
		Misiones.iniciar_enfoque(descanso_min, "libre", "", true)
		_refrescar(), Vector2(220, 50)))


func _nombre_tipo(t: String) -> String:
	for x in Datos.misiones["enfoque"]["tipos"]:
		if x["id"] == t:
			return x["nombre"]
	return t


func _dibujar_anillo(c: Control) -> void:
	var a: Dictionary = Misiones.enfoque()["activo"]
	if a.is_empty():
		return
	var total := float(int(a["minutos"]) * 60)
	var resta := float(Misiones.segundos_enfoque())
	var frac := clampf(1.0 - resta / total, 0.0, 1.0)
	var centro := c.size / 2.0
	var r: float = min(c.size.x, c.size.y) / 2.0 - 16.0
	var col := Color("#3ae889") if bool(a["descanso"]) else Color("#9c72ff")
	c.draw_arc(centro, r, 0, TAU, 96, Color(1, 1, 1, 0.1), 18.0, true)
	if frac > 0.0:
		c.draw_arc(centro, r, -PI / 2.0, -PI / 2.0 + TAU * frac, 96, col, 18.0, true)
	var txt := Estado.formato_tiempo(int(resta))
	var f: Font = UI.FUENTE_ROCK
	var tam := 84
	var ancho := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	c.draw_string(f, centro + Vector2(-ancho / 2.0, 28), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, UI.TEXTO)
	var sub := "respira" if bool(a["descanso"]) else "concéntrate"
	var a2 := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	c.draw_string(f, centro + Vector2(-a2 / 2.0, 66), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UI.TENUE)


func _al_terminar_enfoque(res: Dictionary) -> void:
	res["visto"] = true
	_mostrar_resultado_enfoque(res)
	_refrescar()


func _mostrar_resultado_enfoque(res: Dictionary) -> void:
	if bool(res["descanso"]):
		UI.aviso(self, "Descanso terminado", "Listo para la siguiente sesión.")
	else:
		var msgs: Array = res["msgs"]
		UI.aviso(self, "¡Sesión completada!", "%d minutos de enfoque.\n%s" % [int(res["minutos"]), "\n".join(msgs)])


# ---------------------------------------------------------------------
# Entrenamiento
# ---------------------------------------------------------------------

func _contenido_entreno() -> void:
	var t := Misiones.entreno()
	var ru := Misiones.rutina()
	var hechas := 0
	var total := 0
	for ej in ru["ejercicios"]:
		hechas += min(Misiones.series_hechas(ej["id"]), int(ej["series"]))
		total += int(ej["series"])
	contenido.add_child(_titulo("RUTINA %s · %s" % [Misiones.tipo_rutina(), String(ru["nombre"]).to_upper()], "+%d XP al terminar" % int(Datos.misiones["entrenamiento"]["xp"])))
	contenido.add_child(UI.barra(hechas, total, Color("#ff5a4e"), 16))
	if bool(t["hecho"]):
		var p := UI.panel_color(Color(0.09, 0.05, 0.13, 0.94), UI.ORO)
		contenido.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		p.add_child(v)
		v.add_child(UI.etiqueta("¡SESIÓN COMPLETADA!", 30, UI.ORO))
		v.add_child(UI.etiqueta("¿Cómo se sintió? Así ajusto la próxima rutina.", 20))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		for op in [["facil", "Fácil"], ["ok", "Adecuado"], ["dificil", "Difícil"]]:
			h.add_child(UI.boton(op[1], func():
				_toast("Entrenamiento", [Misiones.opinar_entreno(op[0])])
				_refrescar(), Vector2(200, 60)))
		v.add_child(h)
	else:
		var g := _grilla(2)
		contenido.add_child(g)
		for ej in ru["ejercicios"]:
			var n := Misiones.series_hechas(ej["id"])
			var listo := n >= int(ej["series"])
			var h2 := _tarjeta(g, Color("#ff5a4e"), listo)
			var v2 := VBoxContainer.new()
			v2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h2.add_child(v2)
			v2.add_child(UI.etiqueta(ej["nombre"], 20, UI.TENUE if listo else UI.TEXTO, true))
			v2.add_child(UI.etiqueta(ej["desc"], 15, UI.TENUE, true))
			v2.add_child(UI.etiqueta("Objetivo: %d × %d %s" % [int(ej["series"]), Misiones.reps(ej), ej["unidad"]], 16, UI.ORO))
			var b := UI.boton("Hecho" if listo else "Serie %d/%d" % [n + 1, int(ej["series"])], func():
				Misiones.hacer_serie(ej["id"])
				_refrescar(), Vector2(140, 52))
			b.disabled = listo
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h2.add_child(b)
		var bf := UI.boton("Finalizar sesión", func(): _recompensa("¡Entrenamiento completado!", Misiones.terminar_entreno()), Vector2(0, 60))
		bf.disabled = not Misiones.rutina_completa()
		contenido.add_child(bf)
	contenido.add_child(UI.etiqueta(String(Datos.misiones["entrenamiento"]["aviso"]), 16, UI.TENUE, true))
