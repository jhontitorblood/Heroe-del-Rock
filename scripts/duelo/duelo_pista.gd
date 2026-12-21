extends Control
## Pista de notas del duelo: dibuja las 5 líneas, lleva el reloj de la canción, reproduce el audio
## y convierte los toques en golpes (con DueloMotor). Cada toque cae en el carril donde se tocó.
## En el teclado: A S D F G (o 1 a 5).

const Motor = preload("res://scripts/duelo/duelo_motor.gd")
const UI = preload("res://scripts/ui/ui.gd")

signal eventos(lista: Array)  # todo lo que pasó (golpes, daño, juicios...) para animar fuera de la pista
signal terminado

const COLORES := [Color("#2fd66b"), Color("#ff4040"), Color("#ffd23a"), Color("#3d8dff"), Color("#ff8a1f")]
const TECLAS := [KEY_A, KEY_S, KEY_D, KEY_F, KEY_G]
const TECLAS_NUM := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
const ANTICIPO := 1.7  # segundos de notas visibles por encima de la línea
const CUENTA := 3.0  # segundos de cuenta regresiva antes del primer segundo del tramo
const LINEA := 0.84  # altura de la línea de toque (fracción del alto)

var motor
var titulo := ""
var calibracion := 0.0  # segundos que se suman al reloj (ajuste de retraso del audio)
var bpm := 0.0
var reproductor: AudioStreamPlayer

var _t := 0.0  # reloj de la canción (segundos de audio)
var _estado := 0  # 0 quieta, 1 jugando, 2 en pausa, 3 terminó
var _audio_pendiente := false
var _sincronizado := false
var _usa_audio := false
var _dedos := {}  # índice de dedo -> carril
var _destello := [0.0, 0.0, 0.0, 0.0, 0.0]  # brillo de cada botón
var _ondas: Array = []  # [carril, edad, color]
var _texto := ""
var _texto_t := 0.0
var _texto_color := Color.WHITE
var _combo_visto := 0
var _t_combo := 0.0


## Prepara y arranca: la cuenta regresiva y luego las notas.
func iniciar(m, flujo: AudioStream, calib := 0.0, bpm_inicial := 0.0, nombre := "") -> void:
	motor = m
	titulo = nombre
	calibracion = calib
	bpm = bpm_inicial
	_t = motor.ini - CUENTA
	_usa_audio = flujo != null and DisplayServer.get_name() != "headless"
	if flujo != null:
		reproductor = AudioStreamPlayer.new()
		reproductor.stream = flujo
		reproductor.bus = "Musica"
		add_child(reproductor)
	_audio_pendiente = _usa_audio
	_estado = 1
	set_process(true)
	if _usa_audio and _t >= 0.0:
		_empezar_audio()


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)


func _empezar_audio() -> void:
	_audio_pendiente = false
	if reproductor != null:
		reproductor.play(maxf(0.0, _t))


## Segundo actual de la canción tal como lo ve quien juega.
func tiempo() -> float:
	return _t + calibracion


func pausar() -> void:
	if _estado != 1:
		return
	_estado = 2
	if reproductor != null:
		reproductor.stream_paused = true


func reanudar() -> void:
	if _estado != 2:
		return
	_estado = 1
	_sincronizado = false
	if reproductor != null:
		reproductor.stream_paused = false


func detener() -> void:
	_estado = 3
	set_process(false)
	if reproductor != null:
		reproductor.stop()


func _notification(what: int) -> void:
	# Si la app pasa a segundo plano, la canción se pausa
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if _estado == 1 and DisplayServer.get_name() != "headless":
			pausar()
			_texto = "Pausa: toca para seguir"
			_texto_t = 99.0


