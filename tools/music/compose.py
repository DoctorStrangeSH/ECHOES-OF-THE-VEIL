#!/usr/bin/env python3
"""Echoes of the Veil: original 1962 coastal score, no samples or recordings.

The Greyford theme turns around D–F–E–A. Sixteen prepared charts develop it
(or deliberately depart from it) with different meters, bands and cadences.
A motif written with '0.5' means an eighth note; '-' is an audible breath.
Each displayed melodic measure must sum to the cue's meter.

    python3 tools/music/compose.py             # re-render the complete score
    python3 tools/music/compose.py title night # re-render the named cues

Requires numpy, scipy and FFmpeg with libvorbis.
"""
import argparse
from dataclasses import dataclass
from pathlib import Path
import subprocess
import tempfile

import numpy as np

from synth import SR, Song, midi

OUT = Path(__file__).resolve().parents[2] / "assets/music"

# Retain a physical bass register and common-tone upper voicings. The chord
# symbol's theoretical root need not be the first note in the right hand.
H = {
    "Dm9": ("D2", "F3 A3 C4 E4"), "Dm": ("D2", "F3 A3 D4"),
    "Gm9": ("G2", "F3 A3 Bb3 D4"), "Gm6": ("G2", "E3 G3 Bb3 D4"),
    "Am7": ("A2", "E3 G3 A3 C4"), "Em7": ("E2", "G3 B3 D4"),
    "A7b9": ("A2", "G3 Bb3 C#4 E4"), "A7": ("A2", "G3 A3 C#4 E4"),
    "D7": ("D2", "F#3 A3 C4 E4"), "Eb6": ("Eb2", "G3 Bb3 C4 F4"),
    "BbM7": ("Bb1", "F3 A3 Bb3 D4"), "Bb6": ("Bb1", "F3 G3 Bb3 D4"),
    "F6": ("F2", "F3 A3 C4 D4"), "FM7": ("F2", "E3 A3 C4 F4"),
    "C9": ("C2", "E3 Bb3 D4 G4"), "C7": ("C2", "E3 G3 Bb3 C4"),
    "Cm9": ("C2", "Eb3 G3 Bb3 D4"), "AbM7": ("Ab1", "G3 Ab3 C4 Eb4"),
    "Bm7b5": ("B1", "F3 A3 B3 D4"), "Em7b5": ("E2", "G3 Bb3 D4 F4"),
    "Dpedal": ("D2", "A3 D4 Eb4 A4"), "Gpedal": ("G2", "F#3 G3 D4"),
    "Fm": ("F2", "F3 Ab3 C4 Eb4"), "B7": ("B1", "F#3 A3 B3 D#4"),
    "Db6": ("Db2", "F3 Ab3 Bb3 Db4"), "G7": ("G2", "F3 G3 B3 E4"),
    "Am9": ("A2", "E3 G3 B3 C4"), "E7": ("E2", "G#3 B3 D4 F4"),
    "CM7": ("C2", "G3 B3 C4 E4"), "FM9": ("F2", "F3 G3 A3 E4"),
}

@dataclass(frozen=True)
class Chart:
    title: str
    bpm: int
    meter: int
    groove: str
    lead: str
    comp: str
    answer: str
    a: str
    b: str
    hook: str
    bridge: str

