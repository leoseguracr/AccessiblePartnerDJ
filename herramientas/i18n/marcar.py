"""Marca los textos humanos de Accessible Partner DJ (copiado de XR18 Voz) como traducibles: "texto" -> String(localized: "texto").
Uso: python3 marcar.py [--aplicar] archivos..."""
import re, sys, json, collections

ACENTO = 'áéíóúñÁÉÍÓÚÑ¿¡ü'
APERTURAS_SWIFTUI = ['Text(', 'Button(', 'Toggle(', 'Label(', 'Section(', 'navigationTitle(', 'Picker(',
    'Stepper(', 'TextField(', 'Menu(', 'CommandMenu(', 'help(', 'accessibilityLabel(', 'accessibilityHint(',
    'accessibilityValue(', 'alert(', 'Window(', 'GroupBox(', 'LabeledContent(', 'confirmationDialog(',
    'accessibilityAction(named:', 'prompt: Text(', 'SecureField(', 'Link(', 'DisclosureGroup(', 'Tab(', 'MenuBarExtra(', 'Settings(']
NO_TOCAR_DESPUES = ['Ayudas.control(', 'description:', 'forKey:', 'systemImage:', 'identifier:', 'id:', 'named:',
    'filenameExtension:', 'subsystem:', 'category:', 'OSCMensaje(', 'Notification.Name(', 'contains(', 'hasPrefix(',
    'hasSuffix(', 'appendingPathComponent(', 'Logger(', 'Image(', 'NSImage(', 'Color(', 'keyboardShortcut(',
    'KeyEquivalent(', 'NSAppearance(', 'UTType(', 'range(of:', 'replacingOccurrences(of:', 'components(separatedBy:',
    'firstIndex(of:', 'with:', 'AppStorage(', 'string(forKey:', 'object(forKey:', 'url(forKey:', 'bool(forKey:',
    'double(forKey:', 'forResource:', 'withExtension:', 'executableURL', 'arguments', 'environment[',
    'format:', 'String(format:', 'setValue(', 'value(forKey:']

def scan_string(s, i):
    if s.startswith('"""', i):
        j = s.index('"""', i+3); return j+3
    i += 1
    while True:
        c = s[i]
        if c == '\\':
            if s[i+1] == '(':
                i = scan_code(s, i+2, ')'); continue
            i += 2; continue
        if c == '"': return i+1
        i += 1

def scan_code(s, i, closer):
    pairs = {'(': ')', '{': '}', '[': ']'}
    stack = [closer]
    while stack:
        c = s[i]
        if c == '"': i = scan_string(s, i); continue
        if c == '/' and s[i+1] == '/': i = s.index('\n', i); continue
        if c in pairs: stack.append(pairs[c]); i += 1; continue
        if c in ')}]': stack.pop(); i += 1; continue
        i += 1
    return i

def contenido(lit):
    if lit.startswith('"""'): return lit[3:-3]
    return lit[1:-1]

def es_humano(t):
    """t: contenido del literal sin comillas, con las interpolaciones reemplazadas por X."""
    plano = re.sub(r'\\\((?:[^()]|\([^()]*\))*\)', ' X ', t)
    if not re.search(r'[A-Za-z' + ACENTO + r']{2}', plano): return False
    if plano.startswith('/') or plano.startswith('-'): return False
    if re.search(r'%0?\d*[dfx@]', plano) and ' ' not in plano.strip(): return False
    if any(ch in plano for ch in ACENTO): return True
    if re.search(r'[A-Za-z]{2,}\s+[A-Za-z]', plano): return True   # varias palabras
    if re.fullmatch(r'\s*[A-ZÁÉÍÓÚ][a-záéíóúñ]+[.:…,]?\s*', plano): return 'capital'
    if re.fullmatch(r'\s*[a-záéíóúñ]+\s*', plano): return 'minuscula'
    return False

def contexto_antes(s, i, n=60):
    return s[max(0, i-n):i]

