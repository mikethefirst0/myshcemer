import json,re,os,sys,shutil
H=os.path.dirname(os.path.abspath(__file__)); os.chdir(H)
from figs import F
A='/tmp/r/flow-exercise-dataset/assets'
def rows(fn):
    out=[]
    for l in open(fn,encoding='utf8'):
        l=l.rstrip('\n')
        if not l.strip() or l.startswith('#'): continue
        if l[0] in '>!?':
            k={'>':'steps','!':'errors','?':'note'}[l[0]]; b=l[1:].strip()
            out[-1][1][k]=b if k=='note' else [x.strip() for x in b.split(' / ')]
        else: out.append((l.split('|'),{}))
    return out
err=[]
sp=lambda s:[x for x in s.split(',') if x]
keep=json.load(open('library_keep.json')); keep={k:v for k,v in keep.items()}
mus=[dict(id=r[0],name=r[1],lat=r[2],region=r[3],zones=sp(r[4]),fn=r[5],weak=r[6]) for r,_ in rows('muscles.txt')]
M={m['id'] for m in mus}
refs=[]
for l in open('refs.txt',encoding='utf8'):
    if l.strip() and l[0]!='#':
        k,g,t,y,u,n=l.rstrip('\n').split('|'); refs.append(dict(id=k,group=g,title=t,year=y,url=u,note=n))
R={r['id'] for r in refs}
def anim(a,w):
    k,i=a.split(':')
    if k=='f' and i not in F or k=='s' and i not in keep: err.append(f'anim {a} in {w}')
    return a
tests=[]
for r,x in rows('tests.txt'):
    t=dict(id=r[0],name=r[1],muscles=sp(r[2]),metric=r[3],sides=int(r[4]),conf=r[6],anim=anim(r[7],r[0]),src=r[8],min=float(r[9]),quick=r[10]=='1',**x)
    th=r[5]
    if th in('age','chair'): t['norm']=th
    elif th: m,f=th.split('/'); t['m']=[float(v) for v in m.split(',')]; t['f']=[float(v) for v in f.split(',')]
    for m in t['muscles']:
        if m not in M: err.append(f'muscle {m} in {r[0]}')
    if t['src'] not in R: err.append(f'src {t["src"]}')
    tests.append(t)
T={t['id'] for t in tests}
ex=[]
for fn in('ex1.txt','ex2.txt','ex3.txt'):
    for r,x in rows(fn):
        if len(r)!=14: err.append(f'cols {len(r)} {r[0]}'); continue
        m=re.fullmatch(r'(\d)x(\d+)(?:-(\d+))?(s?)(?:@(\d+)s)?(/2)?',r[8])
        if not m: err.append(f'dose {r[8]} {r[0]}'); continue
        s,lo,hi,sec,hold,two=m.groups()
        d=dict(sets=int(s),lo=int(lo),hi=int(hi or lo),sec=bool(sec),hold=int(hold or 0),two=bool(two))
        e=dict(id=r[0],name=r[1],p=sp(r[2]),s=sp(r[3]),ctx=sp(r[4]),eq=r[5],lvl=int(r[6]),type=r[7],dose=d,met=float(r[9]),anim=anim(r[10],r[0]),caut=sp(r[11]),easier=r[12],harder=r[13],**x)
        for q in e['p']+e['s']:
            if q not in M: err.append(f'muscle {q} in {r[0]}')
        if 'steps' not in e or 'errors' not in e: err.append('text '+r[0])
        ex.append(e)
ids=[e['id'] for e in ex]; E=set(ids)
if len(ids)!=len(E): err.append('dups '+str([i for i in E if ids.count(i)>1]))
for e in ex:
    for k in('easier','harder'):
        v=e[k]
        if v and v not in E:
            if v in keep: e[k]=''; print('drop link',e['id'],k,v)
            else: err.append(f'{k} {v} in {e["id"]}')
arts=[];a=None
for l in open('articles.txt',encoding='utf8'):
    l=l.rstrip('\n')
    if not l: continue
    if l.startswith('# '):
        i,k,t,s=l[2:].split('|'); a=dict(id=i,kind=k,title=t,sub=s,b=[],refs=[],focus=[]); arts.append(a); continue
    if l.startswith('## '): a['b'].append(['h',l[3:]])
    elif l.startswith('- '): a['b'].append(['li',l[2:]])
    elif l.startswith('! '): a['b'].append(['w']+[x.strip() for x in l[2:].split(' / ')])
    elif l[:3] in('t: ','x: ','r: ','f: '):
        v=re.split(r'[ ,]+',l[3:].strip()); S=dict(t=T,x=E,r=R,f=M)[l[0]]
        for q in v:
            if q not in S: err.append(f'{l[0]} {q} in {a["id"]}')
        if l[0]=='r': a['refs']=v
        elif l[0]=='f': a['focus']=v
        else: a['b'].append([l[0]]+v)
    else: a['b'].append(['p',l])
