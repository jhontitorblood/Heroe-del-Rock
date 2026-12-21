extends RefCounted
## Motor del duelo estilo Guitar Hero. No dibuja ni reproduce audio: quien lo usa le pasa el
## tiempo de la canción (`actualizar`) y los toques (`tocar` / `soltar`) y recibe eventos.
##
## Tú tocas las notas: cada acierto es un golpe de uno de tus músicos (por turnos rotativos)
## al rival señalado. El rival "toca" solo: acierta cada nota con una probabilidad que depende
## de su tipo (normal, sublíder, líder, jefe) y golpea a tu equipo. Todo el daño pasa por el
## motor de combate (Batalla), así que afinidades, defensa, estados y definitivas funcionan igual
## que en el combate por turnos.
##
## Eventos que devuelve (además de los de Batalla: "dano", "cae", "accion", "estado"...):
##   {t:"golpe", obj, a, lado, juicio}   un músico golpea a otro (para animar)
##   {t:"juicio", juicio, combo, mask}   acierto del jugador (0 perfecto, 1 bien, 2 justo)
##   {t:"falla", mask} / {t:"vacio"}     nota perdida / toque sin nota
##   {t:"combo_roto", valor}
##   {t:"sostiene"}                      pulso de una nota larga mantenida
##   {t:"fin", ganador}                  "jugador" o "rival"

const Batalla = preload("res://scripts/core/batalla.gd")

const J_PERFECTO := 0
const J_BIEN := 1
const J_JUSTO := 2
const NOMBRE_JUICIO := ["¡Perfecto!", "Bien", "Justo"]

## Valores por defecto (se pisan con reglas.json → "duelo")
const CFG := {
	"k_jugador": 1.5,
	"k_rival": 1.25,
	"ventanas": [0.05, 0.095, 0.14],
	"mult_juicio": [1.0, 0.85, 0.6],
	"combo_mult_por": 0.0075,
	"combo_mult_max": 0.3,
	"medidor_unidad": 4.0,
	"medidor_banda": 1.0,
	"medidor_rival": 1.6,
	"tick_estados": 4.0,
	"sost_min": 0.25,
	"sost_tick": 0.25,
	"sost_poder": 0.3,
	"separacion_min": 0.12,
	"ult_rival_espera": 6.0,
}

var b: Batalla
var cfg := {}
var gemas: Array = []  # [{t, mask, dur, abierta, estrella, est (0 pendiente, 1 acertada, 2 perdida), juicio}]
var ini := 0.0
var fin := 0.0
var rng := RandomNumberGenerator.new()

# Estado del jugador
var combo := 0
var mejor_combo := 0
var aciertos := [0, 0, 0]
var fallos := 0
var toques_vacios := 0
var foco := ""  # uid del rival señalado por el jugador
var bot := 0.0  # 0 = juega una persona; >0 = probabilidad de acierto del modo Auto
var sostenidas := {}  # índice de gema -> {dedo, prox}

# Resultado
var terminado := false
var ganador := ""

# Calibración
var poder_jugador := 0.0
var poder_rival := 0.0
var precision_rival := 0.55

var _primera := 0
var _rot_j := 0
var _rot_r := 0
var _rival_golpea: Array = []
var _rival_sig := 0
var _t_tick := 0.0
var _t_actual := 0.0
var _t_ult_rival := -99.0
var _v := [0.05, 0.095, 0.14]


func _init(batalla: Batalla, config := {}) -> void:
	b = batalla
	cfg = CFG.duplicate(true)
	for k in config:
		cfg[k] = config[k]
	_v = cfg["ventanas"]
	rng.randomize()


## Agrupa las notas del segmento en "gemas" (un acorde es una sola gema), quita las que están
## demasiado juntas para tocarlas con un dedo y calibra el daño de cada golpe.
## `notas`: las de DueloChart ({t, carril, dur, abierta, estrella}).
func preparar(notas: Array, seg_ini: float, seg_fin: float, precision: float, semilla := -1) -> void:
	ini = seg_ini
	fin = seg_fin
	precision_rival = precision
	if semilla >= 0:
		rng.seed = semilla
	gemas = _agrupar(notas, seg_ini, seg_fin, float(cfg["separacion_min"]))
	_t_tick = seg_ini
	_t_actual = seg_ini - 3.0
	calibrar()
	_rival_golpea = []
	for g in gemas:
		_rival_golpea.append(rng.randf() < precision_rival)


