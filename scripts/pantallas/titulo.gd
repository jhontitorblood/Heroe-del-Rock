extends "res://scripts/pantallas/pantalla.gd"
## Pantalla de inicio: imagen con el nombre del juego (el mensaje para tocar viene en la imagen).
## Tocar en cualquier parte continúa.

var listo := false


func _ready() -> void:
	UI.fondo(self, Datos.textura("escenarios", "esc_inicio"), 0.0)
	var ver := UI.etiqueta("v0.2 · Beta de Cotoca", 16, Color(1, 1, 1, 0.5))
	ver.position = Vector2(16, 12)
	add_child(ver)
	# Evita que el doble toque que saltó el video cuente aquí
	get_tree().create_timer(0.4).timeout.connect(func(): listo = true)


func _gui_input(event: InputEvent) -> void:
	if not listo:
		return
	if event is InputEventScreenTouch and event.pressed:
		listo = false
		_comenzar()


func _comenzar() -> void:
	if not Estado.hay_partida():
		Estado.ir("creacion")
		return
	var capa := UI.capa_modal(self)
	var v := UI.centrado(capa, 560)
	v.add_child(UI.etiqueta("Héroe del Rock", 32, UI.ORO))
	v.add_child(UI.boton("Cargar partida", func(): _elegir_partida(capa), Vector2(0, 72)))
	v.add_child(UI.boton("Nueva partida", func():
		capa.queue_free()
		Estado.ir("creacion"), Vector2(0, 72)))


func _elegir_partida(capa_anterior: Control) -> void:
	capa_anterior.queue_free()
	var capa := UI.capa_modal(self)
	var v := UI.centrado(capa, 640)
	v.add_child(UI.etiqueta("Cargar partida", 30, UI.ORO))
	for p in Estado.listar_partidas():
		v.add_child(UI.boton("%s · nivel %d" % [p["nombre"], p["nivel"]], func():
			if Estado.cargar(p["id"]):
				Estado.ir("centro")
			else:
				UI.aviso(self, "Error", "No se pudo leer esa partida."), Vector2(0, 72)))
	v.add_child(UI.boton("Volver", func():
		capa.queue_free()
		_comenzar(), Vector2(220, 64)))
