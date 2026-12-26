# -*- coding: utf-8 -*-
"""
Monta a pasta Documentos_SisCMJ\\ATUAL (regra do Celso de 20/12/2026):
  - uma pasta fixa; arquivos com prefixo RENATA_ ou CELSO_;
  - painel RENATA_00 e CELSO_00 (LEIA PRIMEIRO) com tudo o que está pendente;
  - _RESPONDIDO (Renata) e _FEITO (Celso): o Claude aplica e move para Historico\\<aaaa-mm>;
  - sem a palavra "teste" nos documentos.
Os itens dos painéis ficam em PAINEL_RENATA e PAINEL_CELSO (atualizar a cada etapa).
Uso: python3 montar_atual.py  (na pasta C:\\SistemaCMJ)
"""
import shutil, os, datetime, hashlib, json
import docx
from docx.shared import Pt, RGBColor
from docx.enum.section import WD_ORIENT

RAIZ = "Documentos_SisCMJ"
ATUAL = os.path.join(RAIZ, "ATUAL")
H12 = os.path.join(RAIZ, "Historico", "2026-12")
HOJE = datetime.date.today().strftime("%d/%m/%Y")

# ---------------------------------------------------------------- cópias
def trocar_paragrafo(d, contem, novo):
    for p in d.paragraphs:
        if contem in p.text:
            for r in p.runs[1:]:
                r.text = ""
            p.runs[0].text = novo
            return True
    return False

def copiar_docs():
    # Inclusões após a virada
    d = docx.Document(os.path.join(H12, "19-12-2026", "02_Inclusoes_Importantes_Apos_a_Virada_Renata.docx"))
    trocar_paragrafo(d, "O que foi cadastrado no teste",
        "O que foi cadastrado antes da virada não passou para o sistema oficial. Estes itens precisam ser "
        "feitos de novo, ou pela primeira vez, agora no sistema oficial. Aplicações financeiras: os campos de "
        "cada tela e um exemplo estão no arquivo RENATA_03_Aplicacoes_Financeiras_Passo_a_Passo.docx, nesta mesma pasta.")
    d.save(os.path.join(ATUAL, "RENATA_02_Inclusoes_Apos_a_Virada.docx"))
    # Aplicações financeiras
    d = docx.Document(os.path.join(H12, "19-12-2026", "03_Passo_a_Passo_Aplicacoes_Financeiras_Renata.docx"))
    trocar_paragrafo(d, "O que foi cadastrado no teste",
        "Para usar no sistema oficial. O que foi cadastrado antes da virada não passou para o sistema oficial.")
    d.save(os.path.join(ATUAL, "RENATA_03_Aplicacoes_Financeiras_Passo_a_Passo.docx"))
    # Lançamentos com data futura
    shutil.copy2(os.path.join(H12, "20-12-2026", "Lancamentos_com_data_futura.xlsx"),
                 os.path.join(ATUAL, "RENATA_04_Lancamentos_com_Data_Futura.xlsx"))

