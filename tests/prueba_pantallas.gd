extends Node
## Prueba de humo: recorre todas las pantallas y juega combates en automático.
## Uso: godot --headless --path . res://tests/prueba_pantallas.tscn

const Batalla = preload("res://scripts/core/batalla.gd")

var main: Control


func _ready() -> void:
	DirAccess.remove_absolute("user://partida.json")
	Engine.time_scale = 20.0
	seed(20261126)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _esperar(5)
	_ok("intro (video)", main.nombre_actual == "intro")
	_ok("intro horizontal", not main.vertical_actual)
	# Doble toque: uno solo (más el clic simulado que Android envía con cada toque) no salta
	var intro = main.actual
	intro._gui_input(_toque())
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.pressed = true
	clic.device = InputEvent.DEVICE_ID_EMULATION
	intro._gui_input(clic)
	await _esperar(3)
	_ok("un toque no salta el video", main.nombre_actual == "intro")
	await get_tree().create_timer(0.6 * Engine.time_scale).timeout
	intro._gui_input(_toque())
	await _esperar(3)
	_ok("toques separados no saltan el video", main.nombre_actual == "intro")
	intro._gui_input(_toque())
	await _esperar(5)
	_ok("dos toques saltan el video", main.nombre_actual == "titulo")
	_ok("titulo", main.nombre_actual == "titulo")
	Estado.ir("creacion")
	await _esperar(5)
	_ok("animacion de rock", Datos.animacion("protagonista_m_rock").size() >= 1 and Datos.animacion("protagonista_f_rock").size() >= 1)
	Estado.nueva_partida("f", "Prueba")
	var verticales := []  # todas las pantallas van en horizontal
	for p in ["centro", "campana", "mapa", "escuadron", "equipo", "archivo", "tareas", "ensayo"]:
		Estado.ir(p, {"zona": "cotoca"})
		await _esperar(4)
		_ok(p, main.nombre_actual == p)
		_ok(p + (" vertical" if p in verticales else " horizontal"), main.vertical_actual == (p in verticales))
	# Foto del protagonista: se copia y recorta en cuadrado
	_ok("foto guardada", Estado.guardar_foto("res://icon.png") == "" or Estado.guardar_foto(ProjectSettings.globalize_path("res://icon.png")) == "")
	Estado.quitar_foto()
	Estado.ir("mapa", {"zona": "cotoca"})
	await _esperar(4)
	# Tareas reales: cadena completa
	for t in ["t_flexiones", "t_caminar", "t_instrumento", "t_ordenar", "t_trabajo"]:
		print("  tarea: ", Estado.registrar_tarea(t))
	_ok("pua por cadena completa", int(Estado.d["pua"]) == 1)
	print("  ensayo real: ", Estado.ensayo("real"))
	_ok("en sintonía", bool(Estado.d["en_sintonia"]))
	# Combates en automático por toda Cotoca
	Estado.d["energia"] = 200
	Estado.d["nivel"] = 1
	for nodo in ["c1", "c2", "c3", "c4", "c5", "c6", "c7"]:
		for intento in 3:
			await _combate_auto(nodo)
			Estado.d["desafinado_hasta"] = 0
			Estado.curar_equipo(1.0)
			if Estado.nodo_vencido(nodo):
				break
			# Si la IA pierde, sube un nivel (como haría el jugador entrenando) y reintenta
			Estado.d["nivel"] = int(Estado.d["nivel"]) + 1
		print("  ", nodo, " vencido=", Estado.nodo_vencido(nodo), " nivel=", Estado.d["nivel"], " seguidores=", Estado.d["seguidores"].size(), " equipo=", Estado.d["equipo"], " tam=", Estado.d["tam_equipo"])
		Estado.d["desafinado_hasta"] = 0
		Estado.curar_equipo(1.0)
		Estado.d["nodos"][nodo]["reaparece"] = 0
	# Requisito del jefe: 5 ejercicios acumulados
	var n8 := Datos.nodo("cotoca", "c8")
	print("  bloqueo jefe: ", Estado.bloqueo_nodo(n8))
	for i in 5:
		Estado.registrar_ejercicio_extra()
	Estado.d["nivel"] = max(6, int(Estado.d["nivel"]))
	_ok("jefe desbloqueado", Estado.bloqueo_nodo(n8) == "")
	for intento in 3:
		await _combate_auto("c8")
		Estado.d["desafinado_hasta"] = 0
		Estado.curar_equipo(1.0)
		if Estado.nodo_vencido("c8"):
			break
		Estado.d["nivel"] = int(Estado.d["nivel"]) + 1
	_ok("jefe vencido", Estado.nodo_vencido("c8"))
	# Derrota y desafinados
	Estado.aplicar_derrota()
	_ok("desafinado", Estado.esta_desafinado())
	var antes := Estado.segundos_desafinado()
	Estado.registrar_ejercicio_extra()
	_ok("ejercicio resta 1 min", antes - Estado.segundos_desafinado() >= 59)
	Estado.ir("centro")
	await _esperar(4)
	Estado.ir("archivo")
	await _esperar(4)
	# Un personaje ya despertado no se vuelve a ofrecer para despertar
	var seg_previos: Array = Estado.d["seguidores"].duplicate(true)
	Estado.d["seguidores"] = []
	var ok_antes := Estado.despertables_disponibles(["e_lokillo", "e_umbra"]).size() == 2
	Estado.agregar_seguidor("e_lokillo", 2)
	var quedan := Estado.despertables_disponibles(["e_lokillo", "e_umbra"])
	_ok("ya despertado no se vuelve a despertar", ok_antes and quedan == ["e_umbra"] and Estado.despertables_disponibles("e_lokillo").is_empty())
	Estado.d["seguidores"] = seg_previos
	# Sonidos: cada personaje tiene sonido de ataque, y existe el golpe al recibir
	var sin_sonido := []
	for id in Datos.personajes:
		if Datos.sonido_ataque(id) == null:
			sin_sonido.append(id)
	_ok("sonido de ataque para todos los personajes " + str(sin_sonido), sin_sonido.is_empty())
	_ok("sonidos de golpe", Datos.sonido("golpe") != null and Datos.sonido("golpe_fuerte") != null)
	# Música de menús: suena en el menú principal y se apaga en campaña
	_ok("musica de menu cargada", Sonido.reproductor.stream != null)
	Estado.ir("centro")
	await _esperar(4)
	_ok("musica suena en el menu", Sonido.sonando())
	Estado.ir("campana")
	await get_tree().create_timer(1.2).timeout
	_ok("musica sigue en campaña", Sonido.sonando())
	Estado.ir("combate", {"zona": "cotoca", "nodo": "c1"})
	# El desvanecido dura 0,8 s; se espera hasta 3 s por si la carga del combate es lenta
	for k in 30:
		await get_tree().create_timer(0.1).timeout
		if not Sonido.sonando():
			break
	_ok("musica se apaga en combate", not Sonido.sonando())
	_ok("musica de batalla en Cotoca desde el segundo 10", Sonido.sonando_batalla() and Sonido.reproductor_batalla.get_playback_position() >= 10.0)
	Estado.ir("mapa", {"zona": "cotoca"})
	await get_tree().create_timer(1.2).timeout
	_ok("musica vuelve al salir del combate", Sonido.sonando() and not Sonido.sonando_batalla())
	Estado.ir("combate", {"zona": "cotoca", "nodo": "cs"})
	await get_tree().create_timer(0.5).timeout
	_ok("el secreto no tiene musica de batalla", not Sonido.sonando_batalla())
	Estado.ir("mapa", {"zona": "cotoca"})
	await get_tree().create_timer(0.3).timeout
	_ok("secreto pide sublider de Warnes", Estado.bloqueo_nodo(Datos.nodo("cotoca", "cs")).contains("sublíder de Warnes"))
	Estado.estado_nodo("w4")["vencido"] = true
	var ambar_no_basta: bool = Estado.bloqueo_nodo(Datos.nodo("cotoca", "cs")).contains("sublíder de Warnes")
	Estado.estado_nodo("w6")["vencido"] = true
	var mandibula_abre: bool = not Estado.bloqueo_nodo(Datos.nodo("cotoca", "cs")).contains("sublíder")
	Estado.estado_nodo("w4")["vencido"] = false
	Estado.estado_nodo("w6")["vencido"] = false
	_ok("solo Mandibula abre el secreto de Cotoca", ambar_no_basta and mandibula_abre)
	var c8_antes: bool = Estado.nodo_vencido("c8")
	Estado.estado_nodo("c8")["vencido"] = false
	var cerrada: bool = not Estado.zona_disponible(Datos.zona("warnes"))
	Estado.estado_nodo("c8")["vencido"] = true
	var abierta: bool = Estado.zona_disponible(Datos.zona("warnes")) and Estado.zona_actual()["id"] == "warnes"
	Estado.estado_nodo("c8")["vencido"] = c8_antes
	_ok("Warnes se abre al vencer a Dario", cerrada and abierta)
	var faltan := []
	for n in Datos.zona("warnes")["nodos"]:
		for e in n["enemigos"]:
			if Datos.personaje(e).is_empty() or Datos.clase_de(e).is_empty():
				faltan.append(e)
	_ok("personajes de Warnes completos", faltan.is_empty())
	var faltan_m := []
	for n in Datos.zona("montero")["nodos"]:
		for e in n["enemigos"]:
			if Datos.personaje(e).is_empty() or Datos.clase_de(e).is_empty():
				faltan_m.append(e)
	_ok("personajes de Montero completos", faltan_m.is_empty())
	var w8_antes: bool = Estado.nodo_vencido("w8")
	Estado.estado_nodo("w8")["vencido"] = false
	var m_cerrada: bool = not Estado.zona_disponible(Datos.zona("montero"))
	Estado.estado_nodo("w8")["vencido"] = true
	var m_abierta: bool = Estado.zona_disponible(Datos.zona("montero"))
	Estado.estado_nodo("w8")["vencido"] = w8_antes
	_ok("Montero se abre al vencer a Eliud", m_cerrada and m_abierta)
	# Los jefes de Warnes y Montero están arriba del mapa, bajo la barra de título: deben responder al primer toque
	var tam_ventana: Vector2i = get_window().size
	get_window().size = Vector2i(1640, 720)  # pantalla del celular (20:9)
	for zn in [["warnes", "w8"], ["montero", "m9"]]:
		Estado.ir("mapa", {"zona": zn[0]})
		await _esperar(4)
		var pm = main.actual
		var mk: Button = pm.botones[zn[1]]
		var hijos_m: int = pm.get_child_count()
		var c_mk: Vector2 = get_viewport().get_final_transform() * mk.get_global_rect().get_center()
		for pr in [true, false]:
			var mb := InputEventMouseButton.new()
			mb.button_index = MOUSE_BUTTON_LEFT
			mb.pressed = pr
			mb.position = c_mk
			mb.global_position = c_mk
			Input.parse_input_event(mb)
			await _esperar(2)
		_ok("el jefe de %s responde al primer toque" % zn[0], pm.get_child_count() > hijos_m)
	get_window().size = tam_ventana
	await _esperar(3)
	# Stand de Eliud: ataca con su banda de Warnes, sin los de tu equipo
	var bs := Batalla.new()
	bs.agregar({"uid": "prota", "base_id": "protagonista_m", "nivel": 14}, 0)
	bs.agregar({"uid": "a0", "base_id": "s_ambar", "nivel": 14}, 0)
	var nuevos_s := bs.segunda_fase(Datos.nodo("warnes", "w8")["segunda_fase"], 16)
	var eliud = nuevos_s[0]
	var stand_ok: bool = not eliud.stand.is_empty() and not "s_ambar" in eliud.stand and "e_garra" in eliud.stand and not "j_eliud" in eliud.stand
	var presto := false
	for k in 12:
		bs.siguiente_turno()
		if bs.actual == eliud and eliud.prestado != "":
			presto = true
			break
	_ok("stand de Eliud usa a su banda y no a tu equipo", stand_ok and presto)
	# Viudita: cada 2 turnos de Sibtick sube su defensa y su vida, y lo agranda
	var bv := Batalla.new()
	bv.agregar({"uid": "prota", "base_id": "protagonista_m", "nivel": 22}, 0)
	var sib = bv.segunda_fase(Datos.nodo("montero", "m9")["segunda_fase"], 25)[0]
	var def0: float = sib.def
	var hp0: int = sib.hp_max
	var turnos_sib := 0
	while turnos_sib < 2:
		bv.siguiente_turno()
		if bv.actual == sib:
			turnos_sib += 1
	_ok("la Viudita potencia a Sibtick", sib.def > def0 and sib.hp_max > hp0 and sib.escala > 1.0)
	# Portachuelo: completo, se abre con Sibtick y Campanario abre el secreto de Montero
	var faltan_p := []
	for n in Datos.zona("portachuelo")["nodos"]:
		for e in n["enemigos"]:
			if Datos.personaje(e).is_empty() or Datos.clase_de(e).is_empty():
				faltan_p.append(e)
	_ok("personajes de Portachuelo completos", faltan_p.is_empty())
	# Yapacaní: sus 31 personajes tienen datos, clase y las cuatro imágenes (la zona aún no se abre)
	var faltan_y := []
	var cuenta_y := 0
	for pid in Datos.personajes:
		var pj: Dictionary = Datos.personaje(pid)
		if pj.get("banda", "") != "Los Cambas Punk":
			continue
		cuenta_y += 1
		var img: String = pj.get("imagen", pid)
		if Datos.clase_de(pid).is_empty() or Datos.sprite(img, false) == null or Datos.sprite(img, true) == null \
				or Datos.sprite_ataque(img, false) == null or Datos.sprite_ataque(img, true) == null:
			faltan_y.append(pid)
	_ok("personajes de Yapacaní completos (%d): %s" % [cuenta_y, str(faltan_y)], cuenta_y == 31 and faltan_y.is_empty())
	# Yapacaní: 12 nodos (7 normales, 2 sublíderes, líder, jefe y secreto) con cada personaje en un solo combate
	var zy: Dictionary = Datos.zona("yapacani")
	var tipos_y := {}
	var vistos_y := {}
	var mal_y := []
	for n in zy["nodos"]:
		tipos_y[n["tipo"]] = int(tipos_y.get(n["tipo"], 0)) + 1
		if Datos.textura("escenarios", n["fondo"]) == null:
			mal_y.append(n["fondo"])
		for e in n["enemigos"]:
			vistos_y[e] = int(vistos_y.get(e, 0)) + 1
			if Datos.personaje(e).get("banda", "") != "Los Cambas Punk":
				mal_y.append(e)
	var una_vez_y: bool = vistos_y.size() == 31
	for e in vistos_y:
		if int(vistos_y[e]) != 1:
			una_vez_y = false
	var forma_y: bool = zy["nodos"].size() == 12 and tipos_y.get("normal", 0) == 7 and tipos_y.get("sublider", 0) == 2 \
			and tipos_y.get("lider", 0) == 1 and tipos_y.get("jefe", 0) == 1 and tipos_y.get("secreto", 0) == 1
	_ok("Yapacaní: 12 nodos con sus 31 personajes, cada uno una vez: %s" % str(mal_y), forma_y and una_vez_y and mal_y.is_empty())
	_ok("el mapa de Yapacaní existe", Datos.textura("mapas", zy["mapa"]) != null)
	# Yapacaní tiene su propia música de batalla y el segundo de inicio cae dentro de la canción
	var mus_y = load("res://assets/musica/%s.ogg" % String(zy.get("musica_batalla", "")))
	_ok("Yapacaní tiene su música de batalla propia", mus_y != null and String(zy.get("musica_batalla", "")) == "musica_batalla_yapacani" and float(zy.get("musica_batalla_inicio", 0)) > 0.0 and mus_y.get_length() > float(zy.get("musica_batalla_inicio", 0)) + 30.0)
	# Se abre al vencer a Raven; su secreto lo abre Matraca; y el secreto de Portachuelo lo abre un sublíder de Yapacaní
	var p11_antes: bool = Estado.nodo_vencido("p11")
	Estado.estado_nodo("p11")["vencido"] = false
	var y_cerrada: bool = not Estado.zona_disponible(zy)
	Estado.estado_nodo("p11")["vencido"] = true
	var y_abierta: bool = Estado.zona_disponible(zy)
	Estado.estado_nodo("p11")["vencido"] = p11_antes
	_ok("Yapacaní se abre al vencer a Raven", y_cerrada and y_abierta and zy["jefe_nodo"] == "y11")
	var y4_antes: bool = Estado.nodo_vencido("y4")
	Estado.estado_nodo("y4")["vencido"] = false
	var sin_sub: bool = not Estado.sublider_vencido("yapacani")
	Estado.estado_nodo("y4")["vencido"] = true
	var con_sub: bool = Estado.sublider_vencido("yapacani")
	Estado.estado_nodo("y4")["vencido"] = y4_antes
	_ok("Tachuela abre el secreto de Portachuelo", sin_sub and con_sub and Datos.nodo("portachuelo", "ps")["requiere"].get("sublider_de", "") == "yapacani")
	_ok("Matraca abre el secreto de Yapacaní", Datos.nodo("yapacani", "ys")["requiere"].get("sublider_nodo", "") == "y8")
	var m9_antes: bool = Estado.nodo_vencido("m9")
	Estado.estado_nodo("m9")["vencido"] = false
	var p_cerrada: bool = not Estado.zona_disponible(Datos.zona("portachuelo"))
	Estado.estado_nodo("m9")["vencido"] = true
	var p_abierta: bool = Estado.zona_disponible(Datos.zona("portachuelo"))
	Estado.estado_nodo("m9")["vencido"] = m9_antes
	_ok("Portachuelo se abre al vencer a Sibtick", p_cerrada and p_abierta)
	_ok("Campanario abre el secreto de Montero", Datos.nodo("montero", "ms")["requiere"].get("sublider_nodo", "") == "p8")
	# Duende: esconde a un compañero (nunca al protagonista) y luego vuelve
	var bd := Batalla.new()
	bd.agregar({"uid": "prota", "base_id": "protagonista_m", "nivel": 33}, 0)
	bd.agregar({"uid": "a0", "base_id": "l_dante", "nivel": 33}, 0)
	bd.agregar({"uid": "a1", "base_id": "e_tulio", "nivel": 33}, 0)
	var raven = bd.segunda_fase(Datos.nodo("portachuelo", "p11")["segunda_fase"], 36)[0]
	raven.hp_max = 999999
	raven.hp = 999999
	var escondio := ""
	var volvio := false
	var prota_nunca := true
	for k in 60:
		for ev in bd.siguiente_turno():
			if ev["t"] == "esconde" and escondio == "":
				escondio = ev["obj"]
			if ev["t"] == "vuelve" and ev["obj"] == escondio:
				volvio = true
		if bd.por_uid("prota").escondido > 0:
			prota_nunca = false
		if escondio != "" and bd.por_uid(escondio).escondido > 0 and bd.por_uid(escondio) in bd.lado(0):
			prota_nunca = false
		if bd.resultado() != "" or volvio:
			break
		if bd.actual != null and bd.actual.vivo():
			var el_d: Dictionary = bd.ia_elegir(bd.actual)
			bd.ejecutar(bd.actual, el_d["id"], el_d["obj"])
	_ok("el Duende esconde a un compañero y vuelve", escondio != "" and escondio != "prota" and volvio and prota_nunca)
	Estado.ir("centro")
	await _esperar(4)
	main.actual._ventana_sonido()
	await _esperar(2)
	_ok("ventana de sonido", true)
	# Energía: +1 cada 5 minutos, también con el juego cerrado
	Estado.d["energia"] = 10
	Estado.d["energia_ts"] = Estado.ahora() - 3 * 300 - 20
	Estado.actualizar_energia()
	_ok("recarga de energia con el tiempo", int(Estado.d["energia"]) == 13 and Estado.segundos_para_energia() > 270 and Estado.segundos_para_energia() <= 280)
	Estado.d["energia"] = int(Datos.reglas["energia"]["maxima"])
	Estado.actualizar_energia()
	_ok("energia llena no cuenta", Estado.segundos_para_energia() == -1 and Estado.texto_recarga() == "llena")
	# Segunda fase de Dario: forma nueva + 2 copias de madera y todos con vida completa
	var B = load("res://scripts/core/batalla.gd")
	var bt = B.new()
	bt.agregar({"uid": "p", "base_id": "protagonista_m", "nivel": 7}, 0)
	bt.agregar({"uid": "a0", "base_id": "s_ivy", "nivel": 6}, 0)
	bt.agregar({"uid": "a1", "base_id": "e_sam", "nivel": 6}, 0)
	bt.agregar({"uid": "e0", "base_id": "j_dario", "nivel": 8}, 1)
	bt.por_uid("e0").hp = 0
	bt.por_uid("a0").hp = 0
	var nuevos: Array = bt.segunda_fase(Datos.nodo("cotoca", "c8")["segunda_fase"], 8)
	bt.reiniciar()
	var ok_fase: bool = nuevos.size() == 3 and nuevos[0].base_id == "j_dario_forjador" and nuevos[1].madera \
		and nuevos[1].base_id == "s_ivy" and nuevos[2].base_id == "e_sam" and bt.lado(1).size() == 3 \
		and bt.lado(0).size() == 3 and bt.por_uid("a0").hp == bt.por_uid("a0").hp_max
	_ok("segunda fase de Dario el Forjador", ok_fase)
	await _prueba_misiones()
	print("FIN DE LA PRUEBA")
	get_tree().quit()


