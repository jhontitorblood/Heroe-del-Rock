extends Node
## Prueba del duelo estilo Guitar Hero: lector de canciones, motor (juicio, combos, rival,
## notas largas, final) y, con DUELO_BALANCE=1, simulación de balance con los combates reales.
## Uso: godot --headless --path . res://tests/prueba_duelo.tscn
##      DUELO_BALANCE=1 DUELO_SOLO=c godot --headless --path . res://tests/prueba_duelo.tscn

const Batalla = preload("res://scripts/core/batalla.gd")
const Motor = preload("res://scripts/duelo/duelo_motor.gd")
const DueloChart = preload("res://scripts/duelo/duelo_chart.gd")
const Biblioteca = preload("res://scripts/duelo/duelo_biblioteca.gd")
const Ajustes = preload("res://scripts/duelo/duelo_ajustes.gd")
const Progreso = preload("res://scripts/duelo/duelo_progreso.gd")

var main: Control

var fallos := 0


func _ok(nombre: String, cond: bool, extra := "") -> void:
	if cond:
		print("OK    ", nombre)
	else:
		fallos += 1
		print("FALLO ", nombre, "  ", extra)


func _ready() -> void:
	seed(7)
	_prueba_lector()
	_prueba_progreso()
	await _prueba_biblioteca()
	_prueba_motor()
	_prueba_modo_auto()
	if OS.get_environment("DUELO_BALANCE") != "":
		_balance()
	else:
		await _prueba_pantalla()
	print("Fallos: %d" % fallos)
	print("FIN DE LA PRUEBA DEL DUELO")
	get_tree().quit()


# ---------------------------------------------------------------------

func _batalla_c1() -> Batalla:
	var n := Datos.nodo("cotoca", "c1")
	var bt := Batalla.new()
	bt.agregar({"uid": "prota", "base_id": "protagonista_m", "nivel": 1}, 0)
	var j := 0
	for e in n["enemigos"]:
		bt.agregar({"uid": "e%d" % j, "base_id": e, "nivel": n["nivel"], "fuerza": n.get("fuerza", 1.0), "fuerza_hp": n.get("fuerza_hp", 1.0)}, 1)
		j += 1
	return bt


