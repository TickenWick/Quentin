"""Genere le theme sombre du Media Nav a partir des images MI d'origine.

Usage : python3 theme.py DOSSIER_IMAGES DOSSIER_SORTIE
Memes noms, memes dimensions : seules les images changent. Les images d'origine
(copyright LG/Renault) ne sont pas dans ce depot.
"""
import colorsys, os, re, sys
import numpy as np
from PIL import Image, ImageDraw, PngImagePlugin
PngImagePlugin.MAX_TEXT_CHUNK = PngImagePlugin.MAX_TEXT_MEMORY = 64 << 20

BG, TILE, BAR, LINE = (13, 17, 23), (26, 33, 43), (20, 26, 34), (58, 70, 86)
WHITE, INK = (244, 246, 248), (13, 17, 23)
# teinte d'origine (degres) -> couleur du theme
ACCENTS = [(0, (248, 113, 113)), (28, (251, 146, 60)), (45, (250, 204, 21)), (75, (163, 230, 53)),
           (120, (74, 222, 128)), (180, (45, 212, 191)), (205, (96, 165, 250)), (300, (192, 132, 252)), (360, (248, 113, 113))]
HOME = {'radio': 180, 'media': 300, 'phone': 205, 'map': 28, 'navi': 0, 'setting': 45, 'smartphone': 205, 'vehicle': 75}


def accent(h):
    return min(ACCENTS, key=lambda a: abs(a[0] - h))[1]


