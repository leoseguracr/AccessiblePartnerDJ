"""Lee el XLIFF exportado por Xcode y escribe claves.json (Localizable) e infoplist.json, y una lista numerada."""
import json, sys, os
import xml.etree.ElementTree as ET
AQUI = os.path.dirname(os.path.abspath(__file__))
ns = {'x': 'urn:oasis:names:tc:xliff:document:1.2'}
raiz = ET.parse(sys.argv[1]).getroot()
salida = {}
for f in raiz.findall('x:file', ns):
    nombre = os.path.basename(f.get('original'))
    unidades = []
    for u in f.iter('{urn:oasis:names:tc:xliff:document:1.2}trans-unit'):
        src = u.find('x:source', ns).text or ''
        nota = u.find('x:note', ns)
        unidades.append({'id': u.get('id'), 'source': src, 'note': nota.text if nota is not None else ''})
    salida[nombre] = unidades
claves = [u['id'] for u in salida.get('Localizable.xcstrings', [])]
json.dump(claves, open(os.path.join(AQUI, 'claves.json'), 'w'), ensure_ascii=False, indent=1)
json.dump(salida.get('InfoPlist.xcstrings', []), open(os.path.join(AQUI, 'infoplist.json'), 'w'), ensure_ascii=False, indent=1)
with open(sys.argv[2], 'w') as out:
    for i, k in enumerate(claves):
        out.write(f"{i}\t{k.replace(chr(10), '\\n')}\n")
print(len(claves), 'claves;', len(salida.get('InfoPlist.xcstrings', [])), 'de InfoPlist')
for u in salida.get('InfoPlist.xcstrings', []): print('  ', u['id'], '=', u['source'][:80])
