extends "res://scripts/pantallas/pantalla.gd"
## Duelos musicales: de dónde salen las canciones (carpetas de Clone Hero), modo de batalla,
## dificultad y calibración del retraso del audio.

const Biblioteca = preload("res://scripts/duelo/duelo_biblioteca.gd")
const Ajustes = preload("res://scripts/duelo/duelo_ajustes.gd")
const DueloUI = preload("res://scripts/duelo/duelo_ui.gd")
const DueloChart = preload("res://scripts/duelo/duelo_chart.gd")
const Progreso = preload("res://scripts/duelo/duelo_progreso.gd")

const NOMBRES_DIF := {"facil": "Fácil", "medio": "Medio", "dificil": "Difícil", "experto": "Experto"}

var cuerpo: VBoxContainer
var desliza: Node
var lbl_busqueda: Label
var buscando := false
var capa_dialogo: Control = null


func _ready() -> void:
	UI.fondo(self, Datos.textura("escenarios", "esc_centro_mando"), 0.4)
	var m := UI.margen(self, 20)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	v.add_child(UI.encabezado("Duelos musicales", func(): Estado.ir("ensayo")))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	desliza = DesplazamientoTactil.agregar(self)
	desliza.registrar(sc)
	cuerpo = VBoxContainer.new()
	cuerpo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cuerpo.add_theme_constant_override("separation", 12)
	sc.add_child(cuerpo)
	_refrescar()