# Each eight-bar side is through-written harmonically. Five phrases shaped as
# A1 / A2 / B1 / B2 / A3 leave plenty of time before a map loop returns.
# Lead phrases are four-bar statements, not automated chord-note selections.
CHARTS = {
    "title": Chart("Foghorn at Greyford", 79, 4, "slow", "sax", "piano", "vibes",
        "Dm9 Dm9 BbM7 A7b9 Dm9 Gm9 Em7b5 A7b9",
        "FM7 C9 Dm9 BbM7 Gm9 Em7b5 A7b9 Dm9",
        "D4:1.5 F4:.5 E4:1 A4:.75 -:.25 | C5:.75 A4:.25 F4:1 E4:.5 D4:1 -:.5 | F4:1 A4:.75 D5:.25 C5:1 A4:1 | Bb4:.75 G4:.25 E4:1 C#4:1.5 -:.5",
        "A4:.75 C5:.25 F5:1 E5:.5 C5:1.5 | D5:1 Bb4:1 G4:1.5 -:.5 | E4:1 F4:.5 A4:.5 C5:1 D5:1 | E5:1.5 C5:.5 A4:1 F4:.75 -:.25"),
    "day": Chart("Market Street Shuffle", 112, 4, "swing", "guitar", "piano", "sax",
        "F6 D7 Gm9 C9 FM7 Dm9 Gm9 C9",
        "BbM7 Bm7b5 Am7 D7 Gm9 C9 F6 C9",
        "-:.5 C4:.5 A4:1 G4:.5 F4:.5 D4:1 | F#4:.5 A4:.5 C5:1 D5:.5 C5:.5 A4:1 | Bb4:.75 A4:.25 G4:.5 D4:.5 F4:1 G4:1 | E4:.5 G4:.5 Bb4:.5 A4:.5 G4:1 -:1",
        "D5:1 C5:.5 Bb4:.5 A4:1 F4:1 | D4:.5 F4:.5 A4:1 B4:1 D5:1 | C5:1 B4:.5 A4:.5 E4:1 G4:1 | F#4:.5 A4:.5 C5:.5 A4:.5 D4:1 -:1"),
    "night": Chart("Last Light in the Windows", 65, 4, "slow", "guitar", "piano", "sax",
        "Dm9 BbM7 Gm6 A7b9 Dm9 BbM7 Em7b5 A7b9",
        "Fm Db6 Eb6 Cm9 BbM7 Gm6 A7b9 Dm9",
        "A4:1.5 F4:.5 D4:1 -:1 | A4:1 Bb4:.5 A4:.5 F4:1.5 -:.5 | E4:1 G4:.5 Bb4:.5 D5:1 E5:1 | C#5:1.5 Bb4:.5 A4:1 -:1",
        "C5:2 Eb5:1 Ab4:1 | Bb4:.5 Ab4:.5 F4:1 Db4:1 -:1 | G4:1 Bb4:.5 C5:.5 F5:1.5 -:.5 | Eb5:1 D5:.5 Bb4:.5 G4:1.5 -:.5"),
    "interior": Chart("Tea Set for Two", 102, 3, "waltz", "vibes", "guitar", "piano",
        "Bb6 Gm9 Eb6 F6 Bb6 D7 Gm9 C9",
        "Gm6 A7 Dm9 G7 Cm9 F6 Bb6 F6",
        "F4:.5 G4:.5 Bb4:1 D5:.75 -:.25 | A4:1 G4:.5 D4:.5 F4:.75 -:.25 | G4:.5 Bb4:.5 Eb5:1 C5:1 | A4:1.5 G4:.5 F4:.75 -:.25",
        "D5:1 Bb4:.5 G4:.5 E4:1 | C#5:1 Bb4:.5 A4:.5 E4:.75 -:.25 | F4:.5 A4:.5 E5:1 D5:1 | B4:1.5 G4:.5 F4:.75 -:.25"),
    "veil": Chart("A Room Behind the Room", 68, 5, "broken", "cello", "felt", "vibes",
        "Dpedal Dm9 Eb6 A7b9 Dpedal Gm6 Em7b5 A7b9",
        "Gpedal Gm6 Fm A7b9 Dpedal Eb6 BbM7 A7b9",
        "D4:1.5 Eb4:.5 A3:1 -:2 | F4:2 E4:.5 D4:1.5 -:1 | Bb3:.5 Eb4:1 G4:1 F4:1 -:1.5 | C#4:2 Bb3:.5 A3:1.5 -:1",
        "G3:1 D4:1.5 F#4:.5 G4:1 -:1 | Bb4:1 A4:.5 G4:.5 E4:2 -:1 | Ab4:1.5 F4:.5 Eb4:1 C4:1 -:1 | Bb3:.5 A3:.5 C#4:2 E4:1 -:1"),
    "combat": Chart("In the Wrong Alley", 129, 4, "chase", "guitar", "piano", "cello",
        "Dm Dm Eb6 A7 Dm Gm6 BbM7 A7b9",
        "Gm6 D7 Fm E7 Dm9 Eb6 Em7b5 A7b9",
        "D4:.5 F4:.5 E4:.5 A4:1 A4:.5 D5:.5 -:.5 | C5:.5 A4:.5 F4:.5 D4:.5 D5:1 C5:.5 -:.5 | Bb4:.5 G4:.5 Eb4:1 Bb4:1 F4:.5 -:.5 | E4:.5 C#4:.5 A3:.5 C#4:.5 E4:.5 G4:.5 Bb4:.5 A4:.5",
        "D5:.5 E5:.5 G5:1 Bb4:.5 A4:.5 G4:.5 -:.5 | F#4:.5 A4:.5 C5:1 E5:1 D5:1 | C5:1 Ab4:.5 G4:.5 F4:1 Eb4:1 | E4:.5 G#4:.5 B4:.5 D5:.5 F5:.5 E5:1 -:.5"),
    "boss": Chart("What the Anchor Keeps", 124, 7, "ritual", "cello", "organ", "sax",
        "Dpedal Dm9 Eb6 A7b9 Dpedal Gm6 Em7b5 A7b9",
        "Fm Gpedal Gm6 E7 Dpedal Eb6 A7b9 Dm",
        "D3:1 A3:.5 D4:1.5 Eb4:.5 E4:.5 F4:1 A3:1 -:1 | C4:1 D4:1 F4:1 A4:1 F4:.5 E4:.5 D4:1 -:1 | Eb4:1 G4:.5 Bb4:1.5 F4:1 Eb4:1 D4:1 -:1 | C#4:1 E4:1 Bb4:1 A4:2 C#4:1 -:1",
        "F4:1 Ab4:.5 C5:1.5 Eb5:.5 C5:.5 Ab4:1 F4:1 -:1 | G4:1 D5:1 F#4:1 G4:2 D4:1 -:1 | Bb4:1 A4:.5 G4:1.5 E4:1 G4:1 D4:1 -:1 | G#4:1 B4:1 D5:1 F5:1 E5:1.5 D5:.5 -:1"),
    "epilogue": Chart("Morning Beyond the Breakwater", 70, 4, "slow", "piano", "cello", "guitar",
        "Dm9 BbM7 Gm9 A7 Dm9 FM7 Gm9 C9",
        "FM7 CM7 BbM7 F6 Gm9 C9 FM9 F6",
        "D4:1 F4:.5 E4:.5 A4:1 C5:1 | Bb4:1.5 A4:.5 F4:1 D4:1 | G4:.5 Bb4:.5 D5:1 C5:1 A4:1 | E4:1 G4:.5 C#5:.5 A4:1.5 -:.5",
        "A4:1 C5:.5 E5:.5 F5:1.5 -:.5 | E5:1 D5:.5 C5:.5 G4:1 E4:1 | F4:1 Bb4:.5 C5:.5 D5:1 F5:1 | C5:1.5 A4:.5 G4:.5 A4:.5 F4:1"),
    "farm": Chart("Hands in the Orchard", 104, 3, "waltz", "guitar", "felt", "flute",
        "F6 Am7 Bb6 C9 F6 Dm Gm9 C9",
        "Dm9 BbM7 FM7 C9 Gm9 C9 Bb6 F6",
        "A4:.5 G4:.5 F4:1 C4:1 | E4:1 G4:.5 A4:.5 C5:1 | D5:.5 C5:.5 Bb4:1 F4:1 | G4:1 A4:.5 G4:.5 E4:.75 -:.25",
        "F4:.5 A4:.5 D5:1 E5:1 | F5:1 D5:.5 C5:.5 Bb4:1 | A4:1 C5:.5 A4:.5 F4:1 | E4:1 G4:1 C5:.75 -:.25"),
    "harbour": Chart("Slack Water", 86, 6, "tide", "accordion", "guitar", "cello",
        "Dm9 Dm Bb6 A7 Dm9 F6 Gm9 A7b9",
        "F6 C9 BbM7 F6 Gm6 Dm9 Em7b5 A7b9",
        "D4:.5 F4:1 E4:.5 A4:1 C5:.5 A4:.5 F4:1.5 -:.5 | D4:1 A3:.5 D4:1 F4:.5 A4:1 F4:1 D4:1 | Bb3:.5 D4:1 F4:1.5 G4:.5 F4:.5 D4:1.5 -:.5 | E4:.5 C#4:1 A3:1.5 G4:1 E4:.5 C#4:1 -:.5",
        "A4:1 C5:.5 D5:1 F5:.5 C5:1 A4:1 F4:1 | G4:1 A4:.5 Bb4:1 C5:.5 E5:1 D5:1 C5:1 | Bb4:1 D5:.5 F5:1 G5:.5 F5:1 D5:1 Bb4:1 | A4:1 G4:.5 A4:.5 C5:1 F4:2 -:1"),
    "village": Chart("Bicycles in the Rain", 108, 4, "swing", "flute", "guitar", "vibes",
        "CM7 Am9 FM7 G7 CM7 D7 Gm9 C9",
        "FM7 Fm CM7 A7 Gm9 G7 CM7 G7",
        "E4:1 G4:.5 A4:.5 C5:1 B4:.5 -:.5 | E4:.5 G4:.5 B4:1 A4:.5 E4:1 -:.5 | F4:.5 A4:.5 C5:1 E5:.5 C5:1 A4:.5 | B4:1 G4:.5 D4:.5 G4:1.5 -:.5",
        "A4:1 C5:.5 D5:.5 E5:1 F5:1 | Eb5:1 C5:.5 Ab4:.5 G4:1 F4:1 | G4:1 E4:.5 G4:.5 B4:1 D5:1 | C#5:.5 B4:.5 A4:1 E4:1 -:1"),
    "abbey": Chart("Stone Holds the Weather", 61, 3, "chapel", "cello", "organ", "flute",
        "Dm9 BbM7 F6 A7 Gm9 Dm9 Em7b5 A7b9",
        "Fm Db6 AbM7 Cm9 BbM7 Gm6 A7b9 Dm",
        "D4:1.5 F4:.5 E4:1 | F4:.5 D4:.5 Bb3:1 A3:1 | A3:1 C4:1 F4:1 | E4:1 G4:.5 Bb4:.5 A4:.75 -:.25",
        "F4:1 Ab4:.5 C5:.5 Eb5:1 | Db5:1 Ab4:.5 G4:.5 F4:1 | G4:1 Ab4:1 C5:1 | D5:1.5 Eb5:.5 C5:.75 -:.25"),
    "tunnels": Chart("The Drain Under North Quay", 95, 5, "broken", "vibes", "cello", "felt",
        "Dpedal Dm Eb6 A7b9 Gpedal Gm6 Em7b5 A7b9",
        "Dpedal Fm Cm9 Eb6 Gpedal Gm6 Em7b5 Dpedal",
        "A3:.5 D4:1 Eb4:.5 -:1 D4:.5 A3:.5 -:1 | F4:.5 E4:.5 D4:1 -:1 A3:.5 C4:1.5 | Bb3:1 G4:.5 F4:1.5 -:1 Eb4:1 | E4:.5 Bb4:.5 A4:1 C#4:1 -:2",
        "D4:1 Eb4:.5 A4:1.5 -:2 | C5:.5 Ab4:1 F4:.5 Eb4:1 C4:1.5 -:.5 | Eb4:.5 G4:.5 D5:1.5 C5:.5 Bb4:1 -:1 | G4:1 F4:.5 Eb4:.5 Bb3:1 -:2"),
    "jonah": Chart("All the Dials Glow", 99, 4, "swing", "sax", "guitar", "piano",
        "Bb6 Gm9 Cm9 F6 BbM7 D7 Gm9 C9",
        "Eb6 Eb6 Dm9 G7 Cm9 C7 Bb6 F6",
        "F4:1 Bb4:.5 C5:.5 D5:1 F5:.5 D5:.5 | Bb4:.5 A4:.5 G4:1 D4:1.5 -:.5 | G4:.5 Bb4:.5 Eb5:1 D5:.5 C5:1 -:.5 | A4:1 F4:.5 G4:.5 C5:1.5 -:.5",
        "Bb4:1 D5:.5 Eb5:.5 G5:1 F5:1 | Eb5:1 C5:.5 Bb4:.5 G4:1 Bb4:1 | A4:.5 C5:.5 D5:1 E5:.5 F5:1 -:.5 | D5:1 B4:.5 G4:.5 F4:1.5 -:.5"),
    "mara": Chart("Paper, Thread and Ink", 92, 3, "waltz", "felt", "cello", "vibes",
        "Am9 FM9 C9 E7 Am9 Dm9 Bm7b5 E7",
        "FM7 CM7 Dm9 Am7 BbM7 Bm7b5 E7 Am9",
        "A4:.5 C5:1 B4:.5 E5:1 | A4:1 C5:.5 A4:.5 F4:1 | G4:.5 Bb4:.5 E5:1 D5:1 | B4:.75 G#4:.25 E4:1.5 -:.5",
        "E5:.5 F5:.5 A5:1 E5:1 | D5:1 B4:.5 C5:.5 G4:1 | F4:.5 A4:.5 D5:1 E5:1 | C5:1 G4:.5 A4:.5 E4:.75 -:.25"),
    "hester": Chart("The Missing Eighth", 72, 4, "beacon", "flute", "organ", "bell",
        "Dm9 BbM7 Gm6 A7 Dm9 FM7 Gm9 A7b9",
        "BbM7 FM7 Gm9 Dm9 BbM7 Gm9 A7 Dm9",
        "A4:1 D5:1.5 F5:.5 E5:1 | D5:1.5 Bb4:.5 A4:1 -:1 | G4:1 Bb4:1.5 D5:.5 E5:1 | C#5:1.5 Bb4:.5 A4:1 -:1",
        "F5:1 D5:.5 F5:.5 Bb5:1 A5:1 | G5:.5 F5:.5 E5:1 C5:1 A4:1 | Bb4:1 D5:.5 F5:.5 G5:1 D5:1 | E5:1 F5:.5 E5:.5 D5:1 -:1"),
}

