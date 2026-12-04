"""Renders docs/brand/splash_motion.mp4 frames: the same 1.7 s motion as apps/mobile splash_screen.dart.

  mkdir frames && cd frames && python3 ../tools/brand/render_splash_video.py
  ffmpeg -framerate 30 -i f%04d.png -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p splash_motion.mp4
"""
import math, cairosvg, sys
W,H=1080,1920; FPS=30; DUR=1.7; HOLD=0.9
def clamp(x): return max(0.0,min(1.0,x))
def interval(t,a,b): return clamp((t-a)/(b-a))
def ease_out_cubic(x): return 1-(1-x)**3
def ease_in_out_cubic(x): return 4*x*x*x if x<0.5 else 1-((-2*x+2)**3)/2
def ease_out(x): return 1-(1-x)*(1-x)
STEM=256.0; BOWL=80+math.pi*76+80; LEG=math.hypot(100,94)
def frame(p):
    halo=ease_out_cubic(interval(p,0,0.45)); draw=ease_in_out_cubic(interval(p,0.08,0.72))
    word=ease_out_cubic(interval(p,0.55,0.85)); foot=ease_out(interval(p,0.72,1))
    s1=interval(draw,0,0.35); s2=interval(draw,0.25,0.72); s3=interval(draw,0.68,1)
    mark=324*1.25/512  # markSize ~ 0.30*1080 capped at 180 logical -> at 3x density ~ 540px; keep proportional
    base=323; ms=base*1.25; sc=ms/512; cx,cy=W/2,H/2-60
    halo_r=base*2.2/2*(0.6+0.4*halo)
    def dash(L,f):
        if f<=0: return 'stroke-opacity="0"'
        return f'stroke-dasharray="{L*f:.2f} {L+10:.2f}"'
    svg=f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs><radialGradient id="g" cx="50%" cy="50%" r="90%"><stop offset="0" stop-color="#1B2B5E"/><stop offset="1" stop-color="#0F1B3D"/></radialGradient></defs>
<rect width="{W}" height="{H}" fill="url(#g)"/>
<circle cx="{cx}" cy="{cy}" r="{halo_r:.1f}" fill="#FFFFFF" fill-opacity="{0.07*halo:.3f}"/>
<g transform="translate({cx-ms/2:.1f} {cy-ms/2:.1f}) scale({sc:.4f})" fill="none" stroke-width="56" stroke-linecap="round" stroke-linejoin="round">
<path d="M171 128V384" stroke="#FFFFFF" {dash(STEM,s1)}/>
<path d="M171 128H251A76 76 0 0 1 251 280H171" stroke="#FFFFFF" {dash(BOWL,s2)}/>
<path d="M241 290L341 384" stroke="#FF3D8B" {dash(LEG,s3)}/>
</g>
<text x="{W/2}" y="{cy+base*1.1+110+63*(1-word):.1f}" text-anchor="middle" font-family="DejaVu Sans" font-weight="bold" font-size="132" fill="#FFFFFF" fill-opacity="{word:.3f}">Rental</text>
<text x="{W/2}" y="{H-190}" text-anchor="middle" font-family="DejaVu Sans" font-size="42" letter-spacing="4" fill="#AEB8DA" fill-opacity="{foot:.3f}">from</text>
<text x="{W/2}" y="{H-120}" text-anchor="middle" font-family="DejaVu Sans" font-weight="bold" font-size="72" fill="#FFFFFF" fill-opacity="{foot:.3f}">Sapati</text>
</svg>'''
    return svg
n=int((DUR+HOLD)*FPS)
for i in range(n):
    t=i/FPS; p=min(1.0,t/DUR)
    cairosvg.svg2png(bytestring=frame(p).encode(), write_to=f'f{i:04d}.png')
print(n,'frames')