func _process(delta: float) -> void:
	if _estado != 1:
		return
	_avanzar_reloj(delta)
	var ev: Array = motor.actualizar(tiempo())
	_procesar(ev)
	for i in 5:
		_destello[i] = maxf(0.0, _destello[i] - delta * 5.0)
	for o in _ondas:
		o[1] += delta
	_ondas = _ondas.filter(func(o): return o[1] < 0.3)
	_texto_t = maxf(0.0, _texto_t - delta)
	_t_combo = maxf(0.0, _t_combo - delta)
	if motor.terminado:
		_estado = 3
		if reproductor != null:
			reproductor.stop()
		queue_redraw()
		terminado.emit()
		return
	queue_redraw()


func _avanzar_reloj(delta: float) -> void:
	_t += delta
	if _audio_pendiente and _t >= 0.0:
		_empezar_audio()
	# El audio manda: se ajusta el reloj a lo que se está escuchando (con la latencia de salida)
	if _usa_audio and reproductor != null and reproductor.playing and is_equal_approx(Engine.time_scale, 1.0):
		var p := reproductor.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
		if p > 0.05:
			if not _sincronizado or absf(p - _t) > 0.25:
				_t = p
				_sincronizado = true
			else:
				_t += (p - _t) * 0.08


# ---------------------------------------------------------------------
# Toques
# ---------------------------------------------------------------------

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if _estado == 2 and ev.pressed:
			reanudar()
			_texto_t = 0.0
			accept_event()
			return
		if _estado != 1:
			return
		if ev.pressed:
			var c := clampi(int(ev.position.x / maxf(1.0, size.x) * 5.0), 0, 4)
			_dedos[ev.index] = c
			tocar_carril(c, ev.index)
		else:
			_dedos.erase(ev.index)
			motor.soltar(ev.index)
		accept_event()


func _input(ev: InputEvent) -> void:
	if _estado != 1 or not (ev is InputEventKey) or ev.echo:
		return
	for c in 5:
		if ev.keycode == TECLAS[c] or ev.keycode == TECLAS_NUM[c]:
			if ev.pressed:
				tocar_carril(c, 100 + c)
			else:
				motor.soltar(100 + c)


## Un toque en un carril (también lo usan las pruebas).
func tocar_carril(carril: int, dedo := 0) -> void:
	if _estado != 1 or motor == null:
		return
	_destello[carril] = 1.0
	_procesar(motor.tocar(carril, tiempo(), dedo))


func _procesar(ev: Array) -> void:
	if ev.is_empty():
		return
	for e in ev:
		match e["t"]:
			"juicio":
				var j: int = e["juicio"]
				_texto = Motor.NOMBRE_JUICIO[j]
				_texto_color = [Color("#ffe14a"), Color("#7dff9a"), Color("#c8c8d8")][j]
				_texto_t = 0.5
				_combo_visto = int(e["combo"])
				_t_combo = 0.35
				for c in 5:
					if (int(e["mask"]) & (1 << c)) != 0:
						_destello[c] = 1.0
						_ondas.append([c, 0.0, COLORES[c]])
			"falla":
				_texto = "Fallaste"
				_texto_color = Color("#ff6a6a")
				_texto_t = 0.45
			"combo_roto":
				_combo_visto = 0
	eventos.emit(ev)


# ---------------------------------------------------------------------
# Dibujo
# ---------------------------------------------------------------------

