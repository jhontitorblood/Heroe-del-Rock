extends RefCounted
## Lector de charts de Clone Hero (.chart y .mid) + song.ini.
## Convierte todo a SEGUNDOS, así el duelo no depende de ticks ni de tempos.
##
## Uso:
##   const DueloChart = preload("res://scripts/duelo/duelo_chart.gd")
##   var r := DueloChart.cargar("/ruta/a/la/carpeta", "guitarra", "experto")
##   if r.ok: for n in r.notas: ... # n = {t, carril, dur, abierta, estrella}
##
## Notas sobre el tiempo: `t` es el tiempo del chart ya desplazado por el
## `delay` del song.ini (en Clone Hero/Frets on Fire cada nota se retrasa ese
## tiempo respecto al audio). Si en una canción real las notas salen
## adelantadas/atrasadas de forma constante, es este signo (ver `meta.delay`).

const INSTRUMENTOS := {
	"guitarra": {"chart": "Single", "mid": ["PART GUITAR", "T1 GEMS"]},
	"guitarra_coop": {"chart": "DoubleGuitar", "mid": ["PART GUITAR COOP"]},
	"bajo": {"chart": "DoubleBass", "mid": ["PART BASS"]},
	"ritmo": {"chart": "DoubleRhythm", "mid": ["PART RHYTHM"]},
	"bateria": {"chart": "Drums", "mid": ["PART DRUMS"]},
	"teclado": {"chart": "Keyboard", "mid": ["PART KEYS"]},
}

## `base`: número MIDI de la nota "verde" menos 1 (verde = base+1 ... naranja = base+5)
const DIFICULTADES := {
	"facil": {"chart": "Easy", "base": 59},
	"medio": {"chart": "Medium", "base": 71},
	"dificil": {"chart": "Hard", "base": 83},
	"experto": {"chart": "Expert", "base": 95},
}
const DIF_ORDEN := ["facil", "medio", "dificil", "experto"]
## Si el chart no tiene guitarra se usa la primera de estas pistas que exista.
const INSTR_ORDEN := ["guitarra", "guitarra_coop", "ritmo", "bajo", "teclado", "bateria"]

const NOTA_ESTRELLA_MID := 116


# ───────────────────────────── API pública ─────────────────────────────

## Carga una carpeta de canción. Prefiere notes.mid sobre notes.chart (como Clone Hero).
static func cargar(carpeta: String, instrumento := "guitarra", dificultad := "experto") -> Dictionary:
	var archivos := _listar(carpeta)
	if archivos.is_empty():
		return _error("No se pudo abrir la carpeta: " + carpeta)

	var ruta_ini := ""
	var ruta_mid := ""
	var ruta_chart := ""
	for f in archivos:
		var bajo: String = f.to_lower()
		if bajo == "song.ini":
			ruta_ini = carpeta.path_join(f)
		elif bajo == "notes.mid":
			ruta_mid = carpeta.path_join(f)
		elif bajo == "notes.chart":
			ruta_chart = carpeta.path_join(f)
	# alternativas con otros nombres
	if ruta_mid == "" and ruta_chart == "":
		for f in archivos:
			var bajo2: String = f.to_lower()
			if ruta_mid == "" and (bajo2.ends_with(".mid") or bajo2.ends_with(".midi")):
				ruta_mid = carpeta.path_join(f)
			elif ruta_chart == "" and bajo2.ends_with(".chart"):
				ruta_chart = carpeta.path_join(f)

	var ini := leer_ini(ruta_ini) if ruta_ini != "" else {}

	if ruta_mid != "":
		var bytes: PackedByteArray = leer_bytes(ruta_mid)["bytes"]
		if bytes.is_empty():
			return _error("No se pudo leer " + ruta_mid)
		var r := parse_midi(bytes, ini, instrumento, dificultad)
		r["formato"] = "mid"
		if r.get("ok", false) or ruta_chart == "":
			return r
		# el .mid no sirvió: se intenta con el .chart de la misma carpeta
		var texto_alt := texto_chart(leer_bytes(ruta_chart)["bytes"])
		if texto_alt != "":
			var r_alt := parse_chart(texto_alt, ini, instrumento, dificultad)
			r_alt["formato"] = "chart"
			if r_alt.get("ok", false):
				return r_alt
		return r
	if ruta_chart != "":
		var lectura := leer_bytes(ruta_chart)
		var bytes_c: PackedByteArray = lectura["bytes"]
		if bytes_c.is_empty():
			return _error("No se pudo leer %s (%s)" % [ruta_chart.get_file(), String(lectura["info"])])
		var r2 := parse_chart(texto_chart(bytes_c), ini, instrumento, dificultad)
		r2["formato"] = "chart"
		if not r2.get("ok", false) and "secciones" in String(r2.get("error", "")):
			# segundo intento: copiar el archivo a la carpeta de la app y leer la copia
			var copia := "user://duelo_copia.chart"
			var detalle := ""
			if DirAccess.copy_absolute(ruta_chart, copia) == OK:
				var l2 := leer_bytes(copia)
				var r3 := parse_chart(texto_chart(l2["bytes"]), ini, instrumento, dificultad)
				if r3.get("ok", false) or not ("secciones" in String(r3.get("error", ""))):
					r3["formato"] = "chart"
					return r3
				detalle = " Copia: " + _vista_bytes(l2["bytes"])
			else:
				detalle = " (no se pudo copiar el archivo)"
			r2["error"] = String(r2["error"]) + " Archivo %s %s.%s" % [String(lectura["info"]), _vista_bytes(bytes_c), detalle]
		return r2
	return _error("La carpeta no tiene notes.chart ni notes.mid")