static func _agrupar(notas: Array, desde: float, hasta: float, sep_min: float) -> Array:
	var orden := notas.duplicate()
	orden.sort_custom(func(x, y): return x["t"] < y["t"])
	var r := []
	for n in orden:
		var t: float = n["t"]
		if t < desde or t >= hasta:
			continue
		var abierta := bool(n.get("abierta", false))
		var bit := 31 if abierta else (1 << int(n["carril"]))
		if not r.is_empty() and absf(float(r[-1]["t"]) - t) < 0.003:
			var g: Dictionary = r[-1]
			g["mask"] = int(g["mask"]) | bit
			g["dur"] = maxf(float(g["dur"]), float(n["dur"]))
			g["abierta"] = bool(g["abierta"]) or abierta
			g["estrella"] = bool(g["estrella"]) or bool(n.get("estrella", false))
			if g["abierta"]:
				g["mask"] = 31
			continue
		if not r.is_empty() and t - float(r[-1]["t"]) < sep_min:
			continue  # imposible de tocar con un dedo: se omite
		r.append({"t": t, "mask": bit, "dur": float(n["dur"]), "abierta": abierta, "estrella": bool(n.get("estrella", false)), "est": 0, "juicio": -1})
	return r


## Reparte el daño para que un duelo "perfecto" quite `k_jugador` veces la vida del rival y uno
## "perfecto" del rival `k_rival` veces la tuya. Así el daño no depende de cuántas notas tenga la canción.
func calibrar() -> void:
	var aliados := b.lado(Batalla.ALIADO, false)
	var enemigos := b.lado(Batalla.ENEMIGO, false)
	var hp_a := 0.0
	var hp_e := 0.0
	for u in aliados:
		hp_a += u.hp_max
	for u in enemigos:
		hp_e += u.hp_max
	var d_j := 0.0
	var d_r := 0.0
	var n := 0
	for a in aliados:
		for e in enemigos:
			d_j += b.dano_esperado(a, e, 1.0)
			d_r += b.dano_esperado(e, a, 1.0)
			n += 1
	if n == 0:
		poder_jugador = 0.0
		poder_rival = 0.0
		return
	d_j /= n
	d_r /= n
	# Cuenta las notas largas: cada pulso al mantenerlas también pega
	var equiv := 0.0
	var st: float = cfg["sost_tick"]
	for g in gemas:
		equiv += 1.0
		if float(g["dur"]) >= float(cfg["sost_min"]):
			equiv += floorf(float(g["dur"]) / st) * float(cfg["sost_poder"])
	equiv = maxf(8.0, equiv)
	poder_jugador = float(cfg["k_jugador"]) * hp_e / (equiv * d_j)
	poder_rival = float(cfg["k_rival"]) * hp_a / (maxf(8.0, float(gemas.size())) * d_r)


# ---------------------------------------------------------------------
# Toques del jugador
# ---------------------------------------------------------------------

## Toque en el carril 0-4 en el instante `t` (segundos de canción). Un acorde se acierta tocando
## cualquiera de sus carriles; una nota "abierta" (barra) se acierta tocando cualquier carril.
func tocar(carril: int, t: float, dedo := 0) -> Array:
	var eventos := []
	if terminado:
		return eventos
	var bit := 1 << carril
	var elegida := -1
	var i := _primera
	while i < gemas.size():
		var g: Dictionary = gemas[i]
		if float(g["t"]) - t > _v[2]:
			break
		if int(g["est"]) == 0 and absf(float(g["t"]) - t) <= _v[2] and (int(g["mask"]) & bit) != 0:
			elegida = i
			break
		i += 1
	if elegida < 0:
		toques_vacios += 1
		if combo > 0:
			eventos.append({"t": "combo_roto", "valor": combo})
		combo = 0
		eventos.append({"t": "vacio", "carril": carril})
		return eventos
	var dt := absf(float(gemas[elegida]["t"]) - t)
	var j := J_PERFECTO if dt <= _v[0] else (J_BIEN if dt <= _v[1] else J_JUSTO)
	_acertar(elegida, j, dedo, eventos)
	return eventos


## El dedo se levantó: deja de mantener la nota larga que sostenía.
func soltar(dedo: int) -> void:
	for k in sostenidas.keys():
		if int(sostenidas[k]["dedo"]) == dedo:
			sostenidas.erase(k)


