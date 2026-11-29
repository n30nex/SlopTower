"""Synthesize the original platform arrival and parking barrier in 24 kHz mono PCM."""
import array
import math
from pathlib import Path
import random
import sys
import wave

RATE = 24000
OUTPUT = Path(__file__).resolve().parents[1] / "benchmark/career/audio"


def smooth(t, begin, end):
    x = min(1.0, max(0.0, (t - begin) / (end - begin)))
    return x * x * (3.0 - 2.0 * x)


def envelope(t, begin, peak, release, end):
    return smooth(t, begin, peak) * (1.0 - smooth(t, release, end))


def strike(t, frequency, decay):
    if not 0.0 <= t <= 0.25:
        return 0.0
    return math.exp(-t * decay) * (1.0 - math.exp(-t * 1200.0)) * math.sin(math.tau * t * frequency)


def platform():
    rng = random.Random(4701)
    low, air, last, slow_phase, motor_phase = (0.0,) * 5
    for n in range(int(RATE * 2.85)):
        t = n / RATE
        white = rng.uniform(-1.0, 1.0)
        low += 0.018 * (white - low)
        air += 0.27 * (white - air)
        wheel = envelope(t, 0.0, 0.52, 1.47, 2.15)
        slow_phase += math.tau * (83 - 37 * smooth(t, 0.15, 2.0)) / RATE
        motor_phase += math.tau * (510 - 333 * smooth(t, 0.08, 1.98)) / RATE
        rail = (0.32 * math.sin(slow_phase) + 0.13 * math.sin(slow_phase * 2.01)
                + 0.08 * math.sin(motor_phase) + 0.48 * low)
        joints = sum(strike(t - onset, 146, 36) for onset in (0.37, 0.48, 0.76, 0.91, 1.37, 1.54))
        brakes = envelope(t, 1.38, 1.65, 1.8, 2.73) * (air - 0.62 * last)
        last = air
        doors = strike(t - 2.30, 188, 35) + 0.45 * strike(t - 2.38, 316, 53)
        yield wheel * rail + 0.16 * joints + 0.55 * brakes + 0.18 * doors


def barrier():
    rng = random.Random(949)
    phase, filtered = 0.0, 0.0
    for n in range(int(RATE * 0.93)):
        t = n / RATE
        filtered += 0.12 * (rng.uniform(-1.0, 1.0) - filtered)
        phase += math.tau * (132 + 61 * smooth(t, 0.10, 0.28) - 74 * smooth(t, 0.53, 0.72)) / RATE
        motor = (math.sin(phase) + 0.32 * math.sin(phase * 2.0) + 0.24 * math.sin(phase * 3.0))
        motor *= envelope(t, 0.10, 0.16, 0.59, 0.72) * (0.23 + 0.045 * math.sin(phase / 8))
        clicks = (0.29 * strike(t - 0.045, 580, 60) + 0.44 * strike(t - 0.72, 205, 37)
                  + 0.24 * strike(t - 0.77, 360, 48))
        yield motor + clicks + 0.15 * filtered * envelope(t, 0.10, 0.17, 0.60, 0.73)


def write_wave(name, signal):
    samples = list(signal)
    scale = 16800.0 / max(abs(value) for value in samples)
    pcm = array.array("h", (round(scale * value) for value in samples))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(OUTPUT / name), "wb") as stream:
        stream.setparams((1, 2, RATE, len(pcm), "NONE", "not compressed"))
        stream.writeframes(pcm.tobytes())


if __name__ == "__main__":
    write_wave("platform-arrival.wav", platform())
    write_wave("parking-barrier.wav", barrier())
