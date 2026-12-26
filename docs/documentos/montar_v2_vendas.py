# -*- coding: utf-8 -*-
"""
V2, desenho do módulo de Vendas (26/12/2026). Monta dois documentos:
  Documentos_SisCMJ\\ATUAL\\CELSO_02_Vendas_Desenho_para_Aprovar.docx
  Documentos_SisCMJ\\Imoveis\\RENATA_IMOVEIS_05_Vendas_Quero_ou_Nao_Quero.docx  (guardada até o Celso avisar)
Desenho completo: docs/requisitos/Desenho_V2_Modulo_Vendas.md. Lista dos 24 itens: montar_v1_vendas.py.
Se alguém escreveu no documento, o script para sem gravar. Uso: python3 docs/documentos/montar_v2_vendas.py [celso|folha]
"""
import os, sys, json, hashlib
import docx
from docx.shared import Pt, Cm
from docx.enum.section import WD_ORIENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from montar_v1_vendas import ENTRA, DEPOIS, NAO

MARCAS = os.path.join("docs", "documentos", "marcas_paineis.json")
CELSO = "CELSO_02_Vendas_Desenho_para_Aprovar.docx"
FOLHA = "RENATA_IMOVEIS_05_Vendas_Quero_ou_Nao_Quero.docx"

REGRAS = [
 ("1", "A venda é a dona das parcelas", "Ao confirmar a venda, o sistema mostra a prévia e cria as parcelas no Contas a receber. Baixa, boleto, reajuste e renegociação continuam onde estão. Mudar valor, vencimento ou comprador, só pela venda. As parcelas que vieram do Access continuam corrigíveis no Financeiro, com aviso."),
 ("2", "Uma unidade, uma venda", "O banco impede vender a mesma unidade duas vezes, mesmo com duas pessoas gravando juntas."),
 ("3", "O Espelho muda sozinho", "Reservar, vender e distratar mudam a situação da unidade. \"Fora de venda\" continua manual. Com o módulo desligado, tudo fica manual como hoje."),
 ("4", "A reserva vence sozinha", "Menos quando já houve pagamento: aí o sistema só avisa, e alguém decide. O valor pago vira a primeira parcela da venda, sem lançar de novo."),
 ("5", "Preço copiado da tabela em vigor", "Tabela nova não muda venda já feita. O plano de pagamento tem de fechar com o preço."),
 ("6", "Aprovação", "Dentro do limite, passa direto. Fora dele, espera. Quem pediu não aprova a própria proposta, a não ser que o parâmetro permita."),
 ("7", "Vários compradores", "Um titular e a parte de cada um, somando 100%. Em cada venda se escolhe: cobrar tudo do titular ou separar as parcelas por comprador."),
 ("8", "Contrato por modelo em Word", "A CMJ usa a minuta dela, com campos marcados. O sistema devolve o Word preenchido e guarda cada versão. O servidor não precisa ter Word."),
 ("9", "Mudanças com prévia e Desfazer", "Vale para distrato, cessão, troca, aditivo e antecipação. Mostra antes e depois, e pede o motivo. Dá para desfazer enquanto nada depender da mudança."),
 ("10", "Boleto valendo trava a mudança", "Primeiro cancela o boleto, depois muda a parcela. É a mesma regra da renegociação."),
 ("11", "Comissão é previsão até ser liberada", "Só na liberação ela vira conta a pagar."),
 ("12", "Cada item com liga e desliga", "Desligado, some da tela, não trava a venda e não apaga o que já foi gravado. Nascem ligados só o 1 (vários compradores), o 6 (conferência do contrato) e o 17 (dois campos no cadastro). Os outros esperam a escolha da CMJ."),
 ("13", "Permissões", "Confirmar venda, aprovar, distratar e liberar comissão nascem só com os administradores. O módulo nasce desligado na CMJ."),
 ("14", "Ligar as vendas atuais não muda valores", "O sistema sugere a ligação, e nada é ligado sem confirmação. Dá para desfazer."),
]
TELAS = [
 ("Vendas", "Lista de todas as vendas, com filtros, PDF, Excel e e-mail."),
 ("Ficha da venda", "Tudo num lugar só: compradores, parcelas, contrato, comissão, alterações, entrega e anexos."),
 ("Nova venda", "Passo a passo: unidade, compradores, preço e plano, conferência e confirmação. Abre também pelo Espelho."),
 ("Ligar vendas atuais", "A sugestão do sistema de um lado e as parcelas do outro. Confirmar uma a uma."),
 ("Reservas", "Por data de vencimento: prorrogar, cancelar ou virar venda."),
 ("Propostas", "Simulador, PDF para o cliente e fila de aprovação."),
 ("Modelos de contrato", "O modelo em Word de cada obra."),
 ("Comissões", "Previstas, liberadas e pagas, por corretor."),
 ("Permutas", "Saldo e extrato de cada permuta."),
 ("Relatórios de vendas", "Resumo por obra, mês e corretor, e os relatórios anuais."),
]
ORDEM = [
 ("V3", "Venda, compradores e parcelas", "3 partes: banco, lista e ficha, nova venda"),
 ("V4", "Ligar as vendas atuais", "2 partes: banco, tela"),
 ("V5", "Reserva", "2 partes: banco, tela"),
 ("V6", "Simulador e aprovação", "2 partes"),
 ("V7", "Documentos e contrato", "2 partes; assinatura digital só se a CMJ quiser"),
 ("V8", "Comissão", "2 partes: banco, tela"),
 ("V9", "Permutas", "2 partes: banco, telas"),
 ("V10", "Distrato, cessão, troca e antecipação", "4 partes, uma para cada"),
 ("V11", "Financiamento, vistoria e chaves", "2 partes"),
 ("V12", "Relatórios", "3 partes"),
 ("V13", "Reajuste depois da obra pronta", "1 parte. NOVO: não estava na lista da V1"),
]
def novo(tam):
    d = docx.Document(); s = d.sections[0]
    s.orientation = WD_ORIENT.LANDSCAPE; s.page_width, s.page_height = Cm(29.7), Cm(21)
    for m in ("left_margin", "right_margin", "top_margin", "bottom_margin"): setattr(s, m, Cm(1.5))
    st = d.styles["Normal"]; st.font.name = "Calibri"; st.font.size = Pt(tam)
    return d

