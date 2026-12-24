import sys
from pathlib import Path

import numpy as np

from prepare_sound_engines import RATE, highpass, lowpass, resonance, write

E5 = 659.2551
PENTATONIC = [0, 2, 5, 7, 9]


def note(degree):
    octave, step = divmod(degree, len(PENTATONIC))
    return E5 * 2 ** (octave + PENTATONIC[step] / 12)


def clock(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def noise(count, seed):
    return np.random.default_rng(seed).normal(0, 1, count)


def shape(signal, *stages, pad=0):
    size = len(signal) + pad
    freq = np.fft.rfftfreq(size, 1 / RATE)
    spectrum = np.fft.rfft(signal, size)
    for stage in stages:
        spectrum = spectrum * stage(freq)
    return np.fft.irfft(spectrum, size)


def low(cutoff, order=2):
    return lambda freq: lowpass(freq, cutoff, order)


def high(cutoff, order=2):
    return lambda freq: highpass(freq, cutoff, order)


def ring(centre, q, gain):
    return lambda freq: resonance(freq, centre, q, gain)


def tuned(centre, q):
    return lambda freq: resonance(freq, centre, q, 1) - 1


def swept(signal, start, end, q=1.2, steps=24):
    count = len(signal)
    position = np.linspace(0, steps - 1, count)
    output = np.zeros(count)
    for index in range(steps):
        centre = start * (end / start) ** (index / (steps - 1))
        weight = np.clip(1 - np.abs(position - index), 0, 1)
        output += shape(signal, tuned(centre, q)) * weight
    return output / output.std()


def attack(count, seconds):
    return np.minimum(1, np.arange(count) / max(1, seconds * RATE))


def fade(signal, seconds):
    size = min(len(signal), int(seconds * RATE))
    signal = signal.copy()
    signal[-size:] *= 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, size))
    return signal


def unit(signal):
    return signal / signal.std()


def place(length, *parts):
    output = np.zeros(int(RATE * length))
    for start, signal in parts:
        begin = int(start * RATE)
        size = min(len(signal), len(output) - begin)
        output[begin:begin + size] += signal[:size]
    return output


def space(signal, seconds, wet, seed, bright=5200):
    count = int(RATE * seconds)
    time = np.arange(count) / RATE
    tail = noise(count, seed) * np.exp(-time * 6.9 / seconds) * attack(count, 0.012)
    tail = shape(tail, low(bright, 1), high(260))
    tail /= np.sqrt((tail ** 2).sum())
    size = len(signal) + count
    echo = np.fft.irfft(np.fft.rfft(signal, size) * np.fft.rfft(tail, size), size)[:len(signal)]
    return signal + echo * wet


def chime(frequency, seconds=0.9, strike=1.0):
    time = clock(seconds)
    partials = [(1, 1, 5.0), (2.002, 0.42, 7.5), (3.01, 0.20, 11), (4.17, 0.13, 17), (5.43, 0.08, 24), (6.79, 0.05, 32)]
    output = np.zeros(len(time))
    for ratio, level, rate in partials:
        if frequency * ratio < 15000:
            output += level * np.sin(2 * np.pi * frequency * ratio * time + ratio) * np.exp(-time * rate * (frequency / E5) ** 0.35)
    warble = 1 + 0.05 * np.sin(2 * np.pi * 5.2 * time)
    click = shape(noise(len(time), int(frequency)) * np.exp(-time * 420), high(2600), low(9000)) * 0.35 * strike
    return fade((output * warble + click) * attack(len(time), 0.0012), 0.06)


def bass(frequency, seconds, rate=7.0):
    time = clock(seconds)
    phase = 2 * np.pi * frequency * (time + 0.010 * (1 - np.exp(-time * 40)))
    return fade(np.tanh(1.6 * np.sin(phase) + 0.4 * np.sin(2 * phase)) * np.exp(-time * rate) * attack(len(time), 0.002), 0.08)


def thump(start, end, seconds, rate, glide=26.0):
    time = clock(seconds)
    frequency = end + (start - end) * np.exp(-time * glide)
    return fade(np.sin(2 * np.pi * np.cumsum(frequency) / RATE) * np.exp(-time * rate) * attack(len(time), 0.001), 0.06)


