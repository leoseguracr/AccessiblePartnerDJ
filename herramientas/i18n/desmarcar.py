"""Quita String(localized: ...) de las líneas que cumplen un filtro (registros internos, nombres fijos).
Uso: python3 desmarcar.py <archivo> <subcadena> [<subcadena> ...]"""
import sys
sys.path.insert(0, __import__('os').path.dirname(__file__))
from marcar import scan_string
PRE = 'String(localized: '
def quitar(linea):
    out, i = [], 0
    while True:
        j = linea.find(PRE, i)
        if j < 0: out.append(linea[i:]); break
        out.append(linea[i:j]); k = j + len(PRE)
        fin = scan_string(linea, k)
        out.append(quitar(linea[k:fin])); i = fin + 1   # salta el ")"
    return ''.join(out)
f, filtros = sys.argv[1], sys.argv[2:]
lineas = open(f).read().split('\n')
n = 0
for idx, l in enumerate(lineas):
    if PRE in l and any(x in l for x in filtros):
        nueva = quitar(l)
        if nueva != l: lineas[idx] = nueva; n += 1
open(f, 'w').write('\n'.join(lineas)); print(f, n)
