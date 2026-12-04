import re,glob,sys,os
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from marcar import scan_string, APERTURAS_SWIFTUI
def lits(s):
    i=0
    while i<len(s):
        c=s[i]
        if c=='/' and s[i+1]=='/': i=s.index('\n',i); continue
        if c=='/' and s[i+1]=='*': i=s.index('*/',i)+2; continue
        if c=='"':
            j=scan_string(s,i); yield i,j; i=j; continue
        i+=1
for f in sorted(glob.glob("**/*.swift", recursive=True)):
    if f.startswith('Autoprueba') or f in ('Ayudas.swift',): continue
    s=open(f).read()
    for i,j in lits(s):
        lit=s[i:j]; t=lit[1:-1]
        plano=re.sub(r'\\\((?:[^()]|\([^()]*\))*\)',' X ',t)
        antes=s[max(0,i-40):i].rstrip()
        if antes.endswith('String(localized:') or antes.endswith('verbatim:'): continue
        if any(antes.endswith(x) for x in APERTURAS_SWIFTUI): continue
        if '@Guide' in s[s.rfind('\n',0,i):i] or '@Generable' in s[s.rfind('\n',0,i):i]: continue
        if plano.startswith('/') or not re.search(r'[a-záéíóúñ]{3,}',plano): continue
        if re.fullmatch(r'[a-z0-9_.\-/%]+',plano): continue   # identificadores
        ln=s.count('\n',0,i)+1
        print(f'{f}:{ln}\t{antes[-25:].strip()}\t{lit[:100]}')
