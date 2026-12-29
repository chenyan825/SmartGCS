#!/usr/bin/env python3
"""SmartGCS Automated Demo Video & README Animated WebP Pipeline.

Inspired by Charmbracelet VHS (scriptable capture) + Screen Studio (smooth zoom/pan,
click ripples, frosted stage & captions) + GitHub README best practices (24-bit
Animated WebP for auto-looping inline previews + 1080p H.264 MP4 for Releases/PRs).

Usage:
  # Compose MP4 + WebP loops from already-captured frames directory:
  python custom/tools/record_demo_video.py --compose-only --frames-dir <dir> --out-dir custom/docs/media
"""
from __future__ import annotations

import argparse
import math
import subprocess
import sys
import tempfile
import time
import wave
from pathlib import Path
from typing import Callable, Optional

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

DEFAULT_LOGO_PATH = Path(__file__).resolve().parents[1] / "res" / "icons" / "SmartGCS.png"

FONT_BOLD_CANDIDATES = [
    r"C:\Windows\Fonts\msyhbd.ttc",
    r"C:\Windows\Fonts\Dengb.ttf",
    r"C:\Windows\Fonts\simhei.ttf",
]
FONT_REG_CANDIDATES = [
    r"C:\Windows\Fonts\msyh.ttc",
    r"C:\Windows\Fonts\Deng.ttf",
    r"C:\Windows\Fonts\segoeui.ttf",
]
FONT_MONO_CANDIDATES = [
    r"C:\Windows\Fonts\consolab.ttf",
    r"C:\Windows\Fonts\consola.ttf",
]


