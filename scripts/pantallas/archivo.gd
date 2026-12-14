extends "res://scripts/pantallas/pantalla.gd"
## Archivo: colección de la legión espectral y bestiario de enemigos encontrados.

const ANCHO_MIN := 220
const SEP := 12
var alto_ficha := 290
var recortes := {}
var scroll: ScrollContainer


func _ready() -> void:
	UI.fondo(self, Datos.textura("escenarios", "esc_centro_mando"), 0.4)
	var m := UI.margen(self, 20)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	v.add_child(UI.encabezado("Archivo · Personajes despertados (%d)" % Estado.d["seguidores"].size(), volver_centro))
	var sc := ScrollContainer.new()
	scroll = sc
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	# Se puede deslizar aunque el dedo empiece sobre un personaje
	DesplazamientoTactil.agregar(self).registrar(sc)
	var cuerpo := VBoxContainer.new()
	cuerpo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(cuerpo)
	# Fichas grandes: dos filas de la legión entran casi completas en pantalla
	var pantalla := get_viewport_rect().size
	var ancho_util := pantalla.x - 40 - 16
	var columnas: int = max(4, int((ancho_util + SEP) / (ANCHO_MIN + SEP)))
	alto_ficha = int((pantalla.y - 40 - 56 - 10 - SEP) / 2.0) - 8
	var g := _grilla(columnas)
	cuerpo.add_child(g)
	if Estado.d["seguidores"].is_empty():
		cuerpo.add_child(UI.etiqueta("Tu legión está vacía. Vence enemigos y despiértalos.", 20, UI.TENUE))
	for s in Estado.d["seguidores"]:
		g.add_child(_ficha(s["base_id"], Datos.espectral_aliado(s["base_id"], true), int(s["nivel"])))
	cuerpo.add_child(UI.etiqueta("Enemigos espectrales", 26, UI.ORO))
	var g2 := _grilla(columnas)
	cuerpo.add_child(g2)
	for id in Estado.d["encontrados"]:
		g2.add_child(_ficha(id, Datos.espectral_enemigo(id), 0))


func _grilla(columnas: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columnas
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", SEP)
	g.add_theme_constant_override("v_separation", SEP)
	return g


## Recorta los bordes transparentes del dibujo para que el personaje llene su ficha.
func _recortar(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	if recortes.has(tex):
		return recortes[tex]
	var img := tex.get_image()
	var res: Texture2D = tex
	if img:
		if img.is_compressed():
			img.decompress()
		var r := img.get_used_rect()
		if r.size.x > 0 and r.size.y > 0:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(r)
			res = at
	recortes[tex] = res
	return res


func _ficha(base_id: String, espectral: bool, nivel: int) -> Button:
	var p := Datos.personaje(base_id)
	var rz := Datos.rareza(p.get("rareza", "comun"))
	var b := Button.new()
	b.custom_minimum_size = Vector2(ANCHO_MIN, alto_ficha)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for lado in ["left", "right", "top"]:
		m.add_theme_constant_override("margin_" + lado, 10)
	m.add_theme_constant_override("margin_bottom", 6)
	b.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	m.add_child(v)
	var img := UI.imagen(_recortar(Datos.sprite(p.get("imagen", base_id), espectral)), Vector2(0, 0))
	img.size_flags_vertical = Control.SIZE_EXPAND_FILL
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.marcar_tipo(img, Datos.familia_de(base_id), 38)
	v.add_child(img)
	var l := UI.etiqueta(p.get("nombre", base_id), 18, Color(rz["color"]))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	b.pressed.connect(func():
		var cl: Dictionary = Datos.clases[p["clase"]]
		var txt := "%s · %s\nInstrumento: %s (%s)\nBanda: %s · Estilo: %s" % [rz["nombre"], cl["nombre"], Datos.instrumento_de(base_id), Datos.nombre_familia(Datos.familia_de(base_id)), p.get("banda", "—"), Datos.nombre_genero(p["genero"])]
		if nivel > 0:
			txt += "\nNivel %d" % nivel
		txt += "\n\n" + p.get("bio", "Seguidor sin historia propia (rareza %s)." % rz["nombre"].to_lower())
		UI.aviso(self, p["nombre"], txt, Callable(), _recortar(Datos.sprite(p.get("imagen", base_id), espectral))))
	return b