func _acertar(i: int, j: int, dedo: int, eventos: Array) -> void:
	var g: Dictionary = gemas[i]
	g["est"] = 1
	g["juicio"] = j
	combo += 1
	mejor_combo = maxi(mejor_combo, combo)
	aciertos[j] += 1
	eventos.append({"t": "juicio", "juicio": j, "combo": combo, "mask": g["mask"], "gema": i})
	var mult_combo := 1.0 + minf(float(cfg["combo_mult_max"]), combo * float(cfg["combo_mult_por"]))
	var poder := poder_jugador * float(cfg["mult_juicio"][j]) * mult_combo
	_golpe_jugador(poder, eventos, j)
	if float(g["dur"]) >= float(cfg["sost_min"]):
		sostenidas[i] = {"dedo": dedo, "prox": float(g["t"]) + float(cfg["sost_tick"])}


# ---------------------------------------------------------------------
# Avance del tiempo
# ---------------------------------------------------------------------

## Avanza el duelo hasta el instante `t` de la canción: notas perdidas, rival, estados y final.
func actualizar(t: float) -> Array:
	var eventos := []
	if terminado:
		return eventos
	_t_actual = t
	# 1) Notas que ya pasaron (o que toca el modo Auto)
	var i := _primera
	while i < gemas.size():
		var g: Dictionary = gemas[i]
		if float(g["t"]) > t + _v[2]:
			break
		if int(g["est"]) == 0:
			if bot > 0.0:
				if t >= float(g["t"]):
					if rng.randf() < bot:
						var r := rng.randf()
						_acertar(i, J_PERFECTO if r < 0.55 else (J_BIEN if r < 0.9 else J_JUSTO), -1, eventos)
					else:
						_perder(i, eventos)
			elif t - float(g["t"]) > _v[2]:
				_perder(i, eventos)
		i += 1
	while _primera < gemas.size() and int(gemas[_primera]["est"]) != 0:
		_primera += 1
	# 2) Notas largas mantenidas
	for k in sostenidas.keys():
		var s: Dictionary = sostenidas[k]
		var fin_g: float = float(gemas[k]["t"]) + float(gemas[k]["dur"])
		while float(s["prox"]) <= minf(t, fin_g):
			s["prox"] = float(s["prox"]) + float(cfg["sost_tick"])
			eventos.append({"t": "sostiene"})
			_golpe_jugador(poder_jugador * float(cfg["sost_poder"]), eventos, J_PERFECTO, false)
		if t >= fin_g:
			sostenidas.erase(k)
	# 3) El rival toca la misma canción
	while _rival_sig < gemas.size() and float(gemas[_rival_sig]["t"]) <= t:
		if _rival_golpea[_rival_sig]:
			_golpe_rival(eventos, t)
		_rival_sig += 1
	# 4) Estados (daño continuo, aturdimiento, escudos) pasan "un turno" cada pocos segundos
	while t - _t_tick >= float(cfg["tick_estados"]):
		_t_tick += float(cfg["tick_estados"])
		eventos.append_array(b.tick_duelo())
	# 5) ¿Terminó?
	_revisar_final(t, eventos)
	return eventos


func _perder(i: int, eventos: Array) -> void:
	gemas[i]["est"] = 2
	fallos += 1
	if combo > 0:
		eventos.append({"t": "combo_roto", "valor": combo})
	combo = 0
	eventos.append({"t": "falla", "mask": gemas[i]["mask"], "gema": i})


func _revisar_final(t: float, eventos: Array) -> void:
	var r := b.resultado()
	if r != "":
		_terminar("jugador" if r == "victoria" else "rival", eventos)
	elif t >= fin + 0.25:
		cerrar_por_tiempo(eventos)


## Se acabó la canción sin que nadie cayera: gana quien conserva más vida (el empate es tuyo).
## El lado perdedor queda fuera de combate para que `Batalla.resultado()` lo refleje.
func cerrar_por_tiempo(eventos: Array) -> void:
	if terminado:
		return
	var fa := vida_fraccion(Batalla.ALIADO)
	var fe := vida_fraccion(Batalla.ENEMIGO)
	var gana_jugador := fa >= fe
	var perdedor := Batalla.ENEMIGO if gana_jugador else Batalla.ALIADO
	for u in b.lado(perdedor, false):
		if u.vivo():
			u.hp = 0
			u.estados.clear()
			u.escudo = 0.0
			eventos.append({"t": "cae", "obj": u.uid})
	for u in b.escondidos(perdedor):
		u.escondido = 0
	_terminar("jugador" if gana_jugador else "rival", eventos)


func _terminar(quien: String, eventos: Array) -> void:
	if terminado:
		return
	terminado = true
	ganador = quien
	sostenidas.clear()
	eventos.append({"t": "fin", "ganador": quien})