# ---------------------------------------------------------------- painéis
# (Nº, prioridade, o que fazer, arquivo ou tela)
PAINEL_RENATA = [
    ("18", "Até 07/01, antes de entregar o livro caixa", "Riber Bond: a correção foi feita no servidor em 26/12. Confira dezembro/2026 da Orion no livro caixa e no custo: "
     "a Riber Bond não deve mais aparecer, e a Natutec deve aparecer uma vez só.", "Livro caixa (FIN-0008) e Custo (FIN-0011)"),
    ("7", "Comece pelos que vencem até 15/01", "53 lançamentos que vieram do Access já baixados, mas com data futura: no dia de cada um, o saldo da conta muda sozinho. "
     "Anote na coluna \"O que fazer\" (data certa, estornar ou está certo). Os primeiros: 30/12, Permuta da Construtora (24.729,99, saída e entrada); "
     "05/01, Sicredi Music, quatro reservas de 10.000,00 (aptos. 41, 44, 51 e 1); 07/01, Sicredi Orion, cheques 465 e 466; "
     "15/01, Orion, salas 307 e 308. Veja também o cheque 319 da Opera (16/02/2027, aparece duas vezes na lista) e a entrada de 2.924,49 da Orion em 27/03/2029, que parece ano digitado errado.",
     "RENATA_04_Lancamentos_com_Data_Futura.xlsx"),
    ("22", "Começo de janeiro", "Impostos de 2027 nas vendas de imóveis: confirmar com o contador a DIMOB (vendas de 2026, até 26/02/2027) e a nota fiscal da venda de imóvel "
     "(a partir de 01/03/2027). A mensagem para ele está pronta no fim deste documento. Quando ele responder, escreva aqui ou anexe a resposta.", "Fim deste documento"),
    ("19", "Quando puder", "Cheques em trânsito: a Sicredi Opera já fechou. Faça a mesma conferência na Orion, na Music, na Construtora e na Holding, porque o saldo inicial delas também foi "
     "o do extrato, sem abater os cheques. Marque \"Cheque em trânsito\" em cada cheque entregue antes de 21/12 e descontado depois, ou ainda não descontado "
     "(só a baixa do pagamento, nunca o suprimento de caixa). O saldo do sistema deve ficar abaixo do banco só no valor dos cheques ainda não descontados. "
     "Se sobrar diferença, escreva aqui a conta e o valor.", "Bancos › Extrato e saldos (BCO-0005)"),
    ("8", "Para ligar o boleto", "BOLETO SICREDI: faltam só as respostas da cooperativa nos itens 8e, 8b, 8f e 8g (há uma mensagem pronta no fim deste documento). "
     "Escreva a resposta na coluna Situação. Não escreva senhas nem chaves de acesso aqui: anote só \"recebido\" e passe direto ao Celso.", "Cooperativa Sicredi 0217"),
    ("8e", "Boleto: o mais importante", "Boletos já feitos no site do Sicredi: quando ligarmos a API na mesma conta de cobrança, eles continuam valendo até "
     "serem pagos? E ainda dá para emitir pelo site? Sem essa resposta o boleto não é ligado.", "—"),
    ("8b", "Boleto: cooperativa", "O site do Sicredi numera os boletos com o byte 1 (vimos nos dois boletos que você salvou: 26/1...). O SisCMJ vai usar o byte 3: "
     "a cooperativa confirma que ele está livre nas três empresas? O último número usado não é mais necessário.", "—"),
    ("8f", "Boleto: cooperativa", "API de Cobrança do Sicredi: a da Opera já foi aberta (24/12). Falta pedir a mesma liberação para a Orion e a Music.", "—"),
    ("8g", "Boleto: cooperativa, sem pressa", "Tarifas: quanto custa cada boleto registrado, liquidado e baixado. (A baixa do vencido você já respondeu: hoje é feita por vocês, à mão.)", "—"),
    ("21", "A partir de janeiro", "Receitas de permuta (ex.: Pamafer na Opera, Ricardo JR Areia na Music): uma receita por nota em Contas a receber, com o Documento igual ao nº da nota; "
     "no dia do vencimento, baixar com a forma Permuta, pela conta Permuta da empresa.", "Contas a receber (FIN-0003)"),
    ("3", "Para consulta", "Aplicações financeiras: como cadastrar, aplicar, resgatar e tirar o "
     "demonstrativo do trimestre (IR e CSLL).", "RENATA_03_Aplicacoes_Financeiras_Passo_a_Passo.docx"),
]
# O que ela já escreveu na coluna Situação: volta igual em cada geração, até o item sair da lista.
# Painel respondido por ela em 26/12/2026: aplicado e arquivado em Historico/2026-12.
SITUACAO_RENATA = {
    "8e": "Confirmar",
}
PAINEL_CELSO = [
    ("2", "Quando puder", "Módulo de Vendas: ler o desenho (14 regras, telas e ordem) e responder na conversa: \"aprovo tudo\" ou os números das regras a mudar.", "CELSO_02_Vendas_Desenho_para_Aprovar.docx"),
    ("3", "Com a CMJ", "Servidor: senha do Windows, nobreak e tela 1280×720 (emulador de HDMI).", "—"),
    ("5", "Depois (a decidir)", "Pedidos guardados: P35 pagamentos sem nota e caixa em dinheiro; "
     "P43 envio programado "
     "de relatórios; módulos Imóveis, Vendas, Compras, Custos de "
     "obra e Painel.", "docs\\requisitos\\Pedidos_Futuros.md"),
    ("6", "Quando você quiser", "Módulo Imóveis: os pedidos à Renata e à CMJ estão guardados na pasta Documentos_SisCMJ\\Imoveis. Você avisa quando for a hora; até lá, nada a fazer.", "Imoveis\\RENATA_IMOVEIS_00_Pendencias.docx"),
    ("7", "Boleto Sicredi (B8)", "A conferência com o Sicredi foi feita em 24/12, às 13h10, com a chave de testes da OPERA, e deu certo. "
     "Falta: 1) a chave de PRODUÇÃO da Opera, que você já pediu ao Sicredi (24/12); NÃO escrever chave na conversa, em documento, em imagem nem no Google Drive; "
     "2) no servidor (já na 3.6), digitar a chave no configurar_sicredi.cmd, escolhendo a Opera, e em Cobrança › Convênios de cobrança (COB-0002) pôr a espécie OS - Outros (resposta da Renata); "
     "3) Orion e Music: uma aplicação para cada CNPJ, depois que a cooperativa liberar. "
     "O código de acesso é gerado pelo usuário master no internet banking da Opera (Cobrança › Código de Acesso › Gerar) e só será usado na produção. "
     "Dúvidas: pjtech@sicredi.com.br ou 51 3358-8000, opção PJ Tech, com o número do chamado que está no assunto do e-mail.", "API_Sicredi\\Portal_do_Desenvolvedor_Access_Token_PJ TECH_V2.pdf"),
]

