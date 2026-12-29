#!/usr/bin/env python3
"""SmartGCS 60-Second High-Bitrate 1080p Bilibili Promo Trailer Generator.

Specs:
  - 1920x1080 @ 30fps, exact 60.000s (1,800 frames)
  - H.264 High@L4.2, yuv420p, 11 Mbps CBR/VBR (maxrate 15M), faststart MP4
  - AAC 48 kHz Stereo 256 kbps, 128 BPM energetic minimal-cyber-tech soundtrack
    with snare build-ups, bass drops, stereo arps, and frame-exact UI SFX
  - VFX: beat-synced spectrum visualizer, drifting tech particles, cyan/violet
    diagonal light-sweep & subtle RGB chromatic-split glitch cuts, animated HUD
    focus brackets, kinetic chapter headers, rounded shadow window, SmartGCS logo
"""
from __future__ import annotations

import argparse
import math
import subprocess
import tempfile
import time
import wave
from pathlib import Path
from typing import Callable, Optional

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

DEFAULT_LOGO = Path(__file__).resolve().parents[1] / "res" / "icons" / "SmartGCS.png"

FONTS_BOLD = [r"C:\Windows\Fonts\msyhbd.ttc", r"C:\Windows\Fonts\Dengb.ttf", r"C:\Windows\Fonts\simhei.ttf"]
FONTS_REG = [r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\Deng.ttf", r"C:\Windows\Fonts\segoeui.ttf"]
FONTS_MONO = [r"C:\Windows\Fonts\consolab.ttf", r"C:\Windows\Fonts\consola.ttf"]

CYAN = (11, 180, 211)
VIOLET = (139, 92, 246)
AMBER = (245, 158, 11)
EMERALD = (16, 185, 129)
SKY = (56, 189, 248)


def load_font(cands: list[str], sz: int) -> ImageFont.FreeTypeFont:
    for p in cands:
        if Path(p).exists():
            return ImageFont.truetype(p, sz)
    return ImageFont.load_default()


def ease_in_out_cubic(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return 4 * t * t * t if t < 0.5 else 1 - pow(-2 * t + 2, 3) / 2


def ease_out_cubic(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return 1.0 - pow(1.0 - t, 3.0)


def ease_out_expo(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return 1.0 if t == 1.0 else 1.0 - pow(2.0, -10.0 * t)


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def midi_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def generate_128bpm_soundtrack(
    wav_path: Path, total_dur: float = 60.0, sr: int = 48000, fps: int = 30
) -> tuple[Path, np.ndarray, np.ndarray]:
    """Generate energetic 128 BPM royalty-free track + return per-frame (kick_energy, spec_bars[14])."""
    n = int(round(total_dur * sr))
    L = np.zeros(n, dtype=np.float64)
    R = np.zeros(n, dtype=np.float64)
    rng = np.random.default_rng(1282026)

    bpm = 128.0
    beat_sec = 60.0 / bpm
    bar_sec = beat_sec * 4.0

    # High-energy uplifting cyber-aero progression: Amaj7 -> B6 -> C#m9 -> Eadd9
    chords = [
        (45, [57, 61, 64, 68, 71]),  # Amaj7
        (47, [59, 63, 66, 68, 71]),  # B6
        (49, [61, 64, 68, 71, 75]),  # C#m9
        (40, [56, 59, 64, 66, 71]),  # Eadd9
    ]

    # Section energy map (0..60s)
    # 0.0-5.2: intro riser + build | 5.2-54.0: full upbeat drops + mini breakdowns | 54.0-60.0: anthem outro
    def section_energy(ts: float) -> float:
        if ts < 1.8:
            return 0.35
        if ts < 5.2:
            return 0.55 + 0.45 * ((ts - 1.8) / 3.4)
        if ts < 54.0:
            return 1.0
        return max(0.0, 1.0 - (ts - 54.0) / 5.5)

    # 1) Kick drum + sidechain envelope
    sc_env = np.ones(n, dtype=np.float64)
    kick_curve = np.zeros(n, dtype=np.float64)
    b_idx = 0
    while b_idx * beat_sec < total_dur:
        bt = b_idx * beat_sec
        play_kick = (5.2 <= bt < 54.0) and not (22.3 <= bt < 23.2) and not (35.3 <= bt < 36.2)
        if play_kick:
            i0 = int(bt * sr)
            ln = min(int(0.22 * sr), n - i0)
            if ln > 0:
                dt = np.arange(ln, dtype=np.float64) / sr
                f_sw = 46.0 + 132.0 * np.exp(-dt * 42.0)
                ph = 2 * np.pi * np.cumsum(f_sw) / sr
                k = np.sin(ph) * np.exp(-dt * 16.0) * 0.34
                # Click transient
                k += np.sin(2 * np.pi * 2400.0 * dt) * np.exp(-dt * 180.0) * 0.045
                L[i0:i0 + ln] += k
                R[i0:i0 + ln] += k
                duck = 1.0 - 0.48 * np.exp(-dt * 10.5)
                sc_env[i0:i0 + ln] = np.minimum(sc_env[i0:i0 + ln], duck)
                kick_curve[i0:i0 + ln] = np.maximum(kick_curve[i0:i0 + ln], np.exp(-dt * 9.0))
        b_idx += 1

    # 2) Wide supersaw/pad chords + driving rolling 16th-note synth bass
    pad_l_buf = np.zeros(n, dtype=np.float64)
    pad_r_buf = np.zeros(n, dtype=np.float64)
    bar_idx = 0
    while bar_idx * bar_sec < total_dur:
        t0 = bar_idx * bar_sec
        dur = min(bar_sec + 0.35, total_dur - t0)
        i0 = int(t0 * sr)
        ln = min(int(dur * sr), n - i0)
        if ln <= 0:
            break
        dt = np.arange(ln, dtype=np.float64) / sr
        env = np.minimum(1.0, dt / 0.25) * np.exp(-np.maximum(0.0, dt - bar_sec * 0.80) * 2.6)
        root, notes = chords[bar_idx % len(chords)]
        sec_e = 0.55 if t0 < 5.0 else (0.75 if t0 >= 54.0 else 1.0)

        pl = np.zeros(ln, dtype=np.float64)
        pr = np.zeros(ln, dtype=np.float64)
        for j, mn in enumerate(notes):
            f = midi_hz(mn)
            det = 1.0 + (j - 2) * 0.0022
            vl = np.sin(2 * np.pi * f * det * dt) + 0.28 * np.sin(4 * np.pi * f * det * dt) + 0.09 * np.sin(6 * np.pi * f * det * dt)
            vr = np.sin(2 * np.pi * f * (2.0 - det) * dt + 0.6) + 0.28 * np.sin(4 * np.pi * f * (2.0 - det) * dt + 0.6) + 0.09 * np.sin(6 * np.pi * f * (2.0 - det) * dt + 0.6)
            pan = 0.2 + 0.6 * (j / max(1, len(notes) - 1))
            pl += vl * (1.0 - pan) * 0.044
            pr += vr * pan * 0.044
        pad_l_buf[i0:i0 + ln] += pl * env * sec_e
        pad_r_buf[i0:i0 + ln] += pr * env * sec_e

        # Rolling 8th/16th synth bassline during main body (5.2..54.0)
        if 4.8 <= t0 < 54.5:
            step = beat_sec / 2.0
            fb = midi_hz(root - 12 if root > 43 else root)
            fb2 = midi_hz(root)
            for s in range(8):
                st = t0 + s * step
                if not (5.2 <= st < 54.0):
                    continue
                is0 = int(st * sr)
                sln = min(int(step * 0.92 * sr), n - is0)
                if sln <= 0:
                    continue
                sdt = np.arange(sln, dtype=np.float64) / sr
                f_use = fb2 if s in (3, 7) else fb
                b_sig = np.sin(2 * np.pi * f_use * sdt) + 0.38 * np.sin(4 * np.pi * f_use * sdt) * np.exp(-sdt * 10.0)
                b_env = np.minimum(1.0, sdt / 0.008) * np.exp(-sdt * 7.2)
                pad_l_buf[is0:is0 + sln] += b_sig * b_env * 0.145
                pad_r_buf[is0:is0 + sln] += b_sig * b_env * 0.145
        bar_idx += 1

    L += pad_l_buf * sc_env
    R += pad_r_buf * sc_env

    # 3) Bright sparkling 16th/8th cyber arpeggio lead
    arp_pat = [0, 2, 4, 2, 3, 4, 1, 3, 0, 4, 2, 4, 3, 2, 1, 4]
    step_sec = beat_sec / 4.0  # 16th notes!
    step = 0
    while step * step_sec < total_dur:
        st = step * step_sec
        if 1.6 <= st < 56.5:
            if st < 5.2 and step % 2 == 1:
                step += 1
                continue
            i0 = int(st * sr)
            ln = min(int(0.28 * sr), n - i0)
            if ln > 0:
                dt = np.arange(ln, dtype=np.float64) / sr
                _, notes = chords[int(st // bar_sec) % len(chords)]
                mn = notes[arp_pat[step % len(arp_pat)]] + (12 if (step % 4 == 2 or 36.2 <= st < 47.6) else 0)
                f = midi_hz(mn)
                sig = np.sin(2 * np.pi * f * dt) + 0.34 * np.sin(4 * np.pi * f * dt) * np.exp(-dt * 14.0) + 0.12 * np.sin(6 * np.pi * f * dt) * np.exp(-dt * 20.0)
                env = np.minimum(1.0, dt / 0.005) * np.exp(-dt * 11.5)
                amp = 0.068 * section_energy(st) * (0.72 if st < 5.2 else 1.0)
                if 23.2 <= st < 36.2:
                    amp *= 1.12  # Extra sparkle during 3D KML reveal!
                pan = 0.5 + 0.40 * math.sin(step * 0.92)
                L[i0:i0 + ln] += sig * env * amp * (1.0 - pan)
                R[i0:i0 + ln] += sig * env * amp * pan
        step += 1

    # 4) Offbeat crisp hi-hats, beats 2&4 clap/snare, and pre-drop snare rolls!
    b_idx = 0
    while b_idx * beat_sec < total_dur:
        bt = b_idx * beat_sec
        if 5.2 <= bt < 54.0:
            # Hi-hat offbeat
            ih = int((bt + beat_sec * 0.5) * sr)
            ln_h = min(int(0.065 * sr), n - ih)
            if ln_h > 0:
                dt = np.arange(ln_h, dtype=np.float64) / sr
                hp = np.diff(rng.standard_normal(ln_h), prepend=0.0)
                hat = hp * np.exp(-dt * 54.0) * 0.056
                L[ih:ih + ln_h] += hat * 0.88
                R[ih:ih + ln_h] += hat * 1.12
            # Tight clap on 2 & 4
            if b_idx % 2 == 1:
                ic = int(bt * sr)
                ln_c = min(int(0.11 * sr), n - ic)
                if ln_c > 0:
                    dt = np.arange(ln_c, dtype=np.float64) / sr
                    cn = np.diff(rng.standard_normal(ln_c), prepend=0.0)
                    clap = (cn * 0.052 + np.sin(2 * np.pi * 1180.0 * dt) * 0.015) * np.exp(-dt * 34.0)
                    L[ic:ic + ln_c] += clap
                    R[ic:ic + ln_c] += clap
        b_idx += 1

    def add_snare_roll(t_end: float, dur: float = 0.95) -> None:
        t_cur = t_end - dur
        hits = 12
        for j in range(hits):
            u = j / max(1, hits - 1)
            ts = t_cur + (u ** 1.35) * dur * 0.92
            i0 = int(ts * sr)
            ln = min(int(0.06 * sr), n - i0)
            if i0 < 0 or ln <= 0:
                continue
            dt = np.arange(ln, dtype=np.float64) / sr
            sn = np.diff(rng.standard_normal(ln), prepend=0.0) * np.exp(-dt * 42.0) * (0.025 + 0.055 * u)
            L[i0:i0 + ln] += sn
            R[i0:i0 + ln] += sn

    def add_riser(t_end: float, dur: float = 1.4, amp: float = 0.065) -> None:
        i0 = int((t_end - dur) * sr)
        ln = min(int(dur * sr), n - i0)
        if i0 < 0 or ln <= 0:
            return
        dt = np.arange(ln, dtype=np.float64) / sr
        u = dt / dur
        f = 180.0 * (8.5 ** u)
        tone = np.sin(2 * np.pi * np.cumsum(f) / sr) * (u ** 2.2) * amp * 0.45
        noise = rng.standard_normal(ln)
        sw = np.convolve(noise, np.ones(18) / 18.0, mode="same") * (u ** 2.0) * amp * 1.6
        L[i0:i0 + ln] += tone + sw * (1.0 - 0.35 * u)
        R[i0:i0 + ln] += tone + sw * (0.65 + 0.35 * u)

    def add_impact(ts: float, amp: float = 0.24) -> None:
        i0 = int(ts * sr)
        ln = min(int(0.85 * sr), n - i0)
        if i0 < 0 or ln <= 0:
            return
        dt = np.arange(ln, dtype=np.float64) / sr
        sub = np.sin(2 * np.pi * np.cumsum(38.0 + 95.0 * np.exp(-dt * 12.0)) / sr) * np.exp(-dt * 4.5) * amp
        air = np.convolve(rng.standard_normal(ln), np.ones(10) / 10.0, mode="same") * np.exp(-dt * 8.0) * amp * 0.35
        L[i0:i0 + ln] += sub + air
        R[i0:i0 + ln] += sub + air

    def add_click(ts: float, pitch: float = 1820.0, amp: float = 0.09) -> None:
        i0 = int(ts * sr)
        ln = min(int(0.042 * sr), n - i0)
        if i0 < 0 or ln <= 0:
            return
        dt = np.arange(ln, dtype=np.float64) / sr
        s = (np.sin(2 * np.pi * pitch * dt) + 0.45 * np.sin(2 * np.pi * pitch * 2.1 * dt)) * np.exp(-dt * 120.0) * amp
        L[i0:i0 + ln] += s
        R[i0:i0 + ln] += s

    def add_chime(ts: float, chord_m: list[int], amp: float = 0.075) -> None:
        for k_i, mn in enumerate(chord_m):
            i0 = int((ts + k_i * 0.048) * sr)
            ln = min(int(1.15 * sr), n - i0)
            if i0 < 0 or ln <= 0:
                continue
            dt = np.arange(ln, dtype=np.float64) / sr
            f = midi_hz(mn)
            s = (np.sin(2 * np.pi * f * dt) + 0.25 * np.sin(4 * np.pi * f * dt) * np.exp(-dt * 6.5))
            s *= np.minimum(1.0, dt / 0.008) * np.exp(-dt * 3.4) * amp
            pan = 0.3 + 0.4 * (k_i / max(1, len(chord_m) - 1))
            L[i0:i0 + ln] += s * (1.0 - pan * 0.45)
            R[i0:i0 + ln] += s * (0.55 + pan * 0.45)

    # Major drop build-ups & impacts aligned to scene transitions!
    add_chime(0.18, [69, 76, 81, 88], 0.078)
    add_riser(5.20, 1.8, 0.075)
    add_snare_roll(5.20, 1.0)
    add_impact(5.20, 0.28)        # Drop 1: AI Nav

    # Scene 1 clicks + AI auto-jump chime
    for tc in [0.9, 2.0, 3.6]:
        add_click(5.2 + tc, 1880.0, 0.095)
    add_impact(5.2 + 4.45, 0.16)
    add_chime(5.2 + 4.55, [73, 76, 81, 85], 0.072)

    add_riser(14.20, 0.85, 0.055)
    add_impact(14.20, 0.20)       # Drop 2: Params + AI Explain
    for tc in [0.9, 1.8, 2.6, 3.4, 4.3]:
        add_click(14.2 + tc, 1680.0 + tc * 75.0, 0.088)
    add_chime(14.2 + 5.05, [71, 76, 80, 83], 0.078)

    add_riser(23.20, 1.25, 0.072)
    add_snare_roll(23.20, 0.90)
    add_impact(23.20, 0.30)       # Drop 3: 3D KML Route Reveal!
    for tc in [1.4, 3.6, 5.2, 7.6, 9.8, 11.4]:
        add_click(23.2 + tc, 1790.0, 0.090)

    add_riser(36.20, 1.20, 0.072)
    add_snare_roll(36.20, 0.85)
    add_impact(36.20, 0.28)       # Drop 4: 3D PX4 10x Flight!

    add_riser(47.60, 0.85, 0.060)
    add_impact(47.60, 0.22)       # Drop 5: Rapid Montage!
    for tc in [0.0, 1.6, 3.2, 4.8]:
        add_click(47.6 + tc, 1980.0, 0.075)

    add_riser(54.00, 1.10, 0.065)
    add_impact(54.00, 0.28)       # Finale Outro Drop!
    add_chime(54.15, [64, 71, 76, 80, 83], 0.085)

    # Stereo multi-tap delay wash
    out_l = L.copy()
    out_r = R.copy()
    for d_ms, fb in [(180, 0.16), (312, 0.11), (468, 0.06)]:
        ds = int(sr * d_ms / 1000.0)
        if ds < n:
            out_l[ds:] += R[:-ds] * fb
            out_r[ds:] += L[:-ds] * fb

    # Master fades & gentle soft-clipping normalization (-1.2 dBFS peak)
    fi, fo = int(0.22 * sr), int(1.4 * sr)
    out_l[:fi] *= np.linspace(0.0, 1.0, fi)
    out_r[:fi] *= np.linspace(0.0, 1.0, fi)
    out_l[-fo:] *= np.linspace(1.0, 0.0, fo)
    out_r[-fo:] *= np.linspace(1.0, 0.0, fo)

    peak = max(1e-6, float(max(np.max(np.abs(out_l)), np.max(np.abs(out_r)))))
    gain = 0.88 / peak
    stereo = np.stack([np.tanh(out_l * gain * 1.08), np.tanh(out_r * gain * 1.08)], axis=-1)
    pcm = np.clip(stereo * 32767.0, -32767, 32767).astype(np.int16)

    wav_path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(wav_path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())

    # Precompute real per-frame kick energy & 14-bar FFT spectrum for dancing visuals!
    n_frames = int(round(total_dur * fps))
    kick_f = np.zeros(n_frames, dtype=np.float32)
    spec_f = np.zeros((n_frames, 14), dtype=np.float32)
    mono = 0.5 * (stereo[:, 0] + stereo[:, 1])
    win_sz = 2048
    hann = np.hanning(win_sz)
    freqs = np.fft.rfftfreq(win_sz, d=1.0 / sr)
    band_edges = np.geomspace(50.0, 11000.0, 15)
    band_masks = [(freqs >= band_edges[b]) & (freqs < band_edges[b + 1]) for b in range(14)]
    for fi_idx in range(n_frames):
        mid = int((fi_idx + 0.5) / fps * sr)
        kick_f[fi_idx] = float(np.max(kick_curve[max(0, mid - 400):min(n, mid + 400)]))
        s0 = max(0, mid - win_sz // 2)
        chunk = mono[s0:s0 + win_sz]
        if len(chunk) < win_sz:
            chunk = np.pad(chunk, (0, win_sz - len(chunk)))
        mag = np.abs(np.fft.rfft(chunk * hann)) / (win_sz * 0.14)
        for b, m in enumerate(band_masks):
            v = float(np.mean(mag[m])) if np.any(m) else 0.0
            spec_f[fi_idx, b] = min(1.0, math.sqrt(max(0.0, v)) * (0.95 + b * 0.055))
    # Smooth decay on visualizer bars
    for fi_idx in range(1, n_frames):
        spec_f[fi_idx] = np.maximum(spec_f[fi_idx], spec_f[fi_idx - 1] * 0.72)

    return wav_path, kick_f, spec_f


def build_base_bg(W: int, H: int) -> np.ndarray:
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    nx, ny = xx / (W - 1), yy / (H - 1)
    r = 6.0 + 9.0 * (0.35 * nx + 0.65 * ny)
    g = 10.0 + 13.0 * (0.35 * nx + 0.65 * ny)
    b = 20.0 + 22.0 * (0.35 * nx + 0.65 * ny)
    d1 = ((nx - 0.12) / 0.44) ** 2 + ((ny - 0.10) / 0.54) ** 2
    g1 = np.exp(-d1 * 1.85) * 0.28
    r += 11 * g1; g += 180 * g1; b += 211 * g1
    d2 = ((nx - 0.88) / 0.42) ** 2 + ((ny - 0.86) / 0.52) ** 2
    g2 = np.exp(-d2 * 1.85) * 0.26
    r += 139 * g2; g += 92 * g2; b += 246 * g2
    rng = np.random.default_rng(77)
    arr = np.stack([r, g, b], axis=-1) + rng.uniform(-1.0, 1.0, (H, W, 3)).astype(np.float32)
    return np.clip(arr, 0, 255).astype(np.uint8)


def make_cursor(scale: float = 1.0) -> tuple[Image.Image, tuple[int, int]]:
    s = int(round(48 * scale))
    img = Image.new("RGBA", (s * 2, s * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    pts = [(0.18, 0.12), (0.18, 0.82), (0.36, 0.65), (0.50, 0.90), (0.61, 0.84), (0.47, 0.59), (0.71, 0.58)]
    d.polygon([(x * s + 3, y * s + 5) for x, y in pts], fill=(0, 0, 0, 145))
    img = img.filter(ImageFilter.GaussianBlur(2.3))
    d = ImageDraw.Draw(img)
    d.polygon([(x * s, y * s) for x, y in pts], fill=(255, 255, 255, 255), outline=(15, 23, 42, 245))
    return img, (int(round(0.18 * 48 * scale)), int(round(0.12 * 48 * scale)))


def apply_light_sweep(img: Image.Image, progress: float, color: tuple[int, int, int]) -> Image.Image:
    """Crisp diagonal specular cyan/violet light sweep across frame during cuts."""
    if not (0.0 < progress < 1.0):
        return img
    W, H = img.size
    cx = int(round((-0.25 + 1.50 * progress) * W))
    band = int(W * 0.12)
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    alpha = int(round(135 * math.sin(math.pi * progress)))
    d.polygon(
        [(cx - band, 0), (cx + band, 0), (cx + band - int(H * 0.35), H), (cx - band - int(H * 0.35), H)],
        fill=(color[0], color[1], color[2], int(alpha * 0.55)),
    )
    d.polygon(
        [(cx - band // 4, 0), (cx + band // 4, 0), (cx + band // 4 - int(H * 0.35), H), (cx - band // 4 - int(H * 0.35), H)],
        fill=(255, 255, 255, int(alpha * 0.72)),
    )
    ov = ov.filter(ImageFilter.GaussianBlur(18))
    return Image.alpha_composite(img.convert("RGBA"), ov).convert("RGB")


def apply_rgb_glitch(img: Image.Image, strength: float) -> Image.Image:
    """Subtle tasteful RGB chromatic-split punch on major beat drops."""
    if strength <= 0.02:
        return img
    arr = np.asarray(img)
    shift = max(1, int(round(14 * strength)))
    out = arr.copy()
    out[:, shift:, 0] = arr[:, :-shift, 0]
    out[:, :-shift, 2] = arr[:, shift:, 2]
    # Soft white micro-flash
    flash = strength * 26.0
    out = np.clip(out.astype(np.float32) + flash, 0, 255).astype(np.uint8)
    return Image.fromarray(out, mode="RGB")


def blend(a: Image.Image, b: Image.Image, u: float) -> Image.Image:
    u = max(0.0, min(1.0, u))
    if u <= 0.0:
        return a
    if u >= 1.0:
        return b
    if a.size != b.size:
        b = b.resize(a.size, Image.Resampling.BILINEAR)
    return Image.blend(a, b, u)


def reveal_region(base: Image.Image, target: Image.Image, box_n: tuple[float, float, float, float], u: float) -> Image.Image:
    if u <= 0.0:
        return base
    if u >= 1.0:
        return target
    W, H = base.size
    x0, y0, x1, y1 = int(box_n[0] * W), int(box_n[1] * H), int(box_n[2] * W), int(box_n[3] * H)
    out = base.copy()
    cy = y0 + int((y1 - y0) * u)
    if cy > y0:
        out.paste(target.crop((x0, y0, x1, cy)), (x0, y0))
    return out


class BilibiliRenderer:
    def __init__(self, W: int = 1920, H: int = 1080):
        self.W, self.H = W, H
        self.base_bg = build_base_bg(W, H)
        self.font_hero = load_font(FONTS_BOLD, 82)
        self.font_sub = load_font(FONTS_REG, 28)
        self.font_pill = load_font(FONTS_BOLD, 22)
        self.font_chap_num = load_font(FONTS_MONO, 19)
        self.font_chap = load_font(FONTS_BOLD, 22)
        self.font_cap = load_font(FONTS_BOLD, 21)
        self.font_tag = load_font(FONTS_BOLD, 16)
        self.font_mono = load_font(FONTS_MONO, 19)
        self.font_wm = load_font(FONTS_BOLD, 19)
        self.font_stat_big = load_font(FONTS_BOLD, 44)
        self.font_stat_lbl = load_font(FONTS_REG, 20)
        self.cursor, self.hotspot = make_cursor(1.0)
        self.logo_raw = Image.open(DEFAULT_LOGO).convert("RGBA") if DEFAULT_LOGO.exists() else None

        # Ambient floating tech particles (deterministic)
        rng = np.random.default_rng(999)
        self.p_x = rng.uniform(0.0, 1.0, 48)
        self.p_y = rng.uniform(0.0, 1.0, 48)
        self.p_r = rng.uniform(1.6, 4.2, 48)
        self.p_spd = rng.uniform(0.008, 0.024, 48)
        self.p_col = [CYAN if i % 3 == 0 else (VIOLET if i % 3 == 1 else SKY) for i in range(48)]

        self.slot_x, self.slot_y = 78, 48
        self.slot_w, self.slot_h = W - 156, H - 126
        self.corner_r = 16
        self._mask_cache: dict[tuple[int, int], Image.Image] = {}
        self._shadow_cache: dict[tuple[int, int], Image.Image] = {}
        self._src_cache: dict[Path, Image.Image] = {}
        self._wm_badge = self._make_wm_badge()
        self._hero_logo = self._make_hero_logo(156)

    def load(self, p: Path) -> Image.Image:
        im = self._src_cache.get(p)
        if im is None:
            im = Image.open(p).convert("RGB")
            self._src_cache[p] = im
        return im

    def _make_wm_badge(self) -> Image.Image:
        h, icon_s = 36, 24
        tmp = ImageDraw.Draw(Image.new("RGBA", (10, 10)))
        bb = tmp.textbbox((0, 0), "SmartGCS", font=self.font_wm)
        w = 11 * 2 + icon_s + 8 + (bb[2] - bb[0])
        b = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(b)
        d.rounded_rectangle([0, 0, w - 1, h - 1], radius=h // 2, fill=(10, 17, 31, 200), outline=(148, 163, 184, 78), width=1)
        if self.logo_raw is not None:
            ic = self.logo_raw.resize((icon_s, icon_s), Image.Resampling.LANCZOS)
            mk = Image.new("L", (icon_s, icon_s), 0)
            ImageDraw.Draw(mk).rounded_rectangle([0, 0, icon_s - 1, icon_s - 1], radius=6, fill=255)
            sq = Image.new("RGBA", (icon_s, icon_s), (0, 0, 0, 0))
            sq.paste(ic, (0, 0), mk)
            b.alpha_composite(sq, (11, 6))
        d.text((11 + icon_s + 8 - bb[0], (h - (bb[3] - bb[1])) / 2 - bb[1]), "SmartGCS", font=self.font_wm, fill=(232, 240, 250, 235))
        return b

    def _make_hero_logo(self, size: int) -> Optional[Image.Image]:
        if self.logo_raw is None:
            return None
        pad = int(size * 0.48)
        tot = size + pad * 2
        ly = Image.new("RGBA", (tot, tot), (0, 0, 0, 0))
        gd = ImageDraw.Draw(ly)
        gd.ellipse([int(pad * 0.35), int(pad * 0.45), int(tot - pad * 0.7), int(tot - pad * 0.6)], fill=(11, 180, 211, 145))
        gd.ellipse([int(pad * 0.7), int(pad * 0.6), int(tot - pad * 0.35), int(tot - pad * 0.4)], fill=(139, 92, 246, 130))
        ly = ly.filter(ImageFilter.GaussianBlur(size * 0.24))
        ic = self.logo_raw.resize((size, size), Image.Resampling.LANCZOS)
        rad = int(size * 0.22)
        mk = Image.new("L", (size, size), 0)
        ImageDraw.Draw(mk).rounded_rectangle([0, 0, size - 1, size - 1], radius=rad, fill=255)
        sq = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        sq.paste(ic, (0, 0), mk)
        ly.alpha_composite(sq, (pad, pad))
        ImageDraw.Draw(ly).rounded_rectangle([pad, pad, pad + size - 1, pad + size - 1], radius=rad, outline=(226, 248, 255, 135), width=2)
        return ly

    def _bg_with_fx(self, t: float, kick: float) -> Image.Image:
        # Gentle beat pulse lift
        if kick > 0.04:
            arr = np.clip(self.base_bg.astype(np.float32) * (1.0 + kick * 0.14), 0, 255).astype(np.uint8)
            base = Image.fromarray(arr, mode="RGB").convert("RGBA")
        else:
            base = Image.fromarray(self.base_bg, mode="RGB").convert("RGBA")
        ov = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        d = ImageDraw.Draw(ov)
        # Subtle drifting ambient particles (visible around stage margins!)
        for i in range(len(self.p_x)):
            py = ((self.p_y[i] - t * self.p_spd[i]) % 1.0) * self.H
            px = (self.p_x[i] + 0.008 * math.sin(t * 0.9 + i)) * self.W
            r = self.p_r[i] * (1.0 + kick * 0.55)
            col = self.p_col[i]
            al = int(round((52 + 45 * math.sin(t * 2.1 + i * 1.7)) * (0.85 + kick * 0.4)))
            d.ellipse([px - r, py - r, px + r, py + r], fill=(col[0], col[1], col[2], max(10, min(180, al))))
        base.alpha_composite(ov)
        return base

    def _get_mask(self, w: int, h: int) -> Image.Image:
        k = (w, h)
        if k not in self._mask_cache:
            m = Image.new("L", (w, h), 0)
            ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], radius=self.corner_r, fill=255)
            self._mask_cache[k] = m
        return self._mask_cache[k]

    def _get_shadow(self, w: int, h: int) -> Image.Image:
        k = (w, h)
        if k not in self._shadow_cache:
            pad = 36
            s = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
            ImageDraw.Draw(s).rounded_rectangle([pad, pad + 10, pad + w - 1, pad + h + 9], radius=self.corner_r, fill=(1, 5, 16, 185))
            self._shadow_cache[k] = s.filter(ImageFilter.GaussianBlur(19))
        return self._shadow_cache[k]

    def draw_eq(self, canvas: Image.Image, bars: np.ndarray, x0: int, y_mid: int, accent: tuple[int, int, int]) -> None:
        d = ImageDraw.Draw(canvas)
        bw, gap = 4, 3
        for i, val in enumerate(bars):
            bh = max(4, int(round(4 + val * 24)))
            x = x0 + i * (bw + gap)
            mix = i / max(1, len(bars) - 1)
            c = (
                int(lerp(accent[0], VIOLET[0], mix)),
                int(lerp(accent[1], VIOLET[1], mix)),
                int(lerp(accent[2], VIOLET[2], mix)),
                225,
            )
            d.rounded_rectangle([x, y_mid - bh // 2, x + bw, y_mid + bh // 2], radius=2, fill=c)

    def compose_stage(
        self,
        src: Image.Image,
        t_global: float,
        prog: float,
        kick: float,
        bars: np.ndarray,
        tag: str,
        caption: str,
        accent: tuple[int, int, int],
        zoom: float = 1.0,
        cx: float = 0.5,
        cy: float = 0.5,
        cursor: Optional[tuple[float, float]] = None,
        ripples: Optional[list[tuple[float, float, float, tuple[int, int, int]]]] = None,
        focus_box: Optional[tuple[float, float, float, float, float, tuple[int, int, int]]] = None,
        chapter: Optional[tuple[str, str, float]] = None,
    ) -> Image.Image:
        rgba = self._bg_with_fx(t_global, kick)
        sw, sh = src.size
        ratio = min(self.slot_w / sw, self.slot_h / sh)
        dw, dh = int(round(sw * ratio)), int(round(sh * ratio))
        dx = self.slot_x + (self.slot_w - dw) // 2
        dy = self.slot_y + (self.slot_h - dh) // 2

        z = max(1.0, zoom)
        cw, ch = sw / z, sh / z
        x0 = max(0.0, min(sw - cw, cx * sw - cw / 2.0))
        y0 = max(0.0, min(sh - ch, cy * sh - ch / 2.0))
        win = src.transform((dw, dh), Image.Transform.EXTENT, (x0, y0, x0 + cw, y0 + ch), resample=Image.Resampling.BILINEAR)

        rgba.alpha_composite(self._get_shadow(dw, dh), (dx - 36, dy - 36))
        win_a = win.convert("RGBA")
        win_a.putalpha(self._get_mask(dw, dh))
        rgba.alpha_composite(win_a, (dx, dy))

        # Subtle beat-reactive rim glow around app window
        ov = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        d = ImageDraw.Draw(ov)
        rim_a = int(round(78 + kick * 85))
        d.rounded_rectangle([dx, dy, dx + dw - 1, dy + dh - 1], radius=self.corner_r, outline=(accent[0], accent[1], accent[2], rim_a), width=2)

        def map_pt(nx: float, ny: float) -> tuple[float, float]:
            return dx + ((nx - x0 / sw) / (cw / sw)) * dw, dy + ((ny - y0 / sh) / (ch / sh)) * dh

        # Animated HUD corner reticle focus box!
        if focus_box is not None:
            bx0, by0, bx1, by1, fa, fcol = focus_box
            if fa > 0.02:
                px0, py0 = map_pt(bx0, by0)
                px1, py1 = map_pt(bx1, by1)
                al = int(round(235 * fa))
                L_arm = 22
                d.rounded_rectangle([px0, py0, px1, py1], radius=10, outline=(fcol[0], fcol[1], fcol[2], int(al * 0.45)), width=2)
                for (cxp, cyp, sx, sy) in [(px0, py0, 1, 1), (px1, py0, -1, 1), (px0, py1, 1, -1), (px1, py1, -1, -1)]:
                    d.line([(cxp, cyp), (cxp + sx * L_arm, cyp)], fill=(fcol[0], fcol[1], fcol[2], al), width=4)
                    d.line([(cxp, cyp), (cxp, cyp + sy * L_arm)], fill=(fcol[0], fcol[1], fcol[2], al), width=4)

        # Dual-ring expanding click ripples
        if ripples:
            for rxn, ryn, rt, rcol in ripples:
                rx, ry = map_pt(rxn, ryn)
                for off, w_ring in [(0.0, 3), (0.18, 2)]:
                    u = (rt - off) / (1.0 - off)
                    if 0.0 <= u <= 1.0:
                        rad = 10 + 48 * ease_out_cubic(u)
                        al = int(round(225 * (1.0 - u)))
                        d.ellipse([rx - rad, ry - rad, rx + rad, ry + rad], fill=(rcol[0], rcol[1], rcol[2], int(al * 0.16)), outline=(rcol[0], rcol[1], rcol[2], al), width=w_ring)

        # Kinetic chapter header badge (slides in cleanly at scene top-center)
        if chapter is not None:
            num, title, ca = chapter
            if ca > 0.02:
                slide = int(round((1.0 - min(1.0, ca)) * -18))
                nb = d.textbbox((0, 0), num, font=self.font_chap_num)
                tb = d.textbbox((0, 0), title, font=self.font_chap)
                nw, tw = nb[2] - nb[0], tb[2] - tb[0]
                pw = 20 + nw + 12 + tw + 22
                ph = 38
                px = (self.W - pw) // 2
                py = 6 + slide
                a = int(round(255 * ca))
                d.rounded_rectangle([px, py, px + pw, py + ph], radius=ph // 2, fill=(8, 14, 28, int(246 * ca)), outline=(accent[0], accent[1], accent[2], int(230 * ca)), width=2)
                d.text((px + 20 - nb[0], py + (ph - (nb[3] - nb[1])) / 2 - nb[1]), num, font=self.font_chap_num, fill=(accent[0], accent[1], accent[2], a))
                d.text((px + 20 + nw + 12 - tb[0], py + (ph - (tb[3] - tb[1])) / 2 - tb[1]), title, font=self.font_chap, fill=(248, 250, 252, a))

        # Vector cursor
        if cursor is not None:
            cpx, cpy = map_pt(cursor[0], cursor[1])
            ov.alpha_composite(self.cursor, (int(round(cpx - self.hotspot[0])), int(round(cpy - self.hotspot[1]))))

        # Bottom-left watermark + dancing 14-bar audio visualizer!
        wm_y = self.H - 58
        ov.alpha_composite(self._wm_badge, (self.slot_x, wm_y))
        self.draw_eq(ov, bars, self.slot_x + self._wm_badge.width + 14, wm_y + self._wm_badge.height // 2, accent)

        # Centered caption pill
        tb = d.textbbox((0, 0), tag, font=self.font_tag)
        xb = d.textbbox((0, 0), caption, font=self.font_cap)
        tag_w = tb[2] - tb[0] + 22
        txt_w = xb[2] - xb[0]
        pill_w = 22 * 2 + tag_w + 12 + txt_w
        pill_h = 44
        px = (self.W - pill_w) // 2
        py = self.H - 62
        d.rounded_rectangle([px, py, px + pill_w, py + pill_h], radius=pill_h // 2, fill=(10, 17, 32, 228), outline=(accent[0], accent[1], accent[2], 165), width=2)
        d.rounded_rectangle([px + 22, py + 9, px + 22 + tag_w, py + 35], radius=13, fill=(accent[0], accent[1], accent[2], 52), outline=(accent[0], accent[1], accent[2], 195), width=1)
        d.text((px + 22 + (tag_w - (tb[2] - tb[0])) / 2 - tb[0], py + 9 + (26 - (tb[3] - tb[1])) / 2 - tb[1]), tag, font=self.font_tag, fill=(230, 250, 255, 255))
        d.text((px + 22 + tag_w + 12 - xb[0], py + (pill_h - (xb[3] - xb[1])) / 2 - xb[1]), caption, font=self.font_cap, fill=(241, 245, 249, 255))

        # Timeline progress bar
        d.rectangle([0, self.H - 4, self.W, self.H], fill=(30, 41, 59, 140))
        fw = int(round(self.W * max(0.0, min(1.0, prog))))
        if fw > 0:
            d.rectangle([0, self.H - 4, fw, self.H], fill=(accent[0], accent[1], accent[2], 245))

        rgba.alpha_composite(ov)
        return rgba.convert("RGB")

    def render_intro(self, t: float, dur: float, kick: float, bars: np.ndarray, teaser_imgs: list[Image.Image]) -> Image.Image:
        # 0..3.4s: Glowing logo reveal | 3.4..5.2s: High-energy 4-beat rapid flash montage!
        if t >= 3.4:
            beat_u = (t - 3.4) / (5.2 - 3.4)
            idx = min(len(teaser_imgs) - 1, int(beat_u * len(teaser_imgs)))
            sub_u = (beat_u * len(teaser_imgs)) - idx
            im = self.compose_stage(
                teaser_imgs[idx], t, t / 60.0, kick, bars,
                tag="高能预告", caption=["AI 自动定位高亮", "1,836 项参数 AI 解析", "3D KML 立体航线", "PX4 10x 实时仿真"][idx],
                accent=[VIOLET, CYAN, EMERALD, AMBER][idx],
                zoom=1.06 - 0.06 * ease_out_cubic(sub_u),
            )
            if sub_u < 0.25:
                im = apply_rgb_glitch(im, (1.0 - sub_u / 0.25) * 0.65)
            return apply_light_sweep(im, sub_u * 1.4, CYAN) if sub_u < 0.6 else im

        rgba = self._bg_with_fx(t, kick)
        ov = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        d = ImageDraw.Draw(ov)
        fade = ease_out_cubic(min(1.0, t / 0.45))
        y_sh = int(round((1.0 - ease_out_expo(min(1.0, t / 0.75))) * 34))

        # Expanding energy ring behind logo
        ring_r = 105 + (t / 3.4) * 190
        ring_a = int(round(max(0.0, 1.0 - t / 3.0) * 115))
        d.ellipse([self.W / 2 - ring_r, self.H * 0.30 - ring_r, self.W / 2 + ring_r, self.H * 0.30 + ring_r], outline=(11, 180, 211, ring_a), width=3)

        if self._hero_logo is not None:
            pop = 0.70 + 0.30 * ease_out_expo(min(1.0, t / 0.65)) + kick * 0.04
            lw = int(round(self._hero_logo.width * pop))
            lh = int(round(self._hero_logo.height * pop))
            ls = self._hero_logo.resize((lw, lh), Image.Resampling.LANCZOS)
            rgba.alpha_composite(ls, ((self.W - lw) // 2, int(self.H * 0.29 + y_sh - lh / 2)))

        eye = "OPEN-SOURCE · PX4 / ARDUPILOT · AI + 3D + MCP"
        eb = d.textbbox((0, 0), eye, font=self.font_mono)
        d.text(((self.W - (eb[2] - eb[0])) / 2 - eb[0], self.H * 0.435 + y_sh - eb[1]), eye, font=self.font_mono, fill=(103, 232, 249, int(225 * fade)))
        tb = d.textbbox((0, 0), "SmartGCS", font=self.font_hero)
        d.text(((self.W - (tb[2] - tb[0])) / 2 - tb[0], self.H * 0.49 + y_sh - tb[1]), "SmartGCS", font=self.font_hero, fill=(248, 250, 252, int(255 * fade)))
        sb = d.textbbox((0, 0), "新一代 AI 智能无人机地面站 · 3D 航线规划与仿真闭环", font=self.font_sub)
        d.text(((self.W - (sb[2] - sb[0])) / 2 - sb[0], self.H * 0.62 + y_sh - sb[1]), "新一代 AI 智能无人机地面站 · 3D 航线规划与仿真闭环", font=self.font_sub, fill=(148, 163, 184, int(245 * fade)))

        pills = [("AI 导航高亮", VIOLET), ("1,836 参数汉化", CYAN), ("3D KML 航线", EMERALD), ("PX4 10x 仿真", AMBER)]
        ws = [d.textbbox((0, 0), p[0], font=self.font_pill)[2] + 40 for p in pills]
        px = (self.W - (sum(ws) + 18 * 3)) / 2
        py = self.H * 0.72 + y_sh
        for (lbl, col), pw in zip(pills, ws):
            d.rounded_rectangle([px, py, px + pw, py + 44], radius=22, fill=(col[0], col[1], col[2], int(38 * fade)), outline=(col[0], col[1], col[2], int(180 * fade)), width=2)
            pb = d.textbbox((0, 0), lbl, font=self.font_pill)
            d.text((px + (pw - (pb[2] - pb[0])) / 2 - pb[0], py + (44 - (pb[3] - pb[1])) / 2 - pb[1]), lbl, font=self.font_pill, fill=(241, 245, 249, int(250 * fade)))
            px += pw + 18

        self.draw_eq(ov, bars, (self.W - 14 * 7) // 2, int(self.H * 0.85), CYAN)
        rgba.alpha_composite(ov)
        out = rgba.convert("RGB")
        if 0.6 <= t <= 1.4:
            out = apply_light_sweep(out, (t - 0.6) / 0.8, CYAN)
        return out

    def render_outro(self, t: float, dur: float, kick: float, bars: np.ndarray) -> Image.Image:
        rgba = self._bg_with_fx(54.0 + t, kick)
        ov = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        d = ImageDraw.Draw(ov)
        fade = ease_out_cubic(min(1.0, t / 0.45)) * (1.0 if t < dur - 0.9 else max(0.0, (dur - t) / 0.9))

        if self._hero_logo is not None:
            pop = 0.82 + 0.18 * ease_out_expo(min(1.0, t / 0.5))
            lw = int(round(self._hero_logo.width * pop * 0.88))
            lh = int(round(self._hero_logo.height * pop * 0.88))
            ls = self._hero_logo.resize((lw, lh), Image.Resampling.LANCZOS)
            r_c, g_c, b_c, a_c = ls.split()
            ls = Image.merge("RGBA", (r_c, g_c, b_c, a_c.point(lambda x: int(x * fade))))
            rgba.alpha_composite(ls, ((self.W - lw) // 2, int(self.H * 0.22 - lh / 2)))

        tb = d.textbbox((0, 0), "SmartGCS", font=self.font_hero)
        d.text(((self.W - (tb[2] - tb[0])) / 2 - tb[0], self.H * 0.35 - tb[1]), "SmartGCS", font=self.font_hero, fill=(248, 250, 252, int(255 * fade)))

        # 4 stat cards punch in!
        stats = [
            ("99ms", "AI 导航高亮定位", VIOLET),
            ("1,836", "PX4 参数离线汉化", CYAN),
            ("3D KML", "立体航线与 10x 仿真", EMERALD),
            ("-75 MB", "仿真工作集内存优化", AMBER),
        ]
        cw, ch, gap = 270, 118, 26
        sx = (self.W - (cw * 4 + gap * 3)) / 2
        sy = self.H * 0.50
        for idx, (num, lbl, col) in enumerate(stats):
            card_u = ease_out_expo(max(0.0, min(1.0, (t - idx * 0.14) / 0.55)))
            ca = fade * card_u
            if ca > 0.02:
                oy = int(round((1.0 - card_u) * 24))
                d.rounded_rectangle([sx, sy + oy, sx + cw, sy + oy + ch], radius=16, fill=(14, 22, 39, int(215 * ca)), outline=(col[0], col[1], col[2], int(165 * ca)), width=2)
                nb = d.textbbox((0, 0), num, font=self.font_stat_big)
                d.text((sx + (cw - (nb[2] - nb[0])) / 2 - nb[0], sy + oy + 20 - nb[1]), num, font=self.font_stat_big, fill=(col[0], col[1], col[2], int(255 * ca)))
                lb = d.textbbox((0, 0), lbl, font=self.font_stat_lbl)
                d.text((sx + (cw - (lb[2] - lb[0])) / 2 - lb[0], sy + oy + 76 - lb[1]), lbl, font=self.font_stat_lbl, fill=(226, 232, 240, int(240 * ca)))
            sx += cw + gap

        url = "github.com/chenyan825/SmartGCS  ·  Apache 2.0  ·  Windows 10/11"
        ub = d.textbbox((0, 0), url, font=self.font_sub)
        d.text(((self.W - (ub[2] - ub[0])) / 2 - ub[0], self.H * 0.72 - ub[1]), url, font=self.font_sub, fill=(203, 213, 225, int(245 * fade)))
        self.draw_eq(ov, bars, (self.W - 14 * 7) // 2, int(self.H * 0.84), VIOLET)
        rgba.alpha_composite(ov)
        return rgba.convert("RGB")


def interp_pts(t: float, pts: list[tuple[float, float, float]]) -> tuple[float, float]:
    if t <= pts[0][0]:
        return pts[0][1], pts[0][2]
    if t >= pts[-1][0]:
        return pts[-1][1], pts[-1][2]
    for i in range(len(pts) - 1):
        t0, x0, y0 = pts[i]; t1, x1, y1 = pts[i + 1]
        if t0 <= t <= t1:
            u = ease_in_out_cubic((t - t0) / max(1e-6, t1 - t0))
            return lerp(x0, x1, u), lerp(y0, y1, u)
    return pts[-1][1], pts[-1][2]


def active_ripples(t: float, clicks: list[tuple[float, float, float, tuple[int, int, int]]], dur: float = 0.52):
    return [(cx, cy, (t - tc) / dur, col) for tc, cx, cy, col in clicks if tc <= t <= tc + dur]


def chapter_alpha(local_t: float, show_dur: float = 2.6) -> float:
    if local_t < 0.0 or local_t > show_dur:
        return 0.0
    if local_t < 0.35:
        return ease_out_cubic(local_t / 0.35)
    if local_t > show_dur - 0.45:
        return max(0.0, (show_dur - local_t) / 0.45)
    return 1.0


def render_bilibili_video(frames_base: Path, out_mp4: Path) -> None:
    W, H, fps, total_dur = 1920, 1080, 30, 60.0
    n_frames = int(round(total_dur * fps))
    r = BilibiliRenderer(W, H)

    f1 = frames_base / "frames"
    f60 = frames_base / "frames60"

    # Load all real assets
    ai0 = r.load(f1 / "a_ai_nav/00_fly_sim.png")
    ai1 = r.load(f1 / "a_ai_nav/01_ai_open.png")
    ai2 = r.load(f1 / "a_ai_nav/02_prompt_typed.png")
    ai3 = r.load(f1 / "a_ai_nav/03_send_00.png")
    ai4 = r.load(f1 / "a_ai_nav/03_send_02.png")
    ai5 = r.load(f1 / "a_ai_nav/03_send_03.png")

    p_zh = r.load(f1 / "b_params/00_geofence_zh.png")
    p_en = r.load(f1 / "b_params/01_geofence_en.png")
    p_bi = r.load(f1 / "b_params/02_geofence_bi.png")
    p_zh2 = r.load(f1 / "b_params/03_geofence_zh_back.png")
    d0 = r.load(f1 / "b_explain/00_dlg_ready.png")
    d1 = r.load(f1 / "b_explain/01_explain.png")
    d2 = r.load(f1 / "b_explain/04_explain.png")

    # REAL user KML route: 办公室-后山直达航线修改版.kml (13 WPs / 644.7 m)!
    k_2d = r.load(f60 / "n_real_kml/01_kml_loaded_3d_sat.png")     # 2D ortho overview
    k_3d_sat = r.load(f60 / "n_real_kml/02_kml_other_mode.png")     # TRUE 3D tilted satellite (clean, zero seam!)
    k_3d_hyb = r.load(f60 / "n_real_kml/03_kml_hybrid.png")         # TRUE 3D tilted hybrid (roads + labels!)
    k_3d_road = r.load(f60 / "n_real_kml/04_kml_road.png")          # 3D road
    k_wp6 = r.load(f60 / "o_kml_edit_fly/01_wp6_selected.png")      # #6 60.0m, 76° 112.9m
    k_wp8 = r.load(f60 / "o_kml_edit_fly/02_wp8_selected.png")      # #8 50.0m, 294° 135.3m
    k_wp1 = r.load(f60 / "o_kml_edit_fly/03_wp1_selected.png")      # #1 3.0m

    # Real 3D KML Mission Flight (14 frames: WP1 3m -> WP6 60m) + MCP flight finale
    kml_fly = [r.load(f60 / f"o_kml_edit_fly/04_fly_{i:02d}.png") for i in range(14)]
    mcp_fly = [
        r.load(f1 / "f_live_flight/02_climb_a.png"),
        r.load(f1 / "f_live_flight/04_leg1_02.png"),
        r.load(f1 / "f_live_flight/05_leg2_02.png"),
        r.load(f1 / "f_live_flight/06_rtl_02.png"),
    ]

    ex_cfg = r.load(f60 / "i_extras/00_cfg_overview.png")
    ex_sen = r.load(f60 / "i_extras/01_sensors_3x2.png")
    ex_ana = r.load(f60 / "i_extras/02_analyze.png")
    ex_set = r.load(f60 / "i_extras/03_settings.png")

    teasers = [ai4, d2, k_3d_hyb, kml_fly[-1]]

    with tempfile.TemporaryDirectory(prefix="smartgcs_bili_") as td:
        wav_path, kick_f, spec_f = generate_128bpm_soundtrack(Path(td) / "bili128.wav", total_dur=total_dur, sr=48000, fps=fps)
        print(f"SYNTHESIZED 128 BPM AUDIO: {wav_path.stat().st_size / 1048576:.2f} MB stereo 48kHz", flush=True)

        out_mp4.parent.mkdir(parents=True, exist_ok=True)
        cmd = [
            "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
            "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(fps), "-i", "-",
            "-i", str(wav_path),
            "-c:v", "libx264", "-profile:v", "high", "-level:v", "4.2",
            "-preset", "medium", "-b:v", "11M", "-maxrate", "15M", "-bufsize", "22M", "-g", "60",
            "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2",
            "-movflags", "+faststart", "-shortest",
            str(out_mp4),
        ]
        proc = subprocess.Popen(cmd, stdin=subprocess.PIPE)
        assert proc.stdin is not None
        t0 = time.time()
        try:
            for fi in range(n_frames):
                t = fi / fps
                prog = fi / max(1, n_frames - 1)
                kick = float(kick_f[fi])
                bars = spec_f[fi]

                if t < 5.2:
                    img = r.render_intro(t, 5.2, kick, bars, teasers)

                elif t < 14.2:
                    # Scene 1: AI Guided Navigation (9.0s)
                    lt = t - 5.2
                    cpts = [(0.0, 0.72, 0.45), (0.85, 0.992, 0.387), (1.95, 0.862, 0.909), (3.55, 0.970, 0.955), (4.5, 0.50, 0.30), (9.0, 0.42, 0.27)]
                    clicks = [(0.9, 0.992, 0.387, VIOLET), (2.0, 0.862, 0.909, VIOLET), (3.6, 0.970, 0.955, CYAN)]
                    if lt < 0.95:
                        src = ai0
                    elif lt < 1.3:
                        src = blend(ai0, ai1, ease_out_cubic((lt - 0.95) / 0.35))
                    elif lt < 2.1:
                        src = ai1
                    elif lt < 3.45:
                        src = reveal_region(ai1, ai2, (0.74, 0.88, 0.985, 0.98), ease_in_out_cubic((lt - 2.1) / 1.35))
                    elif lt < 3.7:
                        src = ai2
                    elif lt < 4.55:
                        src = blend(ai2, ai3, min(1.0, (lt - 3.7) / 0.2))
                    elif lt < 6.7:
                        src = ai4
                    elif lt < 7.15:
                        src = blend(ai4, ai5, ease_out_cubic((lt - 6.7) / 0.45))
                    else:
                        src = ai5
                    fbox = (0.246, 0.181, 0.700, 0.233, min(1.0, (lt - 4.55) / 0.25), CYAN) if 4.55 <= lt < 7.2 else None
                    img = r.compose_stage(
                        src, t, prog, kick, bars,
                        tag="AI 导航", caption="自然语言提问 · navigate_gcs_ui (99ms) 自动切页高亮 GF_ACTION" if lt >= 4.55 else "呼出 AI 助手 · 直接用自然语言查找飞控设置",
                        accent=CYAN if lt >= 4.55 else VIOLET,
                        zoom=1.00 if lt >= 4.55 else (1.06 if 2.0 <= lt < 4.4 else 1.00),
                        cx=0.55 if 2.0 <= lt < 4.4 else 0.50, cy=0.54 if 2.0 <= lt < 4.4 else 0.50,
                        cursor=interp_pts(lt, cpts) if lt < 6.8 else None,
                        ripples=active_ripples(lt, clicks),
                        focus_box=fbox,
                        chapter=("01", "AI 自然语言导航高亮", chapter_alpha(lt)),
                    )
                    if 4.45 <= lt <= 4.78:
                        u = (lt - 4.45) / 0.33
                        img = apply_light_sweep(apply_rgb_glitch(img, (1.0 - u) * 0.72), u, CYAN)
                    elif lt < 0.38:
                        img = apply_light_sweep(img, lt / 0.38, VIOLET)

                elif t < 23.2:
                    # Scene 2: 1,836 Offline ZH Params + AI Explain (9.0s)
                    lt = t - 14.2
                    cpts = [(0.0, 0.74, 0.25), (0.85, 0.897, 0.115), (1.75, 0.918, 0.115), (2.55, 0.876, 0.115), (3.35, 0.520, 0.207), (4.25, 0.654, 0.434), (9.0, 0.654, 0.434)]
                    clicks = [(0.9, 0.897, 0.115, CYAN), (1.8, 0.918, 0.115, CYAN), (2.6, 0.876, 0.115, CYAN), (3.4, 0.520, 0.207, CYAN), (4.3, 0.654, 0.434, VIOLET)]
                    if lt < 0.92: src = p_zh
                    elif lt < 1.82: src = p_en
                    elif lt < 2.62: src = p_bi
                    elif lt < 3.42: src = p_zh2
                    elif lt < 4.35: src = d0
                    elif lt < 5.05: src = d1
                    else: src = d2
                    z = 1.00 if lt < 3.45 else (1.16 if lt < 4.95 else 1.24)
                    fbox = (0.312, 0.285, 0.688, 0.702, min(1.0, (lt - 5.05) / 0.25), VIOLET) if lt >= 5.05 else None
                    img = r.compose_stage(
                        src, t, prog, kick, bars,
                        tag="参数解析", caption="1,836 项 PX4 参数离线汉化 · 中文 / EN / 双语毫秒切换" if lt < 4.35 else "一键 AI 参谋解析 · 用你的 API 快速讲解作用与风险 (6.8s)",
                        accent=CYAN if lt < 4.35 else VIOLET, zoom=z,
                        cursor=interp_pts(lt, cpts) if lt < 5.4 else None,
                        ripples=active_ripples(lt, clicks), focus_box=fbox,
                        chapter=("02", "离线汉化 & AI 参谋解析", chapter_alpha(lt)),
                    )
                    if 5.00 <= lt <= 5.36:
                        u = (lt - 5.00) / 0.36
                        img = apply_light_sweep(img, u, VIOLET)
                    elif lt < 0.32:
                        img = apply_rgb_glitch(img, (1.0 - lt / 0.32) * 0.55)

                elif t < 36.2:
                    # Scene 3: REAL KML 3D Route + Layer Switch + Altitude/Heading Edit (13.0s)
                    lt = t - 23.2
                    cpts = [
                        (0.0, 0.42, 0.30),
                        (1.35, 0.068, 0.152),   # 2D -> 3D toggle!
                        (3.55, 0.181, 0.152),   # 混合
                        (5.15, 0.124, 0.152),   # 道路
                        (7.55, 0.885, 0.466),   # 航点 6 (60m, 76°)
                        (9.75, 0.885, 0.505),   # 航点 8 (50m, 294°)
                        (11.35, 0.885, 0.348),  # 航点 1 (3m)
                        (13.0, 0.885, 0.348),
                    ]
                    clicks = [
                        (1.4, 0.068, 0.152, EMERALD),
                        (3.6, 0.181, 0.152, CYAN),
                        (5.2, 0.124, 0.152, CYAN),
                        (7.6, 0.885, 0.466, EMERALD),
                        (9.8, 0.885, 0.505, AMBER),
                        (11.4, 0.885, 0.348, CYAN),
                    ]
                    if lt < 1.45:
                        src = k_2d
                        cap = "导入真实 KML 航线 · 13 航点 / 644.7 m（办公室-后山）"
                        fbox = None
                    elif lt < 3.65:
                        src = blend(k_2d, k_3d_sat, ease_out_cubic(min(1.0, (lt - 1.45) / 0.40)))
                        cap = "一键切入真 3D 透视 · 垂直高度支撑线与地面投影阴影"
                        fbox = None
                    elif lt < 5.25:
                        src = blend(k_3d_sat, k_3d_hyb, ease_out_cubic(min(1.0, (lt - 3.65) / 0.30)))
                        cap = "3D 混合底图 · 地形、路名与立体航线同屏叠加"
                        fbox = None
                    elif lt < 7.65:
                        src = blend(k_3d_hyb, k_3d_road, ease_out_cubic(min(1.0, (lt - 5.25) / 0.30)))
                        cap = "3D 道路底图 · 清晰呈现航线走向与周边路网"
                        fbox = None
                    elif lt < 9.85:
                        src = k_wp6
                        cap = "航点 6 精细调节 · 高度 60.0 m (Rel) · 航向 76°"
                        fbox = (0.785, 0.604, 0.990, 0.910, min(1.0, (lt - 7.65) / 0.25), EMERALD)
                    elif lt < 11.45:
                        src = k_wp8
                        cap = "航点 8 精细调节 · 高度滑块调至 50.0 m · 航向 294°"
                        fbox = (0.785, 0.604, 0.990, 0.910, 1.0, AMBER)
                    else:
                        src = k_wp1
                        cap = "航点 1 起步调节 · 高度 3.0 m → 拔起至 60.0 m 立体过渡"
                        fbox = (0.785, 0.604, 0.990, 0.910, 1.0, CYAN)
                    img = r.compose_stage(
                        src, t, prog, kick, bars,
                        tag="3D KML", caption=cap, accent=EMERALD if lt < 9.85 else (AMBER if lt < 11.45 else CYAN),
                        zoom=1.00,
                        cursor=interp_pts(lt, cpts),
                        ripples=active_ripples(lt, clicks),
                        focus_box=fbox,
                        chapter=("03", "3D 立体航线 & 高度航向调节", chapter_alpha(lt, 3.0)),
                    )
                    if 1.40 <= lt <= 1.78:
                        img = apply_light_sweep(img, (lt - 1.40) / 0.38, EMERALD)
                    elif lt < 0.35:
                        img = apply_light_sweep(apply_rgb_glitch(img, (1.0 - lt / 0.35) * 0.78), lt / 0.35, EMERALD)

                elif t < 47.6:
                    # Scene 4: Real 3D PX4 10x Mission Flight + MCP RTL (11.4s)
                    lt = t - 36.2
                    if lt < 8.4:
                        ft = lt / 8.4
                        pos = ft * (len(kml_fly) - 1)
                        i0 = int(math.floor(pos)); i1 = min(len(kml_fly) - 1, i0 + 1)
                        src = blend(kml_fly[i0], kml_fly[i1], pos - i0)
                        cap = "PX4 10x 实时 3D 飞行 · 自动执行 KML 航点 1 (3m) → 航点 6 (60m)"
                        acc = AMBER
                    else:
                        ft = (lt - 8.4) / 3.0
                        pos = min(len(mcp_fly) - 1.0, ft * (len(mcp_fly) - 1))
                        i0 = int(math.floor(pos)); i1 = min(len(mcp_fly) - 1, i0 + 1)
                        src = blend(mcp_fly[i0], mcp_fly[i1], pos - i0)
                        cap = "内置 MCP 闭环控制 · 起飞 40 m · 指点转弯 · 自动返航 (148.9 m)"
                        acc = EMERALD
                    img = r.compose_stage(
                        src, t, prog, kick, bars,
                        tag="3D 仿真", caption=cap, accent=acc, zoom=1.00,
                        chapter=("04", "PX4 10x 真实 3D 仿真飞行", chapter_alpha(lt)),
                    )
                    if 8.30 <= lt <= 8.68:
                        img = apply_light_sweep(img, (lt - 8.30) / 0.38, EMERALD)
                    elif lt < 0.35:
                        img = apply_rgb_glitch(img, (1.0 - lt / 0.35) * 0.70)

                elif t < 54.0:
                    # Scene 5: Beat-synced showcase montage (6.4s = 4 x 1.6s)
                    lt = t - 47.6
                    cuts = [
                        (ex_cfg, "引导式配置", "载具配置总览 · 新机调试顺序一目了然", CYAN),
                        (ex_sen, "传感器校准", "精简冗余姿态仪 · 清晰直观校准状态", EMERALD),
                        (ex_ana, "分析工具", "统一圆角悬浮框架 · 日志下载与视频录制", VIOLET),
                        (ex_set, "深度中文化", "全站设置汉化 · 天地图按需显示与申请入口", SKY),
                    ]
                    idx = min(3, int(lt / 1.6))
                    sub = (lt - idx * 1.6) / 1.6
                    im_s, tg, cp, ac = cuts[idx]
                    img = r.compose_stage(
                        im_s, t, prog, kick, bars,
                        tag=tg, caption=cp, accent=ac,
                        zoom=1.00 + 0.03 * ease_out_cubic(sub),
                        chapter=("05", "全流程体验 & 深度中文化", chapter_alpha(lt, 2.2)),
                    )
                    if sub < 0.24:
                        img = apply_light_sweep(img, sub / 0.24, ac)
                    if idx > 0 and sub < 0.14:
                        img = apply_rgb_glitch(img, (1.0 - sub / 0.14) * 0.45)

                else:
                    # Outro Anthem (6.0s)
                    img = r.render_outro(t - 54.0, 6.0, kick, bars)

                proc.stdin.write(img.tobytes())
        finally:
            proc.stdin.close()
            rc = proc.wait()
            if rc != 0:
                raise RuntimeError(f"ffmpeg failed ({rc})")

    mb = out_mp4.stat().st_size / 1048576
    print(f"BILIBILI_MP4_DONE: {out_mp4} -> {mb:.2f} MB in {time.time() - t0:.1f}s", flush=True)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--frames-base", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()
    render_bilibili_video(args.frames_base, args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