## Vida restante de un lado (0 a 1), sumando a todos sus combatientes.
func vida_fraccion(lado: int) -> float:
	var hp := 0.0
	var mx := 0.0
	for u in b.lado(lado, false):
		hp += u.hp
		mx += u.hp_max
	return hp / maxf(1.0, mx)


# ---------------------------------------------------------------------
# Golpes
# ---------------------------------------------------------------------

## Rival al que apuntan tus golpes: el señalado, o el primero que esté en pie (respeta "Provoca").
func objetivo_jugador():
	var vivos := b.lado(Batalla.ENEMIGO)
	if vivos.is_empty():
		return null
	var prov := vivos.filter(func(x): return x.tiene("provocar"))
	if not prov.is_empty():
		vivos = prov
	for x in vivos:
		if x.uid == foco:
			return x
	return vivos[0]


func _golpe_jugador(poder: float, eventos: Array, j: int, carga := true) -> void:
	var vivos := b.lado(Batalla.ALIADO)
	var objetivo = objetivo_jugador()
	if vivos.is_empty() or objetivo == null:
		return
	var u = vivos[_rot_j % vivos.size()]
	_rot_j += 1
	eventos.append({"t": "golpe", "obj": u.uid, "a": objetivo.uid, "lado": Batalla.ALIADO, "juicio": j})
	b.golpe_duelo(u, objetivo, poder, eventos)
	if carga:
		var f: float = [1.0, 0.7, 0.4][j]
		u.medidor = minf(100.0, u.medidor + float(cfg["medidor_unidad"]) * f)
		b.medidor_banda = minf(100.0, b.medidor_banda + float(cfg["medidor_banda"]) * f * (1.0 + float(b.bonus_banda.get("banda_extra", 0.0))))


func _golpe_rival(eventos: Array, t: float) -> void:
	var activos := b.lado(Batalla.ENEMIGO).filter(func(x): return not x.tiene("aturdir"))
	var blancos := b.lado(Batalla.ALIADO)
	if activos.is_empty() or blancos.is_empty():
		return
	var u = activos[_rot_r % activos.size()]
	_rot_r += 1
	var prov := blancos.filter(func(x): return x.tiene("provocar"))
	if not prov.is_empty():
		blancos = prov
	var objetivo = blancos[rng.randi() % blancos.size()]
	eventos.append({"t": "golpe", "obj": u.uid, "a": objetivo.uid, "lado": Batalla.ENEMIGO, "juicio": J_BIEN})
	b.golpe_duelo(u, objetivo, poder_rival * float(cfg["mult_juicio"][J_BIEN]), eventos)
	u.medidor = minf(100.0, u.medidor + float(cfg["medidor_rival"]))
	if u.medidor >= 100.0 and u.definitiva != "" and t - _t_ult_rival >= float(cfg["ult_rival_espera"]) and b.resultado() == "":
		_t_ult_rival = t
		eventos.append_array(b.ejecutar(u, u.definitiva, b._mejor_objetivo(u, u.definitiva)))


# ---------------------------------------------------------------------
# Definitivas del jugador
# ---------------------------------------------------------------------

func definitiva_lista(u) -> bool:
	return u != null and u.lado == Batalla.ALIADO and u.vivo() and u.definitiva != "" and u.medidor >= 100.0 and not terminado


func banda_lista() -> bool:
	var vivos := b.lado(Batalla.ALIADO)
	return not terminado and not vivos.is_empty() and b.banda_disponible(vivos[0])


func usar_definitiva(uid: String) -> Array:
	var u = b.por_uid(uid)
	if not definitiva_lista(u):
		return []
	return b.ejecutar(u, u.definitiva, _objetivo_habilidad(u, u.definitiva))


func usar_banda() -> Array:
	if not banda_lista():
		return []
	var u = b.lado(Batalla.ALIADO)[0]
	return b.ejecutar(u, "banda", _objetivo_habilidad(u, "banda"))


func _objetivo_habilidad(u, id: String):
	if b.hab(id).get("objetivo", "") == "enemigo":
		return objetivo_jugador()
	return b._mejor_objetivo(u, id)


# ---------------------------------------------------------------------
# Datos para mostrar
# ---------------------------------------------------------------------

func total_gemas() -> int:
	return gemas.size()


func precision_jugador() -> float:
	var buenas: int = int(aciertos[0]) + int(aciertos[1]) + int(aciertos[2])
	return float(buenas) / maxf(1.0, float(buenas + fallos))
