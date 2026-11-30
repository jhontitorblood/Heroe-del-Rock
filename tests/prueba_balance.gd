extends Node
## Simula combates (IA contra IA) para revisar el balance de Cotoca.
## Uso: godot --headless --path . res://tests/prueba_balance.tscn

const Batalla = preload("res://scripts/core/batalla.gd")

# [nodo, nivel prota, [seguidores base_id:nivel]]
var casos := [
	["c1", 1, []],
	["c2", 2, [["e_hawkins", 1]]],
	["c3", 3, [["e_umbra", 2]]],
	["c4", 4, [["e_rosie", 3]]],
	["c5", 5, [["s_ivy", 4]]],
	["c5", 4, [["e_rosie", 3]]],
	["c6", 6, [["s_ivy", 5]]],
	["c7", 7, [["e_darklordbeer", 6]]],
	["c8", 7, [["l_olivier", 7], ["s_ivy", 6]]],
	["cs", 6, [["s_ivy", 5]]],
	# Warnes: equipo de 3 con seguidores despertados en Cotoca
	["w1", 9, [["l_olivier", 8], ["s_ivy", 8]]],
	["w2", 10, [["l_olivier", 9], ["s_ivy", 9]]],
	["w3", 11, [["l_olivier", 10], ["s_jiujiu", 10]]],
	["w4", 12, [["l_olivier", 11], ["s_jiujiu", 11]]],
	["w5", 13, [["l_olivier", 12], ["s_ambar", 12]]],
	["w6", 14, [["l_olivier", 13], ["s_ambar", 13]]],
	["w7", 15, [["l_olivier", 14], ["s_mandibula", 14]]],
	["w8", 14, [["l_kairon", 14], ["l_olivier", 14]]],
	["ws", 14, [["l_kairon", 13], ["l_olivier", 13]]],
]

func _ready() -> void:
	var solo: String = OS.get_environment("BALANCE_SOLO")
	for c in casos:
		if solo != "" and not String(c[0]).begins_with(solo):
			continue
		var n := Datos.nodo("warnes" if String(c[0]).begins_with("w") else "cotoca", c[0])
		var gan := 0
		var rondas := 0
		var hp_rest := 0.0
		var N := 300
		for i in N:
			var b := Batalla.new()
			b.agregar({"uid": "prota", "base_id": "protagonista_m", "nivel": c[1], "bonus": {"hp": 8, "atk": 0.6, "def": 0.3, "maestria": 2}}, 0)
			var k := 0
			for s in c[2]:
				b.agregar({"uid": "a%d" % k, "base_id": s[0], "nivel": s[1]}, 0)
				k += 1
			var j := 0
			for e in n["enemigos"]:
				b.agregar({"uid": "e%d" % j, "base_id": e, "nivel": n["nivel"], "fuerza": n.get("fuerza", 1.0), "fuerza_hp": n.get("fuerza_hp", 1.0)}, 1)
				j += 1
			var pasos := 0
			var fase2: Dictionary = n.get("segunda_fase", {})
			while pasos < 800:
				if b.resultado() == "victoria" and not fase2.is_empty():
					b.segunda_fase(fase2, int(n["nivel"]))
					b.reiniciar()
					fase2 = {}
				if b.resultado() != "":
					break
				var ev := b.siguiente_turno()
				var aturd := false
				for x in ev:
					if x["t"] in ["aturdido", "salta"]:
						aturd = true
				if b.resultado() != "" or aturd:
					pasos += 1
					continue
				var u = b.actual
				var el := b.ia_elegir(u)
				b.ejecutar(u, el["id"], el["obj"])
				pasos += 1
			if b.resultado() == "victoria":
				gan += 1
				var t := 0.0
				for a in b.lado(0, false):
					t += float(a.hp) / a.hp_max
				hp_rest += t / b.lado(0, false).size()
			rondas += b.ronda
		print("%s %-28s prota nv%d  gana %3d%%  rondas %.1f  vida restante %.0f%%" % [c[0], n["nombre"], c[1], gan * 100 / N, float(rondas) / N, 100.0 * hp_rest / max(1, gan)])
	get_tree().quit()
