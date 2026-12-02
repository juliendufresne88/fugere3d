# Cue original « Tetris Gilligan » : fanfare héroïque style aventure années 80 (composition originale,
# progression I–bVI–bVII–I en ré majeur, motif ascendant de quartes/quintes). Synthèse cuivres + cordes.
import numpy as np, wave
SR = 44100
def note_hz(m): return 440.0 * 2 ** ((m - 69) / 12)
def env(n, a=0.04, r=0.25):
    e = np.ones(n); na = int(a*SR); nr = int(r*SR)
    if na: e[:na] = np.linspace(0, 1, na)
    if nr and nr < n: e[-nr:] *= np.linspace(1, 0, nr)
    return e
def brass(m, dur, vel=0.5):
    n = int(dur*SR); t = np.arange(n)/SR; f = note_hz(m)
    vib = 1 + 0.004*np.sin(2*np.pi*5.5*t)*np.clip(t/0.3, 0, 1)
    ph = 2*np.pi*f*np.cumsum(vib)/SR
    bright = np.clip(t/0.12, 0, 1)
    s = sum((1.0/k)*(0.6+0.4*bright)**k*np.sin(k*ph) for k in range(1, 9))
    return vel*s*env(n, 0.05, min(0.3, dur*0.4))
def strings(m, dur, vel=0.25):
    n = int(dur*SR); t = np.arange(n)/SR
    out = np.zeros(n)
    for det in (-0.07, 0.0, 0.06):
        f = note_hz(m + det)
        saw = 2*((t*f) % 1) - 1
        out += saw
    k = np.ones(40)/40; out = np.convolve(out, k, mode='same')
    return vel*out/3*env(n, 0.35, 0.6)
def timp(dur, m=38, vel=0.7):
    n = int(dur*SR); t = np.arange(n)/SR
    return vel*np.sin(2*np.pi*note_hz(m)*t*(1-0.05*t))*np.exp(-t*4)
total = 7.5
mix = np.zeros(int(total*SR)+SR)
def put(sig, at):
    i = int(at*SR); mix[i:i+len(sig)] += sig[:len(mix)-i]
# Cordes en trémolo qui montent (trou noir, 0–3 s)
for i, m in enumerate([50, 53, 57, 60, 62]):
    put(strings(m, 2.0 - i*0.25, 0.18), i*0.25)
put(timp(1.5), 0.0); put(timp(1.0), 1.0)
# Motif original (cuivres) : D–A–D' / F–G–A / Bb–C–D (ascendant)
mot = [(62,0.35),(69,0.35),(74,0.9),(65,0.3),(67,0.3),(69,0.9),(70,0.4),(72,0.4),(74,1.6)]
t0 = 1.6
for m, d in mot:
    put(brass(m, d+0.05, 0.42), t0); put(brass(m-12, d+0.05, 0.25), t0); t0 += d
# Accords I – bVI – bVII – I (D, Bb, C, D)
chords = [([50,57,62,66],1.6),([46,53,58,62],3.0),([48,55,60,64],4.4),([50,57,62,66,69],5.2)]
for notes, at in chords:
    for m in notes:
        put(strings(m+12, 1.5 if at < 5 else 2.3, 0.12), at)
        put(brass(m, 1.3 if at < 5 else 2.1, 0.16), at)
    put(timp(1.2, 38 if at not in (9.0, 15.2) else 34), at)
# Trait final ascendant
for i, m in enumerate([74, 76, 78, 81, 86]):
    put(brass(m, 0.5 if i < 4 else 1.6, 0.3), 5.6 + i*0.12)
