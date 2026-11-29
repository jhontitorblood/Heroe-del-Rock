extends Node
## Misiones reales: diarias, propias (con pasos y programación), micro-órdenes,
## retos semanales, enfoque y entrenamiento. Inspirado en "Cazador de hábitos",
## adaptado a Héroe del Rock: toda recompensa pasa por Estado (bonus de categoría,
## energía, racha, cadenas y acumulados), así que alimenta el juego igual que antes.
## Todo se guarda en Estado.d["misiones"].

signal enfoque_terminado(resultado: Dictionary)

var _reloj := 0.0


# =====================================================================
# Estado y utilidades
# =====================================================================

func m() -> Dictionary:
	var d := Estado.d
	if not d.has("misiones"):
		d["misiones"] = {}
	var x: Dictionary = d["misiones"]
	var defecto := {
		"dia": -1, "diarias": [], "hechas": {}, "pasos": {},
		"propias": [], "siguiente": 1,
		"recurrentes": {}, "semana": {"id": -1},
		"enfoque": {"activo": {}, "sesiones": 0, "minutos": 0, "xp_dia": 0, "xp_dia_id": -1, "ultimo": {}},
		"entreno": {"vuelta": 0, "progreso": {}, "hecho": false, "adapt": {}, "total": 0},
		"total_misiones": 0, "migrado": false,
	}
	for k in defecto:
		if not x.has(k):
			x[k] = defecto[k]
	if not bool(x["migrado"]):
		_migrar_tareas_antiguas(x)
	return x


## Las tareas propias del sistema anterior pasan a ser misiones propias.
func _migrar_tareas_antiguas(x: Dictionary) -> void:
	x["migrado"] = true
	for t in Estado.d.get("tareas", []):
		if bool(t.get("propia", false)):
			x["propias"].append({"id": "p%d" % int(x["siguiente"]), "nombre": t["nombre"], "desc": "",
				"categoria": t["categoria"], "prioridad": "media", "pasos": [], "dias": [], "hora": ""})
			x["siguiente"] = int(x["siguiente"]) + 1


func hoy() -> int:
	return Estado.dia_local()


## Día de la semana local: 0 = domingo ... 6 = sábado
func dia_semana() -> int:
	return int(Time.get_datetime_dict_from_system()["weekday"])


func minutos_del_dia() -> int:
	var t := Time.get_datetime_dict_from_system()
	return int(t["hour"]) * 60 + int(t["minute"])


func icono_categoria(cat: String) -> Texture2D:
	return Datos.textura("ui", Datos.misiones["iconos_categoria"].get(cat, "mis_trabajo"))


func color_categoria(cat: String) -> Color:
	return Color(Datos.misiones["colores_categoria"].get(cat, "#ffffff"))


func nombre_categoria(cat: String) -> String:
	return Datos.tareas["categorias"].get(cat, {}).get("nombre", cat)


