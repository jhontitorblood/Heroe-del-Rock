extends RefCounted
## Progreso por canción: qué dificultades trae su chart y cuáles ya ganaste.
##
## Cada canción empieza en la dificultad más fácil que tenga. Al ganar un duelo tocando tú
## (sin Auto) se desbloquea la siguiente, solo para esa canción: Fácil → Medio → Difícil → Experto.
## Se guarda en el teléfono (user://duelo_progreso.json), aparte de las partidas.

const DueloChart = preload("res://scripts/duelo/duelo_chart.gd")
const Ajustes = preload("res://scripts/duelo/duelo_ajustes.gd")

const RUTA := "user://duelo_progreso.json"
const NOMBRES := {"facil": "Fácil", "medio": "Medio", "dificil": "Difícil", "experto": "Experto"}

static var _d := Dictionary()
static var _cargado := false


static func nombre_dif(dif: String) -> String:
	return String(NOMBRES.get(dif, dif))


## Identifica la canción aunque cambie de carpeta: nombre, artista y charter.
static func clave(c: Dictionary) -> String:
	return "%s|%s|%s" % [String(c.get("nombre", "")).to_lower(), String(c.get("artista", "")).to_lower(), String(c.get("charter", "")).to_lower()]


static func bloqueo_activo() -> bool:
	return bool(Ajustes.obtener("bloqueo"))


static func _datos() -> Dictionary:
	if not _cargado:
		_cargado = true
		_d = Dictionary()
		if FileAccess.file_exists(RUTA):
			var v = JSON.parse_string(FileAccess.get_file_as_string(RUTA))
			if typeof(v) == TYPE_DICTIONARY:
				_d = v
	return _d


static func _guardar() -> void:
	var f := FileAccess.open(RUTA, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_datos()))


## Ficha de la canción; la crea (en memoria) si no existía. Las listas se crean en ejecución:
## en el juego exportado los literales constantes no se pueden modificar.
static func _ficha(c: Dictionary) -> Dictionary:
	var d := _datos()
	var k := clave(c)
	if not d.has(k) or typeof(d[k]) != TYPE_DICTIONARY:
		var f := Dictionary()
		f["ganadas"] = Array()
		d[k] = f
	var ficha: Dictionary = d[k]
	if typeof(ficha.get("ganadas")) != TYPE_ARRAY:
		ficha["ganadas"] = Array()
	return ficha


## Dificultades ganadas (solo lee lo guardado; no analiza el chart).
static func ganadas(c: Dictionary) -> Array:
	var f = _datos().get(clave(c))
	if typeof(f) == TYPE_DICTIONARY and typeof(f.get("ganadas")) == TYPE_ARRAY:
		return f["ganadas"]
	return Array()


## Dificultades que trae el chart, de fácil a experto. Se analiza una vez y se guarda.
static func escalera(c: Dictionary) -> Array:
	var ruta := String(c.get("ruta", ""))
	var f = _datos().get(clave(c))
	if typeof(f) == TYPE_DICTIONARY and String(f.get("ruta", "")) == ruta and typeof(f.get("disp")) == TYPE_ARRAY and not f["disp"].is_empty():
		return f["disp"]
	var r := DueloChart.dificultades_de(ruta)
	var disp: Array = r["dificultades"]
	if not disp.is_empty():
		var ficha := _ficha(c)
		ficha["ruta"] = ruta
		ficha["disp"] = disp
		ficha["instrumento"] = String(r["instrumento"])
		_guardar()
	return disp


## Dificultades que se pueden jugar ahora: la primera siempre, y cada una al ganar la anterior.
## Con el bloqueo desactivado, todas las que traiga el chart.
static func desbloqueadas(c: Dictionary) -> Array:
	var esc := escalera(c)
	if esc.is_empty() or not bloqueo_activo():
		return esc
	var g := ganadas(c)
	var libres := Array()
	for i in esc.size():
		if i == 0 or esc[i - 1] in g:
			libres.append(esc[i])
		else:
			break
	return libres


## Dificultad que se usará: la pedida si está desbloqueada; si no, la más alta desbloqueada por debajo.
static func efectiva(c: Dictionary, pedida: String) -> String:
	var libres := desbloqueadas(c)
	if libres.is_empty() or pedida in libres:
		return pedida
	var orden: Array = DueloChart.DIF_ORDEN
	var tope := orden.find(pedida)
	var mejor := String(libres[0])
	for d in libres:
		if orden.find(d) <= tope:
			mejor = String(d)
	return mejor


## La primera dificultad que sigue bloqueada ("" si no queda ninguna).
static func siguiente_bloqueada(c: Dictionary) -> String:
	var libres := desbloqueadas(c)
	for d in escalera(c):
		if not d in libres:
			return String(d)
	return ""


## Anota un duelo ganado. Devuelve la dificultad que se acaba de desbloquear ("" si ninguna).
static func registrar_victoria(c: Dictionary, dif: String) -> String:
	if dif == "":
		return ""
	var antes := desbloqueadas(c)
	var g: Array = _ficha(c)["ganadas"]
	if not dif in g:
		g.append(dif)
	_guardar()
	var despues := desbloqueadas(c)
	if despues.size() > antes.size():
		return String(despues[despues.size() - 1])
	return ""


## "Fácil: ganada · Medio: disponible · Difícil: bloqueada ..." ("" si no hay bloqueo).
static func estado_texto(c: Dictionary) -> String:
	var esc := escalera(c)
	if esc.is_empty() or not bloqueo_activo():
		return ""
	if esc.size() == 1:
		return "Esta canción solo trae la dificultad %s." % nombre_dif(String(esc[0]))
	var libres := desbloqueadas(c)
	var g := ganadas(c)
	var partes := []
	for d in esc:
		var est := "bloqueada"
		if d in g:
			est = "ganada"
		elif d in libres:
			est = "disponible"
		partes.append("%s: %s" % [nombre_dif(String(d)), est])
	return " · ".join(partes)


## Para la lista de canciones: "ganó Fácil, Medio" ("" si nada o sin bloqueo).
static func resumen(c: Dictionary) -> String:
	var g := ganadas(c)
	if g.is_empty():
		return ""
	var partes := []
	for d in DueloChart.DIF_ORDEN:
		if d in g:
			partes.append(nombre_dif(String(d)))
	return "ganó " + ", ".join(partes)


## Solo para pruebas.
static func reiniciar(borrar_archivo := false) -> void:
	_cargado = false
	_d = Dictionary()
	if borrar_archivo and FileAccess.file_exists(RUTA):
		DirAccess.remove_absolute(RUTA)
