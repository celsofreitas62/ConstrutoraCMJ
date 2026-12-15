# -*- coding: utf-8 -*-
"""
Pacote da Renata para o teste da versão 3.4 (versão da virada), pasta Testes_SisCMJ/15-12-2026:
01 roteiro de teste da 3.4, 02 achados e sugestões, 03 o que ainda falta de essencial para a virada,
e cópias dos critérios de aprovação e do guia da virada.
v1.0 - 15/12/2026 - Claude, para o Celso (etapa P44, módulo V3).
Uso: python gerar_pacote_renata_15_12.py <pasta_raiz_SistemaCMJ>   (REFAZER=1 sobrescreve)
"""
import os, sys, shutil
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.section import WD_ORIENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

RAIZ = sys.argv[1]
PASTA = os.path.join(RAIZ, 'Testes_SisCMJ', '15-12-2026')
os.makedirs(PASTA, exist_ok=True)
AZUL, AMARELO, VERDE = 'D9E2F3', 'FFF2CC', 'E2EFDA'

def sombrear(c, cor):
    tc = c._tc.get_or_add_tcPr(); sh = OxmlElement('w:shd')
    sh.set(qn('w:val'), 'clear'); sh.set(qn('w:color'), 'auto'); sh.set(qn('w:fill'), cor); tc.append(sh)

def novo(rodape):
    d = Document(); s = d.sections[0]
    s.orientation = WD_ORIENT.LANDSCAPE; s.page_width, s.page_height = Cm(29.7), Cm(21)
    for mg in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'): setattr(s, mg, Cm(1.5))
    st = d.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(11)
    p = s.footer.paragraphs[0]; p.text = rodape
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)
    return d

def tabela(d, cab, linhas, larguras, responder=None, cores=None):
    t = d.add_table(rows=1, cols=len(cab)); t.style = 'Table Grid'
    for i, h in enumerate(cab):
        c = t.rows[0].cells[i]; c.text = h; c.paragraphs[0].runs[0].bold = True; sombrear(c, AZUL)
    for k, lin in enumerate(linhas):
        r = t.add_row().cells
        for i, v in enumerate(lin): r[i].text = v
        for i in (responder or []): sombrear(r[i], AMARELO)
        if cores and cores[k]:
            for i, cor in cores[k].items(): sombrear(r[i], cor)
    for row in t.rows:
        for i, w in enumerate(larguras):
            row.cells[i].width = Cm(w)
            for p in row.cells[i].paragraphs:
                for run in p.runs: run.font.size = Pt(9.5)
    d.add_paragraph()

def salvar(d, nome):
    arq = os.path.join(PASTA, nome)
    if os.path.exists(arq) and os.environ.get('REFAZER') != '1':
        print('JA EXISTE (não sobrescrito):', arq); return
    d.save(arq); print('OK', arq)

# =========================================================== 01 roteiro
d = novo('SisCMJ – Roteiro de teste da versão 3.4 (versão da virada) – 15/12/2026')
d.add_heading('SisCMJ – Roteiro de teste da versão 3.4 (a versão da virada)', level=1)
d.add_paragraph('Renata, esta é a versão que vai ser usada no dia da virada: o seu teste dela é a última aprovação antes de deixar o Access. '
                'O banco de teste foi carregado de novo com o Access de 12/12/2026 (o que você lançou no teste anterior não está mais lá) e você recebe '
                'uma senha provisória do Celso. Ela já traz tudo o que você pediu em 13 e 14/12. '
                'Na coluna amarela escreva "OK" ou o que aconteceu, com o código da tela (ex.: FIN-0011). Achados e sugestões vão no arquivo 02.')

def bloco(titulo, linhas):
    d.add_heading(titulo, level=2)
    tabela(d, ['Nº', 'O que fazer e o que conferir', 'Deu certo? Observação'], linhas, [1.2, 17.5, 7.8], responder=[2])

