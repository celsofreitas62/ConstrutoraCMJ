# -*- coding: utf-8 -*-
"""
Gera o questionário do P35 (pagamentos sem documento fiscal e caixa físico do dinheiro) para a Renata,
na pasta CashBookCMJ\\Caixa_Obra. Vai junto com os questionários do reajuste (P33a) e do livro caixa (P33b),
para ela responder os três de uma vez.
v1.0 - 07/12/2026 - Claude, para o Celso (etapa P02f1).
Uso: python gerar_perguntas_caixa_obra.py <pasta_raiz_SistemaCMJ>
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
PASTA = os.path.join(RAIZ, 'CashBookCMJ', 'Caixa_Obra')
NOME = os.environ.get('NOME_DOC', 'Perguntas_Caixa_Obra_Dinheiro_CMJ_P35.docx')

def sombrear(c, cor='D9E2F3'):
    tc = c._tc.get_or_add_tcPr(); sh = OxmlElement('w:shd')
    sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), cor); tc.append(sh)

def repetir_cabecalho(linha):
    trPr = linha._tr.get_or_add_trPr(); e = OxmlElement('w:tblHeader'); e.set(qn('w:val'), 'true'); trPr.append(e)

def tabela(d, cab, linhas, larg, resposta=()):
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
p = s.footer.paragraphs[0]; p.text = 'SisCMJ – Pagamentos sem nota fiscal e dinheiro em espécie (P35) – perguntas para a CMJ – 07/12/2026'
p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)

d.add_heading('Pagamentos sem nota fiscal e dinheiro em espécie: perguntas antes da virada', level=1)
d.add_paragraph('Renata, este é o terceiro questionário. Os três estão na pasta CashBookCMJ e podem ser respondidos juntos:')
for t in ['Reajuste das parcelas (INCC-M): CashBookCMJ\\Reajuste_INCC\\Perguntas_Reajuste_INCC_CMJ_P33a.docx (14 perguntas)',
          'Livro caixa contábil: CashBookCMJ\\Livro_Caixa\\Perguntas_Livro_Caixa_CMJ_P33b.docx (13 perguntas)',
          'Este, pagamentos sem nota fiscal e dinheiro: CashBookCMJ\\Caixa_Obra\\Perguntas_Caixa_Obra_Dinheiro_CMJ_P35.docx (14 perguntas)']:
    d.add_paragraph(t, style='List Bullet')
d.add_paragraph('Este questionário é sobre o seu pedido de 07/12/2026: (a) pagamentos de obra sem nota fiscal, pagos em cheque, que no livro caixa '
                'aparecem como "suprimento de caixa" da obra e não vão para a contabilidade; e (b) recebimentos em dinheiro, que entram no caixa '
                'físico da empresa e pagam despesas diversas, com baixa manual.')
d.add_paragraph('Como os bons sistemas de mercado fazem (para você comparar com o dia a dia da CMJ): o dinheiro em espécie fica numa "conta caixa" '
                'própria no sistema, como se fosse um banco (por exemplo "Caixa da obra Orion" ou "Caixa do escritório"). O cheque sacado para a obra '
                'é uma transferência do banco para esse caixa, não uma despesa. As despesas pagas com o dinheiro saem desse caixa, uma a uma, com o '
                'comprovante ou recibo quando houver, e só as que têm documento fiscal vão para a contabilidade. Assim o saldo do caixa no sistema '
                'tem que bater com o dinheiro que está na gaveta ou com o encarregado da obra.')
d.add_paragraph('Onde responder: nas linhas "Resposta" e nas células amarelas. Quando terminar, salve com "_RESPONDIDO" no fim do nome '
                '(nos três documentos) e devolva ao Celso.')

titulo(d, 'Parte A. Pagamentos de obra sem nota fiscal (cheque como suprimento de caixa)')
d.add_paragraph('1. Coloque de 2 a 4 exemplos reais recentes, como estão no Access (pode ser do mês passado).')
tabela(d, ['Data', 'Empresa / obra', 'Nº do cheque', 'Valor (R$)', 'Para quem foi o dinheiro', 'Em que foi gasto', 'Como está lançado no Access'],
       [['', '', '', '', '', '', ''] for _ in range(4)], [2.2, 4.0, 2.3, 2.5, 4.3, 5.0, 6.4], resposta=range(7))
d.add_paragraph()
pergunta(d, 2, 'Quem recebe o dinheiro do cheque e paga as despesas da obra (engenheiro, mestre de obras, escritório)? '
               'Essa pessoa presta contas depois (entrega recibos, notinhas, uma lista do que pagou)?')
pergunta(d, 3, 'O sistema deve registrar só o cheque ("suprimento de caixa da obra X") ou também cada despesa paga com aquele dinheiro?',
         ['a) só o cheque, como hoje (o custo da obra fica com o valor do cheque)',
          'b) o cheque e depois cada despesa (o custo da obra fica detalhado e sobra um saldo do caixa da obra a conferir)'])
pergunta(d, 4, 'No custo da obra (centro de custo), essas despesas sem nota fiscal entram em qual conta do plano de contas? '
               'Sempre a mesma (ex.: "Despesas diversas da obra") ou depende do que foi comprado?')
pergunta(d, 5, 'O suprimento para a obra é sempre em cheque, ou às vezes é saque no caixa, PIX ou transferência para alguém da obra?')
pergunta(d, 6, 'No livro caixa entregue ao contador, o cheque aparece como "suprimento de caixa" daquela obra. '
               'O contador recebe alguma coisa sobre essas despesas (recibos, lista), ou não recebe nada?')

titulo(d, 'Parte B. Recebimentos em dinheiro (caixa físico)')
d.add_paragraph('7. Coloque de 2 a 4 exemplos reais recentes: um recebimento em dinheiro e uma ou duas despesas pagas com esse dinheiro.')
tabela(d, ['Data', 'Empresa', 'Entrada ou saída', 'Cliente / fornecedor', 'Valor (R$)', 'Histórico', 'Vai para a contabilidade? (S/N)', 'Como está lançado no Access'],
       [['', '', '', '', '', '', '', ''] for _ in range(4)], [2.2, 3.2, 2.4, 4.0, 2.3, 4.6, 2.8, 5.2], resposta=range(8))
d.add_paragraph()
pergunta(d, 8, 'Com que frequência clientes pagam em dinheiro (mais ou menos quantas vezes por mês)?')
pergunta(d, 9, 'Onde o dinheiro fica guardado?',
         ['a) um caixa (cofre ou gaveta) só para todas as empresas, no escritório',
          'b) um caixa separado para cada empresa',
          'c) outro jeito (explique)'])
pergunta(d, 10, 'Quem pode pegar dinheiro do caixa para pagar uma despesa, e quem lança isso no sistema? '
                'Como decidir se a despesa vai ou não para a contabilidade (tem nota fiscal = vai)?')
pergunta(d, 11, 'O dinheiro que sobra é depositado no banco? Se sim, de quanto em quanto tempo? '
                '(no sistema o depósito vira uma transferência do caixa para o banco)')
pergunta(d, 12, 'Alguém conta o dinheiro e confere com o controle (todo dia, toda semana, no fim do mês)? '
                'O SisCMJ já tem o "Fechamento de caixa" do dia; quer usar a contagem do dinheiro físico nele?')

titulo(d, 'Parte C. Migração do Access e virada')
pergunta(d, 13, 'No Access há 3.785 créditos soltos na conta "Créditos" (por exemplo, com o histórico "Suprimento de caixa"). '
                'Eles são esses cheques para as obras e o dinheiro recebido, ou têm outros usos? Para a virada: '
                'qual é o saldo em dinheiro de cada caixa físico (e com cada obra) no dia da virada? Se não souber agora, '
                'diga só se é possível contar o dinheiro nesse dia.')
pergunta(d, 14, 'Alguma regra ou costume desse controle no Access que não está aqui?')

d.save(arq)
print('OK', arq)
