# -*- coding: utf-8 -*-
"""
Monta Documentos_SisCMJ\\Imoveis (pedido do Celso, 25/12/2026): os pedidos do módulo Imóveis (e de Vendas)
para a Renata e a CMJ ficam GUARDADOS aqui. O Celso avisa a Renata quando for a hora: até lá, não pôr
nada disto no painel dela (ATUAL) nem pedir a ele que repasse.
Item novo: incluir em ITENS e rodar de novo. Se alguém escreveu no documento, o script para sem gravar.
Uso: python3 docs/documentos/montar_imoveis.py  (na pasta C:\\SistemaCMJ)
"""
import os, json, hashlib, datetime
import docx
from docx.shared import Pt, Cm
from docx.enum.section import WD_ORIENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

PASTA = os.path.join("Documentos_SisCMJ", "Imoveis")
NOME = "RENATA_IMOVEIS_00_Pendencias.docx"
MARCAS = os.path.join("docs", "documentos", "marcas_paineis.json")
OBRAS = "Orion, Opera, Music e Maui"

# (título da parte, quando faz falta, [(nº, o que precisamos, para que serve)])
ITENS = [
    ("A. Documentos de cada obra", "Para cadastrar as obras e as unidades", [
        ("A1", f"Quadro de áreas da incorporação, registrado no cartório ({OBRAS}). Pode ser foto ou PDF.",
         "Traz unidades, vagas, áreas e frações: poupa quase toda a digitação."),
        ("A2", "Matrícula do terreno, número do registro da incorporação e CNO de cada obra.", "Ficha da obra e contrato."),
        ("A3", "Datas de cada obra: início, entrega prevista, carência e certidão de construção (habite-se), se já saiu. Já sabemos: Orion, "
               "entrega em maio/2027; Opera, 36 meses a partir de maio/2025, com carência de 180 dias.", "Ficha da obra e troca do índice."),
        ("A4", "Logomarca de cada obra, em imagem.", "Contratos, espelho de vendas e relatórios."),
        ("A5", "Regime de tributação de cada obra: RET ou Lucro Presumido, e desde quando.", "Relatórios para o contador."),
    ]),
    ("B. Unidades", "Para o espelho de vendas ficar completo", [
        ("B1", "Quantas unidades tem cada obra no total? A Opera tem 29, pelo contrato. Faltam Orion, Music e Maui.", "Conferir o cadastro."),
        ("B2", "Completar as quatro planilhas de unidades que estão nesta mesma pasta (RENATA_IMOVEIS_01 Orion, 02 Opera, 03 Music e 04 Maui). Comece pelas células amarelas; a mais importante é a "
               "situação de cada unidade: à venda, reservada, vendida, permutada ou dos sócios.", "Carregar tudo de uma vez, sem digitar no sistema. O Access só tem as unidades vendidas."),
        ("B3", "Orion: conferir as unidades 4, 18, 19, 25, 26, 30 e 31, que não estão no Access como vendidas. Opera: a mesma conferência para as unidades 1, 9, 12, 17 e 28; e o apto. 43 é a unidade 26?",
         "Já estão em amarelo nas planilhas."),
        ("B4", "Music: o Access tem só as unidades 12, 25, 28 e 31. Os números das outras foram deduzidos: estão certos? Até qual unidade a obra vai?", "Igual ao B3."),
        ("B5", "Vagas de garagem: quais números são de cada unidade e quais estão livres? Responder nas planilhas.", "Cada vaga fica ligada a uma unidade."),
        ("B6", "Unidades com mais de um comprador no Access: salas 103, 109, 110 e 207 do Orion e apto. 23 da Opera. São sócios ou houve revenda?", "Ligar cada venda à unidade certa, no módulo de Vendas."),
    ]),
    ("C. Preços", "Para a tabela de preços", [
        ("C1", "Tabela de preços em vigor de cada obra com unidade à venda, e o mês-base dela.", "Primeira tabela do sistema."),
        ("C2", "Condição de pagamento padrão de cada obra: entrada, mensais, semestrais, anuais e chaves.", "Simular e gerar o plano de pagamento."),
        ("C3", "Como a tabela é reajustada: pelo INCC-M, por percentual ou à mão? Todo mês? Quem aprova?", "Reajuste das unidades à venda."),
        ("C4", "Quem pode mudar preço e situação das unidades? Sugestão: só a Renata e a Danielle.", "Permissões."),
        ("C5", "Comissão de corretor: qual o percentual padrão? O Access mostra 5% em quase todas.", "Ficha da obra e Vendas."),
    ]),
    ("D. Regras de Vendas", "Só para o módulo de Vendas, que vem depois", [
        ("D1", "Quando o reajuste das parcelas passa do INCC-M para o IGP-M? No contrato (cláusula 7ª), é no mês seguinte à certidão de construção (habite-se). "
               "A CMJ informou que é na entrega das chaves. Qual das duas datas vale?", "Reajuste das parcelas."),
        ("D2", "Depois da obra pronta, o contrato (cláusula 20) prevê, além do IGP-M, juros de 1% ao mês pela Tabela Price sobre as parcelas que faltam. "
               "A CMJ cobra esses juros? Sempre, nunca ou depende do contrato?", "Valor das parcelas."),
        ("D3", "Parcela em atraso: a multa de 2% e os juros de 1% ao mês são sobre qual valor? No contrato (cláusula 8ª), a parcela é corrigida pelo índice até o dia do pagamento, "
               "depois vêm os juros e, por fim, a multa sobre o total. A CMJ informou juros e multa direto sobre o valor da parcela.", "Cálculo do atraso."),
        ("D4", "Permutas em aberto: quais são, com que saldo, e se o saldo é corrigido.", "Controle de permutas."),
        ("D5", "Permutas: em nome de qual empresa sai a nota do material, e como fica a comissão quando há mais de um corretor?", "Controle de permutas."),
        ("D6", "Contrato: a CMJ quer assinatura digital? Quem assina pela empresa, e precisa de testemunhas?", "Geração do contrato."),
        ("D7", "Quais obras têm patrimônio de afetação averbado na matrícula, e desde quando?", "Multa e prazo de devolução no distrato."),
        ("D8", "Reserva: por quantos dias a unidade fica presa, e o valor pago na reserva é devolvido se o cliente desistir?", "Reserva com prazo."),
        ("D9", "Quem pode aprovar desconto ou condição fora da tabela, e até quanto?", "Aprovação de proposta."),
        ("D10", "Quando a comissão é paga ao corretor: na assinatura ou conforme o cliente paga? E se houver distrato?", "Comissão."),
        ("D11", "Venda com mais de um comprador: um boleto só, no nome do titular, ou um para cada comprador?", "Vários compradores."),
        ("D12", "A minuta atual do contrato de cada obra, em Word. Muda alguma coisa de uma obra para outra?", "Modelo do contrato no sistema."),
        ("D13", "Quais documentos a CMJ pede ao comprador? E ao cônjuge, ao procurador e à empresa compradora?", "Lista de documentos."),
        ("D14", "Cessão de direitos: a taxa de 2% do contrato (cláusula 10) é sempre cobrada?", "Cessão."),
        ("D15", "Antecipação de parcelas: há desconto? O cliente escolhe quais parcelas ou são sempre as últimas?", "Antecipação."),
        ("D16", "Distrato: antes da multa, os valores pagos são corrigidos pelo índice? Confirmar com o advogado, junto com os prazos de devolução.", "Cálculo do distrato."),
        ("D17", "Vistoria: a CMJ já tem uma lista de conferência e um termo de entrega das chaves? Mandar uma cópia.", "Entrega das chaves."),
    ]),
]

