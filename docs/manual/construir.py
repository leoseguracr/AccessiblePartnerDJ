#!/usr/bin/env python3
"""Construye el manual de Accessible Partner DJ a partir de docs/manual/manual.md.

Salidas en docs/manual/salida/:
- manual.html: documento completo (para revisar y para el PDF).
- contenido-wordpress.html: solo el cuerpo, con títulos desde H2, para la página del sitio.
- Manual de Accessible Partner DJ.pdf: PDF etiquetado, generado con Chrome sin interfaz.

Uso: python3 -I docs/manual/construir.py
"""

import html
import re
import subprocess
from pathlib import Path

RAIZ = Path(__file__).resolve().parent
FUENTE = RAIZ / "manual.md"
SALIDA = RAIZ / "salida"
CHROME = Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")

TITULO = "Manual de Accessible Partner DJ"
VERSION = "0.2"


def slug(texto):
    tabla = str.maketrans("áéíóúüñÁÉÍÓÚÜÑ", "aeiouunAEIOUUN")
    base = re.sub(r"[^a-z0-9]+", "-", texto.translate(tabla).lower()).strip("-")
    return base or "seccion"


def a_html(md, nivel_base):
    """Markdown sencillo (títulos, párrafos, listas y citas) a HTML. nivel_base: nivel del título #."""
    salida, lista, parrafo = [], False, []
    titulos = []

    def cerrar_parrafo():
        if parrafo:
            salida.append("<p>" + html.escape(" ".join(parrafo), quote=False) + "</p>")
            parrafo.clear()

    for linea in md.splitlines():
        linea = linea.rstrip()
        m = re.match(r"^(#{1,3}) (.+)$", linea)
        if m or not linea.startswith("- "):
            if lista and not linea.startswith("- "):
                salida.append("</ul>")
                lista = False
        if m:
            cerrar_parrafo()
            nivel = nivel_base + len(m.group(1)) - 1
            texto = m.group(2).strip()
            ident = slug(texto)
            titulos.append((nivel, texto, ident))
            salida.append(f'<h{nivel} id="{ident}">{html.escape(texto, quote=False)}</h{nivel}>')
        elif linea.startswith("- "):
            cerrar_parrafo()
            if not lista:
                salida.append("<ul>")
                lista = True
            salida.append("<li>" + html.escape(linea[2:].strip(), quote=False) + "</li>")
        elif linea.startswith("> "):
            cerrar_parrafo()
            salida.append('<blockquote><p>' + html.escape(linea[2:].strip(), quote=False) + "</p></blockquote>")
        elif linea == "":
            cerrar_parrafo()
        else:
            parrafo.append(linea.strip())
    cerrar_parrafo()
    if lista:
        salida.append("</ul>")
    return "\n".join(salida), titulos


def capitulos():
    texto = FUENTE.read_text(encoding="utf-8")
    partes = re.split(r"(?m)^(?=# )", texto)
    return [p for p in partes if p.strip()]


def poner_autor(pdf):
    """Chrome no escribe el autor en el PDF: se agrega con PyMuPDF (guardado incremental, conserva las etiquetas)."""
    uv = Path.home() / ".local/bin/uv"
    if not uv.exists():
        print("Aviso: sin uv no se agregó el autor al PDF.")
        return
    codigo = (
        "import sys, pymupdf\n"
        "d = pymupdf.open(sys.argv[1])\n"
        "m = d.metadata\n"
        "m.update(author='Leonardo Segura Peñaranda (DJ Leo)', subject='Manual de Accessible Partner DJ para djay Pro con VoiceOver', keywords='Accessible Partner DJ, djay Pro, VoiceOver, accesibilidad, DJ, Mac')\n"
        "d.set_metadata(m)\n"
        "d.saveIncr()\n"
    )
    subprocess.run([str(uv), "run", "-q", "--no-project", "--with", "pymupdf", "python", "-I", "-c", codigo, str(pdf)],
                   check=True, capture_output=True, timeout=180)


def construir():
    SALIDA.mkdir(exist_ok=True)
    partes, indice = [], []
    for md in capitulos():
        cuerpo, titulos = a_html(md, 2)
        partes.append(f"<section>\n{cuerpo}\n</section>")
        nivel, texto, ident = titulos[0]
        indice.append(f'<li><a href="#{ident}">{html.escape(texto, quote=False)}</a></li>')

    nav = '<nav aria-labelledby="indice-titulo"><h2 id="indice-titulo">Contenido</h2><ol>' + "".join(indice) + "</ol></nav>"
    (SALIDA / "contenido-wordpress.html").write_text(nav + "\n" + "\n".join(partes) + "\n", encoding="utf-8")

    estilo = """
body{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif;font-size:12pt;line-height:1.5;color:#111;max-width:46em;margin:0 auto;padding:1.5em}
h1{font-size:22pt;margin:0 0 .3em}h2{font-size:16pt;margin:1.6em 0 .4em;break-after:avoid}h3{font-size:13pt;margin:1.2em 0 .3em;break-after:avoid}
section{break-before:page}nav{break-after:page}blockquote{margin:1em 0;padding:.4em 1em;border-left:4px solid #555;background:#f3f3f3}
li{margin:.2em 0}a{color:#0645ad}.portada p{font-size:13pt}
@page{margin:2cm}
"""
    portada = (
        f'<header class="portada"><h1>{TITULO}</h1>'
        f"<p>Versión {VERSION}. Compañera de mezcla para djay Pro con VoiceOver.</p>"
        "<p>Una app de Leonardo Segura Peñaranda, conocido como DJ Leo. djleocr.com</p></header>"
    )
    doc = (
        '<!DOCTYPE html>\n<html lang="es">\n<head>\n<meta charset="utf-8">\n'
        f"<title>{TITULO}</title>\n<meta name=\"author\" content=\"Leonardo Segura Peñaranda (DJ Leo)\">\n"
        f'<meta name="description" content="Manual para usar Accessible Partner DJ con djay Pro y VoiceOver en Mac.">\n<style>{estilo}</style>\n</head>\n<body>\n'
        f"{portada}\n<main>\n{nav}\n" + "\n".join(partes) + "\n</main>\n</body>\n</html>\n"
    )
    archivo_doc = SALIDA / "manual.html"
    archivo_doc.write_text(doc, encoding="utf-8")

    pdf = SALIDA / "Manual de Accessible Partner DJ.pdf"
    if CHROME.exists():
        subprocess.run(
            [str(CHROME), "--headless=new", "--disable-gpu", "--no-pdf-header-footer", "--export-tagged-pdf",
             "--generate-pdf-document-outline", f"--print-to-pdf={pdf}", archivo_doc.as_uri()],
            check=True, capture_output=True, timeout=180,
        )
        poner_autor(pdf)
        print("PDF:", pdf, pdf.stat().st_size, "bytes")
    else:
        print("No está Chrome: no se generó el PDF.")
    print("Capítulos:", len(indice))


if __name__ == "__main__":
    construir()
