# Arte del juego: nombres y medidas

Todas las imágenes actuales son **provisionales**. Para poner el arte final, reemplaza cada archivo por otro PNG con **el mismo nombre y la misma medida**. El código no cambia.

`tools/generar_placeholders.py` no sobrescribe una imagen que ya sea arte final.

## Entrada del juego

| Archivo | Uso | Formato y medida |
| --- | --- | --- |
| `assets/video/intro.ogv` | Video al abrir la app (se salta tocando 2 veces) | **Ogg Theora (.ogv)**, horizontal, 1280 × 720 |
| `assets/escenarios/esc_inicio.png` | Pantalla de inicio con el nombre del juego y el mensaje para tocar (el juego no agrega texto) | PNG, 1280 × 720 |
| `assets/escenarios/esc_seleccion.png` | Fondo de la selección de personaje | PNG, 1280 × 720 |
| `assets/personajes/seleccion_protagonista_m.png` | Imagen fija del protagonista masculino en la selección | PNG transparente, 512 × 512 |
| `assets/personajes/seleccion_protagonista_f.png` | Imagen fija de la protagonista femenina en la selección | PNG transparente, 512 × 512 |
| `assets/animaciones/protagonista_m_rock/0001.png`, `0002.png`, ... | Animación "señal de rock" masculina (reemplaza al GIF) | Cuadros PNG numerados, 512 × 512 |
| `assets/animaciones/protagonista_f_rock/0001.png`, `0002.png`, ... | Animación "señal de rock" femenina | Cuadros PNG numerados, 512 × 512 |

**Video:** si tu video es .mp4, conviértelo a .ogv. Con ffmpeg:
`ffmpeg -i video.mp4 -c:v libtheora -q:v 7 -c:a libvorbis -q:a 5 intro.ogv`

**GIF → cuadros:** Godot no reproduce GIF. Sepáralo en cuadros (por ejemplo en ezgif.com, opción "Split GIF"), renómbralos `0001.png`, `0002.png`, ... y súbelos a la carpeta. Se reproducen a 12 cuadros por segundo; puedes subir la cantidad de cuadros que quieras. Borra los cuadros de ejemplo que sobren.

Las imágenes fijas de selección también se usan en el menú principal mientras el jugador no elija una foto propia.

## Menú principal

| Archivo | Uso | Medida |
| --- | --- | --- |
| `assets/escenarios/esc_menu_principal.png` | Fondo del menú principal. Incluye el logo: el perfil va debajo del logo (sobre la calavera) y las opciones sobre la zona oscura del callejón | PNG, **2520 × 1440** con zona segura (o 16:9) |

El texto del menú usa la tipografía **Bangers** (`assets/fuentes/Bangers-Regular.ttf`, licencia libre SIL OFL, ver `OFL-Bangers.txt`). Si mueves el logo o la zona oscura en tu imagen, las posiciones se ajustan en `scripts/pantallas/centro.gd`.

**Imágenes con margen extra (recomendado):** si un fondo mide **2520 × 1440**, el juego lo usa en modo "zona segura": la imagen llena la pantalla de cualquier celular o tablet sin deformarse ni dejar bordes, y solo se recorta parte del margen. Lo importante (logos, personajes, zonas donde va texto) debe ir dentro de la zona segura central de **1920 × 1080** (300 px de margen a los lados, 180 px arriba y abajo). Guía: [`plantilla_zona_segura.png`](plantilla_zona_segura.png). Las posiciones del menú y de los mapas se expresan en coordenadas de 1280 × 720 **sobre la zona segura**.

**Imágenes 16:9 normales:** el menú y los mapas se dibujan sobre un lienzo de 1280 × 720 que se escala junto con la imagen, así que el texto queda siempre sobre la misma parte del arte en cualquier celular. En pantallas más alargadas que 16:9, los costados se rellenan con la misma imagen muy oscurecida. Las posiciones de los nodos en `data/territorios.json` están en coordenadas de 1280 × 720 sobre la imagen del mapa.

## Personajes en combate — `assets/personajes/` — 256 × 256 px, fondo transparente

Cada personaje tiene cuatro imágenes:

- `pj_<id>_normal.png`: su apariencia normal (como enemigo).
- `pj_<id>_espectral.png`: su apariencia espectral (como seguidor). Debe conservar la identidad del personaje.
- `pj_<id>_normal_ataque.png`: pose de ataque; se muestra solo mientras dura su golpe.
- `pj_<id>_espectral_ataque.png`: pose de ataque en su versión espectral.

Si subes solo la imagen normal, `tools/generar_placeholders.py` crea a partir de ella las otras tres como provisionales (espectral con filtro azul y ataque inclinado con líneas de velocidad), hasta que subas las definitivas. Si falta la imagen de ataque, el personaje ataca con su imagen normal.

Dibuja a los personajes **mirando a la derecha**: el juego voltea a los enemigos para que miren hacia tu equipo. Si un dibujo mira a la izquierda, agrega `"mira": "izquierda"` a ese personaje en `data/personajes.json` y el juego lo voltea al revés (como Sonso de Cotoca).
En combate se muestran sin recuadro, con la sombra bajo los pies: deja los pies cerca del borde inferior de la imagen.

| id | Personaje |
| --- | --- |
| `protagonista_m` | Protagonista masculino |
| `protagonista_f` | Protagonista femenina |
| `e_hawkins` | 01 · J. Hawkins (guitarrista, guitarra eléctrica) |
| `e_lokillo` | 02 · P. Lokillo (tamborilero) |
| `e_umbra` | 02 · R. Umbra (vocalista) |
| `e_rosie` | 03 · R. Rosie (bajista) |
| `e_idarkness` | 03 · P. IDarkness (guitarrista, guitarra acústica) |
| `s_ivy` | 04 · R. Ivy (sublíder, vocalista) |
| `e_miguel` | 04 · R. Miguel (laudista) |
| `e_darklordbeer` | 05 · P. DarkLordBeer (clarinetista) |
| `e_tulio` | 05 · Tulio (maraquero, maracas) |
| `s_jiujiu` | 06 · JiuJiu (sublíder, tecladista) |
| `e_sam` | 06 · R. Sam (bajista) |
| `e_herlanx` | 06 · P. Herlanx (tecladista, sintetizador) |
| `e_peluca` | 07 · P. Peluca (baterista) |
| `e_wendys` | 07 · P. Wendys (corista) |
| `e_tayuya` | Secreto · R. Tayuya (flautista) |
| `e_inumaki` | Secreto · R. Inumaki (orador, voz) |
| `e_cuerdero` | Cuerdero de la Laguna (guitarrista, sin uso en el mapa) |
| `e_cantor` | Cantor del Taquirari (vocalista, sin uso en el mapa) |
| `l_olivier` | 07 · P. Olivier (líder, vocalista) |
| `j_dario` | 08 · P. Dario (jefe, marimbista) |
| `j_dario_forjador` | 08 · Dario el Forjador, segunda fase del jefe (solo normal y ataque: no tiene versión espectral porque no se despierta) |

### Hoja de 4 poses → los 4 sprites

Los personajes de Yapacaní salen de una hoja de ChatGPT con fondo transparente y 4 poses de izquierda a derecha (normal, ataque, espectral, espectral atacando). `tools/cortar_hoja_4poses.py` la corta y deja los cuatro archivos con las medidas de arriba (normal y espectral 1024 × 1024 con los pies abajo; ataques 256 × 256 con la misma escala):

```
python3 tools/cortar_hoja_4poses.py hoja.png e_alfiler            # un personaje
python3 tools/cortar_hoja_4poses.py --lote carpeta_de_hojas       # el nombre del archivo es el id
```

Cada zona tiene su color de aura espectral: Cotoca celeste, Warnes amarillo, Montero naranja (fuego), Portachuelo violeta y Yapacaní **rosa neón**. El sello de Yapacaní (Los Cambas Punk): pañuelo a cuadros verde y blanco en el brazo, parche rosa con flor de toborochi, imperdibles y tachas.

Yapacaní (31 personajes, banda "Los Cambas Punk", género punk) ya tiene mapa y 12 nodos en `data/territorios.json` (Portachuelo es igual): del 01 al 11 en el orden del mapa (04 y 08 sublíderes, 10 líder, 11 jefe) y el "???" es el secreto. Se abre al vencer a Raven; el secreto lo abre Matraca (racha de 11 días) y un sublíder de Yapacaní abre el secreto de Portachuelo.

## Escenarios — `assets/escenarios/` — 1280 × 720 px

