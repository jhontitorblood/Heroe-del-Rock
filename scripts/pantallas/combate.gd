extends "res://scripts/pantallas/pantalla.gd"
## Pantalla de combate por turnos + Despertar espectral al ganar.

const Batalla = preload("res://scripts/core/batalla.gd")
const DueloMotor = preload("res://scripts/duelo/duelo_motor.gd")
const DueloPista = preload("res://scripts/duelo/duelo_pista.gd")
const DueloChart = preload("res://scripts/duelo/duelo_chart.gd")
const DueloUI = preload("res://scripts/duelo/duelo_ui.gd")
const Biblioteca = preload("res://scripts/duelo/duelo_biblioteca.gd")
const Ajustes = preload("res://scripts/duelo/duelo_ajustes.gd")
const Progreso = preload("res://scripts/duelo/duelo_progreso.gd")

var b: Batalla
var zona: Dictionary
var nodo: Dictionary
var info_enemigos: Dictionary
var tarjetas := {}  # uid -> {boton, hp, hp_txt, est, med, img}
var lbl_turno: Label
var lbl_info: Label
var caja_habs: HBoxContainer
var barra_banda: ProgressBar
var btn_usar: Button
var btn_auto: Button
var seleccion := ""
var orden_box: HBoxContainer
var ultimo_actor = null
var ultima_hab := ""
var golpe_sonado := false
var parlantes: Array[AudioStreamPlayer] = []
var campo: Control

# Duelo estilo Guitar Hero (ver scripts/duelo/): las batallas se juegan tocando una canción
var duelo_activo := false  # este combate es un duelo musical
var motor: DueloMotor
var pista: DueloPista
var cancion := {}  # ficha de la canción elegida (Biblioteca)
var chart_duelo := {}  # chart leído de esa canción
var seg_duelo := {}  # tramo que se juega: {inicio, fin}
var botones_def := {}  # uid -> botón de su definitiva
var btn_banda: Button
var panel_capa: Control = null
var desliza_duelo: Node = null
var motivo_clasico := ""
var duelo_asistido := false  # se usó Auto durante el duelo: no cuenta para desbloquear
var desbloqueos := []  # textos de dificultades desbloqueadas en este combate
var error_chart := ""
var acum_dano := {}
var t_anim := {}
var tw_unidad := {}
var t_acum := 0.0
var t_refresco := 0.0
var t_sonido := 0.0
signal panel_resuelto(modo: String)

# Formaciones (x, y de los pies) según cantidad de combatientes por lado; los enemigos se reflejan
const FORMACIONES := {
	1: [[0.24, 0.62]],
	2: [[0.17, 0.42], [0.31, 0.86]],
	3: [[0.12, 0.36], [0.30, 0.62], [0.12, 0.90]],
	4: [[0.08, 0.32], [0.24, 0.50], [0.08, 0.72], [0.24, 0.90]],
	5: [[0.07, 0.28], [0.21, 0.44], [0.35, 0.60], [0.07, 0.74], [0.21, 0.90]],
}
## Puesto del centro en cada formación (para el personaje importante)
const CENTRO_FORMACION := {1: 0, 2: 0, 3: 1, 4: 1, 5: 2}
const TAM_SPRITE := {1: 210, 2: 185, 3: 155, 4: 135, 5: 125}


## Efecto de impacto dibujado a mano, distinto para cada clase musical.
class EfectoGolpe extends Control:
	const DURACION := 0.55
	var tipo := "guitarrista"
	var t := 0.0
	var semilla := randi()

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 5

	func _process(delta: float) -> void:
		t += delta
		if t >= DURACION:
			queue_free()
		else:
			queue_redraw()

	func _draw() -> void:
		var p := t / DURACION
		var a := 1.0 - p
		var c := size * Vector2(0.5, 0.45)
		var r := size.x * 0.5
		var rng := RandomNumberGenerator.new()
		rng.seed = semilla
		match tipo:
			"guitarrista", "charanguista", "laudista":
				# Chispas que saltan hacia afuera
				for i in 12:
					var ang := rng.randf() * TAU
					var largo := r * (0.15 + 0.15 * rng.randf())
					var d0 := r * (0.1 + 0.7 * p)
					var dir := Vector2(cos(ang), sin(ang))
					var col := Color("#ffd23a") if i % 2 == 0 else Color("#ff6a2a")
					draw_line(c + dir * d0, c + dir * (d0 + largo), Color(col, a), 4.0, true)
			"bajista":
				# Ondas graves que se expanden
				for i in 3:
					var pr := clampf(p * 1.4 - i * 0.2, 0.0, 1.0)
					if pr > 0:
						draw_arc(c, r * 0.15 + r * 0.6 * pr, 0, TAU, 40, Color(Color("#4a8bff"), (1.0 - pr) * a), 6.0, true)
			"baterista", "tamborilero", "timbalero", "marimbista", "maraquero", "platillero", "vibraslapista":
				# Golpe seco: estrella de impacto y aro
				var pts := PackedVector2Array()
				for i in 16:
					var ang2 := TAU * i / 16.0
					var rr := (r * 0.45 if i % 2 == 0 else r * 0.2) * (0.6 + 0.6 * p)
					pts.append(c + Vector2(cos(ang2), sin(ang2)) * rr)
				draw_colored_polygon(pts, Color(Color("#ffe07a"), a * 0.85))
				draw_arc(c, r * (0.3 + 0.5 * p), 0, TAU, 40, Color(Color("#ffb02e"), a), 5.0, true)
			"vocalista", "corista", "orador":
				# Notas musicales que suben
				for i in 5:
					var x := c.x + (rng.randf() - 0.5) * r * 1.2
					var y := c.y + r * 0.3 - p * r * (0.6 + 0.5 * rng.randf())
					var col2 := Color(Color("#ff7ad9") if i % 2 == 0 else Color("#ffffff"), a)
					draw_circle(Vector2(x, y), 7.0, col2)
					draw_line(Vector2(x + 6, y), Vector2(x + 6, y - 24), col2, 3.0)
					draw_line(Vector2(x + 6, y - 24), Vector2(x + 16, y - 18), col2, 3.0)
			"tecladista", "thereminista":
				# Fallas digitales: cuadros que parpadean
				for i in 14:
					var q := Vector2((rng.randf() - 0.5) * r * 1.3, (rng.randf() - 0.5) * r * 1.3) * (0.5 + p)
					var lado := 6.0 + rng.randf() * 12.0
					if rng.randf() < 0.75:
						draw_rect(Rect2(c + q, Vector2(lado, lado)), Color(Color("#c05cff") if i % 3 else Color("#5ef2ff"), a))
			"vientista", "clarinetista":
				# Ráfagas de viento en espiral
				for k in 3:
					var base := TAU * k / 3.0 + p * 4.0
					var pts3 := PackedVector2Array()
					for i in 16:
						var ang3 := base + i * 0.25
						pts3.append(c + Vector2(cos(ang3), sin(ang3)) * (r * 0.1 + i * r * 0.03 * (0.6 + p)))
					draw_polyline(pts3, Color(Color("#8be83a"), a), 4.0, true)
			_:
				draw_arc(c, r * (0.2 + 0.5 * p), 0, TAU, 32, Color(1, 1, 1, a), 5.0, true)


## Sombra elíptica bajo los pies: normal, turno (anillo dorado) u objetivo (anillo que late).
class Sombra extends Control:
	var modo := 0
	var color_objetivo := Color.RED
	var t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if modo == 2:
			t += delta
			queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		var pts := PackedVector2Array()
		for i in 33:
			var a := TAU * i / 32.0
			pts.append(c + Vector2(cos(a) * c.x, sin(a) * c.y))
		draw_colored_polygon(pts.slice(0, 32), Color(0, 0, 0, 0.5))
		if modo == 1:
			draw_polyline(pts, Color("#ffd23a"), 4.0, true)
		elif modo == 2:
			draw_polyline(pts, Color(color_objetivo, 0.5 + 0.5 * sin(t * 7.0)), 4.0, true)
var esperando_jugador := false
var auto := false
var terminado := false
var fase2_hecha := false
var shader_madera: Shader
var shader_distorsion: Shader
var jefe_fase2_uid := ""

## La Viudita alterna sus dos apariencias cada 2 s, durante 1 s, cuando el jefe baja de la mitad de vida.
const VIUDITA_PERIODO := 2.0
const VIUDITA_GLITCH := 1.0


func _ready() -> void:
	zona = Datos.zona(params["zona"])
	nodo = Datos.nodo(params["zona"], params["nodo"])
	info_enemigos = Estado.enemigos_de_nodo(zona, nodo)
	# Música de batalla de la zona (un combate puede desactivarla con "musica_batalla": "")
	Sonido.batalla(String(nodo.get("musica_batalla", zona.get("musica_batalla", ""))), float(zona.get("musica_batalla_inicio", 0)))
	b = Batalla.new()
	b.quimica = Estado.d["quimica"]
	if bool(Estado.d.get("en_sintonia", false)):
		b.bonus_dano_aliados = float(Datos.reglas["ensayo"]["real"]["bonus_dano"])
	for m in Estado.equipo_combate():
		b.agregar(m, Batalla.ALIADO)
	var i := 0
	for id in info_enemigos["ids"]:
		b.agregar({"uid": "e%d" % i, "base_id": id, "nivel": int(info_enemigos["nivel"]), "espectral": Datos.cambia_forma(String(params["zona"])),
			"fuerza": info_enemigos["fuerza"], "fuerza_hp": info_enemigos["fuerza_hp"]}, Batalla.ENEMIGO)
		Estado.d["encontrados"][id] = true
		i += 1
	var bonus := b.preparar_bonus_banda()
	duelo_activo = _duelo_disponible()
	_construir()
	if not bonus.is_empty():
		lbl_info.text = "%s Tu equipo junta %s tipos de instrumento distintos: +%d%% de daño y la Definitiva de banda se carga más rápido." % [
			bonus["nombre"], "las 5" if bonus["nombre"].contains("Orquesta") else "3 o más", int(float(bonus["dano"]) * 100)]
		await get_tree().create_timer(1.6).timeout
		if not is_inside_tree():
			return
	if duelo_activo:
		_duelo_flujo()
	else:
		_siguiente()


