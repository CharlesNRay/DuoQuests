"""Pass icons (512x512): python3 make_passes.py  -> VIP.png, CharacterSlots.png, CharacterSlots2.png"""
import math, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
S = 4; N = 512 * S
FONT = "/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf"
INK = (16, 14, 32); GOLD = (255, 200, 60); GOLD2 = (245, 160, 20)

def bg(top, bot):
    im = Image.new("RGB", (N, N)); d = ImageDraw.Draw(im)
    for y in range(N):
        t = y / N; d.line([(0, y), (N, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    glow = Image.new("RGB", (N, N), (0, 0, 0)); g = ImageDraw.Draw(glow)
    g.ellipse([N*.15, N*.1, N*.85, N*.8], fill=(70, 50, 130)); glow = glow.filter(ImageFilter.GaussianBlur(N*.12))
    im = Image.blend(im, Image.composite(glow, im, glow.convert("L")), .6)
    d = ImageDraw.Draw(im)
    for cx, cy, r in [(.12,.14,.035),(.88,.2,.05),(.1,.62,.03),(.9,.58,.03),(.8,.9,.035)]:
        sparkle(d, cx*N, cy*N, r*N)
    return im

def sparkle(d, x, y, r, col=(255, 240, 200)):
    d.polygon([(x, y-r), (x+r*.25, y-r*.25), (x+r, y), (x+r*.25, y+r*.25), (x, y+r), (x-r*.25, y+r*.25), (x-r, y), (x-r*.25, y-r*.25)], fill=col)

def stroke_poly(d, pts, fill, w=int(N*.012)):
    d.polygon(pts, fill=INK); 
    # outline by drawing line loop
    d.line(pts + [pts[0]], fill=INK, width=w*2, joint="curve"); d.polygon(pts, fill=fill); d.line(pts + [pts[0]], fill=INK, width=w, joint="curve")

def text(d, s, cx, cy, size, fill=GOLD, out=int(N*.02)):
    f = ImageFont.truetype(FONT, int(size*N))
    for dx in range(-out, out+1, max(1, out//3)):
        for dy in range(-out, out+1, max(1, out//3)):
            if dx*dx+dy*dy <= out*out: d.text((cx+dx, cy+dy), s, font=f, fill=INK, anchor="mm")
    d.text((cx, cy), s, font=f, fill=fill, anchor="mm")

def crown(d, cx, cy, w):
    h = w*.75; x0, x1 = cx-w/2, cx+w/2; yb = cy+h/2; yt = cy-h/2
    pts = [(x0, yb), (x0-w*.04, yt+h*.1), (x0+w*.2, yt+h*.45), (cx-w*.22, yt), (cx, yt+h*.4), (cx+w*.22, yt), (x1-w*.2, yt+h*.45), (x1+w*.04, yt+h*.1), (x1, yb)]
    stroke_poly(d, pts, GOLD)
    d.rectangle([x0, yb-h*.18, x1, yb], fill=GOLD2); d.line([(x0, yb-h*.18), (x1, yb-h*.18)], fill=INK, width=int(N*.01))
    for px, col in [(cx, (230, 60, 70)), (cx-w*.27, (80, 160, 255)), (cx+w*.27, (90, 210, 120))]:
        r = w*.055; d.ellipse([px-r, yb-h*.09-r, px+r, yb-h*.09+r], fill=col, outline=INK, width=int(N*.007))
    for px, py in [(cx-w*.22, yt), (cx, yt+h*.4), (cx+w*.22, yt)]:
        r = w*.04; d.ellipse([px-r, py-r, px+r, py+r], fill=(255, 245, 200), outline=INK, width=int(N*.007))

def hero(d, cx, cy, s, body, hair):
    # simple block hero bust: head, hair, torso
    d.rounded_rectangle([cx-s*.55, cy+s*.15, cx+s*.55, cy+s*.95], radius=s*.18, fill=body, outline=INK, width=int(N*.01))
    d.rounded_rectangle([cx-s*.38, cy-s*.62, cx+s*.38, cy+s*.2], radius=s*.14, fill=(255, 214, 170), outline=INK, width=int(N*.01))
    d.rounded_rectangle([cx-s*.42, cy-s*.72, cx+s*.42, cy-s*.28], radius=s*.14, fill=hair, outline=INK, width=int(N*.01))
    for ex in (-.16, .16):
        d.ellipse([cx+s*ex-s*.05, cy-s*.2, cx+s*ex+s*.05, cy-s*.08], fill=INK)

def badge(d, cx, cy, r, s):
    d.ellipse([cx-r, cy-r, cx+r, cy+r], fill=(60, 200, 110), outline=INK, width=int(N*.014))
    text(d, s, cx, cy, r*2.1/N*0.62, fill=(255, 255, 255), out=int(N*.01))

def vip():
    im = bg((88, 50, 160), (28, 20, 60)); d = ImageDraw.Draw(im)
    crown(d, N*.5, N*.4, N*.6)
    text(d, "VIP", N*.5, N*.76, .23)
    sparkle(d, N*.3, N*.2, N*.05); sparkle(d, N*.72, N*.24, N*.04)
    return im

def slots(count, plus, label, c1, c2):
    im = bg(c1, c2); d = ImageDraw.Draw(im)
    cols = [((220, 90, 70), (110, 60, 30)), ((90, 150, 240), (240, 220, 120)), ((90, 190, 110), (70, 40, 30)), ((240, 200, 90), (150, 70, 160))]
    # card row
    n = count; cw = N*.27 if n == 2 else N*.22; gap = N*.03; total = n*cw + (n-1)*gap; x = (N-total)/2
    for i in range(n):
        d.rounded_rectangle([x, N*.14, x+cw, N*.6], radius=N*.035, fill=(30, 34, 70), outline=GOLD, width=int(N*.012))
        hero(d, x+cw/2, N*.33, cw*.5, *cols[(i + (2 if n == 3 else 0)) % 4])
        x += cw + gap
    badge(d, N*.5, N*.62, N*.13, plus)
    text(d, label, N*.5, N*.84, .17)
    return im

def save(im, name):
    im.resize((512, 512), Image.LANCZOS).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), name))

save(vip(), "VIP.png")
save(slots(2, "+2", "SLOTS", (50, 90, 170), (22, 24, 60)), "CharacterSlots.png")
save(slots(3, "+2", "SLOTS II", (120, 60, 160), (36, 20, 60)), "CharacterSlots2.png")