def marca(c):
    return hashlib.sha256(open(c, "rb").read()).hexdigest()

def montar():
    destino = os.path.join(PASTA, NOME)
    marcas = json.load(open(MARCAS, encoding="utf-8"))
    chave = "Imoveis/" + NOME
    if os.path.exists(destino) and marcas.get(chave) != marca(destino):
        raise SystemExit("PARADO: alguém escreveu em " + destino + ". Ler, aplicar as respostas e arquivar antes de gerar de novo.")
    os.makedirs(PASTA, exist_ok=True)
    d = docx.Document()
    s = d.sections[0]
    s.orientation = WD_ORIENT.LANDSCAPE
    s.page_width, s.page_height = Cm(29.7), Cm(21)
    for m in ("left_margin", "right_margin", "top_margin", "bottom_margin"):
        setattr(s, m, Cm(1.5))
    d.styles["Normal"].font.name = "Calibri"; d.styles["Normal"].font.size = Pt(12)
    d.add_heading("Módulo Imóveis: o que precisamos da CMJ", level=1)
    d.add_paragraph("Atualizado pelo Claude em " + datetime.date.today().strftime("%d/%m/%Y") + ".")
    p = d.add_paragraph(); p.add_run("Não é para agora. ").bold = True
    p.add_run("Estes pedidos ficam guardados aqui até o Celso avisar. Enquanto isso, o módulo avança com o que já temos.")
    d.add_paragraph("Quando ele avisar: responda na coluna Resposta e acrescente _RESPONDIDO no fim do nome do arquivo. "
                    "Pode responder em partes, começando pela A. Os documentos podem ser salvos nesta mesma pasta.")
    larg = [1.4, 13.3, 6.0, 6.0]
    for titulo, quando, linhas in ITENS:
        d.add_heading(titulo, level=2)
        q = d.add_paragraph(quando + "."); q.paragraph_format.keep_with_next = True
        t = d.add_table(rows=1, cols=4); t.style = "Table Grid"; t.autofit = False
        for c, x in zip(t.rows[0].cells, ("Nº", "O que precisamos", "Para que serve", "Resposta")):
            c.text = ""; c.paragraphs[0].add_run(x).bold = True
        pr = t.rows[0]._tr.get_or_add_trPr(); h = OxmlElement("w:tblHeader"); h.set(qn("w:val"), "true"); pr.append(h)
        for l in linhas:
            r = t.add_row()
            k = OxmlElement("w:cantSplit"); r._tr.get_or_add_trPr().append(k)
            for c, x in zip(r.cells, l + ("",)):
                c.text = x
        for col, w in zip(t.columns, larg):
            col.width = Cm(w)
        for r in t.rows:
            for c, w in zip(r.cells, larg):
                c.width = Cm(w)
    d.save(destino)
    marcas[chave] = marca(destino)
    json.dump(marcas, open(MARCAS, "w", encoding="utf-8"), indent=1)
    print("gravado:", destino)

if __name__ == "__main__":
    montar()