# ---------------------------------------------------------------------
# Interfaz
# ---------------------------------------------------------------------

func _construir() -> void:
	UI.fondo(self, Datos.textura("escenarios", nodo.get("fondo", "")), float(nodo.get("oscurecer_fondo", 0.3)))
	var m := UI.margen(self, 16)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	v.add_child(top)
	lbl_turno = UI.etiqueta("", 20, UI.ORO)
	lbl_turno.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_turno.clip_text = true
	top.add_child(lbl_turno)
	# Orden de turnos: quién actúa ahora y después
	orden_box = HBoxContainer.new()
	orden_box.add_theme_constant_override("separation", 4)
	orden_box.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(orden_box)
	btn_auto = UI.boton("Auto: NO", _alternar_auto, Vector2(150, 50))
	top.add_child(btn_auto)
	top.add_child(UI.boton("Retirarse", _retirarse, Vector2(150, 50)))

	# Campo de batalla: sprites libres en formación (aliados a la izquierda, enemigos a la derecha)
	campo = Control.new()
	campo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	campo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(campo)
	var colocados := []
	for lado in [Batalla.ALIADO, Batalla.ENEMIGO]:
		var lista := b.lado(lado, false)
		var n: int = clamp(lista.size(), 1, 5)
		var form: Array = FORMACIONES[n]
		var tam: int = TAM_SPRITE[n]
		# En combates de sublíder, líder o jefe el personaje importante (el primero) va al centro
		var puestos := range(lista.size())
		if lado == Batalla.ENEMIGO and nodo.get("tipo", "") in ["sublider", "lider", "jefe"] \
				and not bool(info_enemigos.get("aleatorio", false)) and lista.size() >= 3:
			var centro: int = CENTRO_FORMACION[n]
			puestos = range(1, lista.size())
			puestos.insert(centro, 0)
		for k in lista.size():
			var i: int = puestos[k]
			var p: Array = form[min(k, form.size() - 1)]
			var fx: float = p[0] if lado == Batalla.ALIADO else 1.0 - p[0]
			colocados.append([float(p[1]), _unidad(lista[i], fx, float(p[1]), tam)])
	# Los de más abajo se dibujan delante
	colocados.sort_custom(func(x, y): return x[0] < y[0])
	for c in colocados:
		campo.add_child(c[1])

	var abajo := UI.panel()
	v.add_child(abajo)
	var av := VBoxContainer.new()
	abajo.add_child(av)
	var fila_info := HBoxContainer.new()
	av.add_child(fila_info)
	lbl_info = UI.etiqueta("", 20, UI.TEXTO, true)
	lbl_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_info.custom_minimum_size = Vector2(0, 40)
	fila_info.add_child(lbl_info)
	btn_usar = UI.boton("Usar", _usar_sin_objetivo, Vector2(140, 52))
	btn_usar.visible = false
	fila_info.add_child(btn_usar)
	var fila_banda := HBoxContainer.new()
	av.add_child(fila_banda)
	fila_banda.add_child(UI.etiqueta("Banda ", 16, UI.TENUE))
	barra_banda = UI.barra(0, 100, Color("#ff3a5e"), 10)
	barra_banda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	barra_banda.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fila_banda.add_child(barra_banda)
	caja_habs = HBoxContainer.new()
	caja_habs.add_theme_constant_override("separation", 8)
	av.add_child(caja_habs)
	_refrescar()
	if duelo_activo:
		_duelo_ajustar_ui()


