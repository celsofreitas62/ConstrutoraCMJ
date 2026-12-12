# -*- coding: utf-8 -*-
"""
Roteiro de teste da versão 3.2 para a Renata (só o que mudou e o que ficou sem testar na 3.1).
v1.0 - 12/12/2026 - Claude, para o Celso (etapa P02g, módulo M5).
Uso: python gerar_roteiro_3_2.py <pasta_raiz_SistemaCMJ>   (REFAZER=1 sobrescreve)
"""
import os, sys
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.section import WD_ORIENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

RAIZ = sys.argv[1]
PASTA = os.path.join(RAIZ, 'Testes_SisCMJ', '12-12-2026')
ARQ = os.path.join(PASTA, '01_Roteiro_Teste_Versao_3.2.docx')
os.makedirs(PASTA, exist_ok=True)
if os.path.exists(ARQ) and os.environ.get('REFAZER') != '1':
    print('JA EXISTE (não sobrescrito):', ARQ); sys.exit(0)

def sombrear(c, cor):
    tc = c._tc.get_or_add_tcPr(); sh = OxmlElement('w:shd')
    sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), cor); tc.append(sh)

def bloco(d, titulo, linhas):
    d.add_heading(titulo, level=2)
    t = d.add_table(rows=1, cols=3); t.style = 'Table Grid'
    for i, h in enumerate(['Nº', 'O que fazer e o que conferir', 'Deu certo? Observação']):
        c = t.rows[0].cells[i]; c.text = h; c.paragraphs[0].runs[0].bold = True; sombrear(c, 'D9E2F3')
    for n, txt in linhas:
        r = t.add_row().cells; r[0].text = n; r[1].text = txt; sombrear(r[2], 'FFF2CC')
    for row in t.rows:
        for i, w in enumerate([1.2, 17.5, 7.5]):
            row.cells[i].width = Cm(w)
            for p in row.cells[i].paragraphs:
                for run in p.runs: run.font.size = Pt(9.5)

d = Document(); s = d.sections[0]
s.orientation = WD_ORIENT.LANDSCAPE; s.page_width, s.page_height = Cm(29.7), Cm(21)
for mg in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'): setattr(s, mg, Cm(1.5))
st = d.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(11)
p = s.footer.paragraphs[0]; p.text = 'SisCMJ – Roteiro de teste da versão 3.2 – 12/12/2026'
p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)

d.add_heading('SisCMJ – Roteiro de teste da versão 3.2', level=1)
d.add_paragraph('Renata, o banco de teste foi carregado de novo com o Access de 12/12/2026, já com as correções do seu teste da 3.1. '
                'O que você lançou no teste anterior não está mais lá. Você recebe uma senha provisória do Celso. '
                'Na coluna da direita escreva "OK" ou o que aconteceu, com o código da tela (ex.: FIN-0008).')

bloco(d, '1. Ocorrências mensais (refazer os itens 3.1 a 3.4 da 3.1)', [
    ('1.1', 'Financeiro › Ocorrências mensais: agora a lista vem do Access (132 ativas). Confira aluguel, salários, impostos…: valor, dia e conta do plano.'),
    ('1.2', 'Abra uma ocorrência e veja a prévia dos próximos meses.'),
    ('1.3', 'Na tela inicial (Agenda financeira), marque "Incluir projeção" (ao lado do Buscar): os meses ainda não lançados aparecem em roxo.'),
])
bloco(d, '2. Reajuste das parcelas (refazer os itens 4.3 a 4.5)', [
    ('2.1', 'Financeiro › Reajuste: faça a prévia de DEZEMBRO com o índice de NOVEMBRO (a regra mudou para dezembro, como você pediu). Confira 3 a 5 parcelas com a sua conta.'),
    ('2.2', 'Grave o reajuste, baixe a planilha e depois desfaça com "Reajustes feitos" › Desfazer, com o motivo.'),
    ('2.3', 'Confira que a parcela do Maui (processo judicial) não entra.'),
    ('2.4', 'PERGUNTA: a venda nova da Music (Antonio Adriano Couto Junior) veio do Access sem data-base e sem a marcação "sofre reajuste". Ela sofre reajuste? Qual a data-base?'),
])
bloco(d, '3. Livro caixa contábil', [
    ('3.1', 'Outubro/2026: o livro começa com o saldo de 31/10 que você mandou (Construtora 1.259.769,69; Holding 178.210,07; Orion 1.993.227,48; Opera 1.709.872,97).'),
    ('3.2', 'Novembro/2026: compare com o Access, empresa por empresa. As contrapartidas dos pagamentos pelo banco ("Pgto Efetuado – ORION Sicredi") agora aparecem. O saldo final de novembro deve ser igual ao do Access.'),
    ('3.3', 'Baixe a planilha de novembro: confira as colunas e que o crédito dos pagamentos pelo banco está lá.'),
    ('3.4', 'Faça um pagamento novo (data de hoje) com cheque de uma conta de OUTRA empresa e "Não integra": no livro deve aparecer "Suprimento de caixa" na empresa da conta do cheque, sem o nome do parceiro.'),
])
bloco(d, '4. Ficha da conta a pagar e a receber', [
    ('4.1', 'Campo novo "Contabilidade": Integra, Só contábil ou Não integra. Inclua uma despesa de cada jeito.'),
    ('4.2', 'Na aba Parcelas, ponha um vencimento num sábado ou feriado: deve aparecer "Cai em sábado. Usar dd/mm" e o botão "Ajustar todas".'),
])
bloco(d, '5. Anexos e o que mais quiser', [
    ('5.1', 'Anexe o mesmo PDF do contrato que deu erro (Eduardo Schmidt Bachin, aba Anexos). Agora deve funcionar.'),
    ('5.2', 'Anexe o relatório do banco num recebimento.'),
    ('5.3', 'Anote aqui qualquer outra coisa que encontrar, com o código da tela.'),
])
d.save(ARQ); print('OK', ARQ)
