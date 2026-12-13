# -*- coding: utf-8 -*-
"""
Pacote da semana de 14/12/2026 para a Renata: tudo o que está pendente com ela num lugar só
(respostas às dúvidas de 13/12, perguntas, inventário dos relatórios do Access, roteiro de teste do que é novo)
e cópias dos documentos antigos que continuam valendo.
v1.0 - 13/12/2026 - Claude, para o Celso (etapa P44, pedido do Celso: "documente tudo para a Renata em nova pasta").
Uso: python gerar_pacote_renata_14_12.py <pasta_raiz_SistemaCMJ>   (REFAZER=1 sobrescreve)
"""
import os, sys, shutil
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.section import WD_ORIENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

RAIZ = sys.argv[1]
PASTA = os.path.join(RAIZ, 'Testes_SisCMJ', '14-12-2026')
ARQ = os.path.join(PASTA, '01_LEIA_PRIMEIRO_Semana_14-12_Respostas_Perguntas_e_Testes.docx')
os.makedirs(PASTA, exist_ok=True)
if os.path.exists(ARQ) and os.environ.get('REFAZER') != '1':
    print('JA EXISTE (não sobrescrito):', ARQ); sys.exit(0)

AZUL, AMARELO = 'D9E2F3', 'FFF2CC'

def sombrear(c, cor):
    tc = c._tc.get_or_add_tcPr(); sh = OxmlElement('w:shd')
    sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), cor); tc.append(sh)

def tabela(d, cab, linhas, larguras, responder=None):
    """responder = índices das colunas que a Renata preenche (amarelo)."""
    t = d.add_table(rows=1, cols=len(cab)); t.style = 'Table Grid'
    for i, h in enumerate(cab):
        c = t.rows[0].cells[i]; c.text = h; c.paragraphs[0].runs[0].bold = True; sombrear(c, AZUL)
    for lin in linhas:
        r = t.add_row().cells
        for i, v in enumerate(lin):
            r[i].text = v
        for i in (responder or []):
            sombrear(r[i], AMARELO)
    for row in t.rows:
        for i, w in enumerate(larguras):
            row.cells[i].width = Cm(w)
            for p in row.cells[i].paragraphs:
                for run in p.runs: run.font.size = Pt(9.5)
    d.add_paragraph()

def texto(d, s, negrito=False):
    p = d.add_paragraph(); r = p.add_run(s); r.bold = negrito; return p

d = Document(); s = d.sections[0]
s.orientation = WD_ORIENT.LANDSCAPE; s.page_width, s.page_height = Cm(29.7), Cm(21)
for mg in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'): setattr(s, mg, Cm(1.5))
st = d.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(11)
p = s.footer.paragraphs[0]; p.text = 'SisCMJ – Semana de 14/12/2026 – respostas, perguntas e testes da Renata'
p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)

d.add_heading('SisCMJ – Semana de 14/12/2026: tudo o que está com você', level=1)
texto(d, 'Renata, obrigado pelo teste da versão 3.2: deu tudo OK. Para você não precisar procurar documentos em pastas antigas, '
         'juntamos aqui tudo o que está pendente com você. Os campos em AMARELO são para você responder, no próprio arquivo. '
         'Não precisa fazer tudo de uma vez: responda o que puder entre uma tarefa e outra do Access e devolva quando quiser.')
tabela(d, ['Parte', 'O que é', 'Precisa de você?'], [
    ('1', 'Respostas às suas dúvidas de 12 e 13/12 (o que sugerimos e o que vamos fazer).', 'Só ler. Se discordar, escreva na coluna amarela.'),
    ('2', 'Quatro perguntas rápidas.', 'Sim, responder.'),
    ('3', 'Lista dos relatórios do Access: marque os que você usa e quais precisam estar prontos na virada.', 'Sim, marcar (é o mais importante).'),
    ('4', 'Roteiro de teste do que é novo (relatórios e o menu Saídas).', 'Só quando o Celso avisar que a versão nova está no ar.'),
    ('5', 'Documentos que continuam valendo (cópias nesta pasta).', 'Usar quando precisar.'),
], [2, 16, 8.5])

