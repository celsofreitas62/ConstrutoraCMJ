# -*- coding: utf-8 -*-
"""
Gera o questionário do reajuste das parcelas de venda pelo INCC-M (P33a) para a
Renata, na pasta CashBookCMJ\\Reajuste_INCC (separada dos outros documentos).
v1.0 - 06/12/2026 - Claude, para o Celso.
Os números vêm das consultas no SISTEMACMJ_LOCAL (migração do Access de 28/11/2026):
o "número-índice da data-base" foi deduzido do valor atual das parcelas
(valor atual ÷ valor original = fator do último reajuste, feito com out/26 = 4.518,31).
Uso: python gerar_perguntas_reajuste.py <pasta_raiz_SistemaCMJ>
Não sobrescreve arquivo que já exista (a Renata pode ter preenchido).
"""
import os, sys
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.section import WD_ORIENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

RAIZ = sys.argv[1]
PASTA = os.path.join(RAIZ, 'CashBookCMJ', 'Reajuste_INCC')
NOME = os.environ.get('NOME_DOC', 'Perguntas_Reajuste_INCC_CMJ_P33a.docx')

def sombrear(c, cor='D9E2F3'):
    tc = c._tc.get_or_add_tcPr(); sh = OxmlElement('w:shd')
    sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), cor); tc.append(sh)

def repetir_cabecalho(linha):
    trPr = linha._tr.get_or_add_trPr(); e = OxmlElement('w:tblHeader'); e.set(qn('w:val'), 'true'); trPr.append(e)

def tabela(d, cab, linhas, larg, resposta=(), amarelo=()):
    t = d.add_table(rows=1, cols=len(cab)); t.style = 'Table Grid'; t.autofit = False
    for i, h in enumerate(cab):
        c = t.rows[0].cells[i]; c.text = h; c.paragraphs[0].runs[0].bold = True; sombrear(c)
    repetir_cabecalho(t.rows[0])
    for li in linhas:
        r = t.add_row().cells
        for i, v in enumerate(li):
            r[i].text = str(v)
            if i in resposta: sombrear(r[i], 'FFF2CC')
    for i, gc in enumerate(t._tbl.tblGrid.findall(qn('w:gridCol'))):
        gc.set(qn('w:w'), str(int(larg[i] * 567)))
    for row in t.rows:
        for i, w in enumerate(larg):
            row.cells[i].width = Cm(w)
            for p in row.cells[i].paragraphs:
                for run in p.runs: run.font.size = Pt(9.5)
    return t

def titulo(d, txt): d.add_heading(txt, level=2)

def pergunta(d, n, txt, opcoes=None):
    p = d.add_paragraph(); r = p.add_run(f'{n}. '); r.bold = True; p.add_run(txt)
    if opcoes:
        for o in opcoes: d.add_paragraph(o, style='List Bullet')
    p = d.add_paragraph(); r = p.add_run('Resposta: '); r.bold = True
    r = p.add_run('______________________________________________________________________________')
    r.font.color.rgb = RGBColor(0x99, 0x99, 0x99)

