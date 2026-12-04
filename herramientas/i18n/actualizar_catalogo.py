"""Completa el catálogo actual (que Xcode sincroniza al compilar) con extra.tsv y quita las claves obsoletas."""
import json, os, re
AQUI = os.path.dirname(os.path.abspath(__file__))
ruta = os.path.join(AQUI, '..', '..', 'XRVoz', 'Localizable.xcstrings')
c = json.load(open(ruta, encoding='utf-8'))
s = c['strings']
for linea in open(os.path.join(AQUI, 'extra.tsv'), encoding='utf-8'):
    linea = linea.rstrip('\n')
    if not linea: continue
    k, t = linea.split('\t', 1)
    k = k.replace('\\n', '\n'); t = t.replace('\\n', '\n')
    if k not in s:
        s[k] = {"extractionState": "manual"}   # claves dinámicas (no las extrae el compilador)
    s[k].setdefault('localizations', {})['en'] = {"stringUnit": {"state": "translated", "value": t}}
obsoletas = [k for k, v in s.items() if v.get('extractionState') == 'stale']
for k in obsoletas: del s[k]
sin = [k for k, v in s.items() if 'en' not in v.get('localizations', {}) and v.get('shouldTranslate', True)]
json.dump(c, open(ruta, 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
print('claves', len(s), 'obsoletas quitadas', len(obsoletas), 'sin traducir', len(sin), sin[:20])
