# Architect dimensions of A-2.01 with both ticks in 300-dpi px (same tick logic as tools/plan_reading/dims_chains.py:
# a tick = the shared endpoint of two 45-degree halves).
import pdfplumber, re, json, sys
from fractions import Fraction
from collections import Counter
# Usage: python3 arch_dims.py <plan.pdf> <page index from 0> <out.json>   (LA: A-2.01 = page 7)
PDF,PAGE,OUT=sys.argv[1],int(sys.argv[2]),sys.argv[3]
p=pdfplumber.open(PDF).pages[PAGE]; S=300/72
def val(s):
    m=re.match(r"(\d+)' - (\d+)(?: (\d+/\d+))?\"",s.strip())
    if not m: return None
    return int(m.group(1))*12+int(m.group(2))+(float(Fraction(m.group(3))) if m.group(3) else 0)
segs=[]
for l in p.lines:
    dx=abs(l['x1']-l['x0']); dy=abs(l['bottom']-l['top'])
    if 2<dx<8 and 2<dy<8 and abs(dx-dy)<1.0 and l.get('pts'):
        a,b=l['pts'][0],l['pts'][1]; segs.append(((round(a[0],2),round(a[1],2)),(round(b[0],2),round(b[1],2))))
ends=Counter()
for a,b in segs: ends[a]+=1; ends[b]+=1
ticks=[pt for pt,c in ends.items() if c>=2]
paired=set(ticks)
for a,b in segs:
    if a not in paired and b not in paired: ticks.append(((a[0]+b[0])/2,(a[1]+b[1])/2))
out=[]
for w in p.extract_words(keep_blank_chars=True,x_tolerance=1.5):
    v=val(w['text'])
    if v is None: continue
    cx=(w['x0']+w['x1'])/2; best=None
    for ty in sorted(set(round(t[1],1) for t in ticks if 0<t[1]-w['bottom']<9 or 0<w['top']-t[1]<9)):
        row=sorted(t[0] for t in ticks if abs(t[1]-ty)<0.6)
        L=[x for x in row if x<cx]; R=[x for x in row if x>cx]
        for l in L[-3:]:
            for r in R[:3]:
                err=abs((r-l)/18*12-v)
                if best is None or err<best[0]: best=(err,l,r,ty)
    if best and best[0]<1.0:
        out.append(dict(o='H',text=w['text'],inch=v,t1=[best[1]*S,best[3]*S],t2=[best[2]*S,best[3]*S]))
    else: out.append(dict(o='H?',text=w['text'],inch=v,at=[cx*S,w['top']*S]))
rot=[c for c in p.chars if not c.get('upright',True)]
cols={}
for c in rot: cols.setdefault(round(c['x0'],0),[]).append(c)
for x0,cs in cols.items():
    cs=sorted(cs,key=lambda c:-c['top'])
    runs=[];cur=[cs[0]]
    for a,b in zip(cs,cs[1:]):
        if a['top']-b['top']>8: runs.append(cur);cur=[b]
        else: cur.append(b)
    runs.append(cur)
    for r in runs:
        t=re.sub(r"\s+"," ",''.join(c['text'] for c in r))
        tt=re.sub(r"(\d+)'\s*-\s*(\d+)",r"\1' - \2",t); v=val(tt)
        if v is None: continue
        cy=(min(c['top'] for c in r)+max(c['bottom'] for c in r))/2; xr=max(c['x1'] for c in r); xl=min(c['x0'] for c in r)
        best=None
        for tx in sorted(set(round(t_[0],1) for t_ in ticks if 0<t_[0]-xr<9 or 0<xl-t_[0]<9)):
            colt=sorted(t_[1] for t_ in ticks if abs(t_[0]-tx)<0.6)
            U=[y for y in colt if y<cy]; D=[y for y in colt if y>cy]
            for u in U[-3:]:
                for d in D[:3]:
                    err=abs((d-u)/18*12-v)
                    if best is None or err<best[0]: best=(err,u,d,tx)
        if best and best[0]<1.0: out.append(dict(o='V',text=tt,inch=v,t1=[best[3]*S,best[1]*S],t2=[best[3]*S,best[2]*S]))
        else: out.append(dict(o='V?',text=tt,inch=v,at=[x0*S,cy*S]))
json.dump(out,open(OUT,'w'),indent=1)
print(len(out), Counter(d['o'] for d in out))
