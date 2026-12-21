extends RefCounted
## Piezas de interfaz del duelo que usan la pantalla de canciones y el panel previo al combate.

const UI = preload("res://scripts/ui/ui.gd")
const Biblioteca = preload("res://scripts/duelo/duelo_biblioteca.gd")
const Progreso = preload("res://scripts/duelo/duelo_progreso.gd")

const MAX_VISIBLES := 50


## Lista con buscador. `items`: [{texto, clave, valor}]. `al_elegir` recibe el `valor`.
## `desliza`: el DesplazamientoTactil de la pantalla (para arrastrar con el dedo) o null.
static func lista(desliza: Node, items: Array, al_elegir: Callable, alto := 360.0, ayuda := "Buscar...") -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var filtro := LineEdit.new()
	filtro.placeholder_text = ayuda
	filtro.custom_minimum_size = Vector2(0, 54)
	filtro.add_theme_font_size_override("font_size", 22)
	v.add_child(filtro)
	var cuenta := UI.etiqueta("", 16, UI.TENUE)
	v.add_child(cuenta)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, alto)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var caja := VBoxContainer.new()
	caja.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caja.add_theme_constant_override("separation", 6)
	sc.add_child(caja)
	if desliza != null:
		desliza.registrar(sc)
	var llenar := func(texto: String) -> void:
		for c in caja.get_children():
			c.queue_free()
		var q := texto.strip_edges().to_lower()
		var mostrados := 0
		var total := 0
		for it in items:
			if q != "" and not String(it["clave"]).contains(q):
				continue
			total += 1
			if mostrados >= MAX_VISIBLES:
				continue
			mostrados += 1
			var b := UI.boton(String(it["texto"]), al_elegir.bind(it["valor"]), Vector2(0, 58))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text = true
			b.add_theme_font_size_override("font_size", 20)
			caja.add_child(b)
		cuenta.text = "%d en total%s" % [total, ("  ·  mostrando %d, escribe para buscar" % mostrados) if total > mostrados else ""]
	filtro.text_changed.connect(llenar)
	llenar.call("")
	return v


static func items_canciones(canciones: Array) -> Array:
	var r := []
	for c in canciones:
		var t := String(c["nombre"])
		if String(c["artista"]) != "":
			t = "%s — %s" % [c["artista"], c["nombre"]]
		if int(c.get("dificultad", -1)) >= 0:
			t += "   ★%d" % int(c["dificultad"])
		var gan := Progreso.resumen(c)
		if gan != "":
			t += "   ·   " + gan
		r.append({"texto": t, "clave": (String(c["nombre"]) + " " + String(c["artista"]) + " " + String(c["album"])).to_lower(), "valor": c})
	return r


## Explorador de carpetas para elegir dónde están las canciones. `al_elegir` recibe la ruta.
## Devuelve el contenedor; se reconstruye solo al entrar en carpetas.
static func explorador(desliza: Node, inicio: String, al_elegir: Callable, al_cancelar: Callable) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var estado := {"ruta": inicio}
	var contenido := VBoxContainer.new()
	contenido.add_theme_constant_override("separation", 8)
	v.add_child(contenido)
	# La función se guarda en el diccionario para poder llamarse a sí misma (las lambdas copian las variables)
	estado["dibujar"] = func() -> void:
		for c in contenido.get_children():
			c.queue_free()
		var ruta: String = estado["ruta"]
		contenido.add_child(UI.etiqueta(ruta, 18, UI.ESPECTRAL))
		var d := DirAccess.open(ruta)
		var subs := []
		if d != null:
			for s in d.get_directories():
				if not String(s).begins_with("."):
					subs.append(String(s))
			subs.sort_custom(func(a, b): return a.to_lower() < b.to_lower())
		var items := []
		for s in subs:
			items.append({"texto": "📁  " + s, "clave": s.to_lower(), "valor": s})
		if d == null or (subs.is_empty() and OS.get_name() == "Android" and ruta in ["/storage/emulated/0", "/storage/emulated/0/"]):
			contenido.add_child(UI.etiqueta("No se puede ver esta carpeta. En Android hay que dar el permiso de \"acceso a todos los archivos\".", 18, Color("#ff9a6a"), true))
		var entrar := func(sub: String) -> void:
			estado["ruta"] = ruta.path_join(sub)
			estado["dibujar"].call()
		contenido.add_child(lista(desliza, items, entrar, 250.0, "Buscar carpeta..."))
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 10)
		contenido.add_child(fila)
		var sube := UI.boton("⬆ Subir", func():
			var padre := String(estado["ruta"]).get_base_dir()
			if padre != "" and padre != estado["ruta"]:
				estado["ruta"] = padre
				estado["dibujar"].call(), Vector2(0, 56))
		sube.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(sube)
		var usar := UI.boton("Usar esta carpeta", func(): al_elegir.call(String(estado["ruta"])), Vector2(0, 56))
		usar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(usar)
		var cancelar := UI.boton("Cancelar", al_cancelar, Vector2(0, 56))
		cancelar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(cancelar)
	estado["dibujar"].call()
	return v
