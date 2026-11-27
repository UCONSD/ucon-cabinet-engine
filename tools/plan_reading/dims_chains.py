import pdfplumber, re, sys
from fractions import Fraction
pdf=pdfplumber.open('/mnt/user-data/uploads/sample-house/01_Los_Angeles_SFD_Sample_Plan.pdf')
pg=int(sys.argv[1]); p=pdf.pages[pg]
K=16.9333; OX=3915/300*72; OY=2469/300*72   # pt of model origin (v0.2 frame)
X=lambda x:(x-OX)*K; Y=lambda y:-(y-OY)*K
def val(s):
    m=re.match(r"(\d+)' - (\d+)(?: (\d+/\d+))?\"",s.strip())
    if not m: return None
    v=int(m.group(1))*12+int(m.group(2))+(float(Fraction(m.group(3))) if m.group(3) else 0)
    return v
# A TICK IS DRAWN AS TWO 45-DEGREE HALVES that meet on the dimension line (found 2026-11-26: taking the centre
# of each half put the tick 2.25 pt = 38 mm off along the diagonal). The true tick = the shared endpoint.
segs=[]
for l in p.lines:
    dx=abs(l['x1']-l['x0']); dy=abs(l['bottom']-l['top'])
    if 2<dx<8 and 2<dy<8 and abs(dx-dy)<1.0:
        a=(l['x0'],l['top'] if (l['x1']-l['x0'])*(l['bottom']-l['top'])>=0 else l['bottom'])
        pts=l.get('pts')
        segs.append(((round(pts[0][0],2),round(pts[0][1],2)),(round(pts[1][0],2),round(pts[1][1],2))) if pts else None)
segs=[s for s in segs if s]
from collections import Counter
ends=Counter(); 
for a,b in segs: ends[a]+=1; ends[b]+=1
ticks=[pt for pt,c in ends.items() if c>=2]
# halves never paired (single full-length slash): use the centre
paired=set(ticks)
for a,b in segs:
    if a not in paired and b not in paired: ticks.append(((a[0]+b[0])/2,(a[1]+b[1])/2))
# pdfplumber 'pts' are in PDF space (y up); convert to top-based like the words
H=p.height
ticks=[(x, y) for x,y in ticks]
out=[]
# horizontal
for w in p.extract_words(keep_blank_chars=True,x_tolerance=1.5):
    v=val(w['text']); 
    if v is None: continue
    cx=(w['x0']+w['x1'])/2; best=None
    for ty in sorted(set(round(t[1],1) for t in ticks if 0<t[1]-w['bottom']<9)):
        row=sorted(t[0] for t in ticks if abs(t[1]-ty)<0.6)
        L=[x for x in row if x<cx]; R=[x for x in row if x>cx]
        for l in L[-3:]:
            for r in R[:3]:
                err=abs((r-l)/18*12 - v)
                if best is None or err<best[0]: best=(err,l,r,ty)
    if best and best[0]<1.0:
        out.append(('H',w['text'],round(X(best[1])),round(X(best[2])),round(Y(best[3])),round(best[0],2)))
    else: out.append(('H?',w['text'],round(X(cx)),None,round(Y(w['top'])),None))
# vertical: rotated chars grouped by x
rot=[c for c in p.chars if not c.get('upright',True)]
cols={}
for c in rot: cols.setdefault(round(c['x0'],0),[]).append(c)
for x0,cs in cols.items():
    cs=sorted(cs,key=lambda c:-c['top'])  # bottom-to-top reading
    # split into runs by gaps
    runs=[];cur=[cs[0]]
    for a,b in zip(cs,cs[1:]):
        if a['top']-b['top']>8: runs.append(cur);cur=[b]
        else: cur.append(b)
    runs.append(cur)
    for r in runs:
        t=''.join(c['text'] for c in r)
        t=re.sub(r"\s+"," ",t)
        v=val(t.replace("'-","' -").replace("-"," - ").replace("  "," ").replace("' - ","' - ")) if t else None
        if v is None:
            tt=re.sub(r"(\d+)'\s*-\s*(\d+)",r"\1' - \2",t); v=val(tt)
        if v is None: continue
        cy=(min(c['top'] for c in r)+max(c['bottom'] for c in r))/2; xr=max(c['x1'] for c in r)
        best=None
        for tx in sorted(set(round(t_[0],1) for t_ in ticks if 0<t_[0]-xr<9)):
            colt=sorted(t_[1] for t_ in ticks if abs(t_[0]-tx)<0.6)
            U=[y for y in colt if y<cy]; D=[y for y in colt if y>cy]
            for u in U[-3:]:
                for d in D[:3]:
                    err=abs((d-u)/18*12-v)
                    if best is None or err<best[0]: best=(err,u,d,tx)
        if best and best[0]<1.0: out.append(('V',t,round(Y(best[1])),round(Y(best[2])),round(X(best[3])),round(best[0],2)))
        else: out.append(('V?',t,round(Y(cy)),None,round(X(x0)),None))
for o in out: print(o)