func _draw() -> void:
	if motor == null:
		return
	var w := size.x
	var h := size.y
	var fuente: Font = UI.FUENTE_ROCK
	var ancho_c := w / 5.0
	var y_linea := h * LINEA
	var vel := (y_linea + 30.0) / ANTICIPO  # píxeles por segundo
	var ahora := tiempo()
	# Fondo
	draw_rect(Rect2(0, 0, w, h), Color(0.03, 0.02, 0.07, 0.8))
	for c in 5:
		var x0 := c * ancho_c
		draw_rect(Rect2(x0, 0, ancho_c, h), Color(COLORES[c], 0.06 + 0.16 * _destello[c]))
		if c > 0:
			draw_line(Vector2(x0, 0), Vector2(x0, h), Color(1, 1, 1, 0.1), 1.5)
	# Líneas de compás
	if bpm > 20.0:
		var paso := 60.0 / bpm
		var k := ceilf((ahora - 0.3) / paso)
		while true:
			var yb := y_linea - (k * paso - ahora) * vel
			if yb < 0.0:
				break
			draw_line(Vector2(0, yb), Vector2(w, yb), Color(1, 1, 1, 0.08), 1.0)
			k += 1.0
	# Notas (de las más lejanas a las más cercanas, para que las de abajo queden encima)
	var radio := ancho_c * 0.34
	var cuantas := 0
	var i: int = maxi(0, motor._primera - 1)
	while i < motor.gemas.size():
		var g: Dictionary = motor.gemas[i]
		var dt: float = float(g["t"]) - ahora
		if dt > ANTICIPO + 0.1:
			break
		i += 1
		var est: int = g["est"]
		if est == 1 and float(g["dur"]) < 0.25:
			continue
		var fin_g: float = float(g["t"]) + float(g["dur"])
		if fin_g - ahora < -0.4:
			continue
		var y := y_linea - dt * vel
		var apagada := est == 2
		var sostiene: bool = motor.sostenidas.has(i - 1)
		if int(g["mask"]) == 31 and bool(g["abierta"]):
			var colo := Color("#b05cff") if not apagada else Color(0.4, 0.4, 0.45)
			draw_rect(Rect2(6, y - 9, w - 12, 18), colo)
			draw_rect(Rect2(6, y - 9, w - 12, 18), Color.WHITE, false, 2.0)
		else:
			for c in 5:
				if (int(g["mask"]) & (1 << c)) == 0:
					continue
				var cx := c * ancho_c + ancho_c * 0.5
				var col: Color = COLORES[c] if not apagada else Color(0.4, 0.4, 0.45)
				if float(g["dur"]) >= 0.25:
					var y_fin := y_linea - (fin_g - ahora) * vel
					var y_ini := minf(y, y_linea) if est == 1 else y
					var ancho_s := ancho_c * 0.2
					draw_rect(Rect2(cx - ancho_s * 0.5, y_fin, ancho_s, maxf(0.0, y_ini - y_fin)), Color(col, 0.85 if (sostiene or est == 0) else 0.3))
				if est == 1:
					continue
				draw_circle(Vector2(cx, y), radio, Color(0.05, 0.05, 0.08))
				draw_circle(Vector2(cx, y), radio * 0.88, Color("#fff2a8") if bool(g["estrella"]) and not apagada else col)
				draw_circle(Vector2(cx, y), radio * 0.46, Color(0.08, 0.08, 0.12, 0.55))
				draw_circle(Vector2(cx - radio * 0.28, y - radio * 0.3), radio * 0.16, Color(1, 1, 1, 0.55))
		cuantas += 1
	# Línea y botones
	draw_line(Vector2(0, y_linea), Vector2(w, y_linea), Color(1, 1, 1, 0.55), 2.0)
	for c in 5:
		var cx2 := c * ancho_c + ancho_c * 0.5
		var col2: Color = COLORES[c]
		draw_circle(Vector2(cx2, y_linea), radio * 1.12, Color(0, 0, 0, 0.6))
		draw_arc(Vector2(cx2, y_linea), radio * 1.05, 0, TAU, 28, col2, 4.0, true)
		if _destello[c] > 0.0:
			draw_circle(Vector2(cx2, y_linea), radio * 0.95, Color(col2, 0.25 + 0.65 * _destello[c]))
	for o in _ondas:
		var cx3 := int(o[0]) * ancho_c + ancho_c * 0.5
		var p: float = float(o[1]) / 0.3
		draw_arc(Vector2(cx3, y_linea), radio * (1.1 + 1.1 * p), 0, TAU, 28, Color(o[2], 1.0 - p), 4.0, true)
	# Combo
	if _combo_visto >= 2:
		var esc := 1.0 + 0.25 * (_t_combo / 0.35)
		var tam := int(46 * esc)
		draw_string_outline(fuente, Vector2(0, h * 0.2), "x%d" % _combo_visto, HORIZONTAL_ALIGNMENT_CENTER, w, tam, 8, Color.BLACK)
		draw_string(fuente, Vector2(0, h * 0.2), "x%d" % _combo_visto, HORIZONTAL_ALIGNMENT_CENTER, w, tam, Color("#ffd23a") if _combo_visto >= 10 else Color.WHITE)
	# Juicio del último toque
	if _texto_t > 0.0:
		var alfa := minf(1.0, _texto_t * 3.0)
		draw_string_outline(fuente, Vector2(0, y_linea - radio * 2.4), _texto, HORIZONTAL_ALIGNMENT_CENTER, w, 34, 7, Color(0, 0, 0, alfa))
		draw_string(fuente, Vector2(0, y_linea - radio * 2.4), _texto, HORIZONTAL_ALIGNMENT_CENTER, w, 34, Color(_texto_color, alfa))
	# Cuenta regresiva
	var falta: float = motor.ini - ahora
	if falta > 0.0 and _estado == 1:
		var n := int(ceilf(falta))
		if n <= 3:
			draw_string_outline(fuente, Vector2(0, h * 0.5), str(n), HORIZONTAL_ALIGNMENT_CENTER, w, 110, 14, Color.BLACK)
			draw_string(fuente, Vector2(0, h * 0.5), str(n), HORIZONTAL_ALIGNMENT_CENTER, w, 110, Color.WHITE)
	elif ahora - motor.ini < 0.8 and _estado == 1:
		draw_string_outline(fuente, Vector2(0, h * 0.5), "¡A TOCAR!", HORIZONTAL_ALIGNMENT_CENTER, w, 64, 10, Color.BLACK)
		draw_string(fuente, Vector2(0, h * 0.5), "¡A TOCAR!", HORIZONTAL_ALIGNMENT_CENTER, w, 64, Color("#ffd23a"))
	if _estado == 2:
		draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.55))
		draw_string_outline(fuente, Vector2(0, h * 0.5), "Pausa", HORIZONTAL_ALIGNMENT_CENTER, w, 60, 10, Color.BLACK)
		draw_string(fuente, Vector2(0, h * 0.5), "Pausa", HORIZONTAL_ALIGNMENT_CENTER, w, 60, Color.WHITE)
		draw_string(fuente, Vector2(0, h * 0.5 + 44), "Toca para seguir", HORIZONTAL_ALIGNMENT_CENTER, w, 28, Color("#f4eefc"))
	# Barra de avance de la canción (arriba)
	var total: float = maxf(1.0, motor.fin - motor.ini)
	var avance := clampf((ahora - motor.ini) / total, 0.0, 1.0)
	draw_rect(Rect2(0, 0, w, 6), Color(1, 1, 1, 0.12))
	draw_rect(Rect2(0, 0, w * avance, 6), Color("#ffd23a"))
	# Vida de cada bando
	var mitad := w * 0.5 - 8.0
	draw_rect(Rect2(4, 12, mitad, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(4, 12, mitad * motor.vida_fraccion(0), 12), Color("#3ae889"))
	draw_rect(Rect2(w * 0.5 + 4, 12, mitad, 12), Color(0, 0, 0, 0.6))
	var fe: float = motor.vida_fraccion(1)
	draw_rect(Rect2(w - 4 - mitad * fe, 12, mitad * fe, 12), Color("#ff4a4a"))
	if motor.bot > 0.0:
		draw_string(fuente, Vector2(0, 50), "AUTO", HORIZONTAL_ALIGNMENT_CENTER, w, 24, Color("#5ef2ff"))
	draw_rect(Rect2(0, 0, w, h), Color("#ffd23a", 0.7), false, 3.0)