class Marcador:
    def __init__(self, decisiones, archivo=''):
        self.decisiones = decisiones.get(archivo, decisiones.get('global', {}))  # texto -> True/False para palabras sueltas
        self.reporte = collections.defaultdict(list)
        self.cambios = 0

    def decidir(self, s, a, lit, en_interp=False):
        t = contenido(lit)
        h = es_humano(t)
        if not h: return False
        antes = contexto_antes(s, a).rstrip()
        # Dentro de @Guide / @Generable (macros): deben quedar literales.
        linea = s[s.rfind('\n', 0, a)+1:a]
        if '@Guide' in linea or '@Generable' in linea: return False
        if any(antes.endswith(x) for x in NO_TOCAR_DESPUES): return False
        if antes.endswith('String(localized:') or antes.endswith('LocalizedStringKey('): return False
        # Clave de diccionario: "x": valor (pero no la rama verdadera de un ternario).
        despues = s[a+len(lit):a+len(lit)+3]
        if despues.lstrip().startswith(':') and not antes.endswith('?'):
            self.reporte['clave_o_case'].append(t); return False
        if antes.endswith('case') or re.search(r'case\s*$', antes): 
            self.reporte['clave_o_case'].append(t); return False
        if not en_interp and any(antes.endswith(x) for x in APERTURAS_SWIFTUI):
            # SwiftUI ya lo traduce como LocalizedStringKey
            self.reporte['swiftui'].append(t); return False
        if antes.endswith('==') or antes.endswith('!='):
            self.reporte['comparacion'].append(t); return False
        if h in ('capital', 'minuscula'):
            clave = t.strip()
            if clave in self.decisiones: return self.decisiones[clave]
            self.reporte[h].append((t, antes[-40:].replace('\n', ' ')))
            return False
        return True

    def transformar(self, s, i=0, fin=None, en_interp=False):
        """Devuelve el texto transformado de s[i:fin] (código)."""
        fin = len(s) if fin is None else fin
        out = []
        while i < fin:
            c = s[i]
            if c == '/' and i+1 < len(s) and s[i+1] == '/':
                j = s.index('\n', i); out.append(s[i:j]); i = j; continue
            if c == '/' and i+1 < len(s) and s[i+1] == '*':
                j = s.index('*/', i)+2; out.append(s[i:j]); i = j; continue
            if c == '"':
                j = scan_string(s, i)
                lit = self.literal(s, i, j)
                if self.decidir(s, i, s[i:j], en_interp):
                    out.append('String(localized: ' + lit + ')'); self.cambios += 1
                else:
                    out.append(lit)
                i = j; continue
            out.append(c); i += 1
        return ''.join(out)

    def literal(self, s, i, j):
        """Reconstruye el literal transformando el código de sus interpolaciones."""
        if s.startswith('"""', i):
            return s[i:j]
        out = ['"']; k = i+1
        while k < j-1:
            c = s[k]
            if c == '\\' and s[k+1] == '(':
                fin = scan_code(s, k+2, ')')
                out.append('\\(' + self.transformar(s, k+2, fin-1, en_interp=True) + ')')
                k = fin; continue
            if c == '\\': out.append(s[k:k+2]); k += 2; continue
            out.append(c); k += 1
        out.append('"')
        return ''.join(out)

if __name__ == '__main__':
    aplicar = '--aplicar' in sys.argv
    archivos = [a for a in sys.argv[1:] if not a.startswith('--')]
    import os
    AQUI = os.path.dirname(os.path.abspath(__file__))
    decisiones = json.load(open(os.path.join(AQUI, 'decisiones.json')))
    total = 0
    reporte_global = collections.defaultdict(list)
    for f in archivos:
        m = Marcador(decisiones, f)
        s = open(f).read()
        n = m.transformar(s)
        total += m.cambios
        for k, v in m.reporte.items():
            for x in v: reporte_global[k].append((f, x))
        if aplicar: open(f, 'w').write(n)
        print(f, m.cambios)
    print('TOTAL', total)
    json.dump({k: v for k, v in reporte_global.items()}, open(os.path.join(AQUI, 'reporte.json'), 'w'), ensure_ascii=False, indent=0)