| Archivo | Uso |
| --- | --- |
| `esc_centro_mando.png` | Fondo de Escuadrón, Equipo, Archivo y Tareas reales |
| `esc_centro_mando.png` | Misiones, Escuadrón, Equipo, Archivo y Sala de Ensayo (guitarra) |
| `esc_cotoca_pueblo.png` | Combates en el pueblo |
| `esc_cotoca_laguna.png` | Combates en la laguna |
| `esc_cotoca_curiche.png` | Combates en el curiche |
| `esc_cotoca_jichi.png` | Combate contra el Jichi |
| `esc_warnes_calles.png`, `_galpon`, `_escenario`, `_monte` | Combates de Warnes (arte final, 1672 × 941) |
| `esc_montero_calles.png`, `_ingenio`, `_escenario`, `_canaveral` | Combates de Montero (arte final, 1672 × 941) |
| `esc_portachuelo_calles.png`, `_plaza`, `_catedral`, `_escenario`, `_cielo` | Combates de Portachuelo (arte final, 1672 × 941) |
| `esc_yapacani_calles.png`, `_mercado`, `_galpon`, `_escenario`, `_carretera`, `_monte` | Combates de Yapacaní (arte final, 1672 × 941) |

Los fondos de combate de las cinco zonas ya son arte final (16:9, 1672 × 941, mismo estilo que Cotoca): horizonte alto, suelo amplio y despejado en las tres cuartas partes de abajo y colores apagados. Siguen sin la marca `origen`, así que `tools/generar_placeholders.py` no los toca.

## Mapas — `assets/mapas/` — 1280 × 720 px

| Archivo | Uso |
| --- | --- |
| `mapa_santa_cruz.png` | Mapa de campaña de Santa Cruz, **2520 × 1440** con zona segura: Yapacaní, Portachuelo, Montero, Warnes, Cotoca y la capital. El espacio vacío de la izquierda lleva el panel de información |
| `mapa_cotoca.png` | Mapa de la zona Cotoca, **2520 × 1440** con zona segura. Marcadores 01–08 = misiones en orden, 09 = zona secreta |
| `mapa_yapacani.png` | Mapa de la zona Yapacaní, **2520 × 1440** con zona segura. Marcadores 01–11 = combates en orden (04 y 08 sublíderes, 10 líder, 11 jefe), ??? = zona secreta. `pos` de cada nodo = píxel × 2/3 − (200, 120) |

## Íconos de los puntos del mapa — `assets/ui/` — 256 × 256 px, fondo transparente

Las tres púas (`icono_bloqueado`, `icono_desbloqueado`, `icono_vencido`) y los cinco `tipo_*` (128 × 128) ya son arte final.

| Archivo | Cuándo se muestra |
| --- | --- |
| `icono_bloqueado.png` | El punto todavía no se puede jugar |
| `icono_desbloqueado.png` | El punto se puede jugar (late suavemente) |
| `icono_vencido.png` | El punto ya fue vencido |

Los íconos tapan los marcadores dibujados en el mapa. Las posiciones de cada punto están en `data/territorios.json` (coordenadas 1280 × 720 sobre la zona segura del mapa). Si mueves un marcador en el dibujo, avísame o cambia ahí su `pos`.

## Íconos de tipo de instrumento — `assets/ui/` — 128 × 128 px, fondo transparente

Ícono plano de un color por tipo. Se muestra junto al nombre en combate, en la barra de turnos, en el mapa, el Despertar, Escuadrón, Archivo y Equipo.

| Archivo | Tipo | Color |
| --- | --- | --- |
| `tipo_cordofono.png` | De cuerda | Rojo |
| `tipo_aerofono.png` | De viento | Verde |
| `tipo_membranofono.png` | De membrana | Naranja |
| `tipo_idiofono.png` | De cuerpo | Morado |
| `tipo_electrofono.png` | Eléctricos/Digitales | Celeste |

Los colores están en `data/familias.json`.

## Ícono de la app

`icon.png` — 192 × 192 px.

## Sonidos de combate — `assets/sonidos/`

Los sonidos actuales son **provisionales**, creados por código con `tools/generar_sonidos.py`. Para cambiar uno, sube tu archivo con el **mismo nombre** en `.ogg`, `.wav` o `.mp3`. Si hay un `.ogg` o `.mp3`, el juego lo usa en lugar del `.wav` provisional. Son sonidos cortos de 0,5 a 1,5 segundos.

