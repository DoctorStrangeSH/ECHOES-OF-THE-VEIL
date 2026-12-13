#!/usr/bin/env python3
"""A Light Across Greyford — original title duet using recorded CC0 instruments.

Download the exact WAVs in recorded_title_sources.json (pinned Git revisions)
into one directory, by basename. Run: python tools/music/recorded_title.py WAV_DIR.
Only the rendered OGG ships. Requires numpy, scipy and FFmpeg.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import warnings

import numpy as np
from scipy.io import wavfile
from scipy.signal import fftconvolve
from synth import SR, midi, highpass, lowpass

ROOT=Path(__file__).resolve().parents[2]
# A question in the piano. The cello enters only after the first statement.
# Same story motif, a new performance: no percussion, click or metronomic pattern.
TEMPI=[64,66,66,61,65,66,67,62,68,70,70,65,69,71,68,62,64,65,65,60,61,59,58,56]
BASS="D2 D2 Bb2 A2 D2 F2 G2 A2 F2 E2 D2 Bb2 G2 E2 A2 D2 Bb2 G2 F2 A2 D2 D2 A2 D2".split()
VOICES=[
 "A2 F3 C4", "A2 E3 A3", "F3 A3 D4", "E3 G3 C#4",
 "A2 F3 C4", "C3 A3 E4", "D3 Bb3 F4", "E3 G3 C#4",
 "C3 A3 G4", "G3 C4 G4", "A2 A3 E4", "F3 A3 D4",
 "D3 Bb3 F4", "B2 G3 D4", "E3 G3 D4", "A2 F3 E4",
 "F3 A3 D4", "D3 Bb3 F4", "C3 A3 E4", "E3 A3 D4",
 "A2 F3 E4", "A2 E3 A3", "E3 G3 C#4", "A2 F3 D4",
]
PIANO=[
 "A3:.5 D4:1 F4:1.55 E4:.95", "D4:2.1 A3:.8 -:1.1",
 "F4:1.1 A4:.9 D5:1.4 C5:.6", "E4:1.5 C#4:1.3 -:1.2",
 "D5:1.5 F5:.5 E5:1.35 -:.65", "C5:1.1 A4:1.1 G4:1.2 -:.6",
 "Bb4:1.8 G4:1.2 D5:1", "C#5:1.5 E5:1.0 A4:.8 -:.7",
 "A4:.6 C5:.9 F5:1.7 G5:.8", "E5:1.3 D5:.7 C5:1.45 -:.55",
 "A4:1 D5:1.4 E5:.6 F5:1", "D5:1.75 C5:.75 A4:1 -:.5",
 "G4:.6 Bb4:.9 D5:1.35 G5:1.15", "F#5:1 E5:.55 D5:1.2 B4:1.25",
 "C#5:1 E5:1.1 A5:1.1 G5:.8", "F5:1.4 E5:.7 D5:1.2 -:.7",
 "A4:1.5 F4:1.1 D4:1.4", "Bb4:1.2 A4:.7 G4:1.3 -:.8",
 "C5:1.4 A4:.8 G4:.7 F4:1.1", "E4:1.9 A3:1.3 -:.8",
 "-:.8 D4:1.5 F4:.9 E4:.8", "D4:2.2 A3:.85 -:.95",
 "G4:1.1 E4:.7 C#4:1.3 -:.9", "D4:2.5 A3:.55 -:.95",
]
CELLO=[
 "-:4","-:4","-:4","-:4",
 "A3:.55 D4:.95 F4:1.4 E4:1.1","D4:2.45 A3:1.1 -:.45",
 "Bb3:1.3 D4:1.05 G3:1.2 -:.45","E3:1.6 G3:.85 A3:1.2 -:.35",
 "A3:1.1 C4:.8 F4:2.1","E4:1 D4:.9 C4:2.1",
 "F3:1.45 A3:.55 D4:1.55 -:.45","Bb3:1 D4:1.03 A3:1.97",
 "G3:1.1 Bb3:.8 D4:2.1","B3:1.1 E4:1.05 G4:1.1 F#4:.75",
 "E4:.95 C#4:.7 E4:.7 G4:.8 A4:.85","F4:1.7 E4:.75 D4:1.3 -:.25",
 "D4:1.25 Bb3:.75 F3:2","G3:1 D4:1.3 Bb3:1.4 -:.3",
 "A3:1.4 C4:.7 F3:1.9","E3:1.2 A3:1.25 D4:1.55",
 "A3:1.5 D4:1.6 -:.9","F3:.9 E3:1 D3:1.6 -:.5",
 "-:.65 E3:1.05 A3:1.35 G3:.95","D3:2.6 -:1.4",
]
def sample_bank(folder):
    sources=json.loads(Path(__file__).with_name('recorded_title_sources.json').read_text())
    bank={'piano':{},'cello':{}}
    for _,_,name,sha,size in sources:
        p=folder / name.rsplit('/',1)[1]
        data=p.read_bytes()
        assert len(data)==size and hashlib.sha1(f'blob {size}\0'.encode()+data).hexdigest()==sha,p
        note=re.search(r'(?:rr1_|susvib_)([A-G]#?\d)',p.name)[1]
        # Upstream C3 is MIDI middle C in both packs. Confirmed by the WAV
        # fundamentals at about 262 Hz; notation in the chart uses C4 instead.
        key=midi(note)+12
        inst='piano' if 'rr1' in name else 'cello'
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',wavfile.WavFileWarning)
            sr,raw=wavfile.read(p)
        assert sr==SR and raw.ndim==2 and raw.shape[1]==2 and raw.dtype.kind=='i'
        x=raw.astype(np.float32)/(2**(raw.dtype.itemsize*8-1))
        onset=np.flatnonzero(np.max(np.abs(x),axis=1) > np.abs(x).max()*(.023 if inst=='piano' else .034))[0]
        offset=max(0,onset-int(SR*(.011 if inst=='piano' else .055)))
        x=x[offset:offset+SR*7]
        p95=np.percentile(np.abs(x[SR//12:SR*2]),96)
        bank[inst][key]=x/max(p95,.001)
    assert len(bank['piano'])>=18 and len(bank['cello'])>=8
    return bank

def mix(bank):
    beat=60/np.array(TEMPI,dtype=float)
    start=np.r_[0,np.cumsum(beat*4)]
    seco=start[-1]
    n=round(SR*seco)
    master=np.zeros((n+SR*4,2),dtype=np.float32)
    music_rng=np.random.default_rng(1962)
    offsets=[0,.14,-.07,.23,-.02,.16,-.12,.26]
    def event(inst,sec,pitch,hold,level,pan):
        key=midi(pitch); pool=bank[inst]
        nearest=min(pool,key=lambda k:abs(k-key))
        step=2**((key-nearest)/12)
        src=pool[nearest]
        release=(1.03 if inst=='piano' else .31)+music_rng.uniform(-.034,.035)
        envelope=np.arange(int((hold+release)*SR))/SR
        phase=np.arange(min(len(envelope),int((len(src)-1)/step)))*step
        lo=phase.astype(int)
        aa=(phase-lo).astype(np.float32)[:,None]
        y=src[lo]*(1-aa)+src[lo+1]*aa
        t=envelope[:len(y)]
        tail=np.clip((t-hold)/release,0,1)
        env=(1-tail)**2
        env*=np.clip(t/(.010 if inst=='piano' else .13),0,1)
        if inst=='cello':
            env*=.75+.25*np.sin(np.pi*np.clip(t/(hold+.08),0,1))
        gain=np.sqrt([1-pan,1+pan])*level
        ix=int(max(0,sec)*SR)
        master[ix:ix+len(y)]+=y*(env[:,None]*gain)
    for i,b in enumerate(beat):
        swell=[.74,.81,.94,1.04,.81,.63][i//4]
        now=start[i]
        event('piano',now+.016,BASS[i],b*(2.45 if i<20 else 2.8),.152*swell,-.12)
        shape=[(.39,.92),(1.54,1.05),(2.57,.96)]
        if i%4==3:
            shape=[(.48,1.44),(1.34,.88),(2.09,1.12)]
        for j,((at,hold),p) in enumerate(zip(shape,VOICES[i].split())):
            if i>=20 and j==2 and i%2: continue
            event('piano',now+b*at+.015*j,p,b*hold,.092*swell,.14)
        for inst,mel in [('piano',PIANO[i]),('cello',CELLO[i])]:
            cursor=0.
            for j,atom in enumerate(mel.split()):
                note,hold=atom.split(':'); d=float(hold)
                if note!='-':
                    amount=(.242 if i<4 else .197) if inst=='piano' else .148
                    if inst=='cello' and 12<=i<16: amount=.188
                    if inst=='piano' and i>=20: amount=.196
                    delay=0.018+b*offsets[(i+j)%len(offsets)]*.28
                    played=max(.24,d*b*(.93 if inst=='piano' else 1.01))
                    event(inst,now+b*cursor+delay,note,played,amount*swell*(1-.09*(j%3)),.085 if inst=='piano' else -.19)
                cursor+=d
            assert np.isclose(cursor,4),(i,inst,cursor)
    out=master[:n].copy()
    out[:SR*4]+=master[n:]
    # A small stereo room around the two existing recordings, no synthetic lead.
    roomt=np.arange(int(1.95*SR))/SR
    mid=np.mean(out,axis=1)
    for ch in range(2):
        impulse=lowpass(music_rng.normal(size=len(roomt)),2250)*np.exp(-roomt*4.4)
        impulse[:int(SR*.028)]=0
        impulse*=.105/np.linalg.norm(impulse)
        for i,delay in enumerate(([.033,.061,.099],[.042,.072,.113])[ch]):
            impulse[round(delay*SR)]+=(.081,.065,-.045)[i]
        tail=fftconvolve(mid,impulse)
        out[:,ch]+=tail[:n]
        out[:len(tail)-n,ch]+=tail[n:]
    padded=np.concatenate((out[-SR//4:],out))
    out=np.stack([highpass(padded[:,c],36)[SR//4:] for c in range(2)],axis=1)
    out=np.tanh(out*min(.119/np.sqrt(np.mean(out**2)),1.42/np.max(np.abs(out))))*.92
    return out.astype('<f4')

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('recordings',type=Path)
    parser.add_argument('--output',type=Path,default=ROOT/'build/prototype-music/title.ogg')
    args=parser.parse_args()
    args.output.parent.mkdir(exist_ok=True, parents=True)
    render=mix(sample_bank(args.recordings))
    subprocess.run(['ffmpeg','-y','-loglevel','error','-f','f32le','-ar',str(SR),'-ac','2','-i','-',
        '-c:a','libvorbis','-q:a','5','-metadata','title=A Light Across Greyford',
        '-metadata','artist=Echoes of the Veil • original score',str(args.output)],input=render.tobytes(),check=True)
    print(f'{args.output.name}: {len(render)/SR:.3f}s stereo')

if __name__=='__main__':
    main()