def saw(frequency, seconds, seed, cutoff, rate):
    time = clock(seconds)
    output = np.zeros(len(time))
    for index, cents in enumerate((-9, -3, 4, 10)):
        base = frequency * 2 ** (cents / 1200)
        offset = np.random.default_rng(seed + index).random() * 6.28
        for order in range(1, int(min(28, 12000 / base)) + 1):
            level = 1 / order / (1 + (order * base / cutoff) ** 2)
            output += level * np.sin(2 * np.pi * base * order * time + offset * order)
    return fade(output * np.exp(-time * rate) * attack(len(time), 0.006), 0.08)


def grains(count, rate, seed, decay, varied=0.8):
    rng = np.random.default_rng(seed)
    train = np.zeros(count)
    hits = rng.integers(0, count, int(rate * count / RATE))
    np.add.at(train, hits, rng.normal(0, 1, len(hits)) * (1 - varied + varied * rng.random(len(hits)) * 2))
    freq = np.fft.rfftfreq(count, 1 / RATE)
    return np.fft.irfft(np.fft.rfft(train) / (1 / decay + 2j * np.pi * freq), count)


def slow(count, cutoff, seed, depth):
    wave = unit(shape(noise(count, seed), low(cutoff, 3)))
    return np.clip(1 + depth * wave, 0.05, None)


def loop(seconds):
    return int(RATE * seconds)


def wind_loop():
    count = loop(4.0)
    air = unit(shape(noise(count, 1), high(160), low(520, 1), ring(420, 1.1, 1.6), low(3200)))
    edge = unit(shape(noise(count, 2), tuned(1250, 1.6), high(500)))
    return air * slow(count, 1.6, 3, 0.16) + edge * 0.38 * slow(count, 2.6, 4, 0.34)


def road_loop():
    count = loop(2.6)
    rumble = unit(shape(noise(count, 11), high(90), low(330), ring(210, 1.5, 1.5)))
    chips = unit(shape(grains(count, 900, 12, 0.0006), high(420), low(2400)))
    return rumble * slow(count, 7, 13, 0.16) + chips * 0.55


def scrub_loop():
    count = loop(2.2)
    tear = unit(shape(grains(count, 2600, 21, 0.0004), tuned(820, 0.9), low(3800)))
    chatter = unit(shape(noise(count, 22), tuned(1650, 2.2), high(600)))
    return tear * slow(count, 34, 23, 0.36) + chatter * 0.45 * slow(count, 22, 24, 0.5)


def scrape_loop():
    count = loop(2.4)
    source = grains(count, 5200, 31, 0.00035) * 40 + noise(count, 32) * 0.22
    modes = [(690, 9, 1.0), (1130, 14, 0.9), (1720, 18, 1.0), (2480, 22, 0.9), (3370, 26, 0.8), (4690, 24, 0.55), (6150, 20, 0.35)]
    metal = sum(unit(shape(source, tuned(centre, q))) * level * slow(count, 9 + index * 2, 40 + index, 0.42)
                for index, (centre, q, level) in enumerate(modes))
    grit = unit(shape(noise(count, 33), high(300), low(2100)))
    return unit(metal) * slow(count, 18, 34, 0.24) + grit * 0.55 * slow(count, 26, 35, 0.4)


def kerb_loop():
    strips, seconds = 24, 1.2
    count = loop(seconds)
    rng = np.random.default_rng(51)
    train = np.zeros(count)
    for index in range(strips):
        train[int((index + rng.normal(0, 0.03)) / strips * count) % count] += 1 + rng.normal(0, 0.14)
    thud = unit(shape(train, tuned(118, 1.8))) + unit(shape(train, tuned(260, 2.2))) * 0.6
    slap = unit(shape(np.fft.irfft(np.fft.rfft(train) * np.fft.rfft(noise(count, 52) * np.exp(-np.arange(count) / RATE * 160)), count), high(500), low(2600)))
    return thud + slap * 0.5


def jet_loop():
    count = loop(2.8)
    roar = unit(shape(noise(count, 61), high(120), low(900, 1), ring(230, 1.4, 1.8), ring(640, 1.8, 1.2)))
    hiss = unit(shape(noise(count, 62), tuned(3600, 0.7), low(9000)))
    flutter = 1 + 0.10 * np.sin(2 * np.pi * np.round(31 * count / RATE) * np.arange(count) / count)
    return roar * slow(count, 24, 63, 0.18) * flutter + hiss * 0.34 * slow(count, 40, 64, 0.20)


