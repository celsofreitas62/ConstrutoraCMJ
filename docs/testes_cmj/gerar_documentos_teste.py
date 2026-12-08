# -*- coding: utf-8 -*-
"""
Gera os documentos do teste da CMJ (P28f) na pasta Testes_SisCMJ\<data>.
v1.1 - 30/11/2026 - Claude, para o Celso (larguras de coluna fixas; linhas altas no caderno de achados).
v1.2 - 02/12/2026 - 04i5: documento 06 = roteiro da conciliacao bancaria (versao 2.9); OFX saiu da lista do que falta.
v1.3 - 08/12/2026 - P02f4: documento 07 = roteiro de teste da versao 3.1 (Renata).
Uso: python gerar_documentos_teste.py <pasta_raiz_SistemaCMJ> <dd-mm-aaaa> [01,02,...]
Nao sobrescreve arquivo que ja exista (a Renata pode ter preenchido).
"""
import os, sys
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.section import WD_ORIENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

RAIZ = sys.argv[1]
DATA = sys.argv[2]                       # 30-11-2026
DATA_BR = DATA.replace('-', '/')
PASTA = os.path.join(RAIZ, 'Testes_SisCMJ', DATA)
VERSAO = '2.8'
ENDERECO = 'https://192.168.1.50:5443'


def novo(paisagem=False):
    d = Document()
    s = d.sections[0]
    s.page_width, s.page_height = Cm(21), Cm(29.7)
    if paisagem:
        s.orientation = WD_ORIENT.LANDSCAPE
        s.page_width, s.page_height = s.page_height, s.page_width
    for m in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'):
        setattr(s, m, Cm(1.5) if paisagem else Cm(2))
    st = d.styles['Normal']
    st.font.name = 'Calibri'
    st.font.size = Pt(11)
    st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
    p = s.footer.paragraphs[0]
    p.text = f'SisCMJ – Teste de {DATA_BR} – versão {VERSAO}'
    p.alignment = WD_ALIGN_PARAGRAPH.CENTER
    p.runs[0].font.size = Pt(8)
    p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)
    return d


def sombrear(celula, cor='D9E2F3'):
    tc = celula._tc.get_or_add_tcPr()
    sh = OxmlElement('w:shd')
    sh.set(qn('w:val'), 'clear')
    sh.set(qn('w:color'), 'auto')
    sh.set(qn('w:fill'), cor)
    tc.append(sh)


def repetir_cabecalho(linha):
    trPr = linha._tr.get_or_add_trPr()
    e = OxmlElement('w:tblHeader')
    e.set(qn('w:val'), 'true')
    trPr.append(e)


def tabela(d, cabecalho, linhas, larguras, altura=None):
    t = d.add_table(rows=1, cols=len(cabecalho))
    t.style = 'Table Grid'
    for i, c in enumerate(cabecalho):
        cel = t.rows[0].cells[i]
        cel.text = ''
        r = cel.paragraphs[0].add_run(c)
        r.bold = True
        r.font.size = Pt(10)
        sombrear(cel)
    repetir_cabecalho(t.rows[0])
    for l in linhas:
        cels = t.add_row().cells
        for i, v in enumerate(l):
            cels[i].text = ''
            r = cels[i].paragraphs[0].add_run(v)
            r.font.size = Pt(10)
    t.autofit = False
    grade = t._tbl.tblGrid
    for i, w in enumerate(larguras):
        grade.gridCol_lst[i].w = Cm(w)
        t.columns[i].width = Cm(w)
    for n, row in enumerate(t.rows):
        for i, w in enumerate(larguras):
            row.cells[i].width = Cm(w)
        if altura and n > 0:
            row.height = Cm(altura)
    d.add_paragraph()
    return t


def itens(d, lista):
    for x in lista:
        d.add_paragraph(x, style='List Bullet')


def bloco(d, titulo, passos, prefixo):
    d.add_heading(titulo, level=1)
    linhas = [(f'{prefixo}.{i}', p, '') for i, p in enumerate(passos, 1)]
    tabela(d, ['Nº', 'O que fazer e o que conferir', 'Deu certo? Observação'], linhas, [1.2, 10.3, 5.5])


def gravar(d, nome):
    caminho = os.path.join(PASTA, nome)
    if os.path.exists(caminho):
        print('JA EXISTE, mantido:', nome)
        return
    d.save(caminho)
    print('gerado:', nome)


