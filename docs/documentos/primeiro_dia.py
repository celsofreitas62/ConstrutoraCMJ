# -*- coding: utf-8 -*-
"""O3 (21/12/2026): documentos do primeiro dia do SisCMJ oficial na CMJ.
Gera em Documentos_SisCMJ\\ATUAL: RENATA_01_Primeiro_Dia.docx e CELSO_01_Primeiro_Dia_Conferencias.docx."""
import os, docx
from docx.shared import Pt, Cm
from docx.enum.section import WD_ORIENT

ATUAL = os.path.join("Documentos_SisCMJ", "ATUAL")

def novo(titulo, sub):
    d = docx.Document()
    s = d.sections[0]
    s.orientation = WD_ORIENT.LANDSCAPE; s.page_width, s.page_height = Cm(29.7), Cm(21)
    for m in ("left_margin", "right_margin", "top_margin", "bottom_margin"): setattr(s, m, Cm(1.5))
    st = d.styles["Normal"]; st.font.name = "Calibri"; st.font.size = Pt(12)
    d.add_heading(titulo, level=1)
    d.add_paragraph(sub)
    return d

def tabela(d, cab, linhas, larg):
    t = d.add_table(rows=1, cols=len(cab)); t.style = "Table Grid"
    for c, x in zip(t.rows[0].cells, cab):
        c.text = ""; c.paragraphs[0].add_run(x).bold = True
    for l in linhas:
        for c, x in zip(t.add_row().cells, l): c.text = x
    for r in t.rows:
        for c, w in zip(r.cells, larg): c.width = Cm(w)
    d.add_paragraph()

def renata():
    d = novo("Renata: primeiro dia no SisCMJ oficial (segunda, 21/12/2026)",
             "Desde hoje o SisCMJ é o sistema oficial da CMJ. O Access foi encerrado: não lance mais nada nele "
             "(a cópia final fica guardada só para consulta).")
    d.add_heading("Como entrar", level=2)
    d.add_paragraph("Pelo atalho SisCMJ, com o ícone da CMJ, na área de trabalho (em casa ele entra pelo NetBird; "
                    "no escritório, pela rede da CMJ). Usuário e senha: os seus do SisCMJ.")
    d.add_heading("O que fazer hoje", level=2)
    tabela(d, ("Nº", "O que fazer", "Onde (código da tela)", "Feito?"), [
        ("1", "Ler o e-mail \"Resumo diário\" que chega às 07h30 no escritorio.cmj@gmail.com. Se vier \"Atenção\", avise o Celso.", "E-mail", ""),
        ("2", "Conferir o saldo de cada conta bancária com o extrato do banco de hoje cedo.", "Bancos › Extrato e saldos (BCO-0005)", ""),
        ("3", "Fazer os lançamentos do dia normalmente: contas a pagar e a receber.", "Financeiro › Contas a pagar (FIN-0002) e a receber (FIN-0003)", ""),
        ("4", "Fazer pelo menos uma baixa (pagamento ou recebimento) e conferir se o saldo da conta mudou certo.", "Na ficha da conta a pagar ou a receber", ""),
        ("5", "Importar o extrato do banco (OFX). Na prévia da baixa automática, confirme só as linhas que estiverem certas.", "Bancos › Conciliação (BCO-0007)", ""),
        ("6", "No fim do dia: olhar a aba Baixas automáticas e conferir de novo o saldo das contas com o extrato.", "BCO-0007 e BCO-0005", ""),
    ], (1.2, 14.5, 8.0, 2.5))
    d.add_heading("Se algo der errado", level=2)
    d.add_paragraph("Avise o Celso na hora, principalmente antes das 14h, se: o sistema não abrir, não gravar, ou algum "
                    "saldo ficar diferente do extrato sem explicação. Até as 14h de hoje ainda dá para voltar ao Access; "
                    "depois disso, tudo se corrige dentro do SisCMJ.")
    d.add_paragraph("Dúvidas: continue na conversa \"Renata - Dúvidas e Aprimoramento\" (comece com \"duvida:\").")
    d.add_heading("Anote aqui o que estranhar", level=2)
    tabela(d, ("Hora", "Tela (código)", "O que aconteceu ou o que você esperava"),
           [("", "", "")] * 8, (2.5, 5.0, 18.7))
    d.add_paragraph("Ao terminar, acrescente _RESPONDIDO no fim do nome deste arquivo. O Claude lê, resolve e arquiva.")
    d.save(os.path.join(ATUAL, "RENATA_01_Primeiro_Dia.docx"))

def celso():
    d = novo("Celso: primeiro dia, conferências (segunda, 21/12/2026)",
             "Módulo E do passo a passo da virada. No servidor, tudo pelo AnyViewer. Combinado: nenhuma versão nova "
             "(3.6) antes de alguns dias rodando, salvo erro de programa.")
    tabela(d, ("Nº", "Quando", "O que conferir", "Onde (caminho completo ou tela)", "OK?"), [
        ("1", "07h30", "Chegou o \"Resumo diário\" para você, a construtora e o escritorio.cmj. Se vier \"Atenção\": abrir o Log de erros e resolver hoje.",
         "celsofreitas62@gmail.com; no sistema: Sistema › Log de erros (SIS-0015)", ""),
        ("2", "Manhã", "Backup das 23h de domingo (20/12): o arquivo completo existe nas duas pastas e no Google Drive da CMJ.",
         "Servidor: D:\\SisCMJ_Backup\\ e C:\\SisCMJ\\Backup\\2026_12\\; no Google Drive da CMJ, a cópia sincronizada da pasta C:\\SisCMJ\\Backup\\2026_12\\; tela Sistema › Backups e restauração (SIS-0020)", ""),
        ("3", "Manhã", "As rotinas da madrugada rodaram sem erro: ocorrências mensais (05h40), entregas do livro caixa (06h15), lixeira (06h40), resumo diário (07h30).",
         "Sistema › Rotinas automáticas (SIS-0005)", ""),
        ("4", "Manhã", "Nenhum e-mail preso ou com erro.", "Sistema › E-mails enviados (SIS-0013)", ""),
        ("5", "Manhã", "Acompanhar a Renata: primeiros lançamentos, uma baixa e a importação do OFX com a prévia da baixa automática.",
         "Bancos › Conciliação (BCO-0007); Financeiro › Contas a pagar e a receber (FIN-0002 e FIN-0003)", ""),
        ("6", "Até 14h", "DECISÃO: fica no SisCMJ? Volta ao Access só se o sistema não abrir ou não gravar, ou se algum saldo ficar diferente do extrato sem explicação.",
         "Se voltar: avisar o Claude, que passa os passos (restaurar o banco de antes e a Renata refaz no Access o que lançou hoje)", ""),
        ("7", "Fim do dia", "Baixas automáticas do dia conferidas e saldo de cada banco igual ao extrato.",
         "Bancos › Conciliação, aba Baixas automáticas (BCO-0007); Bancos › Extrato e saldos (BCO-0005)", ""),
        ("8", "Fim do dia", "Avisar o Claude como foi, para fechar o módulo E (diário e lembrete).", "Esta conversa", ""),
    ], (1.2, 2.5, 11.0, 9.5, 2.0))
    d.add_paragraph("Ao terminar, acrescente _FEITO no fim do nome deste arquivo.")
    d.save(os.path.join(ATUAL, "CELSO_01_Primeiro_Dia_Conferencias.docx"))

if __name__ == "__main__":
    renata(); celso(); print(sorted(os.listdir(ATUAL)))