func _refrescar() -> void:
	for c in cuerpo.get_children():
		c.queue_free()
	var jugables := Biblioteca.jugables()
	var modo_duelo: bool = Ajustes.obtener("modo") == "duelo"

	# --- Modo y dificultad
	var p1 := UI.panel()
	cuerpo.add_child(p1)
	var v1 := VBoxContainer.new()
	p1.add_child(v1)
	v1.add_child(UI.etiqueta("Así se pelea", 26, UI.ORO))
	v1.add_child(UI.etiqueta("En el duelo tocas una canción de Clone Hero: cada nota que aciertas golpea al rival y, mientras tanto, él toca por su cuenta y golpea a tu equipo. Si te quedas sin vida o él se queda sin vida antes de que acabe el tramo, se decide ahí; si no, gana quien tenga más vida.", 18, UI.TEXTO, true))
	var f1 := HBoxContainer.new()
	f1.add_theme_constant_override("separation", 12)
	v1.add_child(f1)
	var b_modo := UI.boton("Batallas: " + ("DUELO MUSICAL" if modo_duelo else "Combate clásico"), func():
		Ajustes.poner("modo", "clasico" if modo_duelo else "duelo")
		_refrescar(), Vector2(0, 60))
	b_modo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f1.add_child(b_modo)
	var dif: String = Ajustes.obtener("dificultad")
	var bloqueo := Progreso.bloqueo_activo()
	var b_dif := UI.boton("Dificultad preferida: " + NOMBRES_DIF.get(dif, "Medio"), func():
		var i: int = DueloChart.DIF_ORDEN.find(dif)
		Ajustes.poner("dificultad", DueloChart.DIF_ORDEN[(i + 1) % DueloChart.DIF_ORDEN.size()])
		_refrescar(), Vector2(0, 60))
	b_dif.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f1.add_child(b_dif)
	var f1b := HBoxContainer.new()
	v1.add_child(f1b)
	var b_bloqueo := UI.boton("Desbloqueo por canción: " + ("SÍ" if bloqueo else "NO"), func():
		Ajustes.poner("bloqueo", not bloqueo)
		_refrescar(), Vector2(0, 60))
	b_bloqueo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f1b.add_child(b_bloqueo)
	if bloqueo:
		v1.add_child(UI.etiqueta("Cada canción empieza en la dificultad más fácil que traiga. Cuando ganas un duelo en ella tocando tú (con Auto no cuenta) se desbloquea la siguiente solo para esa canción: Fácil → Medio → Difícil → Experto. La dificultad preferida es la que se usará cuando esté desbloqueada.", 17, UI.TENUE, true))
	else:
		v1.add_child(UI.etiqueta("Sin bloqueo: todas las dificultades que traiga cada canción están disponibles.", 17, UI.TENUE, true))
	if modo_duelo and jugables.is_empty():
		v1.add_child(UI.etiqueta("Todavía no hay canciones: mientras tanto las batallas son el combate clásico.", 18, Color("#ff9a6a"), true))

	# --- Carpetas
	var p2 := UI.panel()
	cuerpo.add_child(p2)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 8)
	p2.add_child(v2)
	v2.add_child(UI.etiqueta("Carpetas de canciones", 26, UI.ORO))
	v2.add_child(UI.etiqueta("Elige la carpeta donde tienes tus canciones (la de Clone Hero, por ejemplo). Cada canción es una carpeta con notes.chart o notes.mid, song.ini y su audio (.ogg, .mp3 o .wav).", 18, UI.TEXTO, true))
	var raices: Array = Ajustes.obtener("raices")
	for r in raices:
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 10)
		var l := UI.etiqueta(String(r), 18, UI.ESPECTRAL)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		fila.add_child(l)
		fila.add_child(UI.boton("Quitar", func():
			var nuevas: Array = Ajustes.obtener("raices").duplicate()
			nuevas.erase(r)
			Ajustes.poner("raices", nuevas)
			_refrescar(), Vector2(130, 50)))
		v2.add_child(fila)
	var f2 := HBoxContainer.new()
	f2.add_theme_constant_override("separation", 12)
	v2.add_child(f2)
	var b_add := UI.boton("+ Agregar carpeta", _elegir_carpeta, Vector2(0, 60))
	b_add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f2.add_child(b_add)
	if OS.get_name() == "Android":
		var b_perm := UI.boton("Dar permiso de archivos", func():
			OS.request_permissions()
			UI.aviso(self, "Permiso de archivos", "Android te llevará a una pantalla: activa \"Permitir acceso a todos los archivos\" para Héroe del Rock y vuelve. Si no aparece, está en Ajustes › Apps › Héroe del Rock › Permisos."), Vector2(0, 60))
		b_perm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		f2.add_child(b_perm)
	var b_buscar := UI.boton("Buscar canciones", _buscar, Vector2(0, 60))
	b_buscar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_buscar.disabled = raices.is_empty() or buscando
	f2.add_child(b_buscar)
	lbl_busqueda = UI.etiqueta("", 18, UI.TENUE, true)
	v2.add_child(lbl_busqueda)

	# --- Canciones encontradas
	var p3 := UI.panel()
	cuerpo.add_child(p3)
	var v3 := VBoxContainer.new()
	v3.add_theme_constant_override("separation", 8)
	p3.add_child(v3)
	var total: int = Biblioteca.lista.size()
	v3.add_child(UI.etiqueta("Canciones: %d listas para jugar de %d encontradas" % [jugables.size(), total], 26, UI.ORO))
	var no_jugables := Biblioteca.lista.filter(func(c): return not bool(c.get("jugable", false)))
	if not no_jugables.is_empty():
		var motivos := {}
		for c in no_jugables:
			motivos[c["motivo"]] = int(motivos.get(c["motivo"], 0)) + 1
		var txt := []
		for k in motivos:
			txt.append("%d: %s" % [motivos[k], k])
		v3.add_child(UI.etiqueta("No se pueden jugar → " + "  |  ".join(txt), 16, Color("#ff9a6a"), true))
	if not jugables.is_empty():
		v3.add_child(UI.etiqueta("Toca una canción para probarla y elegirla para tu próximo duelo (si no, se elige una al azar).", 18, UI.TEXTO, true))
		v3.add_child(DueloUI.lista(desliza, DueloUI.items_canciones(jugables), func(c: Dictionary):
			var prueba := Biblioteca.probar(c, Progreso.efectiva(c, String(Ajustes.obtener("dificultad"))))
			if prueba["ok"]:
				Ajustes.poner("cancion", c["ruta"])
				var estado := Progreso.estado_texto(c)
				UI.aviso(self, "Canción lista", "%s\n\n%s%s\n\nSonará en tu próximo duelo." % [c["nombre"], prueba["texto"], ("\n" + estado) if estado != "" else ""])
			else:
				UI.aviso(self, "Esta canción no se puede jugar", "%s\n\n%s" % [c["nombre"], prueba["texto"]]), 300.0, "Buscar por canción, artista o álbum..."))

	# --- Calibración
	var p4 := UI.panel()
	cuerpo.add_child(p4)
	var v4 := VBoxContainer.new()
	v4.add_theme_constant_override("separation", 8)
	p4.add_child(v4)
	v4.add_child(UI.etiqueta("Retraso del audio", 26, UI.ORO))
	v4.add_child(UI.etiqueta("Si sientes que las notas llegan tarde respecto a la música, sube el valor; si llegan antes, bájalo. Con audífonos Bluetooth casi siempre hace falta subirlo.", 18, UI.TEXTO, true))
	var f4 := HBoxContainer.new()
	f4.add_theme_constant_override("separation", 12)
	v4.add_child(f4)
	var ms: int = int(Ajustes.obtener("calibracion_ms"))
	for paso in [-50, -10]:
		f4.add_child(UI.boton("%d ms" % paso, _calibrar.bind(paso), Vector2(120, 56)))
	var l_ms := UI.etiqueta("%+d ms" % ms, 28, UI.ESPECTRAL)
	l_ms.custom_minimum_size = Vector2(160, 0)
	l_ms.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	f4.add_child(l_ms)
	for paso in [10, 50]:
		f4.add_child(UI.boton("+%d ms" % paso, _calibrar.bind(paso), Vector2(120, 56)))


