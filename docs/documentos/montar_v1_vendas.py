# -*- coding: utf-8 -*-
"""
Monta Documentos_SisCMJ\\ATUAL\\CELSO_02_Vendas_Lista_para_Aprovar.docx (V1, pedido P54, 26/12/2026).
Fontes e detalhes: docs/requisitos/Comparacao_V1_Vendas_Mercado.md.
Se alguém escreveu no documento, o script para sem gravar. Uso: python3 docs/documentos/montar_v1_vendas.py
"""
import os, json, hashlib
import docx
from docx.shared import Pt, Cm
from docx.enum.section import WD_ORIENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

NOME = "CELSO_02_Vendas_Lista_para_Aprovar.docx"
DESTINO = os.path.join("Documentos_SisCMJ", "ATUAL", NOME)
MARCAS = os.path.join("docs", "documentos", "marcas_paineis.json")

ENTRA = [
 ("1", "Vários compradores na mesma venda", "Cada um com a sua parte em %. O cônjuge e o procurador já existem no cadastro de Parceiros."),
 ("2", "Reserva com prazo e responsável", "Vence sozinha e devolve a unidade para Disponível, com aviso antes. O prazo fica em parâmetro."),
 ("3", "Simulador de proposta", "Escolhe a unidade e a condição, mostra as parcelas em reais e gera o PDF para o cliente. Simular não prende a unidade."),
 ("4", "Aprovação de proposta fora da tabela", "Dentro do limite, passa direto. Fora dele, espera a aprovação de quem a CMJ indicar. O limite fica em parâmetro."),
 ("5", "Lista de documentos do comprador", "Mostra o que falta (RG, CPF, certidão, comprovante) antes do contrato. Usa os Anexos que já temos."),
 ("6", "Conferência antes de gerar o contrato", "Avisa se falta algum dado do quadro-resumo que a lei exige no começo do contrato."),
 ("7", "Regras da comissão", "Vários corretores, limite total por venda e pagamento liberado conforme o cliente paga."),
 ("8", "Distrato com cálculo e prévia", "Calcula a multa, a corretagem, o valor e a data da devolução. Nada muda antes de confirmar."),
 ("9", "Cessão de direitos", "O comprador passa o contrato para outra pessoa. O histórico e as parcelas pagas continuam."),
 ("10", "Troca de unidade e aditivo", "O cliente troca de apartamento ou muda uma condição sem precisar refazer a venda."),
 ("11", "Antecipação de parcelas", "O cliente escolhe quais parcelas quer adiantar. Há casos assim no Access."),
 ("12", "Financiamento bancário até as chaves", "Acompanha banco, valor aprovado, pendências e data prevista do dinheiro."),
 ("13", "Vistoria e entrega das chaves", "Lista de conferência, pendências e termo em PDF para assinar."),
 ("14", "Relatório para a DIMOB", "Vendas do ano e valores recebidos por comprador, para o contador conferir."),
 ("15", "Dados para a nota fiscal da venda", "Guarda os dados e lista por mês o que foi recebido de cada venda. Emitir a nota pelo SisCMJ se decide depois de ouvir o contador."),
 ("16", "Resumo das vendas", "Valor vendido e a vender, por obra, mês e corretor."),
 ("17", "Dois campos no cadastro que já está pronto", "Na obra: patrimônio de afetação (muda a multa máxima do distrato). Na unidade: inscrição municipal."),
]
DEPOIS = [
 ("18", "Fila de interessados na mesma unidade", "Útil em lançamento com muita procura."),
 ("19", "Mudanças de acabamento pedidas pelo comprador", "Depende do módulo Custos de obra."),
 ("20", "Assistência técnica e garantia", "Só faz falta depois da entrega das chaves."),
 ("21", "Portal do cliente (boleto, extrato e informe)", "Precisa abrir o sistema para a internet."),
]
NAO = [
 ("22", "Captação de clientes (CRM) e aplicativo do corretor", "Feito para equipes de venda grandes. Pesa no uso e no custo."),
 ("23", "Análise de crédito automática", "Depende de consulta paga. O resultado pode ir como anexo."),
 ("24", "Investidores, venda da carteira e contabilidade completa", "A contabilidade é do contador."),
]
S, N = "Sim", "Não achei"
COMPARA = [
 ("Espelho de vendas", S, S, S, "Pronto (IMB-0007)"),
 ("Tabela de preços", S, S, S, "Pronto (IMB-0005 e 0006)"),
 ("Renegociação de parcelas", N, S, S, "Pronto (P40)"),
 ("Reserva com prazo", S, N, S, "Item 2"),
 ("Proposta e simulação", S, S, S, "Item 3"),
 ("Aprovação de proposta", S, S, S, "Item 4"),
 ("Vários compradores", S, S, N, "Item 1"),
 ("Documentos do comprador", S, S, N, "Item 5"),
 ("Contrato por modelo ou assinatura eletrônica", S, S, S, "Já aprovado, a fazer"),
 ("Comissão", S, S, S, "Já aprovada; regras no item 7"),
 ("Permuta", N, S, N, "Já aprovada, a fazer (P21)"),
 ("Distrato", S, S, S, "Já aprovado; cálculo no item 8"),
 ("Cessão de direitos", S, S, S, "Item 9"),
 ("Aditivo do contrato", S, N, N, "Item 10"),
 ("Antecipação de parcelas", S, S, N, "Item 11"),
 ("Financiamento bancário (repasse)", S, S, N, "Item 12"),
 ("Vistoria e chaves", S, N, S, "Item 13"),
 ("DIMOB", N, S, "Só achei em aluguel", "Item 14"),
 ("Campos para a nota da venda", N, N, S, "Item 15"),
 ("Fila de interessados", N, N, S, "Item 18"),
]
CONTADOR = [
 "Olá! Precisamos da sua orientação sobre as vendas de imóveis da Orion, da Opera e da Music a partir de 2027:",
 "1. A nota fiscal da venda de imóvel (NF-e ABI, modelo 77) está prevista para 1º de março de 2027. Quem vai emitir: vocês ou a CMJ?",
 "2. Cada obra fica no RET ou no regime normal? Vale a pena pedir o RET para as que ainda não têm?",
 "3. Nas vendas feitas antes de 2027, com parcelas ainda a receber, o que muda?",
 "4. A partir de janeiro, há CBS sobre as parcelas recebidas? Quais dados vocês precisam receber por mês, e até que dia?",
 "5. A DIMOB das vendas de 2026 vence em 26 de fevereiro de 2027. Vocês já têm os dados ou precisam de um relatório nosso?",
 "Obrigada!",
]