# ---------------------------------------------------------------- 1
d.add_heading('1. Respostas às suas dúvidas', level=2)
tabela(d, ['Sua dúvida', 'O que sugerimos / o que vamos fazer', 'Concorda? Observação'], [
    ('Venda nova da Music (Antonio Adriano Couto Junior): o cliente ainda vai assinar o contrato; você lançou porque ele pagou a reserva, mas vai ter de mudar os vencimentos.',
     'Deixe a reserva lançada (ela foi paga de verdade). No lançamento das parcelas, inclua a pendência manual "Aguardando contrato": ela aparece na lista e lembra que falta acertar. '
     'Parcela sem data-base não entra no reajuste, então nada é reajustado errado. Quando ele assinar: ajuste os vencimentos na ficha (o botão "Ajustar todas" ajuda) e nos passe a data-base. '
     'No módulo de vendas (depois da virada), a venda vai nascer do contrato.', ''),
    ('Sala 207, parte do Pedro Augusto: parcela anual de 23.968,67 (venc. 25/10/2026) parcelada em 3x a partir de 25/11/2026, com os juros até o pedido também parcelados; o reajuste vale só sobre o principal.',
     'Como é raro, por enquanto fazer à mão: cancelar o saldo da parcela anual e lançar as 3 parcelas do principal (que sofrem reajuste) e, separados, os 3 valores de juros (que NÃO sofrem reajuste). '
     'Depois da virada fazemos a ferramenta "Renegociar parcela", que calcula os juros até a data e gera as parcelas novas sozinha, ligadas à parcela original (como nos sistemas grandes do mercado).', ''),
    ('Maui (processo judicial): se o advogado pedir o valor atualizado, faço o reajuste manual e altero a parcela?',
     'Não altere a parcela (ela fica fora do reajuste automático de propósito). Vamos fazer uma consulta "Valor atualizado" que calcula reajuste + juros até a data pedida, '
     'sem mudar nada, e tira um PDF para mandar ao advogado. Até lá, se ele pedir, o Celso calcula para você.', ''),
    ('Livro caixa: a coluna Conta não precisa aparecer. Ordem: Data, Documento, Complemento, Parceiro, Entrada e Saída.',
     'Vamos mudar a tela do livro caixa para essa ordem, sem a coluna Conta. (A planilha do livro já sai nessa ordem.) Veja a pergunta 1 sobre o Saldo.', ''),
    ('Orival e Vanessa (Opera): têm crédito abatendo do imóvel; o reajuste é feito sobre a parcela do contrato e o crédito abate, ou seja, há correção sobre o saldo.',
     'Hoje o sistema deixa essas parcelas FORA do reajuste (porque o crédito aparece como um pagamento parcial). Vamos corrigir: o reajuste é feito sobre o valor da parcela do contrato '
     'e o crédito continua abatendo. Para não errar, veja a pergunta 2 (um exemplo com números ajuda muito).', ''),
    ('Relação das notas fiscais recebidas no mês, que vai ao contador (Access: Relatório › + relatórios › Notas Fiscais).',
     'Vamos fazer essa tela no sistema, igual ao Access (por obra/empresa e período; nº da nota, parceiro, vencimento e valor, com o total), com PDF e envio por e-mail direto ao contador. '
     'Conferimos com o seu exemplo da Orion de novembro (total 63.134,07). Veja a pergunta 3.', ''),
    ('Relatório do centro de custo por plano de contas (Access: Relatório › Custo empresa).',
     'Vamos fazer, igual ao Access: quadros de Receitas, Despesas e Saldo (acumulado, no período, total e sem permuta) e a lista por grupo, conta e parceiro com o % de cada um. '
     'Conferimos com o seu exemplo da Orion de novembro. Veja a pergunta 4.', ''),
    ('Custo empresa fornecedor (Access: + relatórios › Custo Empresa Fornec.), que você mandou antes.',
     'Já está pronto: Financeiro › Custo por empresa/obra (código FIN-0011). Conferimos a Orion de novembro com o Access de 12/12: Anterior 6.877.460,42, no período 291.606,06 e total 7.169.066,48, '
     'iguais à sua tela. Entra na versão nova (veja a parte 4).', ''),
], [7.5, 13, 6], responder=[2])