func _mejor_escuadron() -> void:
	# Como haría un jugador: lleva a los seguidores de mayor rareza y nivel
	var orden := ["comun", "raro", "epico", "legendario", "mitico"]
	var lista: Array = Estado.d["seguidores"].duplicate()
	lista.sort_custom(func(a, b):
		var ra := orden.find(Datos.personaje(a["base_id"])["rareza"]) * 100 + int(a["nivel"])
		var rb := orden.find(Datos.personaje(b["base_id"])["rareza"]) * 100 + int(b["nivel"])
		return ra > rb)
	Estado.d["equipo"] = []
	for s in lista:
		if Estado.d["equipo"].size() < int(Estado.d["tam_equipo"]) - 1:
			Estado.d["equipo"].append(s["uid"])


func _combate_auto(nodo: String) -> void:
	_mejor_escuadron()
	Estado.ir("combate", {"zona": "cotoca", "nodo": nodo})
	await _esperar(3)
	var c = main.actual
	c._alternar_auto()
	var t := 0
	while not c.terminado and t < 60000:
		await _esperar(1)
		t += 1
	var res: String = c.b.resultado()
	var ronda: int = c.b.ronda
	await _esperar(3)
	# Cerrar avisos/diálogos y despertar
	for i in 12:
		if main.nombre_actual != "combate":
			break
		_pulsar_todo(main.actual)
		await _esperar(3)
	print("  resultado ", nodo, ": ", res, " en ronda ", ronda)


