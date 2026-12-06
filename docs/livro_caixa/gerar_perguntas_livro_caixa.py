# -*- coding: utf-8 -*-
"""
Gera o questionário do livro caixa contábil (P33b) para a Renata, na pasta
CashBookCMJ\\Livro_Caixa (separada dos outros documentos).
v1.0 - 06/12/2026 - Claude, para o Celso.
Números das consultas no SISTEMACMJ_LOCAL (migração do Access de 28/11/2026).
Uso: python gerar_perguntas_livro_caixa.py <pasta_raiz_SistemaCMJ>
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
PASTA = os.path.join(RAIZ, 'CashBookCMJ', 'Livro_Caixa')
NOME = os.environ.get('NOME_DOC', 'Perguntas_Livro_Caixa_CMJ_P33b.docx')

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


EMPRESAS = ['Construtora Marcilio Judice', 'Holding Judice e Filhos', 'Ilha das Galès', 'La Sante', 'Villagio Allegro',
            'Res. Square', 'Maui', 'Orion', 'Opera', 'Music']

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
p = s.footer.paragraphs[0]; p.text = 'SisCMJ – Livro caixa contábil – perguntas para a CMJ – 06/12/2026'
p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)

d.add_heading('Livro caixa contábil do mês: perguntas antes de publicar', level=1)
d.add_paragraph('Renata, o "livro caixa" contábil que você pediu em "Pedidos CMJ/Renata 06_12_2026" está sendo feito no SisCMJ: '
                'para cada empresa, o saldo anterior, as entradas, as saídas e o saldo final do mês, com uma linha por pagamento ou recebimento, '
                'numa planilha Excel para a contabilidade, e o registro de cada entrega (data e hora, quem enviou, quem recebeu ou o e-mail).')
d.add_paragraph('Como o SisCMJ vai fazer, até você responder: igual ao relatório "Extrato Movimento Contábil" do Access, ou seja, só os lançamentos marcados '
                'com integração contábil, pela data do pagamento, mais as transferências do "Caixa contábil" (os antigos créditos e débitos soltos). '
                'Existe também a opção de mostrar tudo o que passou em cada banco e caixa (o saldo bate com o extrato do banco); '
                'a escolha fica num parâmetro e pode ser trocada depois.')
d.add_paragraph('Onde responder: nas linhas "Resposta" e nas células amarelas. Quando terminar, salve com "_RESPONDIDO" no fim do nome e devolva ao Celso.')

titulo(d, '1. Empresas que vão para a contabilidade')
d.add_paragraph('Marque quais empresas têm livro caixa entregue ao contador e se é o mesmo contador para todas.')
tabela(d, ['Empresa', 'Vai para a contabilidade? (S/N)', 'Contador / escritório', 'E-mail do contador'],
       [[e, '', '', ''] for e in EMPRESAS], [7.0, 4.5, 7.0, 7.5], resposta=(1, 2, 3))

titulo(d, '2. Perguntas')
pergunta(d, 2, 'O que vai para o contador? Hoje o Access só mostra os lançamentos marcados com integração. Exemplo de Orion em outubro/2026: '
               'pelo Sicredi Orion passaram R$ 937 mil de entradas, mas só R$ 469 mil estão marcados como integrados.',
         ['a) só os integrados, como o Access (padrão de hoje)',
          'b) tudo o que passou nos bancos e caixas da empresa (o saldo do livro bate com o extrato do banco)'])
pergunta(d, 3, 'Lançamentos "só contábil": no Access, a maioria deles não tem data de pagamento e por isso nunca aparece no Extrato Movimento Contábil '
               '(em 2026 são 185 lançamentos, R$ 1,92 milhão; em Orion, outubro/2026, são 6, R$ 57.746,49). Na migração eles ganharam a data do movimento. '
               'Devem aparecer no livro?',
         ['a) sim, pela data do movimento', 'b) não, ficam fora do livro', 'c) só os que tiverem data de pagamento'])
pergunta(d, 4, 'No Access, o pagamento em lote aparece no extrato contábil com os títulos (saídas) e um crédito de contrapartida do mesmo valor, '
               'e o saldo não muda. No SisCMJ cada título do lote aparece como saída da conta que pagou. Está certo assim para o contador?')
pergunta(d, 5, 'A planilha: um arquivo por empresa, ou um arquivo só com uma aba por empresa (mais uma aba de resumo)?')
pergunta(d, 6, 'Dentro de cada empresa, quer as linhas separadas por conta (Sicredi, Caixa, Caixa contábil...), cada uma com o seu saldo, '
               'ou todas juntas em ordem de data, com a coluna da conta e o saldo da empresa? (o resumo por conta vem sempre)')
pergunta(d, 7, 'Colunas da planilha. As do Access são: data, documento, nota fiscal, parceiro, histórico, complemento, plano de contas, débito, crédito. '
               'O SisCMJ acrescenta: conta (banco/caixa), centro de custo, nº da parcela e saldo. Quer tirar ou acrescentar alguma?')
pergunta(d, 8, 'O contador tem um código próprio para cada conta do plano (ex.: "3.1.02.005") ou para cada banco? Se tiver, o sistema pode levar esse código na planilha '
               '(o campo já existe no plano de contas e na conta bancária, hoje vazio).')
pergunta(d, 9, 'Saldo de abertura: com qual saldo o livro de cada empresa deve começar? O contador tem o saldo de caixa e bancos de cada empresa numa data '
               '(ex.: 31/12/2025, ou o dia da virada para o SisCMJ)? Sem isso, o sistema soma desde 2022, e o saldo não é o do contador.')
pergunta(d, 10, 'Entrega: você envia a planilha pelo próprio sistema (e-mail para o contador, com o registro automático) ou envia por fora '
                'e só registra no sistema? Até que dia do mês seguinte o contador precisa receber?')
pergunta(d, 11, 'Transferências entre contas da mesma empresa (ex.: do banco para o caixa) devem aparecer no livro?')
pergunta(d, 12, 'Além do livro caixa, o contador pede mais alguma coisa todo mês (extratos do banco, comprovantes, notas fiscais, folha)? '
                '(vai para o fechamento contábil, que vem logo depois)')
pergunta(d, 13, 'Alguma regra do Extrato Movimento Contábil do Access que não está aqui?')

d.save(arq)
print('OK', arq)
