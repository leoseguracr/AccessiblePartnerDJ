"""Arma AccessiblePartnerDJ/Localizable.xcstrings con las claves exportadas (claves.json, de extraer.py) y las
traducciones de en.txt (una por línea: número|||traducción), y el InfoPlist.xcstrings."""
import json, glob, re, sys, os
AQUI = os.path.dirname(os.path.abspath(__file__))
claves = json.load(open(os.path.join(AQUI, 'claves.json')))
trad = {}
for linea in open(os.path.join(AQUI, 'en.txt'), encoding='utf-8'):
    linea = linea.rstrip('\n')
    if not linea: continue
    i, t = linea.split('|||', 1)
    trad[int(i)] = t.replace('\\n', '\n')
extra = {}
if os.path.exists(os.path.join(AQUI, 'extra.tsv')):
    for linea in open(os.path.join(AQUI, 'extra.tsv'), encoding='utf-8'):
        linea = linea.rstrip('\n')
        if not linea: continue
        k, t = linea.split('\t', 1)
        extra[k.replace('\\n', '\n')] = t.replace('\\n', '\n')
spec = re.compile(r'%(?:\d+\$)?(?:lld|ld|d|u|lu|llu|@|lf|f|\.\d+f)')
errores = []
strings = {}
def agregar(k, t):
    izq = k[:len(k) - len(k.lstrip(' '))]; der = k[len(k.rstrip(' ')):]
    t = izq + t.strip(' ') + der
    ek = [re.sub(r'\d+\$', '', x) for x in spec.findall(k)]
    et = [re.sub(r'\d+\$', '', x) for x in spec.findall(t)]
    posicional = any('$' in x for x in spec.findall(t))
    if (sorted(ek) != sorted(et)) or (not posicional and ek != et):
        errores.append((k, t))
    strings[k] = {"localizations": {"en": {"stringUnit": {"state": "translated", "value": t}},
                                    "es": {"stringUnit": {"state": "translated", "value": k}}}}
for i, k in enumerate(claves):
    if i not in trad:
        errores.append((k, 'SIN TRADUCCION')); continue
    agregar(k, trad[i])
for k, t in extra.items(): agregar(k, t)
cat = {"sourceLanguage": "es", "strings": dict(sorted(strings.items())), "version": "1.0"}
destino = os.path.join(AQUI, '..', '..', 'AccessiblePartnerDJ', 'Localizable.xcstrings')
json.dump(cat, open(destino, 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
print('claves', len(strings), 'errores', len(errores))
for e in errores[:30]: print('ERROR', repr(e[0][:120]), '=>', repr(e[1][:120]))

# InfoPlist: lo que macOS muestra fuera de la app (nombre y aviso de red local).
info = {
    "CFBundleDisplayName": "Accessible Partner DJ",
    "CFBundleName": "Accessible Partner DJ",
    "NSHumanReadableCopyright": "© 2026 Leo Segura",
    "NSLocalNetworkUsageDescription": "Accessible Partner DJ uses the local network to follow the tempo of djay Pro and other apps over Ableton Link, and to send the rhythm of the mix to SoundSwitch.",
}
info_es = {"NSLocalNetworkUsageDescription": "Accessible Partner DJ usa la red local para seguir el tempo de djay Pro y de otras apps por Ableton Link, y para enviar el ritmo de la mezcla a SoundSwitch."}
cat_info = {"sourceLanguage": "es", "strings": {k: {"localizations": {
    "en": {"stringUnit": {"state": "translated", "value": v}},
    "es": {"stringUnit": {"state": "translated", "value": info_es.get(k, v)}}}} for k, v in sorted(info.items())}, "version": "1.0"}
json.dump(cat_info, open(os.path.join(AQUI, '..', '..', 'AccessiblePartnerDJ', 'InfoPlist.xcstrings'), 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
print('InfoPlist', len(info))