# ---------------------------------------------------------------- 01
def primeiros_passos():
    d = novo()
    d.add_heading('SisCMJ – Primeiros passos no teste', 0)
    d.add_paragraph(f'Para: Renata. Leia este primeiro. Preparado em {DATA_BR}.')
    d.add_heading('O que é este teste', level=1)
    itens(d, [
        'O SisCMJ está instalado no servidor da CMJ em modo de TESTE. No alto de todas as telas aparece a faixa "AMBIENTE DE TESTE".',
        'O Access continua sendo o sistema oficial. Continue trabalhando nele normalmente.',
        'O que você digitar no SisCMJ durante o teste NÃO vale e será apagado no dia da troca (a "virada"). Pode errar à vontade.',
        'Vendas novas, contratos e parcelas novas: só no Access.',
        'Os dados que estão no SisCMJ vieram do Access de 28/11/2026. O que foi digitado no Access depois disso não aparece no teste.',
        'Os e-mails que o sistema mandar durante o teste vão só para a equipe de teste (Celso e o e-mail interno da CMJ), com "[TESTE]" no assunto. Nenhum cliente ou fornecedor recebe nada.',
    ])
    d.add_heading('Como entrar', level=1)
    itens(d, [
        'Pelo AnyViewer, entre no servidor da CMJ, como você já faz.',
        'Na área de trabalho do servidor, clique duas vezes no atalho "SisCMJ". Se o atalho não estiver lá, abra o navegador (Edge) e digite: ' + ENDERECO,
        'Usuário: renata. A senha provisória o Celso passa a você por telefone ou WhatsApp (nunca por escrito neste papel).',
        'A senha provisória vale por 24 horas. Na primeira entrada o sistema pede para você criar a sua senha. Guarde-a só com você.',
        'Se aparecer "senha provisória vencida" ou "usuário bloqueado", avise o Celso: ele reinicia a senha na hora.',
    ])
    d.add_heading('Como a tela funciona', level=1)
    itens(d, [
        'A tela inicial é a Agenda financeira: o que vence a pagar (D) e a receber (C) no período, e o saldo (S).',
        'O menu fica à esquerda. O botão ☰ esconde e mostra o menu. "🏠 Início" volta para a agenda.',
        'O botão "?" de cada tela abre a ajuda daquela tela. Use sempre que tiver dúvida.',
        'O botão ⚙ no alto abre as Minhas preferências: tema claro ou escuro, tamanho das letras e como a agenda abre.',
        'O número da versão no alto (v2.8) mostra as novidades de cada versão.',
        'Mensagens do sistema aparecem numa janela com o botão OK. Leia antes de clicar.',
    ])
    d.add_heading('Aviso importante sobre os saldos', level=1)
    d.add_paragraph('Os saldos das contas e o "saldo previsto" aparecem com cerca de R$ 6,7 milhões negativos. '
                    'Isso é esperado no teste: a migração trouxe o movimento do Access, mas não o saldo inicial oficial de cada conta. '
                    'Na virada, o saldo de cada conta será o do extrato do banco daquele dia, e aí os saldos ficam certos. '
                    'Durante o teste, confira os lançamentos e as parcelas, não o saldo total.')
    d.add_heading('Os documentos desta pasta, na ordem', level=1)
    tabela(d, ['Arquivo', 'Para que serve'], [
        ('01_Primeiros_Passos_LEIA_PRIMEIRO', 'Este documento: como entrar e as regras do teste.'),
        ('02_Roteiro_de_Teste_Passo_a_Passo', 'O caminho a seguir, do cadastro às baixas, em blocos. Marque OK ou anote o que aconteceu.'),
        ('03_Anotacoes_de_Achados', 'Caderno para anotar qualquer erro, dúvida ou pedido, na hora em que acontecer.'),
        ('04_Questionario_de_Impressoes', 'Para responder no fim: o que achou fácil, difícil e o que falta.'),
        ('05_Criterios_de_Aprovacao_da_Virada', 'O que a CMJ precisa conferir e aprovar antes de trocar o Access pelo SisCMJ.'),
    ], [6.5, 10.5])
    d.add_heading('Se algo der errado', level=1)
    itens(d, [
        'Anote no 03_Anotacoes_de_Achados: data e hora, tela, o que você fez e a mensagem que apareceu.',
        'Se puder, tire uma foto da tela (tecla Print Screen ou Windows + Shift + S) e guarde nesta pasta com o número do achado (ex.: achado_05.png).',
        'Se o sistema não abrir de jeito nenhum, avise o Celso.',
        'Ao final de cada dia de teste, salve os arquivos. O Celso lê esta pasta e responde na coluna "Resposta do Celso".',
    ])
    gravar(d, '01_Primeiros_Passos_LEIA_PRIMEIRO.docx')


