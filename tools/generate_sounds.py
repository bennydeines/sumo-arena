#!/usr/bin/env python3
"""Erzeugt alle Soundeffekte und die Taiko-Musik von Sumo Arena als WAV-Dateien.

Alles wird synthetisch berechnet (Sinus, Rauschen, Filter): keine fremden
Aufnahmen, also keine Lizenzfragen. Wer eigene Sounds möchte, ersetzt einfach die
Dateien in audio/ (gleicher Dateiname), das Spiel lädt sie automatisch.

Aufruf im Projektordner (braucht Python 3 und numpy: pip install numpy):
    python tools/generate_sounds.py
"""

import wave
import zlib
from pathlib import Path

import numpy as np

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "audio"
rng = np.random.default_rng(7)


# --- Bausteine ----------------------------------------------------------------

def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def sweep(f_start, f_end, seconds, curve=1.0):
    """Sinus, dessen Tonhöhe von f_start nach f_end gleitet."""
    t = t_axis(seconds)
    k = (t / seconds) ** curve
    freq = f_start + (f_end - f_start) * k
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE)


def noise(seconds):
    return rng.uniform(-1.0, 1.0, int(seconds * RATE))


def lowpass(signal, cutoff):
    """Einfacher Tiefpass. cutoff: feste Frequenz oder Array pro Sample."""
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=float), signal.shape)
    alpha = 1.0 - np.exp(-2.0 * np.pi * cutoff / RATE)
    out = np.empty_like(signal)
    acc = 0.0
    for i, (x, a) in enumerate(zip(signal, alpha)):
        acc += a * (x - acc)
        out[i] = acc
    return out


def env_exp(seconds, decay, attack=0.002):
    """Kurzer Anstieg, dann exponentielles Abklingen (decay = Zeitkonstante in s)."""
    t = t_axis(seconds)
    env = np.exp(-t / decay)
    attack_n = max(1, int(attack * RATE))
    env[:attack_n] *= np.linspace(0, 1, attack_n)
    return env


def env_ad(seconds, peak_at):
    """Steigt bis peak_at (0..1 der Länge) und fällt dann wieder auf 0."""
    t = t_axis(seconds) / seconds
    return np.where(t < peak_at, t / peak_at, (1 - t) / (1 - peak_at))


def tone(freq, seconds, decay, harmonics=(1.0, 0.35, 0.15)):
    t = t_axis(seconds)
    wave_ = sum(a * np.sin(2 * np.pi * freq * (i + 1) * t) for i, a in enumerate(harmonics))
    return wave_ * env_exp(seconds, decay)


def mix(length, *parts):
    """Legt (Startzeit, Signal)-Paare in einen Puffer der Länge length (Sekunden)."""
    out = np.zeros(int(length * RATE))
    for start, sig in parts:
        i = int(start * RATE)
        n = min(len(sig), len(out) - i)
        out[i:i + n] += sig[:n]
    return out


def save(name, signal, peak=0.9):
    signal = np.asarray(signal, dtype=float)
    fade = min(len(signal), int(0.005 * RATE))
    signal[-fade:] *= np.linspace(1, 0, fade)  # kein Knacksen am Ende
    signal = signal / (np.max(np.abs(signal)) + 1e-9) * peak
    data = (signal * 32767).astype("<i2").tobytes()
    OUT.mkdir(exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data)
    print(f"audio/{name}.wav  {len(signal) / RATE:.2f} s")


# --- Soundeffekte -------------------------------------------------------------

def make_tick():
    return tone(880, 0.15, 0.04)


def make_go():
    return tone(1046, 0.5, 0.18) + 0.8 * tone(1318, 0.5, 0.18) + 0.6 * tone(1568, 0.5, 0.18)


def make_jump():
    return sweep(260, 720, 0.2, curve=0.6) * env_exp(0.2, 0.08) * 0.8


def make_dash():
    d = 0.32
    cutoff = 400 + 5000 * env_ad(d, 0.3)
    return lowpass(noise(d), cutoff) * env_ad(d, 0.25) * 2.5


def make_bump():
    d = 0.18
    body = sweep(140, 55, d, curve=0.5) * env_exp(d, 0.06)
    click = lowpass(noise(d), 2500) * env_exp(d, 0.008)
    return body + 0.5 * click


def make_hit():
    d = 0.45
    body = np.tanh(2.5 * sweep(110, 38, d, curve=0.4) * env_exp(d, 0.14))
    crack = lowpass(noise(d), 4000) * env_exp(d, 0.025)
    return body + 0.8 * crack


def make_fall():
    d = 0.9
    t = t_axis(d)
    freq = 1300 * (0.25 ** (t / d)) * (1 + 0.02 * np.sin(2 * np.pi * 7 * t))
    whistle = np.sin(2 * np.pi * np.cumsum(freq) / RATE)
    return whistle * env_ad(d, 0.08) * 0.7