func _prueba_lector() -> void:
	var base := "res://tests/fixtures_duelo/"
	var a := DueloChart.cargar(base + "chart_a", "guitarra", "experto")
	_ok("lector: chart experto", a.ok and a.notas.size() == 17, str(a.get("error", "")))
	_ok("lector: delay del song.ini", is_equal_approx(a.meta.delay, 0.1))
	_ok("lector: fase de estrella", a.fases_estrella.size() == 1)
	var m := DueloChart.cargar(base + "mid_b", "guitarra", "experto")
	_ok("lector: mid experto", m.ok and m.notas.size() == 11, str(m.get("error", "")))
	var d := Biblioteca.leer_chart(base + "mid_b", "facil")
	_ok("lector: dificultad sin notas usa otra", d.ok and d.dificultad != "facil")

	# Codificaciones: UTF-16 con BOM, UTF-16 BE y UTF-8 con BOM
	var ruta_a := base + "chart_a"
	var texto_a := FileAccess.get_file_as_string(ruta_a.path_join("notes.chart"))
	var bytes16 := PackedByteArray([0xFF, 0xFE])
	bytes16.append_array(texto_a.to_utf16_buffer())
	var u16 := DueloChart.parse_chart(DueloChart.decodificar_texto(bytes16), {}, "guitarra", "experto")
	_ok("lector: UTF-16 con BOM", u16.ok and u16.notas.size() == 17, str(u16.get("error", "")))
	var bytes_be := PackedByteArray([0xFE, 0xFF])
	var le := texto_a.to_utf16_buffer()
	var k := 0
	while k + 1 < le.size():
		bytes_be.append(le[k + 1])
		bytes_be.append(le[k])
		k += 2
	var ube := DueloChart.parse_chart(DueloChart.decodificar_texto(bytes_be), {}, "guitarra", "experto")
	_ok("lector: UTF-16 BE", ube.ok and ube.notas.size() == 17, str(ube.get("error", "")))
	var bom8 := PackedByteArray([0xEF, 0xBB, 0xBF])
	bom8.append_array(texto_a.replace("\n", "\r\n").to_utf8_buffer())
	var u8 := DueloChart.parse_chart(DueloChart.decodificar_texto(bom8), {}, "guitarra", "experto")
	_ok("lector: UTF-8 con BOM y CRLF", u8.ok and u8.notas.size() == 17, str(u8.get("error", "")))

	var cr := DueloChart.parse_chart(DueloChart.texto_chart(texto_a.replace("\n", "\r").to_utf8_buffer()), {}, "guitarra", "experto")
	_ok("lector: saltos de línea CR", cr.ok and cr.notas.size() == 17, str(cr.get("error", "")))
	var ceros := PackedByteArray()
	for x in texto_a.to_utf8_buffer():
		ceros.append(x)
		ceros.append(0)
	var nul := DueloChart.parse_chart(DueloChart.texto_chart(ceros), {}, "guitarra", "experto")
	_ok("lector: UTF-16 sin BOM", nul.ok and nul.notas.size() == 17, str(nul.get("error", "")))
	var basura := DueloChart.parse_chart(DueloChart.texto_chart(PackedByteArray([1, 2, 3, 4, 5, 6])), {}, "guitarra", "experto")
	_ok("lector: archivo que no es chart da error claro", not basura.ok and "secciones" in String(basura.error))

	# Chart sin guitarra: usa otra pista y, si no hay ninguna, explica qué pistas tiene
	var dir := OS.get_cache_dir().path_join("duelo_prueba_instr")
	DirAccess.make_dir_recursive_absolute(dir)
	var sin_guitarra := texto_a.replace("Single]", "GHLGuitar]")
	var f := FileAccess.open(dir.path_join("notes.chart"), FileAccess.WRITE)
	f.store_string(sin_guitarra)
	f = null
	var rb := Biblioteca.leer_chart(dir, "medio")
	_ok("lector: sin guitarra usa otra pista", rb.ok and rb.instrumento != "guitarra", str(rb.get("error", "")))
	var solo_ghl := texto_a.replace("Single]", "GHLGuitar]").replace("DoubleBass]", "GHLBass]").replace("Drums]", "GHLRhythm]")
	f = FileAccess.open(dir.path_join("notes.chart"), FileAccess.WRITE)
	f.store_string(solo_ghl)
	f = null
	var rn := Biblioteca.leer_chart(dir, "medio")
	_ok("lector: sin pistas jugables explica cuáles tiene", not rn.ok and "GHLGuitar" in String(rn.error), str(rn.get("error", "")))


func _prueba_biblioteca() -> void:
	var raiz := "res://tests/fixtures_duelo"
	var lista: Array = await Biblioteca.escanear(raiz)
	_ok("biblioteca: encuentra las 3 carpetas", lista.size() == 3, str(lista.size()))
	var e: Dictionary = Biblioteca.entrada(raiz.path_join("chart_a"))
	_ok("biblioteca: lee song.ini", e["nombre"] == "Prueba A (ini)", str(e))
	_ok("biblioteca: sin audio no es jugable", not e["jugable"])
	var tmp := OS.get_cache_dir().path_join("duelo_prueba_audio")
	DirAccess.make_dir_recursive_absolute(tmp)
	for viejo in DirAccess.get_files_at(tmp):
		DirAccess.remove_absolute(tmp.path_join(viejo))
	for f in ["song.ogg", "guitar.ogg", "preview.ogg", "crowd.ogg", "notes.chart"]:
		var fa := FileAccess.open(tmp.path_join(f), FileAccess.WRITE)
		fa.store_string("x")
	var au := Biblioteca.audio_de(tmp)
	_ok("biblioteca: mezcla song y guitar, ignora preview y crowd", au["jugable"] and au["pistas"].size() == 2, str(au))
	var fo := FileAccess.open(tmp.path_join("bass.opus"), FileAccess.WRITE)
	fo.store_string("x")
	fo = null
	au = Biblioteca.audio_de(tmp)
	_ok("biblioteca: .opus sin alternativa no es jugable", not au["jugable"] and String(au["motivo"]).contains("opus"), str(au))