func _pulsar_todo(n: Node) -> void:
	# Pulsa "Aceptar", "Continuar >", "¡DESPERTAR!" y luego "Continuar"
	var botones := n.find_children("*", "Button", true, false)
	for b in botones:
		if b.is_visible_in_tree() and not b.disabled and b.text in ["Aceptar", "Continuar >", "¡DESPERTAR!", "Continuar"]:
			b.pressed.emit()
			return


func _toque() -> InputEventScreenTouch:
	var t := InputEventScreenTouch.new()
	t.pressed = true
	t.index = 0
	return t


## Simula un dedo que empieza en "desde" (coordenadas de pantalla) y sube 250 px.
func _arrastrar_desde(desde: Vector2) -> void:
	var a_ventana: Transform2D = get_viewport().get_final_transform()
	var p0: Vector2 = a_ventana * desde
	var paso: float = 25.0 * a_ventana.get_scale().y
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.pressed = true
	t.position = p0
	Input.parse_input_event(t)
	await _esperar(2)
	for k in 10:
		var dr := InputEventScreenDrag.new()
		dr.index = 0
		dr.position = p0 - Vector2(0, paso * (k + 1))
		dr.relative = Vector2(0, -paso)
		dr.velocity = Vector2(0, -600)
		Input.parse_input_event(dr)
		await _esperar(1)
	var t2 := InputEventScreenTouch.new()
	t2.index = 0
	t2.pressed = false
	t2.position = p0 - Vector2(0, paso * 10)
	Input.parse_input_event(t2)
	await _esperar(4)