bloco('1. Entrada no sistema', [
    ('1.1', 'Troca da senha provisória: as regras da senha aparecem abaixo dos campos e vão ficando verdes enquanto você digita. Teste também "Mostrar as senhas digitadas".'),
    ('1.2', 'Depois de entrar: o aviso "O que há de novo" mostra as versões 3.4 e 3.3. Leia e clique em Entendi. No topo deve aparecer v3.4 e a faixa AMBIENTE DE TESTE.'),
])
bloco('2. Seu achado 01: lançamentos "só contábil" fora das listas', [
    ('2.1', 'Financeiro › Contas a receber (FIN-0003), filtro de parcelas quitadas: a parcela lançada só contábil NÃO aparece mais.'),
    ('2.2', 'No filtro novo "Só contábil", escolha "Mostrar também": ela aparece com a etiqueta "só contábil". Em "Só os só contábil", aparecem só elas.'),
    ('2.3', 'Ficha de um cliente › aba Movimentação (o extrato do parceiro): os só contábil não entram. No livro caixa contábil eles continuam.'),
])
bloco('3. Livro caixa contábil (FIN-0008)', [
    ('3.1', 'Colunas na ordem que você pediu: Data, Documento, Complemento, Parceiro, Entrada, Saída e Saldo. A conta, o plano e o centro ficam em letra menor embaixo do complemento.'),
    ('3.2', 'Orion, novembro/2026: saldo final 2.150.326,47 (31/10: 1.993.227,48 + novembro 157.098,99), igual ao Access. Baixe a planilha (Saídas › Baixar Excel).'),
])
bloco('4. Custo por empresa/obra (FIN-0011) – novo desde a versão que está no ar', [
    ('4.1', 'Obra "67 - Orion", mês 11/2026, Mostrar. Compare com o "Custo Empresa Fornec." do Access: Anterior 6.877.460,42, No período 291.606,06, Total 7.169.066,48 e as linhas.'),
    ('4.2', 'Aba Sintético (por conta do plano): confira os totais de alguns grupos.'),
    ('4.3', 'Aba "Receitas e despesas (por plano)", o "Custos Empresa" do Access: Receitas 9.447.244,65 / 207.984,15 / 9.655.228,80; Despesas 6.877.460,42 / 291.606,06 / 7.169.066,48; '
            'Saldo 2.569.784,22 / -83.621,91 / 2.486.162,31 (acumulado / no período / total). As permutas aparecem à parte e fora do total, como no Access. Marque e desmarque "Mostrar parceiros".'),
])
bloco('5. Notas fiscais recebidas (FIN-0012) – novo', [
    ('5.1', 'Financeiro › Notas fiscais recebidas: Orion, novembro/2026: 27 notas, total R$ 63.134,07 (o seu exemplo do Access).'),
    ('5.2', 'Saídas › Imprimir e Baixar PDF: é a relação que vai ao contador (você disse que vai impressa).'),
])
bloco('6. Menu Saídas (em todas as listas)', [
    ('6.1', 'Em Contas a pagar, filtre um centro de custo e um mês e use Saídas › Imprimir, Baixar PDF e Baixar Excel. Abra o Excel e veja que os números somam.'),
    ('6.2', 'Saídas › Enviar por e-mail: escolha um destinatário. No teste o e-mail vai só para os endereços de teste (não chega a ninguém de fora).'),
])
bloco('7. Valor atualizado da parcela (para o advogado do Maui)', [
    ('7.1', 'Abra a conta a receber das chaves do apto. 26 do Maui (vencimento 28/02/2025, R$ 161.089,21) e clique no botão "Valor atualizado" (FIN-0013).'),
    ('7.2', 'Sem índice cadastrado desde a data-base, a tela avisa e calcula só multa e juros. Teste "Corrigir a partir de" 12/2025 e mude a multa e os juros só para o cálculo.'),
    ('7.3', 'Baixe o PDF. Confira que nada mudou na parcela (é só simulação).'),
])
bloco('8. Reajuste com crédito abatido (Orival e Vanessa, Opera)', [
    ('8.1', 'Financeiro › Reajuste: prévia de dezembro com o INCC-M de novembro. As parcelas do Orival (apto. 2, parcela 23) e da Vanessa (apto. 16, parcela 5) agora aparecem: o valor do contrato é reajustado e o crédito continua abatendo.'),
    ('8.2', 'Se tiver a parcela do exemplo que você mandou (parcela 32: 10.416,69 × 1,0682 = 11.126,95, crédito 6.443,73, cliente paga 4.683,22), confira com os seus números.'),
    ('8.3', 'Se gravar o reajuste para testar, desfaça depois em "Reajustes feitos" › Desfazer, com o motivo.'),
])
bloco('9. Conferências de sempre', [
    ('9.1', 'Financeiro › Ocorrências mensais: 132 ativas.'),
    ('9.2', 'Anexe um PDF num parceiro e num lançamento.'),
    ('9.3', 'Na tela de casos da migração aparece 1 caso, o V:13514 (chaves da Loja 3 da Orion). É esperado: esta cópia do Access é de 12/12 e você corrigiu no Access em 15/12. Na virada ele some. Não precisa mexer.'),
    ('9.4', 'Use o sistema no seu dia a dia de teste como se fosse o oficial e anote tudo no arquivo 02.'),
])
salvar(d, '01_Roteiro_Teste_Versao_3.4.docx')

