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
import shutil, os, datetime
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
     "RENATA_01_Primeiro_Dia.docx (vem em seguida)"),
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
    ("6", "Sem pressa", "53 lançamentos que vieram do Access já baixados, mas com data futura. Anote na "
     "coluna \"O que fazer\" (data certa, estornar ou está certo).", "RENATA_04_Lancamentos_com_Data_Futura.xlsx"),
    ("7", "Para o boleto (versão 3.6)", "Com o Celso: convênio Sicredi de cada empresa, um boleto e um "
     "arquivo de retorno reais com o último nosso número, as regras da cobrança (multa, juros, protesto) e o "
     "texto do e-mail ao cliente.", "—"),
]
PAINEL_CELSO = [
    ("1", "Hoje 20/12", "D6: atalho do SisCMJ nos computadores do escritório da CMJ (mesma rede do servidor, sem NetBird: https://192.168.1.50:5443/) e tirar o atalho do Access da área de trabalho. Ícone da CMJ no atalho: instalacao\\icone\\aplicar_icone_SisCMJ.cmd + SisCMJ.ico (como administrador, depois do preparar). Renata em casa: só conferir o atalho dela pelo NetBird (instalado em 05/12).", "—"),
    ("2", "Segunda 21/12", "Primeiro dia: backup das 23h, resumo das 07h30, primeiros lançamentos da Renata, "
     "prévia da baixa automática. Decisão do plano de volta até as 14h.",
     "CELSO_01_Primeiro_Dia_Conferencias.docx (vem em seguida)"),
    ("3", "Primeira semana", "Sugestões do Claude para aprovar: não instalar versão nova antes de uns 5 dias "
     "estáveis; restaurar uma vez o backup oficial num banco separado; conferir todo dia o saldo de cada banco "
     "com o extrato.", "—"),
    ("4", "Com a CMJ", "Servidor: senha do Windows, nobreak e tela 1280×720 (emulador de HDMI).", "—"),
    ("5", "Versão 3.6", "Boleto Sicredi; P49 (Renata corrige o saldo inicial da conta); P50 (número único "
     "nos parâmetros); Arquivo morto (consulta, relatório e \"Retornar ao movimento\"). Ícone da CMJ já embutido no preparar_computador_usuario e no _externo. Você ainda vai passar "
     "mais instruções.", "—"),
    ("6", "Depois (a decidir)", "Pedidos guardados: P35 pagamentos sem nota e caixa em dinheiro; P37 aviso de "
     "falta de nota fiscal; P38 aviso de anexos que vencem; P40 renegociação de parcela; P43 envio programado "
     "de relatórios; P09 pagamento a maior da parcela; módulos Imóveis, Vendas, Compras, Cobrança, Custos de "
     "obra e Painel.", "docs\\requisitos\\Pedidos_Futuros.md"),
]

def painel(nome, para, itens, combinado):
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
    t = d.add_table(rows=1, cols=5); t.style = "Table Grid"
    for c, txt in zip(t.rows[0].cells, ("Nº", "Quando", "O que fazer", "Arquivo ou tela", "Situação")):
        c.text = ""; r = c.paragraphs[0].add_run(txt); r.bold = True
    for item in itens:
        cells = t.add_row().cells
        for c, txt in zip(cells, list(item) + [""]):
            c.text = txt
    larg = [1.2, 3.5, 12.5, 6.0, 3.5]
    for row in t.rows:
        for c, w in zip(row.cells, larg):
            c.width = docx.shared.Cm(w)
    d.add_paragraph()
    d.add_paragraph("Resolvido: o item sai desta lista na próxima atualização, e o documento vai para Documentos_SisCMJ\\Historico.")
    d.save(os.path.join(ATUAL, nome))

if __name__ == "__main__":
    os.makedirs(ATUAL, exist_ok=True)
    copiar_docs()
    painel("RENATA_00_LEIA_PRIMEIRO_Pendencias.docx", "Renata", PAINEL_RENATA,
           "Como devolver: responda no próprio arquivo e acrescente _RESPONDIDO no fim do nome "
           "(ex.: RENATA_02_Inclusoes_Apos_a_Virada_RESPONDIDO.docx). O Claude aplica e arquiva. "
           "Dúvidas e melhorias continuam na conversa \"Renata - Dúvidas e Aprimoramento\".")
    painel("CELSO_00_LEIA_PRIMEIRO_Pendencias.docx", "Celso", PAINEL_CELSO,
           "Quando terminar um documento seu, acrescente _FEITO no fim do nome. O Claude confere e arquiva.")
    print(sorted(os.listdir(ATUAL)))
