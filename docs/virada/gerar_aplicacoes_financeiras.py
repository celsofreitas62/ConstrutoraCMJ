# SistemaCMJ - gera o "Passo a passo: aplicações financeiras" (.docx) para a Renata
# Autor: Celso de Freitas / Refatorado: Claude. Criação: 17/12/2026 (Conversa_Renata, R09, R10 e R13). v1.1.
# v1.1 (19/12/2026): versão 3.5 - resgate e trimestre pela tela Financeiro › Aplicações financeiras (FIN-0015);
#                   a conta do IRRF é criada pelo Celso na virada; regra do resgate do tipo Transferência.
# Uso: python docs/virada/gerar_aplicacoes_financeiras.py <pasta de destino>
import os, re, sys, datetime
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn
from docx.oxml import OxmlElement

DESTINO = os.path.join(sys.argv[1], 'Passo_a_Passo_Aplicacoes_Financeiras_Renata.docx')
d = Document(); s = d.sections[0]
s.page_width, s.page_height = Cm(21), Cm(29.7)
for m in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'): setattr(s, m, Cm(2))
st = d.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(11); st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
st.paragraph_format.space_after = Pt(6)
p = s.footer.paragraphs[0]; p.text = 'SisCMJ – Aplicações financeiras: passo a passo – ' + datetime.date.today().strftime('%d/%m/%Y')
p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)


def rico(par, t, negrito=False):
    for i, x in enumerate(re.split(r'\*\*', t)):
        if x: r = par.add_run(x); r.bold = negrito or i % 2 == 1


def par(t, estilo=None): rico(d.add_paragraph(style=estilo), t)
def tit(t): d.add_heading(t, level=1)
def sub(t): d.add_heading(t, level=2)


def tabela(cab, linhas, larg):
    t = d.add_table(rows=1, cols=len(cab)); t.style = 'Table Grid'; t.autofit = False
    for c, x in zip(t.rows[0].cells, cab):
        rico(c.paragraphs[0], x, True); sh = OxmlElement('w:shd')
        for k, v in (('val', 'clear'), ('color', 'auto'), ('fill', 'D9E2F3')): sh.set(qn('w:' + k), v)
        c._tc.get_or_add_tcPr().append(sh)
    h = OxmlElement('w:tblHeader'); h.set(qn('w:val'), 'true'); t.rows[0]._tr.get_or_add_trPr().append(h)
    for l in linhas:
        for c, x in zip(t.add_row().cells, l): rico(c.paragraphs[0], x)
    for row in t.rows:
        nq = OxmlElement('w:cantSplit'); row._tr.get_or_add_trPr().append(nq)
        for c, w in zip(row.cells, larg):
            c.width = Cm(w)
            for q in c.paragraphs: q.paragraph_format.space_after = Pt(2)
    for g, w in zip(t._tbl.tblGrid.gridCol_lst, larg): g.w = Cm(w)
    d.add_paragraph().paragraph_format.space_after = Pt(2)


CAMPOS = ['Campo', 'O que preencher']; L2 = [4.6, 12.4]
d.add_heading('Aplicações financeiras: passo a passo (Renata)', 0)
par('Para usar **depois da virada**. O que foi cadastrado no teste não passa para o sistema definitivo.')

tit('Como funciona')
par('**Resgate não é receita**: o dinheiro sai da aplicação e entra na conta corrente. É uma transferência entre contas.', 'List Bullet')
par('**Só o rendimento é receita**, e ele é lançado no resgate, porque o IR e a CSLL são calculados pelo resgate no mês.', 'List Bullet')
par('**O IR retido pelo banco também é lançado**, numa conta só dele.', 'List Bullet')
par('**Nada disso entra no livro caixa nem no custo da obra**: é controle só para o imposto.', 'List Bullet')

tit('1. Cadastrar uma vez')
par('Repita os passos A e B para cada empresa que tiver aplicação. O passo C é um só para todas.')
sub('A. Conta da aplicação: Bancos › Contas (BCO-0001)')
tabela(CAMPOS, [
    ['Empresa', 'A empresa dona da aplicação (ex.: Orion)'],
    ['Descrição', 'Aplicação Sicredi Orion'],
    ['Tipo', '**Aplicação**'],
    ['Banco, agência e conta', 'Iguais aos da conta corrente'],
    ['Saldo inicial', 'Só o valor aplicado que ainda não foi resgatado (**o principal**), sem o rendimento acumulado. Confira bem: depois do primeiro movimento, não muda mais.'],
    ['Data do saldo inicial', 'O dia da virada'],
    ['Concilia pelo extrato', '**Desmarcado**']], L2)
