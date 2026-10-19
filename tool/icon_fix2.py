# -*- coding: utf-8 -*-
"""icon_fix2.py — 渐变感知修补，重生成五档 ic_launcher + ic_notification

输入: tool/orig/prepatch_<d>.png （git 70bd67e 渐变底+旧字形）
基准: android/app/src/main/res/mipmap-<d>/ic_launcher.png （当前平色补丁版，字形位置已被用户认可）
输出: 覆盖五档 ic_launcher.png；另生成五档 ic_notification.png（白色字形剪影+留白，透明底）

方法（与 icon_fix.py 的区别——不再用平色 base_color 填 bbox，那会在渐变底上留可见色块）:
  1. 白色掩码取字形（四角不透明白块用连通域剔除）；
  2. 旧字形区用「二次曲面拟合 + Jacobi 平滑」做渐变感知修补（洞与周围渐变无缝衔接）；
  3. 字形层按基准位置平移粘贴，用 (C-Cbg)/(255-Cbg) 软 alpha 保留抗锯齿。
"""
import os
from collections import deque

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ORIG = os.path.join(ROOT, "tool", "orig")
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
DENSITIES = ["mdpi", "hdpi", "xhdpi", "xxhdpi", "xxxhdpi"]


def white_mask(arr):
    """白色掩码: a>32 且 r,g,b>232 且 max-min<18；剔除贴边连通块（四角不透明白）。"""
    rgb = arr[:, :, :3].astype(np.int32)
    a = arr[:, :, 3].astype(np.int32)
    mx = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    m = (a > 32) & (rgb[:, :, 0] > 232) & (rgb[:, :, 1] > 232) & (rgb[:, :, 2] > 232) & ((mx - mn) < 18)
    return drop_edge_components(m)


def drop_edge_components(m):
    """丢弃与图像边界连通的白色块（即四角不透明白）。"""
    h, w = m.shape
    reach = np.zeros_like(m)
    reach[0, :] |= m[0, :]
    reach[-1, :] |= m[-1, :]
    reach[:, 0] |= m[:, 0]
    reach[:, -1] |= m[:, -1]
    while True:
        grow = reach.copy()
        grow[1:, :] |= reach[:-1, :]
        grow[:-1, :] |= reach[1:, :]
        grow[:, 1:] |= reach[:, :-1]
        grow[:, :-1] |= reach[:, 1:]
        grow &= m
        if np.array_equal(grow, reach):
            return m & ~reach
        reach = grow


def dilate(m, k):
    out = m.copy()
    for _ in range(k):
        g = out.copy()
        g[1:, :] |= out[:-1, :]
        g[:-1, :] |= out[1:, :]
        g[:, 1:] |= out[:, :-1]
        g[:, :-1] |= out[:, 1:]
        out = g
    return out


def bbox_center(m):
    ys, xs = np.nonzero(m)
    return ((xs.min() + xs.max()) / 2.0, (ys.min() + ys.max()) / 2.0)


def inpaint_bg(rgb, region, fit_support):
    """渐变感知修补: 对 region 内像素做二次曲面拟合填充 + Jacobi 平滑。
    fit_support: 参与拟合的背景像素（排除字形与不透明白角）。"""
    h, w, _ = rgb.shape
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float64)
    basis = np.stack([np.ones((h, w)), xs, ys, xs * xs, ys * ys, xs * ys], axis=-1)
    A = basis[fit_support]           # (N,6)
    out = rgb.astype(np.float64).copy()
    for c in range(3):
        b = rgb[:, :, c][fit_support]
        coef, *_ = np.linalg.lstsq(A, b, rcond=None)
        fitted = basis @ coef
        out[:, :, c] = np.where(region, fitted, out[:, :, c])
    # Jacobi 平滑: 消除拟合面与真实边界的微小台阶
    for _ in range(300):
        avg = np.empty_like(out)
        avg[1:-1, 1:-1] = (
            out[:-2, 1:-1] + out[2:, 1:-1] + out[1:-1, :-2] + out[1:-1, 2:]
        ) / 4.0
        avg[0] = out[0]
        avg[-1] = out[-1]
        avg[:, 0] = out[:, 0]
        avg[:, -1] = out[:, -1]
        out = np.where(region[:, :, None], avg, out)
    return out


