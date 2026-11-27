# Architect dimension (A-2.01) vs the same distance in the model (v0.15).
import json, pdfplumber, math
# Usage: python3 compare.py <plan.pdf> <page index> <model_faces.json from probe> <arch_dims.json> <out.json>
# Model frame, px origin and A-5.00 layer offsets below are LA values: set them per project.
import sys
PDF,PAGE=sys.argv[1],int(sys.argv[2])
p=pdfplumber.open(PDF).pages[PAGE]; S=300/72
X0,Y0,K=3912.3,2469.0,4.064      # px of model X=0 / Y=0 (finish faces), mm per px
mx=lambda px:(px-X0)*K; my=lambda py:-(py-Y0)*K
M=json.load(open(sys.argv[3]))
D=json.load(open(sys.argv[4]))
# vertical / horizontal segments of the drawing with their pen width
segs=[]
for c in p.lines+p.curves+p.rects:
    pts=[(x*S,y*S) for x,y in c['pts']]
    if c['object_type']=='rect':
        x0,y0,x1,y1=c['x0']*S,c['top']*S,c['x1']*S,c['bottom']*S
        pts=[(x0,y0),(x1,y0),(x1,y1),(x0,y1),(x0,y0)]
    lw=c.get('linewidth',0)*S
    for (ax,ay),(bx,by) in zip(pts,pts[1:]):
        if abs(ax-bx)<0.15 and abs(ay-by)>2: segs.append(('v',ax,min(ay,by),max(ay,by),lw,c['object_type']))
        elif abs(ay-by)<0.15 and abs(ax-bx)>2: segs.append(('h',ay,min(ax,bx),max(ax,bx),lw,c['object_type']))
NOM=[12.7,15.9,22.2,28.6,34.9]
def feature(tick,o):
    # o: 'H' dim measures along X -> extension line vertical at x=tick.x ; 'V' along Y -> horizontal at y=tick.y
    kind='v' if o=='H' else 'h'
    c=tick[0] if o=='H' else tick[1]; t=tick[1] if o=='H' else tick[0]
    on=[s for s in segs if s[0]==kind and abs(s[1]-c)<0.7]
    ext=[s for s in on if s[2]-1<=t<=s[3]+1 and s[4]<1.5]
    if not ext: return None
    e=max(ext,key=lambda s:s[3]-s[2])
    far=e[3] if abs(e[3]-t)>abs(e[2]-t) else e[2]
    near=[s for s in on if s is not e and (s[2]-40<=far<=s[3]+40) and s[4]>=1.5 or (s is not e and s[5]=='rect' and s[2]-40<=far<=s[3]+40)]
    if not near: return dict(cls='CL?',c=c,far=far)
    heavy=[s for s in near if s[4]>=5]
    if heavy: return dict(cls='finish',c=c,far=far)
    # layer line: distance to the nearest heavy line of the same wall (parallel, overlapping the far end)
    best=None
    for L in near:
        hv=[s for s in segs if s[0]==kind and s[4]>=5 and min(s[3],L[3])-max(s[2],L[2])>8 and 0.5<abs(s[1]-c)<45]
        for h in hv:
            d=(c-h[1])*K; nom=min(NOM,key=lambda n:abs(abs(d)-n)); err=abs(abs(d)-nom)
            if best is None or (err,abs(d))<(best[0],abs(best[1])): best=(err,d,nom,h)
    if best is None: return dict(cls='layer?',c=c,far=far)
    err,d,nom,h=best
    if err>=4: return dict(cls='layer?',c=c,far=far,raw=d)
    return dict(cls='stud',c=c,far=far,heavy=h[1],off=math.copysign(nom,d),raw=d)
faces={'x':[f for f in M['faces'] if f['ax']=='x'],'y':[f for f in M['faces'] if f['ax']=='y']}
def model_plane(axis,coord,other):
    # axis 'x': plane x=const covering y=other ; returns nearest plane coord within 20 mm
    best=None
    for f in faces[axis]:
        pc=f[axis][0]; rng=f['y'] if axis=='x' else f['x']
        if rng[0]-400<=other<=rng[1]+400:
            d=abs(pc-coord)
            if d<20 and (best is None or d<best[0]): best=(d,pc)
    return best[1] if best else None
def model_cl(axis,coord):
    best=None
    for o in M['openings']:
        r=o[axis]; 
        if r[1]-r[0]<400: continue
        cc=(r[0]+r[1])/2; d=abs(cc-coord)
        if d<30 and (best is None or d<best[0]): best=(d,cc,o['name'])
    return best
rows=[]
for i,d in enumerate(D):
    if d['o'] not in ('H','V'): rows.append(dict(i=i,text=d['text'],status='не прочитан (засечки не найдены)')); continue
    arch=d['inch']*25.4
    axis='x' if d['o']=='H' else 'y'
    res=[]; why=[]
    for t in (d['t1'],d['t2']):
        f=feature(t,d['o'])
        conv=mx if axis=='x' else my
        if f is None: res.append(None); why.append('нет выносной'); continue
        other=my(f['far']) if axis=='x' else mx(f['far'])
        if f['cls']=='finish':
            v=model_plane(axis,conv(f['c']),other); res.append(v); why.append('чистое' if v is not None else 'чистое: нет в модели')
        elif f['cls']=='stud':
            v=model_plane(axis,conv(f['heavy']),other)
            off=f['off'] if axis=='x' else -f['off']
            res.append(None if v is None else v+off); why.append(f"стойка {abs(f['off']):.1f}" if v is not None else 'стойка: нет в модели')
        else:
            cl=model_cl(axis,conv(f['c']))
            res.append(cl[1] if cl else None); why.append('ось проёма' if cl else f"{f['cls']}: нет в модели")
    def ins(t):
        f=feature(t,d['o'])
        if f is None: return False
        X=mx(f['c']) if axis=='x' else mx(f['far']); Y=my(f['far']) if axis=='x' else my(f['c'])
        return -400<X<10500 and -11500<Y<400 and not (X>6500 and Y<-3500)
    inside=ins(d['t1']) and ins(d['t2'])
    if None in res:
        rows.append(dict(i=i,text=d['text'],arch=arch,o=d['o'],status='вне модели' if not inside else 'нет в модели',why=why,
                         at=[round(mx(d['t1'][0])),round(my(d['t1'][1]))]))
        continue
    mv=abs(res[1]-res[0]); delta=mv-arch
    rows.append(dict(i=i,text=d['text'],arch=round(arch,1),model=round(mv,1),delta=round(delta,1),o=d['o'],why=why,
                     a=[round(r,1) for r in res],status='OK' if abs(delta)<=3 else 'РАСХОЖДЕНИЕ',
                     at=[round(mx(d['t1'][0])),round(my(d['t1'][1]))]))
json.dump(rows,open(sys.argv[5],'w'),indent=1,ensure_ascii=False)
from collections import Counter
print(Counter(r['status'] for r in rows))
for r in rows:
    if r['status'] in ('OK','РАСХОЖДЕНИЕ'): print(r['status'],r['o'],r['text'],r['arch'],r['model'],r['delta'],r['why'],r['a'])
print('---')
for r in rows:
    if r['status']=='нет в модели': print(r['text'],r['o'],r['why'],r['at'])
