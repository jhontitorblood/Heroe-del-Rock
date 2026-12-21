extends RefCounted
## Biblioteca de canciones de Clone Hero: busca carpetas con notes.chart / notes.mid (+ song.ini),
## encuentra su audio (song.ogg y pistas sueltas) y las prepara para el duelo.

const DueloChart = preload("res://scripts/duelo/duelo_chart.gd")
const Ajustes = preload("res://scripts/duelo/duelo_ajustes.gd")

const CACHE := "user://duelo_biblioteca.json"
## Formatos de audio que Godot sabe reproducir. (.opus, .m4a y .flac no: hay que convertirlos a .ogg)
const AUDIO_OK := ["ogg", "mp3", "wav"]
const AUDIO_NO := ["opus", "m4a", "flac", "aac", "wma"]
## Pistas que no se mezclan en la canción
const AUDIO_IGNORAR := ["preview", "crowd"]
const NOMBRES_CHART := ["notes.chart", "notes.mid"]
const MAX_PROFUNDIDAD := 7

## Canciones conocidas (se leen del caché la primera vez que se piden).
static var lista: Array = []
static var _lista_cargada := false


## Canciones que se pueden jugar (con chart y audio que Godot sepa reproducir).
static func jugables() -> Array:
	if not _lista_cargada:
		_lista_cargada = true
		lista = cargar_cache(Ajustes.obtener("raices"))
	return lista.filter(func(c): return bool(c.get("jugable", false)))


## Reemplaza la lista (después de buscar) y la guarda.
static func establecer(canciones: Array) -> void:
	lista = canciones
	_lista_cargada = true
	guardar_cache(Ajustes.obtener("raices"), canciones)


## Ruta de inicio sugerida para el explorador de carpetas según el sistema.
static func carpeta_inicial() -> String:
	if OS.get_name() == "Android":
		for c in ["/storage/emulated/0/Clone Hero/Songs", "/storage/emulated/0/Download", "/storage/emulated/0"]:
			if DirAccess.dir_exists_absolute(c):
				return c
		return "/storage/emulated/0"
	return OS.get_environment("HOME") if OS.get_environment("HOME") != "" else "/"


## Busca canciones en `raiz` (y sus subcarpetas) mirando unas cuantas carpetas por fotograma,
## para no congelar la pantalla. `progreso` (Callable opcional) recibe (carpetas_vistas, canciones).
## Es una corrutina: usar con `await`.
static func escanear(raiz: String, progreso := Callable()) -> Array:
	var canciones := []
	var pendientes := [[raiz, 0]]
	var vistas := 0
	var bucle := Engine.get_main_loop() as SceneTree
	while not pendientes.is_empty():
		var par: Array = pendientes.pop_back()
		var ruta: String = par[0]
		var d := DirAccess.open(ruta)
		if d == null:
			continue
		vistas += 1
		var archivos := d.get_files()
		var minus := []
		for f in archivos:
			minus.append(String(f).to_lower())
		var es_cancion := false
		for n in NOMBRES_CHART:
			if n in minus:
				es_cancion = true
		if es_cancion:
			canciones.append(entrada(ruta, archivos))
		elif int(par[1]) < MAX_PROFUNDIDAD:
			for sub in d.get_directories():
				if not String(sub).begins_with("."):
					pendientes.append([ruta.path_join(sub), int(par[1]) + 1])
		if vistas % 20 == 0:
			if progreso.is_valid():
				progreso.call(vistas, canciones.size())
			if bucle != null:
				await bucle.process_frame
	canciones.sort_custom(func(a, b): return (String(a["artista"]) + "|" + String(a["nombre"])).to_lower() < (String(b["artista"]) + "|" + String(b["nombre"])).to_lower())
	return canciones