# (beat, hold), voiced as an instrument's naturally useful register.
COMP = {
    "slow": ([0, 2.67], [1.65, 1.05]),
    "swing": ([.66, 1.66, 3], [.36, .51, .62]),
    "waltz": ([1, 2.08], [.73, .62]),
    "tide": ([.66, 2.14, 3.65, 5], [.45, .54, .58, .62]),
    "broken": ([.08, 3.25], [2.4, 1.05]),
    "chase": ([.5, 1.5, 2.75, 3.5], [.27, .32, .33, .28]),
    "ritual": ([0, 2.65, 4.65], [2.2, 1.3, 1.85]),
    "chapel": ([0, 2], [1.85, .85]),
    "beacon": ([0, 2.5], [2.35, 1.4]),
}

# A directional bass line goes to the NEXT harmony, never a repeated octave
# ping-pong. Approaches resolve across the loop itself.
BASS = {
    "slow": ([0, 2, 3.64], [0, 7, "next"], [1.72, 1.42, .27]),
    "swing": ([0, 1, 2, 3], [0, 7, "third", "next"], [.77, .77, .76, .78]),
    "waltz": ([0, 2.67], [0, "next"], [1.53, .25]),
    "tide": ([0, 2, 3, 5.65], [0, 7, "third", "next"], [1.65, .71, 2.15, .26]),
    "broken": ([0, 2.5, 4.5], [0, 7, "next"], [1.7, 1.35, .39]),
    "chase": ([0, .66, 1.5, 2, 2.75, 3.5], [0, 0, 12, 7, 0, "next"], [.47, .47, .34, .6, .35, .33]),
    "ritual": ([0, 1, 2, 3.5, 4.5, 5, 6.5], [0, 12, 0, 7, 12, 0, "next"], [.81, .7, .8, .7, .4, 1, .34]),
    "chapel": ([0], [0], [2.8]),
    "beacon": ([0, 2.85], [0, 7], [2.6, .95]),
}