def make_splash():
    d = 0.8
    wash = lowpass(noise(d), 1800 * env_exp(d, 0.25) + 200) * env_exp(d, 0.22, attack=0.01)
    parts = [(0.0, wash * 3.0)]
    for _ in range(7):  # Blubbern
        start = rng.uniform(0.05, 0.5)
        f = rng.uniform(500, 1200)
        parts.append((start, sweep(f, f * 1.8, 0.06) * env_exp(0.06, 0.02) * 0.25))
    return mix(d, *parts)


def make_rumble():
    d = 1.6
    t = t_axis(d)
    low = lowpass(lowpass(noise(d), 120), 120) * 12
    tremolo = 0.6 + 0.4 * np.sin(2 * np.pi * 9 * t)
    return np.tanh(low * tremolo) * env_ad(d, 0.15)


def make_win():
    notes = [523, 659, 784, 1046]
    return mix(0.9, *[(i * 0.11, tone(f, 0.5, 0.15)) for i, f in enumerate(notes)])


def make_champion():
    melody = [(0.00, 392), (0.15, 392), (0.30, 523), (0.60, 659), (0.75, 523), (0.90, 659)]
    parts = [(start, tone(f, 0.6, 0.2)) for start, f in melody]
    parts += [(1.05, tone(f, 1.2, 0.45) * 0.7) for f in (523, 659, 784, 1046)]  # Schlussakkord
    return mix(2.3, *parts)


def make_draw():
    return mix(0.7, (0.0, tone(392, 0.4, 0.15)), (0.22, tone(311, 0.45, 0.18)))


def make_spawn():
    """Leises „Blubb“, wenn ein Power-up erscheint."""
    return sweep(300, 900, 0.18, curve=2.0) * env_exp(0.18, 0.06) * 0.7


def make_powerup():
    """Schnelles, aufsteigendes Glitzern beim Einsammeln."""
    notes = [784, 988, 1175, 1568, 1976]
    return mix(0.6, *[(i * 0.05, tone(f, 0.3, 0.1, harmonics=(1.0, 0.2))) for i, f in enumerate(notes)])


def make_powerdown():
    """Zwei absteigende Töne, wenn die Wirkung endet."""
    return mix(0.5, (0.0, tone(784, 0.25, 0.08)), (0.12, tone(523, 0.35, 0.12))) * 0.6


def make_shockwave():
    """Tiefer Knall mit Druckwelle."""
    d = 1.0
    boom = np.tanh(3.0 * sweep(80, 30, d, curve=0.3) * env_exp(d, 0.3))
    whoosh = lowpass(noise(d), 300 + 3000 * env_exp(d, 0.2)) * env_ad(d, 0.05) * 1.5
    return boom + whoosh


def make_wind():
    """Heulende Windböe: gefiltertes Rauschen, das an- und abschwillt."""
    d = 3.4
    t = t_axis(d)
    swell = env_ad(d, 0.45) ** 1.5
    cutoff = 250 + 1400 * swell + 200 * np.sin(2 * np.pi * 0.9 * t)
    hiss = noise(d)
    band = lowpass(hiss, cutoff) - lowpass(hiss, 120)  # Bandpass: ohne tiefes Brummen
    howl = sweep(380, 520, d, curve=1.0) * 0.08 * swell  # leises Pfeifen
    return (band * 3.0 + howl) * swell


# --- Techniken und Hindernisse ------------------------------------------------

def make_grab():
    """Klatschen der Hände auf den Gürtel (Packen)."""
    d = 0.16
    slap = lowpass(noise(d), 3500) * env_exp(d, 0.015)
    thump = sweep(180, 90, d, curve=0.5) * env_exp(d, 0.04)
    return slap * 1.4 + thump * 0.6


def make_throw():
    """Wurf: Schwung (Rauschen steigt) und dumpfer Aufprall."""
    d = 0.55
    cutoff = 300 + 4000 * env_ad(d, 0.35)
    swing = lowpass(noise(d), cutoff) * env_ad(d, 0.35) * 2.0
    body = np.tanh(2.2 * sweep(120, 45, 0.35, curve=0.4) * env_exp(0.35, 0.12))
    return mix(d, (0.0, swing), (0.17, body))


def make_block():
    """Stemmen hält: hölzernes Klacken mit tiefem Nachhall."""
    d = 0.3
    clack = tone(620, d, 0.025, harmonics=(1.0, 0.6, 0.3)) + lowpass(noise(d), 5000) * env_exp(d, 0.006)
    low = sweep(100, 70, d) * env_exp(d, 0.09)
    return clack + 0.7 * low


def make_tachiai():
    """Perfekter Start: Taiko-Schlag mit Rand-Klack."""
    return mix(0.7, (0.0, taiko_ka() * 0.8), (0.03, taiko_don(0.65)))