# Impressão digital do que o gerador gravou: arquivo mudado por outra pessoa nunca é regravado (22/12/2026).
MARCAS = os.path.join("docs", "documentos", "marcas_paineis.json")

def _marca(caminho):
    return hashlib.sha256(open(caminho, "rb").read()).hexdigest()

def conferir_paineis(nomes):
    marcas = json.load(open(MARCAS, encoding="utf-8")) if os.path.exists(MARCAS) else {}
    mudados = [n for n in nomes if os.path.exists(os.path.join(ATUAL, n)) and marcas.get(n) != _marca(os.path.join(ATUAL, n))]
    if mudados:
        raise SystemExit("PARADO, nada foi gravado. Alguém escreveu em: " + ", ".join(mudados) +
                         ". Ler o que mudou, aplicar e guardar a cópia no Historico; depois apagar a linha dele de " + MARCAS + " e a do ATUAL.")

def painel(nome, para, itens, combinado, final=(), situacao={}):
    d = docx.Document()
    sec = d.sections[0]
    sec.orientation = WD_ORIENT.LANDSCAPE
    sec.page_width, sec.page_height = docx.shared.Cm(29.7), docx.shared.Cm(21)
    for m in ("left_margin", "right_margin", "top_margin", "bottom_margin"):
        setattr(sec, m, docx.shared.Cm(1.5))
    st = d.styles["Normal"]; st.font.name = "Calibri"; st.font.size = Pt(12)
    h = d.add_heading(f"{para}: LEIA PRIMEIRO – o que está pendente", level=1)
    d.add_paragraph(f"Atualizado pelo Claude em {HOJE}. Esta é a única pasta a abrir: Documentos_SisCMJ\\ATUAL. "
                    f"Os arquivos que começam com {para.upper()}_ são seus.")
    d.add_paragraph(combinado)
    t = d.add_table(rows=1, cols=5); t.style = "Table Grid"; t.autofit = False
    for c, txt in zip(t.rows[0].cells, ("Nº", "Quando", "O que fazer", "Arquivo ou tela", "Situação")):
        c.text = ""; r = c.paragraphs[0].add_run(txt); r.bold = True
    for item in itens:
        cells = t.add_row().cells
        for c, txt in zip(cells, list(item) + [situacao.get(item[0], "")]):
            c.text = txt
    larg = [1.2, 3.5, 12.5, 6.0, 3.5]
    for col, w in zip(t.columns, larg):
        col.width = docx.shared.Cm(w)
    for row in t.rows:
        for c, w in zip(row.cells, larg):
            c.width = docx.shared.Cm(w)
    d.add_paragraph()
    d.add_paragraph("Resolvido: o item sai desta lista na próxima atualização, e o documento vai para Documentos_SisCMJ\\Historico.")
    for bloco in final:   # cada bloco: (título, texto, texto...)
        d.add_heading(bloco[0], level=2)
        for txt in bloco[1:]:
            d.add_paragraph(txt)
    d.save(os.path.join(ATUAL, nome))
    marcas = json.load(open(MARCAS, encoding="utf-8")) if os.path.exists(MARCAS) else {}
    marcas[nome] = _marca(os.path.join(ATUAL, nome))
    json.dump(marcas, open(MARCAS, "w", encoding="utf-8"), indent=1)

