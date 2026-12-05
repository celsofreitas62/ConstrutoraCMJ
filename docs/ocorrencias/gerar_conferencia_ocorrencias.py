# -*- coding: utf-8 -*-
"""
Gera o documento de conferência das ocorrências mensais migradas do Access (P02c)
para a Renata, na pasta CashBookCMJ\\Ocorrencias_Mensais (separada dos testes).
v1.0 - 05/12/2026 - Claude, para o Celso.
Uso: python gerar_conferencia_ocorrencias.py <pasta_raiz_SistemaCMJ> <arquivo_lista_do_executor>
A lista vem do executor (linhas entre § com campos separados por ¦, na ordem:
nº Access, tipo, descrição, parceiro, valor, dia, centro de custo, conta bancária,
início aaaa-mm, conta do plano, empresa).
Não sobrescreve arquivo que já exista (a Renata pode ter preenchido).
"""
import os, re, sys
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.section import WD_ORIENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

RAIZ, LISTA = sys.argv[1], sys.argv[2]
PASTA = os.path.join(RAIZ, 'CashBookCMJ', 'Ocorrencias_Mensais')
NOME = 'Conferencia_Ocorrencias_Mensais_CMJ_P02c.docx'


def sombrear(celula, cor='D9E2F3'):
    tc = celula._tc.get_or_add_tcPr()
    sh = OxmlElement('w:shd')
    sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), cor)
    tc.append(sh)


def repetir_cabecalho(linha):
    trPr = linha._tr.get_or_add_trPr()
    e = OxmlElement('w:tblHeader'); e.set(qn('w:val'), 'true'); trPr.append(e)


def moeda(v):
    s = f'{float(v):,.2f}'
    return 'R$ ' + s.replace(',', 'X').replace('.', ',').replace('X', '.')


linhas = []
for l in open(LISTA, encoding='utf-8-sig'):
    m = re.search('§(.*)§', l)
    if m:
        linhas.append(m.group(1).split('¦'))

d = Document()
s = d.sections[0]
s.orientation = WD_ORIENT.LANDSCAPE
s.page_width, s.page_height = Cm(29.7), Cm(21)
for mg in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'):
    setattr(s, mg, Cm(1.3))
st = d.styles['Normal']
st.font.name = 'Calibri'; st.font.size = Pt(11)
st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
p = s.footer.paragraphs[0]
p.text = 'SisCMJ – Conferência das ocorrências mensais migradas do Access – 05/12/2026'
p.alignment = WD_ALIGN_PARAGRAPH.CENTER
p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)

d.add_heading('Ocorrências mensais: o que continua valendo?', level=0)
pag = [x for x in linhas if x[1] == 'P']
rec = [x for x in linhas if x[1] == 'R']
d.add_paragraph(
    'Renata, as "ocorrências mensais" são os lançamentos que se repetem todo mês (salários, adiantamentos, '
    'aluguel, energia...). No sistema novo elas já foram trazidas do Access. Antes de o sistema começar a '
    'gerar sozinho, precisamos saber quais ainda valem.')
d.add_paragraph(
    f'Foram trazidas {len(linhas)} ocorrências: {len(pag)} a pagar (somam {moeda(sum(float(x[4]) for x in pag))} por mês) '
    f'e {len(rec)} a receber ({moeda(sum(float(x[4]) for x in rec))} por mês). O Access já gerou até dezembro de 2026; '
    'o sistema novo vai gerar a partir de janeiro de 2027, sem repetir nada.')

d.add_heading('O que fazer', level=1)
for t in ['Em cada linha, escreva Sim ou Não na coluna "Continua?".',
          'Se o valor ou o dia do vencimento mudou, escreva o novo na coluna "Observação" (ex.: "agora 1.200,00" ou "dia 15").',
          'Fique de olho nas mais antigas (coluna "Desde"): algumas são de 2009 e podem ter parado.',
          'Não precisa mexer no resto. Quando terminar, salve com "_RESPONDIDO" no fim do nome e devolva ao Celso.']:
    d.add_paragraph(t, style='List Number')

cab = ['Nº', 'Descrição', 'Parceiro', 'Valor', 'Dia', 'Centro de custo', 'Conta bancária', 'Desde', 'Continua?', 'Observação']
larg = [1.1, 5.2, 4.2, 2.2, 1.0, 3.6, 3.0, 1.6, 1.8, 3.4]
for titulo, grupo in (('A pagar', pag), ('A receber', rec)):
    if not grupo:
        continue
    d.add_heading(f'{titulo} ({len(grupo)})', level=1)
    t = d.add_table(rows=1, cols=len(cab))
    t.style = 'Table Grid'
    for i, c in enumerate(cab):
        cel = t.rows[0].cells[i]; cel.text = ''
        r = cel.paragraphs[0].add_run(c); r.bold = True; r.font.size = Pt(9)
        sombrear(cel)
    repetir_cabecalho(t.rows[0])
    for x in grupo:
        desde = x[8][5:7] + '/' + x[8][0:4] if len(x[8]) >= 7 else x[8]
        vals = [x[0], x[2], x[3], moeda(x[4]), x[5], x[6], x[7], desde, '', '']
        cels = t.add_row().cells
        for i, v in enumerate(vals):
            cels[i].text = ''
            r = cels[i].paragraphs[0].add_run(v); r.font.size = Pt(9)
            if i == 3:
                cels[i].paragraphs[0].alignment = WD_ALIGN_PARAGRAPH.RIGHT
        if x[8][:4] and x[8][:4] <= '2019':
            sombrear(cels[7], 'FFF2CC')
    t.autofit = False
    for i, w in enumerate(larg):
        t._tbl.tblGrid.gridCol_lst[i].w = Cm(w)
        for row in t.rows:
            row.cells[i].width = Cm(w)
    d.add_paragraph()

d.add_paragraph('As linhas com "Desde" em amarelo começaram até 2019: confira com atenção se ainda valem.')

os.makedirs(PASTA, exist_ok=True)
caminho = os.path.join(PASTA, NOME)
if os.path.exists(caminho):
    print('JA EXISTE, mantido:', caminho)
else:
    d.save(caminho)
    print('gerado:', caminho, len(linhas), 'linhas')