## Dificultades que trae el chart de la carpeta, para la pista que se va a tocar (la guitarra o,
## si no hay, la primera de INSTR_ORDEN que exista). Devuelve {instrumento, dificultades} con las
## dificultades ordenadas de fácil a experto; la lista va vacía si el chart no sirve.
static func dificultades_de(carpeta: String) -> Dictionary:
	var r := Dictionary()
	r["instrumento"] = ""
	r["dificultades"] = Array()
	for ins in INSTR_ORDEN:
		var lista := Array()
		for dif in DIF_ORDEN:
			if bool(cargar(carpeta, ins, dif).get("ok", false)):
				lista.append(dif)
		if not lista.is_empty():
			r["instrumento"] = ins
			r["dificultades"] = lista
			return r
	return r


## Lee un archivo de texto detectando UTF-8 (con o sin BOM) y UTF-16 (LE o BE).
static func leer_texto(ruta: String) -> String:
	return decodificar_texto(FileAccess.get_file_as_bytes(ruta))


static func decodificar_texto(b: PackedByteArray) -> String:
	if b.size() >= 2:
		if b[0] == 0xFF and b[1] == 0xFE:
			return b.slice(2).get_string_from_utf16()
		if b[0] == 0xFE and b[1] == 0xFF:
			var inv := b.slice(2)
			var i := 0
			while i + 1 < inv.size():
				var t := inv[i]
				inv[i] = inv[i + 1]
				inv[i + 1] = t
				i += 2
			return inv.get_string_from_utf16()
		# UTF-16 sin BOM: los caracteres ASCII dejan un 0 en cada segundo byte
		if b.size() >= 8 and b[1] == 0 and b[3] == 0 and b[5] == 0 and b[0] != 0:
			return b.get_string_from_utf16()
	if b.size() >= 3 and b[0] == 0xEF and b[1] == 0xBB and b[2] == 0xBF:
		return b.slice(3).get_string_from_utf8()
	return b.get_string_from_utf8()


## Decodifica un .chart probando varias codificaciones hasta que aparezcan secciones.
static func texto_chart(b: PackedByteArray) -> String:
	var primero := decodificar_texto(b)
	if _tiene_secciones(primero):
		return primero
	var sin_ceros := PackedByteArray()
	for x in b:
		if x != 0:
			sin_ceros.append(x)
	var invertido := b.duplicate()
	var i := 0
	while i + 1 < invertido.size():
		var t := invertido[i]
		invertido[i] = invertido[i + 1]
		invertido[i + 1] = t
		i += 2
	var candidatos := [
		b.get_string_from_utf16(),
		invertido.get_string_from_utf16(),
		sin_ceros.get_string_from_utf8(),
		b.get_string_from_ascii(),
	]
	for c in candidatos:
		if _tiene_secciones(String(c)):
			return String(c)
	return primero


static func _tiene_secciones(texto: String) -> bool:
	return _secciones_chart(texto).size() > 0


