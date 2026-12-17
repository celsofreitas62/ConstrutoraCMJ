# SistemaCMJ - gera o "Guia da Renata - virada" (.docx) a partir de docs/virada/Guia_Renata_Virada.md
# Autor: Celso de Freitas / Refatorado: Claude. Criação: 06/12/2026 (P33b3). v1.1.
# v1.1 (17/12/2026): gera também a lista avulsa "Inclusões importantes após a virada" (pedido da Renata).
# Uso: python docs/virada/gerar_guia_virada.py <raiz do projeto> [pasta da lista avulsa]
# Grava CashBookCMJ/Virada/Guia_da_Renata_Virada_CMJ.docx (substitui: a lista é a fonte;
# se a Renata já anotou no arquivo, ela devolve com _RESPONDIDO no nome).
import os, re, sys, datetime
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

RAIZ = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), '..', '..')
FONTE = os.path.join(RAIZ, 'docs', 'virada', 'Guia_Renata_Virada.md')
DESTINO = os.path.join(RAIZ, 'CashBookCMJ', 'Virada', 'Guia_da_Renata_Virada_CMJ.docx')
SECAO = 'Inclusões importantes após a virada'
LARG = [1.0, 2.4, 9.6, 4.0]


def sombrear(cel, cor='D9E2F3'):
    pr = cel._tc.get_or_add_tcPr(); sh = OxmlElement('w:shd')
    sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), cor); pr.append(sh)


def texto(par, s, tam=10):
    # `trecho` = negrito (caminhos e códigos)
    for i, pedaco in enumerate(re.split(r'`', s)):
        if pedaco:
            r = par.add_run(pedaco); r.font.size = Pt(tam); r.bold = (i % 2 == 1)


def tabela(d, linhas, inicio):
    t = d.add_table(rows=1, cols=4); t.style = 'Table Grid'
    for i, c in enumerate(['Nº', 'Quem', 'O que fazer e o que conferir', 'Feito? Observação']):
        cel = t.rows[0].cells[i]; cel.text = ''; r = cel.paragraphs[0].add_run(c); r.bold = True; r.font.size = Pt(10); sombrear(cel)
    e = OxmlElement('w:tblHeader'); e.set(qn('w:val'), 'true'); t.rows[0]._tr.get_or_add_trPr().append(e)
    for n, (quem, o_que) in enumerate(linhas, inicio):
        cels = t.add_row().cells
        for c in cels: c.text = ''
        texto(cels[0].paragraphs[0], str(n)); texto(cels[1].paragraphs[0], quem); texto(cels[2].paragraphs[0], o_que)
    t.autofit = False
    for i, w in enumerate(LARG):
        t._tbl.tblGrid.gridCol_lst[i].w = Cm(w)
        for row in t.rows: row.cells[i].width = Cm(w)
    d.add_paragraph()


def ler():
    linhas = open(FONTE, encoding='utf-8').read()
    return re.sub(r'<!--.*?-->', '', linhas, flags=re.S).splitlines()


def gerar(linhas, destino):
    d = Document(); s = d.sections[0]
    s.page_width, s.page_height = Cm(21), Cm(29.7)
    for m in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'): setattr(s, m, Cm(2))
    st = d.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(11); st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
    hoje = datetime.date.today().strftime('%d/%m/%Y')
    p = s.footer.paragraphs[0]; p.text = f'SisCMJ – Guia da virada – atualizado em {hoje}'
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)
    grupo, n = [], 1

    def fechar():
        nonlocal grupo, n
        if grupo: tabela(d, grupo, n); n += len(grupo); grupo = []

    for l in linhas:
        l = l.rstrip()
        if l.startswith('# '): d.add_heading('SisCMJ – ' + l[2:].replace(' - ', ' – '), 0)
        elif l.startswith('## '): fechar(); d.add_heading(l[3:], level=1)
        elif l.startswith('- ['):
            m = re.match(r'- \[([^\]]+)\]\s*(.*)', l); grupo.append((m.group(1), m.group(2)))
        elif l.strip(): fechar(); texto(d.add_paragraph(), l, 11)
    fechar()
    os.makedirs(os.path.dirname(destino), exist_ok=True)
    d.save(destino); print('gerado:', destino, '-', n - 1, 'itens')


gerar(ler(), DESTINO)
if len(sys.argv) > 2:
    todas = ler(); ini = todas.index('## ' + SECAO)
    fim = next((i for i in range(ini + 1, len(todas)) if todas[i].startswith('## ')), len(todas))
    gerar(['# ' + SECAO + ' (Renata)'] + todas[ini + 1:fim], os.path.join(sys.argv[2], 'Inclusoes_Importantes_Apos_a_Virada_Renata.docx'))
