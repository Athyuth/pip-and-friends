import numpy as np, wave
sr=44100
t=np.arange(int(sr*1.08))/sr
rng=np.random.default_rng(91)
def ease(u):
 u=np.clip(u,0,1)
 return u*u*(3-2*u)
def puff(lo,hi):
 f=np.fft.rfftfreq(len(t),1/sr)
 a=np.fft.irfft(np.fft.rfft(rng.normal(size=len(t)))*ease(f/lo-0.5)*(1-ease(f/hi-0.5)),len(t))
 return a/a.std()
def chirp(pitch,centres):
 phase=np.cumsum(pitch*(1+0.003*puff(3,35)))*2*np.pi/sr
 y=np.zeros_like(t)
 for k in range(1,18):
  gain=0.08/k
  for freq,width,amp in centres:gain+=amp*np.exp(-0.5*((pitch*k-freq)/width)**2)
  y+=gain*np.sin(k*phase+0.18*k)
 return y
a=ease((t-.015)/.12)*(1-ease((t-.25)/.075))
ah=chirp(305+180*ease(t/.24)-40*ease((t-.24)/.07),[(460,190,.51),(940,150,.37),(1510,210,.19),(3100,350,.04)])
y=a*(.34*ah+.043*puff(850,5000))
u=t-.42
y+=ease((u+.011)/.014)*np.exp(-np.maximum(0,u)*14)*(.26*puff(2000,8500)+.135*puff(400,2600))
y+=ease(u/.05)*(1-ease((u-.115)/.19))*.056*puff(1700,5800)
oo=chirp(428+248*ease((u-.033)/.08)-373*ease((u-.107)/.37)+30*ease((u-.46)/.12),[(480,155,.61),(970,215,.21),(2420,370,.042)])
y+=ease((u-.055)/.054)*(1-ease((u-.19)/.36))*(.62*oo+.032*puff(290,2400))
y=np.tanh(y*1.6)
with wave.open('Achoo.wav','wb') as w:
 w.setparams((1,2,sr,0,'NONE','none'))
 w.writeframes((y*21000).astype('<i2').tobytes())