sub('B. Centro de custo separado: Cadastros › Centros de custo (CAD-0006)')
tabela(CAMPOS, [
    ['Empresa', 'A mesma da aplicação'],
    ['Código', 'ORION-APLIC'],
    ['Tipo', '**Administrativo**'],
    ['Descrição', 'Orion – aplicações financeiras'],
    ['Conta bancária padrão', 'A conta Aplicação do passo A (assim ela já vem sugerida na baixa)'],
    ['Vai para a contabilidade', '**Desmarcado**']], L2)
sub('C. Conta do IR retido: Cadastros › Plano de contas (CAD-0008)')
par('O Celso cria na virada a conta **IRRF sobre aplicações financeiras** (subgrupo **14.1**, hoje 14.1.11) e acerta o parâmetro FIN_APLIC_PLANO_IRRF. Você só **confere** se ela está lá.')
par('A conta do rendimento já existe: **20.4.01 – Rendimentos de aplicações**.')

tit('2. Em cada resgate: Financeiro › Aplicações financeiras (FIN-0015)')
par('Tenha em mãos o extrato do investimento daquele resgate e clique em **+ Resgate**. Exemplo inventado: principal de R$ 10.000,00, rendimento de R$ 200,00 e IR de R$ 40,00.')
tabela(CAMPOS, [
    ['Conta da aplicação', 'A conta Aplicação da empresa (ex.: Aplicação Sicredi Orion)'],
    ['Conta corrente', 'Para onde foi o dinheiro (vem sugerida)'],
    ['Data do resgate', 'A data do resgate: vale para tudo e para o IR/CSLL do mês'],
    ['Documento', 'Número do documento do banco (opcional)'],
    ['Principal resgatado', 'R$ 10.000,00 (o valor aplicado que saiu, **sem** o rendimento)'],
    ['Rendimento bruto', 'R$ 200,00 (antes do IR; pode ser zero)'],
    ['IR retido', 'R$ 40,00 (pode ser zero)'],
    ['Líquido', 'Calculado: 10.000,00 + 200,00 − 40,00 = **R$ 10.160,00**, o valor do extrato da conta corrente'],
    ['Centro de custo', 'O das aplicações da empresa (passo B; vem sugerido)'],
    ['Parceiro', 'Normalmente o banco']], L2)
par('Ao gravar, o sistema lança numa vez só: o rendimento (Contas a receber, 20.4.01) e o IR (Contas a pagar, IRRF), os dois **Não integra** e já baixados na conta Aplicação, e a **transferência** do líquido para a conta corrente.')
par('Depois, na **Conciliação (BCO-0007)**, clique na linha do resgate da conta corrente e em **Confirmar esta sugestão**.')
par('Errou? Estorne a transferência (Bancos › Transferências, BCO-0004) e as baixas do rendimento e do IR (na ficha de cada lançamento) e lance de novo.')

tit('3. Em cada nova aplicação')
par('Só a transferência (BCO-0004): origem **conta corrente**, destino **Aplicação**, pelo valor aplicado. Na conciliação, o botão **Transferência** da linha faz o mesmo.')

tit('4. Todo mês: conferir o saldo')
par('Em **Bancos › Extrato e saldos (BCO-0005)**, ou na própria tela FIN-0015, o saldo da conta Aplicação deve ser igual ao **principal** que ainda está aplicado. O saldo do banco é maior, porque inclui o rendimento ainda não resgatado.')

tit('5. Todo trimestre: total para o IR e a CSLL')
par('Em **Financeiro › Aplicações financeiras (FIN-0015)**, escolha a empresa (ou Todas), o ano e o trimestre e clique em **Mostrar**: rendimento bruto, IR retido e líquido de cada mês, pela data do resgate, e o total.', 'List Bullet')
par('Para mandar ao contador, use **Saídas** (PDF, Excel ou e-mail).', 'List Bullet')

tit('Cuidados')
par('Antes de importar o OFX (BCO-0007), confira a conta escolhida: o sistema prefere a **conta corrente**, porque a aplicação tem o mesmo número.', 'List Bullet')
par('Regra de classificação para resgate só do tipo **Transferência** (botão "Transferência" com "Lembrar"). Nunca de lançamento: resgate não é receita.', 'List Bullet')
d.save(DESTINO); print('gerado:', DESTINO)
