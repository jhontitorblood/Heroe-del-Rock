extends Node
## Música de fondo y volumen del juego.
## - La música de menús suena en todas las pantallas y se apaga (con desvanecido)
##   solo en SIN_MUSICA: el video de intro y el combate.
## - Los ajustes (música y efectos: encendido y volumen) se guardan en user://ajustes.json,
##   aparte de la partida, así se conservan aunque empieces una partida nueva.

const RUTA_AJUSTES := "user://ajustes.json"
const MUSICA_MENU := "res://assets/musica/musica_menu"
## Pantallas sin música de menús (todas las demás la tienen)
const SIN_MUSICA := ["intro", "combate"]
const BUS_MUSICA := "Musica"
const BUS_EFECTOS := "Efectos"
## Refuerzo general de volumen (+50 % ≈ +3,5 dB). Un limitador en Master evita que sature.
const GANANCIA_DB := 3.5

var ajustes := {"musica_on": true, "musica_vol": 0.7, "efectos_on": true, "efectos_vol": 0.9}
var reproductor: AudioStreamPlayer
var reproductor_batalla: AudioStreamPlayer
var tw_batalla: Tween
## La música de batalla va un poco más baja que la de menús para que se oigan los golpes
const BATALLA_DB := -3.0
var tw: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_crear_bus(BUS_MUSICA)
	_crear_bus(BUS_EFECTOS)
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.3
		AudioServer.add_bus_effect(0, lim)
	_cargar()
	reproductor = AudioStreamPlayer.new()
	reproductor.bus = BUS_MUSICA
	add_child(reproductor)
	reproductor_batalla = AudioStreamPlayer.new()
	reproductor_batalla.bus = BUS_MUSICA
	add_child(reproductor_batalla)
	var st := _cargar_musica()
	if st:
		reproductor.stream = st
	aplicar()


func _crear_bus(nombre: String) -> void:
	if AudioServer.get_bus_index(nombre) != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, nombre)
	AudioServer.set_bus_send(i, "Master")


func _cargar_musica(base := MUSICA_MENU) -> AudioStream:
	for ext: String in [".ogg", ".mp3", ".wav"]:
		var ruta: String = base + ext
		if ResourceLoader.exists(ruta):
			var st: AudioStream = load(ruta)
			if "loop" in st:
				st.set("loop", true)
			return st
	return null


## Llamar al cambiar de pantalla: decide si la música de menús suena o no.
func pantalla(nombre: String) -> void:
	if nombre != "combate" and reproductor_batalla.playing:
		_parar_batalla()
	if reproductor == null or reproductor.stream == null:
		return
	if not (nombre in SIN_MUSICA):
		if reproductor.stream_paused:
			reproductor.stream_paused = false  # sigue desde donde quedó
		elif not reproductor.playing:
			reproductor.volume_db = -40.0
			reproductor.play()
		_desvanecer(0.0, 0.8)
	elif reproductor.playing and not reproductor.stream_paused:
		_desvanecer(-40.0, 0.8, true)


## Música de fondo de una batalla: empieza en el segundo "inicio" y al terminar
## vuelve a ese mismo segundo. nombre vacío = batalla sin música.
func batalla(nombre: String, inicio := 0.0) -> void:
	if nombre == "":
		return
	var st := _cargar_musica("res://assets/musica/" + nombre)
	if st == null:
		return
	if "loop_offset" in st:
		st.set("loop_offset", inicio)
	if tw_batalla:
		tw_batalla.kill()
	reproductor_batalla.stream = st
	reproductor_batalla.volume_db = BATALLA_DB
	reproductor_batalla.play(inicio)


func _parar_batalla() -> void:
	if tw_batalla:
		tw_batalla.kill()
	tw_batalla = create_tween()
	tw_batalla.tween_property(reproductor_batalla, "volume_db", -40.0, 0.8)
	tw_batalla.tween_callback(reproductor_batalla.stop)


## Apaga la música de batalla (el duelo pone la canción elegida).
func detener_batalla() -> void:
	if reproductor_batalla != null and reproductor_batalla.playing:
		_parar_batalla()


func sonando_batalla() -> bool:
	return reproductor_batalla != null and reproductor_batalla.playing


func sonando() -> bool:
	return reproductor != null and reproductor.playing and not reproductor.stream_paused


func _desvanecer(destino_db: float, dur: float, detener := false) -> void:
	if tw:
		tw.kill()
	tw = create_tween()
	tw.tween_property(reproductor, "volume_db", destino_db, dur)
	if detener:
		tw.tween_callback(func(): reproductor.stream_paused = true)


## Aplica encendido/volumen a los buses de música y efectos.
func aplicar() -> void:
	for par in [[BUS_MUSICA, "musica"], [BUS_EFECTOS, "efectos"]]:
		var i := AudioServer.get_bus_index(par[0])
		var vol: float = ajustes[par[1] + "_vol"]
		var on: bool = ajustes[par[1] + "_on"]
		AudioServer.set_bus_mute(i, not on or vol <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(max(vol, 0.001)) + GANANCIA_DB)


func cambiar(clave: String, valor) -> void:
	ajustes[clave] = valor
	aplicar()
	_guardar()


func _cargar() -> void:
	if not FileAccess.file_exists(RUTA_AJUSTES):
		return
	var v = JSON.parse_string(FileAccess.get_file_as_string(RUTA_AJUSTES))
	if typeof(v) == TYPE_DICTIONARY:
		for k in ajustes:
			if v.has(k):
				ajustes[k] = v[k]


func _guardar() -> void:
	var f := FileAccess.open(RUTA_AJUSTES, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(ajustes))
		f.close()
