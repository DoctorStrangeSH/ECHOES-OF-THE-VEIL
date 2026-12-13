"""Small stereo chamber renderer; original, sample-free instrument models."""
import numpy as np
from scipy.signal import fftconvolve
from synth import SR, freq, adsr, lowpass, highpass

def struck(f, t, v, rng, nylon=False):
    # Slight stiffness stretches upper partials; relative weights follow the
    # strike position. The body gets its own short response, not a held synth tone.
    a = np.zeros_like(t)
    stiffness = .00008 if nylon else .00019*(1+f/700)
    for k in range(1, min(18,int(15500/f))+1):
        partial = f*k*np.sqrt(1+stiffness*(k*k-1))
        contact = np.sin(np.pi*k*(.19 if nylon else .128))
        gain = contact / (k**(.92 if nylon else 1.16))
        decay = (.065 if nylon else .09)*k+(1.35 if nylon else .82)+.00085*f
        center = 2*np.pi*partial*t
        tone = np.cos(center+rng.uniform(-.6,.6))
        if not nylon:
            tone=.66*tone+.21*np.cos(center*(.9992-k*.000026))+.13*np.cos(center*1.00107)
        a += gain*tone*np.exp(-decay*t)
    body = lowpass(highpass(rng.normal(size=len(t)),140),1400 if nylon else 2800)
    return a*(1-np.exp(-t*(260 if nylon else 430))) + body*np.exp(-t*69)*(.072+.04*v)

def voice(name,m,dur,v,rng):
    f=freq(m)
    rel={'piano':.60,'nylon':.47,'glass':.88,'bow':.31,'flute':.18,'oboe':.19,'clar':.22}[name]
    t=np.arange(int((dur+rel)*SR)) / SR
    if name in ('piano','nylon'):
        a=struck(f,t,v,rng,name=='nylon')
        env=adsr(len(t),.007,.4,.72,rel,dur)
        scale=.49 if name=='piano' else .43
    elif name=='glass':
        a=sum(weight*np.sin(2*np.pi*f*ratio*t)*np.exp(-t*decay)
              for ratio,weight,decay in [(1,.84,1.3),(2.003,.16,2.7),(3.992,.11,4.5),(5.014,.06,7)])
        env=adsr(len(t),.052,.74,.58,rel,dur)
        scale=.34
    else:
        rates, colors, swell, scale = {
            'bow': ([4.89,5.21,5.42],[1,.49,.30,.22,.11,.08,.05,.035],.16,.33),
            'flute': ([4.42],[1,.19,.075,.025],.075,.40),
            'oboe': ([4.66],[.82,.31,.38,.14,.12,.08,.04],.078,.34),
            'clar': ([4.13],[1,.078,.31,.05,.102,.017,.041],.070,.39)
        }[name]
        a=np.zeros_like(t)
        for k,r in enumerate(rates):
            # Delayed vibrato plus a tiny pitch scoop; each bow has different drift.
            drift=np.exp(-t*12)*.004*f*(1 if k==1 else -1)
            rate=r*(1+rng.uniform(-.06,.06))
            bend=(1-np.exp(-t*3.1))*(.21 if name=='bow' else .15)
            detune=[-.00145,.00011,.00179][k] if len(rates)>1 else 0
            phase=2*np.pi*np.cumsum(f*(1+detune)+drift)/SR+bend*np.sin(2*np.pi*rate*t)
            for i, weight in enumerate(colors,1):
                a += (weight*np.sin(i*phase+k*.48))*np.exp(-.0022*i*f/1000)/len(rates)
        breath=lowpass(highpass(rng.normal(size=len(t)),520),2560)
        a += breath*(.024 + .055*np.exp(-t*13))
        a *= .93+.07*np.sin(2*np.pi*(1.9+rng.uniform(0,.6))*t+.55)
        env=adsr(len(t),min(swell,dur*.45),.34,.83,rel,dur)
    return a*env*(v**1.05)*scale

class Chamber:
    def __init__(self,bpm,beats,seed):
        self.beat=60/bpm
        self.length=beats*self.beat
        self.rng=np.random.default_rng(seed)
        self.events=[]

    def note(self,name,beat,m,dur,vel,pan):
        assert dur>0
        # The accompaniment breathes gradually around phrase boundaries rather
        # than sitting on machine subdivisions; shared timing preserves attacks.
        flex=.035*np.sin(beat*np.pi/8)+.016*np.sin(beat*np.pi/3)
        time=beat*self.beat+flex+self.rng.uniform(-.018,.018)
        self.events.append((name,time,m,dur*self.beat,vel*self.rng.uniform(.957,1.045),pan))

    def render(self):
        n=round(self.length*SR)
        tail=int(SR*3)
        dry=np.zeros((n+tail,2),dtype=np.float32)
        for name,time,m,dur,v,p in self.events:
            s=round(time*SR)%n
            a=voice(name,m,dur,v,self.rng)
            a=a[:len(dry)-s]
            phi=(1+p)*np.pi/4
            dry[s:s+len(a),0]+=a*np.cos(phi)
            dry[s:s+len(a),1]+=a*np.sin(phi)
        room=int(1.7*SR)
        t=np.arange(room)/SR
        mono=(dry[:,0]+dry[:,1]) * .5
        for ch,early in enumerate(([.024,.049,.081,.133],[.031,.055,.098,.142])):
            impulse=lowpass(self.rng.normal(size=room),3050)*np.exp(-t*5.7)
            impulse[:int(.037*SR)]=0
            impulse*=.105/(np.linalg.norm(impulse)+1e-9)
            for i,d in enumerate(early):
                impulse[round(d*SR)]+=(.116,.075,-.047,.031)[i]
            dry[:,ch]+=fftconvolve(mono,impulse)[:len(dry)].astype(np.float32)
        out=dry[:n]
        out[:tail]+=dry[n:]
        prefix=np.concatenate((out[-SR//4:],out))
        mastered=np.stack([highpass(prefix[:,i],33)[SR//4:] for i in range(2)],axis=1)
        rms=np.sqrt(np.mean(mastered**2))
        peak=np.abs(mastered).max()
        # Transparent, gentle transient rounding; keep attacks and scene dynamics.
        return .92*np.tanh(mastered*min(.124/rms,1.27/peak))