def tabela(d, titulos, linhas, larg, negrito=1):
    t = d.add_table(rows=1, cols=len(titulos)); t.style = "Table Grid"; t.autofit = False
    for c, x in zip(t.rows[0].cells, titulos):
        c.text = ""; c.paragraphs[0].add_run(x).bold = True
    h = OxmlElement("w:tblHeader"); h.set(qn("w:val"), "true"); t.rows[0]._tr.get_or_add_trPr().append(h)
    for l in linhas:
        r = t.add_row(); r._tr.get_or_add_trPr().append(OxmlElement("w:cantSplit"))
        for i, (c, x) in enumerate(zip(r.cells, l)):
            c.text = ""; c.paragraphs[0].add_run(x).bold = (i == negrito)
    for r in t.rows:
        for c, w in zip(r.cells, larg): c.width = Cm(w)
    for col, w in zip(t.columns, larg): col.width = Cm(w)

def rotulo(d, forte, resto):
    p = d.add_paragraph(); p.add_run(forte).bold = True; p.add_run(resto)

def doc_celso():
    d = novo(14)
    d.add_heading("Vendas: desenho para o Celso aprovar", level=1)
    d.add_paragraph("26/12/2026. Nada foi programado. Aqui está só o sistema: prazos, limites e percentuais são da CMJ e ficam em parâmetros.")
    rotulo(d, "Como responder: ", "na conversa, escreva \"aprovo tudo\" ou só os números das regras que quer mudar (exemplo: \"aprovo, menos a 8\").")
    d.add_heading("O caminho de uma venda", level=2)
    d.add_paragraph("Reserva  →  Proposta  →  VENDA  →  Contrato assinado  →  Chaves  →  Quitada")
    d.add_paragraph("Só a venda é obrigatória. As outras etapas podem ser puladas ou desligadas.")
    d.add_heading("As 14 regras", level=2)
    tabela(d, ("Nº", "Regra", "Como funciona"), REGRAS, [1.3, 7.2, 18.2])
    d.add_heading("As telas", level=2)
    tabela(d, ("Tela", "Para quê"), TELAS, [7.0, 19.7], 0)
    d.add_heading("A ordem de fazer", level=2)
    d.add_paragraph("Cada parte é uma conversa pequena, para controlar os créditos. A ordem pode mudar se a Renata precisar de algo antes.")
    tabela(d, ("Etapa", "O quê", "Tamanho"), ORDEM, [2.2, 11.5, 13.0])
    d.add_paragraph()
    rotulo(d, "Por que a V13: ", "o reajuste de hoje usa um índice só por parcela, e o contrato troca de índice quando a obra fica pronta. "
              "Precisa estar feita antes de a Orion ficar pronta (entrega prevista para maio/2027).")
    d.add_heading("O que já existe para ligar (V4)", level=2)
    d.add_paragraph("São 74 unidades vendidas e 727 parcelas em aberto, em Maui, Orion, Opera e Music. Todas essas parcelas têm a referência do Access, e o sistema usa isso para sugerir a ligação.")
    d.add_heading("A folha da CMJ", level=2)
    d.add_paragraph("A folha \"quero / não quero\", com os 24 itens, está pronta e guardada em C:\\SistemaCMJ\\Documentos_SisCMJ\\Imoveis (no seu notebook). "
                    "Só vai para a CMJ quando você avisar, depois de as telas ficarem prontas para mostrar.")
    return d