func _rng(semilla: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(semilla)
	return r


func _mezclar(arr: Array, r: RandomNumberGenerator) -> Array:
	var a := arr.duplicate()
	for i in range(a.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
	return a


# =====================================================================
# Misiones del día
# =====================================================================

## Cada día: las fijas + algunas al azar (misma selección todo el día).
## Entre las de azar siempre va al menos una de Casa para poder hacer la cadena completa.
func _asegurar_dia() -> void:
	var x := m()
	if int(x["dia"]) == hoy():
		return
	var cfg: Dictionary = Datos.misiones["diarias"]
	var banco: Array = cfg["banco"]
	var fijas: Array = cfg["fijas"]
	var resto := []
	for b in banco:
		if not (b["id"] in fijas):
			resto.append(b)
	resto = _mezclar(resto, _rng("dia%d" % hoy()))
	var elegidas := []
	for b in resto:
		if b["categoria"] == "casa":
			elegidas.append(b["id"])
			break
	for b in resto:
		if elegidas.size() >= int(cfg["al_azar"]):
			break
		if not (b["id"] in elegidas):
			elegidas.append(b["id"])
	x["dia"] = hoy()
	x["diarias"] = fijas + elegidas
	x["hechas"] = {}
	x["pasos"] = {}
	Estado.guardar()


func _diaria(id: String) -> Dictionary:
	for b in Datos.misiones["diarias"]["banco"]:
		if b["id"] == id:
			return b
	return {}


func propia(id: String) -> Dictionary:
	for p in m()["propias"]:
		if p["id"] == id:
			return p
	return {}


## ¿Una misión propia programada aparece ahora? (su día de la semana y desde su hora)
func propia_visible(p: Dictionary) -> bool:
	var dias: Array = p.get("dias", [])
	if not dias.is_empty() and not (dia_semana() in dias):
		return false
	var hora: String = p.get("hora", "")
	if hora == "":
		return true
	var hm := hora.split(":")
	return minutos_del_dia() >= int(hm[0]) * 60 + int(hm[1])


func programada(p: Dictionary) -> bool:
	return not p.get("dias", []).is_empty() or String(p.get("hora", "")) != ""


## Lista de misiones de hoy (diarias + propias visibles), ordenada:
## pendientes primero y por prioridad.
func lista_hoy() -> Array:
	_asegurar_dia()
	var x := m()
	var r := []
	for id in x["diarias"]:
		var b := _diaria(id)
		if b.is_empty():
			continue
		r.append({"id": id, "nombre": b["nombre"], "desc": b["desc"], "categoria": b["categoria"],
			"xp": int(b["xp"]), "prioridad": "media", "propia": false, "pasos": [],
			"hecha": x["hechas"].has(id)})
	for p in x["propias"]:
		if not propia_visible(p):
			continue
		var pasos := []
		var hechos: Array = x["pasos"].get(p["id"], [])
		for i in p.get("pasos", []).size():
			pasos.append({"t": p["pasos"][i], "hecho": i < hechos.size() and bool(hechos[i])})
		r.append({"id": p["id"], "nombre": p["nombre"], "desc": p.get("desc", ""), "categoria": p["categoria"],
			"xp": int(Datos.misiones["propias"]["xp"]), "prioridad": p.get("prioridad", "media"), "propia": true,
			"pasos": pasos, "hecha": x["hechas"].has(p["id"]), "hora": p.get("hora", ""), "dias": p.get("dias", [])})
	var pr: Dictionary = Datos.misiones["prioridades"]
	r.sort_custom(func(a, b):
		if a["hecha"] != b["hecha"]:
			return not a["hecha"]
		return int(pr[a["prioridad"]]["orden"]) < int(pr[b["prioridad"]]["orden"]))
	return r


func _buscar_hoy(id: String) -> Dictionary:
	for x in lista_hoy():
		if x["id"] == id:
			return x
	return {}


func pendientes_hoy() -> Array:
	var r := []
	for x in lista_hoy():
		if not x["hecha"]:
			r.append(x)
	return r


## Completa una misión de hoy. Devuelve los mensajes de recompensa.
func completar(id: String) -> Array:
	var mi := _buscar_hoy(id)
	var x := m()
	if mi.is_empty() or bool(mi["hecha"]):
		return []
	x["hechas"][id] = true
	x["total_misiones"] = int(x["total_misiones"]) + 1
	_sumar_semana("misiones", 1)
	if mi["categoria"] in ["practica", "casa"]:
		_sumar_semana(mi["categoria"], 1)
	var msgs := Estado.registrar_logro("mis_" + id, mi["nombre"], mi["categoria"], int(mi["xp"]))
	Estado.guardar()
	return msgs


## Marca o desmarca un paso; al completar todos, se completa la misión.
func alternar_paso(id: String, i: int) -> Array:
	var p := propia(id)
	var x := m()
	if p.is_empty() or x["hechas"].has(id):
		return []
	var n: int = p.get("pasos", []).size()
	var hechos: Array = x["pasos"].get(id, [])
	while hechos.size() < n:
		hechos.append(false)
	hechos[i] = not bool(hechos[i])
	x["pasos"][id] = hechos
	Estado.guardar()
	if not hechos.has(false):
		return completar(id)
	return []


# ---------------------------------------------------------------------
# Misiones propias
# ---------------------------------------------------------------------

## datos: {nombre, desc, categoria, prioridad, pasos: Array[String], dias: Array[int], hora: "HH:MM" o ""}
func guardar_propia(datos: Dictionary, id := "") -> String:
	var x := m()
	var limpio := {
		"nombre": String(datos.get("nombre", "")).strip_edges().left(60),
		"desc": String(datos.get("desc", "")).strip_edges().left(120),
		"categoria": datos.get("categoria", "trabajo"),
		"prioridad": datos.get("prioridad", "media"),
		"pasos": [],
		"dias": datos.get("dias", []),
		"hora": datos.get("hora", ""),
	}
	for t in datos.get("pasos", []):
		var tt := String(t).strip_edges()
		if tt != "" and limpio["pasos"].size() < int(Datos.misiones["propias"]["max_pasos"]):
			limpio["pasos"].append(tt.left(60))
	if limpio["nombre"] == "":
		return ""
	if id == "":
		id = "p%d" % int(x["siguiente"])
		x["siguiente"] = int(x["siguiente"]) + 1
		limpio["id"] = id
		x["propias"].append(limpio)
	else:
		var p := propia(id)
		if p.is_empty():
			return ""
		limpio["id"] = id
		p.merge(limpio, true)
		x["pasos"].erase(id)
	Estado.guardar()
	return id


func borrar_propia(id: String) -> void:
	var x := m()
	for p in x["propias"]:
		if p["id"] == id:
			x["propias"].erase(p)
			break
	x["pasos"].erase(id)
	Estado.guardar()


func texto_dias(dias: Array) -> String:
	if dias.is_empty() or dias.size() == 7:
		return "Todos los días"
	var d := dias.duplicate()
	d.sort_custom(func(a, b): return (int(a) + 6) % 7 < (int(b) + 6) % 7)
	if d.size() == 5 and not (0 in d) and not (6 in d):
		return "Lunes a viernes"
	if d.size() == 2 and (0 in d) and (6 in d):
		return "Fin de semana"
	var nombres := ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"]
	var r := []
	for i in d:
		r.append(nombres[int(i)])
	return " · ".join(r)


# =====================================================================
# Micro-órdenes (cada pocas horas)
# =====================================================================

func recurrente(id: String) -> Dictionary:
	var x := m()
	if not x["recurrentes"].has(id):
		var horas := 2
		for r in Datos.misiones["recurrentes"]:
			if r["id"] == id:
				horas = int(r["horas"])
		x["recurrentes"][id] = {"ultimo": 0, "cada": horas, "hoy": 0, "dia": hoy()}
	var e: Dictionary = x["recurrentes"][id]
	if int(e.get("dia", -1)) != hoy():
		e["hoy"] = 0
		e["dia"] = hoy()
	return e


func segundos_recurrente(id: String) -> int:
	var e := recurrente(id)
	return max(0, int(e["ultimo"]) + int(e["cada"]) * 3600 - Estado.ahora())


func cambiar_intervalo(id: String, horas: int) -> void:
	recurrente(id)["cada"] = horas
	Estado.guardar()


func completar_recurrente(id: String) -> Array:
	if segundos_recurrente(id) > 0:
		return []
	var def: Dictionary = {}
	for r in Datos.misiones["recurrentes"]:
		if r["id"] == id:
			def = r
	var e := recurrente(id)
	e["ultimo"] = Estado.ahora()
	e["hoy"] = int(e["hoy"]) + 1
	if id == "agua":
		_sumar_semana("agua", 1)
	_marcar_dia_activo()
	return [def.get("nombre", id)] + Estado.dar_xp(int(def.get("xp", 5)))


# =====================================================================
# Retos semanales (se renuevan cada lunes)
# =====================================================================

func semana() -> Dictionary:
	var x := m()
	var id := Estado.semana_local()
	if int(x["semana"].get("id", -1)) != id:
		var cfg: Dictionary = Datos.misiones["retos_semanales"]
		var r := _rng("semana%d" % id)
		var retos := []
		for b in _mezclar(cfg["banco"], r).slice(0, int(cfg["cantidad"])):
			var metas: Array = b["metas"]
			retos.append({"id": b["id"], "nombre": String(b["nombre"]), "dato": b["dato"],
				"meta": int(metas[r.randi_range(0, metas.size() - 1)]), "premio": b["premio"]})
		x["semana"] = {"id": id, "retos": retos, "progreso": {}, "reclamado": {}, "dias": {}}
		Estado.guardar()
	return x["semana"]


func _sumar_semana(dato: String, n: int) -> void:
	var s := semana()
	s["progreso"][dato] = int(s["progreso"].get(dato, 0)) + n
	_marcar_dia_activo()


func _marcar_dia_activo() -> void:
	var s := semana()
	s["dias"][str(hoy())] = true


func progreso_reto(r: Dictionary) -> int:
	var s := semana()
	var v: int = s["dias"].size() if r["dato"] == "dias" else int(s["progreso"].get(r["dato"], 0))
	return min(v, int(r["meta"]))


func nombre_reto(r: Dictionary) -> String:
	return String(r["nombre"]).replace("{n}", str(int(r["meta"])))


func texto_premio(p: Dictionary) -> String:
	var t := ["+%d XP" % int(p.get("xp", 0))]
	if p.has("pua"):
		t.append("+%d Púa Espectral" % int(p["pua"]))
	if p.has("energia"):
		t.append("+%d energía" % int(p["energia"]))
	return " · ".join(t)


func reclamar_reto(id: String) -> Array:
	var s := semana()
	for r in s["retos"]:
		if r["id"] == id and not s["reclamado"].has(id) and progreso_reto(r) >= int(r["meta"]):
			s["reclamado"][id] = true
			var p: Dictionary = r["premio"]
			var msgs := ["Reto cumplido: " + nombre_reto(r)]
			if p.has("pua"):
				Estado.d["pua"] = int(Estado.d["pua"]) + int(p["pua"])
				msgs.append("+%d Púa Espectral" % int(p["pua"]))
			if p.has("energia"):
				Estado.sumar_energia(int(p["energia"]))
				msgs.append("+%d energía" % int(p["energia"]))
			return msgs + Estado.dar_xp(int(p.get("xp", 0)))
	return []


## Días de esta semana (lunes a domingo) con su estado: [{dia, activo, hoy, futuro}]
func dias_semana() -> Array:
	var s := semana()
	var lunes := hoy() - ((dia_semana() + 6) % 7)
	var r := []
	for i in 7:
		var dd := lunes + i
		r.append({"dia": dd, "activo": s["dias"].has(str(dd)), "hoy": dd == hoy(), "futuro": dd > hoy()})
	return r


# =====================================================================
# Enfoque (temporizador) — sigue contando con el juego cerrado
# =====================================================================

func enfoque() -> Dictionary:
	return m()["enfoque"]


func enfoque_activo() -> bool:
	return not enfoque()["activo"].is_empty()


func segundos_enfoque() -> int:
	var a: Dictionary = enfoque()["activo"]
	return 0 if a.is_empty() else max(0, int(a["fin"]) - Estado.ahora())


func iniciar_enfoque(minutos: int, tipo: String, mision_id := "", descanso := false) -> void:
	enfoque()["activo"] = {"inicio": Estado.ahora(), "fin": Estado.ahora() + minutos * 60, "minutos": minutos,
		"tipo": tipo, "mision": mision_id, "descanso": descanso}
	enfoque()["ultimo"] = {}
	Estado.guardar()


func cancelar_enfoque() -> void:
	enfoque()["activo"] = {}
	Estado.guardar()


func xp_enfoque_hoy() -> int:
	var e := enfoque()
	return int(e["xp_dia"]) if int(e["xp_dia_id"]) == hoy() else 0


func _terminar_enfoque() -> void:
	var e := enfoque()
	var a: Dictionary = e["activo"]
	e["activo"] = {}
	var res := {"minutos": int(a["minutos"]), "descanso": bool(a["descanso"]), "msgs": [], "mision": a.get("mision", "")}
	if not bool(a["descanso"]):
		var cfg: Dictionary = Datos.misiones["enfoque"]
		e["sesiones"] = int(e["sesiones"]) + 1
		e["minutos"] = int(e["minutos"]) + int(a["minutos"])
		if int(e["xp_dia_id"]) != hoy():
			e["xp_dia_id"] = hoy()
			e["xp_dia"] = 0
		var xp: int = clamp(int(round(int(a["minutos"]) * float(cfg["xp_por_minuto"]))), 0, int(cfg["xp_tope_diario"]) - int(e["xp_dia"]))
		e["xp_dia"] = int(e["xp_dia"]) + xp
		_sumar_semana("enfoque", 1)
		res["msgs"] = Estado.dar_xp(xp)
		# Enfocarse en práctica o trabajo cuenta como tarea real de esa categoría
		var tipo: String = a["tipo"]
		if tipo in ["practica", "trabajo"] and int(a["minutos"]) >= int(cfg["minimo_para_tarea"]):
			var fija := "d_practica" if tipo == "practica" else "d_trabajo"
			var mi := _buscar_hoy(fija)
			if not mi.is_empty() and not bool(mi["hecha"]):
				res["msgs"] = res["msgs"] + ["Misión cumplida: " + mi["nombre"]] + completar(fija)
			else:
				if tipo == "practica":
					_sumar_semana("practica", 1)
				res["msgs"] = res["msgs"] + Estado.registrar_logro("enfoque_%d" % int(a["fin"]), "Enfoque de %d min" % int(a["minutos"]), tipo, 0)
	e["ultimo"] = res
	Estado.guardar()
	enfoque_terminado.emit(res)


func _process(delta: float) -> void:
	_reloj += delta
	if _reloj < 0.5:
		return
	_reloj = 0.0
	if Estado.d.is_empty() or not Estado.d.has("misiones"):
		return
	if enfoque_activo() and segundos_enfoque() <= 0:
		_terminar_enfoque()


# =====================================================================
# Entrenamiento (rutinas A y B alternadas)
# =====================================================================

func entreno() -> Dictionary:
	return m()["entreno"]


func tipo_rutina() -> String:
	return "A" if int(entreno()["vuelta"]) % 2 == 0 else "B"


func rutina() -> Dictionary:
	return Datos.misiones["entrenamiento"]["rutinas"][tipo_rutina()]


func reps(ej: Dictionary) -> int:
	return int(entreno()["adapt"].get(ej["id"], ej["reps"]))


func series_hechas(ej_id: String) -> int:
	return int(entreno()["progreso"].get(ej_id, 0))


func hacer_serie(ej_id: String) -> void:
	for ej in rutina()["ejercicios"]:
		if ej["id"] == ej_id and series_hechas(ej_id) < int(ej["series"]):
			entreno()["progreso"][ej_id] = series_hechas(ej_id) + 1
	Estado.guardar()


func rutina_completa() -> bool:
	for ej in rutina()["ejercicios"]:
		if series_hechas(ej["id"]) < int(ej["series"]):
			return false
	return true


## Termina la sesión: completa la misión "Ejercicio del día" si está pendiente,
## o cuenta como tarea de ejercicio aparte.
func terminar_entreno() -> Array:
	var t := entreno()
	if bool(t["hecho"]) or not rutina_completa():
		return []
	t["hecho"] = true
	t["total"] = int(t["total"]) + 1
	_sumar_semana("entrenos", 1)
	var msgs := ["Rutina %s completada" % tipo_rutina()]
	var mi := _buscar_hoy("d_ejercicio")
	if not mi.is_empty() and not bool(mi["hecha"]):
		msgs.append("Misión cumplida: " + mi["nombre"])
		msgs += completar("d_ejercicio")
	else:
		msgs += Estado.registrar_logro("entreno_%d_%d" % [hoy(), int(t["total"])], "Rutina %s" % tipo_rutina(),
			"ejercicio", int(Datos.misiones["entrenamiento"]["xp"]))
	Estado.guardar()
	return msgs


## Cómo se sintió: ajusta las repeticiones y prepara la siguiente rutina.
func opinar_entreno(v: String) -> String:
	var t := entreno()
	for ej in rutina()["ejercicios"]:
		var actual := reps(ej)
		if v == "facil":
			t["adapt"][ej["id"]] = min(actual + 1, int(ej["reps"]) + 5)
		elif v == "dificil":
			t["adapt"][ej["id"]] = max(int(ej["reps"]) - 2, actual - 1)
	t["vuelta"] = int(t["vuelta"]) + 1
	t["hecho"] = false
	t["progreso"] = {}
	Estado.guardar()
	match v:
		"facil":
			return "Progresión suave preparada para la próxima rutina."
		"dificil":
			return "Carga ajustada para cuidar tu recuperación."
	return "Progresión mantenida."