MENSAGEM_SICREDI = (
    "Mensagem pronta para o gerente do Sicredi (itens 8e, 8b, 8f e 8g)",
    "Olá! Vamos passar a emitir os boletos das nossas empresas pelo nosso próprio sistema, pela API de Cobrança do Sicredi. "
    "São a Orion Incorporadora (beneficiário 73623), a Opera Incorporadora (77315) e a Music Incorporadora (94652), todas na cooperativa 0217, posto 55. "
    "Para isso, precisamos da ajuda da cooperativa em quatro pontos:",
    "1. Hoje os boletos são feitos dentro do site do Sicredi. Quando ligarmos a API no mesmo beneficiário, os boletos já feitos no site continuam "
    "valendo até serem pagos? E ainda poderemos emitir pelo site?",
    "2. O byte de geração 3 do nosso número está livre nas três empresas?",
    "3. A liberação da API de Cobrança para a Orion e a Music (a da Opera já foi aberta). Cada empresa terá a sua aplicação no portal do Sicredi.",
    "4. As tarifas de registro, liquidação e baixa de cada boleto.",
    "O item 1 é o mais importante: precisamos da resposta antes de ligar a API. Obrigada!",
)

MENSAGEM_CONTADOR = (
 "Mensagem pronta para o contador (item 22)",
 "Olá! Precisamos da sua orientação sobre as vendas de imóveis da Orion, da Opera e da Music a partir de 2027:",
 "1. A nota fiscal da venda de imóvel (NF-e ABI, modelo 77) está prevista para 1º de março de 2027. Quem vai emitir: vocês ou a CMJ?",
 "2. Cada obra fica no RET ou no regime normal? Vale a pena pedir o RET para as que ainda não têm?",
 "3. Nas vendas feitas antes de 2027, com parcelas ainda a receber, o que muda?",
 "4. A partir de janeiro, há CBS sobre as parcelas recebidas? Quais dados vocês precisam receber por mês, e até que dia?",
 "5. A DIMOB das vendas de 2026 vence em 26 de fevereiro de 2027. Vocês já têm os dados ou precisam de um relatório nosso?",
 "Obrigada!",
)

if __name__ == "__main__":
    import sys
    os.makedirs(ATUAL, exist_ok=True)
    conferir_paineis(["RENATA_00_LEIA_PRIMEIRO_Pendencias.docx", "CELSO_00_LEIA_PRIMEIRO_Pendencias.docx"])
    if "--so-paineis" not in sys.argv:   # não regravar documentos que a Renata já pode estar respondendo
        copiar_docs()
    painel("RENATA_00_LEIA_PRIMEIRO_Pendencias.docx", "Renata", PAINEL_RENATA,
           "Como devolver: responda no próprio arquivo e acrescente _RESPONDIDO no fim do nome "
           "(ex.: RENATA_04_Lancamentos_com_Data_Futura_RESPONDIDO.xlsx). O Claude aplica e arquiva. "
           "Dúvidas e melhorias continuam na conversa \"Renata - Dúvidas e Aprimoramento\".", (MENSAGEM_CONTADOR, MENSAGEM_SICREDI), SITUACAO_RENATA)
    painel("CELSO_00_LEIA_PRIMEIRO_Pendencias.docx", "Celso", PAINEL_CELSO,
           "Quando terminar um documento seu, acrescente _FEITO no fim do nome. O Claude confere e arquiva.")
    print(sorted(os.listdir(ATUAL)))
