import sys,subprocess,os
R='/tmp/r/flow-exercise-dataset/assets/'
L=[l.strip().split(' ',1) for l in open('library_names.txt') if l.strip()]
n=48
for p in range(0,len(L),n):
    h='<body style="margin:0;background:#1D2B33;color:#fff;font:11px sans-serif"><div style="display:grid;grid-template-columns:repeat(4,1fr)">'
    for i,name in L[p:p+n]:
        d=R+i
        fs=sorted(os.listdir(d)) if os.path.isdir(d) else []
        h+=f'<div style="height:118px;overflow:hidden">{i} {name}<br>'+''.join(f'<img src="file://{d}/{f}" width=104>' for f in fs)+'</div>'
    open(f'/tmp/r/s{p//n}.html','w').write(h)
    subprocess.run(['/opt/pplx-chromium/chrome','--headless=new','--no-sandbox','--disable-gpu','--allow-file-access-from-files',f'--screenshot=/tmp/r/s{p//n}.png','--window-size=1330,1420',f'file:///tmp/r/s{p//n}.html'],capture_output=True)
    print(p//n)
