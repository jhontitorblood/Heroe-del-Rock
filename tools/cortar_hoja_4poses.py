#!/usr/bin/env python3
"""Corta una hoja de 4 poses de ChatGPT en los 4 sprites de un personaje.

La hoja trae, de izquierda a derecha y con fondo transparente:
  1) normal   2) ataque   3) espectral   4) espectral atacando

Salida en assets/personajes/ (mismas medidas que el arte ya integrado):
  pj_<id>_normal.png            1024 x 1024
  pj_<id>_espectral.png         1024 x 1024
  pj_<id>_normal_ataque.png      256 x 256
  pj_<id>_espectral_ataque.png   256 x 256

Uso:
  python3 tools/cortar_hoja_4poses.py <hoja.png> <id> [carpeta_salida]
  python3 tools/cortar_hoja_4poses.py --lote <carpeta_con_hojas> [carpeta_salida]
    (en modo lote el id es el nombre del archivo, p. ej. e_alfiler.png -> e_alfiler)
"""
import os
import sys

import numpy as np
from PIL import Image

GRANDE = 1024      # lienzo de normal y espectral
CHICO = 256        # lienzo de las poses de ataque
ALTO_GRANDE = 1018  # el personaje llena el alto (pies a 2 px del borde inferior)
ANCHO_MAX = 1020
UMBRAL_ALFA = 40    # para encontrar a cada personaje en la hoja
HUECO_MIN = 14      # huecos menores que esto (px) se consideran del mismo personaje


def segmentos(alfa):
    """Devuelve 4 intervalos (x0, x1) de columnas, uno por pose."""
    ocupadas = (alfa > UMBRAL_ALFA).any(axis=0)
    tramos, ini = [], None
    for x, v in enumerate(ocupadas):
        if v and ini is None:
            ini = x
        if not v and ini is not None:
            tramos.append([ini, x])
            ini = None
    if ini is not None:
        tramos.append([ini, len(ocupadas)])
    # une tramos separados por huecos pequeños (p. ej. mástil y cuerpo de la guitarra)
    fusion = []
    for t in tramos:
        if fusion and t[0] - fusion[-1][1] < HUECO_MIN:
            fusion[-1][1] = t[1]
        else:
            fusion.append(t)
    # si sobran, une los de menor hueco; si faltan, avisa
    while len(fusion) > 4:
        huecos = [fusion[i + 1][0] - fusion[i][1] for i in range(len(fusion) - 1)]
        i = int(np.argmin(huecos))
        fusion[i][1] = fusion[i + 1][1]
        del fusion[i + 1]
    return fusion


def recorte(img, x0, x1):
    sub = img.crop((x0, 0, x1, img.height))
    caja = sub.getchannel("A").point(lambda v: 255 if v > 16 else 0).getbbox()
    return sub.crop(caja)


def poner(poza, lienzo, escala, margen_inf):
    w = max(1, round(poza.width * escala))
    h = max(1, round(poza.height * escala))
    redim = poza.resize((w, h), Image.LANCZOS)
    out = Image.new("RGBA", (lienzo, lienzo), (0, 0, 0, 0))
    out.alpha_composite(redim, ((lienzo - w) // 2, lienzo - margen_inf - h))
    return out


def limpiar(img):
    """Quita el ruido casi invisible del canal alfa."""
    a = np.array(img)
    a[..., 3] = np.where(a[..., 3] < 10, 0, a[..., 3])
    a[a[..., 3] == 0, :3] = 0
    return Image.fromarray(a, "RGBA")


def cortar(hoja, pid, salida):
    img = Image.open(hoja).convert("RGBA")
    alfa = np.array(img.getchannel("A"))
    if alfa.min() > 200:
        raise SystemExit(f"{hoja}: la hoja no tiene fondo transparente")
    segs = segmentos(alfa)
    if len(segs) != 4:
        # plan B: cuatro columnas iguales
        q = img.width // 4
        segs = [[i * q, (i + 1) * q] for i in range(4)]
        aviso = " (corte en cuartos iguales: no se hallaron 4 poses separadas)"
    else:
        aviso = ""
    pozas = [recorte(img, x0, x1) for x0, x1 in segs]
    normal, ataque, esp, esp_at = pozas
    esc_n = min(ALTO_GRANDE / normal.height, ANCHO_MAX / normal.width)
    esc_e = min(ALTO_GRANDE / esp.height, ANCHO_MAX / esp.width)
    esc_an = min(esc_n * CHICO / GRANDE, (CHICO - 2) / ataque.width, (CHICO - 1) / ataque.height)
    esc_ae = min(esc_e * CHICO / GRANDE, (CHICO - 2) / esp_at.width, (CHICO - 1) / esp_at.height)
    os.makedirs(salida, exist_ok=True)
    base = os.path.join(salida, f"pj_{pid}_")
    limpiar(poner(normal, GRANDE, esc_n, 2)).save(base + "normal.png")
    limpiar(poner(esp, GRANDE, esc_e, 2)).save(base + "espectral.png")
    limpiar(poner(ataque, CHICO, esc_an, 0)).save(base + "normal_ataque.png")
    limpiar(poner(esp_at, CHICO, esc_ae, 0)).save(base + "espectral_ataque.png")
    print(f"{pid}: {[tuple(s) for s in segs]}{aviso}")


def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        raise SystemExit(1)
    if args[0] == "--lote":
        carpeta = args[1]
        salida = args[2] if len(args) > 2 else "assets/personajes"
        for nombre in sorted(os.listdir(carpeta)):
            if nombre.lower().endswith(".png"):
                cortar(os.path.join(carpeta, nombre), os.path.splitext(nombre)[0], salida)
    else:
        cortar(args[0], args[1], args[2] if len(args) > 2 else "assets/personajes")


if __name__ == "__main__":
    main()