# ---------------------------------------------------------------- 2
d.add_heading('2. Perguntas rápidas', level=2)
tabela(d, ['Nº', 'Pergunta', 'Sua resposta'], [
    ('1', 'Livro caixa: na tela, a coluna Saldo (no fim) continua? Ou basta Entrada e Saída?', ''),
    ('2', 'Orival e Vanessa: o crédito abatido é sempre o mesmo valor (não corrige) e o reajuste é sobre a parcela inteira do contrato? '
          'Pode mandar o exemplo de uma parcela com os números (valor do contrato, reajuste, crédito abatido e valor que o cliente paga)?', ''),
    ('3', 'Relação de notas fiscais: o contador recebe uma por obra ou uma por empresa? Vai impressa, em PDF ou por e-mail? Qual o e-mail do contador?', ''),
    ('4', 'Custo por plano de contas: a lista por parceiro (nome de cada fornecedor/cliente com o valor) é necessária em todos os grupos ou basta o total de cada conta?', ''),
], [1.2, 15, 10.3], responder=[2])

# ---------------------------------------------------------------- 3
d.add_heading('3. Relatórios do Access: o que você usa', level=2)
texto(d, 'Esta é a lista do menu do Access. Para cada um, marque se usa e quando, e se precisa estar pronto no dia da virada. '
         'Assim nenhum relatório importante aparece de surpresa depois. Se usar algum que não está aqui, escreva no fim.')
tabela(d, ['Menu do Access', 'Relatório', 'No SisCMJ', 'Usa? (S/N) e quando (ex.: todo mês)', 'Essencial na virada? (S/N)'], [
    ('Relatórios', 'Contas a Pagar no Período', 'Financeiro › Contas a pagar (filtros + Saídas)', '', ''),
    ('Relatórios', 'Contas a Receber no Período', 'Financeiro › Contas a receber (filtros + Saídas)', '', ''),
    ('Relatórios', 'Custos Empresa (por plano de contas)', 'Em preparação (sua dúvida de 13/12)', '', ''),
    ('Relatórios', 'Movimento Contábil', 'Financeiro › Livro caixa contábil', '', ''),
    ('Relatórios', 'Posição Parceiro', 'Parceiro › aba Movimentação', '', ''),
    ('Relatórios', 'Posição Empresa', 'Contas a pagar/receber filtrando a empresa (conferir se basta)', '', ''),
    ('+ Relatórios', 'Notas Fiscais', 'Em preparação (sua dúvida de 13/12)', '', ''),
    ('+ Relatórios', 'Custo Empresa Fornec.', 'Pronto: Custo por empresa/obra (FIN-0011), na versão nova', '', ''),
    ('Extratos', 'Contas Financeira', 'Bancos › Extrato e saldos', '', ''),
    ('Extratos', 'Contas Parceiro', 'Parceiro › aba Movimentação', '', ''),
    ('Extratos', 'Contas Empresa', 'Ainda não (diga se precisa)', '', ''),
    ('Controle de Imóveis', 'Posição da Venda dos Imóveis', 'Módulo de vendas (depois da virada)', '', ''),
    ('Controle de Imóveis', 'Posição do Pagto dos Compradores', 'Módulo de vendas (depois da virada)', '', ''),
    ('Controle de Imóveis', 'Reajusta Parcelas do Imóvel Disponível', 'Módulo de vendas (depois da virada)', '', ''),
    ('Outro (escreva)', '', '', '', ''),
    ('Outro (escreva)', '', '', '', ''),
], [3.5, 6, 7.5, 5.5, 4], responder=[3, 4])