func _esperar(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _ok(nombre: String, cond: bool) -> void:
	print(("OK    " if cond else "FALLO ") + nombre)



## Misiones reales: diarias, propias, pasos, programación, micro-órdenes, retos, enfoque y entrenamiento.
func _prueba_misiones() -> void:
	Estado.nueva_partida("m", "Misiones")
	var lista := Misiones.lista_hoy()
	var hay_casa := false
	for x in lista:
		if x["categoria"] == "casa":
			hay_casa = true
	_ok("misiones del dia: 6 y al menos una de casa", lista.size() == 6 and hay_casa and lista[0]["id"] in ["d_ejercicio", "d_practica", "d_trabajo"] or lista.size() == 6 and hay_casa)
	var bonus_antes := int(Estado.d["bonus"]["maestria"])
	var msgs := Misiones.completar("d_practica")
	_ok("completar mision da recompensa de su tipo", not msgs.is_empty() and int(Estado.d["bonus"]["maestria"]) == bonus_antes + 1 and int(Estado.d["hoy"]["practicas"]) == 1)
	_ok("no se completa dos veces", Misiones.completar("d_practica").is_empty())
	# Propia con pasos
	var id := Misiones.guardar_propia({"nombre": "Ensayar con la banda", "categoria": "practica", "prioridad": "alta", "pasos": ["Afinar", "Tocar el setlist", ""]})
	var p := Misiones.propia(id)
	_ok("mision propia creada", p["pasos"].size() == 2 and Misiones._buscar_hoy(id)["prioridad"] == "alta")
	Misiones.alternar_paso(id, 0)
	_ok("un paso no completa", not Misiones._buscar_hoy(id)["hecha"])
	Misiones.alternar_paso(id, 1)
	_ok("todos los pasos completan", Misiones._buscar_hoy(id)["hecha"])
	# Programada para otro día no aparece hoy
	var otro := (Misiones.dia_semana() + 3) % 7
	var id2 := Misiones.guardar_propia({"nombre": "Clase de canto", "categoria": "practica", "dias": [otro], "hora": "07:30"})
	_ok("programada en otro dia no aparece", Misiones._buscar_hoy(id2).is_empty() and Misiones.programada(Misiones.propia(id2)))
	Misiones.guardar_propia({"nombre": "Clase de canto", "categoria": "practica", "dias": [Misiones.dia_semana()], "hora": "00:00"}, id2)
	_ok("programada hoy desde 00:00 aparece", not Misiones._buscar_hoy(id2).is_empty())
	Misiones.borrar_propia(id2)
	_ok("borrar propia", Misiones.propia(id2).is_empty())
	# Micro-orden
	var xp0 := int(Estado.d["xp"]) + int(Estado.d["nivel"]) * 1000
	_ok("micro-orden disponible y luego espera", not Misiones.completar_recurrente("agua").is_empty() and Misiones.segundos_recurrente("agua") > 3000 and Misiones.completar_recurrente("agua").is_empty())
	# Enfoque de práctica que termina con el juego "cerrado"
	Misiones.iniciar_enfoque(25, "trabajo")
	Misiones.enfoque()["activo"]["fin"] = Estado.ahora() - 5
	await get_tree().create_timer(0.8).timeout
	var ult: Dictionary = Misiones.enfoque()["ultimo"]
	_ok("enfoque termina solo y completa la mision de trabajo", not Misiones.enfoque_activo() and int(Misiones.enfoque()["sesiones"]) == 1 and Misiones._buscar_hoy("d_trabajo")["hecha"] and not ult["msgs"].is_empty())
	# Entrenamiento
	var ej_antes := int(Estado.d["totales"]["ejercicio"])
	for ej in Misiones.rutina()["ejercicios"]:
		for k in int(ej["series"]):
			Misiones.hacer_serie(ej["id"])
	var mt := Misiones.terminar_entreno()
	_ok("entrenamiento completa Ejercicio del dia", not mt.is_empty() and Misiones._buscar_hoy("d_ejercicio")["hecha"] and int(Estado.d["totales"]["ejercicio"]) == ej_antes + 1)
	Misiones.opinar_entreno("facil")
	_ok("siguiente rutina es B", Misiones.tipo_rutina() == "B" and not bool(Misiones.entreno()["hecho"]))
	# Reto semanal
	var s := Misiones.semana()
	_ok("3 retos semanales", s["retos"].size() == 3)
	var r: Dictionary = s["retos"][0]
	if r["dato"] == "dias":
		for k in 7:
			s["dias"][str(k + 1000)] = true
	else:
		s["progreso"][r["dato"]] = 99
	var pua0 := int(Estado.d["pua"])
	var e0 := int(Estado.d["energia"])
	var rm := Misiones.reclamar_reto(r["id"])
	_ok("reclamar reto da premio", not rm.is_empty() and (int(Estado.d["pua"]) > pua0 or int(Estado.d["energia"]) > e0 or int(Estado.d["energia"]) == int(Datos.reglas["energia"]["maxima"])) and Misiones.reclamar_reto(r["id"]).is_empty())
	# La pantalla se construye en sus tres pestañas
	Estado.ir("tareas")
	await _esperar(3)
	for pe in ["semana", "accion", "hoy"]:
		main.actual._ir_pestana(pe)
		await _esperar(2)
	main.actual.sub_accion = "entreno"
	main.actual._ir_pestana("accion")
	await _esperar(2)
	main.actual._formulario(id)
	await _esperar(2)
	_ok("pantalla misiones", true)
	# Arrastre táctil empezando sobre el botón "Completar": desplaza y no completa
	for k in 12:
		Misiones.guardar_propia({"nombre": "Misión de relleno %d" % k, "categoria": "casa"})
	Estado.ir("tareas")
	await _esperar(6)
	var pant = main.actual
	var boton: Button = null
	for b in pant.contenido.find_children("*", "Button", true, false):
		if b.tooltip_text == "Completar" and b.is_visible_in_tree():
			boton = b
			break
	var pend_antes := Misiones.pendientes_hoy().size()
	# Las posiciones de Input van en coordenadas de ventana (la escala cambia sin pantalla)
	var a_ventana: Transform2D = get_viewport().get_final_transform()
	var p0: Vector2 = a_ventana * boton.get_global_rect().get_center()
	var paso: float = 25.0 * a_ventana.get_scale().y
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.pressed = true
	t.position = p0
	Input.parse_input_event(t)
	await _esperar(2)
	for k in 10:
		var dr := InputEventScreenDrag.new()
		dr.index = 0
		dr.position = p0 - Vector2(0, paso * (k + 1))
		dr.relative = Vector2(0, -paso)
		dr.velocity = Vector2(0, -600)
		Input.parse_input_event(dr)
		await _esperar(1)
	var t2 := InputEventScreenTouch.new()
	t2.index = 0
	t2.pressed = false
	t2.position = p0 - Vector2(0, paso * 10)
	Input.parse_input_event(t2)
	await _esperar(4)
	_ok("arrastre tactil sobre boton desplaza la lista", pant.scroll.scroll_vertical > 100)
	_ok("arrastrar no completa la mision de abajo", Misiones.pendientes_hoy().size() == pend_antes)
	# Un toque simple sí completa
	pant.scroll.scroll_vertical = 0
	pant.desliza.inercia = {}
	await _esperar(3)
	for b in pant.contenido.find_children("*", "Button", true, false):
		if b.tooltip_text == "Completar" and b.is_visible_in_tree():
			boton = b
			break
	var c0: Vector2 = a_ventana * boton.get_global_rect().get_center()
	for pr in [true, false]:
		var tt := InputEventScreenTouch.new()
		tt.index = 0
		tt.pressed = pr
		tt.position = c0
		Input.parse_input_event(tt)
		await _esperar(2)
	_ok("un toque simple completa la mision", Misiones.pendientes_hoy().size() == pend_antes - 1)
	# Escuadrón y Archivo: arrastrar desde encima de un personaje desplaza y no lo activa
	var seg_antes: Array = Estado.d["seguidores"].duplicate(true)
	var eq_antes: Array = Estado.d["equipo"].duplicate()
	for id_seg in ["e_hawkins", "e_umbra", "e_rosie", "e_miguel", "e_sam", "e_peluca", "e_wendys", "e_tulio", "e_garra", "e_remache", "e_voltaje", "e_onix", "e_rugido", "e_chispa", "e_trueno", "e_colmillo", "e_hierro", "e_tormenta", "e_cromo", "e_ceniza", "e_estatica", "e_obsidiana"]:
		Estado.agregar_seguidor(id_seg, 5)
	for pantalla in ["escuadron", "archivo"]:
		Estado.ir(pantalla)
		await _esperar(4)
		var ps = main.actual
		var tarjeta: Button = null
		for b in ps.scroll.find_children("*", "Button", true, false):
			if b.is_visible_in_tree() and b.get_global_rect().size.y > 80:
				tarjeta = b
				break
		var eq0: Array = Estado.d["equipo"].duplicate()
		var hijos0: int = ps.get_child_count()
		await _arrastrar_desde(tarjeta.get_global_rect().get_center())
		_ok("%s: arrastre sobre personaje desplaza" % pantalla, ps.scroll.scroll_vertical > 100)
		_ok("%s: arrastrar no activa el personaje" % pantalla, Estado.d["equipo"] == eq0 and ps.get_child_count() == hijos0)
		if pantalla == "escuadron":
			ps.scroll.scroll_vertical = 0
			await _esperar(3)
			var centro_t: Vector2 = get_viewport().get_final_transform() * tarjeta.get_global_rect().get_center()
			for pr in [true, false]:
				var tt := InputEventScreenTouch.new()
				tt.index = 0
				tt.pressed = pr
				tt.position = centro_t
				Input.parse_input_event(tt)
				await _esperar(2)
			_ok("escuadron: un toque simple cambia el equipo", Estado.d["equipo"] != eq0 or ps.get_child_count() != hijos0)
	Estado.d["seguidores"] = seg_antes
	Estado.d["equipo"] = eq_antes
