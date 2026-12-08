# -*- coding: utf-8 -*-
"""
Gera o passo a passo da implantação da versão 3.1 na CMJ (2.9 -> 3.1, banco de TESTE), para o Celso
abrir no servidor pelo Word. Vai junto do pacote, na pasta instalacao\\teste_cmj.
v1.0 - 08/12/2026 - Claude, para o Celso (etapa P02f5). Mesma fonte: claude/Implantacao_3.1_CMJ.md (projeto).
Uso: python gerar_implantacao_3_1.py <pasta_raiz_SistemaCMJ>
"""
import os, sys
from docx import Document
from docx.shared import Pt, Cm, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml.ns import qn

RAIZ = sys.argv[1]
ARQ = os.path.join(RAIZ, 'instalacao', 'teste_cmj', 'Implantacao_3.1_CMJ.docx')
PACOTE = 'SisCMJ_3.1.0_20261208_1513'

d = Document()
s = d.sections[0]
s.page_width, s.page_height = Cm(21), Cm(29.7)
for mg in ('left_margin', 'right_margin', 'top_margin', 'bottom_margin'): setattr(s, mg, Cm(2))
st = d.styles['Normal']; st.font.name = 'Calibri'; st.font.size = Pt(11)
st.element.rPr.rFonts.set(qn('w:eastAsia'), 'Calibri')
p = s.footer.paragraphs[0]; p.text = 'SisCMJ – Implantação da versão 3.1 na CMJ – 08/12/2026'
p.alignment = WD_ALIGN_PARAGRAPH.CENTER; p.runs[0].font.size = Pt(8); p.runs[0].font.color.rgb = RGBColor(0x66, 0x66, 0x66)

def item(txt, nivel=0):
    p = d.add_paragraph(); p.paragraph_format.left_indent = Cm(0.6 + nivel * 0.8)
    p.paragraph_format.first_line_indent = Cm(-0.6); p.paragraph_format.space_after = Pt(3)
    p.add_run('☐  ' if nivel == 0 else '•  ')
    partes = txt.split('**')
    for i, t in enumerate(partes):
        r = p.add_run(t); r.bold = (i % 2 == 1)

def codigo(txt):
    for linha in txt.split('\n'):
        p = d.add_paragraph(); p.paragraph_format.left_indent = Cm(1.2); p.paragraph_format.space_after = Pt(0)
        r = p.add_run(linha); r.font.name = 'Consolas'; r.font.size = Pt(10)
    d.add_paragraph().paragraph_format.space_after = Pt(0)

def texto(txt):
    p = d.add_paragraph()
    for i, t in enumerate(txt.split('**')):
        r = p.add_run(t); r.bold = (i % 2 == 1)

d.add_heading('Implantação da versão 3.1 na CMJ', level=1)
texto(f'De 2.9 para 3.1, banco de **TESTE**. Quem faz: Celso (notebook e servidor pelo AnyDesk). '
      f'Tempo: cerca de 1 hora hoje e mais 10 minutos amanhã. Pacote: **{PACOTE}** (testes das telas 77/0).')
texto('Ensaio na máquina virtual pulado: o atualizar.ps1 e o instalar_servico.ps1 não mudaram desde a 2.9 (conferido no Git). '
      'Se algo der errado, abrir a conversa e colar a mensagem do atualizar.cmd.')

d.add_heading('Módulo A – No notebook (10 min)', level=2)
item('Rodar **C:\\SistemaCMJ\\enviar_github.cmd** (envia os commits que faltam).')
item(f'Compactar a pasta **C:\\SisCMJ_Publicacao\\{PACOTE}** em .zip.')
item('Levar junto, fora do .zip, os dois arquivos da pasta **C:\\SistemaCMJ\\instalacao\\teste_cmj**: '
     '**P02f_Habilitar_3_1_Teste.sql** (não vem no pacote) e **este documento**.')
item('Subir tudo para o seu Google Drive.')
item('Combinar o horário com a Renata: o sistema fica fora do ar de 1 a 3 minutos (até uns 10 com o backup de segurança).')