# ---------------------------------------------------------------- 02
def roteiro():
    d = novo()
    d.add_heading('SisCMJ – Roteiro de teste passo a passo', 0)
    d.add_paragraph(f'Versão {VERSAO}. Para: Renata. Preparado em {DATA_BR}. '
                    'Siga os blocos na ordem; não precisa fazer tudo no mesmo dia. '
                    'Na coluna da direita escreva "OK" ou o que aconteceu (uma frase basta). '
                    'Problemas maiores: anote também no 03_Anotacoes_de_Achados.')
    d.add_heading('Antes de começar', level=1)
    itens(d, [
        'Confirme a faixa "AMBIENTE DE TESTE" no alto. Sem a faixa, pare e avise o Celso.',
        'Use valores pequenos e nomes fáceis de reconhecer, como "TESTE Renata", nos cadastros e lançamentos que você criar.',
        'Em qualquer tela, o "?" abre a ajuda.',
    ])
    bloco(d, '1. Primeiro acesso e configurações pessoais', [
        'Entre com o usuário renata e a senha provisória. O sistema deve pedir uma senha nova. Crie a sua e entre de novo.',
        'Confira a faixa "AMBIENTE DE TESTE" e "[TESTE]" no título da aba do navegador.',
        'Se aparecer a janela "O que há de novo", leia e clique em "Entendi". Clique depois em "v2.8", no alto, e veja a tela de Versões.',
        'Clique no ⚙ (Minhas preferências). Experimente o tema escuro e o claro, e o tamanho das letras. Deixe como achar mais confortável e grave.',
        'Nas preferências, escolha se a tela inicial abre em Lista ou em Calendário e o período (mês, semana...). Grave e volte ao Início.',
        'Clique no ☰ para esconder e mostrar o menu. Clique nos nomes do caminho acima do título de uma tela para voltar.',
    ], '1')
    bloco(d, '2. Tela inicial (Agenda financeira)', [
        'Confira a barra D (a pagar), C (a receber) e S (saldo) do mês atual.',
        'Use as setas ◀ ▶ para ir ao mês anterior e ao próximo, e o botão "Hoje" para voltar.',
        'Troque o período para Semana, Trimestre e Ano. Veja os quadros no Calendário.',
        'Clique no quadro "Em atraso": aparece só o que está vencido. Confira se reconhece as contas.',
        'No Calendário, clique num dia: abre a lista daquele dia. Clique numa linha: abre o lançamento. Use "Voltar" e confira se volta para onde estava.',
        'Na Lista, clique em "Exportar Excel" e abra o arquivo.',
    ], '2')
    bloco(d, '3. Cadastros – Parceiros (clientes, fornecedores, funcionários, corretores)', [
        'Abra Cadastros › Parceiros. Procure um cliente que você conhece pelo nome e abra a ficha. Confira nome, CPF/CNPJ, endereço, telefones e e-mails vindos do Access.',
        'Na lista, use o filtro por tipo (Cliente, Fornecedor...) e o filtro "Pendências de cadastro". Veja o que falta em cada um (ex.: e-mail, número do endereço).',
        'Corrija o cadastro de um cliente com pendência (ex.: número do endereço). Grave e confira se a pendência sumiu. (No teste a correção não vale: se for erro real, corrija também no Access.)',
        'Clique em "+ Incluir" e cadastre um fornecedor "TESTE Renata" com o CNPJ de alguma empresa conhecida: os dados devem vir sozinhos da Receita.',
        'Na mesma ficha, digite um CEP: o endereço deve vir sozinho. Complete o número.',
        'Marque mais de um tipo (ex.: Fornecedor e Cliente). Inclua um contato com a finalidade "Cobrança".',
        'Na aba Anexos, anexe um arquivo qualquer (um PDF ou foto) com data de validade. Depois exclua o anexo.',
        'Veja a aba Histórico da ficha: tudo o que você fez aparece com data e usuário.',
        'Veja a aba Movimentação de um cliente com compras: o que está em aberto, vencido e pago.',
        'No parceiro de teste, clique em "Desativar" e depois "Reativar". Depois clique em "Excluir" (vai para a lixeira).',
    ], '3')
    bloco(d, '4. Cadastros – Empresas, centros de custo, plano de contas e contas bancárias', [
        'Abra Cadastros › Empresas. Confira os dados da CMJ e das outras empresas. Veja a aba Contas bancárias e a aba Centros de custo.',
        'Abra Cadastros › Centros de custo. Confira as obras e os centros. Inclua um centro "TESTE Renata".',
        'Abra Cadastros › Plano de contas. Use a busca para achar uma conta (ex.: "energia"). Abra e feche os grupos. Confira se a estrutura está como a do Access.',
        'Abra Bancos › Contas bancárias. Confira banco, agência e conta de cada conta da CMJ.',
        'Abra Bancos › Bancos e veja a lista de bancos.',
    ], '4')
    bloco(d, '5. Configurações do sistema (olhar e experimentar)', [
        'Abra Cadastros › Tipos de parceiro. Crie um tipo novo (ex.: "Prestador de serviço") e use-o no parceiro de teste.',
        'Abra Financeiro › Tipos de pendência. Veja os tipos (Aguarda nota fiscal, Aguarda contrato...). Crie um tipo novo de teste.',
        'Abra Sistema › Parâmetros de uso. Leia os grupos (tela inicial, financeiro, pendências, baixa). Altere um parâmetro simples, grave (o sistema pode pedir o motivo) e depois use "Voltar ao padrão".',
        'Abra Sistema › Usuários e Sistema › Perfis e permissões. Só confira; não crie usuários no teste.',
        'Abra Sistema › Lixeira. Ache o parceiro de teste excluído no bloco 3 e clique em "Recuperar". Confira que ele voltou.',
        'Abra Sistema › Auditoria. Veja o histórico geral do que foi feito hoje.',
    ], '5')
    bloco(d, '6. Lançamentos – Contas a pagar', [
        'Abra Financeiro › Contas a pagar. Veja os contadores no alto (vencidas, hoje, a vencer, com pendência). Clique em cada um.',
        'Clique em "+ Incluir". Escolha o fornecedor "TESTE Renata" (a conta do plano e o centro de custo podem vir sozinhos), informe documento, valor de R$ 300,00 e gere 3 parcelas mensais. Grave.',
        'Tente incluir de novo o mesmo lançamento (mesmo fornecedor, documento e valor): o sistema deve avisar que pode ser duplicado. Leia o aviso.',
        'Use "Copiar" num lançamento: confira que copia tudo, com a data de hoje e o documento em branco.',
        'No lançamento, clique em "+ Pendência", escolha "Aguarda nota fiscal", um responsável e uma previsão. Volte à lista e veja a etiqueta de pendência. Depois resolva a pendência com uma nota.',
        'Veja as pendências automáticas (ex.: lançamento sem documento): clique em "Como resolver".',
        'Cancele um lançamento de teste (pede o motivo). Exclua outro (vai para a lixeira).',
        'Na lista, use os filtros (período, parceiro, centro de custo), salve um filtro em "Meus filtros" e use "Exportar Excel".',
    ], '6')
    bloco(d, '7. Lançamentos – Contas a receber', [
        'Abra Financeiro › Contas a receber. Procure as parcelas de um cliente que comprou imóvel e confira valores e vencimentos com o Access.',
        'Abra o lançamento: confira a referência da venda do Access (imóvel e cliente do contrato).',
        'Troque entre "visão por parcela" e "visão por lançamento".',
        'Inclua uma conta a receber de teste com 2 parcelas para o parceiro de teste.',
        'Confira as pendências de recebimento (ex.: cliente sem os dados necessários para boleto).',
    ], '7')
    bloco(d, '8. Baixas – receber e pagar', [
        'Abra um lançamento a receber vencido e, na aba Parcelas, clique em "Receber". Confira os juros e a multa sugeridos, a conta e a forma de pagamento. Grave.',
        'Receba uma parcela em parte (baixa parcial): informe um valor menor. Confira o saldo que ficou em aberto.',
        'Na lista de contas a pagar, visão por parcela, marque 2 ou 3 parcelas e clique em "Baixar marcadas".',
        'Tente dar um desconto grande: deve aparecer o aviso do limite de desconto.',
        'Na aba Baixas de um lançamento baixado, clique em "Estornar", informe o motivo e confirme. Confira que a parcela voltou a ficar em aberto.',
    ], '8')
    bloco(d, '9. Bancos – extrato, transferência e caixa', [
        'Abra Bancos › Extrato e saldos. Clique numa conta e confira o extrato do mês, linha a linha (lembre do aviso dos saldos no documento 01).',
        'Abra Bancos › Transferências e transfira R$ 10,00 entre duas contas. Confira no extrato das duas. Depois estorne.',
        'Abra Bancos › Fechamento de caixa. Escolha o caixa, informe o contado pelas cédulas e moedas e feche. Depois use "Reabrir".',
    ], '9')
    bloco(d, '10. Integrações e saídas', [
        'Consulta de CNPJ e de CEP (feitas no bloco 3): funcionaram rápido? Os dados vieram certos?',
        'Exportar para o Excel: experimente em pelo menos 3 telas (agenda, contas a pagar, extrato).',
        'Anexos: anexe a nota fiscal (PDF ou foto) num lançamento a pagar, na aba Anexos.',
        'E-mails: se chegar algum e-mail do sistema ao e-mail interno da CMJ, confira "[TESTE]" no assunto e o quadro "E-MAIL DE TESTE".',
        'Ainda NÃO estão no sistema (virão nas próximas versões): boletos do Sicredi, vendas e contratos de imóveis, relatórios em PDF. Anote se sentir falta de algo para o dia a dia.',
    ], '10')
    d.add_heading('11. Ao terminar', level=1)
    d.add_paragraph('Responda o 04_Questionario_de_Impressoes, salve todos os arquivos desta pasta e avise o Celso.')
    gravar(d, '02_Roteiro_de_Teste_Passo_a_Passo.docx')