def nitro_thump():
    count = loop(0.7)
    boom = thump(150, 46, 0.7, 7.5, 18)
    crack = shape(noise(count, 71) * np.exp(-clock(0.7) * 60), high(700), low(6500))
    gasp = swept(noise(count, 72), 420, 2600) * np.exp(-clock(0.7) * 6) * attack(count, 0.035)
    growl = shape(noise(count, 73) * np.exp(-clock(0.7) * 11), high(150), ring(320, 1.4, 2.4), low(1100))
    return fade(np.tanh(boom * 1.8) * 0.75 + unit(crack) * 0.22 + unit(growl) * 0.24 + gasp * 0.26, 0.1)


def nitro_release():
    count = loop(0.95)
    time = clock(0.95)
    spool = swept(noise(count, 81), 3300, 300, 1.4) * np.exp(-time * 4.2) * attack(count, 0.012)
    flutter = 1 + 0.5 * np.sin(2 * np.pi * np.cumsum(36 - 14 * time / 0.95) / RATE) * np.exp(-time * 3)
    return fade(spool * flutter * 0.5 + thump(120, 62, 0.95, 16) * 0.32, 0.15)


def gear_shift():
    count = loop(0.26)
    time = clock(0.26)
    clunk = thump(260, 120, 0.26, 46) + shape(noise(count, 91) * np.exp(-time * 190), tuned(1900, 1.6)) * 0.9
    puff = swept(noise(count, 92), 2100, 900, 1.5) * np.exp(-time * 19) * attack(count, 0.010) * 0.16
    return fade(clunk * 0.7 + puff * 1.5, 0.04)


def exhaust_pop():
    count = loop(0.24)
    time = clock(0.24)
    burst = np.exp(-time * 95) * (1 + 0.8 * noise(count, 101)) * attack(count, 0.0006)
    pop = shape(burst, high(110), ring(240, 2.2, 2.4), ring(760, 2.4, 1.8), ring(1900, 2, 0.8), low(4200))
    return fade(np.tanh(unit(pop) * 0.7), 0.05)


def body_impact():
    count = loop(0.62)
    time = clock(0.62)
    crunch = shape(grains(count, 3200, 111, 0.0007) * 40 * np.exp(-time * 13), tuned(640, 0.8), low(5200))
    panel = sum(np.sin(2 * np.pi * f * time + f) * np.exp(-time * d) * a for f, d, a in
                [(182, 17, 0.7), (311, 22, 0.5), (467, 26, 0.36), (742, 34, 0.22), (1190, 44, 0.12)])
    rattle = shape(grains(count, 90, 112, 0.0009) * 60 * np.exp(-time * 7) * attack(count, 0.05), tuned(2300, 2.2))
    return fade(np.tanh(thump(130, 50, 0.62, 12) * 1.5) + panel * 0.5 + unit(crunch) * 0.24 + unit(rattle) * 0.06, 0.1)


def pass_by():
    count = loop(0.85)
    time = clock(0.85)
    swell = np.exp(-((time - 0.30) / np.where(time < 0.30, 0.13, 0.21)) ** 2)
    air = swept(noise(count, 121), 1500, 420, 0.9)
    tone = sum(np.sin(2 * np.pi * np.cumsum(188 * k * (1 - 0.16 * np.tanh((time - 0.30) * 11))) / RATE) / k for k in (1, 2, 3, 5))
    return fade((air + tone * 0.35) * swell, 0.12) * attack(count, 0.02)


def coin():
    time = clock(0.42)
    tones = [(2093, 11, 0.9), (3390, 15, 0.62), (4711, 21, 0.42), (6890, 30, 0.22)]
    ting = sum(np.sin(2 * np.pi * f * time + f) * np.exp(-time * d) * a for f, d, a in tones)
    second = np.zeros(len(time))
    shift = int(0.052 * RATE)
    second[shift:] = ting[:-shift]
    return fade((ting * 0.5 + second) * attack(len(time), 0.0008), 0.12)


def countdown_beep():
    tone = saw(note(-5), 0.42, 131, 2600, 9.5) * 0.30 + chime(note(0), 0.42) * 0.42 + bass(note(-10), 0.42, 10) * 0.5
    return fade(space(tone, 0.35, 0.18, 132), 0.12)