# coverage
cov={m:sum(m in e['p'] for e in ex) for m in M}
print('no primary exercise:',[m for m in cov if not cov[m]],' one:',[m for m in cov if cov[m]==1])
print('no test:',[m for m in M if not any(m==t['muscles'][0] for t in tests)])
# extended library
src={str(e['id']):e for e in json.load(open('/tmp/r/hx/data/exercises.json'))}
fl=json.load(open('/tmp/r/flow-exercise-dataset/data/exercises.json')); fl={str(e['id']):e for e in(fl if isinstance(fl,list) else fl.get('exercises'))}
lib=[]
FIX=[('на несколько футов','на пару шагов'),('примерно на 6 дюймов','примерно на 15 см'),('примерно на два фута','примерно на 60 см'),('от земли','от пола'),('над землей','над полом'),('к земле','к полу'),('на земле','на полу'),('на землю','на пол'),('выше земли','выше пола'),('параллельно земле','параллельно полу'),('параллельна земле','параллельна полу'),('параллельны земле','параллельны полу'),('уровне земли','уровне пола'),('по земле','по полу'),('коснитесь земли','коснитесь пола'),('стояла ровно на земле','стояла ровно на полу')]
def fix(s):
    for a,c in FIX: s=s.replace(a,c)
    return s
for i,n in keep.items():
    s=src.get(i); f=fl.get(i,{})
    st=(s or {}).get('instruction_steps',{}).get('ru') or []
    if i not in E and not st: print('no ru',i,n)
    lib.append(dict(id=i,name=n,target=(s or f).get('target',''),eq=(s or f).get('equipment',''),sec=(s or f).get('secondary_muscles',[]),steps=[fix(q) for q in st]))
os.makedirs('../assets/svg',exist_ok=True)
for i in keep:
    fr=[0,1] if i=='3645' else [0,1,2]
    for n in fr:
        p=f'{A}/{i}/frame-0{n+1}.svg'
        if not os.path.exists(p): p=f'{A}/{i}/frame-0{n}.svg'
        t=open(p,encoding='utf8').read()
        t=re.sub(r'<metadata.*?</metadata>|<title.*?</title>|<desc.*?</desc>|<!--.*?-->|<\?xml.*?\?>|<!DOCTYPE.*?>','',t,flags=re.S)
        open(f'../assets/svg/{i}_{n}.svg','w',encoding='utf8').write(re.sub(r'\s+',' ',t).strip())
def body(fn):
    t=open(fn).read(); o=[]
    for m in re.finditer(r'slug:\s*"([^"]+)".*?path:\s*\{(.*?)\n\s*\},?\n\s*\}',t,flags=re.S):
        d=re.findall(r'"(\s*[Mm][^"]+)"',m[2]); o.append([m[1],[x.strip() for x in d]])
    return o
bm=dict(front=body('/tmp/r/bh/assets/bodyFront.ts'),back=body('/tmp/r/bh/assets/bodyBack.ts'))
print('body',[(k,len(v),sum(len(p) for _,p in v)) for k,v in bm.items()])
fs={s for s,_ in bm['front']}; bs={s for s,_ in bm['back']}
for m in mus:
    for z in m['zones']:
        v,s=z.split(':')
        if s not in(fs if v=='f' else bs): err.append(f'zone {z} {m["id"]}')
for t in lib:
    for s in t['steps']:
        for w in('дюйм','фут','земл'):
            if w in s: print('fix',t['id'],s[:160])
if err: print('\n'.join(err)); sys.exit(1)
os.makedirs('../assets/data',exist_ok=True)
json.dump(dict(muscles=mus,tests=tests,exercises=ex,library=lib,figs=F,refs=refs,articles=arts,body=bm),open('../assets/data/content.json','w',encoding='utf8'),ensure_ascii=False,separators=(',',':'))
print(len(mus),len(tests),len(ex),len(lib),len(F),len(arts),os.path.getsize('../assets/data/content.json'))
print('targets',sorted({l['target'] for l in lib}),sorted({l['eq'] for l in lib}),sorted({q for l in lib for q in l['sec']}))
