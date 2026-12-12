# -*- coding: utf-8 -*-
"""
Respostas às dúvidas da Renata no teste da versão 3.1 e o que ela precisa mandar (Access novo, print do anexo).
v1.0 - 12/12/2026 - Claude, para o Celso (etapa P02g, módulo M0).
Uso: python gerar_respostas_renata_3_1.py <pasta_raiz_SistemaCMJ>
Não sobrescreve arquivo que já exista (a Renata pode ter respondido).
"""
import os, sys
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn

RAIZ = sys.argv[1]
ARQ = os.path.join(RAIZ, 'Testes_SisCMJ', '08-12-2026', '02_Respostas_Duvidas_Renata.docx')
if os.path.exists(ARQ) and os.environ.get('REFAZER') != '1':
    print('JA EXISTE (não sobrescrito):', ARQ); sys.exit(0)

d = Document()
s = d.sections[0]
s.page_width, s.page_height = Cm(21), Cm(29.7)
for mg in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'): setattr(s, mg, Cm(2))
st = d.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(11)
st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
p = s.footer.paragraphs[0]; p.text = 'SisCMJ – Respostas ao teste da versão 3.1 – 12/12/2026'
p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)

def texto(t, estilo=None):
    p = d.add_paragraph(style=estilo)
    for i, x in enumerate(t.split('**')):
        r = p.add_run(x); r.bold = (i % 2 == 1)
    return p

def resposta():
    p = d.add_paragraph(); r = p.add_run('Sua resposta: '); r.bold = True
    r = p.add_run('______________________________________________________________'); r.font.color.rgb = RGBColor(0x99, 0x99, 0x99)

d.add_heading('Teste da versão 3.1: respostas e próximos passos', level=1)
texto('Renata, obrigado pelo teste! Analisamos o roteiro, as dúvidas e o ajuste do livro caixa. '
      'Boa parte do que não apareceu **não foi erro seu**: explicamos abaixo, junto com o que vamos corrigir. '
      'No fim há **duas coisas que precisamos que você mande**.')

d.add_heading('1. Por que algumas telas apareceram vazias', level=2)
texto('As **ocorrências mensais** (contas que se repetem) e o **reajuste das parcelas** precisam dos dados trazidos do Access. '
      'O banco de teste da CMJ foi carregado no fim de novembro, antes dessas duas partes ficarem prontas. Por isso:')
for t in ['a lista de ocorrências veio vazia e a projeção em roxo não apareceu (itens 3.1 e 3.4);',
          'não apareceu nenhuma parcela para reajustar, nem a do Maui (itens 4.3 a 4.5).']:
    texto(t, 'List Bullet')
texto('**O que vamos fazer**: carregar de novo o banco de teste com uma **cópia nova do Access** (veja o pedido A no fim). '
      'Aí as ocorrências e o reajuste aparecem e você refaz esses itens.')
texto('A caixa **"Incluir projeção"** fica na tela inicial (Agenda financeira), ao lado do botão Buscar. Ela não mostrou nada porque ainda não há ocorrências.')

d.add_heading('2. O que vamos ajustar (você tinha razão)', level=2)
for t in ['**Mês do reajuste**: o índice de novembro passa a valer a partir das parcelas de **dezembro** (hoje o sistema jogava para janeiro).',
          '**Livro caixa – pagamentos pelo banco**: o crédito "Pagamento pelo banco", que tira do caixa o que foi pago pelo banco, só estava sendo feito '
          'a partir de 09/12. Vamos fazer para **todo o histórico** trazido do Access e conferir com os saldos de 31/10 que você mandou. '
          'É isso que fazia o saldo de outubro não bater (itens 5.1 e 5.3 e o seu arquivo "AjusteLivroCaixa").',
          '**Suprimento de caixa (cheque)**: não vai mais mostrar o nome do parceiro, e o suprimento vai para o livro caixa da **empresa da conta do cheque** '
          '(mesmo que a despesa seja de outra empresa ou obra).',
          '**Integração com a contabilidade na inclusão da despesa**: hoje a ficha não tem esse campo (tudo nasce como "integra"). '
          'Vamos colocar a escolha na ficha: **Integra**, **Só contábil** ou **Não integra**.',
          '**Vencimento em sábado, domingo ou feriado** (item 2.2): hoje o sistema só ajusta nas ocorrências mensais. '
          'Vamos fazer também na ficha da conta a pagar e a receber (aviso ou ajuste para o dia útil).']:
    texto(t, 'List Bullet')

d.add_heading('3. Respostas às suas dúvidas', level=2)
texto('**Onde encontro a relação dos pagamentos por centro de custo (empresa/obra)?**')
texto('Em **Financeiro › Contas a pagar**: em Situação escolha **Quitada**, escolha o **Centro de custo**, o período e clique em **Buscar**. '
      'O botão **Exportar Excel** baixa a lista inteira. Dica: salve esse filtro (botão de filtros salvos) para usar de novo.')
texto('**No cadastro do cliente, qual "Conta do plano padrão"?**')
texto('A conta existe com o nome **"Venda de imóveis"** (grupo Vendas). No campo, digite **venda** (e não "Receita") e escolha na lista. '
      'Se não aparecer, avise que conferimos.')
texto('**Onde digitar o índice para cada data-base de contrato?**')
texto('Em lugar nenhum por contrato. Você informa **só o índice de cada mês** em **Cadastros › Índices de reajuste**. '
      'A data-base de cada contrato veio do Access e o sistema calcula o reajuste de cada parcela sozinho '
      '(valor × índice do mês ÷ índice da data-base). Depois da nova carga você confere isso no item 4.3.')
texto('**Aviso de "falta documento fiscal" dias antes de vencer a despesa**')
texto('Boa ideia: ficou anotado como pedido **P37** para uma próxima versão. Hoje dá para marcar a pendência manual '
      '**"Aguardando nota fiscal"** na conta a pagar (ela aparece na lista e impede a baixa até a nota chegar).')

d.add_heading('4. O que precisamos que você mande', level=2)
texto('**A) Uma cópia nova do Access** (para a nova carga do teste)')
for t in ['No fim de um dia de trabalho, **com o Access fechado em todos os computadores**, copie o arquivo **CashBookCMJ_be.mdb** '
          '(o mesmo que você mandou das outras vezes) para o **Google Drive**, na pasta **SistemaCMJ › CashBookCMJ**, no lugar do antigo.',
          'Avise o Celso quando copiar e anote abaixo a data e o último lançamento feito nele.']:
    texto(t, 'List Bullet')
resposta()
texto('**B) O print do erro ao anexar PDF**')
for t in ['Tente de novo anexar um PDF (na conta a pagar, no contrato do cliente ou no recebimento).',
          'Quando aparecer a mensagem, tire um print da tela inteira (tecla **Windows + Shift + S**) mostrando a mensagem e o **código da tela** (em cinza, ao lado do caminho, ex.: FIN-0003).',
          'Anote também o tamanho do arquivo (botão direito no PDF › Propriedades).']:
    texto(t, 'List Bullet')
resposta()

texto('Depois desses ajustes sai a **versão 3.2**, e mandamos um roteiro curto só com o que mudou.')
d.save(ARQ); print('OK', ARQ)