## Ficha de una carpeta de canción (solo lee el song.ini y la lista de archivos: es rápido).
static func entrada(ruta: String, archivos: PackedStringArray = PackedStringArray()) -> Dictionary:
	if archivos.is_empty():
		var d := DirAccess.open(ruta)
		if d != null:
			archivos = d.get_files()
	var ini := {}
	for f in archivos:
		if String(f).to_lower() == "song.ini":
			ini = DueloChart.leer_ini(ruta.path_join(f))
	var audio := audio_de(ruta, archivos)
	var formato := ""
	for f in archivos:
		var l := String(f).to_lower()
		if l == "notes.mid":
			formato = "mid"
		elif l == "notes.chart" and formato == "":
			formato = "chart"
	var nombre := String(ini.get("name", ""))
	if nombre == "":
		nombre = ruta.get_file()
	var e := {
		"ruta": ruta,
		"nombre": nombre,
		"artista": String(ini.get("artist", "")),
		"album": String(ini.get("album", "")),
		"genero": String(ini.get("genre", "")),
		"anio": String(ini.get("year", "")),
		"charter": String(ini.get("charter", ini.get("frets", ""))),
		"dificultad": int(String(ini.get("diff_guitar", "-1"))),
		"formato": formato,
		"pistas": audio["pistas"],
		"jugable": audio["jugable"],
		"motivo": audio["motivo"],
	}
	return e


## Archivos de audio de una carpeta: devuelve {pistas: [rutas], jugable, motivo}.
## Se mezclan todas las pistas (song, guitar, drums...) menos "preview" y "crowd".
static func audio_de(ruta: String, archivos: PackedStringArray = PackedStringArray()) -> Dictionary:
	if archivos.is_empty():
		var d := DirAccess.open(ruta)
		if d != null:
			archivos = d.get_files()
	var por_base := {}  # nombre sin extensión -> [extensiones]
	for f in archivos:
		var ext := String(f).get_extension().to_lower()
		if not (ext in AUDIO_OK or ext in AUDIO_NO):
			continue
		var base := String(f).get_basename().to_lower()
		if base in AUDIO_IGNORAR:
			continue
		if not por_base.has(base):
			por_base[base] = []
		por_base[base].append(String(f))
	var pistas := []
	var sin_soporte := ""
	for base in por_base:
		var elegido := ""
		for f2 in por_base[base]:
			if String(f2).get_extension().to_lower() in AUDIO_OK:
				elegido = f2
				break
		if elegido != "":
			pistas.append(ruta.path_join(elegido))
		else:
			sin_soporte = String(por_base[base][0]).get_extension().to_lower()
	if sin_soporte != "":
		return {"pistas": [], "jugable": false, "motivo": "El audio es .%s: conviértelo a .ogg para jugarla." % sin_soporte}
	if pistas.is_empty():
		return {"pistas": [], "jugable": false, "motivo": "La carpeta no tiene audio (.ogg, .mp3 o .wav)."}
	pistas.sort()
	return {"pistas": pistas, "jugable": true, "motivo": ""}


# ---------------------------------------------------------------------
# Caché de la lista
# ---------------------------------------------------------------------

static func guardar_cache(raices: Array, canciones: Array) -> void:
	var f := FileAccess.open(CACHE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"raices": raices, "canciones": canciones}))


static func cargar_cache(raices: Array) -> Array:
	if not FileAccess.file_exists(CACHE):
		return []
	var v = JSON.parse_string(FileAccess.get_file_as_string(CACHE))
	if typeof(v) != TYPE_DICTIONARY:
		return []
	if v.get("raices", []) != raices:
		return []
	var r: Array = v.get("canciones", [])
	return r


# ---------------------------------------------------------------------
# Preparar una canción para jugarla
# ---------------------------------------------------------------------

