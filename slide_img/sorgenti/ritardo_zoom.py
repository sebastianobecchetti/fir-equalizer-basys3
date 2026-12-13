# Figura del ritardo del banco (slide "All bands active: the delay of the bank").
# Ingresso: Hiromi 25-35 s ricampionato a 48 kHz con N_TAPS zeri in testa, come test_fpga.m.
# Uscita: sweep/1111111.wav. Uso: python3 slide_img/sorgenti/ritardo_zoom.py (dalla cartella del progetto)
import numpy as np, matplotlib, scipy.io as sio
from math import gcd
from scipy.io import wavfile
from scipy.signal import resample_poly
matplotlib.use('Agg'); import matplotlib.pyplot as plt
FS=48000
fs,x=wavfile.read('Hiromi, Anthony Jackson, Simon Phillips - Dreamer.wav')
x=x.astype(float).mean(1)/32768; g=gcd(FS,fs); x=resample_poly(x,FS//g,fs//g)[25*FS:35*FS]
N=int(sio.loadmat('coe_files/filter_bank_ref.mat')['N_TAPS'].squeeze()); D=(N-1)//2
x=np.concatenate([np.zeros(N),np.round(x*32767)/32768])
_,y=wavfile.read('sweep/1111111.wav'); y=y.astype(float); y=y/32768 if np.abs(y).max()>2 else y
L=min(len(x),len(y)); x=x[:L]; y=y[:L]
w=256; e=np.convolve(x**2,np.ones(w)/w,mode='same'); jump=e[w:]-e[:-w]
cand=int(np.argmax(jump[:len(jump)-4000]))+w//2
A=cand-500; B=cand+1900; t=np.arange(A,B)/FS*1000
TEAL='#1C7293'; GREY='#5A6B7B'; INK='#1D1D1F'; GUIDE='#C9D1D9'
plt.rcParams.update({'font.size':11,'text.color':INK,'axes.edgecolor':'#B8C0C8',
                     'xtick.color':GREY,'ytick.color':GREY,'axes.labelcolor':INK})
fig,(a1,a2)=plt.subplots(2,1,figsize=(11.2,4.6),dpi=200,sharex=True,sharey=True,gridspec_kw=dict(hspace=0.33))
m=max(np.abs(x[A:B]).max(),np.abs(y[A:B]).max())*1.15
for ax,sig,c,lab in ((a1,x,GREY,'input   $x[n]$'),(a2,y,TEAL,'output   $y[n]$')):
    ax.plot(t,sig[A:B],color=c,lw=0.9); ax.set_ylim(-m,m); ax.grid(axis='y',color='#EDF1F4',lw=0.8)
    for sp in ('top','right'): ax.spines[sp].set_visible(False)
    ax.set_ylabel('amplitude',fontsize=10); ax.set_title(lab,loc='left',fontsize=12,fontweight='bold',color=c,pad=5)
t0=cand/FS*1000; t1=(cand+D)/FS*1000
a1.axvline(t0,color=INK,lw=1.0,ls=(0,(4,3))); a2.axvline(t1,color=INK,lw=1.0,ls=(0,(4,3))); a2.axvline(t0,color=GUIDE,lw=1.0,ls=(0,(4,3)))
a2.annotate('',xy=(t1,-0.72*m),xytext=(t0,-0.72*m),arrowprops=dict(arrowstyle='<->',color=INK,lw=1.2))
a2.text((t0+t1)/2,-0.62*m,f'M = {D} samples = {1000*D/FS:.1f} ms',ha='center',fontsize=11,color=INK,fontweight='bold')
a2.set_xlabel('time [ms]',fontsize=10); a1.set_xlim(t[0],t[-1])
fig.savefig('slide_img/ritardo_zoom.png',dpi=200,facecolor='white',bbox_inches='tight',pad_inches=0.18)
print('attacco a', round(cand/FS,3),'s; D =',D)