# ---------------------------------------------------------------- 03
def achados():
    d = novo(paisagem=True)
    d.add_heading('SisCMJ – Anotações de achados do teste', 0)
    d.add_paragraph('Anote aqui, na hora, tudo o que achar: erro, dúvida, coisa confusa ou pedido. '
                    'Tipo: E = erro, D = dúvida, P = pedido ou sugestão. Urgência: A = alta (impede o trabalho), M = média, B = baixa. '
                    'A última coluna é do Celso. Se faltar linha, clique na última linha e use Inserir abaixo.')
    linhas = [(f'{i:02d}', '', '', '', '', '', '', '') for i in range(1, 31)]
    tabela(d, ['Nº', 'Data e hora', 'Tela', 'O que fiz', 'O que aconteceu', 'Tipo (E/D/P)', 'Urg. (A/M/B)', 'Resposta do Celso'],
           linhas, [1.0, 2.4, 3.2, 5.5, 5.5, 1.6, 1.5, 5.0], altura=1.2)
    gravar(d, '03_Anotacoes_de_Achados.docx')


# ---------------------------------------------------------------- 04
def questionario():
    d = novo()
    d.add_heading('SisCMJ – Questionário de impressões', 0)
    d.add_paragraph('Para: Renata. Responda no fim do teste (ou ao fim de cada semana). Nota de 1 (muito difícil) a 5 (muito fácil).')
    d.add_heading('Notas por tela', level=1)
    telas = ['Entrar e trocar a senha', 'Tela inicial (Agenda) – Lista', 'Tela inicial (Agenda) – Calendário', 'Parceiros (lista e ficha)',
             'Empresas, centros de custo e plano de contas', 'Contas bancárias', 'Contas a pagar', 'Contas a receber',
             'Pendências dos lançamentos', 'Baixa (pagar e receber)', 'Estorno', 'Transferências', 'Extrato e saldos',
             'Fechamento de caixa', 'Lixeira e histórico', 'Preferências (tema, letras)', 'Ajuda (botão ?)']
    tabela(d, ['Tela', 'Nota (1 a 5)', 'Comentário'], [(t, '', '') for t in telas], [6.5, 2.2, 8.3])
    d.add_heading('Perguntas', level=1)
    for q in ['1. Comparando com o Access, o que ficou melhor?',
              '2. O que ficou pior ou mais demorado que no Access?',
              '3. O que você usa no Access todo dia e não achou no SisCMJ?',
              '4. Alguma tela ou mensagem deixou você em dúvida sobre o que fazer? Qual?',
              '5. Os dados migrados (clientes, parcelas, fornecedores) estão certos? Achou algum valor ou data errada?',
              '6. A funcionária auxiliar conseguiria usar o sistema com este roteiro e a ajuda das telas?',
              '7. O que precisa estar pronto para a CMJ deixar o Access de vez?',
              '8. Outras observações.']:
        p = d.add_paragraph()
        p.add_run(q).bold = True
        for _ in range(3):
            d.add_paragraph('')
    gravar(d, '04_Questionario_de_Impressoes.docx')