def countdown_go():
    lead = sum(saw(note(d), 1.15, 140 + d, 4200, 3.4) for d in (0, 3, 5)) * 0.17
    ringing = chime(note(5), 1.15) * 0.42 + chime(note(8), 1.15) * 0.24
    air = swept(noise(loop(1.15), 145), 700, 4200) * np.exp(-clock(1.15) * 5) * attack(loop(1.15), 0.02) * 0.10
    return fade(space(lead + ringing + air + bass(note(-10), 1.15, 5) * 0.55, 0.7, 0.28, 146), 0.3)


def gate_pass():
    air = swept(noise(loop(0.42), 151), 520, 3600, 1.0) * np.sin(np.linspace(0, np.pi, loop(0.42))) ** 1.6 * 0.20
    return fade(space(place(0.95, (0, air), (0.13, chime(note(3), 0.8) * 0.85), (0.20, chime(note(5), 0.75) * 0.95)), 0.6, 0.30, 152), 0.25)


def final_lap():
    parts = [(0, swept(noise(loop(0.5), 161), 380, 3000) * np.linspace(0, 1, loop(0.5)) ** 2 * 0.15)]
    for index, (start, degree) in enumerate([(0.02, 0), (0.17, 2), (0.32, 3), (0.50, 5), (0.65, 3), (0.80, 5)]):
        parts += [(start, saw(note(degree), 0.5, 162 + index, 3600, 8) * 0.17), (start, chime(note(degree), 0.8) * 0.30)]
    parts += [(0.50, bass(note(-10), 0.7, 5) * 0.6), (0.80, saw(note(8), 0.8, 170, 4200, 4.5) * 0.12)]
    return fade(space(place(1.75, *parts), 0.8, 0.28, 171), 0.4)


def drum(start, level=1.0):
    return start, thump(165, 50, 0.4, 13) * level


def snare(start, seed, level=1.0):
    time = clock(0.3)
    body = shape(noise(len(time), seed) * np.exp(-time * 22), high(900), low(8000))
    return start, (body * 1.1 + thump(260, 180, 0.3, 26) * 0.4) * level


def finish_win():
    beat = 60 / 128
    chords = [(0, (-2, 0, 2, 3)), (1.5, (-1, 1, 3, 5)), (3, (-3, 0, 2, 5))]
    parts = []
    for index, (start, degrees) in enumerate(chords):
        length = 0.68 if index < 2 else 2.3
        for degree in degrees:
            parts.append((start * beat, saw(note(degree), length, 180 + index * 9 + degree, 3300, 3.2 if index < 2 else 1.5) * 0.105))
    parts += [(0, bass(note(-12), 0.7, 4) * 0.5), (1.5 * beat, bass(note(-11), 0.7, 4) * 0.5), (3 * beat, bass(note(-13), 1.8, 2.2) * 0.6)]
    parts += [drum(0), drum(1.5 * beat), drum(3 * beat, 1.2), snare(beat, 191, 0.7), snare(2 * beat, 192, 0.7), snare(2.5 * beat, 193, 0.8), snare(2.75 * beat, 194)]
    for index, degree in enumerate((0, 2, 3, 5, 3, 5, 7, 8)):
        parts.append((3 * beat + index * beat / 4, chime(note(degree), 1.2) * (0.34 - index * 0.014)))
    crash = shape(noise(loop(1.8), 195) * np.exp(-clock(1.8) * 3.2), high(3600)) * 0.10
    parts.append((3 * beat, crash))
    return fade(space(place(4.0, *parts), 1.3, 0.30, 196), 1.1)


def finish_lose():
    beat = 0.30
    parts = []
    for index, degree in enumerate((3, 2, 0, -1)):
        length = 0.7 if index < 3 else 1.9
        parts.append((index * beat, shape(saw(note(degree - 5), length, 200 + index, 1500, 4.5 if index < 3 else 1.9), low(2400, 1)) * 0.24))
        parts.append((index * beat, chime(note(degree - 5), 1.0, 0.4) * 0.30))
    parts += [(3 * beat, saw(note(-9), 1.9, 210, 900, 1.7) * 0.20), (3 * beat, bass(note(-14), 1.9, 2.0) * 0.5)]
    return fade(space(place(2.9, *parts), 1.1, 0.30, 211, 3200), 0.9)