func _notas_prueba() -> Array:
	return [
		{"t": 1.0, "carril": 0, "dur": 0.0},
		{"t": 2.0, "carril": 1, "dur": 0.0},
		{"t": 3.0, "carril": 0, "dur": 0.0},
		{"t": 3.0, "carril": 1, "dur": 0.0},
		{"t": 4.0, "carril": 2, "dur": 0.0, "abierta": true},
		{"t": 5.0, "carril": 2, "dur": 1.0},
		{"t": 5.01, "carril": 3, "dur": 0.0},  # demasiado junta: se omite
	]


func _tipos(ev: Array, t: String) -> int:
	var n := 0
	for e in ev:
		if e["t"] == t:
			n += 1
	return n


func _prueba_motor() -> void:
	var bt := _batalla_c1()
	var m := Motor.new(bt, Datos.reglas["duelo"])
	m.preparar(_notas_prueba(), 0.0, 10.0, 0.0, 1)
	_ok("motor: agrupa acordes y quita notas imposibles", m.gemas.size() == 5, str(m.gemas.size()))
	_ok("motor: calibra el daño", m.poder_jugador > 0.0 and m.poder_rival > 0.0)
	var hp0 := 0
	for e in bt.lado(1):
		hp0 += e.hp
	var ev := m.tocar(0, 1.03)
	_ok("motor: acierto perfecto", _tipos(ev, "juicio") == 1 and m.aciertos[0] == 1)
	var hp1 := 0
	for e in bt.lado(1):
		hp1 += e.hp
	_ok("motor: el acierto daña al rival", hp1 < hp0, "%d -> %d" % [hp0, hp1])
	_ok("motor: combo 1", m.combo == 1)
	ev = m.tocar(4, 2.0)
	_ok("motor: carril equivocado es toque vacío", _tipos(ev, "vacio") == 1 and m.combo == 0)
	ev = m.actualizar(2.2)
	_ok("motor: nota sin tocar se pierde", _tipos(ev, "falla") == 1 and m.fallos == 1)
	ev = m.tocar(1, 3.0)
	_ok("motor: acorde con un solo carril", _tipos(ev, "juicio") == 1)
	ev = m.tocar(3, 4.09)
	_ok("motor: nota abierta con cualquier carril", _tipos(ev, "juicio") == 1 and m.gemas[3]["juicio"] == Motor.J_BIEN, str(m.gemas[3]))
	ev = m.tocar(0, 4.5)
	_ok("motor: toque lejos de toda nota no acierta", _tipos(ev, "vacio") == 1)
	ev = m.tocar(2, 5.0)
	_ok("motor: acierta nota larga", _tipos(ev, "juicio") == 1 and m.sostenidas.size() == 1)
	ev = m.actualizar(5.6)
	_ok("motor: nota larga mantenida pega", _tipos(ev, "sostiene") >= 2, str(_tipos(ev, "sostiene")))
	m.soltar(0)
	ev = m.actualizar(6.4)
	_ok("motor: al soltar deja de pegar", _tipos(ev, "sostiene") == 0)
	ev = m.actualizar(10.5)
	_ok("motor: termina al acabar la canción", m.terminado and bt.resultado() != "", m.ganador)

	# El rival pega a tu equipo
	var bt2 := _batalla_c1()
	var m2 := Motor.new(bt2, Datos.reglas["duelo"])
	var notas := []
	for i in 40:
		notas.append({"t": 1.0 + i * 0.5, "carril": i % 5, "dur": 0.0})
	m2.preparar(notas, 0.0, 30.0, 1.0, 3)
	var hp_a0 := float(bt2.lado(0)[0].hp)
	var t := 0.0
	while t < 31.0 and not m2.terminado:
		m2.actualizar(t)
		t += 0.05
	_ok("motor: el rival golpea a tu equipo", float(bt2.lado(0, false)[0].hp) < hp_a0 or bt2.resultado() == "derrota")
	_ok("motor: sin tocar nada pierdes o empatas por vida", m2.terminado and m2.ganador != "")

	# Fin por tiempo: gana quien tiene más vida (empate = jugador)
	var bt3 := _batalla_c1()
	var m3 := Motor.new(bt3, Datos.reglas["duelo"])
	m3.preparar(_notas_prueba(), 0.0, 10.0, 0.0, 1)
	bt3.lado(0)[0].hp = int(bt3.lado(0)[0].hp_max * 0.4)
	var ev3 := []
	m3.cerrar_por_tiempo(ev3)
	_ok("motor: por tiempo gana quien tiene más vida", m3.ganador == "rival" and bt3.resultado() == "derrota")