DRUMS = {
    "slow": {"brush": [(1,.31), (3,.43)], "rim": [(2.66,.25)]},
    "swing": {"brush": [(0,.38), (1.66,.28), (2,.49), (3.66,.25)], "rim": [(1,.55), (3,.56)]},
    "waltz": {"brush": [(0,.29), (1,.23), (2,.38)]},
    "tide": {"brush": [(0,.42), (1.5,.23), (3,.45), (4.5,.23)], "rim": [(3,.32)]},
    "broken": {"timpani": [(0,.52)], "rim": [(3.5,.30), (4.5,.21)]},
    "chase": {"kick": [(0,.54), (2.5,.51)], "snare": [(1,.54), (3,.59)], "hat": [(.5,.46), (1.75,.31), (3.5,.42)]},
    "ritual": {"timpani": [(0,.72), (3,.62), (5,.67)], "rim": [(1.5,.44), (4.5,.42), (6.5,.33)]},
    "chapel": {}, "beacon": {},
}


def phrase(chart, notation):
    bar_notes = []
    for measure in notation.split("|"):
        events, time = [], 0.0
        for atom in measure.split():
            note, hold = atom.split(":")
            hold = float(hold)
            if note != "-":
                events.append((time, midi(note), hold))
            time += hold
        if time != chart.meter:
            raise ValueError(f"{chart.title}: {measure} totals {time}, expected {chart.meter}")
        bar_notes.append(events)
    if len(bar_notes) != 4:
        raise ValueError(f"{chart.title}: expected a four-bar statement")
    return bar_notes