mix = np.tanh(mix*1.2); mix /= np.max(np.abs(mix)) + 1e-9; mix *= 0.85
fade = int(0.8*SR); mix[-fade:] *= np.linspace(1, 0, fade)
def save(name, sig):
    s = (np.clip(sig, -1, 1)*32767).astype(np.int16)
    st = np.repeat(s[:, None], 2, axis=1)
    with wave.open(name, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(st.tobytes())
save('gilligan_transition.wav', mix[:int(total*SR)])
# « Bonk » de dessin animé : chute de hauteur + petit « boing »
n = int(0.7*SR); t = np.arange(n)/SR
f = 900*np.exp(-t*9) + 120
bonk = np.sin(2*np.pi*np.cumsum(f)/SR)*np.exp(-t*6)
boing = 0.5*np.sin(2*np.pi*np.cumsum(300+80*np.sin(2*np.pi*14*t))/SR)*np.exp(-t*3)*(t > 0.12)
noise = np.random.default_rng(1).standard_normal(n)*np.exp(-t*60)*0.6
sig = bonk*0.8 + boing + noise; sig /= np.max(np.abs(sig)); save('gilligan_bonk.wav', sig*0.9)
# « Plop » du Jell-O qui comble un trou
n = int(0.35*SR); t = np.arange(n)/SR
plop = np.sin(2*np.pi*np.cumsum(220+500*np.exp(-t*25))/SR)*np.exp(-t*10)
save('gilligan_jello.wav', plop*0.8)
print('ok')

# Couinement de raclette (essuie-glace)
n = int(0.9*SR); t = np.arange(n)/SR
sq = np.sin(2*np.pi*np.cumsum(1400+500*np.sin(2*np.pi*3.3*t))/SR)*(0.5+0.5*np.sin(2*np.pi*3.3*t))**3
save('gilligan_squeegee.wav', sq*0.5*env(n,0.02,0.1))
# Étincelles magiques
n = int(1.0*SR); t = np.arange(n)/SR; rng = np.random.default_rng(3); sp = np.zeros(n)
for k in range(18):
    i = int(rng.uniform(0, 0.8)*SR); f = rng.uniform(1800, 4200); m = int(0.12*SR)
    tt = np.arange(m)/SR; sp[i:i+m] += np.sin(2*np.pi*f*tt)*np.exp(-tt*30)
save('gilligan_sparkle.wav', 0.6*sp/np.max(np.abs(sp)))
# Whoosh
n = int(0.8*SR); t = np.arange(n)/SR
nz = rng.standard_normal(n); k = np.ones(25)/25; nz = np.convolve(nz, k, mode='same')
wh = nz*np.sin(np.pi*t/0.8)**2; save('gilligan_whoosh.wav', 0.8*wh/np.max(np.abs(wh)))
# Rafale de percussions : bonk + toms + cymbale crash + petits bonks
n = int(2.2*SR); t = np.arange(n)/SR; perc = np.zeros(n)
def add(sig, at):
    i = int(at*SR); perc[i:i+len(sig)] += sig[:n-i]
m = int(0.6*SR); tt = np.arange(m)/SR
for k, (at, f) in enumerate([(0.0, 160), (0.09, 130), (0.18, 110), (0.27, 95), (0.36, 80)]):
    add(np.sin(2*np.pi*f*tt*(1-0.3*tt))*np.exp(-tt*9)*0.9, at)
m2 = int(1.8*SR); tc = np.arange(m2)/SR
crash = rng.standard_normal(m2); crash = crash - np.convolve(crash, np.ones(4)/4, mode='same')
add(crash*np.exp(-tc*2.2)*0.5, 0.4)
fb = 900*np.exp(-tt*9) + 120
b = np.sin(2*np.pi*np.cumsum(fb)/SR)*np.exp(-tt*7)
add(b*0.8, 0.0); add(b*0.5, 0.7); add(b*0.35, 0.95)
save('gilligan_percussion.wav', 0.9*perc/np.max(np.abs(perc)))
# Pouf de sable
n = int(0.6*SR); t = np.arange(n)/SR
nz = rng.standard_normal(n); nz = np.convolve(nz, np.ones(60)/60, mode='same')
save('gilligan_sand.wav', 0.9*nz*np.exp(-t*7)/np.max(np.abs(nz)))

# Gros pet de dessin animé (grave, bourdonnant, irrégulier)
def fart(dur, f0, f1, wet, seed, rough):
    r = np.random.default_rng(seed); n = int(dur*SR); t = np.arange(n)/SR
    f = f0 + (f1-f0)*t/dur + rough*np.convolve(r.standard_normal(n), np.ones(400)/400, mode='same')*f0
    ph = 2*np.pi*np.cumsum(np.maximum(f, 20))/SR
    sig = np.sign(np.sin(ph))*0.6 + 0.4*np.sin(2*ph)
    am = 0.6 + 0.4*np.abs(np.convolve(r.standard_normal(n), np.ones(900)/900, mode='same'))*6
    sig *= np.clip(am, 0, 1.2)
    if wet:
        bub = np.zeros(n)
        for k in range(int(dur*40)):
            i = int(r.uniform(0, n-800)); m = 600; tt = np.arange(m)/SR
            bub[i:i+m] += np.sin(2*np.pi*r.uniform(500, 1400)*tt)*np.exp(-tt*120)
        sig = sig*0.6 + bub*wet
    sig = np.convolve(sig, np.ones(6)/6, mode='same')
    e = env(n, 0.02, dur*0.35)
    return sig*e
big = fart(1.7, 85, 55, 0.0, 7, 0.35)
save('gilligan_fart_big.wav', 0.95*big/np.max(np.abs(big)))
small = fart(0.55, 330, 420, 0.9, 9, 0.25)
save('gilligan_fart_small.wav', 0.8*small/np.max(np.abs(small)))