d.add_heading('Módulo B – Atualizar no servidor (20 a 30 min)', level=2)
item('Pelo AnyDesk: baixar o .zip e extrair em **C:\\SisCMJ_Instalacao\\**, ao lado da pasta da 2.9.')
item('Abrir o **LEIA-ME.txt** e conferir: programa e banco **3.1**.')
item('Conferir espaço livre no **D:** (o backup de segurança vai para D:\\SisCMJ_Backup\\Atualizacao\\).')
item('Abrir o Terminal (PowerShell) **como administrador** e rodar:')
codigo(f'cd C:\\SisCMJ_Instalacao\\{PACOTE}\n.\\atualizar.cmd')
item('Ver quem está usando o sistema (ele mostra), ler a nota e confirmar.')
item('Esperar **ATUALIZAÇÃO CONCLUÍDA**.')
item('**ATUALIZAÇÃO DESFEITA** = ele voltou sozinho para a 2.9: colar a mensagem na conversa '
     '(registro em instalacao\\atualizacao_<data>.log e master_<data>.txt).', 1)
item('Se aparecer o aviso **"certificado NOVO"**, anotar: ver o módulo E.', 1)

d.add_heading('Módulo C – Habilitar e conferir (10 a 15 min)', level=2)
item('No SSMS do servidor: abrir o **P02f_Habilitar_3_1_Teste.sql** e apertar **F5** '
     '(só roda se o banco for TESTE e já estiver na 3.1; pode rodar de novo).')
item('Conferir na saída:')
for t in ['todas as telas **ligadas**, menos o arquivo morto;',
          'FIN_OCORRENCIA_AUTO_ATIVA = **S**;',
          'FIN_LIVRO_AUTO_DESDE = **2026-12-08**;',
          'BACKUP_PASTA = **D:\\SisCMJ_Backup**;',
          'BACKUP_PASTA_EXTERNA = **C:\\SisCMJ\\Backup**;',
          'BACKUP_NUVEM_MANTER = **31**; BACKUP_NUVEM_SUBPASTA = **AAAA_MM**; BACKUP_NUVEM_LOGS = **N**.']:
    item(t, 1)
item('Abrir **https://localhost:5443** e conferir:')
for t in ['faixa **AMBIENTE DE TESTE** e o aviso **"O que há de novo"** da 3.1;',
          '**Sistema › Versões** mostra a 3.1;',
          'na busca do topo, **fin8** abre o Livro caixa contábil;',
          '**Cadastros › Empresas**: as 5 marcadas no livro caixa.']:
    item(t, 1)
item('De fora, pelo NetBird: a Renata abre **https://servidor.netbird.cloud:5443/** e entra.')

d.add_heading('Módulo D – Backup no Google Drive da CMJ (hoje e amanhã)', level=2)
item('Hoje: no Google Drive para computador do servidor (Preferências › Pastas do computador), '
     'conferir que **C:\\SisCMJ\\Backup** está sendo sincronizada.')
item('Amanhã (09/12), conferir:')
for t in ['em **C:\\SisCMJ\\Backup\\2026_12\\** o completo das 23h (e o mesmo arquivo no Drive pela web);',
          'em **D:\\SisCMJ_Backup** o completo e os logs de hora em hora;',
          '**backup.log** sem aviso e nenhum e-mail de alerta;',
          'o tamanho do completo: × 31 = espaço ocupado no Drive (no ensaio, 30 MB = cerca de 1 GB).']:
    item(t, 1)

d.add_heading('Módulo E – Renata', level=2)
item('Entregar **Testes_SisCMJ\\08-12-2026\\01_Roteiro_Teste_Versao_3.1.docx** e '
     '**CashBookCMJ\\Virada\\Guia_da_Renata_Virada_CMJ.docx**.')
item('**Só se houve "certificado NOVO"**: rodar de novo o preparar_computador_externo no PC dela, '
     'e o preparar_computador_usuario.cmd nos computadores da CMJ com atalho.')

d.add_heading('Depois', level=2)
texto('Abrir a conversa da próxima etapa e escrever "Vamos continuar o SistemaCMJ". A escolher: P32 (administradora assume '
      'na falta do Celso), CNAB 240 Sicredi (fase 6), P31 fechamento contábil, venda de imóveis (fase 5), '
      'ou aguardar os achados da Renata na 3.1.')

d.save(ARQ)
print('OK', ARQ)