def swing(pos, groove):
    return pos + .13 if groove == "swing" and pos % 1 == .5 else pos


def make_song(name):
    c = CHARTS[name]
    a, b = c.a.split(), c.b.split()
    if len(a) != 8 or len(b) != 8:
        raise ValueError(f"{name}: expected two eight-bar changes")
    motif, bridge = phrase(c, c.hook), phrase(c, c.bridge)
    parts = a + b + a[:8]
    song = Song(c.bpm, bars=len(parts), beats_per_bar=c.meter, seed=201 + list(CHARTS).index(name))
    song.track("lead", c.lead, gain=1.05, pan=.12, reverb=.20)
    song.track("answer", c.answer, gain=.63, pan=-.34, reverb=.35)
    song.track("comp", c.comp, gain=.65, pan=-.12, reverb=.22)
    song.track("bass", "upright" if c.groove != "ritual" else "bass", gain=.87, reverb=.045)
    for drum in DRUMS[c.groove]:
        song.track(drum, drum, gain=.48 if drum in ("kick", "timpani") else .68, pan=.16, reverb=.14)
    places, holds = COMP[c.groove]
    bass_times, bass_steps, bass_holds = BASS[c.groove]
    for i, symbol in enumerate(parts):
        start = i * c.meter
        root, upper = H[symbol]
        pitches = [midi(p) for p in upper.split()]
        r = midi(root)
        next_root = midi(H[parts[(i + 1) % len(parts)]][0])
        next_note = r + (next_root - r + 6) % 12 - 6
        # The connecting note can share a pitch class with the next root only
        # at a deliberate two-bar pedal. Otherwise lean on a semitone below.
        walk = next_note - (1 if symbol != parts[(i + 1) % len(parts)] else 0)
        third = next(p for p in pitches if (p - r) % 12 in (3, 4)) if any((p - r) % 12 in (3, 4) for p in pitches) else pitches[0]
        for j, (t, step, hold) in enumerate(zip(bass_times, bass_steps, bass_holds)):
            p = (walk if step == "next" else r + (third - r) % 12 if step == "third" else r + step)
            if name in {"veil", "night", "abbey"} and j > 0 and i in (0, 4, 15, 23):
                continue
            song.note("bass", start + t, p, hold, [.66, .47, .55, .40][j % 4])
        for j, (time, hold) in enumerate(zip(places, holds)):
            if (i, j) in [(0, 1), (7, 1), (15, 1), (23, 1)]:
                continue
            hands = pitches[:] if j == 0 else pitches[1:]
            if c.comp == "cello":
                hands = [hands[0] - 12, hands[-1]]
            if c.comp == "guitar":
                hands = hands[-3:]
            if i == 0 and j == 0 and c.groove == "slow":
                hands = hands[:2]
            song.chord("comp", start + time, hands, hold, .39 if j == 0 else .30, strum=.018)
        for drum, pattern in DRUMS[c.groove].items():
            for j, (t, vel) in enumerate(pattern):
                if i < 2 and (j > 0 or drum in {"snare", "rim"}) and c.groove != "chase":
                    continue
                lift = 1.0 if i in (7, 11, 15, 20, 21, 22) else .83
                song.hit(drum, start + t, vel * lift)
        phrase_bar = i % 4
        # Three returns of the same thematic material at contrasting widths.
        # Thin out the second answer and at the loop turn, leaving space for SFX.
        notes = (bridge if 8 <= i < 16 else motif)[phrase_bar]
        for j, (t, p, hold) in enumerate(notes):
            if i in (6, 14, 22) and j % 2:
                continue
            instrument = "answer" if i in (4, 5, 12, 13, 20, 21, 22) else "lead"
            if i == 23 and j == len(notes) - 1:
                if t + hold >= c.meter - .25:
                    continue
            song.note(instrument, start + swing(t, c.groove), p,
                      min(hold * .9, c.meter - swing(t, c.groove) - .025),
                      .69 + (.1 if i in (8, 9, 17, 18) else 0) - .08 * (j % 2))
        if i in (1, 9, 17, 19) and c.groove not in ("broken", "ritual", "chapel", "beacon"):
            song.note("answer", start + c.meter - 1.25, pitches[-1] + 12, .68, .47)
    if name == "hester":
        for start, count in [(0, 7), (8, 7), (16, 8)]:
            for k in range(count):
                song.note("answer", start * c.meter + k * 1.5, "D5" if k == 7 else "A4", .36, .37)
    return song


def write_ogg(name, audio):
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / (name + ".ogg")
    with tempfile.NamedTemporaryFile(suffix=".f32") as raw, tempfile.NamedTemporaryFile(suffix=".ogg", dir=OUT) as ogg:
        audio.astype("<f4").tofile(raw.name)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR),
                        "-ac", "2", "-i", raw.name, "-map_metadata", "-1", "-c:a", "libvorbis",
                        "-q:a", "5", "-metadata", f"title={CHARTS[name].title}", ogg.name], check=True)
        Path(ogg.name).chmod(0o644)
        # Read/copy only after encoding succeeds; NamedTemporaryFile owns cleanup.
        path.write_bytes(Path(ogg.name).read_bytes())
    return path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("names", nargs="*", metavar="CUE")
    args = parser.parse_args()
    unknown = set(args.names) - CHARTS.keys()
    if unknown:
        parser.error(f"unknown cue: {', '.join(sorted(unknown))}")
    for name in args.names or CHARTS:
        song = make_song(name)
        audio = song.render(reverb_seconds=1.55)
        path = write_ogg(name, audio)
        print(f"{name}: {song.length:.1f}s → {path.name}", flush=True)


if __name__ == "__main__":
    main()
