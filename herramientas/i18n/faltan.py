"""Lista literales con texto humano que no están marcados (ni en un control de SwiftUI)."""
import re, glob, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from marcar import scan_string, APERTURAS_SWIFTUI
EXCLUIR = ('registro.', 'forKey', 'Logger(', 'categoria:', 'PuenteOS2L', 'MIDIClientCreate', 'Notification.Name')
def lits(s):
    i = 0
    while i < len(s):
        c = s[i]
        if c == '/' and s[i+1] == '/': i = s.index('\n', i); continue
        if c == '/' and s[i+1] == '*': i = s.index('*/', i)+2; continue
        if c == '"':
            j = scan_string(s, i); yield i, j; i = j; continue
        i += 1
for f in sorted(glob.glob('**/*.swift', recursive=True)):
    if 'PuenteOS2L' in f: continue
    s = open(f).read()
    for i, j in lits(s):
        lit = s[i:j]
        if lit.startswith('"""'): continue
        t = lit[1:-1]
        plano = re.sub(r'\\\((?:[^()]|\([^()]*\))*\)', ' ', t).strip()
        antes = s[max(0, i-60):i].rstrip()
        linea = s[s.rfind('\n', 0, i)+1:s.find('\n', j)]
        if antes.endswith('String(localized:') or antes.endswith('verbatim:'): continue
        if any(antes.endswith(x) for x in APERTURAS_SWIFTUI): continue
        if any(x in linea for x in EXCLUIR): continue
        if not re.search(r'[a-záéíóúñ]{3,}', plano): continue
        if re.fullmatch(r'[A-Za-z0-9_.:\-/%#@?=&\[\]\\|()$*+]+', plano): continue
        if re.match(r'(com\.|AX|https?:|x-apple)', plano): continue
        print(f'{f}:{s.count(chr(10),0,i)+1}\t{lit[:110]}')
