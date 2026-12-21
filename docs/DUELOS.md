# Duelos musicales

Si el teléfono tiene canciones de la comunidad, el combate empieza como un **duelo estilo Guitar Hero** en lugar de los golpes por turnos. Si no hay canciones (o eliges el modo clásico), todo funciona como siempre.

## Cómo se juega

- Toca los 5 carriles cuando las notas lleguen a la línea. Acordes = un solo toque en cualquiera de sus carriles. Notas largas: mantén el dedo.
- Cada acierto daña al rival según tu equipo (ataque, ventajas de instrumento, sinergias). Perfecto 100 %, bien 85 %, justo 60 %. El combo sube el daño hasta un +30 %.
- El rival "toca" solo: según su tipo (normal, sublíder, líder, jefe) acierta más o menos notas y golpea a tu equipo.
- Los combos llenan el medidor de las definitivas y de la Banda: los botones de la pantalla siguen funcionando durante el duelo.
- Un tramo dura como máximo 60 s (la parte con más notas). Gana quien tenga más vida, o quien deje al otro en 0 antes.
- Los jefes con segunda fase tienen dos duelos seguidos.
- Modo **Auto**: un bot toca por ti con 70 % de precisión.

## Canciones

Formato Clone Hero: carpeta con `notes.chart` o `notes.mid`, `song.ini` y audio (`.ogg`, `.mp3` o `.wav`; `song.ogg`, o pistas separadas `guitar`, `rhythm`, `drums`, `bass`, `vocals`, `keys`, `backing`).

- **No se pueden usar** `.opus`, `.m4a`, `.flac` ni `.sng`: conviértelas a `.ogg`.
- En *Sala de Ensayo → Duelos musicales* eliges las carpetas de canciones, la dificultad (fácil, medio, difícil, experto) y el modo (duelo o clásico). Pulsa **Buscar canciones**.
- En Android hay que dar **permiso de acceso a todos los archivos** (botón en esa misma pantalla) para leer carpetas fuera de la app.
- Si las notas suenan desfasadas, ajusta la **calibración** (−50/−10/+10/+50 ms) en esa pantalla.

## Archivos

| Archivo | Qué hace |
| --- | --- |
| `scripts/duelo/duelo_chart.gd` | Lee `.chart` y `.mid`, `song.ini` y elige el tramo |
| `scripts/duelo/duelo_biblioteca.gd` | Busca canciones, lee el audio, guarda la lista en caché |
| `scripts/duelo/duelo_motor.gd` | Reglas del duelo (juicio, combo, daño, rival, definitivas) |
| `scripts/duelo/duelo_pista.gd` | Dibujo de la pista, reloj y toques |
| `scripts/duelo/duelo_ui.gd`, `scripts/pantallas/canciones.gd` | Pantalla de ajustes y selector de canciones |
| `scripts/pantallas/combate.gd` | Integra el duelo en el combate existente |
| `data/reglas.json` → `duelo` | Todo el balance (ventanas, daño, precisión del rival...) |

Prueba automática: `godot --headless --path . res://tests/prueba_duelo.tscn`.
