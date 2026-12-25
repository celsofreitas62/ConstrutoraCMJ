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
    ("1", "Segunda 21/12", "Primeiro dia no SisCMJ oficial: o que fazer e o que conferir.",
     "RENATA_01_Primeiro_Dia.docx"),
    ("2", "Primeira semana", "Inclusões depois da virada (14 itens): conta da aplicação, centro de custo das "
     "aplicações, \"Concilia pelo extrato\", regras de classificação, pendência da venda da Music, permutas. "
     "Marque \"Feito\" em cada linha.", "RENATA_02_Inclusoes_Apos_a_Virada.docx"),
    ("3", "Quando houver", "Aplicações financeiras: como cadastrar, aplicar, resgatar e tirar o "
     "demonstrativo do trimestre (IR e CSLL). É para consulta.", "RENATA_03_Aplicacoes_Financeiras_Passo_a_Passo.docx"),
    ("4", "Primeira semana", "Saldo das 5 contas Caixa contábil: ficaram com 0 provisório na virada. "
     "Informe o saldo de cada uma (pode escrever aqui na coluna Situação).", "—"),
    ("5", "Antes do boleto (versão 3.6)", "Endereços sem número: corrigir pela tela Cadastros › Parceiros, "
     "aba Pendências de cadastro. Comece pelos 9 clientes ativos: o boleto só sai com o endereço completo.",
     "Tela do sistema"),
    ("6", "Primeira semana, todo dia", "Conferir o saldo de cada banco com o extrato e, no fim do dia, a aba Baixas automáticas.", "Bancos › Extrato e saldos (BCO-0005) e Bancos › Conciliação (BCO-0007)"),
    ("7", "Sem pressa", "53 lançamentos que vieram do Access já baixados, mas com data futura. Anote na "
     "coluna \"O que fazer\" (data certa, estornar ou está certo).", "RENATA_04_Lancamentos_com_Data_Futura.xlsx"),
    ("8", "Para o boleto (versão 3.6): já pode adiantar", "BOLETO SICREDI: peça ao gerente da cooperativa os itens 8a a 8g e 8l "
     "(há uma mensagem pronta no fim deste documento) e escreva a resposta na coluna Situação, por empresa. Não escreva senhas "
     "nem chaves de acesso aqui: anote só \"recebido\" e passe direto ao Celso.", "Cooperativa Sicredi 0217"),
    ("8a", "Boleto: cooperativa", "Confirmar os dados de cobrança. Orion: posto 55, beneficiário 73623, conta 73623-5. Opera: posto 55, "
     "beneficiário 77315, conta 77315-4. Music: posto 55, beneficiário 94652, conta 94652-1. Alguma outra empresa (Construtora, Holding) "
     "também vai emitir boleto? Se sim, os mesmos dados dela.", "—"),
    ("8b", "Boleto: cooperativa", "Último nosso número usado por cada empresa em 2026 e quais \"bytes de geração\" (de 2 a 9) já foram usados. "
     "Vamos usar o byte 3, só pela API: a cooperativa confirma que está livre?", "—"),
    ("8c", "Boleto: cooperativa", "Quem imprime e entrega o boleto é a CMJ (não o banco). Confirmar que o cadastro de cada empresa está assim.", "—"),
    ("8d", "Boleto: cooperativa", "Boleto com QR Code PIX (boleto híbrido): está liberado para cada empresa? Se não, pedir a liberação.", "—"),
    ("8e", "Boleto: cooperativa", "Boletos já feitos no site do Sicredi: quando ligarmos a API na mesma conta de cobrança, eles continuam valendo até "
     "serem pagos? E ainda dá para emitir pelo site? (O pedido anterior deste item, sobre CNAB 240, não é mais necessário.)", "—"),
    ("8f", "Boleto: cooperativa", "API de Cobrança do Sicredi: a da Opera já foi aberta pelo Sicredi (24/12). Falta pedir a mesma liberação para a Orion e a Music.", "—"),
    ("8g", "Boleto: cooperativa", "Tarifas: quanto custa cada boleto registrado, liquidado e baixado, e se o boleto vencido é baixado sozinho "
     "pelo banco (depois de quantos dias).", "—"),
    ("8l", "Boleto: cooperativa", "Chave PIX aleatória da conta Sicredi de cada empresa (36 letras e números, com traços; não serve CNPJ, telefone nem "
     "e-mail). Sem ela o boleto não sai com QR Code. Ela só serve para receber: não é senha e pode escrever aqui.", "—"),
    ("8h", "Boleto: arquivos", "O arquivo de retorno NÃO é mais pedido: você avisou que os boletos são feitos dentro do site do Sicredi. "
     "Se puder, salve só um boleto já emitido no site, em PDF, de cada empresa. Salve nesta mesma pasta, com o nome "
     "começando por RENATA_05_ (ex.: RENATA_05_Boleto_Orion.pdf).", "Site do Sicredi: Cobrança, imprimir boletos"),
    ("8i", "Boleto: contador", "Espécie do documento que sai no boleto das parcelas de venda: duplicata mercantil (DMI), duplicata de serviço (DSI), "
     "recibo (RC) ou outros (OS)?", "—"),
    ("8j", "Boleto: CMJ confirma", "Regras já informadas por vocês, só confirmar: multa 2%, juros 1% ao mês a partir do dia seguinte ao vencimento, "
     "sem protesto e sem negativação, desconto só caso a caso.", "—"),
    ("9", "Já pode: a 3.6 chegou em 25/12", "(1) Lançamento pago no parceiro errado: use o botão Corrigir parceiro na ficha. Muda só o parceiro; "
     "o pagamento fica como está e nenhum estorno aparece. (2) Voltar da movimentação do parceiro agora volta para o mesmo parceiro, com os mesmos filtros.",
     "Cadastros › Parceiros (CAD-0003) e ficha do lançamento"),
    ("10", "Já pode: a 3.6 chegou em 25/12", "Contatos no fim dos e-mails: em cada empresa, aba Rodapé dos e-mails, escreva "
     "os contatos que o cliente e o contador devem ver (e-mail, telefone, site), um por linha. Já "
     "começa a sair nos e-mails.", "Cadastros › Empresas"),
    ("11", "Já pode: a 3.6 chegou em 25/12", "Aviso de falta de nota fiscal e de documentos que vencem (seus pedidos): quadro "
     "Documentos na tela inicial e e-mail às 07h20. Confira no plano de contas a marca \"Dispensa nota fiscal\": folha, encargos, "
     "impostos e retiradas já vêm marcados; marque as outras contas que não têm nota. Para certidões, alvarás e seguros, "
     "anexe na ficha com a validade preenchida.", "Cadastros › Plano de contas"),
    ("12", "Agora (falta para o recibo e o boleto)", "Recibo e boleto: em cada empresa, preencha o endereço completo, a cidade e a UF, e confira a razão social e o CNPJ (a Opera "
     "está como \"Opera Residences\"; no boleto sai a razão social). Sem isso o boleto não é emitido e o recibo sai sem o lugar do recebimento.", "Cadastros › Empresas"),
    ("13", "Já pode: a 3.6 chegou em 25/12", "Recibo de recebimento: botão Recibo depois de receber e na aba Baixas, para imprimir, baixar em "
     "PDF ou enviar por e-mail ao cliente. O e-mail vai para os contatos marcados \"Recebe cobrança\" (sem eles, o principal): confira os "
     "clientes ativos. Leia também o assunto e a mensagem que vão ao cliente (parâmetros nº 197 e 198) e mude se quiser. Os textos do e-mail do boleto e a instrução impressa nele já estão prontos (parâmetros nº 204 a 208): não precisa mais escrever nem ver com a Danielle, só ler e mudar se quiser.",
     "Cadastros › Parceiros e Sistema › Configuração › Parâmetros"),
    ("14", "Já pode: a 3.6 chegou em 25/12", "Cheques emitidos antes da virada e ainda não descontados: faça a lista (conta, nº do cheque, "
     "valor, data). Diga também, por conta, se o saldo inicial que você informou era o do extrato do banco (sem abater os cheques) ou já "
     "com os cheques abatidos. Use o botão \"Cheque em trânsito\" para eles entrarem no saldo e na conciliação, sem mudar a data. "
     "Se o cheque já estava abatido do saldo inicial, não marque.", "Bancos › Extrato e saldos (BCO-0005)"),
    ("15", "Liberado em 25/12", "Já pode estornar pagamento, recebimento e transferência com data anterior a 21/12/2026: o erro que mudava o saldo de hoje foi corrigido na 3.6. "
     "Os parceiros que vieram do Access agora aparecem com o tipo (cliente, fornecedor, funcionário), pela marca que já tinham.", "Contas a pagar, a receber e Transferências"),
    ("16", "Já pode: a 3.6 chegou em 25/12", "Fechamento contábil (seu pedido): tela nova que mostra, por empresa, o que falta no mês, baixa um pacote para a contabilidade "
     "e fecha o mês. O pacote leva: livro caixa, notas fiscais, receitas recebidas, extratos do banco e os arquivos anexados aos pagamentos. "
     "Pergunta: falta algum documento que o Camilo pede todo mês?", "Financeiro › Fechamento contábil (FIN-0016)"),
    ("17", "Já pode: a 3.6 chegou em 25/12", "Conferência diária: todo dia, às 07:10, o sistema procura erros nos lançamentos (data futura, repetidos, totais que não batem) "
     "e manda e-mail para construtora.m.judice@gmail.com só quando acha caso novo. O primeiro e-mail pode vir com mais casos, por causa do que veio do Access. Corrigido, o caso sai sozinho; se estiver certo assim, marque e clique em Ignorar.", "Financeiro › Conferência diária (FIN-0017)"),
    ("18", "Conferir", "Riber Bond, parcela 6/6 de R$ 9.784,17, com vencimento em 20/05/2027: depois do seu estorno ela ficou em aberto no contas a pagar. "
     "Se foi paga no cartão, como você escreveu no estorno, cancele esse lançamento; se ainda vai ser paga, deixe como está. "
     "Confira também se as parcelas 2/6 a 5/6 estão certas.", "Contas a pagar"),
    ("19", "Conferir", "O saldo de duas contas foi corrigido em 24/12, às 18h40: Sicredi Opera passou de R$ 3.567,77 para R$ 33.567,77 e Sicredi Orion de "
     "R$ 22.822,12 para R$ 3.253,78. O motivo foi um erro da versão anterior, já corrigido: os seus estornos de 21/12 (Riber Bond) e de 23/12 (Carlos Augusto), de pagamentos e recebimentos "
     "anteriores a 21/12, tinham mudado o saldo por engano. Compare o saldo das duas contas com o extrato do banco. Se não bater, não faça lançamento de ajuste nem mude o saldo inicial: "
     "escreva aqui a conta e a diferença.", "Bancos › Extrato e saldos (BCO-0005)"),
    ("20", "Contador: pagamento a maior", "Quando o cliente paga mais que a parcela, a sobra vai virar crédito dele (chega com a versão 3.6). "
     "Pergunte ao contador: essa sobra é receita no dia em que o dinheiro entra, ou só quando for usada em outra parcela? "
     "Por enquanto o valor inteiro entra no livro caixa e nas receitas recebidas no dia do recebimento. Não precisa de pressa: "
     "se a resposta for outra, o Claude ajusta.", "—"),
    ("21", "Antes do módulo de Vendas", "VENDA DE IMÓVEIS: três regras em que o contrato-modelo e o que vocês informaram em novembro não dizem a mesma coisa. "
     "Confirme com os proprietários como a CMJ faz na prática e escreva na coluna Situação de cada linha (21a a 21c).", "Contrato de venda"),
    ("21a", "Vendas: troca do índice", "Quando o reajuste das parcelas passa do INCC-M para o IGP-M? No contrato (cláusula 7ª), é no mês seguinte à certidão de construção "
     "(habite-se). Vocês informaram que é na entrega das chaves. Qual das duas datas vale?", "—"),
    ("21b", "Vendas: juros depois da obra", "Depois da obra pronta, o contrato (cláusula 20) prevê, além do IGP-M, juros de 1% ao mês pela Tabela Price sobre as parcelas "
     "que ainda faltam. Vocês informaram só o IGP-M. A CMJ cobra esses juros? Sempre, nunca ou depende do contrato?", "—"),
    ("21c", "Vendas: parcela em atraso", "Multa de 2% e juros de 1% ao mês já estão confirmados (item 8j). Falta saber sobre qual valor. No contrato (cláusula 8ª): primeiro corrige a "
     "parcela pelo índice até o dia do pagamento, depois calcula os juros sobre o valor corrigido e, por fim, a multa sobre o valor já com juros. Vocês informaram juros e multa direto "
     "sobre o valor da parcela. Qual das duas contas a CMJ faz?", "—"),
]
# O que ela já escreveu na coluna Situação: volta igual em cada geração, até o item sair da lista.
SITUACAO_RENATA = {   # painel salvo por ela em 22/12/2026, 14h48
    "8a": "OK Construtora não emite boletos por enquanto",
    "8j": "OK",
    "9": "Fiz estorno de parcelas no parceiro Riber Bond. Não tem movimentação neste parceiro.",
}
PAINEL_CELSO = [
    ("1", "Virada", "CONCLUÍDA em 21/12: SisCMJ aprovado e em uso definitivo na CMJ. Falta só acrescentar _FEITO "
     "no nome do documento ao lado.", "CELSO_01_Primeiro_Dia_Conferencias.docx"),
    ("2", "Agora", "Provar que o backup da CMJ volta: trazer o arquivo do servidor, restaurar no notebook num banco separado e mandar o resultado ao Claude.", "CELSO_05_Restaurar_Backup.txt"),
    ("3", "Com a CMJ", "Servidor: senha do Windows, nobreak e tela 1280×720 (emulador de HDMI).", "—"),
    ("4", "Versão 3.6", "INSTALADA na CMJ em 25/12, com as telas novas ligadas. As telas novas e a ajuda foram abertas e estão certas (módulo D). Falta, em 26/12, conferir os e-mails da manhã e o backup (módulo E). Depois, acrescentar _FEITO no nome do documento ao lado.", "CELSO_04_Instalar_3.6.txt"),
    ("5", "Depois (a decidir)", "Pedidos guardados: P35 pagamentos sem nota e caixa em dinheiro; "
     "P43 envio programado "
     "de relatórios; módulos Imóveis, Vendas, Compras, Custos de "
     "obra e Painel.", "docs\\requisitos\\Pedidos_Futuros.md"),
    ("6", "A decidir", "Os arquivos anexados no sistema (notas, contratos, comprovantes) ficam numa pasta do servidor e NÃO entram no backup do banco. "
     "Sugestão do Claude: copiar essa pasta todo dia junto com o backup das 23h.", "Servidor: pasta do parâmetro nº 122"),
    ("7", "Boleto Sicredi (B8)", "A conferência com o Sicredi foi feita em 24/12, às 13h10, com a chave de testes da OPERA, e deu certo. "
     "Falta: 1) a chave de PRODUÇÃO da Opera, que você já pediu ao Sicredi (24/12); NÃO escrever chave na conversa, em documento, em imagem nem no Google Drive; "
     "2) no servidor (já na 3.6), digitar a chave no configurar_sicredi.cmd, escolhendo a Opera; "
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
    if final:
        d.add_heading(final[0], level=2)
        for txt in final[1:]:
            d.add_paragraph(txt)
    d.save(os.path.join(ATUAL, nome))
    marcas = json.load(open(MARCAS, encoding="utf-8")) if os.path.exists(MARCAS) else {}
    marcas[nome] = _marca(os.path.join(ATUAL, nome))
    json.dump(marcas, open(MARCAS, "w", encoding="utf-8"), indent=1)

MENSAGEM_SICREDI = (
    "Mensagem pronta para o gerente do Sicredi (itens 8a a 8g e 8l)",
    "Olá! Vamos passar a emitir os boletos das nossas empresas pelo nosso próprio sistema, e para isso precisamos da ajuda da cooperativa. "
    "São a Orion Incorporadora (beneficiário 73623), a Opera Incorporadora (77315) e a Music Incorporadora (94652), todas na cooperativa 0217, posto 55.",
    "Para cada uma, você pode nos informar:",
    "1. Se os dados acima estão certos e se o cadastro está como \"boleto emitido e entregue pelo beneficiário\".",
    "2. O último nosso número usado em 2026 e se o byte de geração 3 está livre.",
    "3. Se o boleto híbrido, com QR Code PIX, está liberado (se não, pedimos a liberação).",
    "4. A liberação da API de Cobrança para a Orion e a Music (a da Opera já foi aberta). Cada empresa terá a sua aplicação no portal do Sicredi.",
    "5. As tarifas de registro, liquidação e baixa, e se o boleto vencido é baixado automaticamente (e em quantos dias).",
    "6. Como gerar a chave PIX aleatória da conta de cada empresa, para o QR Code do boleto.",
    "7. Hoje os boletos são feitos dentro do site do Sicredi. Quando ligarmos a API no mesmo beneficiário, os boletos já feitos no site continuam "
    "valendo até serem pagos? E ainda poderemos emitir pelo site?",
    "O item 7 é o mais importante: precisamos da resposta antes de ligar a API. Obrigada!",
)

if __name__ == "__main__":
    import sys
    os.makedirs(ATUAL, exist_ok=True)
    conferir_paineis(["RENATA_00_LEIA_PRIMEIRO_Pendencias.docx", "CELSO_00_LEIA_PRIMEIRO_Pendencias.docx"])
    if "--so-paineis" not in sys.argv:   # não regravar documentos que a Renata já pode estar respondendo
        copiar_docs()
    painel("RENATA_00_LEIA_PRIMEIRO_Pendencias.docx", "Renata", PAINEL_RENATA,
           "Como devolver: responda no próprio arquivo e acrescente _RESPONDIDO no fim do nome "
           "(ex.: RENATA_02_Inclusoes_Apos_a_Virada_RESPONDIDO.docx). O Claude aplica e arquiva. "
           "Dúvidas e melhorias continuam na conversa \"Renata - Dúvidas e Aprimoramento\".", MENSAGEM_SICREDI, SITUACAO_RENATA)
    painel("CELSO_00_LEIA_PRIMEIRO_Pendencias.docx", "Celso", PAINEL_CELSO,
           "Quando terminar um documento seu, acrescente _FEITO no fim do nome. O Claude confere e arquiva.")
    print(sorted(os.listdir(ATUAL)))
