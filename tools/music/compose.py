#!/usr/bin/env python3
"""Echoes of the Veil · The tide remembers. Original chamber score.

Render with: python3 tools/music/compose.py [harbour night ...]
Historical prototype only; see docs/production/chamber-score.ru.md.
The original synthesized title chart is retained as a development reference.

Requires numpy, scipy and FFmpeg. No recordings, drums or external samples.
"""
import argparse
from dataclasses import dataclass
from pathlib import Path
import subprocess
import tempfile
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from synth import SR, midi
from chamber import Chamber

OUT = Path(__file__).resolve().parents[2] / "build/prototype-music"

H = {
    # Pedal bass, inner voices and singing top voice. Inversions are deliberate.
    'Dm': 'D2 A2 F3 A3 E4', 'Dm/F': 'F2 A2 D3 A3 E4',
    'Dm/A': 'A2 D3 F3 A3 D4', 'Bb': 'Bb1 F2 D3 A3 F4',
    'Bb/D': 'D2 F2 Bb2 F3 A3', 'Gm': 'G2 D3 Bb3 D4 A4',
    'Gm/Bb': 'Bb1 F2 D3 G3 C4', 'F': 'F2 C3 A3 C4 G4',
    'F/A': 'A2 F3 A3 C4 F4', 'C': 'C2 G2 E3 G3 D4',
    'C/E': 'E2 G2 C3 G3 D4', 'Csus': 'C2 G2 F3 G3 D4',
    'Am': 'A2 E3 C4 E4 B4', 'Am/G': 'G2 E3 A3 C4 E4',
    'Em': 'E2 B2 G3 B3 F#4', 'Em/G': 'G2 B2 E3 B3 F#4',
    'A7': 'A2 E3 G3 C#4 E4', 'Asus': 'A2 E3 G3 B3 D4',
    'Eb': 'Eb2 Bb2 G3 Bb3 F4', 'Ab': 'Ab2 Eb3 G3 C4 Eb4',
    'Fm': 'F2 C3 Ab3 C4 G4', 'F#m': 'F#2 C#3 A3 C#4 G#4',
    'E': 'E2 B2 E3 G#3 B3', 'E7': 'E2 B2 D3 G#3 F4',
    'B': 'B1 F#2 D3 F#3 A3', 'Db': 'Db2 Ab2 F3 Ab3 Eb4',
    'Dsus': 'D2 A2 E3 A3 D4', 'Dveil': 'D2 A2 Eb3 A3 E4',
    'G': 'G2 D3 B3 D4 A4', 'G/B': 'B1 G2 D3 G3 A3',
    'D': 'D2 A2 F#3 A3 E4', 'Cm': 'C2 G2 Eb3 G3 D4',
}

@dataclass(frozen=True)
class Cue:
    title: str
    bpm: int
    meter: int
    lead: str
    bed: str
    answer: str
    style: str
    harmony: str
    melody: str