GRUPOS = [  # grupo Access, nome, obra, parcelas em aberto, contratos, data-base deduzida, número-índice deduzido, observação
    ('16', 'INCC-M', 'Orion', 79, 14, '?', '3.757,03', 'nome não diz o mês'),
    ('61', 'Orion Revenda1', 'Orion', 12, 2, '?', '3.757,03', 'mesmo número do grupo 16'),
    ('44', 'Orion Maio24', 'Orion', 54, 7, 'mai/24 ?', '3.833,94', ''),
    ('51', 'Opera Jul.24', 'Opera', 101, 5, 'jul/24', '3.896,29', 'conferido no exemplo de nov/2026 (3.896,2883)'),
    ('52', 'Opera Out.24', 'Opera', 39, 2, 'out/24 ?', '3.971,58', ''),
    ('53', 'Opera Jan.25', 'Opera', 45, 2, 'jan/25 ?', '4.037,87', ''),
    ('54', 'Opera Fev.25', 'Opera', 26, 2, 'fev/25 ?', '4.058,44', 'ver a pergunta 6'),
    ('55', 'Opera Abr.25', 'Opera', 41, 2, 'abr/25 ?', '4.097,92', ''),
    ('56', 'Opera Mai.25', 'Opera', 66, 4, 'mai/25 ?', '4.108,57', ''),
    ('59', 'Orion Maio25', 'Orion', 7, 1, 'mai/25 ?', '4.108,57', 'mesmo número do grupo 56'),
    ('58', 'Opera Jun.25', 'Opera', 62, 3, 'jun/25 ?', '4.148,01', ''),
    ('60', 'Orion Dez2025', 'Orion', 6, 1, 'dez/25 ?', '4.253,55', ''),
    ('62', 'INCC M jan26', 'Orion', 29, 2, 'jan/26', '4.280,34', 'igual à sua tabela'),
    ('63', 'INCC M Fev26', 'Opera', 21, 1, 'fev/26', '4.294,90', 'igual à sua tabela'),
    ('64', 'INCC-M jun26', 'Opera', 21, 1, 'jun/26', '4.426,02', 'igual à sua tabela'),
    ('66', 'INCC-M out26', 'Music', 117, 3, 'out/26', '4.518,31', 'igual à sua tabela; ainda sem reajuste'),
    ('41', 'INCC26', 'Maui', 1, 1, '?', '?', 'ver a pergunta 7'),
]

os.makedirs(PASTA, exist_ok=True)
arq = os.path.join(PASTA, NOME)
if os.path.exists(arq):
    print('JA EXISTE (não sobrescrito):', arq); sys.exit(0)

d = Document()
s = d.sections[0]
s.orientation = WD_ORIENT.LANDSCAPE; s.page_width, s.page_height = Cm(29.7), Cm(21)
for mg in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'): setattr(s, mg, Cm(1.5))
st = d.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(11)
st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
p = s.footer.paragraphs[0]; p.text = 'SisCMJ – Reajuste das parcelas pelo INCC-M – perguntas para a CMJ – 06/12/2026'
p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)

d.add_heading('Reajuste das parcelas pelo INCC-M: perguntas antes de publicar', level=1)
d.add_paragraph('Renata, o reajuste e a planilha do mês seguinte estão sendo feitos no SisCMJ, como você pediu em "Pedidos CMJ/Renata 06_12_2026". '
                'Para o sistema fazer igual ao Access, e não irmos para a publicação com nada pendente, precisamos destas respostas.')
d.add_paragraph('Como o SisCMJ vai fazer: cada parcela guarda o valor original (do contrato) e o número-índice do mês da data-base. '
                'Todo mês você digita a variação do INCC-M (ex.: nov/26 = 0,30%); o sistema calcula o número-índice do mês '
                '(variação ÷ 100 + 1) × número-índice anterior, e o valor novo de cada parcela = valor original × (número-índice do mês ÷ número-índice da data-base). '
                'Antes de gravar, mostra a prévia por obra, cliente e parcela; depois de gravar, gera a planilha Excel das parcelas do mês seguinte.')
d.add_paragraph('Onde responder: nas linhas e células amarelas. Quando terminar, salve com "_RESPONDIDO" no fim do nome e devolva ao Celso.')

titulo(d, '1. Data-base de cada grupo do Access')
d.add_paragraph('No Access, o "índice" de cada parcela na verdade é o grupo da data-base do contrato. Hoje há 727 parcelas de clientes em aberto, em 17 grupos. '
                'O sistema descobriu o número-índice da data-base de cada grupo pelo valor atual das parcelas (o último reajuste foi feito com out/26 = 4.518,31). '
                'Confira o mês e o número de cada grupo; se estiver certo, escreva OK; se não, escreva o certo.')
tabela(d, ['Grupo', 'Nome no Access', 'Obra', 'Parcelas em aberto', 'Contratos', 'Data-base (mês)', 'Número-índice da data-base', 'Nota', 'Confere? / Correção'],
       [list(g) + [''] for g in GRUPOS], [1.3, 3.2, 1.8, 2.0, 1.8, 2.4, 3.0, 5.5, 5.5], resposta=(8,))