def tabela(d, titulos, linhas, larg):
    t = d.add_table(rows=1, cols=len(titulos)); t.style = "Table Grid"; t.autofit = False
    for c, x in zip(t.rows[0].cells, titulos):
        c.text = ""; c.paragraphs[0].add_run(x).bold = True
    h = OxmlElement("w:tblHeader"); h.set(qn("w:val"), "true"); t.rows[0]._tr.get_or_add_trPr().append(h)
    for l in linhas:
        r = t.add_row(); r._tr.get_or_add_trPr().append(OxmlElement("w:cantSplit"))
        for i, (c, x) in enumerate(zip(r.cells, l)):
            c.text = ""; c.paragraphs[0].add_run(x).bold = (i == 1 and len(titulos) == 4)
    for r in t.rows:
        for c, w in zip(r.cells, larg): c.width = Cm(w)
    for col, w in zip(t.columns, larg): col.width = Cm(w)

def montar():
    marcas = json.load(open(MARCAS, encoding="utf-8"))
    if os.path.exists(DESTINO) and marcas.get(NOME) != hashlib.sha256(open(DESTINO, "rb").read()).hexdigest():
        raise SystemExit("PARADO: alguém escreveu em " + DESTINO)
    d = docx.Document(); s = d.sections[0]
    s.orientation = WD_ORIENT.LANDSCAPE; s.page_width, s.page_height = Cm(29.7), Cm(21)
    for m in ("left_margin", "right_margin", "top_margin", "bottom_margin"): setattr(s, m, Cm(1.5))
    st = d.styles["Normal"]; st.font.name = "Calibri"; st.font.size = Pt(14)
    d.add_heading("Vendas: lista para o Celso aprovar", level=1)
    d.add_paragraph("26/12/2026. Comparação do SisCMJ com Sienge e CV CRM, Senior (UAU e Mega) e TOTVS. Nada foi programado.")
    p = d.add_paragraph(); p.add_run("Como responder: ").bold = True
    p.add_run("na conversa, escreva \"aprovo tudo\" ou só os números que quer mudar (exemplo: \"aprovo, menos o 12; o 18 entra\").")
    p = d.add_paragraph(); p.add_run("Não espere Vendas ficar pronto: ").bold = True
    p.add_run("a nota fiscal da venda de imóvel e a DIMOB têm data no começo de 2027. A mensagem para o contador está no fim deste documento.")
    L = [1.3, 7.7, 14.2, 3.5]
    for tit, itens, sug in (("Sugiro que ENTREM", ENTRA, "Entra"), ("Sugiro deixar para DEPOIS", DEPOIS, "Depois"), ("Sugiro NÃO fazer", NAO, "Não")):
        d.add_heading(tit, level=2)
        tabela(d, ("Nº", "O quê", "Como fica" if sug == "Entra" else "Por quê", "Sugestão"), [i + (sug,) for i in itens], L)
    d.add_heading("Já estava aprovado, não precisa responder", level=2)
    d.add_paragraph("Reserva, contrato por modelo com versões, geração das parcelas, assinatura digital opcional, comissão, permutas, distrato, "
                    "termo de quitação, declaração para o Imposto de Renda do comprador, extrato do cliente e ligação das vendas atuais com as parcelas que já existem.")
    d.add_heading("Ordem sugerida, uma conversa para cada", level=2)
    for x in ("V2: desenho das telas e regras, para você aprovar.", "V3: venda, compradores e parcelas (itens 1 e 17).",
              "V4: ligar as vendas atuais às parcelas que já existem.", "V5: reserva (2). V6: simulador e aprovação (3 e 4).",
              "V7: documentos e contrato (5 e 6). V8: comissão (7). V9: permutas.", "V10: distrato, cessão, troca e antecipação (8 a 11).",
              "V11: financiamento, vistoria e chaves (12 e 13). V12: relatórios (14 a 16)."):
        d.add_paragraph(x, style="List Bullet")
    d.add_paragraph("Se o contador pedir, os itens 14 e 15 passam para logo depois da V4.")
    d.add_heading("O que cada sistema tem", level=2)
    d.add_paragraph("\"Sim\" = está no site ou no manual do fabricante. \"Não achei\" = não apareceu no que é aberto ao público; o sistema pode ter.")
    tabela(d, ("Função", "Sienge / CV CRM", "Senior", "TOTVS", "SisCMJ"), COMPARA, [8.2, 4.2, 3.6, 4.2, 6.5])
    h = d.add_heading("Mensagem pronta para o contador (a Renata pode enviar)", level=2); h.paragraph_format.page_break_before = True
    for x in CONTADOR: d.add_paragraph(x)
    d.save(DESTINO)
    marcas[NOME] = hashlib.sha256(open(DESTINO, "rb").read()).hexdigest()
    json.dump(marcas, open(MARCAS, "w", encoding="utf-8"), indent=1)
    print("gravado:", DESTINO)

if __name__ == "__main__":
    montar()
