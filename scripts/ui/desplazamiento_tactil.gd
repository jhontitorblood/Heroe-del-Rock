extends Node
## Desplazamiento táctil para listas llenas de botones y tarjetas.
## El ScrollContainer de Godot solo se arrastra si el dedo empieza en una zona libre;
## con esto se arrastra desde cualquier parte (también encima de un personaje o botón),
## con inercia, y el botón que estaba bajo el dedo no se activa al arrastrar.
##
## Uso desde una pantalla:
##   var desliza := DesplazamientoTactil.agregar(self)
##   desliza.registrar(mi_scroll)

const UMBRAL_ARRASTRE := 12.0

var desplazables: Array = []
var toque := {}
var inercia := {}
## Nodo cuyas ventanas emergentes (hijos con MOUSE_FILTER_STOP) bloquean el arrastre de fondo
var raiz: Control


static func agregar(pantalla: Control) -> Node:
	var d: Node = load("res://scripts/ui/desplazamiento_tactil.gd").new()
	d.name = "DesplazamientoTactil"
	d.raiz = pantalla
	pantalla.add_child(d)
	return d


func registrar(sc: ScrollContainer) -> void:
	sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sc.scroll_deadzone = 1000
	desplazables.append(sc)


## ¿El dedo está arrastrando ahora? (para que una fila no cuente el toque como clic)
func arrastrando() -> bool:
	return not toque.is_empty() and bool(toque["mueve"])


func _hay_modal() -> Control:
	if raiz == null:
		return null
	for c in raiz.get_children():
		if c is Control and c.mouse_filter == Control.MOUSE_FILTER_STOP and c.visible and not c.is_queued_for_deletion():
			return c
	return null


func _desplazable_en(pos: Vector2) -> ScrollContainer:
	var modal := _hay_modal()
	for i in range(desplazables.size() - 1, -1, -1):
		var sc = desplazables[i]
		if not is_instance_valid(sc) or not sc.is_visible_in_tree():
			continue
		if modal != null and not modal.is_ancestor_of(sc):
			continue
		if sc.get_global_rect().has_point(pos):
			return sc
	return null


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.index == 0:
		if event.pressed:
			inercia = {}
			var sc := _desplazable_en(event.position)
			toque = {} if sc == null else {"sc": sc, "y0": event.position.y, "v0": sc.scroll_vertical, "mueve": false, "vel": 0.0}
		else:
			if not toque.is_empty() and toque["mueve"] and abs(float(toque["vel"])) > 120.0:
				inercia = {"sc": toque["sc"], "vel": -float(toque["vel"])}
			toque = {}
	elif event is InputEventScreenDrag and event.index == 0 and not toque.is_empty():
		var dy: float = event.position.y - float(toque["y0"])
		if not toque["mueve"] and abs(dy) > UMBRAL_ARRASTRE:
			toque["mueve"] = true
			_cancelar_toque_de_boton()
		if toque["mueve"]:
			var sc: ScrollContainer = toque["sc"]
			if is_instance_valid(sc):
				sc.scroll_vertical = int(float(toque["v0"]) - dy)
			toque["vel"] = event.velocity.y
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
		# Rueda del mouse (al probar en computadora)
		var sc2 := _desplazable_en(event.position)
		if sc2:
			sc2.scroll_vertical += -60 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 60


## Al empezar a arrastrar, el botón que estaba bajo el dedo no debe activarse.
## Godot activa el botón si el puntero sigue "dentro" al soltar, y eso se decide con
## el movimiento: primero se mueve el puntero lejos y luego se suelta allí.
func _cancelar_toque_de_boton() -> void:
	var lejos := Vector2(-5000, -5000)
	var mov := InputEventMouseMotion.new()
	mov.position = lejos
	mov.global_position = lejos
	mov.button_mask = MOUSE_BUTTON_MASK_LEFT
	var suelta := InputEventMouseButton.new()
	suelta.button_index = MOUSE_BUTTON_LEFT
	suelta.pressed = false
	suelta.position = lejos
	suelta.global_position = lejos
	get_viewport().push_input(mov)
	get_viewport().push_input(suelta)


func _process(delta: float) -> void:
	if inercia.is_empty():
		return
	var sc = inercia["sc"]
	if not is_instance_valid(sc):
		inercia = {}
		return
	var v: float = inercia["vel"]
	var antes: int = sc.scroll_vertical
	sc.scroll_vertical = int(antes + v * delta)
	v *= pow(0.04, delta)
	inercia["vel"] = v
	if abs(v) < 30.0 or sc.scroll_vertical == antes:
		inercia = {}
