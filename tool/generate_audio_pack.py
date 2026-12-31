#!/usr/bin/env python3
"""
Ngenou Deep Modern Audio Pack Generator
---------------------------------------
Synthesizes a cohesive, deep, warm, modern set of 24 sound effects (alarms,
system notifications, chat sounds, and UI feedback) designed for immersion and
comfort — NO shrill bells, NO high-pitched retro beeps.

Musical palette:
  - Warm Fmaj9 / Dmin9 pentatonic centered in F2–A4 (87–440 Hz)
  - Organic felt-piano, rosewood/handpan, velvet pad, sub-drop, and wood-thock
  - 2-pole warm low-pass filtering + damped dark room reverb via sox

Output spec for every file:
  - WAV PCM 16-bit signed, mono, 44100 Hz
  - Zero DC offset, zero clipping, zero leading silence
  - Smooth zero-crossing fades (zero clicks/pops)
  - Peak normalized to target dBFS per sound category

Usage:
  python3 tool/generate_audio_pack.py
"""

from __future__ import annotations

import array
import math
import random
import shutil
import subprocess
import tempfile
import wave
from pathlib import Path
from typing import Callable, List, Sequence

SR = 44100
TWO_PI = 2.0 * math.pi

ROOT = Path(__file__).resolve().parent.parent
ASSETS_AUDIO = ROOT / "assets" / "audio"
ANDROID_RAW = ROOT / "android" / "app" / "src" / "main" / "res" / "raw"

# Deep, warm register (1 to 1.5 octaves lower than before — A4 = 440 Hz max)
NOTE = {
    "F2": 87.31,
    "G2": 98.00,
    "A2": 110.00,
    "Bb2": 116.54,
    "C3": 130.81,
    "D3": 146.83,
    "E3": 164.81,
    "F3": 174.61,
    "G3": 196.00,
    "A3": 220.00,
    "Bb3": 233.08,
    "B3": 246.94,
    "C4": 261.63,
    "D4": 293.66,
    "E4": 329.63,
    "F4": 349.23,
    "G4": 392.00,
    "A4": 440.00,
}


# ── Buffer & DSP helpers ─────────────────────────────────────────────────────


def make_buf(duration_s: float) -> List[float]:
    return [0.0] * max(1, int(round(duration_s * SR)))


def mix_into(dst: List[float], src: Sequence[float], start_s: float = 0.0, gain: float = 1.0) -> None:
    offset = max(0, int(round(start_s * SR)))
    end = min(len(dst), offset + len(src))
    for i in range(offset, end):
        dst[i] += src[i - offset] * gain


def soft_clip(x: float, drive: float = 1.18) -> float:
    return math.tanh(x * drive) / math.tanh(drive)


def one_pole_lowpass(buf: List[float], cutoff_hz: float) -> List[float]:
    if cutoff_hz <= 0 or cutoff_hz >= SR * 0.49:
        return list(buf)
    dt = 1.0 / SR
    rc = 1.0 / (TWO_PI * cutoff_hz)
    alpha = dt / (rc + dt)
    out = [0.0] * len(buf)
    y = 0.0
    for i, x in enumerate(buf):
        y += alpha * (x - y)
        out[i] = y
    return out


def two_pole_lowpass(buf: List[float], cutoff_hz: float) -> List[float]:
    """Smooth 12 dB/oct warm low-pass roll-off for rich modern tone."""
    return one_pole_lowpass(one_pole_lowpass(buf, cutoff_hz), cutoff_hz * 1.18)


def one_pole_highpass(buf: List[float], cutoff_hz: float) -> List[float]:
    if cutoff_hz <= 0:
        return list(buf)
    dt = 1.0 / SR
    rc = 1.0 / (TWO_PI * cutoff_hz)
    alpha = rc / (rc + dt)
    out = [0.0] * len(buf)
    prev_x = 0.0
    prev_y = 0.0
    for i, x in enumerate(buf):
        y = alpha * (prev_y + x - prev_x)
        prev_x = x
        prev_y = y
        out[i] = y
    return out


def remove_dc(buf: List[float]) -> List[float]:
    if not buf:
        return buf
    mean = sum(buf) / len(buf)
    return [x - mean for x in buf]


def trim_leading_silence(buf: List[float], threshold: float = 0.0025) -> List[float]:
    idx = 0
    n = len(buf)
    while idx < n and abs(buf[idx]) < threshold:
        idx += 1
    start = max(0, idx - int(0.0012 * SR))
    return buf[start:]