func _prueba_modo_auto() -> void:
	var bt := _batalla_c1()
	var m := Motor.new(bt, Datos.reglas["duelo"])
	var notas := []
	for i in 120:
		notas.append({"t": 1.0 + i * 0.45, "carril": i % 5, "dur": 0.0 if i % 7 else 0.8})
	m.preparar(notas, 0.0, 56.0, 0.55, 5)
	m.bot = 0.9
	var t := -1.0
	while t < 58.0 and not m.terminado:
		m.actualizar(t)
		t += 0.05
	_ok("auto: el bot gana contra Cotoca 1", m.terminado and m.ganador == "jugador", m.ganador)


# ---------------------------------------------------------------------
# Balance con los combates reales (opcional)
# ---------------------------------------------------------------------

func _balance() -> void:
	var casos := [
		["c1", 1, []], ["c3", 3, [["e_umbra", 2]]], ["c5", 5, [["s_ivy", 4]]], ["c7", 7, [["e_darklordbeer", 6]]],
		["c8", 7, [["l_olivier", 7], ["s_ivy", 6]]], ["cs", 6, [["s_ivy", 5]]],
		["w1", 9, [["l_olivier", 8], ["s_ivy", 8]]], ["w8", 14, [["l_kairon", 14], ["l_olivier", 14]]], ["ws", 14, [["l_kairon", 13], ["l_olivier", 13]]],
		["m5", 21, [["l_kairon", 20], ["s_ambar", 20]]], ["ms", 22, [["l_dante", 21], ["l_olivier", 21]]],
		["p6", 31, [["l_dante", 30], ["e_tulio", 30]]], ["ps", 33, [["l_juanma", 32], ["s_campanario", 32]]],
	]
	var solo := OS.get_environment("DUELO_SOLO")
	var precisiones := [0.5, 0.65, 0.8, 0.95]
	var N := 40
	var cfg: Dictionary = Datos.reglas["duelo"]
	for c in casos:
		if solo != "" and not String(c[0]).begins_with(solo):
			continue
		var zid: String = {"w": "warnes", "m": "montero", "p": "portachuelo"}.get(String(c[0]).left(1), "cotoca")
		var n := Datos.nodo(zid, c[0])
		var linea := "%-3s %-26s " % [c[0], n["nombre"]]
		for acc in precisiones:
			var gan := 0
			var resto := 0.0
			for i in N:
				var bt := Batalla.new()
				bt.agregar({"uid": "prota", "base_id": "protagonista_m", "nivel": c[1], "bonus": {"hp": 8, "atk": 0.6, "def": 0.3, "maestria": 2}}, 0)
				var k := 0
				for s in c[2]:
					bt.agregar({"uid": "a%d" % k, "base_id": s[0], "nivel": s[1]}, 0)
					k += 1
				var j := 0
				for e in n["enemigos"]:
					bt.agregar({"uid": "e%d" % j, "base_id": e, "nivel": n["nivel"], "fuerza": n.get("fuerza", 1.0), "fuerza_hp": n.get("fuerza_hp", 1.0)}, 1)
					j += 1
				bt.preparar_bonus_banda()
				var fases := 2 if n.has("segunda_fase") else 1
				var ok := true
				for fase in fases:
					if fase == 1:
						bt.segunda_fase(n["segunda_fase"], int(n["nivel"]))
						bt.reiniciar()
					var m := Motor.new(bt, cfg)
					var notas := []
					for q in 150:
						notas.append({"t": 1.0 + q * 0.38, "carril": q % 5, "dur": 0.0 if q % 9 else 0.6})
					var tipo := String(n.get("tipo", "normal"))
					var pr: float = float(cfg["precision_rival"].get(tipo if tipo in ["sublider", "lider", "jefe"] else ("lider" if tipo == "secreto" else "normal"), 0.55))
					if fase == 1:
						pr += float(cfg["precision_rival"]["fase2_extra"])
					m.preparar(notas, 0.0, 58.0, pr)
					m.bot = acc
					var t := -1.0
					while t < 60.0 and not m.terminado:
						m.actualizar(t)
						# Definitivas: el jugador las usa en cuanto están listas
						for u in bt.lado(0):
							if m.definitiva_lista(u):
								m.usar_definitiva(u.uid)
						if m.banda_lista():
							m.usar_banda()
						t += 0.05
					if m.ganador != "jugador":
						ok = false
						break
				if ok:
					gan += 1
					var tt := 0.0
					for a in bt.lado(0, false):
						tt += float(a.hp) / a.hp_max
					resto += tt / bt.lado(0, false).size()
			linea += "| acierta %2d%%: gana %3d%% (vida %3.0f%%) " % [int(acc * 100), gan * 100 / N, 100.0 * resto / maxf(1.0, gan)]
		print(linea)