# Every cue has sixteen written bars, grouped as four distinct phrases.
# A note's hold runs until the next event unless capped by a rest.
# The opening A–D–F–E answer appears in multiple contexts, including the ending.
CHARTS = {
 'title': Cue('The Tide Remembers', 66, 4, 'piano','bow','oboe','ballad',
 'Dm Bb/D Gm/Bb Asus | Dm/F Bb Gm A7 | F C/E Dm Bb | Gm Dm/A Asus Dm',
 'A3:.5 D4:1 F4:1.5 E4:1 | D4:2 A3:1 C4:1 | G4:2 F4:1 D4:1 | E4:3 -:1 /'
 'A4:.5 D5:1 F5:1.5 E5:1 | C5:1 A4:2 F4:1 | G4:1 Bb4:1 D5:1 C5:1 | Bb4:1.5 A4:1.5 -:1 /'
 'A4:1 C5:1 G5:2 | E5:1 D5:1 C5:2 | F5:2 E5:1 D5:1 | C5:1 A4:1 F4:2 /'
 'G4:1 Bb4:1 D5:2 | A4:1 F4:1 E4:2 | D4:1 E4:2 -:1 | D4:3 -:1'),
 'day': Cue('The Flower Stall', 86, 4, 'flute','nylon','piano','open',
 'F C/E Dm Bb | F/A Gm Csus F | Dm Am Bb Gm | F/A C Bb F',
 'C5:.5 F5:1 E5:.5 C5:1 A4:1 | G4:1 E5:1 D5:1 C5:1 | A4:.5 D5:1 F5:1.5 A5:1 | G5:1 F5:2 -:1 /'
 'E5:.5 F5:.5 A5:1 G5:1 F5:1 | D5:1 Bb4:1 D5:1 G5:1 | F5:1 E5:1 D5:1 C5:1 | A4:2 G4:1 F4:1 /'
 'A4:1 D5:1 A5:2 | G5:1 E5:1 C5:2 | D5:1 F5:1 Bb5:1 A5:1 | G5:2 D5:1 -:1 /'
 'C5:1 A4:1 F4:2 | G4:.5 C5:1 E5:1.5 D5:1 | C5:2 A4:1 Bb4:1 | A4:1 F4:2 -:1'),
 'night': Cue('When the Last Window Closes', 58, 4, 'piano','glass','bow','still',
 'Dm Am/G Bb/D Gm/Bb | Bb Gm Dm/A Asus | Fm Db Eb Cm | Gm Dm/F Bb Dm',
 'A4:1 E4:1 D4:2 | -:1 C4:1 E4:2 | F4:1 E4:1 A3:2 | D4:3 -:1 /'
 'F4:2 C5:1 Bb4:1 | A4:1 Bb4:1 G4:2 | E4:1 A4:2 F4:1 | E4:3 -:1 /'
 'Ab4:1 C5:1 Eb5:2 | C5:1 Ab4:1 F4:2 | G4:1 Bb4:1 F5:2 | Eb5:1 D5:1 G4:2 /'
 'Bb4:1 D5:1 A4:2 | F4:1 E4:1 D4:2 | F4:3 -:1 | A3:1 D4:2 -:1'),
 'interior': Cue('The Kindness of Small Rooms', 78, 3, 'nylon','piano','clar','circle',
 'Bb F/A Gm F | Eb Bb/D Csus F | Dm Am/G Gm/Bb Bb | F/A Gm Csus Bb',
 'F4:1 Bb4:1 D5:1 | C5:1 A4:1 F4:1 | G4:.5 A4:.5 Bb4:2 | C5:2 -:1 /'
 'Bb4:1 Eb5:1 G5:1 | F5:1 D5:1 Bb4:1 | G4:1 C5:1 D5:1 | A4:2 -:1 /'
 'A4:.5 D5:.5 F5:2 | E5:1 C5:1 A4:1 | Bb4:1 D5:1 A5:1 | F5:2 D5:1 /'
 'C5:1 A4:1 F4:1 | G4:.5 Bb4:.5 D5:2 | C5:1 G4:2 | Bb4:2 -:1'),
 'veil': Cue('A Door Without a House', 54, 4, 'glass','bow','clar','still',
 'Dsus Dveil Eb Dm/A | Gm/Bb Dveil Dsus A7 | Fm Ab Cm Eb | Dveil Gm Asus Dsus',
 'A4:2 -:1 D5:1 | Eb5:2 E5:1 -:1 | Bb4:1 F5:2 G5:1 | E5:2 A4:2 /'
 'Bb4:2 A4:1 D5:1 | Eb5:3 -:1 | E5:1 A5:2 D5:1 | C#5:2 E5:1 -:1 /'
 'Ab5:2 C6:1 G5:1 | Eb5:1 C5:1 Ab4:2 | G4:1 C5:1 D5:2 | F5:3 -:1 /'
 'Eb5:2 E5:1 D5:1 | Bb4:2 D5:2 | A4:2 E5:1 -:1 | D5:3 -:1'),
 'combat': Cue('A Shadow at Your Heels', 110, 4, 'bow','nylon','piano','urgent',
 'Dm Dm/F Eb Asus | Dm Gm Bb A7 | Fm Eb Db E7 | Dm/F Gm Asus Dm',
 'A3:.5 D4:.5 F4:1 E4:1 A4:1 | F4:.5 A4:.5 D5:1 C5:1 A4:1 | Bb4:1 G4:.5 F4:.5 Eb4:1 D4:1 | E4:1 G4:1 A4:2 /'
 'A4:1 D5:1 F5:1 E5:1 | D5:.5 Bb4:.5 G4:1 A4:1 Bb4:1 | D5:1 F5:1 G5:1 F5:1 | E5:1 C#5:1 Bb4:.5 A4:.5 -:1 /'
 'Ab4:1 C5:1 F5:2 | G5:1 F5:1 Eb5:1 Bb4:1 | Ab4:1 Eb5:1 F5:2 | E5:1 D5:1 B4:1 G#4:1 /'
 'A4:.5 D5:.5 F5:1 A5:2 | Bb5:1 A5:1 G5:2 | E5:1 D5:1 C#5:1 E5:1 | D5:2 A4:1 -:1'),
 'boss': Cue('Everything the Sea Took', 83, 4, 'bow','piano','oboe','crest',
 'Dm Bb/D Gm A7 | Dveil Bb Eb Dm/A | Fm Db Cm A7 | Gm Bb/D Asus Dm',
 'A3:1 D4:1 F4:1 E4:1 | Bb3:1 D4:1 F4:2 | G4:1 A4:1 Bb4:2 | A4:1 E4:1 C#4:2 /'
 'A4:1 D5:1 Eb5:1 E5:1 | F5:2 C5:1 Bb4:1 | G5:1 F5:1 Eb5:2 | D5:1 C5:1 A4:2 /'
 'Ab4:1 C5:1 F5:2 | Ab5:1 G5:1 F5:2 | G5:1 Eb5:1 D5:2 | C#5:1 E5:1 A5:2 /'
 'Bb5:2 A5:1 G5:1 | F5:1 D5:1 A4:2 | D5:1 C#5:1 E5:2 | D5:3 -:1'),
 'epilogue': Cue('The Shore on the Other Side', 62, 4, 'piano','bow','flute','ballad',
 'Dm Bb/D Gm Asus | F C/E Bb F/A | D G/B Em A7 | D Dsus G D',
 'A3:.5 D4:1 F4:1.5 E4:1 | D4:2 F4:1 A4:1 | Bb4:1 A4:1 G4:2 | E4:2 -:2 /'
 'C5:1 A4:1 G4:1 F4:1 | E4:1 G4:1 C5:2 | Bb4:1 A4:1 F4:2 | A4:2 C5:1 E5:1 /'
 'A4:.5 D5:1 F#5:1.5 E5:1 | D5:2 B4:1 A4:1 | G4:1 B4:1 D5:2 | C#5:1 B4:1 A4:2 /'
 'A4:1 D5:1 F#5:2 | A5:1 E5:1 D5:2 | B4:2 A4:1 G4:1 | F#4:1 E4:1 D4:2'),
 'farm': Cue('An Orchard After Rain', 79, 3, 'flute','nylon','clar','open',
 'G D Em C | G/B Am C G | Em B C Am | G/B C D G',
 'D4:.5 G4:.5 B4:1 D5:1 | F#5:1 E5:1 D5:1 | B4:1 G4:1 E4:1 | G4:2 -:1 /'
 'D5:1 G5:1 F#5:1 | E5:1 C5:1 A4:1 | G4:1 C5:1 E5:1 | D5:2 -:1 /'
 'E5:1 B4:1 G4:1 | F#4:1 D5:1 A4:1 | G4:1 C5:1 G5:1 | A5:1 E5:1 C5:1 /'
 'D5:1 B4:1 G4:1 | E4:1 G4:1 C5:1 | D5:1 F#4:1 A4:1 | G4:2 -:1'),
 'harbour': Cue('Lanterns Across the Water', 94, 6, 'clar','nylon','bow','tide',
 'Dm Bb Gm Asus | Dm/F Bb C F | F/A Gm Bb Csus | Dm Bb/D Gm Dm',
 'A3:1 D4:1 F4:2 E4:1 D4:1 | F4:1 Bb4:2 C5:1 Bb4:2 | A4:1 G4:1 D4:2 Bb3:2 | D4:1 E4:2 A4:2 -:1 /'
 'A4:1 D5:1 F5:2 E5:1 D5:1 | C5:2 A4:1 Bb4:2 F4:1 | G4:1 C5:2 D5:2 E5:1 | F5:3 C5:2 -:1 /'
 'A4:1 C5:1 F5:2 A5:2 | G5:2 D5:1 Bb4:2 A4:1 | Bb4:1 F5:1 C5:2 Bb4:2 | G4:1 D5:2 C5:2 -:1 /'
 'A4:1 F4:2 E4:1 D4:2 | F4:1 A4:2 Bb4:2 C5:1 | D5:1 Bb4:1 A4:2 G4:2 | F4:1 E4:1 D4:3 -:1'),
 'village': Cue('On the Lane to St Carrow', 82, 4, 'nylon','bow','flute','open',
 'C Am F G | C/E F Csus C | Am Em/G F C/E | Dm F G C',
 'G4:.5 C5:.5 E5:1 D5:1 C5:1 | A4:1 E5:1 G5:2 | F5:1 C5:1 A4:1 G4:1 | B4:1 D5:1 G4:2 /'
 'E4:1 G4:1 C5:1 E5:1 | A5:1 G5:1 F5:2 | F5:1 D5:1 C5:2 | E5:1 G4:1 C5:2 /'
 'A4:1 C5:1 E5:2 | B4:1 E5:1 G5:2 | A5:1 G5:1 F5:2 | E5:1 G5:1 E5:1 C5:1 /'
 'A4:1 F4:1 D4:2 | F4:1 A4:1 C5:2 | B4:1 D5:1 G4:2 | C5:3 -:1'),
 'abbey': Cue('The Stone Keeps Singing', 60, 3, 'bow','glass','oboe','still',
 'Dm Bb/D Gm/Bb A7 | Dm/F Gm Asus Dm | Fm Db Ab Eb | Gm Bb/D Asus Dm',
 'D4:2 A3:1 | Bb3:1 D4:1 F4:1 | G4:1 D4:2 | C#4:2 -:1 /'
 'A3:1 D4:1 F4:1 | G4:2 Bb4:1 | A4:1 E4:2 | F4:1 E4:1 D4:1 /'
 'Ab4:1 C5:1 Eb5:1 | Db5:2 Ab4:1 | C5:1 Eb5:1 G5:1 | F5:2 -:1 /'
 'D5:1 Bb4:1 G4:1 | F4:1 A4:1 Bb4:1 | D5:1 E5:2 | D5:2 -:1'),
 'tunnels': Cue('Below the Waterline', 65, 4, 'clar','glass','bow','still',
 'Dveil Eb Dsus Dm/A | Cm Eb Dveil A7 | Gm/Bb Fm Db Asus | Dveil Eb Asus Dsus',
 'D4:1 -:1 Eb4:2 | G4:2 F4:1 Eb4:1 | A3:2 E4:2 | F4:2 E4:1 -:1 /'
 'G4:1 C5:1 D5:2 | Eb5:2 Bb4:2 | A4:2 Eb5:1 E5:1 | C#5:3 -:1 /'
 'Bb4:2 D5:2 | C5:2 Ab4:1 G4:1 | Ab4:1 Eb5:1 F5:2 | E5:2 A4:1 -:1 /'
 'Eb5:1 D5:1 A4:2 | Bb4:1 G4:1 F4:2 | E4:2 A3:2 | D4:3 -:1'),
 'jonah': Cue('In Between Stations', 77, 4, 'clar','piano','nylon','open',
 'Bb Gm F/A Bb/D | Eb Gm Csus F | Am Dm Bb C/E | F/A Gm F Bb',
 'F4:.5 Bb4:1 C5:.5 D5:1 F5:1 | G5:2 Bb4:1 D5:1 | C5:1 A4:1 G4:2 | F4:1 A4:1 Bb4:2 /'
 'G4:1 Bb4:1 Eb5:2 | D5:1 Bb4:1 G4:2 | F4:1 G4:1 C5:1 D5:1 | A4:3 -:1 /'
 'E5:1 G5:1 A5:2 | F5:1 E5:1 D5:2 | D5:1 F5:1 Bb5:2 | G5:1 E5:1 D5:2 /'
 'C5:1 A4:1 F4:2 | G4:1 D5:1 A4:2 | C5:1 A4:1 F4:2 | Bb4:3 -:1'),
 'mara': Cue('The Things She Did Not Write', 69, 3, 'piano','bow','nylon','circle',
 'Am F C/E Em | Am/G Dm Bb E7 | F C G/B Am | Dm F/A E7 Am',
 'E4:.5 A4:.5 C5:1 B4:1 | A4:1 F4:2 | G4:1 C5:1 E5:1 | B4:2 -:1 /'
 'E5:1 C5:1 A4:1 | F4:1 A4:1 D5:1 | F5:1 C5:1 Bb4:1 | B4:1 G#4:1 E4:1 /'
 'A4:.5 C5:.5 F5:2 | G5:1 E5:1 C5:1 | D5:1 B4:1 A4:1 | C5:2 -:1 /'
 'A4:1 D5:1 F5:1 | E5:1 C5:1 A4:1 | G#4:1 B4:1 E5:1 | A4:2 -:1'),
 'hester': Cue('A Light That Waits', 72, 4, 'oboe','bow','piano','ballad',
 'Gm Bb/D Eb F | Gm Dm/F Bb C | F C/E Dm Bb | Eb Gm Asus Gm',
 'D4:1 G4:1 Bb4:1 A4:1 | F4:1 Bb4:1 D5:2 | Eb5:1 D5:1 Bb4:2 | C5:1 A4:1 F4:2 /'
 'G4:1 Bb4:1 G5:2 | F5:1 E5:1 D5:2 | C5:1 Bb4:1 F4:2 | G4:1 C5:1 E5:2 /'
 'F5:1 A5:1 C6:2 | G5:1 E5:1 C5:2 | A4:1 D5:1 F5:2 | D5:2 C5:1 Bb4:1 /'
 'G4:1 Bb4:1 Eb5:2 | D5:1 Bb4:1 G4:2 | A4:1 E5:1 D5:2 | Bb4:1 A4:1 G4:2'),
}

