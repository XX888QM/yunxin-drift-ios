import sys
import wave
from pathlib import Path

import numpy as np

RATE = 44_100
LAYERS = [950, 1500, 2250, 3200, 4400, 5800, 7400]
CYCLES = [12, 18, 26, 36, 48, 64, 80]

ENGINES = {
    "engine-four": dict(
        firing=[0, 180, 360, 540], runners=[2.55, 2.95, 2.75, 3.20], levels=[1.0, 0.86, 1.07, 0.92],
        tail=(8.4, 0.42, 1100), decay=1.25, drive=1.25, cutoff=3600, rumble=95, opening=1500, ring=0.0095,
        peaks=[(170, 2.2, 0.8), (430, 4.5, 1.8), (980, 5.0, 1.7), (2350, 4.0, 1.1)],
        turbulence=0.34, intake=0.30, ticks=0.016, seed=41),
    "engine-six": dict(
        firing=[0, 120, 240, 360, 480, 600], runners=[2.10, 2.35, 2.22, 2.48, 2.30, 2.62],
        levels=[1.0, 0.93, 1.05, 0.95, 1.03, 0.90],
        tail=(6.9, 0.40, 1500), decay=1.0, drive=1.15, cutoff=4200, rumble=110, opening=1700, ring=0.0080,
        peaks=[(210, 2.0, 0.7), (560, 5.0, 1.8), (1280, 5.5, 1.7), (3100, 4.5, 1.1)],
        turbulence=0.28, intake=0.34, ticks=0.013, seed=61),
    "engine-eight": dict(
        firing=[0, 90, 180, 270, 360, 450, 540, 630], runners=[3.10, 4.30, 3.25, 3.40, 4.55, 3.18, 4.42, 4.20],
        levels=[1.0, 0.70, 1.08, 0.92, 0.66, 1.05, 0.74, 0.70],
        tail=(9.6, 0.46, 900), decay=1.7, drive=1.45, cutoff=3000, rumble=70, opening=1000, ring=0.0125,
        peaks=[(125, 2.0, 0.9), (290, 4.0, 1.8), (690, 4.5, 1.8), (1750, 4.0, 1.1)],
        turbulence=0.36, intake=0.26, ticks=0.012, seed=81),
    "engine-ten": dict(
        firing=[0, 72, 144, 216, 288, 360, 432, 504, 576, 648],
        runners=[1.62, 1.95, 1.70, 2.04, 1.66, 1.99, 1.74, 2.08, 1.68, 2.02],
        levels=[1.0, 0.88, 1.04, 0.90, 0.97, 0.86, 1.05, 0.91, 0.99, 0.87],
        tail=(4.8, 0.36, 2300), decay=0.72, drive=1.35, cutoff=5200, rumble=140, opening=2200, ring=0.0060,
        peaks=[(260, 1.8, 0.6), (840, 5.0, 1.8), (1900, 5.5, 1.8), (4100, 4.5, 1.2)],
        turbulence=0.24, intake=0.40, ticks=0.010, seed=101),
}


def lowpass(freq, cutoff, order=1):
    return 1 / (1 + 1j * freq / cutoff) ** order


def highpass(freq, cutoff, order=1):
    return (1j * freq / cutoff / (1 + 1j * freq / cutoff)) ** order


def resonance(freq, centre, q, gain):
    ratio = 1j * freq / centre
    return 1 + gain * (ratio / q) / (1 + ratio / q + ratio ** 2)


def impulses(freq, times, levels):
    frames = (len(freq) - 1) * 2
    grid = np.zeros(frames * 8)
    np.add.at(grid, np.round(np.asarray(times) * RATE * 8).astype(int) % len(grid), levels)
    return np.fft.rfft(grid)[:len(freq)]


def muffler(spec, frames):
    count = int(RATE * 0.075)
    time = np.arange(count) / RATE
    rng = np.random.default_rng(spec["seed"] + 1000)
    tail = rng.normal(0, 1, count) * np.exp(-time / spec["ring"]) * np.minimum(1, time / 0.0008)
    freq = np.fft.rfftfreq(count, 1 / RATE)
    tail = np.fft.irfft(np.fft.rfft(tail) * highpass(freq, 180, 2) * lowpass(freq, 3400, 1), count)
    tail *= np.minimum(1, np.arange(count)[::-1] / (0.01 * RATE))
    tail /= np.sqrt((tail ** 2).sum())
    response = tail * 0.95
    response[0] += 0.42
    return np.fft.rfft(response, frames)


def weighted_rms(signal):
    freq = np.fft.rfftfreq(len(signal), 1 / RATE)
    spectrum = np.fft.rfft(signal) * np.abs(highpass(freq, 120, 2)) * (1 + 0.58 * np.abs(highpass(freq, 1500, 2)))
    return np.sqrt(np.mean(np.fft.irfft(spectrum, len(signal)) ** 2))