# ---------------------------------------------------------------- 05
def criterios():
    d = novo()
    d.add_heading('SisCMJ – Critérios de aprovação da virada', 0)
    d.add_paragraph('Para: proprietários da CMJ, Renata e Celso. A "virada" é o dia em que a CMJ deixa o Access e passa a usar o SisCMJ oficialmente. '
                    'Nesse dia o banco de teste é apagado e o sistema é instalado de novo com os dados do Access daquele dia. '
                    'A virada só acontece com todos os itens abaixo marcados "Sim" (ou com a decisão registrada de seguir sem ele).')
    larg = [1.0, 10.0, 2.0, 4.0]
    cab = ['Nº', 'Critério', 'Sim / Não', 'Quem confere']
    d.add_heading('Dados migrados', level=1)
    tabela(d, cab, [
        ('1', 'Totais de contas a pagar e a receber de cada ano batem com o Access.', '', 'Celso + Renata'),
        ('2', 'Amostra de 10 clientes com imóvel: parcelas, vencimentos e valores iguais ao Access.', '', 'Renata'),
        ('3', 'Amostra de 10 fornecedores: contas em aberto iguais ao Access.', '', 'Renata'),
        ('4', 'Cadastros principais conferidos (empresas, centros de custo, plano de contas, contas bancárias).', '', 'Renata'),
        ('5', 'Casos da migração com valor em aberto resolvidos.', '', 'Celso + Renata'),
        ('6', 'Saldo inicial de cada conta = extrato do banco no dia da virada (informado pela CMJ).', '', 'CMJ'),
    ], larg)
    d.add_heading('Uso no dia a dia', level=1)
    tabela(d, cab, [
        ('7', 'Renata fez todos os blocos do roteiro de teste sem precisar de ajuda.', '', 'Renata'),
        ('8', 'Nenhum achado de urgência ALTA em aberto no 03_Anotacoes_de_Achados.', '', 'Celso'),
        ('9', 'Achados de urgência média: resolvidos ou com data combinada.', '', 'Celso + Renata'),
        ('10', 'A funcionária auxiliar recebeu orientação e tem o usuário dela.', '', 'Renata'),
        ('11', 'O que a CMJ usa todo dia no Access e ainda não está no SisCMJ foi listado e aceito (ou entregue).', '', 'Proprietários'),
    ], larg)
    d.add_heading('Servidor e segurança', level=1)
    tabela(d, cab, [
        ('12', 'E-mail do sistema funcionando (envio testado).', '', 'Celso'),
        ('13', 'Backup diário funcionando e uma restauração de teste feita.', '', 'Celso'),
        ('14', 'Cópia do backup fora do servidor (nuvem) funcionando.', '', 'Celso'),
        ('15', 'Senha no Windows do servidor e nobreak instalados (ou risco assumido por escrito pelos proprietários).', '', 'Proprietários'),
        ('16', 'Cada pessoa com usuário e senha próprios; ninguém usa o usuário de outro.', '', 'Renata'),
    ], larg)
    d.add_heading('Decisão', level=1)
    d.add_paragraph('Data combinada para a virada: ____/____/________')
    d.add_paragraph('Último dia de lançamentos no Access: ____/____/________')
    d.add_paragraph('Observações / itens aceitos sem estarem prontos:')
    for _ in range(3):
        d.add_paragraph('')
    tabela(d, ['Nome', 'Função', 'Assinatura', 'Data'], [
        ('', 'Proprietário(a) da CMJ', '', ''),
        ('', 'Renata – administradora do sistema', '', ''),
        ('Celso de Freitas', 'Desenvolvedor', '', '')],
        [5.0, 5.0, 4.5, 2.5])
    gravar(d, '05_Criterios_de_Aprovacao_da_Virada.docx')