**Al atacar** (solo con habilidades que hacen daño). El juego busca en este orden: sonido propio del personaje, de su clase o de su tipo de instrumento.

| Archivo | Cuándo suena |
| --- | --- |
| `ataque_guitarrista` | Guitarra eléctrica con distorsión |
| `ataque_bajista` | Bajo eléctrico |
| `ataque_vocalista` | Grito rockero |
| `ataque_corista` | Coro |
| `ataque_tecladista` | Sintetizador |
| `ataque_vientista` | Flauta / quena (clase Flautista) |
| `ataque_clarinetista` | Clarinete |
| `ataque_violinista` | Violín |
| `ataque_charanguista` | Charango |
| `ataque_laudista` | Laúd |
| `ataque_baterista` | Redoble de batería |
| `ataque_tamborilero` | Redoble de tambor |
| `ataque_marimbista` | Marimba |
| `ataque_maraquero` | Maracas |
| `ataque_orador` | Voz grave que proclama |
| `ataque_<id>` | Sonido propio de un personaje (por ejemplo `ataque_j_dario`), si lo subes |
| `ataque_cordofono`, `ataque_membranofono`, `ataque_aerofono`, `ataque_electrofono`, `ataque_idiofono` | Respaldo por tipo de instrumento si la clase no tiene sonido |

**Al recibir el golpe**

| Archivo | Cuándo suena |
| --- | --- |
| `golpe` | El rival recibe un ataque (una vez por ataque, aunque alcance a varios) |
| `golpe_fuerte` | El rival recibe una definitiva |

## Música — `assets/musica/`

| Archivo | Dónde suena |
| --- | --- |
| `musica_menu.ogg` | Música de los menús ("Last Lap Hero"): todas las pantallas (menús, campaña y mapas). Se repite sola y no se reinicia al pasar de una pantalla a otra. Se apaga con un desvanecido solo en el video de intro y en el combate |

| `musica_batalla_cotoca.ogg` | Música de las batallas de Cotoca ("Last Note Standing"). Empieza en el segundo 10 y, si termina, vuelve al segundo 10. No suena en el secreto de la Laguna Escondida. Cada zona elige su música de batalla en `data/territorios.json` (`musica_batalla` y `musica_batalla_inicio`) |
| `musica_batalla_warnes.ogg` | Música de las batallas de Warnes. Empieza en el segundo 0 y, si termina, vuelve a ese segundo. Se configura en `data/territorios.json` (`musica_batalla`) |
| `musica_batalla_montero.ogg` | Música de las batallas de Montero. Empieza en el segundo 4 y, si termina, vuelve a ese segundo. Se configura en `data/territorios.json` (`musica_batalla`) |
| `musica_batalla_portachuelo.ogg` | Música de las batallas de Portachuelo ("Midnight in Portachuelo"). Empieza en el segundo 0 y, si termina, vuelve a ese segundo. Se configura en `data/territorios.json` (`musica_batalla`) |
| `musica_batalla_yapacani.ogg` | Música de las batallas de Yapacaní ("Venom on the Highway", con voz y letra en inglés sobre la gente tóxica de la ciudad; 143 BPM). Empieza en el segundo 13 (donde entra el primer verso, saltando la intro hablada) y, si termina, vuelve a ese segundo. Se configura en `data/territorios.json` (`musica_batalla` y `musica_batalla_inicio`) |

Para cambiarla, sube otra canción con el mismo nombre (`musica_menu.ogg`). El volumen y el encendido de la música y de los efectos se ajustan en **SONIDO** del menú principal y se guardan aparte de la partida.

## Íconos de misiones — `assets/ui/mis_*.png`

Medallones de arte final (128×128, fondo transparente, mismo estilo que las púas del mapa): `mis_ejercicio`, `mis_practica`, `mis_casa`, `mis_trabajo` (tipos de tarea real), `mis_agua`, `mis_pausa` (micro-órdenes), `mis_enfoque`, `mis_reto` y `mis_hecha`. Siguen sin la marca `origen`, así que `tools/generar_placeholders.py` no los sobrescribe. Se reemplazan subiendo un PNG con el mismo nombre.