def make_foul():
    """Fehlstart: zwei tiefe, kratzige Töne."""
    def buzz(f, d):
        t = t_axis(d)
        return np.sign(np.sin(2 * np.pi * f * t)) * env_exp(d, d * 0.6) * 0.4
    return lowpass(mix(0.55, (0.0, buzz(180, 0.22)), (0.25, buzz(140, 0.3))), 1800)


def make_djump():
    """Doppelsprung: höher und luftiger als der normale Sprung."""
    d = 0.22
    chirp = sweep(520, 1300, d, curve=0.5) * env_exp(d, 0.07) * 0.6
    puff = lowpass(noise(d), 2000) * env_exp(d, 0.03) * 0.5
    return chirp + puff


def make_boing():
    """Taiko-Prallpolster: Trommel mit hochschnellender Tonhöhe."""
    d = 0.5
    t = t_axis(d)
    freq = 90 + 160 * (1 - np.exp(-t / 0.05)) * np.exp(-t / 0.25) + 40 * np.sin(2 * np.pi * 14 * t) * np.exp(-t / 0.15)
    body = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * env_exp(d, 0.18)
    return np.tanh(1.6 * body) + 0.3 * taiko_ka(d)


def make_whack():
    """Bambusbalken trifft: hohles Klonk."""
    d = 0.35
    hollow = tone(330, d, 0.06, harmonics=(1.0, 0.0, 0.5, 0.0, 0.25)) + tone(495, d, 0.04) * 0.5
    crack = lowpass(noise(d), 6000) * env_exp(d, 0.008)
    return hollow + crack


# --- Musik: Taiko-Loop --------------------------------------------------------

def taiko_don(d=0.6):
    """Große Trommel."""
    body = np.tanh(1.8 * sweep(95, 55, d, curve=0.3) * env_exp(d, 0.22))
    skin = lowpass(noise(d), 900) * env_exp(d, 0.03)
    return body + 0.4 * skin


def taiko_ka(d=0.08):
    """Schlag auf den Rand."""
    return lowpass(noise(d), 6000) * env_exp(d, 0.012) + 0.3 * tone(1800, d, 0.01)


def pluck(freq, d=0.9):
    """Gezupfte Saite (Karplus-Strong), klingt entfernt nach Shamisen."""
    n = int(d * RATE)
    period = int(RATE / freq)
    buf = rng.uniform(-1, 1, period)
    out = np.empty(n)
    for i in range(n):
        j = i % period
        out[i] = buf[j]
        buf[j] = 0.498 * (buf[j] + buf[(j + 1) % period])
    return out * env_exp(d, 0.35)


def make_music():
    bpm = 112
    step = 60 / bpm / 4  # Sechzehntel
    bars = 4
    length = bars * 16 * step
    # Ein Takt: D = große Trommel, K = Rand, . = Pause
    patterns = [
        "D...D...D.K.D...",
        "D...D...D.KKD.K.",
        "D...D...D.K.D...",
        "D.K.D.K.DDK.DKKK",
    ]
    parts = []
    for bar, pattern in enumerate(patterns):
        for i, hit in enumerate(pattern):
            start = (bar * 16 + i) * step
            if hit == "D":
                accent = 1.0 if i % 4 == 0 else 0.75
                parts.append((start, taiko_don() * accent))
            elif hit == "K":
                parts.append((start, taiko_ka() * 0.5))
    # Pentatonische Melodie (Miyako-bushi auf E): eine Note pro Viertel, mit Pausen
    scale = {"E": 329.6, "F": 349.2, "A": 440.0, "B": 493.9, "C": 523.3, "e": 659.3}
    melody = "E.A.B.C.B.A.F.E.A.B.e.C.B.A.B..."
    for i, note in enumerate(melody):
        if note != ".":
            parts.append((i * 2 * step, pluck(scale[note]) * 0.35))
    return mix(length, *parts)


if __name__ == "__main__":
    sounds = {
        "tick": make_tick, "go": make_go, "jump": make_jump, "dash": make_dash,
        "bump": make_bump, "hit": make_hit, "fall": make_fall, "splash": make_splash,
        "rumble": make_rumble, "win": make_win, "champion": make_champion,
        "draw": make_draw, "spawn": make_spawn, "powerup": make_powerup,
        "powerdown": make_powerdown, "shockwave": make_shockwave, "wind": make_wind,
        "grab": make_grab, "throw": make_throw, "block": make_block, "tachiai": make_tachiai,
        "foul": make_foul, "djump": make_djump, "boing": make_boing, "whack": make_whack,
        "music_taiko": make_music,
    }
    for name, make in sounds.items():
        # Eigener fester Zufalls-Startwert pro Sound: Neue Sounds ändern alte nicht.
        rng = np.random.default_rng(zlib.crc32(name.encode()))
        save(name, make(), peak=0.75 if name == "music_taiko" else 0.9)