# ---------------------------------------------------------------- 06
def conciliacao():
    """Roteiro da conciliacao pelo OFX (versao 2.9, etapa 04i5)."""
    global VERSAO
    VERSAO = '2.9'
    d = novo()
    d.add_heading('SisCMJ – Roteiro de teste da Conciliação bancária (versão 2.9)', 0)
    d.add_paragraph(f'Para: Renata. Preparado em {DATA_BR}. '
                    'A versão 2.9 traz a tela Bancos › Conciliação: o sistema lê o extrato do banco (arquivo OFX) e '
                    'compara cada linha com os pagamentos e recebimentos já lançados. '
                    'Siga os blocos na ordem; não precisa fazer tudo no mesmo dia. '
                    'Na coluna da direita escreva "OK" ou o que aconteceu. '
                    'Os achados continuam no caderno 03_Anotacoes_de_Achados da pasta 30-11-2026.')
    d.add_heading('Antes de começar', level=1)
    itens(d, [
        'Confirme no alto da tela a versão v2.9 e a faixa "AMBIENTE DE TESTE". Clique em v2.9 para ler as novidades.',
        'O Celso já deixou marcada(s) para conciliar a(s) conta(s) do Sicredi usada(s) no teste, com o parceiro padrão (o próprio banco).',
        'Use um extrato de um mês que já esteja no teste (até outubro/2026 ou o começo de novembro/2026): os dados do teste vieram do Access de 28/11/2026.',
        'Os saldos não vão bater (falta o saldo inicial oficial, como explicado no documento 01). Confira as linhas, não o saldo.',
        'Em qualquer tela, o "?" abre a ajuda. A ajuda da Conciliação explica cada botão.',
    ])
    bloco(d, '1. Baixar o extrato do banco', [
        'No internet banking do Sicredi, abra o extrato da conta, escolha o mês e salve no formato OFX (às vezes aparece como "Money" ou "OFX").',
        'Guarde o arquivo numa pasta do servidor da CMJ (por exemplo, Documentos\\Extratos). Se baixar no seu computador, peça ajuda ao Celso para copiar pelo AnyViewer.',
    ], '1')
    bloco(d, '2. Importar o extrato', [
        'Abra Bancos › Conciliação e clique em "Importar OFX". Escolha o arquivo.',
        'Na prévia, confira: a conta foi reconhecida sozinha? O período e a quantidade de linhas estão certos? Clique em Gravar.',
        'Anote os números que aparecem: quantas linhas foram conciliadas sozinhas, quantas ficaram com sugestão e quantas ficaram sem par.',
        'Importe o MESMO arquivo outra vez: o sistema deve recusar (arquivo já importado). Confira a mensagem.',
    ], '2')
    bloco(d, '3. Conferir as conciliadas sozinhas', [
        'Filtre por "Conciliadas". Abra pelo menos 5 linhas e confira se o pagamento ou recebimento ligado é mesmo aquele (valor, data, parceiro).',
        'Se alguma estiver errada, use "Desfazer" com o motivo e anote no caderno de achados.',
    ], '3')
    bloco(d, '4. Sugestões', [
        'Clique em "Aceitar as de alta confiança". Leia a lista, desmarque qualquer uma que não pareça certa e confirme.',
        'Filtre por "Com sugestão". Abra uma linha, escolha a sugestão certa e clique em Confirmar.',
        'Numa linha de liquidação de cobrança (o banco credita o total do dia), use "Procurar outros movimentos" e marque as parcelas recebidas que somam o valor da linha.',
    ], '4')
    bloco(d, '5. Lançar pela linha (tarifas, IOF, PIX avulso)', [
        'Filtre por "Sem par". Ache uma tarifa do banco e clique em "Lançar". Confira a ficha (conta do plano, centro de custo, parceiro) e grave.',
        'Abra Lançamentos › Contas a pagar e confira que a tarifa está lá, já paga. Volte à Conciliação: a linha deve estar conciliada.',
        'Abra o cartão "Regras de classificação": deve haver uma regra nova aprendida com essa tarifa.',
        'Se houver outras linhas parecidas, use "Lançar pelas regras": confira a lista e grave só as que estiverem certas.',
        'Crie uma regra à mão (por exemplo, para o IOF) e veja se ela passa a ser oferecida.',
    ], '5')
    bloco(d, '6. Ignorar, desfazer e voltar a pendente', [
        'Ignore uma linha que não deve entrar no sistema (por exemplo, aplicação automática), informando o motivo.',
        'Se aparecer uma devolução do banco (saída e volta do mesmo valor), confira que o sistema propõe ignorar as duas juntas.',
        'Use "Voltar a pendente" numa linha ignorada e "Desfazer" numa conciliada. Confira que voltaram para pendente.',
    ], '6')
    bloco(d, '7. Travas e avisos', [
        'Abra um recebimento já conciliado e tente estornar a baixa: o sistema deve impedir e pedir para desfazer a conciliação antes.',
        'Abra Bancos › Extrato e saldos: a conta que concilia deve mostrar o aviso de "sem conciliar" quando estiver atrasada.',
    ], '7')
    d.add_heading('8. Ao terminar', level=1)
    d.add_paragraph('Diga ao Celso, numa frase, se a conciliação poupa trabalho em relação ao que você faz hoje, '
                    'e salve este arquivo. Erros e pedidos vão para o caderno de achados.')
    gravar(d, '01_Roteiro_Conciliacao_Bancaria_v2.9.docx')