def load_font(candidates: list[str], size: int) -> ImageFont.FreeTypeFont:
    for p in candidates:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def ease_in_out_cubic(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return 4 * t * t * t if t < 0.5 else 1 - pow(-2 * t + 2, 3) / 2


def ease_out_expo(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return 1.0 if t == 1.0 else 1.0 - pow(2.0, -10.0 * t)


def ease_out_cubic(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return 1.0 - pow(1.0 - t, 3.0)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def build_stage_bg(W: int, H: int) -> Image.Image:
    """Create a rich obsidian slate background with subtle cyan/violet ambient orbs."""
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    nx = xx / max(1.0, W - 1)
    ny = yy / max(1.0, H - 1)

    # Base diagonal slate gradient
    r = 7.0 + 9.0 * (0.35 * nx + 0.65 * ny)
    g = 11.0 + 13.0 * (0.35 * nx + 0.65 * ny)
    b = 22.0 + 21.0 * (0.35 * nx + 0.65 * ny)

    # Cyan glow (top-left)
    d1 = ((nx - 0.14) / 0.42) ** 2 + ((ny - 0.12) / 0.52) ** 2
    g1 = np.exp(-d1 * 1.9) * 0.22
    r += 11.0 * g1
    g += 180.0 * g1
    b += 211.0 * g1

    # Violet AI glow (bottom-right)
    d2 = ((nx - 0.87) / 0.40) ** 2 + ((ny - 0.84) / 0.50) ** 2
    g2 = np.exp(-d2 * 1.9) * 0.20
    r += 139.0 * g2
    g += 92.0 * g2
    b += 246.0 * g2

    # Soft cyan whisper behind center bottom
    d3 = ((nx - 0.50) / 0.48) ** 2 + ((ny - 0.96) / 0.25) ** 2
    g3 = np.exp(-d3 * 2.2) * 0.08
    r += 16.0 * g3
    g += 140.0 * g3
    b += 190.0 * g3

    arr = np.stack([r, g, b], axis=-1)
    # Subtle micro-dither removes 8-bit banding on dark slate gradients
    rng = np.random.default_rng(42)
    arr = arr + rng.uniform(-1.0, 1.0, size=arr.shape).astype(np.float32)
    arr = np.clip(arr, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, mode="RGB")


def make_cursor_sprite(scale: float = 1.0) -> Image.Image:
    """Clean modern high-DPI vector pointer sprite."""
    s = int(round(48 * scale))
    img = Image.new("RGBA", (s * 2, s * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pts = [
        (0.18, 0.12),
        (0.18, 0.82),
        (0.36, 0.65),
        (0.50, 0.90),
        (0.61, 0.84),
        (0.47, 0.59),
        (0.71, 0.58),
    ]
    p_sh = [(x * s + 3 * scale, y * s + 5 * scale) for x, y in pts]
    p_fg = [(x * s, y * s) for x, y in pts]
    d.polygon(p_sh, fill=(0, 0, 0, 125))
    img = img.filter(ImageFilter.GaussianBlur(radius=2.2 * scale))
    d = ImageDraw.Draw(img)
    d.polygon(p_fg, fill=(255, 255, 255, 255), outline=(15, 23, 42, 240))
    return img


class StageRenderer:
    def __init__(self, W: int, H: int, fps: int = 30, logo_path: Optional[Path] = DEFAULT_LOGO_PATH):
        self.W = W
        self.H = H
        self.fps = fps
        self.scale = W / 1920.0
        self.bg = build_stage_bg(W, H)
        self.font_title = load_font(FONT_BOLD_CANDIDATES, int(round(68 * self.scale)))
        self.font_sub = load_font(FONT_REG_CANDIDATES, int(round(27 * self.scale)))
        self.font_pill = load_font(FONT_BOLD_CANDIDATES, int(round(22 * self.scale)))
        self.font_cap = load_font(FONT_BOLD_CANDIDATES, int(round(21 * self.scale)))
        self.font_tag = load_font(FONT_BOLD_CANDIDATES, int(round(16 * self.scale)))
        self.font_mono = load_font(FONT_MONO_CANDIDATES, int(round(19 * self.scale)))
        self.font_wm = load_font(FONT_BOLD_CANDIDATES, int(round(19 * self.scale)))
        self.cursor_sprite = make_cursor_sprite(max(0.6, self.scale))
        self.hotspot = (int(round(0.18 * 48 * max(0.6, self.scale))), int(round(0.12 * 48 * max(0.6, self.scale))))
        self.logo_raw: Optional[Image.Image] = None
        if logo_path and logo_path.exists():
            self.logo_raw = Image.open(logo_path).convert("RGBA")
        self._wm_badge: Optional[Image.Image] = self._build_watermark_badge()
        self._hero_logo_cache: dict[int, Image.Image] = {}

        # Default window slot inside stage (room for bottom caption bar!)
        pad_x = int(round(78 * self.scale))
        pad_top = int(round(34 * self.scale))
        pad_bot = int(round(76 * self.scale))
        self.slot_w = W - pad_x * 2
        self.slot_h = H - pad_top - pad_bot
        self.slot_x = pad_x
        self.slot_y = pad_top
        self.corner_r = int(round(16 * self.scale))

        self._mask_cache: dict[tuple[int, int, int], Image.Image] = {}
        self._shadow_cache: dict[tuple[int, int, int], Image.Image] = {}
        self._frame_cache: dict[Path, Image.Image] = {}

    def load_src(self, path: Path) -> Image.Image:
        img = self._frame_cache.get(path)
        if img is None:
            img = Image.open(path).convert("RGB")
            self._frame_cache[path] = img
        return img

    def _build_watermark_badge(self) -> Optional[Image.Image]:
        """Minimal frosted bottom-left outer-stage brand chip (never overlaps app UI)."""
        h = max(20, int(round(36 * self.scale)))
        icon_s = max(14, int(round(24 * self.scale)))
        pad_x = max(6, int(round(11 * self.scale)))
        gap = max(4, int(round(8 * self.scale)))
        tmp = Image.new("RGBA", (10, 10), (0, 0, 0, 0))
        td = ImageDraw.Draw(tmp)
        bb = td.textbbox((0, 0), "SmartGCS", font=self.font_wm)
        tw = bb[2] - bb[0]
        th = bb[3] - bb[1]
        w = pad_x * 2 + (icon_s + gap if self.logo_raw else 0) + tw
        badge = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(badge)
        d.rounded_rectangle(
            [0, 0, w - 1, h - 1],
            radius=h // 2,
            fill=(12, 19, 34, 185),
            outline=(148, 163, 184, 72),
            width=max(1, int(round(1.0 * self.scale))),
        )
        cx = pad_x
        if self.logo_raw is not None:
            icon = self.logo_raw.resize((icon_s, icon_s), Image.Resampling.LANCZOS)
            mask = Image.new("L", (icon_s, icon_s), 0)
            ImageDraw.Draw(mask).rounded_rectangle(
                [0, 0, icon_s - 1, icon_s - 1], radius=max(3, icon_s // 4), fill=255
            )
            icon_masked = Image.new("RGBA", (icon_s, icon_s), (0, 0, 0, 0))
            icon_masked.paste(icon, (0, 0), mask)
            badge.alpha_composite(icon_masked, (cx, (h - icon_s) // 2))
            cx += icon_s + gap
        d.text(
            (cx - bb[0], (h - th) // 2 - bb[1]),
            "SmartGCS",
            font=self.font_wm,
            fill=(226, 232, 240, 225),
        )
        return badge

    def _get_hero_logo(self, size: int) -> Optional[Image.Image]:
        """Squircle-masked high-res logo with soft cyan-to-violet ambient halo."""
        if self.logo_raw is None:
            return None
        cached = self._hero_logo_cache.get(size)
        if cached is not None:
            return cached
        pad = int(round(size * 0.42))
        total = size + pad * 2
        layer = Image.new("RGBA", (total, total), (0, 0, 0, 0))
        gd = ImageDraw.Draw(layer)
        # Dual cyan + violet ambient halo
        gd.ellipse(
            [int(pad * 0.45), int(pad * 0.55), int(total - pad * 0.75), int(total - pad * 0.65)],
            fill=(11, 180, 211, 115),
        )
        gd.ellipse(
            [int(pad * 0.75), int(pad * 0.65), int(total - pad * 0.45), int(total - pad * 0.45)],
            fill=(139, 92, 246, 105),
        )
        layer = layer.filter(ImageFilter.GaussianBlur(radius=size * 0.22))
        icon = self.logo_raw.resize((size, size), Image.Resampling.LANCZOS)
        rad = int(round(size * 0.22))
        mask = Image.new("L", (size, size), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=rad, fill=255)
        icon_sq = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        icon_sq.paste(icon, (0, 0), mask)
        layer.alpha_composite(icon_sq, (pad, pad))
        ImageDraw.Draw(layer).rounded_rectangle(
            [pad, pad, pad + size - 1, pad + size - 1],
            radius=rad,
            outline=(226, 248, 255, 110),
            width=max(1, int(round(2.0 * self.scale))),
        )
        self._hero_logo_cache[size] = layer
        return layer

    def _get_rounded_mask(self, w: int, h: int, r: int) -> Image.Image:
        key = (w, h, r)
        m = self._mask_cache.get(key)
        if m is None:
            m = Image.new("L", (w, h), 0)
            ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], radius=r, fill=255)
            self._mask_cache[key] = m
        return m

    def _get_shadow(self, w: int, h: int, r: int) -> Image.Image:
        key = (w, h, r)
        sh = self._shadow_cache.get(key)
        if sh is None:
            pad = int(round(36 * self.scale))
            sh = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
            ImageDraw.Draw(sh).rounded_rectangle(
                [pad, pad + int(round(10 * self.scale)), pad + w - 1, pad + h + int(round(10 * self.scale)) - 1],
                radius=r,
                fill=(2, 6, 16, 175),
            )
            sh = sh.filter(ImageFilter.GaussianBlur(radius=18 * self.scale))
            self._shadow_cache[key] = sh
        return sh

    def fit_rect(self, src_w: int, src_h: int) -> tuple[int, int, int, int]:
        ratio = min(self.slot_w / src_w, self.slot_h / src_h)
        dw = int(round(src_w * ratio))
        dh = int(round(src_h * ratio))
        dx = self.slot_x + (self.slot_w - dw) // 2
        dy = self.slot_y + (self.slot_h - dh) // 2
        return dx, dy, dw, dh

    def crop_camera(
        self, src: Image.Image, zoom: float, cx: float, cy: float, out_w: int, out_h: int
    ) -> tuple[Image.Image, tuple[float, float, float, float]]:
        """Crop source image by (zoom, normalized center cx, cy), clamping to edges."""
        sw, sh = src.size
        z = max(1.0, zoom)
        cw = sw / z
        ch = sh / z
        x0 = cx * sw - cw / 2.0
        y0 = cy * sh - ch / 2.0
        x0 = max(0.0, min(sw - cw, x0))
        y0 = max(0.0, min(sh - ch, y0))
        cropped = src.transform(
            (out_w, out_h),
            Image.Transform.EXTENT,
            (x0, y0, x0 + cw, y0 + ch),
            resample=Image.Resampling.BILINEAR,
        )
        return cropped, (x0 / sw, y0 / sh, cw / sw, ch / sh)

    def map_norm_to_canvas(
        self,
        nx: float,
        ny: float,
        crop_box: tuple[float, float, float, float],
        win_rect: tuple[int, int, int, int],
    ) -> tuple[float, float]:
        x0, y0, cw, ch = crop_box
        dx, dy, dw, dh = win_rect
        px = dx + ((nx - x0) / cw) * dw
        py = dy + ((ny - y0) / ch) * dh
        return px, py

    def draw_caption_pill(
        self,
        canvas: Image.Image,
        tag: str,
        text: str,
        accent: tuple[int, int, int],
        alpha: float = 1.0,
        progress: float = 0.0,
    ) -> None:
        if alpha <= 0.01:
            return
        overlay = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        d = ImageDraw.Draw(overlay)

        # Measure pill
        tb = d.textbbox((0, 0), tag, font=self.font_tag) if tag else (0, 0, 0, 0)
        xb = d.textbbox((0, 0), text, font=self.font_cap)
        tag_w = (tb[2] - tb[0] + int(22 * self.scale)) if tag else 0
        txt_w = xb[2] - xb[0]
        gap = int(12 * self.scale) if tag else 0
        pad_x = int(22 * self.scale)
        pill_w = pad_x * 2 + tag_w + gap + txt_w
        pill_h = int(44 * self.scale)
        px = (self.W - pill_w) // 2
        py = self.H - int(60 * self.scale)
        a = int(round(255 * max(0.0, min(1.0, alpha))))

        d.rounded_rectangle(
            [px, py, px + pill_w, py + pill_h],
            radius=pill_h // 2,
            fill=(12, 19, 34, int(225 * alpha)),
            outline=(accent[0], accent[1], accent[2], int(150 * alpha)),
            width=max(1, int(round(1.5 * self.scale))),
        )
        cur_x = px + pad_x
        if tag:
            th = int(26 * self.scale)
            ty = py + (pill_h - th) // 2
            d.rounded_rectangle(
                [cur_x, ty, cur_x + tag_w, ty + th],
                radius=th // 2,
                fill=(accent[0], accent[1], accent[2], int(46 * alpha)),
                outline=(accent[0], accent[1], accent[2], int(185 * alpha)),
                width=1,
            )
            tw = tb[2] - tb[0]
            t_th = tb[3] - tb[1]
            d.text(
                (cur_x + (tag_w - tw) / 2 - tb[0], ty + (th - t_th) / 2 - tb[1]),
                tag,
                font=self.font_tag,
                fill=(226, 248, 255, a),
            )
            cur_x += tag_w + gap

        txt_h = xb[3] - xb[1]
        d.text(
            (cur_x - xb[0], py + (pill_h - txt_h) / 2 - xb[1]),
            text,
            font=self.font_cap,
            fill=(241, 245, 249, a),
        )

        # Ultra-slim timeline bar at very bottom
        bar_h = max(2, int(round(3.5 * self.scale)))
        d.rectangle([0, self.H - bar_h, self.W, self.H], fill=(30, 41, 59, 130))
        fill_w = int(round(self.W * max(0.0, min(1.0, progress))))
        if fill_w > 0:
            d.rectangle(
                [0, self.H - bar_h, fill_w, self.H],
                fill=(accent[0], accent[1], accent[2], 235),
            )

        canvas.paste(Image.alpha_composite(canvas.convert("RGBA"), overlay).convert("RGB"))

    def compose_app_frame(
        self,
        src_img: Image.Image,
        zoom: float = 1.0,
        cx: float = 0.5,
        cy: float = 0.5,
        tag: str = "",
        caption: str = "",
        accent: tuple[int, int, int] = (11, 180, 211),
        caption_alpha: float = 1.0,
        progress: float = 0.0,
        cursor: Optional[tuple[float, float]] = None,
        ripples: Optional[list[tuple[float, float, float, tuple[int, int, int]]]] = None,
        pop_scale: float = 1.0,
    ) -> Image.Image:
        canvas = self.bg.copy()
        sw, sh = src_img.size
        dx, dy, dw, dh = self.fit_rect(sw, sh)

        # Optional subtle entry scale
        if pop_scale != 1.0:
            ndw = int(round(dw * pop_scale))
            ndh = int(round(dh * pop_scale))
            dx += (dw - ndw) // 2
            dy += (dh - ndh) // 2
            dw, dh = ndw, ndh

        win_img, crop_box = self.crop_camera(src_img, zoom, cx, cy, dw, dh)
        mask = self._get_rounded_mask(dw, dh, self.corner_r)
        sh_img = self._get_shadow(dw, dh, self.corner_r)
        pad = int(round(36 * self.scale))

        # Paste drop shadow
        base_rgba = canvas.convert("RGBA")
        base_rgba.alpha_composite(sh_img, (dx - pad, dy - pad))
        # Paste rounded app window
        win_rgba = win_img.convert("RGBA")
        win_rgba.putalpha(mask)
        base_rgba.alpha_composite(win_rgba, (dx, dy))

        # Crisp specular rim around window
        rim = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        rd = ImageDraw.Draw(rim)
        rd.rounded_rectangle(
            [dx, dy, dx + dw - 1, dy + dh - 1],
            radius=self.corner_r,
            outline=(148, 163, 184, 72),
            width=max(1, int(round(1.4 * self.scale))),
        )
        base_rgba.alpha_composite(rim)

        # Click ripples
        if ripples:
            ov = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
            od = ImageDraw.Draw(ov)
            for rx_n, ry_n, rt, rcol in ripples:
                if 0.0 <= rt <= 1.0:
                    rx, ry = self.map_norm_to_canvas(rx_n, ry_n, crop_box, (dx, dy, dw, dh))
                    rad = (10 + 42 * ease_out_cubic(rt)) * self.scale
                    alpha = int(round(220 * (1.0 - rt)))
                    od.ellipse(
                        [rx - rad, ry - rad, rx + rad, ry + rad],
                        fill=(rcol[0], rcol[1], rcol[2], int(alpha * 0.25)),
                        outline=(rcol[0], rcol[1], rcol[2], alpha),
                        width=max(2, int(round(3.0 * self.scale))),
                    )
            base_rgba.alpha_composite(ov)

        # Smooth vector cursor
        if cursor is not None:
            px, py = self.map_norm_to_canvas(cursor[0], cursor[1], crop_box, (dx, dy, dw, dh))
            cx_i = int(round(px - self.hotspot[0]))
            cy_i = int(round(py - self.hotspot[1]))
            base_rgba.alpha_composite(self.cursor_sprite, (cx_i, cy_i))

        out = base_rgba.convert("RGB")
        if caption:
            self.draw_caption_pill(out, tag, caption, accent, alpha=caption_alpha, progress=progress)
        if self._wm_badge is not None:
            wm_rgba = out.convert("RGBA")
            wx = self.slot_x
            wy = self.H - int(56 * self.scale)
            wm_rgba.alpha_composite(self._wm_badge, (wx, wy))
            out = wm_rgba.convert("RGB")
        return out

    def render_title_slate(
        self, title: str, subtitle: str, pills: list[tuple[str, tuple[int, int, int]]], t_norm: float
    ) -> Image.Image:
        canvas = self.bg.copy().convert("RGBA")
        ov = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        d = ImageDraw.Draw(ov)
        fade = ease_out_cubic(min(1.0, t_norm / 0.25)) * (
            1.0 if t_norm < 0.82 else max(0.0, (1.0 - t_norm) / 0.18)
        )
        y_shift = int(round((1.0 - ease_out_cubic(min(1.0, t_norm / 0.35))) * 26 * self.scale))

        # Glowing SmartGCS brand logo hero emblem
        base_logo_sz = int(round(142 * self.scale))
        hero_logo = self._get_hero_logo(base_logo_sz)
        if hero_logo is not None:
            pop = 0.82 + 0.18 * ease_out_expo(min(1.0, t_norm / 0.40))
            lw = int(round(hero_logo.width * pop))
            lh = int(round(hero_logo.height * pop))
            ls = hero_logo.resize((lw, lh), Image.Resampling.LANCZOS)
            if fade < 0.999:
                r_ch, g_ch, b_ch, a_ch = ls.split()
                a_ch = a_ch.point(lambda px: int(px * fade))
                ls = Image.merge("RGBA", (r_ch, g_ch, b_ch, a_ch))
            lx = (self.W - lw) // 2
            ly = int(round(self.H * 0.265 + y_shift - lh / 2))
            canvas.alpha_composite(ls, (lx, ly))

        # Top micro eyebrow
        eye = "OPEN-SOURCE · PX4 / ARDUPILOT · BUILT-IN AI + MCP"
        eb = d.textbbox((0, 0), eye, font=self.font_mono)
        ew = eb[2] - eb[0]
        d.text(
            ((self.W - ew) / 2 - eb[0], self.H * 0.39 + y_shift - eb[1]),
            eye,
            font=self.font_mono,
            fill=(103, 232, 249, int(215 * fade)),
        )

        # Big title
        tb = d.textbbox((0, 0), title, font=self.font_title)
        tw = tb[2] - tb[0]
        d.text(
            ((self.W - tw) / 2 - tb[0], self.H * 0.445 + y_shift - tb[1]),
            title,
            font=self.font_title,
            fill=(248, 250, 252, int(255 * fade)),
        )

        # Subtitle
        sb = d.textbbox((0, 0), subtitle, font=self.font_sub)
        sw = sb[2] - sb[0]
        d.text(
            ((self.W - sw) / 2 - sb[0], self.H * 0.565 + y_shift - sb[1]),
            subtitle,
            font=self.font_sub,
            fill=(148, 163, 184, int(245 * fade)),
        )

        # Feature pills row
        pill_pad = int(20 * self.scale)
        gap = int(16 * self.scale)
        ph = int(42 * self.scale)
        widths = []
        for label, _ in pills:
            pb = d.textbbox((0, 0), label, font=self.font_pill)
            widths.append(pb[2] - pb[0] + pill_pad * 2)
        total_w = sum(widths) + gap * (len(pills) - 1)
        px = (self.W - total_w) / 2
        py = self.H * 0.665 + y_shift
        for (label, col), pw in zip(pills, widths):
            d.rounded_rectangle(
                [px, py, px + pw, py + ph],
                radius=ph // 2,
                fill=(col[0], col[1], col[2], int(34 * fade)),
                outline=(col[0], col[1], col[2], int(165 * fade)),
                width=max(1, int(round(1.5 * self.scale))),
            )
            pb = d.textbbox((0, 0), label, font=self.font_pill)
            d.text(
                (px + (pw - (pb[2] - pb[0])) / 2 - pb[0], py + (ph - (pb[3] - pb[1])) / 2 - pb[1]),
                label,
                font=self.font_pill,
                fill=(241, 245, 249, int(245 * fade)),
            )
            px += pw + gap

        canvas.alpha_composite(ov)
        return canvas.convert("RGB")


def blend_region_reveal(
    base: Image.Image, target: Image.Image, box_norm: tuple[float, float, float, float], frac: float
) -> Image.Image:
    """Progressively reveal real pixels from target over base inside box_norm (left-to-right or top-down)."""
    if frac <= 0.0:
        return base
    if frac >= 1.0:
        return target
    W, H = base.size
    x0, y0, x1, y1 = (
        int(round(box_norm[0] * W)),
        int(round(box_norm[1] * H)),
        int(round(box_norm[2] * W)),
        int(round(box_norm[3] * H)),
    )
    out = base.copy()
    cut_y = y0 + int(round((y1 - y0) * frac))
    if cut_y > y0:
        out.paste(target.crop((x0, y0, x1, cut_y)), (x0, y0))
    return out


def blend_img(a: Image.Image, b: Image.Image, alpha: float) -> Image.Image:
    alpha = max(0.0, min(1.0, alpha))
    if alpha <= 0.0:
        return a
    if alpha >= 1.0:
        return b
    if a.size != b.size:
        b = b.resize(a.size, Image.Resampling.BILINEAR)
    return Image.blend(a, b, alpha)


def cursor_path(
    t: float, waypoints: list[tuple[float, float, float]]
) -> tuple[float, float]:
    """Interpolate cursor along [(time, nx, ny), ...] using smooth cubic easing."""
    if t <= waypoints[0][0]:
        return waypoints[0][1], waypoints[0][2]
    if t >= waypoints[-1][0]:
        return waypoints[-1][1], waypoints[-1][2]
    for i in range(len(waypoints) - 1):
        t0, x0, y0 = waypoints[i]
        t1, x1, y1 = waypoints[i + 1]
        if t0 <= t <= t1:
            u = ease_in_out_cubic((t - t0) / max(1e-6, t1 - t0))
            return lerp(x0, x1, u), lerp(y0, y1, u)
    return waypoints[-1][1], waypoints[-1][2]


def camera_path(
    t: float, keys: list[tuple[float, float, float, float]]
) -> tuple[float, float, float]:
    """Interpolate camera along [(time, zoom, cx, cy), ...]."""
    if t <= keys[0][0]:
        return keys[0][1], keys[0][2], keys[0][3]
    if t >= keys[-1][0]:
        return keys[-1][1], keys[-1][2], keys[-1][3]
    for i in range(len(keys) - 1):
        t0, z0, x0, y0 = keys[i]
        t1, z1, x1, y1 = keys[i + 1]
        if t0 <= t <= t1:
            u = ease_in_out_cubic((t - t0) / max(1e-6, t1 - t0))
            return lerp(z0, z1, u), lerp(x0, x1, u), lerp(y0, y1, u)
    return keys[-1][1], keys[-1][2], keys[-1][3]


def active_ripples(
    t: float, clicks: list[tuple[float, float, float, tuple[int, int, int]]], dur: float = 0.45
) -> list[tuple[float, float, float, tuple[int, int, int]]]:
    res = []
    for tc, cx, cy, col in clicks:
        if tc <= t <= tc + dur:
            res.append((cx, cy, (t - tc) / dur, col))
    return res


def _midi_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def generate_showcase_soundtrack(wav_path: Path, total_dur: float = 30.0, sr: int = 48000) -> Path:
    """Synthesize a crisp, royalty-free upbeat minimal-tech electronic track + frame-synced UI SFX."""
    n = int(round(total_dur * sr))
    t = np.arange(n, dtype=np.float64) / sr
    L = np.zeros(n, dtype=np.float64)
    R = np.zeros(n, dtype=np.float64)
    rng = np.random.default_rng(2026)

    bpm = 116.0
    beat_sec = 60.0 / bpm
    bar_sec = beat_sec * 4.0

    # Uplifting minimal tech progression: Fmaj7 -> G6 -> Am9 -> Cmaj7
    chords = [
        (41, [53, 57, 60, 64, 69]),  # Fmaj7
        (43, [55, 59, 62, 64, 67]),  # G6
        (45, [57, 60, 64, 67, 71]),  # Am9
        (48, [55, 60, 64, 67, 71]),  # Cmaj7
    ]

    # 1) Warm analog stereo pad + soft sidechain pump during main scenes
    kick_env = np.ones(n, dtype=np.float64)
    groove_start, groove_end = 2.4, 27.2
    beat_idx = 0
    while beat_idx * beat_sec < total_dur:
        bt = beat_idx * beat_sec
        if groove_start <= bt < groove_end:
            i0 = int(bt * sr)
            ln = min(int(0.28 * sr), n - i0)
            if ln > 0:
                dt = np.arange(ln, dtype=np.float64) / sr
                duck = 1.0 - 0.36 * np.exp(-dt * 11.0)
                kick_env[i0:i0 + ln] = np.minimum(kick_env[i0:i0 + ln], duck)
        beat_idx += 1

    bar_idx = 0
    while bar_idx * bar_sec < total_dur:
        t0 = bar_idx * bar_sec
        dur = min(bar_sec + 0.55, total_dur - t0)
        i0 = int(t0 * sr)
        ln = min(int(dur * sr), n - i0)
        if ln <= 0:
            break
        dt = np.arange(ln, dtype=np.float64) / sr
        env = np.minimum(1.0, dt / 0.45) * np.exp(-np.maximum(0.0, dt - bar_sec * 0.72) * 2.1)
        root, notes = chords[bar_idx % len(chords)]

        pad_l = np.zeros(ln, dtype=np.float64)
        pad_r = np.zeros(ln, dtype=np.float64)
        for j, mnote in enumerate(notes):
            f = _midi_hz(mnote)
            det = 1.0 + (j - 2) * 0.0014
            # Soft triangle-ish blend (fundamental + subtle 2nd/3rd harmonics)
            vl = np.sin(2 * np.pi * f * det * dt) + 0.16 * np.sin(4 * np.pi * f * det * dt)
            vr = np.sin(2 * np.pi * f * (2.0 - det) * dt + 0.4) + 0.16 * np.sin(4 * np.pi * f * (2.0 - det) * dt + 0.4)
            pan = 0.25 + 0.5 * (j / max(1, len(notes) - 1))
            pad_l += vl * (1.0 - pan) * 0.048
            pad_r += vr * pan * 0.048
        L[i0:i0 + ln] += pad_l * env
        R[i0:i0 + ln] += pad_r * env

        # Clean sub-bass pulse on roots (8th-note gentle bounce during showcase)
        fb = _midi_hz(root)
        bass = np.sin(2 * np.pi * fb * dt) + 0.18 * np.sin(4 * np.pi * fb * dt)
        L[i0:i0 + ln] += bass * env * 0.125
        R[i0:i0 + ln] += bass * env * 0.125
        bar_idx += 1

    L *= kick_env
    R *= kick_env

    # 2) Glassy bell arpeggio shimmering across stereo field during main showcase
    arp_pattern = [0, 2, 4, 2, 3, 4, 1, 2]
    step_sec = beat_sec / 2.0  # 8th notes
    step = 0
    while step * step_sec < total_dur:
        st = step * step_sec
        if 2.15 <= st < 27.6:
            i0 = int(st * sr)
            ln = min(int(0.55 * sr), n - i0)
            if ln > 0:
                dt = np.arange(ln, dtype=np.float64) / sr
                _, notes = chords[int(st // bar_sec) % len(chords)]
                mnote = notes[arp_pattern[step % len(arp_pattern)]] + (12 if step % 4 == 2 else 0)
                f = _midi_hz(mnote)
                sig = (np.sin(2 * np.pi * f * dt) + 0.28 * np.sin(4 * np.pi * f * dt) * np.exp(-dt * 12.0))
                env = np.minimum(1.0, dt / 0.008) * np.exp(-dt * 7.8)
                amp = 0.072 * (0.65 if st < 4.0 else 1.0)
                pan = 0.5 + 0.36 * math.sin(step * 1.15)
                L[i0:i0 + ln] += sig * env * amp * (1.0 - pan)
                R[i0:i0 + ln] += sig * env * amp * pan
        step += 1

    # 3) Minimal electronic kick, soft offbeat hat & light rim-clap (2.4s .. 27.2s)
    beat_idx = 0
    while beat_idx * beat_sec < total_dur:
        bt = beat_idx * beat_sec
        if groove_start <= bt < groove_end:
            i0 = int(bt * sr)
            # Tight punchy kick
            ln_k = min(int(0.20 * sr), n - i0)
            if ln_k > 0:
                dt = np.arange(ln_k, dtype=np.float64) / sr
                f_sweep = 48.0 + 98.0 * np.exp(-dt * 34.0)
                phase = 2 * np.pi * np.cumsum(f_sweep) / sr
                kick = np.sin(phase) * np.exp(-dt * 15.0) * 0.30
                L[i0:i0 + ln_k] += kick
                R[i0:i0 + ln_k] += kick
            # Soft filtered offbeat hi-hat
            ih = int((bt + beat_sec * 0.5) * sr)
            ln_h = min(int(0.055 * sr), n - ih)
            if 0 <= ih and ln_h > 0:
                dt = np.arange(ln_h, dtype=np.float64) / sr
                noise = rng.standard_normal(ln_h)
                # Simple high-pass difference for airy sheen
                hp = np.diff(noise, prepend=0.0)
                hat = hp * np.exp(-dt * 68.0) * 0.042
                L[ih:ih + ln_h] += hat * 0.90
                R[ih:ih + ln_h] += hat * 1.10
            # Light crisp rim/clap on beats 2 & 4 after intro bars
            if bt >= 4.2 and beat_idx % 2 == 1:
                ln_c = min(int(0.08 * sr), n - i0)
                if ln_c > 0:
                    dt = np.arange(ln_c, dtype=np.float64) / sr
                    cn = np.diff(rng.standard_normal(ln_c), prepend=0.0)
                    clap = (cn * 0.032 + np.sin(2 * np.pi * 1120.0 * dt) * 0.012) * np.exp(-dt * 42.0)
                    L[i0:i0 + ln_c] += clap
                    R[i0:i0 + ln_c] += clap
        beat_idx += 1

    # Helper SFX generators (UI clicks, transition whooshes, crystalline chimes)
    def add_click(ts: float, pitch: float = 1750.0, amp: float = 0.085) -> None:
        i0 = int(ts * sr)
        ln = min(int(0.045 * sr), n - i0)
        if i0 < 0 or ln <= 0:
            return
        dt = np.arange(ln, dtype=np.float64) / sr
        s = (np.sin(2 * np.pi * pitch * dt) + 0.5 * np.sin(2 * np.pi * pitch * 2.1 * dt)) * np.exp(-dt * 115.0) * amp
        L[i0:i0 + ln] += s
        R[i0:i0 + ln] += s

    def add_chime(ts: float, chord_midi: list[int], amp: float = 0.085) -> None:
        for k_idx, m in enumerate(chord_midi):
            i0 = int((ts + k_idx * 0.055) * sr)
            ln = min(int(1.25 * sr), n - i0)
            if i0 < 0 or ln <= 0:
                return
            dt = np.arange(ln, dtype=np.float64) / sr
            f = _midi_hz(m)
            s = (np.sin(2 * np.pi * f * dt) + 0.22 * np.sin(4 * np.pi * f * dt) * np.exp(-dt * 6.0))
            s *= np.minimum(1.0, dt / 0.012) * np.exp(-dt * 3.1) * amp
            pan = 0.35 + 0.3 * (k_idx / max(1, len(chord_midi) - 1))
            L[i0:i0 + ln] += s * (1.0 - pan * 0.5)
            R[i0:i0 + ln] += s * (0.5 + pan * 0.5)

    def add_whoosh(ts: float, dur: float = 0.36, amp: float = 0.055) -> None:
        i0 = int(ts * sr)
        ln = min(int(dur * sr), n - i0)
        if i0 < 0 or ln <= 0:
            return
        dt = np.arange(ln, dtype=np.float64) / sr
        u = dt / dur
        win = np.sin(np.pi * u) ** 1.7
        noise = rng.standard_normal(ln)
        # Smooth moving-average band-shaping for airy cinematic swoosh
        k = 24
        smooth = np.convolve(noise, np.ones(k) / k, mode="same")
        s = smooth * win * amp * 2.2
        L[i0:i0 + ln] += s * (1.0 - 0.3 * u)
        R[i0:i0 + ln] += s * (0.7 + 0.3 * u)

    # Frame-exact synced SFX (matches intro=2.4, d1=8.2, d2=8.4, d3=8.4, outro=2.6)
    add_chime(0.22, [69, 76, 81, 88], amp=0.070)       # Intro logo shimmer
    add_whoosh(2.16, 0.40, 0.060)                      # Intro -> Scene 1
    for tc in [0.80, 1.90, 3.60]:                      # Scene 1 clicks
        add_click(2.4 + tc, 1850.0, 0.090)
    add_whoosh(2.4 + 4.45, 0.32, 0.055)                # Auto-jump swoosh
    add_chime(2.4 + 4.58, [72, 76, 84], amp=0.062)     # GF_ACTION spotlight chime
    add_whoosh(10.38, 0.38, 0.058)                     # Scene 1 -> Scene 2
    for tc in [0.85, 1.70, 2.50, 3.30, 4.20]:          # Scene 2 clicks
        add_click(10.6 + tc, 1650.0 + tc * 90.0, 0.082)
    add_chime(10.6 + 4.95, [71, 76, 79, 83], amp=0.068)# AI 参谋解析 result chime
    add_whoosh(18.78, 0.38, 0.058)                     # Scene 2 -> Scene 3
    for tc in [0.70, 1.70, 2.65]:                      # Map layer switch clicks
        add_click(19.0 + tc, 1720.0, 0.085)
    add_whoosh(19.0 + 3.35, 0.42, 0.055)               # Plan -> PX4 10x Flight
    add_whoosh(27.18, 0.42, 0.060)                     # Scene 3 -> Outro
    add_chime(27.55, [60, 67, 72, 76, 79], amp=0.075)  # Outro logo warm Cmaj7 chime

    # Gentle stereo multi-tap delay wash for spacious modern sheen
    out_l = L.copy()
    out_r = R.copy()
    for delay_ms, fb in [(190, 0.16), (310, 0.11), (430, 0.07)]:
        d_s = int(sr * delay_ms / 1000.0)
        if d_s < n:
            out_l[d_s:] += R[:-d_s] * fb
            out_r[d_s:] += L[:-d_s] * fb

    # Soft master fade-in/out + peak normalization to -1.5 dBFS
    fi = int(0.35 * sr)
    fo = int(1.25 * sr)
    out_l[:fi] *= np.linspace(0.0, 1.0, fi)
    out_r[:fi] *= np.linspace(0.0, 1.0, fi)
    out_l[-fo:] *= np.linspace(1.0, 0.0, fo)
    out_r[-fo:] *= np.linspace(1.0, 0.0, fo)

    peak = max(1e-6, float(max(np.max(np.abs(out_l)), np.max(np.abs(out_r)))))
    gain = 0.84 / peak
    stereo = np.stack([np.tanh(out_l * gain * 1.05), np.tanh(out_r * gain * 1.05)], axis=-1)
    pcm = np.clip(stereo * 32767.0, -32767, 32767).astype(np.int16)

    wav_path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(wav_path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    return wav_path


def open_ffmpeg_mp4(path: Path, W: int, H: int, fps: int, audio_wav: Optional[Path] = None) -> subprocess.Popen:
    path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(fps), "-i", "-",
    ]
    if audio_wav and audio_wav.exists():
        cmd += ["-i", str(audio_wav)]
    cmd += [
        "-c:v", "libx264", "-preset", "medium", "-crf", "21",
        "-pix_fmt", "yuv420p",
    ]
    if audio_wav and audio_wav.exists():
        cmd += ["-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-shortest"]
    cmd += ["-movflags", "+faststart", str(path)]
    return subprocess.Popen(cmd, stdin=subprocess.PIPE)


def open_ffmpeg_webp(path: Path, W: int, H: int, fps: int, quality: int = 76) -> subprocess.Popen:
    path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(fps), "-i", "-",
        "-c:v", "libwebp_anim", "-loop", "0", "-q:v", str(quality),
        "-compression_level", "4", "-preset", "picture",
        str(path),
    ]
    return subprocess.Popen(cmd, stdin=subprocess.PIPE)


CYAN = (11, 180, 211)
VIOLET = (139, 92, 246)
AMBER = (245, 158, 11)
EMERALD = (16, 185, 129)


def make_scene_ai_nav(r: StageRenderer, frames_dir: Path, dur: float = 8.2) -> Callable[[float, float], Image.Image]:
    f0 = r.load_src(frames_dir / "a_ai_nav/00_fly_sim.png")
    f1 = r.load_src(frames_dir / "a_ai_nav/01_ai_open.png")
    f2 = r.load_src(frames_dir / "a_ai_nav/02_prompt_typed.png")
    f3 = r.load_src(frames_dir / "a_ai_nav/03_send_00.png")
    f4 = r.load_src(frames_dir / "a_ai_nav/03_send_02.png")
    f5 = r.load_src(frames_dir / "a_ai_nav/03_send_03.png")

    # Click timeline: open handle (0.8s) -> focus input (1.9s) -> type prompt -> send (3.6s) -> jump (4.7s)
    cursor_wpts = [
        (0.0, 0.72, 0.45),
        (0.75, 0.992, 0.387),
        (1.25, 0.992, 0.387),
        (1.85, 0.862, 0.909),
        (2.40, 0.862, 0.909),
        (3.55, 0.970, 0.955),
        (4.30, 0.80, 0.50),
        (dur, 0.52, 0.25),
    ]
    clicks = [
        (0.80, 0.992, 0.387, VIOLET),
        (1.90, 0.862, 0.909, VIOLET),
        (3.60, 0.970, 0.955, CYAN),
    ]
    cam_keys = [
        (0.0, 1.00, 0.50, 0.50),
        (1.10, 1.00, 0.50, 0.50),
        (2.10, 1.07, 0.55, 0.54),  # Gentle focus on AI sidebar without chopping HUD
        (3.85, 1.07, 0.55, 0.54),
        (4.55, 1.00, 0.50, 0.50),  # Pull full-window for clean auto-jump reveal
        (dur, 1.00, 0.50, 0.50),
    ]

    def frame(t: float, prog: float) -> Image.Image:
        if t < 0.88:
            src = f0
        elif t < 1.25:
            src = blend_img(f0, f1, ease_out_cubic((t - 0.88) / 0.37))
        elif t < 2.05:
            src = f1
        elif t < 3.40:
            # Progressive typing reveal over real prompt box region
            u = ease_in_out_cubic((t - 2.05) / 1.35)
            box = (0.74, 0.88, 0.985, 0.98)
            src = blend_region_reveal(f1, f2, box, u)
        elif t < 3.70:
            src = f2
        elif t < 4.55:
            src = blend_img(f2, f3, min(1.0, (t - 3.70) / 0.18))
        elif t < 4.88:
            src = blend_img(f3, f4, ease_out_cubic((t - 4.55) / 0.33))
        elif t < 6.10:
            src = f4
        elif t < 6.55:
            src = blend_img(f4, f5, ease_out_cubic((t - 6.10) / 0.45))
        else:
            src = f5

        z, cx, cy = camera_path(t, cam_keys)
        cur = cursor_path(t, cursor_wpts) if t < 6.4 else None
        rips = active_ripples(t, clicks)
        cap = (
            "呼出 AI 助手侧边栏 · 自然语言提问"
            if t < 4.55
            else "navigate_gcs_ui (99ms) · 自动跳页并高亮 GF_ACTION"
        )
        return r.compose_app_frame(
            src, zoom=z, cx=cx, cy=cy,
            tag="AI 导航", caption=cap, accent=VIOLET if t < 4.55 else CYAN,
            progress=prog, cursor=cur, ripples=rips,
        )

    return frame


def make_scene_param_explain(r: StageRenderer, frames_dir: Path, dur: float = 8.4) -> Callable[[float, float], Image.Image]:
    b_zh = r.load_src(frames_dir / "b_params/00_geofence_zh.png")
    b_en = r.load_src(frames_dir / "b_params/01_geofence_en.png")
    b_bi = r.load_src(frames_dir / "b_params/02_geofence_bi.png")
    b_zh2 = r.load_src(frames_dir / "b_params/03_geofence_zh_back.png")
    d0 = r.load_src(frames_dir / "b_explain/00_dlg_ready.png")
    d1 = r.load_src(frames_dir / "b_explain/01_explain.png")
    d2 = r.load_src(frames_dir / "b_explain/04_explain.png")

    cursor_wpts = [
        (0.0, 0.72, 0.25),
        (0.80, 0.897, 0.115),   # EN
        (1.65, 0.918, 0.115),   # 双语
        (2.45, 0.876, 0.115),   # 中文
        (3.25, 0.520, 0.207),   # GF_ACTION row
        (4.15, 0.654, 0.434),   # AI 解析 button
        (dur, 0.654, 0.434),
    ]
    clicks = [
        (0.85, 0.897, 0.115, CYAN),
        (1.70, 0.918, 0.115, CYAN),
        (2.50, 0.876, 0.115, CYAN),
        (3.30, 0.520, 0.207, CYAN),
        (4.20, 0.654, 0.434, VIOLET),
    ]
    cam_keys = [
        (0.0, 1.00, 0.50, 0.50),
        (3.25, 1.00, 0.50, 0.50),
        (4.10, 1.16, 0.50, 0.50),  # Gentle focus on GF_ACTION dialog
        (4.95, 1.24, 0.50, 0.50),  # Crisp zoom on complete AI 参谋解析 card
        (dur, 1.22, 0.50, 0.50),
    ]

    def frame(t: float, prog: float) -> Image.Image:
        if t < 0.88:
            src = b_zh
        elif t < 1.72:
            src = b_en
        elif t < 2.52:
            src = b_bi
        elif t < 3.32:
            src = b_zh2
        elif t < 4.28:
            src = d0
        elif t < 4.95:
            # Brief genuine loading state before crisp cut to completed card (avoids shifted-height ghosting!)
            src = d1
        else:
            src = d2

        z, cx, cy = camera_path(t, cam_keys)
        cur = cursor_path(t, cursor_wpts) if t < 5.4 else None
        rips = active_ripples(t, clicks)
        cap = (
            "1,836 项参数离线汉化 · 中文 / EN / 双语毫秒切换"
            if t < 4.20
            else "一键 AI 参谋解析 · 用你的 API 快速讲解作用与风险"
        )
        return r.compose_app_frame(
            src, zoom=z, cx=cx, cy=cy,
            tag="参数解析", caption=cap, accent=CYAN if t < 4.20 else VIOLET,
            progress=prog, cursor=cur, ripples=rips,
        )

    return frame


def make_scene_map_and_flight(r: StageRenderer, frames_dir: Path, dur: float = 8.4) -> Callable[[float, float], Image.Image]:
    p_sat = r.load_src(frames_dir / "c_plan_sim/00_plan_sat.png")
    p_road = r.load_src(frames_dir / "c_plan_sim/01_plan_road.png")
    p_hyb = r.load_src(frames_dir / "c_plan_sim/02_plan_hybrid.png")
    p_sat2 = r.load_src(frames_dir / "c_plan_sim/03_plan_sat_back.png")

    flight_paths = [
        frames_dir / "f_live_flight/00_home_idle.png",
        frames_dir / "f_live_flight/02_climb_a.png",
        frames_dir / "f_live_flight/04_leg1_00.png",
        frames_dir / "f_live_flight/04_leg1_01.png",
        frames_dir / "f_live_flight/04_leg1_02.png",
        frames_dir / "f_live_flight/04_leg1_03.png",
        frames_dir / "f_live_flight/05_leg2_00.png",
        frames_dir / "f_live_flight/05_leg2_01.png",
        frames_dir / "f_live_flight/05_leg2_02.png",
        frames_dir / "f_live_flight/05_leg2_03.png",
        frames_dir / "f_live_flight/06_rtl_00.png",
        frames_dir / "f_live_flight/06_rtl_01.png",
        frames_dir / "f_live_flight/06_rtl_02.png",
    ]
    flight_imgs = [r.load_src(p) for p in flight_paths]

    cursor_wpts = [
        (0.0, 0.25, 0.30),
        (0.65, 0.124, 0.152),   # 道路
        (1.65, 0.181, 0.152),   # 混合
        (2.60, 0.152, 0.152),   # 卫星
        (3.40, 0.50, 0.50),
    ]
    clicks = [
        (0.70, 0.124, 0.152, CYAN),
        (1.70, 0.181, 0.152, CYAN),
        (2.65, 0.152, 0.152, CYAN),
    ]
    cam_keys = [
        (0.0, 1.00, 0.50, 0.50),
        (dur, 1.00, 0.50, 0.50),  # Keep full window so top flight bar & bottom telemetry stay 100% intact!
    ]

    def frame(t: float, prog: float) -> Image.Image:
        if t < 0.75:
            src = p_sat
        elif t < 1.75:
            src = blend_img(p_sat, p_road, ease_out_cubic((t - 0.75) / 0.28))
        elif t < 2.70:
            src = blend_img(p_road, p_hyb, ease_out_cubic((t - 1.75) / 0.28))
        elif t < 3.30:
            src = blend_img(p_hyb, p_sat2, ease_out_cubic((t - 2.70) / 0.25))
        elif t < 3.70:
            src = blend_img(p_sat2, flight_imgs[0], ease_in_out_cubic((t - 3.30) / 0.40))
        else:
            ft = (t - 3.70) / max(1e-6, dur - 3.70)
            pos = max(0.0, min(len(flight_imgs) - 1.0, ft * (len(flight_imgs) - 1)))
            i0 = int(math.floor(pos))
            i1 = min(len(flight_imgs) - 1, i0 + 1)
            src = blend_img(flight_imgs[i0], flight_imgs[i1], pos - i0)

        z, cx, cy = camera_path(t, cam_keys)
        cur = cursor_path(t, cursor_wpts) if t < 3.35 else None
        rips = active_ripples(t, clicks)
        cap = (
            "规划视图 · 道路 / 卫星 / 混合底图一键瞬切"
            if t < 3.55
            else "PX4 10x 实时仿真 · 爬升至 40m、转弯巡航与自动返航"
        )
        return r.compose_app_frame(
            src, zoom=z, cx=cx, cy=cy,
            tag="仿真航测", caption=cap, accent=EMERALD if t >= 3.55 else CYAN,
            progress=prog, cursor=cur, ripples=rips,
        )

    return frame


def encode_clip(
    out_path: Path,
    W: int,
    H: int,
    fps: int,
    dur: float,
    fn: Callable[[float, float], Image.Image],
    is_webp: bool = False,
    quality: int = 76,
    audio_wav: Optional[Path] = None,
) -> None:
    t0 = time.time()
    n_frames = int(round(dur * fps))
    proc = (
        open_ffmpeg_webp(out_path, W, H, fps, quality=quality)
        if is_webp
        else open_ffmpeg_mp4(out_path, W, H, fps, audio_wav=audio_wav)
    )
    assert proc.stdin is not None
    try:
        for i in range(n_frames):
            t = i / fps
            prog = i / max(1, n_frames - 1)
            img = fn(t, prog)
            proc.stdin.write(img.tobytes())
    finally:
        proc.stdin.close()
        rc = proc.wait()
        if rc != 0:
            raise RuntimeError(f"ffmpeg failed ({rc}) for {out_path}")
    mb = out_path.stat().st_size / 1048576
    print(f"ENCODED {out_path.name}: {W}x{H} @ {fps}fps {dur:.1f}s -> {mb:.2f} MB ({time.time() - t0:.1f}s)", flush=True)


def compose_all(frames_dir: Path, out_dir: Path) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)

    # 1) 3 Focused README Animated WebP Loops (960x540 @ 12fps, true-color 24-bit!)
    rw = StageRenderer(960, 540, fps=12)
    encode_clip(out_dir / "demo-ai-navigate.webp", 960, 540, 12, 8.2, make_scene_ai_nav(rw, frames_dir, 8.2), is_webp=True, quality=76)
    encode_clip(out_dir / "demo-param-ai-explain.webp", 960, 540, 12, 8.4, make_scene_param_explain(rw, frames_dir, 8.4), is_webp=True, quality=76)
    encode_clip(out_dir / "demo-sim-flight.webp", 960, 540, 12, 8.4, make_scene_map_and_flight(rw, frames_dir, 8.4), is_webp=True, quality=72)

    # 2) README Top Hero Supercut (1024x576 @ 12fps, ~11.4s loop starting straight on action!)
    rh = StageRenderer(1024, 576, fps=12)
    s1h = make_scene_ai_nav(rh, frames_dir, 8.2)
    s2h = make_scene_param_explain(rh, frames_dir, 8.4)
    s3h = make_scene_map_and_flight(rh, frames_dir, 8.4)

    def hero_fn(t: float, prog: float) -> Image.Image:
        # Hook straight on AI prompt -> jump (0..4.4s), AI explain card (4.4..7.9s), map+flight (7.9..11.4s)
        if t < 4.4:
            # Map 0..4.4 -> scene1 2.0..7.5 (fast exciting pace!)
            st = 2.0 + (t / 4.4) * 5.5
            img = s1h(st, prog)
            return blend_img(img, s2h(3.4, prog), ease_out_cubic((t - 4.1) / 0.3)) if t > 4.1 else img
        elif t < 7.9:
            st = 3.4 + ((t - 4.4) / 3.5) * 4.4
            img = s2h(st, prog)
            return blend_img(img, s3h(3.6, prog), ease_out_cubic((t - 7.6) / 0.3)) if t > 7.6 else img
        else:
            st = 3.6 + ((t - 7.9) / 3.5) * 4.8
            img = s3h(st, prog)
            return blend_img(img, s1h(2.0, 0.0), ease_out_cubic((t - 11.0) / 0.4)) if t > 11.0 else img

    encode_clip(out_dir / "hero-ai-demo.webp", 1024, 576, 12, 11.4, hero_fn, is_webp=True, quality=72)

    # 3) Full 1080p Showcase MP4 (1920x1080 @ 30fps, H.264 yuv420p, faststart)
    rm = StageRenderer(1920, 1080, fps=30)
    s1m = make_scene_ai_nav(rm, frames_dir, 8.2)
    s2m = make_scene_param_explain(rm, frames_dir, 8.4)
    s3m = make_scene_map_and_flight(rm, frames_dir, 8.4)

    intro_dur = 2.4
    d1, d2, d3 = 8.2, 8.4, 8.4
    outro_dur = 2.6
    total_dur = intro_dur + d1 + d2 + d3 + outro_dur

    t_s1 = intro_dur
    t_s2 = t_s1 + d1
    t_s3 = t_s2 + d2
    t_out = t_s3 + d3

    intro_pills = [
        ("AI 侧边栏", VIOLET),
        ("自动跳页高亮", CYAN),
        ("离线汉化 · AI 解析", EMERALD),
        ("PX4 10x 仿真", AMBER),
    ]
    outro_pills = [
        ("Apache 2.0 开源", EMERALD),
        ("Windows 10/11 安装包", CYAN),
        ("内置 AI + MCP 双引擎", VIOLET),
    ]

    def full_mp4_fn(t: float, prog: float) -> Image.Image:
        xf = 0.38
        if t < t_s1:
            img = rm.render_title_slate(
                "SmartGCS",
                "自然语言操控 PX4 / ArduPilot · 新一代 AI 智能无人机地面站",
                intro_pills,
                t / intro_dur,
            )
            return blend_img(img, s1m(0.0, prog), ease_in_out_cubic((t - (t_s1 - xf)) / xf)) if t > t_s1 - xf else img
        elif t < t_s2:
            img = s1m(t - t_s1, prog)
            return blend_img(img, s2m(0.0, prog), ease_in_out_cubic((t - (t_s2 - xf)) / xf)) if t > t_s2 - xf else img
        elif t < t_s3:
            img = s2m(t - t_s2, prog)
            return blend_img(img, s3m(0.0, prog), ease_in_out_cubic((t - (t_s3 - xf)) / xf)) if t > t_s3 - xf else img
        elif t < t_out:
            img = s3m(t - t_s3, prog)
            if t > t_out - xf:
                end_slate = rm.render_title_slate(
                    "SmartGCS",
                    "github.com/chenyan825/SmartGCS",
                    outro_pills,
                    0.35,
                )
                return blend_img(img, end_slate, ease_in_out_cubic((t - (t_out - xf)) / xf))
            return img
        else:
            return rm.render_title_slate(
                "SmartGCS",
                "github.com/chenyan825/SmartGCS",
                outro_pills,
                min(1.0, (t - t_out) / outro_dur),
            )

    with tempfile.TemporaryDirectory(prefix="smartgcs_audio_") as td:
        wav_path = generate_showcase_soundtrack(Path(td) / "soundtrack.wav", total_dur=total_dur, sr=48000)
        print(f"SYNTHESIZED AUDIO: {wav_path.stat().st_size / 1048576:.2f} MB stereo 48kHz", flush=True)
        encode_clip(
            out_dir / "smartgcs-showcase-1080p.mp4",
            1920,
            1080,
            30,
            total_dur,
            full_mp4_fn,
            is_webp=False,
            audio_wav=wav_path,
        )

    # Also emit a clean 1280x720 JPG poster thumbnail from the full-window spotlight moment!
    poster = rm.compose_app_frame(
        rm.load_src(frames_dir / "a_ai_nav/03_send_02.png"),
        zoom=1.00, cx=0.50, cy=0.50,
        tag="AI 导航",
        caption="SmartGCS · 自然语言定位参数 · 一键 AI 参谋解析 · PX4 10x 仿真",
        accent=CYAN, progress=0.0,
    ).resize((1280, 720), Image.Resampling.LANCZOS)
    poster_path = out_dir / "showcase-poster.jpg"
    poster.save(poster_path, quality=88, optimize=True)
    print(f"SAVED {poster_path.name}: {poster_path.stat().st_size / 1024:.0f} KB", flush=True)


def main() -> int:
    parser = argparse.ArgumentParser(description="Compose SmartGCS demo videos and README WebP loops.")
    parser.add_argument("--compose-only", action="store_true", help="Compose from existing captured frames.")
    parser.add_argument("--frames-dir", type=Path, required=True, help="Directory containing captured frame folders.")
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "docs" / "media",
        help="Output directory for MP4 and Animated WebP files.",
    )
    args = parser.parse_args()
    if not args.compose_only:
        print("Pass --compose-only with --frames-dir (capture harness runs headless via /ui/* bridge).", file=sys.stderr)
        return 2
    compose_all(args.frames_dir, args.out_dir)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