def hue(a):
    """Teinte dominante des pixels colores, ou None si l'image est grise."""
    p = a[(a[..., 3] > 128)][:, :3].astype(float)
    mx, mn = p.max(1), p.min(1)
    p = p[(mx > 90) & (mx - mn > .45 * mx)]
    if len(p) < max(8, a.shape[0] * a.shape[1] * .004):
        return None
    v = [colorsys.rgb_to_hsv(*(c / 255)) for c in p[:: max(1, len(p) // 400)]]
    x = sum(np.exp(2j * np.pi * t[0]) * t[1] for t in v)
    return np.degrees(np.angle(x)) % 360


def ground(name):
    """Fond et coins arrondis (hg, hd, bd, bg) selon la place du bouton."""
    if re.search(r'softkey|list_press|search_results|scrollnumber', name):
        return BAR, None
    if 'fulldown' in name or 'dropdown' in name:
        return TILE, (('top' in name,) * 2 + ('bottom' in name,) * 2)
    if re.search(r'_left_btn', name) and 'direction' not in name and 'surround' not in name and 'arrow' not in name:
        return TILE, (True, False, False, True)
    if re.search(r'_right_btn', name) and 'direction' not in name and 'surround' not in name and 'arrow' not in name:
        return TILE, (False, True, True, False)
    if '_middle_btn' in name:
        return TILE, (False,) * 4
    return TILE, (True,) * 4


def plate(a, fill, corners):
    """Plaque unie dans l'emprise opaque de l'image d'origine."""
    h, w = a.shape[:2]
    ys, xs = np.where(a[..., 3] > 100)
    box = [xs.min(), ys.min(), xs.max(), ys.max()]
    im = Image.new('RGBA', (w * 4, h * 4), fill + (0,))
    d = ImageDraw.Draw(im)
    b4 = [box[0] * 4, box[1] * 4, box[2] * 4 + 3, box[3] * 4 + 3]
    if corners and any(corners):
        d.rounded_rectangle(b4, radius=4 * min(14, h // 5), fill=fill + (255,), corners=corners)
    else:
        d.rectangle(b4, fill=fill + (255,))
    return im.resize((w, h), Image.LANCZOS)


def ink(base, mask, color):
    m = Image.fromarray((np.clip(mask, 0, 1) * 255).astype('uint8'))
    layer = Image.new('RGBA', base.size, color + (255,))
    layer.putalpha(m)
    return Image.alpha_composite(base, layer)


def edge(m):
    m = m.copy()
    m[:5] = m[-5:] = 0
    m[:, :5] = m[:, -5:] = 0
    return m


def button(a, name, normal=None):
    rgb = a[..., :3].astype(float)
    mx, mn = rgb.max(2), rgb.min(2)
    solid = a[..., 3] > 128
    bright = np.median(mx[solid]) > 150
    h = hue(a)
    fill, corners = ground(name)
    m = re.match(r'home_(radio|media|phone|map|navi|setting|smartphone|vehicle)', name)
    if name.startswith('app_icon'):
        m = re.match('(radio)', 'radio')
    if m and a.shape[:2] == (137, 210):
        kind = m.group(1)
        col = accent(HOME[kind])
        mask = np.asarray(Image.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'icones', kind + '.png')).convert('L')) / 255
        if bright:
            return ink(plate(a, col, corners), mask, INK)
        return ink(plate(a, TILE, corners), mask * (.35 if 'disable' in name or name.endswith('_2') else 1), col)
    if re.search(r'softkey_[134]_(\d_)?btn', name) and re.search(r'_([134]|pressed|selected)$', name):
        # onglet actif ou appuye : teinte moyenne, lisible avec un texte blanc
        col = accent(h) if h is not None else (150, 160, 175)
        im = plate(a, tuple(int(b * .55 + c * .45) for b, c in zip(BAR, col)), None)
        ImageDraw.Draw(im).rectangle([0, a.shape[0] - 4, a.shape[1], a.shape[0]], fill=col + (255,))
        return im
    if bright:
        col = accent(h) if h is not None else WHITE
        return ink(plate(a, col, corners), edge((95 - mx) / 70), INK)
    dim = normal is not None
    src = normal if dim else a
    s = src[..., :3].astype(float).min(2)
    mask = edge((s - 135) / 100)
    white = h is None or re.search(r'softkey|dial_num|changekey|popup|keyboard', name)
    return ink(plate(a, fill, corners), mask * (.35 if dim else 1), WHITE if white else accent(h))


def soften(a):
    """Icones et formes transparentes : seules les couleurs vives changent."""
    out = a.copy()
    rgb = a[..., :3].astype(float)
    mx, mn = rgb.max(2), rgb.min(2)
    vif = (mx - mn > .45 * mx) & (mx > 25)
    h = hue(a)
    if h is not None and vif.any():
        out[..., :3][vif] = (np.array(BG) + (np.array(accent(h)) - np.array(BG)) * (mx[vif] / 255)[:, None]).astype('uint8')
    return Image.fromarray(out, 'RGBA')


def lines(a):
    lum = a[..., :3].max(2) / 255.
    k = np.clip(lum * 2, 0, 1)[..., None]
    out = a.copy()
    out[..., :3] = (np.array(BG) * (1 - k) + np.array(LINE) * k).astype('uint8')
    return Image.fromarray(out, 'RGBA')


def panel(a):
    g = a[..., :3].astype(float).mean(2)[..., None]
    out = a.copy()
    out[..., :3] = np.clip(g * np.array([.76, .97, 1.26]), 0, 255).astype('uint8')
    return Image.fromarray(out, 'RGBA')


def flat(a, color):
    out = a.copy()
    out[..., :3] = color
    return Image.fromarray(out, 'RGBA')


KEEP = re.compile(r'caution_icon|call_time_area|direction_(center_)?image|noalbum|apple|android|siri|flag|logo|volume_bar|_ani|authentication')


def make(a, name, folder, load):
    h, w = a.shape[:2]
    cover = (a[..., 3] > 128).mean()
    if KEEP.search(name):
        return soften(a) if re.search('noalbum|bar|time_area', name) else None
    if (w, h) == (800, 480) or name == 'top_bg' or re.search(r'scrollnumber_bg', name):
        return flat(a, BG)
    if re.search(r'(sound|surround)_bar_f', name):
        return flat(a, accent(45))
    if re.search(r'bar_bg', name):
        return flat(a, TILE)
    if 'line' in name:
        return lines(a)
    if re.search(r'popup_.*bg|volume_bg|folder_name|search_type_bg', name):
        return None if a[..., :3][a[..., 3] > 128].mean() > 200 else panel(a)
    # planche de plusieurs etats cote a cote
    for suf in ('_normal', '_0'):
        n = load(name + suf)
        if n is not None and n.shape[0] == h and w > n.shape[1] and w % n.shape[1] == 0:
            out, ow = Image.new('RGBA', (w, h)), n.shape[1]
            for i in range(w // ow):
                part = a[:, i * ow:(i + 1) * ow]
                if (part[..., 3] > 0).any():
                    r = make(part, name + ('_normal', '_pressed', '_disabled', '_selected')[i % 4], folder,
                             lambda k: n if i == 2 and k.endswith('_normal') else None)
                    out.paste(r if r is not None else Image.fromarray(part, 'RGBA'), (i * ow, 0))
            return out
    if cover > .7 and w >= 60 and h >= 40:
        normal = None
        m = re.match(r'(.*)_(disabled?|2)$', name)
        if m:
            normal = next((n for n in (load(m.group(1) + s) for s in ('_normal', '_0')) if n is not None and n.shape == a.shape), None)
        im = button(a, name, normal)
        if re.search(r'surround_center_btn_[02]$', name):
            on = load(name[:-1] + '1')[..., :3].max(2).astype(float)
            im = ink(im, edge((95 - on) / 70) * (.35 if name.endswith('2') else 1), accent(45))
        return im
    return soften(a)


def main(src, dst):
    done = kept = 0
    for root, _, files in os.walk(src):
        if '/MI' not in root:
            continue
        def load(n):
            p = os.path.join(root, n + '.png')
            return np.asarray(Image.open(p).convert('RGBA')) if os.path.exists(p) else None
        for f in sorted(files):
            if not f.endswith('.png'):
                continue
            name = f[:-4]
            a = load(name)
            r = make(a, name, root, load) if (a[..., 3] > 0).any() else None
            if r is None:
                kept += 1
                continue
            mode = Image.open(os.path.join(root, f)).mode
            assert r.size == (a.shape[1], a.shape[0]), f
            if mode == 'RGB':
                b = Image.new('RGBA', r.size, BG + (255,))
                r = Image.alpha_composite(b, r).convert('RGB')
            out = os.path.join(dst, os.path.relpath(root, src))
            os.makedirs(out, exist_ok=True)
            r.save(os.path.join(out, f), optimize=True)
            done += 1
    print(f'{done} images refaites, {kept} laissees telles quelles')


if __name__ == '__main__':
    main(*sys.argv[1:3])