func _calibrar(paso: int) -> void:
	Ajustes.poner("calibracion_ms", clampi(int(Ajustes.obtener("calibracion_ms")) + paso, -500, 500))
	_refrescar()


# ---------------------------------------------------------------------
# Carpetas
# ---------------------------------------------------------------------

func _elegir_carpeta() -> void:
	if capa_dialogo != null:
		return
	var capa := UI.capa_modal(self)
	capa_dialogo = capa
	var v := UI.centrado(capa, 1000)
	v.add_child(UI.etiqueta("¿Dónde están tus canciones?", 28, UI.ORO))
	var cerrar := func():
		capa.queue_free()
		capa_dialogo = null
	v.add_child(DueloUI.explorador(desliza, Biblioteca.carpeta_inicial(), func(ruta: String):
		var raices: Array = Ajustes.obtener("raices").duplicate()
		if not ruta in raices:
			raices.append(ruta)
		Ajustes.poner("raices", raices)
		cerrar.call()
		_refrescar()
		_buscar(), cerrar))


func _buscar() -> void:
	if buscando:
		return
	var raices: Array = Ajustes.obtener("raices")
	if raices.is_empty():
		UI.aviso(self, "Sin carpetas", "Primero agrega la carpeta donde tienes tus canciones.")
		return
	buscando = true
	if lbl_busqueda != null:
		lbl_busqueda.text = "Buscando..."
	var todas := []
	for r in raices:
		var lst: Array = await Biblioteca.escanear(String(r), func(vistas: int, n: int):
			if is_instance_valid(lbl_busqueda):
				lbl_busqueda.text = "Buscando... %d carpetas revisadas, %d canciones" % [vistas, n])
		todas.append_array(lst)
		if not is_inside_tree():
			return
	Biblioteca.establecer(todas)
	buscando = false
	_refrescar()
	if todas.is_empty() and lbl_busqueda != null:
		lbl_busqueda.text = "No se encontró ninguna canción. En Android revisa el permiso de archivos."