# =========================================================== 02 achados e sugestões
d = novo('SisCMJ – Achados e sugestões do teste da versão 3.4')
d.add_heading('SisCMJ – Achados e sugestões (teste da versão 3.4)', level=1)
d.add_paragraph('Anote aqui, na hora, tudo o que achar: erro, dúvida, coisa confusa ou sugestão de melhoria. '
                'Tipo: E = erro, D = dúvida, S = sugestão ou pedido. Urgência: A = alta (impede o trabalho ou impede a virada), M = média, B = baixa. '
                'A última coluna é a resposta do Celso/Claude. Se preferir, tire dúvidas direto com o Claude na conversa (o Celso avisa).')
linhas = [('01', '14/12/2026', 'FIN-0003', 'Filtro por parcelas quitadas', 'Apareceu parcela que foi lançada só contábil. Não entra no "extrato" do cliente.', 'E', 'A',
           'RESOLVIDO na 3.4: os só contábil saíram das listas e da movimentação do parceiro; filtro "Só contábil" para vê-los (roteiro, bloco 2).')]
linhas += [('%02d' % n, '', '', '', '', '', '', '') for n in range(2, 31)]
cores = [{7: VERDE}] + [None] * 29
tabela(d, ['Nº', 'Data', 'Tela (código)', 'O que fiz / sugestão', 'O que aconteceu', 'Tipo (E/D/S)', 'Urg. (A/M/B)', 'Resposta do Celso / Claude'],
       linhas, [1, 2.2, 2.3, 5, 6.5, 1.6, 1.6, 6.5], responder=[1, 2, 3, 4, 5, 6], cores=cores)
salvar(d, '02_Achados_e_Sugestoes.docx')

# =========================================================== 03 o que falta para a virada
d = novo('SisCMJ – O que ainda falta de essencial para a virada – 15/12/2026')
d.add_heading('SisCMJ – O que ainda falta de essencial para a virada', level=1)
d.add_paragraph('Situação em 15/12/2026. Em verde, o que já está pronto; em amarelo, o que ainda precisa ser feito ou conferido antes de deixar o Access. '
                'A decisão final segue os Critérios de aprovação da virada (arquivo 04). A coluna "Observação" é para você.')