def make_song(name):
    c = CHARTS[name]
    symbols = c.harmony.replace('|', '').split()
    notes = [bar.strip() for section in c.melody.split('/') for bar in section.split('|')]
    assert len(symbols) == len(notes) == 16, (name,len(symbols),len(notes))
    s = Chamber(c.bpm, c.meter * 32, seed=1617 + list(CHARTS).index(name))
    for ix in range(32):
        i, take = ix % 16, ix//16
        b, phrase = ix*c.meter, i//4
        chord = list(map(midi,H[symbols[i]].split()))
        root, fifth, low, middle, high = chord
        p = [fifth, low, middle, high]
        crest = ([.82,1.,1.16,.85] if not take else [.76,.93,1.10,.64])[phrase]
        if c.style == 'still':
            s.note('bow', b+.02, root+12, c.meter*.96,.17*crest,-.25)
            s.note(c.bed,b+.16,middle,c.meter*.78,.21*crest,.42)
            if i%4 in (1,2):
                s.note(c.bed,b+1.55,high,c.meter*.49,.14*crest,-.32)
        elif c.style in ('crest','urgent'):
            s.note('bow',b+.04,root+12,c.meter*.86,.28*crest,-.36)
            s.note('bow',b+.13,low,c.meter*.70,.19*crest,.36)
            if i not in (7,15):
                pattern = ((0,0),(.65,1),(1.2,2),(2.15,3),(2.67,1),(3.25,2)) if c.style=='urgent' else ((0,0),(.8,2),(1.8,1),(2.5,3))
                for t,k in pattern:
                    s.note(c.bed,b+t,p[k],.72,.29*crest,(-.25,.25)[k%2])
        else:
            if i!=15 or not take:
                s.note('bow' if c.style=='ballad' else 'nylon',b+.025,root+12,c.meter*.87,.17*crest,-.25)
            pattern = {
                'ballad': ((.0,0),(.52,1),(1.16,2),(2.52,3)),
                'open': ((.0,0),(.72,2),(1.45,3)),
                'circle': ((.0,0),(.63,1),(1.22,2),(2.05,3)),
                'tide': ((.0,0),(.80,1),(1.54,2),(3.16,3),(4.34,2),(5.05,1)),
            }[c.style]
            for t,k in pattern:
                if i%4==3 and k==3 and (take or phrase!=1):
                    continue
                hold = min(c.meter-t,.95 if c.bed!='bow' else 1.80)
                s.note(c.bed,b+t,p[k],hold,.21*crest,(-.33,.33)[k%2])
        t=0
        for j, tok in enumerate(notes[i].split()):
            n, hold = tok.split(':')
            d = float(hold)
            if n!='-':
                voice = c.answer if take and phrase in (0,2) else c.lead
                m=midi(n)
                # Keep the second appearance intimate, then answer in a different register.
                if take and phrase==3 and c.style!='urgent' and m>=67:
                    m-=12
                h = d*(.94 if voice in ('bow','flute','oboe','clar') else .88)
                s.note(voice,b+t,m,h,(.55 if j==0 else .44)*crest,.03 if not take else .13)
                if i%4 in (1,2) and j==0 and phrase in (1,2) and c.style!='still':
                    p2=min(p,key=lambda q: abs(q+12-m+5))
                    s.note('bow',b+t+.3,p2,min(c.meter-t-.3,d+1),.16*crest,-.47)
            t+=d
        assert t==c.meter,(name,i,t,c.meter)
    return s