## Lee un archivo completo por bloques. Devuelve {bytes, info} (info explica la lectura).
static func leer_bytes(ruta: String) -> Dictionary:
	var f := FileAccess.open(ruta, FileAccess.READ)
	if f == null:
		return {"bytes": PackedByteArray(), "info": "no se pudo abrir, error %d" % FileAccess.get_open_error()}
	var largo := f.get_length()
	var out := PackedByteArray()
	while not f.eof_reached():
		var parte := f.get_buffer(65536)
		if parte.is_empty():
			break
		out.append_array(parte)
	f.close()
	return {"bytes": out, "info": "tamaño %d, leídos %d" % [largo, out.size()]}


static func _vista_bytes(b: PackedByteArray) -> String:
	var n := mini(b.size(), 24)
	var hex := []
	var txt := ""
	for k in n:
		hex.append("%02X" % b[k])
		txt += char(b[k]) if b[k] >= 32 and b[k] < 127 else "."
	return "(%d bytes) empieza por: %s | %s" % [b.size(), " ".join(hex), txt]


## Lee un song.ini. Devuelve las claves en minúsculas.
static func leer_ini(ruta: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(ruta):
		return out
	var texto := leer_texto(ruta)
	if texto.begins_with("\ufeff"):
		texto = texto.substr(1)
	for linea in texto.split("\n"):
		var l := linea.strip_edges()
		if l == "" or l.begins_with(";") or l.begins_with("#") or l.begins_with("["):
			continue
		var i := l.find("=")
		if i < 0:
			continue
		out[l.substr(0, i).strip_edges().to_lower()] = l.substr(i + 1).strip_edges()
	return out


## Duración (seg) de un segmento recomendado para un duelo corto: la ventana de
## `duracion` segundos con más notas (sin tocar los primeros/últimos 8 s si se puede).
static func elegir_segmento(chart: Dictionary, duracion := 60.0) -> Dictionary:
	var notas: Array = chart.get("notas", [])
	var total: float = chart.get("duracion", 0.0)
	if notas.is_empty():
		return {"inicio": 0.0, "fin": duracion}
	if total <= duracion + 16.0:
		return {"inicio": 0.0, "fin": total}
	var mejor_ini := 8.0
	var mejor_cuenta := -1
	var ini := 8.0
	var limite := total - duracion - 4.0
	while ini <= limite:
		var cuenta := 0
		for n in notas:
			if n.t >= ini and n.t < ini + duracion:
				cuenta += 1
			elif n.t >= ini + duracion:
				break
		if cuenta > mejor_cuenta:
			mejor_cuenta = cuenta
			mejor_ini = ini
		ini += 2.0
	return {"inicio": mejor_ini, "fin": mejor_ini + duracion}


# ───────────────────────────── .chart ─────────────────────────────

static func parse_chart(texto: String, ini := {}, instrumento := "guitarra", dificultad := "experto") -> Dictionary:
	if not INSTRUMENTOS.has(instrumento):
		return _error("Instrumento desconocido: " + instrumento)
	if not DIFICULTADES.has(dificultad):
		return _error("Dificultad desconocida: " + dificultad)
	if texto.begins_with("\ufeff"):
		texto = texto.substr(1)

	var secciones := _secciones_chart(texto)
	var cancion: Dictionary = secciones.get("Song", {}).get("kv", {})
	var resolucion := int(_val(cancion, "Resolution", "192"))
	if resolucion <= 0:
		resolucion = 192

	# tempos (B = milésimas de BPM)
	var tempos: Array = []
	for ev in secciones.get("SyncTrack", {}).get("eventos", []):
		if ev.tipo == "B" and ev.args.size() >= 1:
			var bpm := float(ev.args[0]) / 1000.0
			if bpm > 0.0:
				tempos.append({"tick": ev.tick, "bpm": bpm})
	var mapa := _mapa_tempos(tempos, resolucion, false)

	# pista pedida
	var nombre_sec: String = DIFICULTADES[dificultad].chart + INSTRUMENTOS[instrumento].chart
	if not secciones.has(nombre_sec):
		return _error("El chart no tiene la pista %s. Pistas que sí tiene: %s" % [nombre_sec, _pistas_de(secciones)])
	var eventos: Array = secciones[nombre_sec].eventos

	var crudas: Array = []      # {tick, carril, len, abierta}
	var estrellas: Array = []   # {tick, len}
	var es_bateria: bool = instrumento == "bateria"
	for ev in eventos:
		if ev.tipo == "N" and ev.args.size() >= 2:
			var lane := int(ev.args[0])
			var largo := int(ev.args[1])
			if lane >= 0 and lane <= 4:
				crudas.append({"tick": ev.tick, "carril": lane, "len": largo, "abierta": false})
			elif lane == 5 and es_bateria:
				crudas.append({"tick": ev.tick, "carril": 4, "len": largo, "abierta": false})
			elif lane == 7 and not es_bateria:
				crudas.append({"tick": ev.tick, "carril": 2, "len": largo, "abierta": true})
			# 5 (forzado), 6 (tap) y 32 (doble bombo) son modificadores: se ignoran
		elif ev.tipo == "S" and ev.args.size() >= 2 and int(ev.args[0]) == 2:
			estrellas.append({"tick": ev.tick, "len": int(ev.args[1])})

	var meta := _meta_chart(cancion, ini)
	return _armar(crudas, estrellas, mapa, resolucion, meta, instrumento, dificultad, false)


## Devuelve {nombre: {kv: {}, eventos: [{tick, tipo, args}]}}
static func _secciones_chart(texto: String) -> Dictionary:
	var out := {}
	var kv_actual := {}
	var ev_actual := []
	var dentro := false
	texto = texto.replace("\r\n", "\n").replace("\r", "\n").replace("\u0000", "")
	for linea in texto.split("\n"):
		var l := linea.strip_edges()
		if l == "":
			continue
		if not dentro:
			if l.begins_with("[") and l.ends_with("]"):
				# Cada sección recibe diccionario y lista propios, creados en ejecución
				# (en el juego exportado los literales constantes son de solo lectura).
				kv_actual = Dictionary()
				ev_actual = Array()
				var sec := Dictionary()
				sec["kv"] = kv_actual
				sec["eventos"] = ev_actual
				out[l.substr(1, l.length() - 2)] = sec
			elif l == "{":
				dentro = true
			continue
		if l == "}":
			dentro = false
			continue
		var i := l.find("=")
		if i < 0:
			continue
		var izq := l.substr(0, i).strip_edges()
		var der := l.substr(i + 1).strip_edges()
		if izq.is_valid_int():
			var partes := der.split(" ", false)
			if partes.size() == 0:
				continue
			var args := Array()
			for k in range(1, partes.size()):
				args.append(partes[k])
			var ev := Dictionary()
			ev["tick"] = int(izq)
			ev["tipo"] = partes[0]
			ev["args"] = args
			ev["crudo"] = der
			ev_actual.append(ev)
		else:
			kv_actual[izq] = der.trim_prefix("\"").trim_suffix("\"")
	return out


static func _pistas_de(secciones: Dictionary) -> String:
	var l := []
	for k in secciones:
		if not (String(k) in ["Song", "SyncTrack", "Events"]):
			l.append(String(k))
	if l.is_empty():
		return "ninguna (el archivo no parece un .chart válido: %d secciones)" % secciones.size()
	return ", ".join(l)


static func _meta_chart(cancion: Dictionary, ini: Dictionary) -> Dictionary:
	return _meta_comun({
		"nombre": _val(cancion, "Name", ""),
		"artista": _val(cancion, "Artist", ""),
		"album": _val(cancion, "Album", ""),
		"charter": _val(cancion, "Charter", ""),
		"genero": _val(cancion, "Genre", ""),
		"anio": _val(cancion, "Year", ""),
	}, ini)


# ───────────────────────────── .mid ─────────────────────────────

static func parse_midi(bytes: PackedByteArray, ini := {}, instrumento := "guitarra", dificultad := "experto") -> Dictionary:
	if not INSTRUMENTOS.has(instrumento):
		return _error("Instrumento desconocido: " + instrumento)
	if not DIFICULTADES.has(dificultad):
		return _error("Dificultad desconocida: " + dificultad)
	var m := _leer_midi(bytes)
	if m.has("error"):
		return _error(m.error)
	var resolucion: int = m.division
	var pistas: Array = m.pistas

	# tempos: de todas las pistas (normalmente solo la primera los trae)
	var tempos: Array = []
	for p in pistas:
		for ev in p.eventos:
			if ev.tipo == "tempo" and ev.usec > 0:
				tempos.append({"tick": ev.tick, "bpm": 60000000.0 / float(ev.usec)})
	tempos.sort_custom(func(a, b): return a.tick < b.tick)
	var mapa := _mapa_tempos(tempos, resolucion, true)

	# pista del instrumento
	var nombres: Array = INSTRUMENTOS[instrumento].mid
	var pista: Dictionary = {}
	for nm in nombres:
		for p in pistas:
			if p.nombre == nm:
				pista = p
				break
		if not pista.is_empty():
			break
	if pista.is_empty():
		return _error("El .mid no tiene la pista " + String(nombres[0]))

	var base: int = DIFICULTADES[dificultad].base
	var dif_idx := DIF_ORDEN.find(dificultad)
	var multiplicador: int = int(_val(ini, "multiplier_note", "0"))
	var nota_estrella := 103 if multiplicador == 103 else NOTA_ESTRELLA_MID

	# primera pasada: opciones y spans de "abierta" por sysex de Phase Shift
	var abiertas_enh := false
	var spans_abierta: Array = []   # {ini, fin} en ticks (para esta dificultad)
	var abierta_ini := -1
	for ev in pista.eventos:
		if ev.tipo == "texto":
			var t: String = ev.texto
			if t == "ENHANCED_OPENS" or t == "[ENHANCED_OPENS]":
				abiertas_enh = true
		elif ev.tipo == "sysex":
			var d: PackedByteArray = ev.data
			if d.size() > 6 and d[0] == 0x50 and d[1] == 0x53 and d[2] == 0x00 and d[3] == 0x00 and d[5] == 0x01:
				if d[4] == 0xFF or d[4] == dif_idx:
					if d[6] == 0x01:
						abierta_ini = ev.tick
					elif abierta_ini >= 0:
						spans_abierta.append({"ini": abierta_ini, "fin": ev.tick})
						abierta_ini = -1

	# segunda pasada: emparejar note on / off
	var encendidas := {}   # nota -> tick
	var crudas: Array = []
	var estrellas: Array = []
	for ev in pista.eventos:
		if ev.tipo != "on" and ev.tipo != "off":
			continue
		var nota: int = ev.nota
		var es_on: bool = ev.tipo == "on"
		if es_on:
			if not encendidas.has(nota):
				encendidas[nota] = ev.tick
		else:
			if not encendidas.has(nota):
				continue
			var t_on: int = encendidas[nota]
			encendidas.erase(nota)
			var largo: int = ev.tick - t_on
			if nota == nota_estrella:
				estrellas.append({"tick": t_on, "len": largo})
			elif nota > base and nota <= base + 5:
				crudas.append({"tick": t_on, "carril": nota - base - 1, "len": largo, "abierta": false})
			elif nota == base and abiertas_enh:
				crudas.append({"tick": t_on, "carril": 2, "len": largo, "abierta": true})

	# sysex "abierta": todo lo que caiga dentro del span pasa a ser una sola nota abierta
	if not spans_abierta.is_empty():
		var nuevas: Array = []
		var vistos := {}
		for c in crudas:
			var dentro := false
			for s in spans_abierta:
				if c.tick >= s.ini and c.tick < s.fin:
					dentro = true
					break
			if dentro:
				if not vistos.has(c.tick):
					vistos[c.tick] = true
					nuevas.append({"tick": c.tick, "carril": 2, "len": c.len, "abierta": true})
			else:
				nuevas.append(c)
		crudas = nuevas

	# meta: título de la pista 0 si existe
	var titulo := ""
	if not pistas.is_empty():
		titulo = pistas[0].nombre
	var meta := _meta_comun({"nombre": "", "artista": "", "album": "", "charter": "", "genero": "", "anio": ""}, ini)
	if meta.nombre == "":
		meta["nombre"] = titulo
	return _armar(crudas, estrellas, mapa, resolucion, meta, instrumento, dificultad, true, int(_val(ini, "sustain_cutoff_threshold", "-1")))


## Lectura binaria del MIDI (formato 1). Devuelve {division, pistas:[{nombre, eventos:[]}]} o {error}
static func _leer_midi(b: PackedByteArray) -> Dictionary:
	if b.size() < 14 or b[0] != 0x4D or b[1] != 0x54 or b[2] != 0x68 or b[3] != 0x64:
		return {"error": "El archivo .mid no es un MIDI válido"}
	var formato := (b[8] << 8) | b[9]
	var n_pistas := (b[10] << 8) | b[11]
	var division := (b[12] << 8) | b[13]
	if division & 0x8000:
		return {"error": "MIDI con división SMPTE no soportada"}
	if formato == 2:
		return {"error": "MIDI de formato 2 no soportado"}
	var cab_len := (b[4] << 24) | (b[5] << 16) | (b[6] << 8) | b[7]
	var pos := 8 + cab_len
	var pistas: Array = []
	for _p in n_pistas:
		if pos + 8 > b.size():
			break
		if b[pos] != 0x4D or b[pos + 1] != 0x54 or b[pos + 2] != 0x72 or b[pos + 3] != 0x6B:
			return {"error": "Pista MIDI corrupta"}
		var largo := (b[pos + 4] << 24) | (b[pos + 5] << 16) | (b[pos + 6] << 8) | b[pos + 7]
		pos += 8
		var fin := mini(pos + largo, b.size())
		pistas.append(_leer_pista_midi(b, pos, fin))
		pos = pos + largo
	return {"division": division, "pistas": pistas}


static func _leer_pista_midi(b: PackedByteArray, desde: int, hasta: int) -> Dictionary:
	var pos := desde
	var tick := 0
	var estado := 0
	var nombre := ""
	var eventos: Array = []
	while pos < hasta:
		# delta (VLQ)
		var delta := 0
		while pos < hasta:
			var x := b[pos]
			pos += 1
			delta = (delta << 7) | (x & 0x7F)
			if (x & 0x80) == 0:
				break
		tick += delta
		if pos >= hasta:
			break
		var st := b[pos]
		if st >= 0x80:
			pos += 1
			if st < 0xF0:
				estado = st
		else:
			st = estado    # running status
		if st == 0xFF:
			if pos >= hasta:
				break
			var tipo := b[pos]
			pos += 1
			var l := 0
			while pos < hasta:
				var y := b[pos]
				pos += 1
				l = (l << 7) | (y & 0x7F)
				if (y & 0x80) == 0:
					break
			var datos := b.slice(pos, mini(pos + l, hasta))
			pos += l
			if tipo == 0x51 and datos.size() == 3:
				eventos.append({"tick": tick, "tipo": "tempo", "usec": (datos[0] << 16) | (datos[1] << 8) | datos[2]})
			elif tipo == 0x03:
				if nombre == "":
					nombre = datos.get_string_from_utf8()
			elif tipo >= 0x01 and tipo <= 0x0F:
				eventos.append({"tick": tick, "tipo": "texto", "texto": datos.get_string_from_utf8()})
			elif tipo == 0x2F:
				break
		elif st == 0xF0 or st == 0xF7:
			var l2 := 0
			while pos < hasta:
				var z := b[pos]
				pos += 1
				l2 = (l2 << 7) | (z & 0x7F)
				if (z & 0x80) == 0:
					break
			var d2 := b.slice(pos, mini(pos + l2, hasta))
			pos += l2
			eventos.append({"tick": tick, "tipo": "sysex", "data": d2})
		else:
			var alto := st & 0xF0
			if alto == 0xC0 or alto == 0xD0:
				pos += 1
			else:
				if pos + 1 >= hasta:
					break
				var n1 := b[pos]
				var n2 := b[pos + 1]
				pos += 2
				if alto == 0x90 and n2 > 0:
					eventos.append({"tick": tick, "tipo": "on", "nota": n1, "vel": n2})
				elif alto == 0x80 or (alto == 0x90 and n2 == 0):
					eventos.append({"tick": tick, "tipo": "off", "nota": n1})
	return {"nombre": nombre, "eventos": eventos}


# ───────────────────────────── comunes ─────────────────────────────

## Mapa de tempos: lista de {tick, bpm, seg} con el tiempo acumulado en cada cambio.
static func _mapa_tempos(tempos: Array, resolucion: int, _es_mid: bool) -> Array:
	var lista: Array = []
	var ordenados := tempos.duplicate()
	ordenados.sort_custom(func(a, b): return a.tick < b.tick)
	if ordenados.is_empty() or ordenados[0].tick > 0:
		ordenados.push_front({"tick": 0, "bpm": 120.0})
	var seg := 0.0
	var prev: Dictionary = {}
	for t in ordenados:
		if not prev.is_empty():
			if t.tick == prev.tick:
				# dos tempos en el mismo tick: gana el último
				lista[lista.size() - 1] = {"tick": t.tick, "bpm": t.bpm, "seg": seg}
				prev = t
				continue
			seg += float(t.tick - prev.tick) * 60.0 / (prev.bpm * float(resolucion))
		lista.append({"tick": t.tick, "bpm": t.bpm, "seg": seg})
		prev = t
	return lista


static func _seg(mapa: Array, tick: int, resolucion: int) -> float:
	var lo := 0
	var hi := mapa.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if mapa[mid].tick <= tick:
			lo = mid
		else:
			hi = mid - 1
	var t: Dictionary = mapa[lo]
	return t.seg + float(tick - t.tick) * 60.0 / (t.bpm * float(resolucion))


static func _armar(crudas: Array, estrellas: Array, mapa: Array, resolucion: int, meta: Dictionary, instrumento: String, dificultad: String, es_mid: bool, umbral_ini := -1) -> Dictionary:
	# recorte de sustains cortos (.mid): Clone Hero usa floor(res/3)+1 ticks por defecto
	var umbral := umbral_ini
	if umbral < 0:
		umbral = (resolucion / 3 + 1) if es_mid else 0
	var delay: float = meta.delay

	crudas.sort_custom(func(a, b): return a.tick < b.tick if a.tick != b.tick else a.carril < b.carril)
	var notas: Array = []
	var ultimo_fin := 0.0
	var previos := {}
	for c in crudas:
		var clave: String = str(c.tick) + ":" + str(c.carril) + ":" + str(c.abierta)
		if previos.has(clave):
			continue
		previos[clave] = true
		var largo: int = c.len
		if umbral > 0 and largo <= umbral:
			largo = 0
		var t := _seg(mapa, c.tick, resolucion)
		var dur := 0.0
		if largo > 0:
			dur = _seg(mapa, c.tick + largo, resolucion) - t
		var en_estrella := false
		for e in estrellas:
			if c.tick >= e.tick and c.tick < e.tick + e.len:
				en_estrella = true
				break
		notas.append({"t": t + delay, "carril": c.carril, "dur": dur, "abierta": c.abierta, "estrella": en_estrella, "tick": c.tick})
		ultimo_fin = maxf(ultimo_fin, t + delay + dur)

	var fases: Array = []
	for e in estrellas:
		fases.append({"ini": _seg(mapa, e.tick, resolucion) + delay, "fin": _seg(mapa, e.tick + e.len, resolucion) + delay})

	var duracion := ultimo_fin
	if meta.song_length > 0.0:
		duracion = maxf(duracion, meta.song_length)

	return {
		"ok": notas.size() > 0,
		"error": "" if notas.size() > 0 else "La pista no tiene notas",
		"meta": meta,
		"notas": notas,
		"fases_estrella": fases,
		"duracion": duracion,
		"resolucion": resolucion,
		"instrumento": instrumento,
		"dificultad": dificultad,
		"bpm_inicial": mapa[0].bpm,
		"tempos": mapa.size(),
	}


static func _meta_comun(base: Dictionary, ini: Dictionary) -> Dictionary:
	var m := base.duplicate()
	for k_ini in [["name", "nombre"], ["artist", "artista"], ["album", "album"], ["charter", "charter"], ["frets", "charter"], ["genre", "genero"], ["year", "anio"]]:
		if ini.has(k_ini[0]) and String(ini[k_ini[0]]) != "":
			m[k_ini[1]] = ini[k_ini[0]]
	m["delay"] = float(_val(ini, "delay", "0")) / 1000.0
	m["song_length"] = float(_val(ini, "song_length", "0")) / 1000.0
	m["preview_start_time"] = float(_val(ini, "preview_start_time", "0")) / 1000.0
	m["loading_phrase"] = String(_val(ini, "loading_phrase", ""))
	m["diff_guitar"] = int(_val(ini, "diff_guitar", "-1"))
	return m


static func _val(d: Dictionary, k: String, defecto: String) -> String:
	if d.has(k):
		return String(d[k])
	return defecto


static func _listar(carpeta: String) -> PackedStringArray:
	var d := DirAccess.open(carpeta)
	if d == null:
		return PackedStringArray()
	return d.get_files()


static func _error(msg: String) -> Dictionary:
	return {"ok": false, "error": msg, "notas": [], "meta": {}, "fases_estrella": [], "duracion": 0.0}
