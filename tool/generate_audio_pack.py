#!/usr/bin/env python3
"""
Ngenou Studio Audio Pack Generator
----------------------------------
Synthesizes a cohesive, warm, modern set of 24 sound effects (alarms, system
notifications, chat sounds, and UI feedback) in a unified musical palette
(F major / D minor pentatonic, warm marimba / electric-piano / soft-glass timbres).

Output spec for every file:
  - WAV PCM 16-bit signed, mono, 44100 Hz
  - Zero DC offset, zero clipping, zero leading silence
  - Smooth zero-crossing fades (zero clicks/pops)
  - Subtle early reflections / soft room reverb via sox (optional, automatic)
  - Peak normalized to target dBFS per sound category

Usage:
  python3 tool/generate_audio_pack.py
"""

from __future__ import annotations

import array
import math
import os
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

# Exact musical frequencies (A4 = 440 Hz, warm F-major / pentatonic family)
NOTE = {
    "C4": 261.63,
    "D4": 293.66,
    "E4": 329.63,
    "F4": 349.23,
    "G4": 392.00,
    "A4": 440.00,
    "Bb4": 466.16,
    "B4": 493.88,
    "C5": 523.25,
    "D5": 587.33,
    "E5": 659.25,
    "F5": 698.46,
    "G5": 783.99,
    "A5": 880.00,
    "Bb5": 932.33,
    "C6": 1046.50,
    "D6": 1174.66,
    "E6": 1318.51,
    "F6": 1396.91,
    "G6": 1567.98,
    "A6": 1760.00,
}


# ── Buffer & DSP helpers ─────────────────────────────────────────────────────


def make_buf(duration_s: float) -> List[float]:
    return [0.0] * max(1, int(round(duration_s * SR)))


def mix_into(dst: List[float], src: Sequence[float], start_s: float = 0.0, gain: float = 1.0) -> None:
    offset = max(0, int(round(start_s * SR)))
    end = min(len(dst), offset + len(src))
    for i in range(offset, end):
        dst[i] += src[i - offset] * gain


def soft_clip(x: float, drive: float = 1.15) -> float:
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


def trim_leading_silence(buf: List[float], threshold: float = 0.004) -> List[float]:
    idx = 0
    n = len(buf)
    while idx < n and abs(buf[idx]) < threshold:
        idx += 1
    # Keep tiny 1ms pre-roll if possible for natural transient
    start = max(0, idx - int(0.001 * SR))
    return buf[start:]