func _prueba_progreso() -> void:
	Progreso.reiniciar(true)
	Ajustes.reiniciar(true)
	var c := Biblioteca.entrada("res://tests/fixtures_duelo/chart_a")  # trae Medio y Experto
	var esc := Progreso.escalera(c)
	_ok("progreso: detecta las dificultades del chart", esc == ["medio", "experto"], str(esc))
	_ok("progreso: empieza solo en la más fácil", Progreso.desbloqueadas(c) == ["medio"], str(Progreso.desbloqueadas(c)))
	_ok("progreso: pedir una bloqueada da la más alta desbloqueada", Progreso.efectiva(c, "experto") == "medio" and Progreso.efectiva(c, "facil") == "medio")
	_ok("progreso: dice cuál sigue bloqueada", Progreso.siguiente_bloqueada(c) == "experto")
	_ok("progreso: el texto de estado", "Medio: disponible" in Progreso.estado_texto(c) and "Experto: bloqueada" in Progreso.estado_texto(c), Progreso.estado_texto(c))
	_ok("progreso: ganar Medio desbloquea Experto", Progreso.registrar_victoria(c, "medio") == "experto")
	_ok("progreso: Experto ya está libre", Progreso.desbloqueadas(c) == ["medio", "experto"] and Progreso.efectiva(c, "experto") == "experto")
	_ok("progreso: repetir una victoria no desbloquea de nuevo", Progreso.registrar_victoria(c, "medio") == "" and Progreso.registrar_victoria(c, "experto") == "")
	_ok("progreso: resumen para la lista", Progreso.resumen(c) == "ganó Medio, Experto", Progreso.resumen(c))
	Progreso.reiniciar()  # vuelve a leer del disco
	_ok("progreso: se guarda en el teléfono", Progreso.ganadas(c) == ["medio", "experto"], str(Progreso.ganadas(c)))
	# La clave no depende de la carpeta
	var movida := c.duplicate()
	movida["ruta"] = "/otra/carpeta"
	_ok("progreso: sigue siendo la misma canción si cambia de carpeta", Progreso.ganadas(movida) == ["medio", "experto"])
	# Sin bloqueo
	Progreso.reiniciar(true)
	Ajustes.poner("bloqueo", false)
	_ok("progreso: sin bloqueo todo está disponible", Progreso.desbloqueadas(c) == ["medio", "experto"] and Progreso.efectiva(c, "experto") == "experto" and Progreso.estado_texto(c) == "")
	Ajustes.poner("bloqueo", true)
	# Un chart con una sola dificultad
	var m := Biblioteca.entrada("res://tests/fixtures_duelo/mid_c")
	var esc_m := Progreso.escalera(m)
	_ok("progreso: canción con pocas dificultades", not esc_m.is_empty() and Progreso.desbloqueadas(m).size() == 1, str(esc_m))
	# Un chart que no sirve no se guarda como si tuviera dificultades
	var rota := c.duplicate()
	rota["nombre"] = "Rota"
	rota["ruta"] = "/no/existe"
	_ok("progreso: chart ilegible no da dificultades", Progreso.escalera(rota).is_empty() and Progreso.efectiva(rota, "medio") == "medio")
	Progreso.reiniciar(true)
	Ajustes.reiniciar(true)