def artwork_alpha(pre, clean):
    """字形覆盖度: (C-Cbg)/(255-Cbg) 取三通道最大，0~1。"""
    num = pre[:, :, :3].astype(np.float64) - clean
    den = 255.0 - clean
    a = np.where(den > 8.0, num / np.maximum(den, 1e-6), 0.0)
    return np.clip(a.max(axis=2), 0.0, 1.0)


def shift_array(a, dx, dy):
    out = np.zeros_like(a)
    h, w = a.shape
    xs0, xs1 = max(0, dx), min(w, w + dx)
    ys0, ys1 = max(0, dy), min(h, h + dy)
    out[ys0:ys1, xs0:xs1] = a[ys0 - dy:ys1 - dy, xs0 - dx:xs1 - dx]
    return out


def build_one(d):
    pre = np.array(Image.open(os.path.join(ORIG, "prepatch_%s.png" % d)).convert("RGBA"))
    cur = np.array(Image.open(os.path.join(RES, "mipmap-%s" % d, "ic_launcher.png")).convert("RGBA"))
    h, w = pre.shape[:2]

    mask_pre = white_mask(pre)
    mask_cur = white_mask(cur)
    cx_pre, cy_pre = bbox_center(mask_pre)
    cx_cur, cy_cur = bbox_center(mask_cur)
    dx = int(round(cx_cur - cx_pre))
    dy = int(round(cy_cur - cy_pre))
    print("  %s: shift=(%d,%d) pre_center=(%.1f,%.1f) cur_center=(%.1f,%.1f)" % (
        d, dx, dy, cx_pre, cy_pre, cx_cur, cy_cur))

    region = dilate(mask_pre, 3)
    opaque = pre[:, :, 3] > 200
    fit_support = opaque & ~dilate(mask_pre, 6)

    clean = inpaint_bg(pre[:, :, :3].astype(np.float64), region, fit_support)
    alpha = artwork_alpha(pre, clean) * dilate(mask_pre, 3)

    sa = shift_array(alpha, dx, dy)
    out = clean * (1.0 - sa[:, :, None]) + 255.0 * sa[:, :, None]
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = np.clip(out, 0, 255).astype(np.uint8)
    rgba[:, :, 3] = pre[:, :, 3]           # 保留原 alpha（四角不透明白/圆角）
    Image.fromarray(rgba, "RGBA").save(os.path.join(RES, "mipmap-%s" % d, "ic_launcher.png"))

    # 通知小图标: 白色字形剪影 + 四周留白（Android 小图标安全区），透明底
    ys, xs = np.nonzero(sa > 0.35)
    if len(xs) == 0:
        raise RuntimeError("empty artwork in " + d)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    crop = Image.fromarray((sa[y0:y1, x0:x1] * 255).astype(np.uint8), "L")
    inner = int(round(w * 0.70))
    scale = min(inner / crop.width, inner / crop.height)
    nw, nh = max(1, int(round(crop.width * scale))), max(1, int(round(crop.height * scale)))
    crop = crop.resize((nw, nh), Image.LANCZOS)
    icon = Image.new("LA", (w, h), (255, 0))
    icon.paste((255, 255), ((w - nw) // 2, (h - nh) // 2), crop)
    icon.save(os.path.join(RES, "mipmap-%s" % d, "ic_notification.png"))
    print("  %s: ic_notification %dx%d content %dx%d" % (d, w, h, nw, nh))


if __name__ == "__main__":
    for d in DENSITIES:
        build_one(d)
    print("done")