d.add_heading('Já pronto', level=2)
prontos = [
    ('Migração do Access', 'Ensaio limpo da 3.4 com o Access de 12/12: títulos a pagar e a receber de todos os anos iguais ao Access (diferença 0), livro caixa de novembro e dezembro igual nas 5 empresas, custo, receitas e notas fiscais iguais em todas as obras.', 'Celso + Claude'),
    ('Casos da migração', 'Todos resolvidos. O último (V:13514, chaves da Loja 3 da Orion) você corrigiu no Access em 15/12.', 'Renata'),
    ('Saldo devedor por contrato', '136 contratos conferidos com o Access; só os 2 abatimentos combinados (Orival e Vanessa) diferem, como esperado.', 'Claude'),
    ('Relatórios essenciais', 'Contas a pagar/receber, Posição Parceiro (aba Movimentação), Posição Empresa (contas a pagar/receber filtrando a empresa, você confirmou que atende), livro caixa, custo por empresa/obra, custo por plano com receitas e notas fiscais recebidas.', 'Renata'),
    ('Seus pedidos de 13 e 14/12', 'Achado 01 (só contábil), colunas do livro caixa, reajuste com crédito abatido, notas fiscais, custo por plano, valor atualizado do Maui, telas de senha: todos na 3.4.', 'Claude'),
    ('Roteiro do dia da virada', 'Pronto e aprovado pelo Celso, com o script que liga o sistema oficial e o plano de volta.', 'Celso'),
]
tabela(d, ['Item', 'Situação', 'Quem'], prontos, [4.5, 18, 4], cores=[{0: VERDE, 1: VERDE, 2: VERDE}] * len(prontos))
d.add_heading('Ainda falta (essencial antes da virada)', level=2)
falta = [
    ('1', 'Testar a 3.4 com o roteiro (arquivo 01) e aprovar. Achados de urgência alta resolvidos.', 'Renata', ''),
    ('2', 'Amostra de 10 clientes com imóvel: parcelas, vencimentos e valores iguais ao Access (critério 2).', 'Renata', ''),
    ('3', 'Amostra de 10 fornecedores: contas em aberto iguais ao Access (critério 3).', 'Renata', ''),
    ('4', 'Cadastros principais conferidos: empresas, centros de custo, plano de contas e contas bancárias (critério 4).', 'Renata', ''),
    ('5', 'Usuários: um para cada pessoa (você, a funcionária auxiliar, os proprietários que forem usar) e orientação da funcionária auxiliar (critérios 10 e 16).', 'Renata', ''),
    ('6', 'E-mail do contador para o grupo CONTABILIDADE e quem recebe os avisos do sistema.', 'Renata', ''),
    ('7', 'Data da virada combinada (de preferência sexta à tarde ou sábado, logo depois de um fechamento de mês) e último dia de lançamentos no Access.', 'Proprietários + Renata + Celso', ''),
    ('8', 'No dia: saldo de cada conta bancária e de cada caixa conforme o extrato (critério 6).', 'Renata', ''),
    ('9', 'Índice INCC-M cadastrado até o mês da virada.', 'Renata', ''),
    ('10', 'Servidor: e-mail testado, backup diário com uma restauração de teste, cópia na nuvem, senha do Windows e nobreak (critérios 12 a 15).', 'Celso', ''),
    ('11', 'Critérios de aprovação assinados (arquivo 04).', 'Proprietários + Renata + Celso', ''),
]
tabela(d, ['Nº', 'O que falta', 'Quem', 'Observação'], falta, [1.2, 15.5, 4.5, 5.3], responder=[3])
d.add_heading('Fica para depois da virada (não impede)', level=2)
depois = [
    ('Módulo de Venda de Imóveis', 'Com os relatórios de Controle de Imóveis (Posição da Venda dos Imóveis, Posição do Pagto dos Compradores, Reajusta Parcelas do Imóvel Disponível), como você decidiu em 14/12.'),
    ('Renegociar parcela', 'Ferramenta que calcula os juros e gera as parcelas novas ligadas à original (caso da Sala 207). Até lá, à mão.'),
    ('Envio programado de relatórios', 'Mandar um relatório sozinho por e-mail todo mês (P43).'),
]
tabela(d, ['O quê', 'Observação'], depois, [6, 20.5])
salvar(d, '03_O_que_falta_para_a_virada.docx')

# cópias dos documentos que continuam valendo
copias = [
    (os.path.join(RAIZ, 'Testes_SisCMJ', '14-12-2026', '03_Criterios_de_Aprovacao_da_Virada.docx'), '04_Criterios_de_Aprovacao_da_Virada.docx'),
    (os.path.join(RAIZ, 'Testes_SisCMJ', '14-12-2026', '04_Guia_da_Renata_Virada_CMJ.docx'), '05_Guia_da_Renata_Virada_CMJ.docx'),
]
for origem, nome in copias:
    destino = os.path.join(PASTA, nome)
    if os.path.exists(origem) and (not os.path.exists(destino) or os.environ.get('REFAZER') == '1'):
        shutil.copyfile(origem, destino); print('copiado', nome)