# ---------------------------------------------------------------------
# Pantalla de combate en modo duelo
# ---------------------------------------------------------------------

func _esperar(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


## Crea una canción de prueba (solo chart, sin audio): 150 notas cada 0.25 s a 120 BPM.
func _crear_cancion_prueba() -> String:
	var dir := OS.get_cache_dir().path_join("duelo_prueba_cancion")
	DirAccess.make_dir_recursive_absolute(dir)
	var txt := "[Song]\n{\n  Resolution = 192\n}\n[SyncTrack]\n{\n  0 = TS 4\n  0 = B 120000\n}\n"
	# Fácil: una nota cada 0,5 s · Medio: cada 0,25 s · Difícil y Experto: con acordes
	for pista in [["EasySingle", 2, 0], ["MediumSingle", 1, 0], ["HardSingle", 1, 17], ["ExpertSingle", 1, 13]]:
		txt += "[%s]\n{\n" % pista[0]
		for i in range(0, 150, int(pista[1])):
			var tick := 768 + i * 96
			txt += "  %d = N %d %d\n" % [tick, i % 5, 0 if i % 11 else 192]
			if int(pista[2]) > 0 and i % int(pista[2]) == 0:
				txt += "  %d = N %d 0\n" % [tick, (i + 2) % 5]
		txt += "}\n"
	var f := FileAccess.open(dir.path_join("notes.chart"), FileAccess.WRITE)
	f.store_string(txt)
	f = FileAccess.open(dir.path_join("song.ini"), FileAccess.WRITE)
	f.store_string("[song]\nname = Prueba de duelo\nartist = Héroe del Rock\n")
	f = null
	return dir


func _pulsar(n: Node, textos: Array) -> bool:
	for bt in n.find_children("*", "Button", true, false):
		if bt.is_visible_in_tree() and not bt.disabled and bt.text in textos:
			bt.pressed.emit()
			return true
	return false


func _cerrar_avisos() -> void:
	for i in 14:
		if main.nombre_actual != "combate":
			break
		_pulsar(main.actual, ["Aceptar", "Continuar >", "¡DESPERTAR!", "Continuar"])
		await _esperar(3)


func _prueba_pantalla() -> void:
	DirAccess.remove_absolute("user://partida.json")
	Ajustes.reiniciar(true)
	Progreso.reiniciar(true)
	Ajustes.poner("modo", "duelo")
	Datos.reglas["duelo"]["segmento_seg"] = 20
	var real := OS.get_environment("DUELO_CANCION")  # carpeta de una canción real (opcional)
	var ficha := Biblioteca.entrada(real if real != "" else _crear_cancion_prueba())
	if real == "":
		ficha["jugable"] = true
		ficha["pistas"] = []
	Biblioteca.establecer([ficha])
	_ok("pantalla: la canción de prueba se lee", Biblioteca.leer_chart(ficha["ruta"], "experto").get("ok", false))
	Engine.time_scale = 5.0
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _esperar(5)
	Estado.nueva_partida("f", "Prueba")

	# 1) Duelo jugado "a mano" (toques en la pista)
	Estado.ir("combate", {"zona": "cotoca", "nodo": "c1"})
	await _esperar(3)
	var c = main.actual
	_ok("pantalla: el combate es un duelo", c.duelo_activo)
	var t := 0
	while c.panel_capa == null and t < 600:
		await _esperar(1)
		t += 1
	_ok("pantalla: aparece el panel previo", c.panel_capa != null and (real != "" or c.cancion.get("nombre", "") == "Prueba de duelo"))
	# Con una sola dificultad desbloqueada, el botón Dificultad explica cómo desbloquear la siguiente
	_pulsar(c.panel_capa, ["Dificultad"])
	await _esperar(2)
	var bloqueada_avisada := false
	for l in c.find_children("*", "Label", true, false):
		if l.text == "Dificultad bloqueada":
			bloqueada_avisada = true
	_ok("panel: con la dificultad bloqueada se explica cómo desbloquearla", bloqueada_avisada)
	_pulsar(c, ["Aceptar"])
	await _esperar(2)
	_ok("pantalla: el panel tiene ¡A tocar!", _pulsar(c.panel_capa, ["¡A tocar!"]))
	t = 0
	while (c.pista == null or c.motor == null) and t < 600:
		await _esperar(1)
		t += 1
	_ok("pantalla: aparece la pista", c.pista != null and c.motor != null and c.motor.gemas.size() > 20)
	var ult_probada := false
	var guardia := 0
	while not c.terminado and guardia < 40000:
		await _esperar(1)
		guardia += 1
		if c.pista != null and is_instance_valid(c.pista) and c.motor != null and not c.motor.terminado:
			var tj: float = c.pista.tiempo()
			for g in c.motor.gemas:
				if g["est"] == 0 and tj >= float(g["t"]) - 0.02:
					var carril := 0
					for k in 5:
						if (int(g["mask"]) & (1 << k)) != 0:
							carril = k
							break
					c.pista.tocar_carril(carril)
					break
			# A mitad del duelo se usa una definitiva
			if not ult_probada and c.motor.mejor_combo >= 10:
				ult_probada = true
				var prota = c.b.lado(0)[0]
				prota.medidor = 100.0
				await _esperar(25)
				var btn_def = c.botones_def.get(prota.uid)
				_ok("pantalla: botón de definitiva", btn_def != null and is_instance_valid(btn_def))
				if btn_def != null and is_instance_valid(btn_def) and prota.definitiva != "":
					_ok("pantalla: definitiva disponible con el medidor lleno", not btn_def.disabled)
					btn_def.pressed.emit()
					_ok("pantalla: usar la definitiva gasta el medidor", prota.medidor < 100.0)
	_ok("pantalla: el duelo a mano termina en victoria", c.b.resultado() == "victoria", c.b.resultado())
	_ok("pantalla: hubo combo y aciertos", c.motor.mejor_combo >= 10 and c.motor.aciertos[0] >= 10,
		"gemas %d aciertos %s fallos %d vacios %d combo %d" % [c.motor.gemas.size(), str(c.motor.aciertos), c.motor.fallos, c.motor.toques_vacios, c.motor.mejor_combo])
	_ok("progreso: el primer duelo es en la dificultad más fácil", String(c.chart_duelo.get("dificultad", "")) == "facil", String(c.chart_duelo.get("dificultad", "")))
	_ok("progreso: ganar tocando desbloquea la siguiente", Progreso.ganadas(ficha) == ["facil"] and Progreso.desbloqueadas(ficha) == ["facil", "medio"], str(Progreso.ganadas(ficha)) + " " + str(Progreso.desbloqueadas(ficha)))
	_ok("progreso: se avisa del desbloqueo", c.desbloqueos.size() == 1 and "Medio" in String(c.desbloqueos[0]), str(c.desbloqueos))
	await _esperar(3)
	await _cerrar_avisos()

	# 2) Jefe con segunda fase, en Auto (el bot acierta todo): dos duelos seguidos
	Datos.reglas["duelo"]["precision_auto"] = 1.0
	Estado.d["nodos"] = {}
	Estado.ir("combate", {"zona": "cotoca", "nodo": "c8"})
	await _esperar(3)
	c = main.actual
	c._alternar_auto()
	guardia = 0
	while not c.terminado and guardia < 60000:
		await _esperar(1)
		guardia += 1
	_ok("jefe: terminó el combate en duelo", c.terminado and c.duelo_activo)
	_ok("jefe: jugó la segunda fase", c.fase2_hecha)
	_ok("jefe: ganó el duelo automático", c.b.resultado() == "victoria", c.b.resultado())
	_ok("progreso: con Auto no se desbloquea nada", Progreso.ganadas(ficha) == ["facil"] and c.desbloqueos.is_empty(), str(Progreso.ganadas(ficha)))
	_ok("progreso: la dificultad preferida se usa al estar desbloqueada", String(c.chart_duelo.get("dificultad", "")) == "medio", String(c.chart_duelo.get("dificultad", "")))
	await _esperar(3)
	await _cerrar_avisos()

	# 2a) Panel previo: el botón Dificultad recorre solo las desbloqueadas
	Estado.d["nodos"] = {}
	Estado.ir("combate", {"zona": "cotoca", "nodo": "c1"})
	await _esperar(3)
	c = main.actual
	t = 0
	while c.panel_capa == null and t < 600:
		await _esperar(1)
		t += 1
	_ok("panel: empieza en la preferida, ya desbloqueada", String(c.chart_duelo.get("dificultad", "")) == "medio", String(c.chart_duelo.get("dificultad", "")))
	_pulsar(c.panel_capa, ["Dificultad"])
	await _esperar(3)
	_ok("panel: Dificultad pasa a la siguiente desbloqueada", String(c.chart_duelo.get("dificultad", "")) == "facil" and Ajustes.obtener("dificultad") == "facil", String(c.chart_duelo.get("dificultad", "")))
	Ajustes.poner("dificultad", "medio")
	_pulsar(c.panel_capa, ["Combate clásico (sin música)"])
	await _esperar(5)
	c._alternar_auto()
	guardia = 0
	while not c.terminado and guardia < 60000:
		await _esperar(1)
		guardia += 1
	await _esperar(3)
	await _cerrar_avisos()

	# 2b) Canción con problemas: se prueba, se avisa el motivo y se pasa al clásico
	_ok("probar: canción buena pasa", Biblioteca.probar(ficha, "medio")["ok"], str(Biblioteca.probar(ficha, "medio")))
	var sin_chart := ficha.duplicate()
	sin_chart["ruta"] = "/no/existe/cancion"
	sin_chart["nombre"] = "Rota"
	_ok("probar: chart que falta se reporta", not Biblioteca.probar(sin_chart, "medio")["ok"])
	var sin_audio := ficha.duplicate()
	sin_audio["pistas"] = ["/no/existe/song.ogg"]
	var pr_audio: Dictionary = Biblioteca.probar(sin_audio, "medio")
	_ok("probar: audio que falta se reporta", not pr_audio["ok"] and "song.ogg" in String(pr_audio["texto"]), str(pr_audio))
	Biblioteca.establecer([sin_chart])
	Estado.d["nodos"] = {}
	Estado.ir("combate", {"zona": "cotoca", "nodo": "c1"})
	await _esperar(12)
	c = main.actual
	_ok("rota: cae al combate clásico", not c.duelo_activo)
	var avisado := false
	for l in c.find_children("*", "Label", true, false):
		if "será clásico" in l.text:
			avisado = true
	_ok("rota: avisa que el combate será clásico", avisado)
	_pulsar(c, ["Aceptar"])
	await _esperar(5)
	c._alternar_auto()
	guardia = 0
	while not c.terminado and guardia < 60000:
		await _esperar(1)
		guardia += 1
	_ok("rota: el combate clásico se puede terminar", c.terminado)
	await _esperar(3)
	await _cerrar_avisos()

	# 2c) Pantalla de canciones: aparece la canción y al tocarla se prueba
	Biblioteca.establecer([ficha])
	Estado.ir("canciones")
	await _esperar(8)
	var pc = main.actual
	var tocada := false
	for bt in pc.find_children("*", "Button", true, false):
		if String(ficha["nombre"]) in bt.text:
			bt.pressed.emit()
			tocada = true
			break
	_ok("canciones: la canción aparece en la lista", tocada)
	await _esperar(3)
	var lista_ok := false
	for l in pc.find_children("*", "Label", true, false):
		if l.text == "Canción lista":
			lista_ok = true
	_ok("canciones: al tocarla se prueba y queda elegida", lista_ok and Ajustes.obtener("cancion") == ficha["ruta"])
	_pulsar(pc, ["Aceptar"])
	Ajustes.poner("cancion", "")
	await _esperar(3)

	# 3) Sin canciones, el combate es el de siempre
	Biblioteca.establecer([])
	Estado.ir("combate", {"zona": "cotoca", "nodo": "c1"})
	await _esperar(3)
	c = main.actual
	_ok("clásico: sin canciones no hay duelo", not c.duelo_activo)
	c._alternar_auto()
	guardia = 0
	while not c.terminado and guardia < 60000:
		await _esperar(1)
		guardia += 1
	_ok("clásico: el combate por turnos sigue funcionando", c.terminado)
	Engine.time_scale = 1.0
	Ajustes.reiniciar(true)
