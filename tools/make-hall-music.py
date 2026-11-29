"""Render three original Music Hall scores. Python standard library, mono 24 kHz PCM."""

from array import array
from math import exp, pi, sin, tau
from pathlib import Path
import sys
import wave


RATE = 24_000
OUTPUT = Path(__file__).resolve().parents[1] / "benchmark" / "career" / "audio"


def pluck(t, phase):
    return (1 - exp(-90*t)) * exp(-3.8*t) * (sin(phase) + .38*sin(2*phase) + .20*sin(3*phase))


def reed(t, phase):
    breath = .45 + .55 * (1 - exp(-17*t))
    return breath * (sin(phase) + .32*sin(2*phase) + .20*sin(3*phase) + .11*sin(5*phase))


def bow(t, phase):
    vibrato = .66 * (1 - exp(-5*t)) * sin(tau*5.3*t)
    p = phase + vibrato
    return (sin(p) + .43*sin(2*p) + .22*sin(3*p) + .17*sin(4*p) + .09*sin(7*p)) * (1 - exp(-13*t))


def bell(t, phase):
    return (sin(phase)*exp(-3.4*t) + .42*sin(2.97*phase)*exp(-7*t)
            + .20*sin(5.39*phase)*exp(-14*t))


def brush(t, phase):
    # A noise-like cluster of mutually inharmonic metal modes.
    return (sin(phase) + .63*sin(1.41*phase) + .48*sin(2.37*phase) + .33*sin(3.19*phase))*exp(-37*t)


class Score:
    def __init__(self, bpm, beats):
        self.beat = 60/bpm
        self.samples = array("d", [0.0]) * round((beats*self.beat + .35)*RATE)

    def line(self, instrument, notes, level):
        for start, midi, lengths in notes:
            onset = round((.045 + start*self.beat)*RATE)
            duration = lengths*self.beat
            angular = tau*440*2**((midi - 69)/12)
            attack = .008 if instrument in (bell, pluck, brush) else .033
            release = .16 if instrument is bow else .065
            count = min(len(self.samples) - onset, round((duration + release)*RATE))
            for frame in range(count):
                t = frame/RATE
                fade_in = min(1.0,t/attack)
                fade_out = min(1.0,max(0.0,(duration+release-t)/release))
                envelope = fade_in*fade_out*fade_out
                self.samples[onset+frame] += level*envelope*instrument(t,angular*t)

    def write(self, filename):
        # A short pair of early reflections makes the source sound inside a room.
        dry = self.samples[:]
        for offset_seconds, level in ((.037,.12),(.071,.055)):
            offset = round(RATE*offset_seconds)
            for frame in range(offset,len(dry)):
                self.samples[frame] += dry[frame-offset]*level
        gain = 15_300 / max(abs(value) for value in self.samples)
        pcm = array("h",(round(value*gain) for value in self.samples))
        if sys.byteorder != "little":
            pcm.byteswap()
        with wave.open(str(OUTPUT/filename),"wb") as stream:
            stream.setparams((1,2,RATE,len(pcm),"NONE","not compressed"))
            stream.writeframes(pcm.tobytes())


def switchyard_swing():
    s = Score(128,8)
    # Swung late eighths over a walking E-flat bass, answered by clipped reeds.
    s.line(pluck,[(0,39,.75),(1,43,.65),(2,46,.72),(3,48,.70),
                  (4,44,.75),(5,46,.65),(6,41,.75),(7,39,.82)],.53)
    s.line(reed,[(.66,67,.24),(1,70,.40),(1.67,72,.28),(2.66,74,.30),(3,70,.75),
                 (4.66,68,.25),(5,65,.40),(5.67,67,.30),(6.67,65,.24),(7,63,.69)],.48)
    s.line(brush,[(1,91,.18),(3,89,.24),(4.66,86,.14),(5,91,.19),(7,88,.26)],.13)
    s.write("switchyard-swing.wav")


def glasshouse_strings():
    s = Score(88,6)
    # Two bowed voices pass a six-beat arch over a pizzicato cello.
    s.line(bow,[(0,69,1.36),(1.5,71,.46),(2,76,.91),(3,74,1.37),
                (4.5,69,.48),(5,66,.83)],.54)
    s.line(bow,[(0,62,1.87),(2,67,.88),(3,66,.9),(4,64,1.0),(5,62,.84)],.36)
    s.line(pluck,[(0,50,.9),(1.97,47,.8),(3,45,.9),(4.96,50,.95)],.53)
    s.write("glasshouse-strings.wav")


def lantern_revue():
    s = Score(112,6)
    # Two three-beat phrases: a bright tuned mallet above a small reed trio.
    s.line(bell,[(0,77,.35),(.5,72,.31),(.99,75,.48),(1.74,70,.22),(2.25,74,.58),
                 (3,76,.27),(3.5,79,.4),(4.25,74,.25),(4.75,71,.21),(5.25,72,.68)],.57)
    for pitch in [55,60,64]:
        s.line(reed,[(.75,pitch,.24),(1.5,pitch+1,.25),(3.75,pitch+2,.25),
                     (4.5,pitch+1,.23),(5.25,pitch,.55)],.13)
    s.line(pluck,[(0,48,.48),(1.5,49,.43),(3,43,.47),(4.5,47,.35),(5.25,48,.65)],.38)
    s.write("lantern-revue.wav")


if __name__ == "__main__":
    switchyard_swing()
    glasshouse_strings()
    lantern_revue()