titulo(d, '2. Perguntas')
pergunta(d, 2, 'Quantas casas o sistema usa no número-índice que ele mesmo calcula (enquanto a FGV não publica)? Na sua tabela de 2026 está com 2 casas '
               '(nov/26 = 4.531,86). No exemplo de novembro usamos 4 casas (4.502,5477).',
         ['a) 2 casas (arredonda: 4.518,31 × 1,0030 = 4.531,86)', 'b) 4 casas', 'c) outra: ____'])
pergunta(d, 3, 'Quando a FGV publicar o número oficial (com mais casas), o sistema troca o calculado pelo oficial só para os próximos reajustes, '
               'sem mexer nas parcelas já reajustadas. Está certo?')
pergunta(d, 4, 'Quais parcelas o reajuste de dezembro atualiza? Pelo seu texto: as que vencem a partir de janeiro/2027 (inclusive as dos meses seguintes, '
               'sempre a partir do valor original). E as parcelas já vencidas e não pagas? No Access elas também são reajustadas '
               '(ex.: Marcia Cristina Guimarães, parcela 30/36 da Sala 307 Orion, vencida em 25/09/2026, está com o fator de out/26).',
         ['a) só as que vencem a partir do mês seguinte; as vencidas ficam com o valor do mês do vencimento (é o que diz o contrato, cláusula 7ª)',
          'b) todas as que não foram pagas, como o Access faz hoje'])
pergunta(d, 5, 'Arredondamento: o fator com 8 casas (ex.: 1,15559921) e o valor da parcela com 2 casas (R$ 12.276,22), como no exemplo que conferimos. Confirma?')
pergunta(d, 6, 'O grupo 54 (Opera Fev.25) tem 5 parcelas de Guilherme de Oliveira (Apto. 46, "Semestral4", parcelas 2/6 a 6/6, R$ 7.422,05) que nunca foram reajustadas '
               '(valor atual = valor original). As outras do grupo estão reajustadas. Essas 5 devem ser reajustadas?')
pergunta(d, 7, 'O grupo 41 (Maui) tem 1 parcela em aberto: Vinicius Souza Amadio, Apto. 26, "CHAVES" 1/1, vencida em 28/02/2025, valor original R$ 250.000,00 e '
               'valor atual R$ 161.089,21. Ela ainda está em aberto? Deve entrar no reajuste?')
pergunta(d, 8, 'Algumas parcelas do grupo 16 estão com um fator um pouco menor que o resto do grupo (1,19843350 em vez de 1,20262837): as parcelas Anual 3/3 da '
               'Sala 207 Orion (Aline Enadia de Souza Matos e Pedro Augusto de F. G. Ferreira, vencidas em 25/10/2026). Está certo assim?')
pergunta(d, 9, 'Troca do INCC-M pelo IGP-M depois do habite-se (contrato, cláusula 7ª b): hoje nenhuma parcela em aberto está no IGP-M. '
               'Qual empreendimento terá habite-se primeiro, e em que mês mais ou menos? (o sistema vai ter a data do habite-se por empreendimento)')
pergunta(d, 10, 'Tipo de parcela na planilha: no Access os nomes variam (Mensal, Mensais, Mensal 2, Semestral, Semestral4, Anual, "Aual", Chaves, Aporte, Entrada 2, Reserva...). '
                'Na planilha, prefere',
         ['a) o nome como está no Access', 'b) o nome arrumado (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva), mantendo o número quando houver'])
pergunta(d, 11, 'A planilha do mês seguinte: além de vencimento, tipo, nº da parcela, cliente e valor, quer também a obra/empresa e a unidade? '
                'Um arquivo só com tudo, ou um por empresa (cada empresa tem a sua carteira no Sicredi)?')
pergunta(d, 12, 'Parcelas que não sofrem reajuste (ex.: reserva, entrada já fixada): devem aparecer na planilha do mês seguinte também, com o valor fixo?')
pergunta(d, 13, 'Quem pode fazer o reajuste no sistema? (sugestão: você e o Celso; o sistema pede confirmação e registra quem fez; dá para desfazer o reajuste do mês, '
                'se ainda não houver boleto ou baixa)')
pergunta(d, 14, 'Alguma regra do reajuste que o Access faz e não está aqui? (ex.: algum cliente com índice ou regra diferente, desconto, parcela que não reajusta)')

d.save(arq)
print('OK', arq)