def versao31():
    """Roteiro de teste da versao 3.1 (etapa P02f4)."""
    global VERSAO
    VERSAO = '3.1'
    d = novo()
    d.add_heading('SisCMJ – Roteiro de teste da versão 3.1', 0)
    d.add_paragraph(f'Para: Renata. Preparado em {DATA_BR}. '
                    'A versão 3.1 traz feriados e dias úteis, ocorrências mensais, índices e reajuste das parcelas, '
                    'o livro caixa contábil, o código de cada tela e o Enter passando de campo. '
                    'Todas as telas já vêm ligadas. Siga os blocos na ordem que preferir; não precisa fazer tudo no mesmo dia. '
                    'Na coluna da direita escreva "OK" ou o que aconteceu. Os achados vão para o caderno 03_Anotacoes_de_Achados da pasta 30-11-2026.')
    d.add_heading('Antes de começar', level=1)
    itens(d, [
        'Confirme no alto da tela a versão v3.1 e a faixa "AMBIENTE DE TESTE". Clique em v3.1 para ler as novidades.',
        'Cada tela mostra um código em cinza ao lado do caminho (ex.: FIN-0008). Ao anotar um achado, escreva o código da tela.',
        'Em qualquer tela, o "?" abre a ajuda da tela.',
    ])
    bloco(d, '1. Código das telas, busca e Enter', [
        'Na busca do topo, digite fin8 e tecle Enter: deve abrir o Livro caixa contábil. Digite "reajuste": deve listar a tela do reajuste.',
        'Abra uma ficha (ex.: um parceiro) e vá preenchendo com Enter: o cursor passa de campo em campo e, no último, vai ao botão Gravar sem gravar.',
        'Se preferir o jeito antigo, desligue em ⚙ Minhas preferências › Digitação e confira que o Enter volta a gravar (depois ligue de novo, se quiser).',
    ], '1')
    bloco(d, '2. Feriados e dias úteis (Cadastros › Feriados)', [
        'Confira os feriados de 2027 (nacionais, móveis como Carnaval e Corpus Christi, e os de Poços de Caldas). Falta algum? Inclua.',
        'Abra uma conta a pagar com vencimento num sábado ou feriado e veja se o sistema avisa ou ajusta para o dia útil.',
    ], '2')
    bloco(d, '3. Ocorrências mensais (Financeiro › Ocorrências mensais)', [
        'Confira a lista: as contas que se repetem vieram do Access (aluguel, salários, impostos…)? Valor, dia e conta do plano estão certos?',
        'Abra uma ocorrência e veja a prévia dos próximos meses.',
        'A geração automática está ligada: nos próximos dias confira o e-mail do que foi lançado e se as contas aparecem em Contas a pagar.',
        'Na tela inicial, marque "Incluir projeção": os meses ainda não lançados aparecem em roxo como Projeção.',
    ], '3')
    bloco(d, '4. Índices e reajuste (Cadastros › Índices de reajuste; Financeiro › Reajuste)', [
        'Em Índices, confira a tabela do INCC-M de 2026. Use "+ Informar o mês" com a variação de novembro (se ainda não estiver) e veja o número calculado com 4 casas antes de gravar.',
        'Em Configurar índice, confira "4 casas" (não precisa mudar).',
        'Em Reajuste, faça a prévia do mês: confira 3 a 5 parcelas com a sua conta manual (valor original × índice do mês ÷ índice da data-base). Anote se algum centavo não bater.',
        'Grave o reajuste, baixe a planilha do mês seguinte (uma por empresa) e confira as colunas. Depois use "Reajustes feitos" › Desfazer, com o motivo, e veja os valores voltarem.',
        'Confira que a parcela do Maui (processo judicial) não entra no reajuste.',
    ], '4')
    bloco(d, '5. Livro caixa contábil (Financeiro › Livro caixa contábil)', [
        'Escolha outubro/2026 e Mostrar. Só as 5 empresas devem aparecer (Construtora, Holding, Orion, Opera e Music). Compare o saldo final com o Access de 31/10/2026.',
        'Veja novembro/2026: o que são as transferências do "Caixa contábil"? Anote o que não fizer sentido.',
        'Baixe a planilha: vem um arquivo por empresa com Data pagamento, Histórico, Número documento, Complemento, Parceiro, Valor débito e Valor crédito.',
        'Faça um pagamento novo no teste pelo banco (com integração contábil) e veja no livro a linha "Pagamento pelo banco" (contrapartida). Faça outro sem integração, com cheque: deve aparecer "Suprimento de caixa".',
        'Na aba Entregas, registre uma entrega "em mãos" ao contador e depois cancele com o motivo.',
        'Na ficha de uma empresa (Cadastros › Empresas), veja a marcação "Vai para a contabilidade".',
    ], '5')
    d.add_heading('6. Ao terminar', level=1)
    d.add_paragraph('Diga ao Celso, numa frase, o que achou de cada parte e salve este arquivo. '
                    'Erros e pedidos vão para o caderno de achados, com o código da tela.')
    gravar(d, '01_Roteiro_Teste_Versao_3.1.docx')


if __name__ == '__main__':
    os.makedirs(PASTA, exist_ok=True)
    quais = sys.argv[3].split(',') if len(sys.argv) > 3 else ['01', '02', '03', '04', '05']
    for q, f in [('01', primeiros_passos), ('02', roteiro), ('03', achados), ('04', questionario), ('05', criterios), ('06', conciliacao), ('07', versao31)]:
        if q in quais:
            f()