def render(spec, rpm, cycles, loaded, rng):
    per_cycle = round(RATE * 120 / rpm)
    frames = per_cycle * cycles
    freq = np.fft.rfftfreq(frames, 1 / RATE)
    omega = 2j * np.pi * freq
    cycle = per_cycle / RATE
    calm = min(1.0, rpm / 6000)
    wander = (0.05 if loaded else 0.20) * (1.3 - 0.7 * calm)
    drift = (0.0050 if loaded else 0.0090) * (1.4 - calm)
    decay = spec["decay"] / 1000 * (1.55 - 0.65 * calm) * (1 if loaded else 1.5)
    rise = 0.00019 if loaded else 0.00042
    pulse = 1 / (1 / decay + omega) - 1 / (1 / decay + 1 / rise + omega)
    pulse = pulse / np.abs(pulse).max()

    exhaust = np.zeros(len(freq), complex)
    intake = np.zeros(len(freq), complex)
    ticks = np.zeros(len(freq), complex)
    count = len(spec["firing"])
    for index, angle in enumerate(spec["firing"]):
        turns = np.arange(cycles) + angle / 720
        times = (turns + rng.normal(0, drift, cycles)) * cycle
        levels = spec["levels"][index] * (1 + rng.normal(0, wander, cycles))
        if not loaded:
            levels *= np.where(rng.random(cycles) < 0.10, 1.9, 1.0)
        runner = spec["runners"][index] / 1000
        echo = np.exp(-omega * runner) * lowpass(freq, 3600)
        train = impulses(freq, times % (cycle * cycles), levels)
        exhaust += train * pulse * np.exp(-omega * runner * 0.5) / (1 + 0.38 * echo)
        intake += impulses(freq, (times + cycle * (0.5 + 0.03 * np.sin(index * 2.4))) % (cycle * cycles), levels) * pulse
        ticks += impulses(freq, (times + cycle * 0.31) % (cycle * cycles), 1 + rng.normal(0, 0.4, cycles))

    flow = np.fft.irfft(exhaust * lowpass(freq, 2600, 2), frames)
    flow /= np.abs(flow).max()
    gust = np.clip(flow, 0, None) ** 0.8 + 0.06
    hiss = np.fft.irfft(np.fft.rfft(rng.normal(0, 1, frames)) * highpass(freq, 500, 2) * lowpass(freq, 5200, 2), frames)
    hiss = hiss / hiss.std() * gust * spec["turbulence"] * (1 if loaded else 0.55)
    pressure = np.fft.irfft(exhaust, frames)
    pressure = pressure / pressure.std() * 0.33 + hiss
    drive = spec["drive"] * (1 if loaded else 0.6)
    bent = np.tanh(pressure * drive * 1.6 + 0.20) - np.tanh(0.20)

    delay, reflect, damping = spec["tail"]
    tail = 1 / (1 + reflect * np.exp(-omega * delay / 1000) * lowpass(freq, damping))
    body = np.ones(len(freq), complex)
    for centre, q, gain in spec["peaks"]:
        body = body * resonance(freq, centre, q, gain * (1 if loaded else 0.7))
    cutoff = spec["cutoff"] * (1 if loaded else 0.55) * (0.62 + 0.48 * calm)
    mouth = 0.10 + highpass(freq, spec["opening"] * (1 if loaded else 1.3))
    shell = body * tail * mouth * lowpass(freq, cutoff, 2) * highpass(freq, spec["rumble"], 2) * muffler(spec, frames)
    output = np.fft.irfft(np.fft.rfft(bent) * shell, frames)
    output /= output.std()

    breath = np.fft.irfft(intake * lowpass(freq, 1500), frames)
    breath /= np.abs(breath).max()
    rasp = np.fft.irfft(np.fft.rfft(rng.normal(0, 1, frames)) * resonance(freq, 900, 2.0, 5) * highpass(freq, 350, 2) * lowpass(freq, 2600, 2), frames)
    roar = rasp / rasp.std() * np.clip(breath, 0, None) + breath * 0.9
    roar = np.fft.irfft(np.fft.rfft(roar) * resonance(freq, 380, 1.6, 2.4) * highpass(freq, 130, 2), frames)
    output += roar / roar.std() * spec["intake"] * (1 if loaded else 0.25)

    clatter = np.fft.irfft(ticks * resonance(freq, 3400, 4, 6) * highpass(freq, 1800, 2) * lowpass(freq, 7000, 2), frames)
    output += clatter / clatter.std() * spec["ticks"] * (3.0 - 1.6 * calm) * np.sqrt(count / 4)
    output -= output.mean()
    level = 0.17 if loaded else 0.105
    output *= level / weighted_rms(output)
    peak = np.abs(output).max()
    if peak > 0.9:
        output = np.tanh(output / 0.9) * 0.9
    return output


def bank(name):
    spec = ENGINES[name]
    rng = np.random.default_rng(spec["seed"])
    parts = [render(spec, rpm, cycles, loaded, rng) for loaded in (True, False) for rpm, cycles in zip(LAYERS, CYCLES)]
    return np.concatenate(parts)


def write(path, signal):
    with wave.open(str(path), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((np.clip(signal, -1, 1) * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    target = Path(sys.argv[1])
    target.mkdir(parents=True, exist_ok=True)
    for engine in ENGINES:
        write(target / f"{engine}.wav", bank(engine))