def apply_fades(buf: List[float], fade_in_ms: float = 3.0, fade_out_ms: float = 18.0) -> List[float]:
    n = len(buf)
    out = list(buf)
    fi = min(n // 3, max(1, int(fade_in_ms * 0.001 * SR)))
    fo = min(n // 2, max(1, int(fade_out_ms * 0.001 * SR)))
    for i in range(fi):
        # Smooth half-cosine fade in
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


# ── Acoustic-inspired Instrument Voices ──────────────────────────────────────


def voice_marimba(
    freq: float,
    dur_s: float,
    attack_ms: float = 3.5,
    decay_tau: float = 0.22,
    brightness: float = 1.0,
) -> List[float]:
    """Warm wooden marimba / kalimba pluck with natural harmonic decay."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(attack_ms * 0.001 * SR))
    out = [0.0] * n
    rng = random.Random(int(freq * 100))

    # Fundamental + soft 2nd, 3rd, and woody 4th harmonic (classic marimba tuning)
    partials = [
        (1.0, 1.00, decay_tau),
        (2.0, 0.26 * brightness, decay_tau * 0.55),
        (3.0, 0.14 * brightness, decay_tau * 0.32),
        (4.0, 0.09 * brightness, decay_tau * 0.20),
    ]
    for i in range(n):
        t = i / SR
        att = 0.5 * (1.0 - math.cos(math.pi * i / att_n)) if i < att_n else 1.0
        val = 0.0
        for ratio, amp, tau in partials:
            val += amp * math.sin(TWO_PI * freq * ratio * t) * math.exp(-t / tau)
        # Very subtle mallet transient in first 8 ms
        if t < 0.008:
            val += 0.07 * brightness * rng.uniform(-1.0, 1.0) * math.exp(-t / 0.0022)
        out[i] = val * att
    return apply_fades(one_pole_lowpass(out, 5200.0 * brightness + 1600.0), 2.0, 16.0)


def voice_glass_bell(
    freq: float,
    dur_s: float,
    attack_ms: float = 4.0,
    decay_tau: float = 0.38,
    shimmer: float = 0.35,
) -> List[float]:
    """Clean crystalline glass/celesta bell (no harsh metallic ringing)."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(attack_ms * 0.001 * SR))
    out = [0.0] * n
    partials = [
        (1.0, 1.00, decay_tau),
        (2.001, 0.32 * shimmer, decay_tau * 0.72),
        (3.0, 0.15 * shimmer, decay_tau * 0.45),
        (4.02, 0.06 * shimmer, decay_tau * 0.28),
    ]
    for i in range(n):
        t = i / SR
        att = 0.5 * (1.0 - math.cos(math.pi * i / att_n)) if i < att_n else 1.0
        # Gentle chorus warmth on fundamental
        detune = 0.0018 * math.sin(TWO_PI * 3.2 * t)
        val = math.sin(TWO_PI * freq * (1.0 + detune) * t) * math.exp(-t / decay_tau)
        for ratio, amp, tau in partials[1:]:
            val += amp * math.sin(TWO_PI * freq * ratio * t) * math.exp(-t / tau)
        out[i] = val * att
    return apply_fades(out, 2.5, 22.0)


def voice_rhodes_pad(freq: float, dur_s: float, decay_tau: float = 0.85) -> List[float]:
    """Airy warm electric-piano tone for gentle alarms and success resolves."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(0.018 * SR))
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        att = 0.5 * (1.0 - math.cos(math.pi * i / att_n)) if i < att_n else 1.0
        trem = 0.90 + 0.10 * math.sin(TWO_PI * 3.6 * t)
        mod = 0.45 * math.exp(-t / 0.14) * math.sin(TWO_PI * freq * 2.0 * t)
        v = math.sin(TWO_PI * freq * t + mod) * math.exp(-t / decay_tau)
        v += 0.18 * math.sin(TWO_PI * freq * 2.0 * t) * math.exp(-t / (decay_tau * 0.45))
        v += 0.06 * math.sin(TWO_PI * freq * 3.0 * t) * math.exp(-t / (decay_tau * 0.25))
        out[i] = v * att * trem
    return apply_fades(one_pole_lowpass(out, 3600.0), 6.0, 60.0)


def voice_bubble_pop(f_start: float, f_end: float, dur_s: float, tau: float = 0.045) -> List[float]:
    """Smooth pitched sine glide ('pop' / bubble) ideal for chat & taps."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(0.0025 * SR))
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        prog = min(1.0, t / max(1e-4, dur_s * 0.72))
        ease = 1.0 - (1.0 - prog) ** 2.2
        freq = f_start + (f_end - f_start) * ease
        phase += TWO_PI * freq / SR
        att = 0.5 * (1.0 - math.cos(math.pi * i / att_n)) if i < att_n else 1.0
        env = att * math.exp(-t / tau)
        val = math.sin(phase) + 0.16 * math.sin(phase * 2.0) * math.exp(-t / (tau * 0.5))
        out[i] = val * env
    return apply_fades(out, 1.5, 14.0)


def voice_soft_pulse(freq: float, dur_s: float) -> List[float]:
    """Rounded modern digital pulse (filtered odd harmonics, never harsh)."""
    n = max(1, int(round(dur_s * SR)))
    att_n = max(1, int(0.006 * SR))
    rel_n = max(1, int(0.032 * SR))
    out = [0.0] * n
    for i in range(n):
        t = i / SR
        if i < att_n:
            env = 0.5 * (1.0 - math.cos(math.pi * i / att_n))
        elif i >= n - rel_n:
            r = n - 1 - i
            env = 0.5 * (1.0 - math.cos(math.pi * r / rel_n))
        else:
            env = 1.0 - 0.15 * (t / dur_s)
        val = (
            math.sin(TWO_PI * freq * t)
            + 0.24 * math.sin(TWO_PI * freq * 3.0 * t) * math.exp(-t / 0.10)
            + 0.10 * math.sin(TWO_PI * freq * 2.0 * t)
        )
        out[i] = val * env
    return one_pole_lowpass(out, 2800.0)


def voice_filtered_tick(dur_s: float = 0.09, f_center: float = 1900.0, seed: int = 7) -> List[float]:
    """Crisp papery/tactile tick for flashcard flips and subtle UI taps."""
    n = max(1, int(round(dur_s * SR)))
    rng = random.Random(seed)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    shaped = [noise[i] * math.exp(-(i / SR) / (dur_s * 0.26)) for i in range(n)]
    band = one_pole_highpass(one_pole_lowpass(shaped, f_center * 1.45), f_center * 0.45)
    body = voice_bubble_pop(f_center * 0.26, f_center * 0.14, dur_s, tau=dur_s * 0.25)
    out = [0.70 * band[i] + 0.55 * body[i] for i in range(n)]
    return apply_fades(out, 1.0, 12.0)


# ── Optional sox warm room polish ────────────────────────────────────────────


def polish_with_sox(
    buf: List[float],
    target_db: float,
    reverb_wet: float = 0.0,
    room_scale: int = 28,
    highpass_hz: float = 65.0,
) -> List[float]:
    buf = remove_dc(buf)
    buf = one_pole_highpass(buf, highpass_hz)
    buf = [soft_clip(x, 1.12) for x in buf]
    buf = trim_leading_silence(buf, threshold=0.003)

    sox_bin = shutil.which("sox")
    if sox_bin and reverb_wet > 0.0:
        with tempfile.TemporaryDirectory() as td:
            in_p = Path(td) / "in.wav"
            out_p = Path(td) / "out.wav"
            # Add short tail for reverb bloom
            padded = list(buf) + [0.0] * int(0.32 * SR)
            write_wav(in_p, normalize_db(padded, -6.0))
            wet_pct = max(5, min(55, int(round(reverb_wet * 100))))
            cmd = [
                sox_bin,
                str(in_p),
                str(out_p),
                "reverb",
                str(wet_pct),
                "65",
                str(room_scale),
                "100",
                "0",
                "-2",
            ]
            res = subprocess.run(cmd, capture_output=True)
            if res.returncode == 0 and out_p.exists():
                wet_buf = read_wav(out_p)
                # Keep original tail + gentle reverb decay, trim silence tail
                end = len(wet_buf)
                while end > len(buf) and abs(wet_buf[end - 1]) < 0.0018:
                    end -= 1
                buf = wet_buf[:end]

    buf = remove_dc(buf)
    buf = apply_fades(buf, fade_in_ms=2.0, fade_out_ms=20.0)
    buf = normalize_db(buf, target_db)
    return buf


# ── Sound Recipes (24 cohesive sounds for Ngenou) ────────────────────────────


def gen_alarm_classic() -> List[float]:
    """Warm unmistakable bright chime alarm (2 gentle rising phrases)."""
    buf = make_buf(3.0)
    phrase = [(NOTE["F5"], 0.00), (NOTE["A5"], 0.14), (NOTE["C6"], 0.28), (NOTE["F6"], 0.44)]
    for rep_start in (0.0, 1.32):
        for freq, dt in phrase:
            mix_into(buf, voice_glass_bell(freq, 0.95, decay_tau=0.38, shimmer=0.45), rep_start + dt, 0.72)
            mix_into(buf, voice_marimba(freq * 0.5, 0.55, decay_tau=0.22, brightness=0.8), rep_start + dt, 0.34)
    return polish_with_sox(buf, target_db=-2.8, reverb_wet=0.24, room_scale=34)


def gen_alarm_digital() -> List[float]:
    """Modern soft-pulse digital alarm (clean rhythmic double-double chime)."""
    buf = make_buf(1.95)
    hits = [
        (0.00, NOTE["C6"], 0.11),
        (0.15, NOTE["E6"], 0.11),
        (0.32, NOTE["C6"], 0.11),
        (0.47, NOTE["E6"], 0.14),
        (0.96, NOTE["C6"], 0.11),
        (1.11, NOTE["E6"], 0.11),
        (1.28, NOTE["G6"], 0.12),
        (1.44, NOTE["E6"], 0.22),
    ]
    for t, f, d in hits:
        mix_into(buf, voice_soft_pulse(f, d), t, 0.65)
        mix_into(buf, voice_glass_bell(f, d + 0.18, decay_tau=0.14, shimmer=0.25), t, 0.22)
    return polish_with_sox(buf, target_db=-3.0, reverb_wet=0.14, room_scale=22)


def gen_alarm_gentle() -> List[float]:
    """Serene warm Rhodes + marimba Fmaj9 swell."""
    buf = make_buf(3.3)
    notes = [
        (0.00, NOTE["F4"], 2.4, 0.55),
        (0.24, NOTE["A4"], 2.2, 0.45),
        (0.48, NOTE["C5"], 2.0, 0.42),
        (0.74, NOTE["E5"], 1.9, 0.38),
        (1.02, NOTE["G5"], 1.8, 0.34),
        (1.58, NOTE["C5"], 1.5, 0.30),
        (1.86, NOTE["F5"], 1.4, 0.36),
    ]
    for t, f, d, g in notes:
        mix_into(buf, voice_rhodes_pad(f, d, decay_tau=0.78), t, g)
        mix_into(buf, voice_glass_bell(f * 2.0, 0.9, decay_tau=0.35, shimmer=0.2), t, g * 0.18)
    return polish_with_sox(buf, target_db=-3.2, reverb_wet=0.30, room_scale=44)


def gen_notif_message() -> List[float]:
    """Signature warm two-tone pop-chime for incoming messages."""
    buf = make_buf(0.50)
    mix_into(buf, voice_marimba(NOTE["F5"], 0.28, decay_tau=0.11, brightness=1.0), 0.0, 0.80)
    mix_into(buf, voice_bubble_pop(NOTE["C5"], NOTE["G5"], 0.14, tau=0.055), 0.0, 0.32)
    mix_into(buf, voice_glass_bell(NOTE["C6"], 0.40, decay_tau=0.18, shimmer=0.32), 0.095, 0.65)
    return polish_with_sox(buf, target_db=-3.0, reverb_wet=0.18, room_scale=26)


def gen_notif_reaction() -> List[float]:
    """Short sparkling glass tap for reactions/likes."""
    buf = make_buf(0.32)
    mix_into(buf, voice_glass_bell(NOTE["A5"], 0.26, decay_tau=0.10, shimmer=0.45), 0.0, 0.62)
    mix_into(buf, voice_bubble_pop(NOTE["F5"], NOTE["C6"], 0.12, tau=0.042), 0.0, 0.42)
    return polish_with_sox(buf, target_db=-4.2, reverb_wet=0.16, room_scale=24)


def gen_notif_comment() -> List[float]:
    """Distinct warm double-pluck marimba for post comments."""
    buf = make_buf(0.48)
    mix_into(buf, voice_marimba(NOTE["G5"], 0.25, decay_tau=0.11, brightness=1.05), 0.0, 0.72)
    mix_into(buf, voice_marimba(NOTE["A5"], 0.32, decay_tau=0.16, brightness=1.05), 0.11, 0.82)
    mix_into(buf, voice_glass_bell(NOTE["E6"], 0.34, decay_tau=0.14, shimmer=0.25), 0.11, 0.25)
    return polish_with_sox(buf, target_db=-3.2, reverb_wet=0.18, room_scale=26)


def gen_notif_friend() -> List[float]:
    """Warm friendly ascending triad (C5-F5-A5) for friend requests."""
    buf = make_buf(0.68)
    mix_into(buf, voice_marimba(NOTE["C5"], 0.36, decay_tau=0.18, brightness=0.95), 0.0, 0.68)
    mix_into(buf, voice_marimba(NOTE["F5"], 0.42, decay_tau=0.20, brightness=1.0), 0.10, 0.74)
    mix_into(buf, voice_glass_bell(NOTE["A5"], 0.54, decay_tau=0.26, shimmer=0.32), 0.20, 0.66)
    return polish_with_sox(buf, target_db=-3.0, reverb_wet=0.22, room_scale=32)


def gen_notif_update() -> List[float]:
    """Distinctive shimmering 3-note chime announcing a new Ngenou version."""
    buf = make_buf(0.90)
    seq = [
        (0.00, NOTE["F5"], 0.60, 0.58),
        (0.11, NOTE["A5"], 0.66, 0.64),
        (0.22, NOTE["C6"], 0.68, 0.70),
        (0.35, NOTE["F6"], 0.55, 0.42),
    ]
    for t, f, d, g in seq:
        mix_into(buf, voice_glass_bell(f, d, decay_tau=0.28, shimmer=0.45), t, g)
        mix_into(buf, voice_rhodes_pad(f * 0.5, d + 0.1, decay_tau=0.35), t, g * 0.28)
    return polish_with_sox(buf, target_db=-2.8, reverb_wet=0.26, room_scale=38)


def gen_notif_default() -> List[float]:
    """Clean neutral bell chime for general system alerts."""
    buf = make_buf(0.52)
    mix_into(buf, voice_glass_bell(NOTE["E5"], 0.42, decay_tau=0.18, shimmer=0.28), 0.0, 0.62)
    mix_into(buf, voice_marimba(NOTE["A5"], 0.36, decay_tau=0.16, brightness=0.88), 0.08, 0.60)
    return polish_with_sox(buf, target_db=-3.4, reverb_wet=0.20, room_scale=28)


def gen_chat_send() -> List[float]:
    """Snappy airy upward pop-whoosh for sent messages."""
    buf = make_buf(0.13)
    mix_into(buf, voice_bubble_pop(360.0, 740.0, 0.11, tau=0.042), 0.0, 0.85)
    mix_into(buf, voice_filtered_tick(0.05, f_center=2600.0, seed=11), 0.0, 0.18)
    return polish_with_sox(buf, target_db=-5.0, reverb_wet=0.0, highpass_hz=120.0)


def gen_chat_receive_in() -> List[float]:
    """Delicate water-drop marimba pop for incoming message inside active chat."""
    buf = make_buf(0.16)
    mix_into(buf, voice_bubble_pop(620.0, 440.0, 0.12, tau=0.046), 0.0, 0.72)
    mix_into(buf, voice_marimba(NOTE["F5"], 0.14, decay_tau=0.065, brightness=0.75), 0.0, 0.45)
    return polish_with_sox(buf, target_db=-5.2, reverb_wet=0.08, room_scale=18)


def gen_chat_receive_out() -> List[float]:
    """Friendly soft two-note chime for messages received outside current chat."""
    buf = make_buf(0.30)
    mix_into(buf, voice_marimba(NOTE["F5"], 0.19, decay_tau=0.085, brightness=0.95), 0.0, 0.72)
    mix_into(buf, voice_glass_bell(NOTE["C6"], 0.24, decay_tau=0.11, shimmer=0.30), 0.085, 0.62)
    return polish_with_sox(buf, target_db=-4.0, reverb_wet=0.14, room_scale=22)


def gen_chat_hold() -> List[float]:
    """Soft tactile wooden haptic thump on long-press."""
    buf = make_buf(0.08)
    mix_into(buf, voice_bubble_pop(260.0, 140.0, 0.065, tau=0.022), 0.0, 0.85)
    mix_into(buf, voice_filtered_tick(0.035, f_center=1100.0, seed=19), 0.0, 0.22)
    return polish_with_sox(buf, target_db=-7.5, reverb_wet=0.0, highpass_hz=80.0)


def gen_chat_react() -> List[float]:
    """Playful light upward sparkle when adding a reaction emoji."""
    buf = make_buf(0.16)
    mix_into(buf, voice_bubble_pop(540.0, 1080.0, 0.11, tau=0.044), 0.0, 0.65)
    mix_into(buf, voice_glass_bell(NOTE["C6"], 0.14, decay_tau=0.065, shimmer=0.45), 0.025, 0.55)
    return polish_with_sox(buf, target_db=-5.2, reverb_wet=0.10, room_scale=18)


def gen_ui_useful() -> List[float]:
    """Warm resonant bright bell for 'Useful' / upvote."""
    buf = make_buf(0.26)
    mix_into(buf, voice_glass_bell(NOTE["A5"], 0.22, decay_tau=0.10, shimmer=0.38), 0.0, 0.65)
    mix_into(buf, voice_marimba(NOTE["C6"], 0.20, decay_tau=0.09, brightness=1.0), 0.045, 0.58)
    return polish_with_sox(buf, target_db=-4.5, reverb_wet=0.14, room_scale=22)


def gen_ui_correct() -> List[float]:
    """Crisp uplifting major-third chime (F5 -> A5 -> C6) for right answers."""
    buf = make_buf(0.38)
    mix_into(buf, voice_marimba(NOTE["F5"], 0.24, decay_tau=0.10, brightness=1.1), 0.0, 0.72)
    mix_into(buf, voice_glass_bell(NOTE["A5"], 0.28, decay_tau=0.14, shimmer=0.35), 0.075, 0.68)
    mix_into(buf, voice_glass_bell(NOTE["C6"], 0.30, decay_tau=0.16, shimmer=0.40), 0.145, 0.58)
    return polish_with_sox(buf, target_db=-3.5, reverb_wet=0.16, room_scale=24)


def gen_ui_wrong() -> List[float]:
    """Gentle muted wooden descending interval (F4 -> D4), encouraging & non-harsh."""
    buf = make_buf(0.34)
    mix_into(buf, voice_marimba(NOTE["F4"], 0.20, decay_tau=0.09, brightness=0.55), 0.0, 0.78)
    mix_into(buf, voice_marimba(NOTE["D4"], 0.24, decay_tau=0.12, brightness=0.45), 0.11, 0.72)
    return polish_with_sox(buf, target_db=-4.5, reverb_wet=0.08, room_scale=18, highpass_hz=90.0)


def gen_ui_success() -> List[float]:
    """Joyful polished Fmaj9 celebration arpeggio (course/challenge complete)."""
    buf = make_buf(1.10)
    arp = [
        (0.00, NOTE["F4"], 0.75, 0.45),
        (0.08, NOTE["A4"], 0.75, 0.48),
        (0.16, NOTE["C5"], 0.80, 0.52),
        (0.24, NOTE["F5"], 0.85, 0.62),
        (0.34, NOTE["A5"], 0.72, 0.58),
        (0.44, NOTE["C6"], 0.64, 0.54),
    ]
    for t, f, d, g in arp:
        mix_into(buf, voice_marimba(f, d, decay_tau=0.24, brightness=1.05), t, g * 0.65)
        mix_into(buf, voice_glass_bell(f, d, decay_tau=0.34, shimmer=0.38), t, g * 0.65)
    mix_into(buf, voice_rhodes_pad(NOTE["F5"], 0.72, decay_tau=0.42), 0.36, 0.28)
    return polish_with_sox(buf, target_db=-2.8, reverb_wet=0.24, room_scale=36)


def gen_ui_flip() -> List[float]:
    """Light papery card-flip swish tick."""
    buf = voice_filtered_tick(dur_s=0.11, f_center=2100.0, seed=31)
    return polish_with_sox(buf, target_db=-7.5, reverb_wet=0.0, highpass_hz=280.0)


def gen_ui_tap() -> List[float]:
    """Ultra-subtle tactile click for buttons & toggles."""
    buf = voice_filtered_tick(dur_s=0.045, f_center=1700.0, seed=42)
    return polish_with_sox(buf, target_db=-10.0, reverb_wet=0.0, highpass_hz=180.0)


def gen_ui_record_start() -> List[float]:
    """Clean ascending cue tone for starting voice recording."""
    buf = make_buf(0.20)
    mix_into(buf, voice_bubble_pop(NOTE["C5"], NOTE["G5"], 0.14, tau=0.06), 0.0, 0.78)
    mix_into(buf, voice_glass_bell(NOTE["G5"], 0.16, decay_tau=0.075, shimmer=0.22), 0.04, 0.45)
    return polish_with_sox(buf, target_db=-5.0, reverb_wet=0.06, room_scale=16)


def gen_ui_record_stop() -> List[float]:
    """Clean descending cue tone for stopping/sending voice recording."""
    buf = make_buf(0.20)
    mix_into(buf, voice_bubble_pop(NOTE["G5"], NOTE["C5"], 0.14, tau=0.06), 0.0, 0.78)
    mix_into(buf, voice_glass_bell(NOTE["C5"], 0.16, decay_tau=0.075, shimmer=0.22), 0.04, 0.42)
    return polish_with_sox(buf, target_db=-5.0, reverb_wet=0.06, room_scale=16)


def gen_ui_added() -> List[float]:
    """Crisp reassuring double confirmation when adding AI schedule tasks."""
    buf = make_buf(0.36)
    mix_into(buf, voice_marimba(NOTE["C5"], 0.22, decay_tau=0.09, brightness=1.0), 0.0, 0.70)
    mix_into(buf, voice_glass_bell(NOTE["F5"], 0.28, decay_tau=0.14, shimmer=0.35), 0.08, 0.72)
    return polish_with_sox(buf, target_db=-4.0, reverb_wet=0.16, room_scale=24)


def gen_ui_update_done() -> List[float]:
    """Satisfying warm completion chord when an in-app update finishes downloading."""
    buf = make_buf(0.76)
    mix_into(buf, voice_rhodes_pad(NOTE["F5"], 0.70, decay_tau=0.34), 0.0, 0.46)
    mix_into(buf, voice_glass_bell(NOTE["A5"], 0.68, decay_tau=0.30, shimmer=0.38), 0.06, 0.56)
    mix_into(buf, voice_glass_bell(NOTE["C6"], 0.66, decay_tau=0.30, shimmer=0.40), 0.13, 0.60)
    mix_into(buf, voice_glass_bell(NOTE["F6"], 0.58, decay_tau=0.26, shimmer=0.42), 0.21, 0.44)
    return polish_with_sox(buf, target_db=-3.2, reverb_wet=0.24, room_scale=34)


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


def main() -> None:
    ASSETS_AUDIO.mkdir(parents=True, exist_ok=True)
    ANDROID_RAW.mkdir(parents=True, exist_ok=True)

    sox_status = "enabled" if shutil.which("sox") else "unavailable (dry DSP only)"
    print(f"Generating {len(GENERATORS)} WAV files @ {SR}Hz 16-bit mono (sox reverb: {sox_status})")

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
        raw_mark = " -> res/raw" if copy_raw else ""
        if copy_raw:
            shutil.copy2(out_path, ANDROID_RAW / filename)
        print(f"  {filename:24s} {dur:5.2f}s  {size // 1024:4d} KB  peak={db:+5.1f} dB{raw_mark}")

    print(f"Done! Total assets/audio size: {total_bytes / 1024 / 1024:.2f} MB")


if __name__ == "__main__":
    main()
