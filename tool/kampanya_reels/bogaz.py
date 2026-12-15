# -*- coding: utf-8 -*-
"""Gercekci arka plan: gokyuzu, karsi kiyi, dalgali deniz ve su alti kesiti (tamamen kodla cizilir)."""
import math, random
from functools import lru_cache
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 1080, 1920


def _gecis(yuk, duraklar):
    y = np.linspace(0, 1, yuk)
    k = [d[0] for d in duraklar]
    g = np.stack([np.interp(y, k, [d[1][i] for d in duraklar]) for i in range(3)], 1)
    return np.repeat(g[:, None, :], W, 1)


def _gurultu(en, boy, hx, hy, tohum):
    r = np.random.RandomState(tohum)
    kucuk = Image.fromarray((r.rand(max(boy // hy, 2), max(en // hx, 2)) * 255).astype(np.uint8))
    return np.asarray(kucuk.resize((en, boy), Image.BICUBIC), np.float32) / 255 - .5


@lru_cache(maxsize=1)
def dalga_dokusu():
    def eksiz(hx, hy, tohum):                       # kenarlari birbirine eklenen gurultu
        en, boy, p = 1024 // hx, 1024 // hy, 3
        k = np.random.RandomState(tohum).rand(boy, en).astype(np.float32)
        k = Image.fromarray((np.pad(k, p, mode="wrap") * 255).astype(np.uint8))
        ox, oy = 1024 / en, 1024 / boy
        b = k.resize((round((en + 2 * p) * ox), round((boy + 2 * p) * oy)), Image.BICUBIC)
        x0, y0 = round(p * ox), round(p * oy)
        return np.asarray(b.crop((x0, y0, x0 + 1024, y0 + 1024)), np.float32) / 255 - .5
    a = eksiz(32, 8, 1) * 1.0 + eksiz(16, 4, 2) * .55
    return a.astype(np.float32)


@lru_cache(maxsize=None)
def gok(ufuk):
    """gokyuzu + bulut + karsi kiyi (ufuk: deniz cizgisi)"""
    g = _gecis(ufuk, [(0, (38, 96, 168)), (.45, (70, 136, 204)), (1, (170, 209, 238))])
    im = Image.fromarray(g.astype(np.uint8), "RGB").convert("RGBA")
    # bulutlar
    bulut = np.clip((_gurultu(W, ufuk, 260, 90, 5) * 1.3 + _gurultu(W, ufuk, 70, 26, 6) * .8
                     + _gurultu(W, ufuk, 18, 9, 7) * .3 - .14) * 2.6, 0, 1)
    bulut *= np.clip(1 - np.abs(np.linspace(0, 1, ufuk) - .42) * 1.7, 0, 1)[:, None]
    kat = Image.new("RGBA", (W, ufuk), (244, 247, 252, 0))
    kat.putalpha(Image.fromarray((bulut * 215).astype(np.uint8)))
    im.alpha_composite(kat)
    d = ImageDraw.Draw(im)
    r = random.Random(11)

    def tepe(x, taban, yuk, faz):
        return taban - yuk * (.62 + .22 * math.sin(x / 190 + faz) + .12 * math.sin(x / 67 + faz * 2)
                              + .05 * math.sin(x / 23))
    # uzak sirt
    d.polygon([(0, ufuk)] + [(x, tepe(x, ufuk, 150, 1.2)) for x in range(0, W + 6, 6)] + [(W, ufuk)],
              fill=(92, 122, 140))
    # yakin sirt ve agaclar
    d.polygon([(0, ufuk)] + [(x, tepe(x, ufuk, 105, 4.1)) for x in range(0, W + 6, 6)] + [(W, ufuk)],
              fill=(44, 74, 52))
    yesil = [(38, 66, 44), (54, 86, 50), (72, 100, 52), (46, 78, 56), (112, 104, 48)]
    for _ in range(1500):
        x = r.uniform(-5, W + 5)
        ust = tepe(x, ufuk, 105, 4.1)
        y = r.uniform(ust, ufuk - 6)
        c = r.uniform(3, 8)
        d.ellipse([x - c, y - c, x + c, y + c * .8], fill=r.choice(yesil))

    def ev(x, y, en, boy):
        d.rectangle([x, y - boy, x + en, y], fill=r.choice([(232, 226, 210), (214, 200, 176), (240, 238, 232), (205, 170, 140)]))
        d.polygon([(x - 2, y - boy), (x + en / 2, y - boy - 7), (x + en + 2, y - boy)], fill=(160, 78, 62))
        for wx in range(int(x) + 3, int(x + en) - 3, 7):
            for wy in range(int(y - boy) + 4, int(y) - 4, 8):
                d.rectangle([wx, wy, wx + 2, wy + 3], fill=(86, 100, 118))
    for _ in range(46):
        x = r.choice([r.uniform(0, 340), r.uniform(640, W)])
        ev(x, r.uniform(ufuk - 62, ufuk - 12), r.uniform(16, 36), r.uniform(14, 28))
    # sahil yapisi: uzun bina ve iki kule
    ev(420, ufuk - 9, 250, 34)
    for x in (410, 668):
        d.rectangle([x, ufuk - 74, x + 22, ufuk - 9], fill=(232, 226, 210))
        d.polygon([(x - 2, ufuk - 74), (x + 11, ufuk - 112), (x + 24, ufuk - 74)], fill=(88, 100, 118))
    # rihtim
    d.rectangle([0, ufuk - 10, W, ufuk], fill=(150, 142, 128))
    d.line([(0, ufuk - 1), (W, ufuk - 1)], fill=(70, 70, 70), width=2)
    return im.filter(ImageFilter.GaussianBlur(.6))


@lru_cache(maxsize=None)
def _harita(ufuk, alt):
    """perspektif dalga koordinatlari"""
    boy = alt - ufuk
    y = np.arange(boy, dtype=np.float32)[:, None]
    x = np.arange(W, dtype=np.float32)[None, :] - W / 2
    olcek = np.clip(250.0 / (y + 62), .62, 3.5)   # ufka yakin sik, onde genis dalga
    u = (x * olcek).astype(np.int32)
    v = (220 * np.log(y + 62) + y * .45).astype(np.int32)
    return u & 1023, np.repeat(v & 1023, W, 1)


def deniz_yuzeyi(ufuk, alt, t):
    taban = _gecis_onbellek(ufuk, alt)
    u, v = _harita(ufuk, alt)
    d = dalga_dokusu()
    a = d[(v + int(t * 38)) & 1023, (u + int(t * 22)) & 1023]
    b = d[(v - int(t * 25) + 311) & 1023, (u - int(t * 31) + 97) & 1023]
    h = a + b
    guc = np.linspace(.45, 1.0, alt - ufuk, dtype=np.float32)[:, None]
    isik = np.clip(h - .24, 0, 1) * 150 * guc            # gok yansimasi
    golge = np.clip(-h - .1, 0, 1) * 48 * guc
    rgb = taban + (isik - golge)[:, :, None] * np.array((.75, .9, 1.0), np.float32) + (h * 26 * guc)[:, :, None]
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")


@lru_cache(maxsize=None)
def _gecis_onbellek(ufuk, alt):
    return _gecis(alt - ufuk, [(0, (96, 142, 182)), (.12, (52, 105, 156)), (.55, (24, 70, 116)),
                               (1, (9, 34, 62))]).astype(np.float32)


@lru_cache(maxsize=None)
def _su_alti_taban(su_y):
    boy = H - su_y
    return Image.fromarray(_gecis(boy, [(0, (44, 128, 148)), (.18, (22, 94, 124)), (.5, (11, 58, 88)),
                                        (1, (4, 24, 42))]).astype(np.uint8), "RGB").convert("RGBA")


def su_alti(img, t, su_y):
    img.paste(_su_alti_taban(su_y), (0, su_y))
    kat = Image.new("RGBA", (W // 4, 130))
    d = ImageDraw.Draw(kat)
    for i, (x0, g) in enumerate([(30, 14), (95, 8), (155, 20), (222, 10)]):
        x = x0 + 9 * math.sin(t * .6 + i * 1.7)
        d.polygon([(x, 0), (x + g, 0), (x + g - 38, 128), (x - 62, 128)], fill=(170, 230, 225, 20))
    kat = kat.resize((W, 520), Image.BILINEAR)
    img.alpha_composite(kat, (0, su_y))
    d = ImageDraw.Draw(img)
    r = random.Random(7)
    for _ in range(18):
        x, y0, c, hiz = r.randrange(W), r.randrange(600), r.choice([3, 4, 6]), r.uniform(30, 80)
        y = su_y + 30 + (y0 - t * hiz) % 600
        d.ellipse([x - c, y - c, x + c, y + c], outline=(120, 180, 190), width=2)


def arka_plan(t, su_y=None, ufuk=700):
    """su_y verilirse: gok + kiyi + uzak deniz + su alti kesiti; yoksa: gok + kiyi + deniz"""
    img = Image.new("RGBA", (W, H))
    if su_y:
        ufuk = su_y - 105
    img.paste(gok(ufuk), (0, 0))
    img.paste(deniz_yuzeyi(ufuk, su_y or H, t), (0, ufuk))
    if su_y:
        su_alti(img, t, su_y)
    return img