## Lee el chart de la carpeta en la dificultad pedida; si esa no tiene notas prueba las demás
## (primero las más fáciles). Devuelve el resultado de DueloChart con "dificultad" ya resuelta.
static func leer_chart(ruta: String, dificultad := "medio", instrumento := "guitarra") -> Dictionary:
	var orden: Array = DueloChart.DIF_ORDEN
	var i := orden.find(dificultad)
	var dificultades := [dificultad]
	for k in range(i - 1, -1, -1):
		dificultades.append(orden[k])
	for k in range(i + 1, orden.size()):
		dificultades.append(orden[k])
	# Primero la guitarra; si el chart no la tiene, otra pista de 5 carriles.
	var instrumentos := [instrumento]
	for ins in DueloChart.INSTR_ORDEN:
		if not ins in instrumentos:
			instrumentos.append(ins)
	var primero := {}
	for ins in instrumentos:
		for dif in dificultades:
			var r: Dictionary = DueloChart.cargar(ruta, ins, dif)
			if r.get("ok", false):
				r["instrumento"] = ins
				return r
			if primero.is_empty():
				primero = r
	return primero


## Carga el audio de la canción. Con varias pistas las reproduce sincronizadas.
static func cargar_audio(rutas: Array) -> AudioStream:
	var flujos := []
	for r in rutas:
		var s := _flujo(String(r))
		if s != null:
			flujos.append(s)
	if flujos.is_empty():
		return null
	if flujos.size() == 1:
		return flujos[0]
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = flujos.size()
	for i in flujos.size():
		sync.set_sync_stream(i, flujos[i])
	return sync


## Explica por qué no se pudo cargar el audio ("" si todos los archivos cargan bien).
static func diagnosticar_audio(rutas: Array) -> String:
	var problemas := []
	for r in rutas:
		var ruta := String(r)
		var nombre := ruta.get_file()
		if not FileAccess.file_exists(ruta):
			problemas.append("%s: el archivo no existe o Android no deja leerlo (revisa el permiso de archivos)" % nombre)
			continue
		var tam := FileAccess.get_file_as_bytes(ruta).size()
		if tam == 0:
			problemas.append("%s: no se pudo leer (0 bytes; falta el permiso de archivos o está dañado)" % nombre)
			continue
		if _flujo(ruta) == null:
			problemas.append("%s: Godot no pudo decodificarlo (%d KB, .%s). Conviértelo a .ogg" % [nombre, tam / 1024, ruta.get_extension().to_lower()])
	return "; ".join(problemas)


## Prueba una canción tal como la usará el duelo (chart y audio). Devuelve {ok, texto}.
static func probar(c: Dictionary, dificultad: String) -> Dictionary:
	var r := leer_chart(String(c["ruta"]), dificultad)
	if not r.get("ok", false):
		return {"ok": false, "texto": "No se pudo leer el chart (%s): %s" % [String(c.get("formato", "?")), String(r.get("error", "motivo desconocido"))]}
	var notas: int = r["notas"].size()
	if notas < 8:
		return {"ok": false, "texto": "El chart casi no tiene notas (%d) en ninguna dificultad." % notas}
	var dur := ""
	var pistas: Array = c.get("pistas", [])
	if not pistas.is_empty():
		var a := cargar_audio(pistas)
		if a == null:
			return {"ok": false, "texto": "No se pudo cargar el audio. " + diagnosticar_audio(pistas)}
		var seg := int(a.get_length())
		dur = " · audio %d:%02d" % [seg / 60, seg % 60]
	var pista := "" if String(r.get("instrumento", "guitarra")) == "guitarra" else " · pista de " + String(r.get("instrumento", "")).replace("_", " ")
	return {"ok": true, "texto": "Dificultad %s · %d notas · formato %s%s%s" % [String(r.get("dificultad", dificultad)), notas, String(c.get("formato", "?")), pista, dur]}


static func _flujo(ruta: String) -> AudioStream:
	match ruta.get_extension().to_lower():
		"ogg":
			return AudioStreamOggVorbis.load_from_file(ruta)
		"mp3":
			return AudioStreamMP3.load_from_file(ruta)
		"wav":
			return AudioStreamWAV.load_from_file(ruta)
	return null