def render(name):
    song = make_song(name)
    audio = song.render()
    path = OUT / (name + '.ogg')
    with tempfile.NamedTemporaryFile(suffix='.f32') as raw, tempfile.NamedTemporaryFile(suffix='.ogg',dir=OUT) as ogg:
        audio.astype('<f4').tofile(raw.name)
        subprocess.run(['ffmpeg','-y','-loglevel','error','-f','f32le','-ar',str(SR),'-ac','2','-i',raw.name,
                        '-c:a','libvorbis','-q:a','5','-metadata',f'title={CHARTS[name].title}',
                        '-metadata','album=Echoes of the Veil: The Tide Remembers',ogg.name],check=True)
        path.write_bytes(Path(ogg.name).read_bytes())
    return f'{name}: {song.length:.1f}s → {path.name}'

if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names',nargs='*')
    args=parser.parse_args()
    synthetic=[name for name in CHARTS if name!='title']
    unknown=set(args.names)-set(synthetic)
    if 'title' in unknown:
        parser.error('the in-game title is licensed separately')
    if unknown:
        parser.error(f'unknown cue: {sorted(unknown)}')
    OUT.mkdir(exist_ok=True, parents=True)
    with ProcessPoolExecutor(max_workers=2) as pool:
        for report in pool.map(render,args.names or synthetic):
            print(report,flush=True)
