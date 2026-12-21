extends RefCounted
## Ajustes del duelo. Son del teléfono (no de la partida): carpetas de canciones, modo,
## dificultad, calibración del retraso del audio y última canción elegida.

const RUTA := "user://duelo_ajustes.json"
const DEFECTO := {
	"raices": [],  # carpetas donde buscar canciones
	"modo": "duelo",  # "duelo" o "clasico" (combate por turnos de siempre)
	"dificultad": "medio",  # dificultad preferida: facil / medio / dificil / experto
	"bloqueo": true,  # cada canción empieza en su dificultad más fácil y se desbloquean ganando
	"calibracion_ms": 0,  # + si las notas llegan tarde respecto al audio
	"cancion": "",  # ruta de la última canción elegida
}

static var _d := {}
static var _cargado := false


static func datos() -> Dictionary:
	if not _cargado:
		_cargado = true
		_d = DEFECTO.duplicate(true)
		if FileAccess.file_exists(RUTA):
			var v = JSON.parse_string(FileAccess.get_file_as_string(RUTA))
			if typeof(v) == TYPE_DICTIONARY:
				for k in v:
					_d[k] = v[k]
	return _d


static func obtener(clave: String):
	return datos().get(clave, DEFECTO.get(clave))


static func poner(clave: String, valor) -> void:
	datos()[clave] = valor
	guardar()


static func guardar() -> void:
	var f := FileAccess.open(RUTA, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(datos()))


## Solo para pruebas: vuelve a leer del disco / empieza de cero.
static func reiniciar(borrar_archivo := false) -> void:
	_cargado = false
	_d = {}
	if borrar_archivo and FileAccess.file_exists(RUTA):
		DirAccess.remove_absolute(RUTA)