## Un combatiente en el campo: sombra bajo los pies, sprite sin recuadro y barras debajo.
func _unidad(u, fx: float, fy: float, s: int) -> Control:
	var n := Control.new()
	n.anchor_left = fx
	n.anchor_right = fx
	n.anchor_top = fy
	n.anchor_bottom = fy
	n.offset_left = -s / 2.0
	n.offset_right = s / 2.0
	n.offset_top = -s
	n.offset_bottom = 50
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sombra := Sombra.new()
	sombra.position = Vector2(s * 0.14, s * 0.88)
	sombra.size = Vector2(s * 0.72, s * 0.2)
	sombra.color_objetivo = Color("#ff4a4a") if u.lado == Batalla.ENEMIGO else UI.ESPECTRAL
	n.add_child(sombra)
	# Ser que acompaña al jefe en su segunda fase (stand detrás, Viudita a su lado): no es combatiente
	var apoyo: TextureRect = null
	if u.apoyo != "":
		apoyo = TextureRect.new()
		apoyo.texture = Datos.sprite(u.apoyo, false)
		apoyo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		apoyo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		apoyo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		apoyo.flip_h = u.voltear()
		if u.stand.is_empty():
			# Viudita: a un costado, un poco más chica y translúcida
			apoyo.size = Vector2(s * 0.8, s * 0.8)
			apoyo.position = Vector2(s * 0.62, s * 0.18)
			apoyo.modulate = Color(0.85, 0.85, 1.0, 0.85)
		else:
			# Stand: detrás del jefe, más grande y fantasmal
			apoyo.size = Vector2(s * 1.35, s * 1.35)
			apoyo.position = Vector2(s * 0.05, -s * 0.5)
			apoyo.modulate = Color(0.85, 0.6, 1.3, 0.75)
		n.add_child(apoyo)
	n.pivot_offset = Vector2(s / 2.0, s)
	n.scale = Vector2(u.escala, u.escala)
	var spr := TextureRect.new()
	spr.texture = Datos.sprite(u.imagen, u.espectral)
	if u.madera:
		spr.material = _material_madera()
	spr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	spr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	spr.size = Vector2(s, s)
	spr.pivot_offset = Vector2(s / 2.0, s * 0.95)
	spr.flip_h = u.voltear()
	spr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_child(spr)
	# Zona tocable para elegir objetivo
	var bt := Button.new()
	for estado in ["normal", "hover", "pressed", "focus", "disabled"]:
		bt.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	bt.position = Vector2(s * 0.12, s * 0.05)
	bt.size = Vector2(s * 0.76, s * 0.95)
	bt.pressed.connect(_tocar_tarjeta.bind(u.uid))
	n.add_child(bt)
	# Barras bajo los pies
	var barras := VBoxContainer.new()
	barras.position = Vector2(-s * 0.1, s + 2)
	barras.size = Vector2(s * 1.2, 48)
	barras.add_theme_constant_override("separation", 2)
	barras.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_child(barras)
	var rz := Datos.rareza(u.rareza)
	var color_nombre: Color = Color(rz["color"]) if u.lado == Batalla.ENEMIGO else (UI.ESPECTRAL if u.espectral else UI.ORO)
	var fila_nom := HBoxContainer.new()
	fila_nom.alignment = BoxContainer.ALIGNMENT_CENTER
	fila_nom.add_theme_constant_override("separation", 4)
	fila_nom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fila_nom.add_child(UI.icono_tipo(u.familia, 20))
	var nom := _texto(u.nombre, 14, color_nombre)
	nom.clip_text = false
	fila_nom.add_child(nom)
	barras.add_child(fila_nom)
	var hp := UI.barra(u.hp, u.hp_max, Color("#3ae889") if u.lado == Batalla.ALIADO else Color("#ff4a4a"), 9)
	hp.custom_minimum_size.x = s * 0.8
	hp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	barras.add_child(hp)
	var med := UI.barra(u.medidor, 100, Color("#ffd23a"), 5)
	med.custom_minimum_size.x = s * 0.8
	med.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	barras.add_child(med)
	var hp_txt := _texto("", 12, UI.TEXTO)
	barras.add_child(hp_txt)
	for c in barras.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Respiración: leve balanceo continuo
	var bob := spr.create_tween().set_loops()
	bob.tween_interval(randf() * 0.8)
	bob.tween_property(spr, "position:y", -4.0, 0.9).set_trans(Tween.TRANS_SINE)
	bob.tween_property(spr, "position:y", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
	tarjetas[u.uid] = {"nodo": n, "spr": spr, "sombra": sombra, "hp": hp, "hp_txt": hp_txt, "med": med, "lado": u.lado, "apoyo": apoyo,
		"tex_normal": spr.texture, "tex_ataque": Datos.sprite_ataque(u.imagen, u.espectral)}
	return n


func _texto(t: String, tam: int, color: Color) -> Label:
	var l := UI.etiqueta(t, tam, color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.clip_text = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _refrescar() -> void:
	_refrescar_unidades()
	_dibujar_orden()
	if b.actual:
		lbl_turno.text = "Ronda %d · Turno de %s" % [b.ronda, b.actual.nombre]


## Barras de vida y medidores de todos (sin tocar el orden de turnos).
func _refrescar_unidades() -> void:
	for u in b.unidades:
		var t: Dictionary = tarjetas[u.uid]
		t["hp"].max_value = u.hp_max
		t["hp"].value = u.hp
		var txt: String = "Nv %d · %d / %d" % [u.nivel, u.hp, u.hp_max] if u.vivo() else "Fuera de combate"
		var est: String = u.texto_estados()
		if est != "" and u.vivo():
			txt += " · " + est
		t["hp_txt"].text = txt
		t["med"].value = u.medidor
		t["nodo"].modulate = Color(1, 1, 1, 0.15) if u.vivo() and u.escondido > 0 else (Color(1, 1, 1) if u.vivo() else Color(1, 1, 1, 0.35))
		if u.vivo() and u.escondido > 0:
			t["hp_txt"].text = "Escondido por el Duende"
	barra_banda.value = b.medidor_banda


func _dibujar_orden() -> void:
	if orden_box == null or duelo_activo:
		return
	for c in orden_box.get_children():
		c.queue_free()
	var primero := true
	var separado := false
	for par in b.orden_proximo(8):
		var u = par[0]
		if par[1] and not separado:
			separado = true
			var sep := UI.etiqueta("|", 26, UI.TENUE)
			orden_box.add_child(sep)
		var marco := PanelContainer.new()
		var est := StyleBoxFlat.new()
		est.bg_color = Color(0, 0, 0, 0.6)
		est.border_color = UI.ORO if primero else (UI.ESPECTRAL if u.lado == Batalla.ALIADO else Color("#ff4a4a"))
		est.set_border_width_all(3 if primero else 2)
		est.set_corner_radius_all(8)
		marco.add_theme_stylebox_override("panel", est)
		var tam := 54 if primero else 42
		var img := UI.imagen(Datos.sprite(u.imagen, u.espectral), Vector2(tam, tam))
		img.flip_h = u.voltear()
		marco.add_child(img)
		UI.marcar_tipo(img, u.familia, 18 if primero else 15)
		marco.tooltip_text = u.nombre
		if par[1]:
			marco.modulate = Color(1, 1, 1, 0.6)
		orden_box.add_child(marco)
		primero = false


func _resaltar(validos: Array) -> void:
	var ids := validos.map(func(x): return x.uid)
	for u in b.unidades:
		var so: Sombra = tarjetas[u.uid]["sombra"]
		if u == b.actual:
			so.modo = 1
		elif u.uid in ids:
			so.modo = 2
		else:
			so.modo = 0
		so.queue_redraw()


# ---------------------------------------------------------------------
# Animaciones de los combatientes
# ---------------------------------------------------------------------

func _anim_accion(uid: String, id: String) -> void:
	var t: Dictionary = tarjetas.get(uid, {})
	if t.is_empty():
		return
	var spr: TextureRect = t["spr"]
	var tw := spr.create_tween()
	if float(b.hab(id).get("poder", 0)) > 0:
		# Embestida hacia el rival, con la imagen de ataque solo durante el golpe
		var dir := 1.0 if t["lado"] == Batalla.ALIADO else -1.0
		if t["tex_ataque"] != null:
			spr.texture = t["tex_ataque"]
		tw.tween_property(spr, "position:x", dir * 55.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.12)
		tw.tween_property(spr, "position:x", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func(): spr.texture = t["tex_normal"])
	else:
		# Apoyo: pequeño salto con brillo
		tw.set_parallel(true)
		tw.tween_property(spr, "scale", Vector2(1.08, 1.08), 0.14)
		tw.tween_property(spr, "modulate", Color(1.4, 1.4, 1.7), 0.14)
		tw.chain().tween_property(spr, "scale", Vector2.ONE, 0.18)
		tw.parallel().tween_property(spr, "modulate", Color.WHITE, 0.18)


## Efecto visual de impacto según la clase de quien ataca.
func _efecto_golpe(uid: String, clase: String) -> void:
	var t: Dictionary = tarjetas.get(uid, {})
	if t.is_empty():
		return
	var nd: Control = t["nodo"]
	var fx := EfectoGolpe.new()
	fx.tipo = clase
	var s: float = nd.size.x
	fx.size = Vector2(s, s)
	fx.position = nd.global_position - global_position + Vector2(0, s * 0.05)
	add_child(fx)


func _anim_golpe(uid: String) -> void:
	var t: Dictionary = tarjetas.get(uid, {})
	if t.is_empty():
		return
	var spr: TextureRect = t["spr"]
	spr.modulate = Color(1.8, 0.45, 0.45)
	var tw := spr.create_tween()
	tw.tween_property(spr, "position:x", 9.0, 0.04)
	tw.tween_property(spr, "position:x", -9.0, 0.06)
	tw.tween_property(spr, "position:x", 0.0, 0.05)
	tw.parallel().tween_property(spr, "modulate", Color.WHITE, 0.25)


func _anim_brillo(uid: String, color: Color) -> void:
	var t: Dictionary = tarjetas.get(uid, {})
	if t.is_empty():
		return
	var spr: TextureRect = t["spr"]
	spr.modulate = color
	spr.create_tween().tween_property(spr, "modulate", Color.WHITE, 0.4)


func _anim_cae(uid: String, cae: bool) -> void:
	var t: Dictionary = tarjetas.get(uid, {})
	if t.is_empty():
		return
	var spr: TextureRect = t["spr"]
	var dir := -1.0 if t["lado"] == Batalla.ALIADO else 1.0
	spr.create_tween().tween_property(spr, "rotation_degrees", dir * 14.0 if cae else 0.0, 0.3)


func _mostrar_habilidades(u) -> void:
	for c in caja_habs.get_children():
		c.queue_free()
	if u == null or u.lado != Batalla.ALIADO:
		return
	for o in b.opciones(u):
		var h: Dictionary = o["h"]
		var txt: String = h.get("nombre", o["id"])
		if int(o["cd"]) > 0:
			txt += " (%d)" % int(o["cd"])
		if o.get("definitiva", false):
			txt = "DEF: " + txt
		if o.get("banda", false):
			txt = "BANDA"
		var bt := UI.boton(txt, _elegir_habilidad.bind(o["id"]), Vector2(0, 56))
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.add_theme_font_size_override("font_size", 17)
		bt.disabled = not bool(o["ok"])
		bt.clip_text = true
		caja_habs.add_child(bt)


# ---------------------------------------------------------------------
# Flujo de turnos
# ---------------------------------------------------------------------

func _siguiente() -> void:
	while true:
		if await _termino():
			return
		var ev := b.siguiente_turno()
		var saltar := false
		for e in ev:
			if e["t"] in ["aturdido", "salta"]:
				saltar = true
		await _mostrar(ev)
		if not is_inside_tree():
			return
		if await _termino():
			return
		if not saltar:
			break
	var u = b.actual
	seleccion = ""
	btn_usar.visible = false
	_refrescar()
	_resaltar([])
	if u.lado == Batalla.ALIADO and not auto:
		esperando_jugador = true
		lbl_info.text = "Turno de %s: elige una habilidad." % u.nombre
		_mostrar_habilidades(u)
	else:
		esperando_jugador = false
		_mostrar_habilidades(null)
		await get_tree().create_timer(0.45).timeout
		if not is_inside_tree():
			return
		var el := b.ia_elegir(u)
		await _accion(u, el["id"], el["obj"])


func _elegir_habilidad(id: String) -> void:
	if not esperando_jugador:
		return
	seleccion = id
	var h := b.hab(id)
	lbl_info.text = "%s: %s" % [h.get("nombre", id), h.get("desc", "")]
	if b.necesita_objetivo(id):
		btn_usar.visible = false
		lbl_info.text += "   → Toca el objetivo."
		_resaltar(b.objetivos_validos(b.actual, id))
	else:
		btn_usar.visible = true
		_resaltar(b.objetivos_validos(b.actual, id))


func _tocar_tarjeta(uid: String) -> void:
	if duelo_activo:
		_duelo_apuntar(uid)
		return
	if not esperando_jugador or seleccion == "" or not b.necesita_objetivo(seleccion):
		return
	var t = b.por_uid(uid)
	if not t in b.objetivos_validos(b.actual, seleccion):
		return
	_accion(b.actual, seleccion, t)


func _usar_sin_objetivo() -> void:
	if esperando_jugador and seleccion != "":
		_accion(b.actual, seleccion, null)


func _accion(u, id: String, obj) -> void:
	esperando_jugador = false
	btn_usar.visible = false
	_mostrar_habilidades(null)
	var ev := b.ejecutar(u, id, obj)
	await _mostrar(ev)
	if not is_inside_tree():
		return
	_siguiente()


func _mostrar(eventos: Array) -> void:
	for e in eventos:
		var uid: String = e.get("obj", "")
		var t: Dictionary = tarjetas.get(uid, {})
		var pos := Vector2.ZERO
		if not t.is_empty():
			var nd: Control = t["nodo"]
			pos = nd.global_position - global_position + Vector2(nd.size.x * 0.3, nd.size.y * 0.12)
		match e["t"]:
			"ronda":
				lbl_turno.text = "Ronda %d" % int(e["valor"])
			"accion":
				var u = b.por_uid(e["obj"])
				lbl_info.text = "%s usa %s" % [u.nombre, e["nombre"]]
				_anim_accion(uid, e.get("id", ""))
				ultimo_actor = u
				ultima_hab = e.get("id", "")
				golpe_sonado = false
				if float(b.hab(ultima_hab).get("poder", 0)) > 0:
					_sonar(Datos.sonido_ataque(u.base_id))
				await get_tree().create_timer(0.3).timeout
			"dano":
				var txt := "-%d" % int(e["valor"])
				if String(e.get("nota", "")) != "":
					txt += "  " + String(e["nota"])
				UI.flotante(self, txt, Color("#ff5a5a"), pos)
				_anim_golpe(uid)
				if ultimo_actor != null and String(e.get("nota", "")) != "Quemadura":
					_efecto_golpe(uid, ultimo_actor.clase)
					# Un solo golpe por acción, aunque el ataque alcance a varios
					if not golpe_sonado:
						golpe_sonado = true
						var fuerte := bool(b.hab(ultima_hab).get("definitiva", false))
						_sonar(Datos.sonido("golpe_fuerte" if fuerte else "golpe"), -3.0)
			"cura":
				UI.flotante(self, "+%d" % int(e["valor"]), Color("#5aff8a"), pos)
				_anim_brillo(uid, Color(0.6, 1.6, 0.7))
			"estado":
				UI.flotante(self, e["texto"], UI.ESPECTRAL, pos + Vector2(0, 30))
			"cae":
				UI.flotante(self, "¡Cae!", Color("#aaaaaa"), pos + Vector2(0, 30))
				_anim_cae(uid, true)
				if t.get("apoyo") != null:
					await _desenlace(uid)
			"revive":
				UI.flotante(self, "¡Revive!", UI.ORO, pos)
				_anim_cae(uid, false)
				_anim_brillo(uid, Color(1.8, 1.6, 0.8))
			"stand":
				lbl_info.text = "El stand de %s toca como %s..." % [b.por_uid(uid).nombre, e["nombre"]]
				UI.flotante(self, e["nombre"], Color("#c07aff"), pos + Vector2(0, -30))
				if t.get("apoyo") != null:
					_anim_apoyo(t["apoyo"], Color(1.4, 0.9, 1.8, 0.9))
				await get_tree().create_timer(0.45).timeout
			"esconde":
				var por = b.por_uid(e.get("por", ""))
				lbl_info.text = "¡El Duende esconde a %s!" % b.por_uid(uid).nombre
				if por != null and tarjetas.get(por.uid, {}).get("apoyo") != null:
					_anim_apoyo(tarjetas[por.uid]["apoyo"], Color(1.5, 1.4, 1.0, 1.0))
				UI.flotante(self, "¡Escondido!", Color("#ffd23a"), pos)
				var te := create_tween()
				te.tween_property(t["nodo"], "modulate:a", 0.15, 0.5)
				await te.finished
			"vuelve":
				lbl_info.text = "%s vuelve a la batalla." % b.por_uid(uid).nombre
				UI.flotante(self, "¡Volví!", Color("#3ae889"), pos)
				var tv := create_tween()
				tv.tween_property(t["nodo"], "modulate:a", 1.0, 0.4)
				await tv.finished
			"potencia":
				lbl_info.text = "¡La Viudita potencia a %s!" % b.por_uid(uid).nombre
				if t.get("apoyo") != null:
					_anim_apoyo(t["apoyo"], Color(1.6, 1.6, 2.0, 1.0))
				var nd2: Control = t["nodo"]
				var tg := create_tween()
				tg.tween_property(nd2, "scale", Vector2.ONE * float(e["escala"]), 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				_anim_brillo(uid, Color(1.5, 1.2, 1.6))
				UI.flotante(self, "+Def  +%d vida" % int(e["valor"]), Color("#c0c8ff"), pos)
				await get_tree().create_timer(0.6).timeout
			"aturdido":
				var u2 = b.por_uid(e["obj"])
				lbl_info.text = "%s está aturdido y pierde su turno." % u2.nombre
				UI.flotante(self, "Aturdido", UI.ESPECTRAL, pos)
				await get_tree().create_timer(0.5).timeout
		_refrescar()
		if e["t"] in ["dano", "cura", "estado", "revive"]:
			await get_tree().create_timer(0.18).timeout
		if not is_inside_tree():
			return


## Reproduce un sonido corto; varios pueden sonar a la vez (ataque y golpe se superponen).
func _sonar(st: AudioStream, volumen_db := 0.0) -> void:
	if st == null:
		return
	var p: AudioStreamPlayer = null
	for x in parlantes:
		if not x.playing:
			p = x
			break
	if p == null:
		if parlantes.size() >= 6:
			p = parlantes[0]
		else:
			p = AudioStreamPlayer.new()
			p.bus = Sonido.BUS_EFECTOS
			add_child(p)
			parlantes.append(p)
	p.stream = st
	p.volume_db = volumen_db
	p.play()


func _sacudir(c: Control) -> void:
	var tw := c.create_tween()
	var x := c.position.x
	tw.tween_property(c, "position:x", x + 8, 0.05)
	tw.tween_property(c, "position:x", x - 8, 0.05)
	tw.tween_property(c, "position:x", x, 0.05)


func _alternar_auto() -> void:
	auto = not auto
	btn_auto.text = "Auto: SÍ" if auto else "Auto: NO"
	if duelo_activo:
		# En el duelo, Auto toca por ti con una precisión fija
		if auto:
			duelo_asistido = true
		if motor != null:
			motor.bot = float(Datos.reglas["duelo"]["precision_auto"]) if auto else 0.0
		if auto and panel_capa != null:
			panel_resuelto.emit("tocar")
		return
	if auto and esperando_jugador:
		esperando_jugador = false
		var el := b.ia_elegir(b.actual)
		_accion(b.actual, el["id"], el["obj"])


func _retirarse() -> void:
	if terminado:
		return
	if pista != null:
		pista.pausar()
	var capa := UI.capa_modal(self)
	var v := UI.centrado(capa)
	v.add_child(UI.etiqueta("¿Retirarte del combate?", 28, UI.ORO))
	v.add_child(UI.etiqueta("Retirarse cuenta como derrota: tu equipo quedará Desafinado.", 22, UI.TEXTO, true))
	var h := HBoxContainer.new()
	h.add_child(UI.boton("Seguir peleando", func():
		capa.queue_free()
		if pista != null:
			pista.reanudar(), Vector2(260, 64)))
	h.add_child(UI.boton("Retirarse", func():
		terminado = true
		Estado.aplicar_derrota()
		Estado.ir("mapa", {"zona": zona["id"]}), Vector2(220, 64)))
	v.add_child(h)


## ¿Terminó el combate? Si es la primera victoria contra un jefe con segunda fase,
## la juega y el combate continúa.
func _termino() -> bool:
	var r := b.resultado()
	if r == "victoria" and not fase2_hecha and nodo.has("segunda_fase") and not bool(info_enemigos.get("aleatorio", false)):
		await _segunda_fase()
		return false
	if r != "":
		_fin()
		return true
	return false


# ---------------------------------------------------------------------
# Segunda fase del jefe
# ---------------------------------------------------------------------

func _segunda_fase() -> void:
	fase2_hecha = true
	var conf: Dictionary = nodo["segunda_fase"]
	_mostrar_habilidades(null)
	btn_usar.visible = false
	await get_tree().create_timer(0.9).timeout
	# Pantalla negra con la amenaza del jefe
	var negro := ColorRect.new()
	negro.color = Color.BLACK
	negro.set_anchors_preset(Control.PRESET_FULL_RECT)
	negro.mouse_filter = Control.MOUSE_FILTER_STOP
	negro.z_index = 50
	negro.modulate.a = 0.0
	add_child(negro)
	var lbl := Label.new()
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", UI.FUENTE_ROCK)
	lbl.add_theme_font_size_override("font_size", 52)
	lbl.add_theme_color_override("font_color", Color("#ff3a3a"))
	lbl.add_theme_color_override("font_outline_color", Color("#3a0000"))
	lbl.add_theme_constant_override("outline_size", 10)
	lbl.offset_left = 120
	lbl.offset_right = -120
	negro.add_child(lbl)
	var tw := create_tween()
	tw.tween_property(negro, "modulate:a", 1.0, 0.7)
	await tw.finished
	for linea in conf.get("texto", []):
		lbl.text = linea
		lbl.modulate.a = 0.0
		var t1 := create_tween()
		t1.tween_property(lbl, "modulate:a", 1.0, 0.4)
		await get_tree().create_timer(2.8).timeout
		var t2 := create_tween()
		t2.tween_property(lbl, "modulate:a", 0.0, 0.35)
		await t2.finished
	# Con la pantalla negra: aparece la nueva forma del jefe (las copias aún no se ven)
	var nuevos := b.segunda_fase(conf, int(info_enemigos["nivel"]))
	for c in get_children():
		if c != negro and not (c is AudioStreamPlayer):
			c.queue_free()
	tarjetas = {}
	_construir()
	for k in range(1, nuevos.size()):
		tarjetas[nuevos[k].uid]["nodo"].modulate.a = 0.0
	move_child(negro, get_child_count() - 1)
	lbl_info.text = "%s aparece en el escenario..." % nuevos[0].nombre
	lbl_turno.text = "¡Segunda fase!"
	var tw2 := create_tween()
	tw2.tween_property(negro, "modulate:a", 0.0, 0.8)
	await tw2.finished
	negro.queue_free()
	var jefe = nuevos[0]
	jefe_fase2_uid = jefe.uid
	# Stand o Viudita: aparece junto al jefe
	var ta0: Dictionary = tarjetas[jefe.uid]
	if ta0.get("apoyo") != null:
		var ap: TextureRect = ta0["apoyo"]
		var final: Color = ap.modulate
		ap.modulate.a = 0.0
		await get_tree().create_timer(0.4).timeout
		var tf := create_tween()
		tf.tween_property(ap, "modulate", final, 1.0)
		var conf_ap: Dictionary = nodo.get("segunda_fase", {})
		lbl_info.text = String(conf_ap.get("aparece", "¡Detrás de %s despierta su stand!" if not jefe.stand.is_empty() else "La Viudita se queda junto a %s...")) % jefe.nombre
		_sonar(Datos.sonido_ataque(jefe.base_id))
		await tf.finished
		await get_tree().create_timer(0.6).timeout
		if jefe.stand.is_empty():
			_vigila_viudita(jefe.uid)
	# Golpea la nada dos veces: con cada golpe se forja una copia de madera
	for k in range(1, nuevos.size()):
		await get_tree().create_timer(0.5).timeout
		_golpe_al_vacio(jefe.uid)
		_sonar(Datos.sonido_ataque(jefe.base_id))
		await get_tree().create_timer(0.3).timeout
		var tc: Dictionary = tarjetas[nuevos[k].uid]
		var nd: Control = tc["nodo"]
		var spr: TextureRect = tc["spr"]
		_efecto_golpe(nuevos[k].uid, "marimbista")
		_sonar(Datos.sonido("golpe"), -3.0)
		spr.scale = Vector2(0.3, 0.3)
		var ta := create_tween().set_parallel(true)
		ta.tween_property(nd, "modulate:a", 1.0, 0.35)
		ta.tween_property(spr, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		lbl_info.text = "¡%s forja a %s!" % [jefe.nombre, nuevos[k].nombre]
		await ta.finished
	await get_tree().create_timer(0.7).timeout
	# Todos recuperan su vida y empieza una batalla nueva
	b.reiniciar()
	for u in b.unidades:
		var tu: Dictionary = tarjetas[u.uid]
		tu["nodo"].modulate = Color.WHITE
		tu["spr"].rotation = 0.0
		tu["spr"].position = Vector2.ZERO
		_anim_brillo(u.uid, Color(0.6, 1.6, 0.7))
		UI.flotante(self, "¡Vida completa!", Color("#5aff8a"), tu["nodo"].global_position - global_position + Vector2(tu["nodo"].size.x * 0.2, 0))
	_refrescar()
	lbl_info.text = "¡Todos recuperan su vida! Comienza una nueva batalla contra %s." % jefe.nombre
	await get_tree().create_timer(2.0).timeout


## Shader de distorsión: cortes horizontales y un leve desfase de color. Solo se aplica a la Viudita.
func _material_distorsion() -> ShaderMaterial:
	if shader_distorsion == null:
		shader_distorsion = Shader.new()
		shader_distorsion.code = """
shader_type canvas_item;
uniform float intensidad : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	float franja = floor(UV.y * 24.0);
	float corte = step(0.8, fract(sin(franja * 12.9898 + floor(TIME * 18.0) * 78.233) * 43758.5453));
	vec2 uv = UV;
	uv.x += corte * 0.07 * intensidad;
	uv.x += sin(UV.y * 40.0 + TIME * 30.0) * 0.008 * intensidad;
	vec4 c = texture(TEXTURE, uv);
	c.rb += vec2(0.25, 0.35) * intensidad;
	COLOR = c;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader_distorsion
	return mat


## Mientras el jefe tenga menos de la mitad de su vida, la Viudita cambia entre sus dos apariencias
## durante VIUDITA_GLITCH segundos cada VIUDITA_PERIODO, con distorsión solo sobre ella.
func _vigila_viudita(uid: String) -> void:
	var base: Texture2D = Datos.sprite("x_viudita", false)
	var alt: Texture2D = Datos.sprite_ataque("x_viudita", false)
	if alt == null:
		alt = base
	var t0: Dictionary = tarjetas.get(uid, {})
	if t0.is_empty() or t0.get("apoyo") == null:
		return
	var ap0: TextureRect = t0["apoyo"]
	ap0.material = _material_distorsion()
	var reloj := 0.0
	while is_inside_tree():
		await get_tree().create_timer(0.1).timeout
		var t: Dictionary = tarjetas.get(uid, {})
		if terminado or t.is_empty() or t.get("apoyo") == null or not is_instance_valid(t["apoyo"]):
			return
		var ap: TextureRect = t["apoyo"]
		var boss = b.por_uid(uid)
		var bajo: bool = boss != null and float(boss.hp) / float(boss.hp_max) < 0.5
		var mat := ap.material as ShaderMaterial
		if not bajo:
			reloj = 0.0
			mat.set_shader_parameter("intensidad", 0.0)
			ap.texture = base
			continue
		reloj = fmod(reloj + 0.1, VIUDITA_PERIODO)
		if reloj < VIUDITA_GLITCH:
			mat.set_shader_parameter("intensidad", 1.0)
			ap.texture = alt if int(reloj / 0.1) % 2 == 1 else base
		else:
			mat.set_shader_parameter("intensidad", 0.0)
			ap.texture = base


## Del cuerpo de Dario sale el alma del Jichi: un espíritu azul que sube y se desvanece.
func _sale_alma(texto: String) -> void:
	var t: Dictionary = tarjetas.get(jefe_fase2_uid, {})
	if t.is_empty():
		return
	var spr: TextureRect = t["spr"]
	var alma := TextureRect.new()
	alma.texture = Datos.sprite("x_jichi", false)
	alma.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	alma.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	alma.size = spr.size
	alma.position = spr.global_position - global_position
	alma.pivot_offset = spr.size / 2.0
	alma.flip_h = spr.flip_h
	alma.modulate = Color(1.0, 1.0, 1.0, 0.9)
	alma.mouse_filter = Control.MOUSE_FILTER_IGNORE
	alma.z_index = 20
	add_child(alma)
	lbl_info.text = texto
	_sonar(Datos.sonido("golpe"), -6.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(alma, "position:y", alma.position.y - 170.0, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(alma, "scale", Vector2(1.15, 1.15), 2.4)
	tw.tween_property(alma, "modulate:a", 0.0, 2.4).set_delay(0.6)
	tw.tween_property(spr, "modulate", Color(0.45, 0.45, 0.5, 1.0), 1.2)
	await tw.finished
	alma.queue_free()


## Destello del stand o de la Viudita.
func _anim_apoyo(ap: TextureRect, brillo: Color) -> void:
	var normal: Color = ap.modulate
	var tw := ap.create_tween()
	tw.tween_property(ap, "modulate", brillo, 0.15)
	tw.tween_property(ap, "modulate", normal, 0.4)


## Cae un jefe que tenía stand o Viudita: el stand se desvanece; la Viudita grita, desaparece
## y el jefe vuelve a su forma normal.
func _desenlace(uid: String) -> void:
	var t: Dictionary = tarjetas[uid]
	var ap: TextureRect = t["apoyo"]
	t["apoyo"] = null
	var u = b.por_uid(uid)
	var pos: Vector2 = ap.global_position - global_position + Vector2(ap.size.x * 0.2, 0)
	var conf_fin: Dictionary = nodo.get("segunda_fase", {})
	if u.stand.is_empty():
		lbl_info.text = String(conf_fin.get("texto_fin", "La Viudita grita y desaparece..."))
		UI.flotante(self, String(conf_fin.get("grito", "¡AAAAAAH!")), Color("#c0c8ff"), pos)
		# Si el Duende tenía escondidos a tus compañeros, vuelven
		for a in b.lado(Batalla.ALIADO, false):
			if a.escondido > 0 or tarjetas[a.uid]["nodo"].modulate.a < 0.9:
				a.escondido = 0
				create_tween().tween_property(tarjetas[a.uid]["nodo"], "modulate:a", 1.0, 0.5)
		_sonar(Datos.sonido("golpe_fuerte"), -6.0)
		var tg := create_tween()
		tg.tween_property(ap, "scale", Vector2(1.15, 1.15), 0.2)
		await tg.finished
	else:
		lbl_info.text = "El stand de %s se desvanece." % u.nombre
	var tw := create_tween()
	tw.tween_property(ap, "modulate:a", 0.0, 0.9)
	await tw.finished
	ap.queue_free()
	var conf: Dictionary = nodo.get("segunda_fase", {})
	if conf.has("original"):
		# Vuelve a la normalidad
		var spr: TextureRect = t["spr"]
		spr.texture = Datos.sprite(Datos.personaje(conf["original"]).get("imagen", conf["original"]), false)
		t["tex_normal"] = spr.texture
		t["tex_ataque"] = null
		var tn := create_tween()
		tn.tween_property(t["nodo"], "scale", Vector2.ONE, 0.6)
		lbl_info.text = "%s vuelve a la normalidad." % Datos.personaje(conf["original"]).get("nombre", "")
	await get_tree().create_timer(0.8).timeout


## El jefe ataca hacia el vacío (sin objetivo).
func _golpe_al_vacio(uid: String) -> void:
	var t: Dictionary = tarjetas.get(uid, {})
	if t.is_empty():
		return
	var spr: TextureRect = t["spr"]
	if t["tex_ataque"] != null:
		spr.texture = t["tex_ataque"]
	var tw := spr.create_tween()
	tw.tween_property(spr, "position:x", -70.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.15)
	tw.tween_property(spr, "position:x", 0.0, 0.25)
	tw.tween_callback(func(): spr.texture = t["tex_normal"])


## Material que pinta un personaje como si estuviera tallado en madera.
func _material_madera() -> ShaderMaterial:
	if shader_madera == null:
		shader_madera = Shader.new()
		shader_madera.code = """
shader_type canvas_item;
varying vec4 tinte;
void vertex() {
	tinte = COLOR;  // solo el modulate (transparencia y destellos), sin el color del dibujo
}
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	float veta = sin((UV.x * 55.0) + sin(UV.y * 9.0) * 3.0) * 0.5 + 0.5;
	vec3 oscuro = vec3(0.24, 0.13, 0.06);
	vec3 claro = vec3(0.78, 0.52, 0.28);
	vec3 col = mix(oscuro, claro, clamp(l * 1.25, 0.0, 1.0));
	col *= 0.88 + veta * 0.16;
	COLOR = vec4(col, c.a) * tinte;
}
"""
	var m := ShaderMaterial.new()
	m.shader = shader_madera
	return m


# ---------------------------------------------------------------------
# Fin del combate
# ---------------------------------------------------------------------

func _fin() -> void:
	if terminado:
		return
	terminado = true
	_mostrar_habilidades(null)
	if b.resultado() == "victoria":
		if fase2_hecha and nodo.has("segunda_fase") and nodo["segunda_fase"].has("alma"):
			await _sale_alma(String(nodo["segunda_fase"]["alma"]))
		var primera_vez := not Estado.nodo_vencido(nodo["id"])
		var hp := {}
		for u in b.lado(Batalla.ALIADO, false):
			hp[u.uid] = float(u.hp) / u.hp_max
		var res := Estado.aplicar_victoria(nodo, int(info_enemigos["nivel"]), info_enemigos["ids"].size(), hp)
		var txt := "+%d XP para todo el equipo." % int(res["xp"])
		for s in res["subidas"]:
			txt += "\n" + s
		for d in desbloqueos:
			txt += "\n" + d
		UI.aviso(self, "¡VICTORIA!", txt, func():
			var dlg: Array = nodo.get("dialogo_despues", []) if primera_vez else []
			UI.dialogo(self, dlg, _ofrecer_despertar))
	else:
		Estado.aplicar_derrota()
		var txt_derrota := "Tu equipo quedó DESAFINADO por 5 minutos. Cada ejercicio extra registrado en Tareas reales resta 1 minuto."
		for d in desbloqueos:
			txt_derrota += "\n" + d
		UI.aviso(self, "Derrota", txt_derrota, func():
			Estado.ir("mapa", {"zona": zona["id"]}))


func _ofrecer_despertar() -> void:
	# Los que ya están en la colección no se vuelven a despertar
	var opciones := Estado.despertables_disponibles(info_enemigos.get("despertable", ""))
	if opciones.is_empty():
		Estado.ir("mapa", {"zona": zona["id"]})
	elif opciones.size() == 1:
		_despertar(opciones[0], int(info_enemigos["nivel"]))
	else:
		_elegir_despertar(opciones)


## Si hay varios despertables, el jugador elige a quién intentar despertar.
func _elegir_despertar(opciones: Array) -> void:
	var capa := UI.capa_modal(self)
	var v := UI.centrado(capa, 820)
	v.add_child(UI.etiqueta("¿A quién intentas despertar?", 32, UI.ESPECTRAL))
	v.add_child(UI.etiqueta("Solo puedes intentarlo con uno en este combate.", 19, UI.TENUE, true))
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 24)
	v.add_child(h)
	for id in opciones:
		var p := Datos.personaje(id)
		var rz := Datos.rareza(p["rareza"])
		var fam := Datos.familia_de(id)
		var b := Button.new()
		b.custom_minimum_size = Vector2(300, 300)
		var col := VBoxContainer.new()
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(col)
		var img := UI.imagen(Datos.sprite(p.get("imagen", id), false), Vector2(180, 180))
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.marcar_tipo(img, fam, 40)
		col.add_child(img)
		for t in [[p["nombre"], 20, Color(rz["color"])], ["%s · %s" % [rz["nombre"], Datos.clases[p["clase"]]["nombre"]], 16, UI.TENUE]]:
			var l := UI.etiqueta(t[0], t[1], t[2])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.add_child(l)
		b.pressed.connect(func():
			capa.queue_free()
			_despertar(id, int(info_enemigos["nivel"])))
		h.add_child(b)
	v.add_child(UI.boton("Dejarlos ir", func(): Estado.ir("mapa", {"zona": zona["id"]}), Vector2(0, 56)))


func _despertar(id: String, nivel: int) -> void:
	var p := Datos.personaje(id)
	var rz := Datos.rareza(p["rareza"])
	var capa := UI.capa_modal(self)
	var v := UI.centrado(capa, 820)
	v.add_child(UI.etiqueta("DESPERTAR ESPECTRAL", 34, UI.ESPECTRAL))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	v.add_child(h)
	var img := UI.imagen(Datos.sprite(p.get("imagen", id), false), Vector2(200, 200))
	h.add_child(img)
	UI.marcar_tipo(img, Datos.familia_de(id), 44)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(col)
	col.add_child(UI.etiqueta(p["nombre"], 26, Color(rz["color"])))
	col.add_child(UI.etiqueta("%s · %s · %s · Nv %d" % [rz["nombre"], Datos.clases[p["clase"]]["nombre"], Datos.nombre_familia(Datos.familia_de(id)), nivel], 18, UI.TENUE))
	var lbl_prob := UI.etiqueta("", 24, UI.ORO)
	col.add_child(lbl_prob)
	var lbl_res := UI.etiqueta("Tienes 3 intentos. Si fallas los 3, se desvanece y reaparece en %d horas reales." % int(rz["espera_h"]), 19, UI.TEXTO, true)
	col.add_child(lbl_res)
	var chk := CheckBox.new()
	chk.text = "Usar Púa Espectral (+15%%) — tienes %d" % int(Estado.d["pua"])
	chk.disabled = int(Estado.d["pua"]) <= 0
	col.add_child(chk)
	var estado := {"fallos": 0, "intentos": 3, "pua": false, "fin": false}
	var actualizar := func():
		var con_pua: bool = estado["pua"] or chk.button_pressed
		lbl_prob.text = "Probabilidad: %d%%   ·   Intentos: %d" % [Estado.prob_despertar(nivel, estado["fallos"], con_pua), estado["intentos"]]
	actualizar.call()
	chk.toggled.connect(func(_x): actualizar.call())
	var botones := HBoxContainer.new()
	botones.add_theme_constant_override("separation", 14)
	v.add_child(botones)
	var b_soltar := UI.boton("Dejarlo ir", func(): Estado.ir("mapa", {"zona": zona["id"]}), Vector2(220, 64))
	var b_desp := UI.boton("¡DESPERTAR!", func(): pass, Vector2(300, 64))
	botones.add_child(b_soltar)
	botones.add_child(b_desp)
	b_desp.pressed.connect(func():
		if estado["fin"]:
			Estado.ir("mapa", {"zona": zona["id"]})
			return
		if chk.button_pressed and not estado["pua"]:
			if Estado.usar_pua():
				estado["pua"] = true
			chk.disabled = true
		var prob := Estado.prob_despertar(nivel, estado["fallos"], estado["pua"])
		if randi() % 100 < prob:
			Estado.despertar_exito(nodo["id"], id, nivel)
			img.texture = Datos.sprite(p.get("imagen", id), true)
			var tw := img.create_tween()
			img.modulate = Color(2, 2, 2)
			tw.tween_property(img, "modulate", Color(1, 1, 1), 0.8)
			lbl_res.text = "¡%s despertó y se une a tu legión espectral!" % p["nombre"]
			lbl_res.add_theme_color_override("font_color", UI.ESPECTRAL)
			lbl_prob.text = ""
			estado["fin"] = true
			b_desp.text = "Continuar"
			b_soltar.visible = false
			chk.visible = false
		else:
			estado["fallos"] += 1
			estado["intentos"] -= 1
			_sacudir(img)
			if estado["intentos"] <= 0:
				var horas := Estado.despertar_fallido(nodo["id"], id)
				lbl_res.text = "%s se desvaneció... Reaparecerá en esta zona en %d horas reales." % [p["nombre"], horas]
				lbl_res.add_theme_color_override("font_color", Color("#ff9a9a"))
				lbl_prob.text = ""
				estado["fin"] = true
				b_desp.text = "Continuar"
				b_soltar.visible = false
				chk.visible = false
			else:
				lbl_res.text = "Falló... pero el eco se fortalece (+10% al siguiente intento)."
				actualizar.call())


# ---------------------------------------------------------------------
# Duelo estilo Guitar Hero
# ---------------------------------------------------------------------
# En lugar de pelear por turnos, el equipo toca una canción de Clone Hero: cada acierto es un
# golpe tuyo y el rival "toca" solo. El resto del juego (recompensas, desafinado, despertar,
# segunda fase del jefe) funciona igual porque el duelo termina con el mismo `b.resultado()`.

func _duelo_disponible() -> bool:
	return Ajustes.obtener("modo") == "duelo" and not Biblioteca.jugables().is_empty()


func _process(delta: float) -> void:
	if not duelo_activo or motor == null:
		return
	t_acum += delta
	if t_acum >= 0.5:
		t_acum = 0.0
		_duelo_flush()
	t_refresco += delta
	if t_refresco >= 0.15:
		t_refresco = 0.0
		_refrescar_unidades()
		_duelo_actualizar_botones()


## Prepara la pantalla para el duelo: sin orden de turnos y con las definitivas como botones.
func _duelo_ajustar_ui() -> void:
	if orden_box != null:
		orden_box.visible = false
	lbl_turno.text = "Duelo musical"
	lbl_info.text = ""
	btn_usar.visible = false
	for c in caja_habs.get_children():
		c.queue_free()
	botones_def.clear()
	for u in b.lado(Batalla.ALIADO, false):
		if u.definitiva == "":
			continue
		var bt := UI.boton("", _duelo_definitiva.bind(u.uid), Vector2(0, 56))
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.add_theme_font_size_override("font_size", 16)
		bt.clip_text = true
		bt.tooltip_text = u.nombre
		bt.disabled = true
		caja_habs.add_child(bt)
		botones_def[u.uid] = bt
	btn_banda = UI.boton("BANDA", _duelo_banda, Vector2(0, 56))
	btn_banda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_banda.add_theme_font_size_override("font_size", 17)
	btn_banda.disabled = true
	caja_habs.add_child(btn_banda)


## Vuelve a la pantalla de combate por turnos (si no se puede jugar el duelo).
func _duelo_restaurar_ui() -> void:
	if orden_box != null:
		orden_box.visible = true
	for c in caja_habs.get_children():
		c.queue_free()
	botones_def.clear()
	btn_banda = null
	_refrescar()


func _duelo_actualizar_botones() -> void:
	if motor == null or terminado:
		return
	for uid in botones_def:
		var bt = botones_def[uid]
		var u = b.por_uid(uid)
		if not is_instance_valid(bt) or u == null:
			continue
		var h := b.hab(u.definitiva)
		var lista: bool = motor.definitiva_lista(u)
		bt.disabled = not lista
		bt.text = ("¡%s!" % h.get("nombre", u.definitiva)) if lista else ("%s %d%%" % [h.get("nombre", u.definitiva), int(u.medidor)])
		bt.modulate = Color(1.0, 0.92, 0.45) if lista else Color.WHITE
	if is_instance_valid(btn_banda):
		var lista_b: bool = motor.banda_lista()
		btn_banda.disabled = not lista_b
		btn_banda.text = "¡BANDA!" if lista_b else "BANDA %d%%" % int(b.medidor_banda)
		btn_banda.modulate = Color(1.0, 0.92, 0.45) if lista_b else Color.WHITE
	# Anillo rojo bajo el rival al que apuntan tus golpes
	var objetivo = motor.objetivo_jugador()
	for u in b.lado(Batalla.ENEMIGO, false):
		var so: Sombra = tarjetas[u.uid]["sombra"]
		var modo := 2 if objetivo != null and u.uid == objetivo.uid else 0
		if so.modo != modo:
			so.modo = modo
			so.queue_redraw()


func _duelo_apuntar(uid: String) -> void:
	var u = b.por_uid(uid)
	if motor == null or u == null or u.lado != Batalla.ENEMIGO or not u.vivo():
		return
	motor.foco = uid
	_duelo_actualizar_botones()


func _duelo_definitiva(uid: String) -> void:
	if motor == null or motor.terminado:
		return
	_duelo_eventos(motor.usar_definitiva(uid))
	_refrescar_unidades()


func _duelo_banda() -> void:
	if motor == null or motor.terminado:
		return
	_duelo_eventos(motor.usar_banda())
	_refrescar_unidades()


# --- Flujo --------------------------------------------------------------

func _duelo_flujo() -> void:
	var primera := true
	while is_inside_tree():
		var modo: String = await _duelo_panel(primera)
		if not is_inside_tree():
			return
		var jugado := false
		if modo == "tocar":
			jugado = await _duelo_jugar()
			if not is_inside_tree():
				return
		if not jugado:
			# Clásico (elegido, sin canciones legibles o con el audio dañado)
			duelo_activo = false
			_duelo_restaurar_ui()
			if motivo_clasico != "" and not auto:
				var aviso := motivo_clasico
				motivo_clasico = ""
				UI.aviso(self, "Este combate será clásico", aviso + "\n\nEn Ensayo › Duelos musicales puedes probar cada canción y ver qué falla.", _siguiente)
			else:
				_siguiente()
			return
		primera = false
		if await _termino():
			return


## Elige una canción al azar (o la que dejaste elegida) y lee su chart. Deja `cancion` vacío si ninguna sirve.
func _duelo_sortear(preferir_fija: bool) -> void:
	var lista := Biblioteca.jugables()
	if lista.is_empty():
		cancion = {}
		return
	var fija := String(Ajustes.obtener("cancion"))
	if preferir_fija and fija != "":
		for c in lista:
			if String(c["ruta"]) == fija and _duelo_cargar(c):
				return
	var previa := String(cancion.get("ruta", ""))
	var orden := lista.duplicate()
	orden.shuffle()
	var intentos := 0
	for c in orden:
		if String(c["ruta"]) == previa and orden.size() > 1:
			continue
		intentos += 1
		if _duelo_cargar(c):
			return
		if intentos >= 12:
			break
	cancion = {}


func _duelo_cargar(c: Dictionary) -> bool:
	var dif := Progreso.efectiva(c, String(Ajustes.obtener("dificultad")))
	var r := Biblioteca.leer_chart(String(c["ruta"]), dif)
	if not r.get("ok", false):
		error_chart = "%s: %s" % [String(c.get("nombre", "?")), String(r.get("error", "motivo desconocido"))]
		return false
	cancion = c
	chart_duelo = r
	seg_duelo = DueloChart.elegir_segmento(r, float(Datos.reglas["duelo"]["segmento_seg"]))
	return true


func _duelo_info() -> String:
	var n := 0
	for nota in chart_duelo["notas"]:
		if nota["t"] >= seg_duelo["inicio"] and nota["t"] < seg_duelo["fin"]:
			n += 1
	var nombres := {"facil": "Fácil", "medio": "Medio", "dificil": "Difícil", "experto": "Experto"}
	return "Tramo de %d s · %d notas · dificultad %s" % [int(seg_duelo["fin"] - seg_duelo["inicio"]), n, nombres.get(String(chart_duelo.get("dificultad", "medio")), "Medio")]


## Panel previo: canción, dificultad y botón de empezar. Devuelve "tocar" o "clasico".
func _duelo_panel(primera: bool) -> String:
	_duelo_sortear(primera)
	if cancion.is_empty():
		motivo_clasico = "No se pudo leer ninguna de tus canciones."
		if error_chart != "":
			motivo_clasico += "\n\n" + error_chart
		lbl_info.text = "No se pudo leer ninguna canción: combate clásico."
		return "clasico"
	if auto:
		return "tocar"
	panel_capa = UI.capa_modal(self)
	var v := UI.centrado(panel_capa, 800)
	_duelo_panel_dibujar(v, primera)
	var modo: String = await panel_resuelto
	if is_instance_valid(panel_capa):
		panel_capa.queue_free()
	panel_capa = null
	return modo


func _duelo_panel_dibujar(v: VBoxContainer, primera: bool) -> void:
	for c in v.get_children():
		c.queue_free()
	v.add_child(UI.etiqueta("¡Duelo musical!" if primera else "¡Segunda fase! Otra canción", 34, UI.ORO))
	var nombres := []
	for u in b.lado(Batalla.ENEMIGO, false):
		nombres.append(u.nombre)
	v.add_child(UI.etiqueta("Rival: " + ", ".join(nombres), 22, Color("#ff6a6a"), true))
	var titulo := String(cancion["nombre"])
	if String(cancion["artista"]) != "":
		titulo = "%s — %s" % [cancion["artista"], cancion["nombre"]]
	v.add_child(UI.etiqueta(titulo, 28, UI.ESPECTRAL, true))
	v.add_child(UI.etiqueta(_duelo_info(), 18, UI.TENUE, true))
	var estado_dif := Progreso.estado_texto(cancion)
	if estado_dif != "":
		v.add_child(UI.etiqueta(estado_dif, 17, UI.ESPECTRAL, true))
	var jugar := UI.boton("¡A tocar!", func(): panel_resuelto.emit("tocar"), Vector2(0, 76))
	jugar.add_theme_font_size_override("font_size", 30)
	v.add_child(jugar)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 10)
	v.add_child(fila)
	var otra := UI.boton("Otra canción", func():
		_duelo_sortear(false)
		if cancion.is_empty():
			panel_resuelto.emit("clasico")
		else:
			_duelo_panel_dibujar(v, primera), Vector2(0, 56))
	otra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(otra)
	var elegir := UI.boton("Elegir canción", func(): _duelo_panel_lista(v, primera), Vector2(0, 56))
	elegir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(elegir)
	var dif := UI.boton("Dificultad", func():
		var libres := Progreso.desbloqueadas(cancion)
		var actual := String(chart_duelo.get("dificultad", "medio"))
		if libres.size() <= 1:
			var sig := Progreso.siguiente_bloqueada(cancion)
			if sig == "":
				UI.aviso(self, "Una sola dificultad", "Esta canción solo trae la dificultad %s." % Progreso.nombre_dif(actual))
			else:
				UI.aviso(self, "Dificultad bloqueada", "Gana esta canción en %s tocando tú (sin Auto) para desbloquear %s." % [Progreso.nombre_dif(actual), Progreso.nombre_dif(sig)])
			return
		var i := libres.find(actual)
		Ajustes.poner("dificultad", libres[(i + 1) % libres.size()])
		_duelo_cargar(cancion)
		_duelo_panel_dibujar(v, primera), Vector2(0, 56))
	dif.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fila.add_child(dif)
	v.add_child(UI.boton("Combate clásico (sin música)", func(): panel_resuelto.emit("clasico"), Vector2(0, 52)))
	v.add_child(UI.etiqueta("Toca los 5 carriles cuando las notas lleguen a la línea. Toca a un rival para apuntarle y usa las definitivas cuando brillen.", 17, UI.TENUE, true))


## Lista de canciones con buscador, dentro del mismo panel.
func _duelo_panel_lista(v: VBoxContainer, primera: bool) -> void:
	for c in v.get_children():
		c.queue_free()
	if desliza_duelo == null:
		desliza_duelo = DesplazamientoTactil.agregar(self)
	v.add_child(UI.etiqueta("Elige tu canción", 30, UI.ORO))
	v.add_child(DueloUI.lista(desliza_duelo, DueloUI.items_canciones(Biblioteca.jugables()), func(c: Dictionary):
		if _duelo_cargar(c):
			_duelo_panel_dibujar(v, primera)
		else:
			UI.aviso(self, "No se pudo leer", "Esa canción no tiene notas que se puedan jugar."), 300.0, "Buscar por canción, artista o álbum..."))
	v.add_child(UI.boton("Volver", func(): _duelo_panel_dibujar(v, primera), Vector2(0, 52)))


## Juega un duelo con la canción elegida. Devuelve false si no se pudo (y se pasa al combate clásico).
func _duelo_jugar() -> bool:
	var pistas: Array = cancion.get("pistas", [])
	var audio: AudioStream = null
	if not pistas.is_empty():
		audio = Biblioteca.cargar_audio(pistas)
		if audio == null:
			motivo_clasico = "No se pudo cargar el audio de «%s».\n\n%s" % [String(cancion.get("nombre", "?")), Biblioteca.diagnosticar_audio(pistas)]
			lbl_info.text = "No se pudo cargar el audio de la canción: combate clásico."
			return false
	if String(Ajustes.obtener("cancion")) == String(cancion.get("ruta", "")):
		Ajustes.poner("cancion", "")  # la canción elegida se usa una vez
	Sonido.detener_batalla()
	var cfg: Dictionary = Datos.reglas["duelo"]
	duelo_asistido = auto
	motor = DueloMotor.new(b, cfg)
	var tipo := String(nodo.get("tipo", "normal"))
	var clave := tipo if tipo in ["sublider", "lider", "jefe"] else ("lider" if tipo == "secreto" else "normal")
	var precision := float(cfg["precision_rival"][clave])
	if fase2_hecha:
		precision += float(cfg["precision_rival"]["fase2_extra"])
	motor.preparar(chart_duelo["notas"], float(seg_duelo["inicio"]), float(seg_duelo["fin"]), precision)
	if auto:
		motor.bot = float(cfg["precision_auto"])
	pista = DueloPista.new()
	pista.z_index = 8
	add_child(pista)
	await get_tree().process_frame
	if not is_inside_tree():
		return true
	var r := campo.get_global_rect()
	if r.size.y < 200.0:
		r = Rect2(Vector2(450, 80), Vector2(380, 420))
	var ancho := minf(380.0, r.size.x)
	pista.position = Vector2(r.position.x + (r.size.x - ancho) / 2.0, r.position.y) - global_position
	pista.size = Vector2(ancho, r.size.y)
	pista.eventos.connect(_duelo_eventos)
	lbl_turno.text = String(cancion["nombre"])
	lbl_info.text = "Toca los carriles al ritmo. Toca a un rival para apuntarle."
	var calib := float(Ajustes.obtener("calibracion_ms")) / 1000.0
	pista.iniciar(motor, audio, calib, float(chart_duelo.get("bpm_inicial", 0.0)), String(cancion["nombre"]))
	await pista.terminado
	if not is_inside_tree():
		return true
	_duelo_flush()
	_refrescar_unidades()
	lbl_info.text = "Precisión %d%%  ·  Mejor combo %d" % [int(motor.precision_jugador() * 100.0), motor.mejor_combo]
	if motor.ganador == "jugador":
		if duelo_asistido and not bool(cfg.get("auto_desbloquea", false)):
			if Progreso.bloqueo_activo() and Progreso.siguiente_bloqueada(cancion) != "":
				lbl_info.text += "  ·  Con Auto no se desbloquean dificultades"
		else:
			var nuevo := Progreso.registrar_victoria(cancion, String(chart_duelo.get("dificultad", "")))
			if nuevo != "":
				var aviso_nuevo := "¡%s desbloqueada en «%s»!" % [Progreso.nombre_dif(nuevo), String(cancion.get("nombre", "esta canción"))]
				desbloqueos.append(aviso_nuevo)
				lbl_info.text += "  ·  " + aviso_nuevo
				UI.flotante(self, "¡%s desbloqueada!" % Progreso.nombre_dif(nuevo), UI.ORO, Vector2(450, 230))
	await get_tree().create_timer(1.2 / maxf(1.0, Engine.time_scale / 4.0)).timeout
	if is_instance_valid(pista):
		pista.queue_free()
	pista = null
	return true


# --- Eventos del duelo -------------------------------------------------

func _pos_tarjeta(uid: String) -> Vector2:
	var t: Dictionary = tarjetas.get(uid, {})
	if t.is_empty():
		return Vector2.ZERO
	var nd: Control = t["nodo"]
	return nd.global_position - global_position + Vector2(nd.size.x * 0.3, nd.size.y * 0.12)


## Muestra lo que pasó: golpes, daño (sumado cada medio segundo), definitivas y caídas.
func _duelo_eventos(ev: Array) -> void:
	var ahora := Time.get_ticks_msec() / 1000.0
	for e in ev:
		var uid: String = e.get("obj", "")
		match e["t"]:
			"golpe":
				ultimo_actor = b.por_uid(uid)
				if ahora - float(t_anim.get("a" + uid, -9.0)) > 0.2:
					t_anim["a" + uid] = ahora
					_anim_embestida(uid)
					if ahora - t_sonido > 0.1:
						t_sonido = ahora
						_sonar(Datos.sonido("golpe"), -10.0)
			"dano":
				acum_dano[uid] = int(acum_dano.get(uid, 0)) + int(e["valor"])
				if ahora - float(t_anim.get("g" + uid, -9.0)) > 0.18:
					t_anim["g" + uid] = ahora
					_anim_golpe(uid)
					if ultimo_actor != null and String(e.get("nota", "")) != "Quemadura":
						_efecto_golpe(uid, ultimo_actor.clase)
			"cae":
				_duelo_flush()
				UI.flotante(self, "¡Cae!", Color("#aaaaaa"), _pos_tarjeta(uid) + Vector2(0, 30))
				_anim_cae(uid, true)
				if tarjetas.get(uid, {}).get("apoyo") != null:
					_desenlace(uid)
			"accion":
				var u = b.por_uid(uid)
				if u != null:
					lbl_info.text = "%s usa %s" % [u.nombre, e["nombre"]]
					_anim_accion(uid, e.get("id", ""))
					ultimo_actor = u
					ultima_hab = e.get("id", "")
					if float(b.hab(ultima_hab).get("poder", 0)) > 0:
						_sonar(Datos.sonido_ataque(u.base_id))
						_sonar(Datos.sonido("golpe_fuerte"), -3.0)
			"cura":
				UI.flotante(self, "+%d" % int(e["valor"]), Color("#5aff8a"), _pos_tarjeta(uid))
				_anim_brillo(uid, Color(0.6, 1.6, 0.7))
			"estado":
				UI.flotante(self, e["texto"], UI.ESPECTRAL, _pos_tarjeta(uid) + Vector2(0, 30))
			"revive":
				UI.flotante(self, "¡Revive!", UI.ORO, _pos_tarjeta(uid))
				_anim_cae(uid, false)
				_anim_brillo(uid, Color(1.8, 1.6, 0.8))


func _duelo_flush() -> void:
	for uid in acum_dano:
		if int(acum_dano[uid]) > 0:
			UI.flotante(self, "-%d" % int(acum_dano[uid]), Color("#ff5a5a"), _pos_tarjeta(uid))
	acum_dano.clear()


## Embestida corta de quien golpea (más rápida que la del combate por turnos).
func _anim_embestida(uid: String) -> void:
	var t: Dictionary = tarjetas.get(uid, {})
	if t.is_empty():
		return
	var spr: TextureRect = t["spr"]
	if tw_unidad.has(uid) and tw_unidad[uid] != null:
		tw_unidad[uid].kill()
	var dir := 1.0 if t["lado"] == Batalla.ALIADO else -1.0
	if t["tex_ataque"] != null:
		spr.texture = t["tex_ataque"]
	var tw := spr.create_tween()
	tw_unidad[uid] = tw
	tw.tween_property(spr, "position:x", dir * 36.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.05)
	tw.tween_property(spr, "position:x", 0.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): spr.texture = t["tex_normal"])
