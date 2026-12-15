"""Synthesize rain and distant thunder for Living Earth. No recordings."""
from pathlib import Path
import numpy as np
from scipy.signal import butter, sosfilt
from scipy.io.wavfile import write

rng = np.random.default_rng(761)
out = Path(__file__).resolve().parents[1] / 'audio'
rate = 24000


def noise(t, low, high):
    filt = butter(3,[low,high],fs=rate,btype="bandpass",output="sos")
    a = sosfilt(filt,rng.normal(size=len(t)))
    return a/a.std()


def save(name, data):
    write(out/(name+'.wav'),rate,np.int16(data*(24500/abs(data).max())))


t = np.arange(rate*11)/rate
rain = (.44*noise(t,190,2400)+.32*noise(t,2100,9800))*(.87+.08*np.sin(t*2.4))
p = np.arange(1300)/rate
for i in rng.integers(0,len(t)-len(p),size=3400):
    rain[i:i+len(p)] += rng.uniform(.18,1.1)*np.sin(6.283*p*(rng.uniform(880,4200)+4300*p))*np.exp(-175*p)
fade = np.linspace(0,1,rate)
rain[-rate:] = rain[-rate:]*(1-fade)+rain[:rate]*fade
save('shower',rain[rate:])
t = np.arange(rate*6)/rate
roll = noise(t,34,122)+.29*noise(t,110,430)
env = sum(g*np.maximum(0,t-d)*np.exp(-k*np.maximum(0,t-d)) for d,g,k in
          [(0,23,8),(.48,6,3),(1.27,3,2.4),(2.07,1.4,2)])
save('thunder',roll*env*np.minimum(1,(6-t)*2))
