"""
Prepara las imágenes de la marca Master's Gym para la app.

Uso (desde gym-app):  python tool/brand/build_masters.py

Entrada (assets/brand/fuente/, las imágenes originales de la marca):
  logo_horizontal.jpg   logo con mancuerna, puño y texto sobre fondo carbón
  splash.jpg            vertical con foto de gimnasio, logo y lema
  fondo.jpg             fondo de ladrillo con diagonales y logo en marca de agua
  icono.jpg             ícono cuadrado con marco (referencia, no se usa directo)

Salida (assets/brand/):
  logo_horizontal.png   mancuerna + "MASTER'S GYM", transparente
  insignia.png          cuadro redondeado del ícono original (login y registro)
  emblema.png           solo la mancuerna con el puño, transparente
  splash.jpg            pantalla de bienvenida (copia optimizada)
  fondo.jpg             fondo para login/registro sin el logo del centro
  icon_1024.png         ícono completo (Android clásico, iOS, web)
  icon_foreground_1024.png  emblema con margen para el ícono adaptativo de Android
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets" / "brand" / "fuente"
OUT = ROOT / "assets" / "brand"
ICON_BG = (17, 17, 17)


def key_out(rgb: np.ndarray, bg, lo=5.0, hi=16.0) -> np.ndarray:
    """Quita un fondo de color plano: alfa suave según la distancia al color de fondo."""
    f = rgb.astype(float)
    d = np.sqrt(((f - np.array(bg, float)) ** 2).sum(-1))
    a = np.clip((d - lo) / (hi - lo), 0, 1)
    # Recupera el color real de los bordes semitransparentes.
    safe = np.maximum(a, 1e-3)[..., None]
    col = np.clip((f - np.array(bg, float) * (1 - a[..., None])) / safe, 0, 255)
    return np.dstack([col, a * 255]).astype(np.uint8)


def trim(img: Image.Image, pad=8) -> Image.Image:
    box = img.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    x0, y0, x1, y1 = box
    return img.crop((max(0, x0 - pad), max(0, y0 - pad), min(img.width, x1 + pad),
                     min(img.height, y1 + pad)))


def logos():
    rgb = np.asarray(Image.open(SRC / "logo_horizontal.jpg").convert("RGB"))
    bg = tuple(int(v) for v in np.median(rgb[:30].reshape(-1, 3), axis=0))
    rgba = key_out(rgb, bg)
    main = rgba[240:760]  # sin el lema ni "FITNESS APP"
    full = trim(Image.fromarray(main, "RGBA"))
    full.thumbnail((1400, 1400), Image.LANCZOS)
    full.save(OUT / "logo_horizontal.png", optimize=True)

    # El emblema (discos, barra y puño) es simétrico respecto al centro de la barra,
    # pero la "G" del texto queda detrás del disco derecho. Se arma el lado derecho
    # como espejo del izquierdo para separarlo limpio del texto.
    # (Coordenadas en la imagen original de 2000 px; `main` empieza en y = 240.)
    axis2 = 1125  # 2 × 562.5: eje de simetría de la mancuerna
    left_end, right_start, stop = 131, 700, 995
    emb = np.zeros_like(main)
    emb[:, left_end:right_start] = main[:, left_end:right_start]
    for x in range(right_start, stop):
        emb[:, x] = main[:, axis2 - x]
    emblem = trim(Image.fromarray(emb, "RGBA"))
    print("emblema", emblem.size)
    emblem.save(OUT / "emblema.png", optimize=True)

    # Insignia: el cuadro redondeado del ícono original (mancuerna + texto) para el login.
    icon = Image.open(SRC / "icono.jpg").convert("RGB")
    arr = np.asarray(icon).astype(int)
    green = (arr[..., 1] > 120) & (arr[..., 1] > arr[..., 0] + 40)
    ys, xs = np.where(green)
    m = 28  # margen por fuera del marco verde para conservar el brillo
    box = (xs.min() - m, ys.min() - m, xs.max() + m, ys.max() + m)
    badge = icon.crop(box).convert("RGBA")
    radius = int(badge.width * 0.15)
    mask = Image.new("L", badge.size, 0)
    from PIL import ImageDraw
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, badge.width - 1, badge.height - 1), radius, fill=255)
    badge.putalpha(mask.filter(ImageFilter.GaussianBlur(1.5)))
    badge.thumbnail((900, 900), Image.LANCZOS)
    badge.save(OUT / "insignia.png", optimize=True)
    print("insignia", badge.size)
    return emblem


def icons(emblem: Image.Image):
    def on_canvas(scale, bg):
        size = 1024
        canvas = Image.new("RGBA", (size, size), bg)
        e = emblem.copy()
        e.thumbnail((int(size * scale), int(size * scale)), Image.LANCZOS)
        canvas.alpha_composite(e, ((size - e.width) // 2, (size - e.height) // 2))
        return canvas

    on_canvas(0.86, ICON_BG + (255,)).convert("RGB").save(OUT / "icon_1024.png")
    # flutter_launcher_icons ya deja un margen del 16 % por lado; con 0.84 el
    # emblema queda en ~57 % del ícono, dentro de la zona segura (círculo del 66 %).
    on_canvas(0.84, (0, 0, 0, 0)).save(OUT / "icon_foreground_1024.png")


def backgrounds():
    Image.open(SRC / "splash.jpg").convert("RGB").save(OUT / "splash.jpg", quality=86,
                                                        optimize=True, progressive=True)
    img = np.asarray(Image.open(SRC / "fondo.jpg").convert("RGB")).astype(float)
    # Período vertical de las filas de ladrillo en una zona limpia (arriba al centro).
    prof = img[150:800, 300:800].mean(axis=(1, 2))
    prof -= prof.mean()
    ac = np.correlate(prof, prof, "full")[len(prof) - 1:]
    period = int(np.argmax(ac[60:200]) + 60)
    # Tapa el logo del centro con ladrillos de más arriba (mismo patrón).
    y0, y1, x0, x1 = 790, 1190, 0, 1125
    shift = period * int(np.ceil((y1 - y0 + 40) / period))
    patch = img[y0 - shift:y1 - shift, x0:x1].copy()
    region = img[y0:y1, x0:x1]
    # Igualar el tono columna por columna con las filas que rodean el logo, para que
    # los brillos rojo (izquierda) y verde (derecha) sigan donde estaban.
    around = np.concatenate([img[y0 - 50:y0, x0:x1], img[y1:y1 + 50, x0:x1]]).mean(axis=0)
    src = patch.mean(axis=0)
    ratio = ndimage.uniform_filter1d(around, 80, axis=0) / np.maximum(
        ndimage.uniform_filter1d(src, 80, axis=0), 1)
    patch = patch * ratio[None]
    # Máscara: completa sobre el logo (x 60–1060, y 820–1150) y difuminada hacia afuera.
    mask = np.zeros((y1 - y0, x1 - x0))
    mask[25:-35, 50:1075] = 1
    mask = ndimage.gaussian_filter(mask, 10)[..., None]
    img[y0:y1, x0:x1] = region * (1 - mask) + patch * mask
    # Quita el lema de abajo: la app lo muestra como texto, después del formulario.
    ys0, ys1 = 1815, 1935
    src = img[ys0 - 2 * period:ys1 - 2 * period].copy()
    around = np.concatenate([img[ys0 - 30:ys0], img[ys1:ys1 + 30]]).mean(axis=0)
    ratio = ndimage.uniform_filter1d(around, 80, axis=0) / np.maximum(
        ndimage.uniform_filter1d(src.mean(axis=0), 80, axis=0), 1)
    src = src * ratio[None]
    m2 = np.zeros((ys1 - ys0, img.shape[1]))
    m2[15:-15, 10:-10] = 1
    m2 = ndimage.gaussian_filter(m2, 8)[..., None]
    img[ys0:ys1] = img[ys0:ys1] * (1 - m2) + src * m2
    print("periodo ladrillo", period, "desplazamiento", shift)
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(
        OUT / "fondo.jpg", quality=84, optimize=True, progressive=True)


if __name__ == "__main__":
    em = logos()
    icons(em)
    backgrounds()
    print("Listo:", OUT)