def apply_fades(buf: List[float], fade_in_ms: float = 4.0, fade_out_ms: float = 28.0) -> List[float]:
    n = len(buf)
    out = list(buf)
    fi = min(n // 3, max(1, int(fade_in_ms * 0.001 * SR)))
    fo = min(n // 2, max(1, int(fade_out_ms * 0.001 * SR)))
    for i in range(fi):
        out[i] *= 0.5 * (1.0 - math.cos(math.pi * i / fi))
    for i in range(fo):
        pos = n - 1 - i
        out[pos] *= 0.5 * (1.0 - math.cos(math.pi * i / fo))
    out[0] = 0.0
    out[-1] = 0.0
    return out


def normalize_db(buf: List[float], target_db: float = -3.0) -> List[float]:
    peak = max((abs(x) for x in buf), default=0.0)
    if peak < 1e-6:
        return buf
    target_lin = 10.0 ** (target_db / 20.0)
    gain = target_lin / peak
    return [max(-0.999, min(0.999, x * gain)) for x in buf]


def write_wav(path: Path, buf: Sequence[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pcm = array.array("h", (int(max(-32767, min(32767, round(x * 32767.0)))) for x in buf))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def read_wav(path: Path) -> List[float]:
    with wave.open(str(path), "rb") as wf:
        raw = wf.readframes(wf.getnframes())
    pcm = array.array("h")
    pcm.frombytes(raw)
    return [x / 32768.0 for x in pcm]


# ── Deep Warm Modern Voices ──────────────────────────────────────────────────


def voice_deep_wood(
    freq: float,
    dur_s: float,
    attack_ms: float = 5.5,
    decay_tau: float = 0.24,
    warmth: float = 0.55,
    sub_gain: float = 0.28,
) -> List[float]:
    """Deep rosewood marimba / handpan tone with sub-octave body and soft felt knock."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(attack_ms * 0.001 * SR))
    out = [0.0] * n
    rng = random.Random(int(freq * 137))

    partials = [
        (0.5, sub_gain, decay_tau * 1.15),
        (1.0, 1.00, decay_tau),
        (2.0, 0.22 * warmth, decay_tau * 0.48),
        (3.0, 0.07 * warmth, decay_tau * 0.26),
    ]
    for i in range(n):
        t = i / SR
        att = 0.5 * (1.0 - math.cos(math.pi * i / att_n)) if i < att_n else 1.0
        # Slight pitch settle on attack mimics real mallet striking wood
        pitch_bend = 1.0 + 0.012 * math.exp(-t / 0.018)
        val = 0.0
        for ratio, amp, tau in partials:
            val += amp * math.sin(TWO_PI * freq * ratio * pitch_bend * t) * math.exp(-t / tau)
        # Soft muffled felt mallet thump (first 10 ms)
        if t < 0.010:
            val += 0.055 * warmth * rng.uniform(-1.0, 1.0) * math.exp(-t / 0.0032)
        out[i] = val * att
    return apply_fades(two_pole_lowpass(out, max(680.0, freq * 3.8)), 3.0, 22.0)


def voice_warm_felt(
    freq: float,
    dur_s: float,
    attack_ms: float = 9.0,
    decay_tau: float = 0.46,
    sub_gain: float = 0.22,
    depth: float = 0.35,
) -> List[float]:
    """Muted felt piano / warm dark Rhodes note — rich, intimate, zero harshness."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(attack_ms * 0.001 * SR))
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        att = 0.5 * (1.0 - math.cos(math.pi * i / att_n)) if i < att_n else 1.0
        detune = 0.0016 * math.sin(TWO_PI * 2.1 * t)
        mod = depth * math.exp(-t / 0.11) * math.sin(TWO_PI * freq * 1.0 * t)
        v = math.sin(TWO_PI * freq * (1.0 + detune) * t + mod) * math.exp(-t / decay_tau)
        v += sub_gain * math.sin(TWO_PI * freq * 0.5 * t) * math.exp(-t / (decay_tau * 1.12))
        v += 0.16 * math.sin(TWO_PI * freq * 2.0 * t) * math.exp(-t / (decay_tau * 0.38))
        out[i] = v * att
    return apply_fades(two_pole_lowpass(out, max(780.0, freq * 3.4)), 4.0, 32.0)


def voice_warm_pad(freq: float, dur_s: float, attack_ms: float = 34.0, decay_tau: float = 0.95) -> List[float]:
    """Velvet low-mid swell for serene alarms, success resolves, and update chimes."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(attack_ms * 0.001 * SR))
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        att = 0.5 * (1.0 - math.cos(math.pi * i / att_n)) if i < att_n else 1.0
        trem = 0.93 + 0.07 * math.sin(TWO_PI * 2.4 * t)
        v = (
            0.70 * math.sin(TWO_PI * freq * t)
            + 0.32 * math.sin(TWO_PI * freq * 1.003 * t)
            + 0.28 * math.sin(TWO_PI * freq * 0.5 * t)
            + 0.10 * math.sin(TWO_PI * freq * 2.0 * t) * math.exp(-t / (decay_tau * 0.42))
        )
        out[i] = v * att * trem * math.exp(-t / decay_tau)
    return apply_fades(two_pole_lowpass(out, 1150.0), 10.0, 90.0)


def voice_sub_drop(
    f_start: float,
    f_end: float,
    dur_s: float,
    tau: float = 0.068,
    sub_layer: bool = True,
) -> List[float]:
    """Smooth velvety pitch-glide bubble/drop (modern tactile chat & UI feel)."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(0.004 * SR))
    out = [0.0] * n
    phase = 0.0
    sub_phase = 0.0
    for i in range(n):
        t = i / SR
        prog = min(1.0, t / max(1e-4, dur_s * 0.72))
        ease = 1.0 - (1.0 - prog) ** 2.3
        freq = f_start + (f_end - f_start) * ease
        phase += TWO_PI * freq / SR
        sub_phase += TWO_PI * (freq * 0.5) / SR
        att = 0.5 * (1.0 - math.cos(math.pi * i / att_n)) if i < att_n else 1.0
        env = att * math.exp(-t / tau)
        val = math.sin(phase)
        if sub_layer:
            val += 0.24 * math.sin(sub_phase)
        val += 0.08 * math.sin(phase * 2.0) * math.exp(-t / (tau * 0.40))
        out[i] = val * env
    return apply_fades(two_pole_lowpass(out, 1250.0), 2.0, 24.0)


def voice_soft_thump(freq: float, dur_s: float, tau: float = 0.09) -> List[float]:
    """Rounded modern deep pulse (warm bassy harmonic body, zero harshness)."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(0.008 * SR))
    rel_n = max(1, int(0.048 * SR))
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        if i < att_n:
            env = 0.5 * (1.0 - math.cos(math.pi * i / att_n))
        elif i >= n - rel_n:
            r = n - 1 - i
            env = 0.5 * (1.0 - math.cos(math.pi * r / rel_n))
        else:
            env = math.exp(-t / max(tau, 0.06))
        val = (
            math.sin(TWO_PI * freq * t)
            + 0.30 * math.sin(TWO_PI * freq * 0.5 * t)
            + 0.14 * math.sin(TWO_PI * freq * 2.0 * t) * math.exp(-t / 0.07)
        )
        out[i] = val * env
    return apply_fades(two_pole_lowpass(out, 1050.0), 3.0, 24.0)


def voice_tactile_thock(dur_s: float = 0.12, f_body: float = 240.0, seed: int = 7) -> List[float]:
    """Modern deep wood/keycap 'thock' for flashcard flips and subtle UI taps."""
    n = max(1, int(round(dur_s * SR)))
    rng = random.Random(seed)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    shaped = [noise[i] * math.exp(-(i / SR) / (dur_s * 0.22)) for i in range(n)]
    brush = one_pole_highpass(two_pole_lowpass(shaped, f_body * 3.0), f_body * 0.65)
    body = voice_sub_drop(f_body * 1.18, f_body * 0.58, dur_s, tau=dur_s * 0.34, sub_layer=True)
    out = [0.42 * brush[i] + 0.85 * body[i] for i in range(n)]
    return apply_fades(two_pole_lowpass(out, 1150.0), 1.8, 22.0)


# ── Warm Dark Room Polish (sox optional) ─────────────────────────────────────


def polish(
    buf: List[float],
    target_db: float,
    reverb_wet: float = 0.0,
    room_scale: int = 34,
    highpass_hz: float = 42.0,
    lowpass_hz: float = 1550.0,
    hf_damping: int = 86,
) -> List[float]:
    buf = remove_dc(buf)
    buf = two_pole_lowpass(buf, lowpass_hz)
    buf = one_pole_highpass(buf, highpass_hz)
    buf = [soft_clip(x, 1.16) for x in buf]
    buf = trim_leading_silence(buf, threshold=0.0025)

    sox_bin = shutil.which("sox")
    if sox_bin and reverb_wet > 0.0:
        with tempfile.TemporaryDirectory() as td:
            in_p = Path(td) / "in.wav"
            out_p = Path(td) / "out.wav"
            padded = list(buf) + [0.0] * int(0.42 * SR)
            write_wav(in_p, normalize_db(padded, -6.0))
            wet_pct = max(6, min(48, int(round(reverb_wet * 100))))
            cmd = [
                sox_bin,
                str(in_p),
                str(out_p),
                "reverb",
                str(wet_pct),
                str(hf_damping),  # heavy HF damping = warm dark velvet room
                str(room_scale),
                "100",
                "0",
                "-2",
            ]
            res = subprocess.run(cmd, capture_output=True)
            if res.returncode == 0 and out_p.exists():
                wet_buf = read_wav(out_p)
                end = len(wet_buf)
                while end > len(buf) and abs(wet_buf[end - 1]) < 0.0016:
                    end -= 1
                buf = wet_buf[:end]

    buf = two_pole_lowpass(buf, lowpass_hz * 1.08)
    buf = remove_dc(buf)
    buf = apply_fades(buf, fade_in_ms=2.5, fade_out_ms=28.0)
    buf = normalize_db(buf, target_db)
    return buf


# ── Sound Recipes (24 deep, warm, modern sounds for Ngenou) ──────────────────


def gen_alarm_classic() -> List[float]:
    """Deep warm handpan/felt wake-up motif — clear & unmistakable, zero harshness."""
    buf = make_buf(3.2)
    phrase = [(NOTE["F3"], 0.00), (NOTE["A3"], 0.16), (NOTE["C4"], 0.32), (NOTE["F4"], 0.50)]
    for rep_start in (0.0, 1.42):
        for freq, dt in phrase:
            mix_into(buf, voice_warm_felt(freq, 1.05, decay_tau=0.46, sub_gain=0.30, depth=0.38), rep_start + dt, 0.72)
            mix_into(buf, voice_deep_wood(freq, 0.72, decay_tau=0.28, warmth=0.65, sub_gain=0.32), rep_start + dt, 0.44)
        mix_into(buf, voice_warm_pad(NOTE["F2"], 1.15, attack_ms=45.0, decay_tau=0.72), rep_start, 0.28)
    return polish(buf, target_db=-2.6, reverb_wet=0.26, room_scale=42, lowpass_hz=1650.0)


def gen_alarm_digital() -> List[float]:
    """Modern dark rounded pulse alarm (deep tactile double-double motif, not retro)."""
    buf = make_buf(2.2)
    hits = [
        (0.00, NOTE["C4"], 0.15),
        (0.18, NOTE["E4"], 0.15),
        (0.38, NOTE["C4"], 0.15),
        (0.56, NOTE["G3"], 0.20),
        (1.06, NOTE["C4"], 0.15),
        (1.24, NOTE["E4"], 0.15),
        (1.44, NOTE["G4"], 0.18),
        (1.64, NOTE["C4"], 0.28),
    ]
    for t, f, d in hits:
        mix_into(buf, voice_soft_thump(f, d + 0.08, tau=0.14), t, 0.72)
        mix_into(buf, voice_deep_wood(f * 0.5, d + 0.16, decay_tau=0.16, warmth=0.45), t, 0.34)
    return polish(buf, target_db=-2.8, reverb_wet=0.18, room_scale=28, lowpass_hz=1450.0)


def gen_alarm_gentle() -> List[float]:
    """Lush velvet Fmaj9 low-mid Rhodes + pad swell for peaceful mornings."""
    buf = make_buf(3.5)
    notes = [
        (0.00, NOTE["F2"], 2.8, 0.52),
        (0.24, NOTE["C3"], 2.6, 0.50),
        (0.50, NOTE["F3"], 2.4, 0.48),
        (0.76, NOTE["A3"], 2.2, 0.44),
        (1.04, NOTE["C4"], 2.0, 0.40),
        (1.36, NOTE["E4"], 1.8, 0.30),
        (1.88, NOTE["F3"], 1.5, 0.34),
    ]
    for t, f, d, g in notes:
        mix_into(buf, voice_warm_pad(f, d, attack_ms=60.0, decay_tau=0.95), t, g * 0.72)
        mix_into(buf, voice_warm_felt(f, d * 0.88, decay_tau=0.72, sub_gain=0.18, depth=0.25), t, g * 0.52)
    return polish(buf, target_db=-3.0, reverb_wet=0.34, room_scale=52, lowpass_hz=1350.0)


def gen_notif_message() -> List[float]:
    """Signature warm deep two-tone drop-marimba for incoming messages."""
    buf = make_buf(0.58)
    mix_into(buf, voice_deep_wood(NOTE["F3"], 0.38, decay_tau=0.15, warmth=0.62, sub_gain=0.34), 0.0, 0.86)
    mix_into(buf, voice_sub_drop(NOTE["C3"], NOTE["F3"], 0.18, tau=0.075), 0.0, 0.42)
    mix_into(buf, voice_warm_felt(NOTE["C4"], 0.46, decay_tau=0.22, sub_gain=0.25, depth=0.30), 0.105, 0.74)
    return polish(buf, target_db=-2.8, reverb_wet=0.20, room_scale=30, lowpass_hz=1450.0)


def gen_notif_reaction() -> List[float]:
    """Warm subtle velvet-wood pop for reactions/likes."""
    buf = make_buf(0.38)
    mix_into(buf, voice_sub_drop(NOTE["F3"], NOTE["C4"], 0.18, tau=0.070), 0.0, 0.62)
    mix_into(buf, voice_deep_wood(NOTE["A3"], 0.30, decay_tau=0.12, warmth=0.52, sub_gain=0.26), 0.02, 0.64)
    return polish(buf, target_db=-3.8, reverb_wet=0.16, room_scale=26, lowpass_hz=1350.0)


def gen_notif_comment() -> List[float]:
    """Distinct warm wooden double-knock for post comments."""
    buf = make_buf(0.54)
    mix_into(buf, voice_deep_wood(NOTE["G3"], 0.30, decay_tau=0.13, warmth=0.65, sub_gain=0.30), 0.0, 0.78)
    mix_into(buf, voice_deep_wood(NOTE["A3"], 0.38, decay_tau=0.18, warmth=0.68, sub_gain=0.32), 0.115, 0.86)
    mix_into(buf, voice_warm_felt(NOTE["E4"], 0.36, decay_tau=0.15, sub_gain=0.18, depth=0.22), 0.115, 0.24)
    return polish(buf, target_db=-3.0, reverb_wet=0.20, room_scale=30, lowpass_hz=1450.0)


def gen_notif_friend() -> List[float]:
    """Warm welcoming ascending triad (C3-F3-A3) for friend requests."""
    buf = make_buf(0.76)
    mix_into(buf, voice_deep_wood(NOTE["C3"], 0.44, decay_tau=0.22, warmth=0.60, sub_gain=0.30), 0.0, 0.74)
    mix_into(buf, voice_deep_wood(NOTE["F3"], 0.48, decay_tau=0.24, warmth=0.62, sub_gain=0.30), 0.11, 0.80)
    mix_into(buf, voice_warm_felt(NOTE["A3"], 0.58, decay_tau=0.28, sub_gain=0.26, depth=0.28), 0.22, 0.74)
    return polish(buf, target_db=-2.8, reverb_wet=0.24, room_scale=36, lowpass_hz=1450.0)


def gen_notif_update() -> List[float]:
    """Deep cinematic 4-note chord flourish announcing a new Ngenou release."""
    buf = make_buf(1.05)
    seq = [
        (0.00, NOTE["F3"], 0.76, 0.62),
        (0.12, NOTE["A3"], 0.78, 0.66),
        (0.24, NOTE["C4"], 0.80, 0.70),
        (0.38, NOTE["F4"], 0.68, 0.46),
    ]
    mix_into(buf, voice_warm_pad(NOTE["F2"], 0.95, attack_ms=40.0, decay_tau=0.65), 0.0, 0.36)
    for t, f, d, g in seq:
        mix_into(buf, voice_warm_felt(f, d, decay_tau=0.34, sub_gain=0.26, depth=0.34), t, g)
        mix_into(buf, voice_deep_wood(f * 0.5, d * 0.75, decay_tau=0.22, warmth=0.55), t, g * 0.36)
    return polish(buf, target_db=-2.8, reverb_wet=0.28, room_scale=44, lowpass_hz=1600.0)


def gen_notif_default() -> List[float]:
    """Clean warm low-mid chime for general system alerts."""
    buf = make_buf(0.58)
    mix_into(buf, voice_warm_felt(NOTE["D3"], 0.44, decay_tau=0.22, sub_gain=0.24, depth=0.28), 0.0, 0.68)
    mix_into(buf, voice_deep_wood(NOTE["A3"], 0.42, decay_tau=0.19, warmth=0.55, sub_gain=0.28), 0.095, 0.72)
    return polish(buf, target_db=-3.2, reverb_wet=0.22, room_scale=32, lowpass_hz=1400.0)


def gen_chat_send() -> List[float]:
    """Silky deep upward 'fwoop-pop' for sent messages — super tactile & modern."""
    buf = make_buf(0.19)
    mix_into(buf, voice_sub_drop(165.0, 340.0, 0.16, tau=0.068, sub_layer=True), 0.0, 0.90)
    mix_into(buf, voice_tactile_thock(0.10, f_body=220.0, seed=11), 0.0, 0.24)
    return polish(buf, target_db=-4.2, reverb_wet=0.08, room_scale=20, highpass_hz=50.0, lowpass_hz=1250.0)


def gen_chat_receive_in() -> List[float]:
    """Soft deep water-drop / warm wood pop for incoming message in active chat."""
    buf = make_buf(0.24)
    mix_into(buf, voice_sub_drop(320.0, 175.0, 0.19, tau=0.072, sub_layer=True), 0.0, 0.80)
    mix_into(buf, voice_deep_wood(NOTE["F3"], 0.20, decay_tau=0.085, warmth=0.45, sub_gain=0.28), 0.0, 0.48)
    return polish(buf, target_db=-4.4, reverb_wet=0.12, room_scale=24, highpass_hz=48.0, lowpass_hz=1200.0)


def gen_chat_receive_out() -> List[float]:
    """Friendly deep two-note wood chime for messages outside the open chat."""
    buf = make_buf(0.38)
    mix_into(buf, voice_deep_wood(NOTE["F3"], 0.24, decay_tau=0.11, warmth=0.58, sub_gain=0.30), 0.0, 0.78)
    mix_into(buf, voice_warm_felt(NOTE["C4"], 0.30, decay_tau=0.14, sub_gain=0.24, depth=0.28), 0.09, 0.68)
    return polish(buf, target_db=-3.6, reverb_wet=0.18, room_scale=28, lowpass_hz=1380.0)


def gen_chat_hold() -> List[float]:
    """Deep haptic low-end thump on long-press."""
    buf = make_buf(0.14)
    mix_into(buf, voice_sub_drop(148.0, 74.0, 0.12, tau=0.042, sub_layer=True), 0.0, 0.94)
    mix_into(buf, voice_tactile_thock(0.08, f_body=170.0, seed=19), 0.0, 0.28)
    return polish(buf, target_db=-5.6, reverb_wet=0.0, highpass_hz=40.0, lowpass_hz=760.0)


def gen_chat_react() -> List[float]:
    """Warm buoyant upward pop when picking a reaction emoji."""
    buf = make_buf(0.22)
    mix_into(buf, voice_sub_drop(220.0, 420.0, 0.16, tau=0.065, sub_layer=True), 0.0, 0.72)
    mix_into(buf, voice_deep_wood(NOTE["C4"], 0.19, decay_tau=0.082, warmth=0.48, sub_gain=0.26), 0.03, 0.56)
    return polish(buf, target_db=-4.5, reverb_wet=0.14, room_scale=24, lowpass_hz=1300.0)


def gen_ui_useful() -> List[float]:
    """Rich warm positive double-tone for 'Useful' / upvote."""
    buf = make_buf(0.32)
    mix_into(buf, voice_deep_wood(NOTE["F3"], 0.25, decay_tau=0.11, warmth=0.58, sub_gain=0.28), 0.0, 0.70)
    mix_into(buf, voice_warm_felt(NOTE["A3"], 0.28, decay_tau=0.13, sub_gain=0.24, depth=0.26), 0.055, 0.72)
    return polish(buf, target_db=-4.0, reverb_wet=0.16, room_scale=26, lowpass_hz=1350.0)


def gen_ui_correct() -> List[float]:
    """Confident deep uplifting triad (F3 -> A3 -> C4) for right answers."""
    buf = make_buf(0.46)
    mix_into(buf, voice_deep_wood(NOTE["F3"], 0.28, decay_tau=0.12, warmth=0.62, sub_gain=0.30), 0.0, 0.78)
    mix_into(buf, voice_deep_wood(NOTE["A3"], 0.32, decay_tau=0.15, warmth=0.62, sub_gain=0.30), 0.08, 0.76)
    mix_into(buf, voice_warm_felt(NOTE["C4"], 0.36, decay_tau=0.18, sub_gain=0.28, depth=0.28), 0.16, 0.70)
    return polish(buf, target_db=-3.2, reverb_wet=0.18, room_scale=28, lowpass_hz=1450.0)


def gen_ui_wrong() -> List[float]:
    """Deep muted encouraging double-thud (D3 -> Bb2), gentle & grounded."""
    buf = make_buf(0.40)
    mix_into(buf, voice_deep_wood(NOTE["D3"], 0.24, decay_tau=0.10, warmth=0.38, sub_gain=0.35), 0.0, 0.84)
    mix_into(buf, voice_deep_wood(NOTE["Bb2"], 0.28, decay_tau=0.14, warmth=0.32, sub_gain=0.38), 0.12, 0.82)
    return polish(buf, target_db=-3.8, reverb_wet=0.10, room_scale=22, highpass_hz=42.0, lowpass_hz=920.0)


def gen_ui_success() -> List[float]:
    """Immersive warm Fmaj9 celebration chord roll (course/challenge complete)."""
    buf = make_buf(1.25)
    mix_into(buf, voice_warm_pad(NOTE["F2"], 1.15, attack_ms=48.0, decay_tau=0.72), 0.0, 0.42)
    arp = [
        (0.00, NOTE["F3"], 0.85, 0.56),
        (0.09, NOTE["A3"], 0.85, 0.58),
        (0.18, NOTE["C4"], 0.88, 0.62),
        (0.28, NOTE["E4"], 0.82, 0.38),
        (0.38, NOTE["F4"], 0.78, 0.52),
    ]
    for t, f, d, g in arp:
        mix_into(buf, voice_deep_wood(f, d, decay_tau=0.28, warmth=0.60, sub_gain=0.26), t, g * 0.68)
        mix_into(buf, voice_warm_felt(f, d, decay_tau=0.38, sub_gain=0.22, depth=0.28), t, g * 0.62)
    return polish(buf, target_db=-2.8, reverb_wet=0.26, room_scale=42, lowpass_hz=1550.0)


def gen_ui_flip() -> List[float]:
    """Tactile warm papery-wood card flip (no sharp high hiss)."""
    buf = voice_tactile_thock(dur_s=0.15, f_body=235.0, seed=31)
    return polish(buf, target_db=-6.2, reverb_wet=0.06, room_scale=18, highpass_hz=55.0, lowpass_hz=1100.0)


def gen_ui_tap() -> List[float]:
    """Ultra-clean subtle low-mid wooden click (full enough never to drop on Linux)."""
    buf = voice_tactile_thock(dur_s=0.11, f_body=210.0, seed=42)
    return polish(buf, target_db=-7.5, reverb_wet=0.0, highpass_hz=50.0, lowpass_hz=920.0)


def gen_ui_record_start() -> List[float]:
    """Smooth deep ascending cue for starting voice recording."""
    buf = make_buf(0.26)
    mix_into(buf, voice_sub_drop(NOTE["C3"], NOTE["G3"], 0.19, tau=0.080), 0.0, 0.84)
    mix_into(buf, voice_warm_felt(NOTE["G3"], 0.22, decay_tau=0.11, sub_gain=0.22, depth=0.24), 0.045, 0.55)
    return polish(buf, target_db=-4.2, reverb_wet=0.12, room_scale=22, lowpass_hz=1280.0)


def gen_ui_record_stop() -> List[float]:
    """Smooth deep descending cue for stopping/sending voice recording."""
    buf = make_buf(0.26)
    mix_into(buf, voice_sub_drop(NOTE["G3"], NOTE["C3"], 0.19, tau=0.080), 0.0, 0.84)
    mix_into(buf, voice_warm_felt(NOTE["C3"], 0.22, decay_tau=0.11, sub_gain=0.22, depth=0.24), 0.045, 0.55)
    return polish(buf, target_db=-4.2, reverb_wet=0.12, room_scale=22, lowpass_hz=1200.0)


def gen_ui_added() -> List[float]:
    """Warm reassuring double-knock when adding AI schedule tasks."""
    buf = make_buf(0.42)
    mix_into(buf, voice_deep_wood(NOTE["C3"], 0.26, decay_tau=0.12, warmth=0.58, sub_gain=0.30), 0.0, 0.78)
    mix_into(buf, voice_warm_felt(NOTE["F3"], 0.34, decay_tau=0.17, sub_gain=0.28, depth=0.28), 0.09, 0.80)
    return polish(buf, target_db=-3.6, reverb_wet=0.18, room_scale=28, lowpass_hz=1380.0)


def gen_ui_update_done() -> List[float]:
    """Rich velvety warm completion chord when an in-app update is ready."""
    buf = make_buf(0.92)
    mix_into(buf, voice_warm_pad(NOTE["F2"], 0.86, attack_ms=42.0, decay_tau=0.54), 0.0, 0.38)
    mix_into(buf, voice_warm_felt(NOTE["F3"], 0.80, decay_tau=0.38, sub_gain=0.24, depth=0.30), 0.0, 0.54)
    mix_into(buf, voice_warm_felt(NOTE["A3"], 0.76, decay_tau=0.34, sub_gain=0.20, depth=0.28), 0.075, 0.58)
    mix_into(buf, voice_warm_felt(NOTE["C4"], 0.72, decay_tau=0.32, sub_gain=0.18, depth=0.26), 0.15, 0.62)
    mix_into(buf, voice_warm_felt(NOTE["F4"], 0.64, decay_tau=0.28, sub_gain=0.14, depth=0.24), 0.23, 0.42)
    return polish(buf, target_db=-3.0, reverb_wet=0.26, room_scale=40, lowpass_hz=1480.0)


GENERATORS: dict[str, tuple[Callable[[], List[float]], bool]] = {
    # (generator_fn, copy_to_android_res_raw)
    "alarm_classic.wav": (gen_alarm_classic, True),
    "alarm_digital.wav": (gen_alarm_digital, True),
    "alarm_gentle.wav": (gen_alarm_gentle, True),
    "notif_message.wav": (gen_notif_message, True),
    "notif_reaction.wav": (gen_notif_reaction, True),
    "notif_comment.wav": (gen_notif_comment, True),
    "notif_friend.wav": (gen_notif_friend, True),
    "notif_update.wav": (gen_notif_update, True),
    "notif_default.wav": (gen_notif_default, True),
    "chat_send.wav": (gen_chat_send, False),
    "chat_receive_in.wav": (gen_chat_receive_in, False),
    "chat_receive_out.wav": (gen_chat_receive_out, False),
    "chat_hold.wav": (gen_chat_hold, False),
    "chat_react.wav": (gen_chat_react, False),
    "ui_useful.wav": (gen_ui_useful, False),
    "ui_correct.wav": (gen_ui_correct, False),
    "ui_wrong.wav": (gen_ui_wrong, False),
    "ui_success.wav": (gen_ui_success, False),
    "ui_flip.wav": (gen_ui_flip, False),
    "ui_tap.wav": (gen_ui_tap, False),
    "ui_record_start.wav": (gen_ui_record_start, False),
    "ui_record_stop.wav": (gen_ui_record_stop, False),
    "ui_added.wav": (gen_ui_added, False),
    "ui_update_done.wav": (gen_ui_update_done, False),
}


def approx_zcr_hz(buf: Sequence[float]) -> float:
    """Rough dominant frequency estimate via zero-crossing rate."""
    if len(buf) < 2:
        return 0.0
    crossings = 0
    prev = buf[0]
    for x in buf[1:]:
        if (prev < 0.0 <= x) or (prev >= 0.0 > x):
            crossings += 1
        prev = x
    dur = len(buf) / SR
    return (crossings / 2.0) / max(dur, 1e-6)


def main() -> None:
    ASSETS_AUDIO.mkdir(parents=True, exist_ok=True)
    ANDROID_RAW.mkdir(parents=True, exist_ok=True)

    sox_status = "enabled" if shutil.which("sox") else "unavailable (dry DSP only)"
    print(f"Generating {len(GENERATORS)} DEEP WARM WAV files @ {SR}Hz 16-bit mono (sox reverb: {sox_status})")

    total_bytes = 0
    for filename, (gen_fn, copy_raw) in GENERATORS.items():
        samples = gen_fn()
        out_path = ASSETS_AUDIO / filename
        write_wav(out_path, samples)
        size = out_path.stat().st_size
        total_bytes += size
        peak = max(abs(x) for x in samples)
        dur = len(samples) / SR
        db = 20.0 * math.log10(max(peak, 1e-6))
        zcr = approx_zcr_hz(samples)
        dc = sum(samples) / len(samples)
        raw_mark = " -> res/raw" if copy_raw else ""
        if copy_raw:
            shutil.copy2(out_path, ANDROID_RAW / filename)
        print(
            f"  {filename:24s} {dur:5.2f}s  {size // 1024:4d} KB  "
            f"peak={db:+5.1f} dB  ~{zcr:4.0f} Hz  dc={dc:+.5f}{raw_mark}"
        )

    print(f"Done! Total assets/audio size: {total_bytes / 1024 / 1024:.2f} MB")


if __name__ == "__main__":
    main()
