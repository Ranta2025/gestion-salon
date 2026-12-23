"""Brand mark of Gestión Salón, centred on 0,0 and about 800 units tall."""
BLADE='M -44 70 C -50 0 -50 -40 -48 -80 C -44 -230 -24 -350 14 -446 C 38 -350 46 -200 42 -60 L 40 70 Z'
def half(sign, white, angle=22):
    return (f'<g transform="scale({sign},1) rotate({angle})">'
      f'<path d="{BLADE}" fill="{white}"/>'
      f'<path d="M -44 40 C -46 110 -60 130 -84 166 L 26 190 C 36 150 42 110 40 40 Z" fill="{white}"/>'
      f'<path fill-rule="evenodd" fill="{white}" d="M -34 142 C 34 142 76 200 76 268 C 76 336 32 392 -34 392 C -100 392 -146 336 -146 268 C -146 200 -102 142 -34 142 Z'
      f' M -34 196 C -70 196 -92 228 -92 268 C -92 308 -70 338 -34 338 C 2 338 22 308 22 268 C 22 228 2 196 -34 196 Z"/></g>')
def mark(uid, white='#FFFFFF', gold='#E8B650', angle=22):
    box='x="-600" y="-600" width="1200" height="1200"'
    cut=(f'<g transform="rotate({angle})"><path d="{BLADE}" fill="black" stroke="black" stroke-width="36" stroke-linejoin="round"/>'
         f'<path d="M -44 40 C -46 110 -60 130 -84 166 L 26 190 C 36 150 42 110 40 40 Z" fill="black" stroke="black" stroke-width="36"/></g>')
    hole='<circle r="50" cy="4" fill="black"/>'
    return (f'<mask id="u{uid}" maskUnits="userSpaceOnUse" {box}><rect {box} fill="white"/>{cut}</mask>'
      f'<mask id="t{uid}" maskUnits="userSpaceOnUse" {box}><rect {box} fill="white"/>{hole}</mask>'
      f'<g mask="url(#u{uid})">{half(-1,white,angle)}</g><g mask="url(#t{uid})">{half(1,white,angle)}</g>'
      f'<circle r="32" cy="4" fill="{gold}"/>')
def gradient(uid):
    return (f'<defs><linearGradient id="g{uid}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2C7682"/>'
            f'<stop offset="1" stop-color="#174850"/></linearGradient></defs><rect width="1024" height="1024" fill="url(#g{uid})"/>')
def place(uid, scale, white='#FFFFFF', gold='#E8B650'):
    return f'<g transform="translate(512,512) scale({scale})">{mark(uid,white,gold)}</g>'