# ---------------------------------------------------------------- 4
d.add_heading('4. Roteiro de teste do que é novo (quando o Celso avisar que a versão nova está no ar)', level=2)
texto(d, 'A versão nova só vai para o servidor quando o Celso avisar. Até lá, continue usando o teste como está (versão 3.2). '
         'Quando ela entrar, faça os itens abaixo e escreva OK ou o que aconteceu, com o código da tela.')
tabela(d, ['Nº', 'O que fazer e o que conferir', 'Deu certo? Observação'], [
    ('4.1', 'Financeiro › Custo por empresa/obra (FIN-0011): obra "67 - Orion", mês 11/2026, Mostrar. Compare com o "Custo Empresa Fornec." do Access: Anterior, No período, Total e as linhas.', ''),
    ('4.2', 'Na mesma tela, aba Sintético (por conta do plano): confira os totais de alguns grupos.', ''),
    ('4.3', 'Menu "Saídas ▾" (no alto das telas de lista): na tela de custo, Imprimir, Baixar PDF e Baixar Excel. Abra o Excel e veja que os números somam.', ''),
    ('4.4', 'Saídas › Enviar por e-mail: escolha um destinatário na lista e envie. No teste, o e-mail vai só para os endereços de teste (não chega ao contador de verdade).', ''),
    ('4.5', 'Contas a pagar: filtre um centro de custo e um mês e use Saídas › Baixar Excel (antes era o "Exportar Excel").', ''),
    ('4.6', 'Em preparação (entram depois, avisamos): custo por plano de contas com receitas (Orion nov/2026), relação de notas fiscais (Orion nov/2026 = 63.134,07), '
            'colunas novas do livro caixa e o reajuste do Orival e da Vanessa.', ''),
    ('4.7', 'Anote qualquer outra coisa que encontrar, com o código da tela (ou use o arquivo 02_Anotacoes_de_Achados).', ''),
], [1.2, 17.5, 7.8], responder=[2])

# ---------------------------------------------------------------- 5
d.add_heading('5. Documentos que continuam valendo (cópias nesta pasta)', level=2)
tabela(d, ['Arquivo', 'Para que serve'], [
    ('02_Anotacoes_de_Achados.docx', 'Anotar na hora qualquer erro, dúvida ou pedido (com a tela e a urgência). Mande quando quiser.'),
    ('03_Criterios_de_Aprovacao_da_Virada.docx', 'A lista do que precisa estar OK para deixar o Access. Vai ser preenchida juntos antes da virada.'),
    ('04_Guia_da_Renata_Virada_CMJ.docx', 'O que você faz ou confere no dia da virada.'),
], [9, 17.5])
texto(d, 'O questionário de impressões e os questionários das ocorrências, do reajuste, do livro caixa e do caixa de obra já foram respondidos: não precisa mexer neles.')

d.save(ARQ); print('OK', ARQ)

# cópias dos documentos que continuam valendo (nomes na sequência de uso)
copias = [
    (os.path.join(RAIZ, 'Testes_SisCMJ', '30-11-2026', '03_Anotacoes_de_Achados.docx'), '02_Anotacoes_de_Achados.docx'),
    (os.path.join(RAIZ, 'Testes_SisCMJ', '30-11-2026', '05_Criterios_de_Aprovacao_da_Virada.docx'), '03_Criterios_de_Aprovacao_da_Virada.docx'),
    (os.path.join(RAIZ, 'CashBookCMJ', 'Virada', 'Guia_da_Renata_Virada_CMJ.docx'), '04_Guia_da_Renata_Virada_CMJ.docx'),
]
for origem, nome in copias:
    destino = os.path.join(PASTA, nome)
    if os.path.exists(origem) and (not os.path.exists(destino) or os.environ.get('REFAZER') == '1'):
        shutil.copyfile(origem, destino); print('copiado', nome)