def folha():
    d = novo(12)
    d.add_heading("Módulo de Vendas: o que a CMJ quer usar", level=1)
    rotulo(d, "Não é para agora. ", "Esta folha fica guardada até o Celso avisar. O melhor é responder depois de ver as telas.")
    d.add_paragraph("Marque um X em \"Quero\" ou em \"Não quero\". Ficou em dúvida? Deixe em branco e escreva na observação. "
                    "Nada é definitivo: o que não for escolhido fica desligado e pode ser ligado depois. No fim, acrescente _RESPONDIDO ao nome do arquivo.")
    d.add_paragraph("O cadastro da venda, com o comprador e as parcelas, faz parte do módulo e não precisa ser escolhido.")
    larg = [1.2, 6.6, 9.9, 1.8, 1.8, 5.4]
    for tit, texto, itens in (
        ("A. Previstos no módulo", "", ENTRA),
        ("B. Ficam para uma segunda fase", "Se quiser algum, ele entra na fila para depois.", DEPOIS),
        ("C. Não estão previstos", "Se quiser algum, ele será estudado antes, com o Celso.", NAO)):
        h = d.add_heading(tit, level=2); h.paragraph_format.keep_with_next = True
        if texto:
            p = d.add_paragraph(texto); p.paragraph_format.keep_with_next = True
        tabela(d, ("Nº", "O quê", "Como funciona", "Quero", "Não quero", "Observação"),
               [(n, a, TEXTO_CMJ.get(n, b), "", "", "") for n, a, b in itens], larg)
    d.add_paragraph()
    d.add_paragraph("Respondido por: ______________________________     Data: ____/____/________")
    return d

# Texto da folha quando o da lista do Celso fala do sistema por dentro.
TEXTO_CMJ = {
 "2": "A unidade fica presa pelo prazo que a CMJ escolher. Vencido o prazo, volta para Disponível, com aviso antes.",
 "4": "Desconto dentro do limite passa direto. Acima dele, espera a aprovação de quem a CMJ indicar.",
 "5": "Mostra o que falta (RG, CPF, certidão, comprovante) antes do contrato.",
 "15": "Lista, por mês, o que foi recebido de cada venda, com os dados que a nota pede. A emissão da nota não está incluída.",
 "18": "Guarda a ordem de quem quer a mesma unidade. Útil em lançamento com muita procura.",
 "19": "Registra o que o comprador pediu para mudar, com o valor. Depende do módulo Custos de obra.",
 "20": "Registra os chamados do comprador depois da entrega das chaves.",
 "21": "O comprador vê boleto, extrato e informe pela internet.",
 "22": "Controle de interessados e aplicativo para corretores. Feito para equipes de venda grandes.",
 "23": "Consulta automática do crédito do comprador. Depende de um serviço pago por fora.",
 "24": "Controle de investidores e venda da carteira de parcelas. A contabilidade continua com o contador.",
}

def gravar(pasta, nome, chave, monta):
    destino = os.path.join("Documentos_SisCMJ", pasta, nome)
    marcas = json.load(open(MARCAS, encoding="utf-8"))
    if os.path.exists(destino) and marcas.get(chave) != hashlib.sha256(open(destino, "rb").read()).hexdigest():
        raise SystemExit("PARADO: alguém escreveu em " + destino)
    monta().save(destino)
    marcas[chave] = hashlib.sha256(open(destino, "rb").read()).hexdigest()
    json.dump(marcas, open(MARCAS, "w", encoding="utf-8"), indent=1)
    print("gravado:", destino)

if __name__ == "__main__":
    so = sys.argv[1] if len(sys.argv) > 1 else ""
    if so in ("", "celso"): gravar("ATUAL", CELSO, CELSO, doc_celso)
    if so in ("", "folha"): gravar("Imoveis", FOLHA, "Imoveis/" + FOLHA, folha)