def unlock():
    latch = shape(noise(loop(0.12), 221) * np.exp(-clock(0.12) * 70), tuned(2300, 2.4)) * 0.7
    parts = [(0, latch), (0.085, latch * 1.3), (0.09, thump(170, 58, 0.5, 9) * 0.8)]
    for index, degree in enumerate((0, 2, 3, 5, 7, 8)):
        parts.append((0.14 + index * 0.062, chime(note(degree), 1.2) * (0.26 + index * 0.03)))
    parts.append((0.50, sum(saw(note(d), 1.2, 230 + d, 3000, 2.6) for d in (0, 3, 5)) * 0.10))
    return fade(space(place(1.95, *parts), 1.1, 0.34, 235), 0.6)


def purchase():
    tick = shape(noise(loop(0.08), 241) * np.exp(-clock(0.08) * 120), tuned(3100, 1.8)) * 0.8
    shaker = shape(grains(loop(0.42), 260, 242, 0.0008) * 60, tuned(6200, 1.6)) * np.exp(-clock(0.42) * 8) * attack(loop(0.42), 0.03)
    parts = [(0, tick), (0.055, chime(note(5), 0.9) * 0.42), (0.135, chime(note(8), 0.95) * 0.52), (0.10, unit(shaker) * 0.05), (0, thump(210, 110, 0.2, 24) * 0.45)]
    return fade(space(place(1.05, *parts), 0.5, 0.20, 243), 0.3)


def confirm():
    parts = [(0, chime(note(0), 0.4) * 0.5), (0.075, chime(note(3), 0.45) * 0.6), (0, bass(note(-5), 0.25, 16) * 0.25)]
    return fade(space(place(0.5, *parts), 0.3, 0.14, 251), 0.15)


def paint_change():
    count = loop(0.62)
    time = clock(0.62)
    spray = swept(noise(count, 261), 5200, 2600, 0.8) * np.clip(np.sin(np.pi * np.clip(time / 0.5, 0, 1)), 0, 1) ** 0.7 * 0.15
    ball = place(0.62, *[(t, shape(noise(loop(0.05), 262 + i) * np.exp(-clock(0.05) * 160), tuned(2700 + 260 * i, 6)) * 0.55) for i, t in enumerate((0.0, 0.07, 0.13))])
    return fade(space(place(0.95, (0, spray + ball), (0.30, chime(note(4), 0.6) * 0.30)), 0.5, 0.22, 268), 0.3)


LOOPS = {
    "wind-loop": (wind_loop, 0.16), "road-loop": (road_loop, 0.16), "tire-scrub-loop": (scrub_loop, 0.16),
    "rail-scrape-loop": (scrape_loop, 0.16), "kerb-loop": (kerb_loop, 0.16), "nitro-loop": (jet_loop, 0.16),
}
CUES = {
    "chime": lambda: fade(space(chime(E5, 0.95), 0.5, 0.16, 5), 0.25),
    "nitro-thump": nitro_thump, "nitro-release": nitro_release, "gear-shift": gear_shift, "exhaust-pop": exhaust_pop,
    "impact-body": body_impact, "pass-by": pass_by, "coin": coin, "countdown-beep": countdown_beep, "countdown-go": countdown_go,
    "gate-pass": gate_pass, "final-lap": final_lap, "finish-win": finish_win, "finish-lose": finish_lose, "unlock": unlock,
    "ui-purchase": purchase, "ui-confirm": confirm, "paint-change": paint_change,
}


def finished(signal, peak=0.72):
    signal = shape(signal, high(35, 1), pad=2048)[:len(signal)]
    signal = signal * attack(len(signal), 0.0006)
    signal = fade(signal, 0.01)
    return signal / np.abs(signal).max() * peak


if __name__ == "__main__":
    target = Path(sys.argv[1])
    target.mkdir(parents=True, exist_ok=True)
    for name, (build, level) in LOOPS.items():
        signal = build()
        signal = signal - signal.mean()
        signal = signal / signal.std() * level
        write(target / f"{name}.wav", np.tanh(signal / 0.85) * 0.85)
    for name, build in CUES.items():
        write(target / f"{name}.wav", finished(build()))
