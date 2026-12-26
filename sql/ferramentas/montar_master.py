# SistemaCMJ - monta sql/MASTER/SISTEMACMJ_MASTER_Instalacao.sql (PADRAO_SQL regras 58 a 60)
# Autor: Celso de Freitas / Refatorado: Claude
# v1.0 (20/11/2026) - Criacao (etapa 03d).
# v1.1 (20/11/2026) - Versao lida de Carga_SIS_Versao.sql, que vai por ultimo. Junta os arquivos de sql/objetos que ja
#                     passaram pelos pacotes homologados, sem o schema MIG, na ordem
#                     da regra 59; dentro de cada parte, a ordem dos pacotes.
# v1.2 (22/11/2026) - Etapa 03g: pacote 03g (ajuda do administrador geral; banco 1.7).
# v1.3 (22/11/2026) - Etapa 03h: pacote 03h (atualizacao em um clique; banco 1.8).
# v1.4 (22/11/2026) - Etapa 04a: pacote 04a (telas de Usuarios e Perfis; banco 1.9).
# v1.5 (22/11/2026) - Etapa 04b: pacote 04b (desfazer e lixeira, P20; banco 2.0).
# v1.6 (23/11/2026) - Etapa 04b2: pacote 04b2 (historico padrao das fichas; banco 2.1).
# v1.8 (25/11/2026) - Etapa 04c2: pacote 04c2 (banco 2.2).
# v1.9 (25/11/2026) - Etapa 04d2: pacotes 04d e 04d2 (Parceiros; banco 2.3).
# v2.0 (25/11/2026) - Etapa 04e: pacote 04e (empresas, contas, centros, plano, seletor; banco 2.4).
# v2.1 (26/11/2026) - Etapa 04f2e: pacotes 04f, 04f2a, 04f2c e 04f2d (contas a pagar/receber, pendencias P27,
#                     movimentacao do Parceiro e parametros de uso; banco 2.5). ANTES: function que outra chama
#                     entra antes dela, mesmo vindo de um pacote mais novo.
# v2.3 (27/11/2026) - Etapa 04h4: pacotes 04h e 04h4 (agenda financeira, preferencias do usuario; banco 2.7). A
#                     function nova fn_SIS_Preferencia_Valor so e chamada por procedures: nao precisa de ANTES.
# v2.2 (27/11/2026) - Etapa 04g5: pacotes 04g e 04g5 (baixa e estorno, transferencias, extrato e saldos, fechamento
#                     de caixa; banco 2.6). As functions novas da 04g so sao chamadas por procedures (parte 7, depois
#                     das functions): nao precisam de ANTES.
# v2.4 (28/11/2026) - Etapa P28d: pacotes p28b, p28c e p28d (ambiente de teste, dicas dos e-mails, referencia da
#                     venda do Access; banco 2.8). fn_SIS_Email_Aviso_Teste so e chamada por procedure: sem ANTES.
# v2.5 (02/12/2026) - Etapa 04i5: pacotes 04i e 04i5 (conciliacao pelo OFX, lancar pela linha, regras de
#                     classificacao; banco 2.9). Functions novas so chamadas por procedures ou por functions do
#                     mesmo pacote que vem depois na ordem: sem ANTES.
# v2.6 (05/12/2026) - Etapa P30: pacotes p30 e p30d (Modulos e telas, so teste, telas novas; banco 3.0). Carga_SIS_Habilitacao
#                     entra depois de todas as cargas de itens (fim da parte 9), como precisa.
# v2.7 (07/12/2026) - Etapa P02f2: pacotes p01a, p01b, p02a, p02b, p02d, p02e1, p02e2, p02e2b, p33a1, p33a2, p33a3, p33b,
#                     p33b3 e p33b4 (feriados, ocorrencias mensais, reajuste INCC-M, livro caixa; banco 3.1), antes de p34a e p36.
# v2.9 (13/12/2026) - P39e: pacotes p39a, p39b e p39e (menu Saidas, custo por empresa/obra; banco 3.3). Carga_SIS_Saida_Acoes no
#                     fim da parte 9 (9.7), depois de todas as cargas de telas.
# v3.0 (13/12/2026) - P44 (sem versao ainda): pacotes p44a, p44a2, p44b e p44e (custo com receitas, notas fiscais, valor
#                     atualizado), antes do p39e (notas e versao); o MASTER so e gerado na versao da virada.
# v3.1 (15/12/2026) - Versao 3.4 (virada): p44h e p44d incluidos; p39e (notas e versao) por ultimo, agora com a 3.4.
# v3.3 (19/12/2026) - Versao 3.5 (virada): r18, r11, r16a, r05a, r05b, r06, r09a, r09b, r10a, ba_a, ba_c e v35a; p39e por ultimo, com a 3.5.
# v3.4 (24/12/2026) - Versao 3.6: pacotes p49 a p40a; notas e versao pelo p39e, com a 3.6. MASTER do zero:
#                     cadeia do dia util antes da fn_FIN_Baixa_Sugerir (falhava em banco novo).
# v3.2 (15/12/2026) - MASTER do zero: CAD.vw_CAD_Plano_Conta (so tabelas) antes das functions (parte 4b), porque a
#                     fn_FIN_Custo_Linhas v1.1 (P44a1, inline) le a view e falhava em banco novo.
# v3.5 (25/12/2026) - I2 (Imoveis). Carga_SIS_Perfil_Padrao depois de todas as cargas de telas: em instalacao nova,
#                     os perfis Financeiro e Consulta nasciam sem as telas de Cobranca (e nasceriam sem as de Imoveis).
# v3.6 (26/12/2026) - I4a (tabela de precos): pacote i4a.
# v1.7 (23/11/2026) - Etapa 04c: pacote 04c (versoes e notas, P22); gera antes a carga das notas (montar_notas.py).
# Uso: python3 sql/ferramentas/montar_master.py   (SISTEMACMJ_SQL = pasta sql)
import os, re, datetime
BASE = os.environ.get('SISTEMACMJ_SQL', os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
# A versao do banco vem de Carga_SIS_Versao.sql (fonte unica).
VERSAO = re.search(r"@Versao\s+VARCHAR\(20\)\s*=\s*'([0-9.]+)'", open(os.path.join(BASE, 'objetos', 'SIS', 'Carga_SIS_Versao.sql'), encoding='utf-8-sig').read()).group(1)
import subprocess, sys as _sys
subprocess.run([_sys.executable, os.path.join(BASE, 'ferramentas', 'montar_notas.py')], check=True, env=dict(os.environ, SISTEMACMJ_SQL=BASE))
src = open(os.path.join(BASE, 'ferramentas', 'montar_pacote.py'), encoding='utf-8').read()
ns = {}
exec(src.split('PARTE = sys.argv')[0], ns)
PACOTES = ['ORDEM_02A', 'ORDEM_02B', 'ORDEM_02B2', 'ORDEM_02C', 'ORDEM_02D', 'ORDEM_03A', 'ORDEM_03C', 'ORDEM_03C2', 'ORDEM_03C2B', 'ORDEM_03D', 'ORDEM_03G', 'ORDEM_03H', 'ORDEM_04A', 'ORDEM_04B', 'ORDEM_04B2', 'ORDEM_04C', 'ORDEM_04C2', 'ORDEM_04D', 'ORDEM_04D2', 'ORDEM_04E', 'ORDEM_04F', 'ORDEM_04F2A', 'ORDEM_04F2C', 'ORDEM_04F2D', 'ORDEM_04F2E', 'ORDEM_04G', 'ORDEM_04G5', 'ORDEM_04H', 'ORDEM_04H4', 'ORDEM_P28B', 'ORDEM_P28C', 'ORDEM_P28D', 'ORDEM_04I', 'ORDEM_04I5', 'ORDEM_P30', 'ORDEM_P30D', 'ORDEM_P01A', 'ORDEM_P01B', 'ORDEM_P02A', 'ORDEM_P02B', 'ORDEM_P02D', 'ORDEM_P02E1', 'ORDEM_P02E2', 'ORDEM_P02E2B', 'ORDEM_P33A1', 'ORDEM_P33A2', 'ORDEM_P33A3', 'ORDEM_P33B', 'ORDEM_P33B3', 'ORDEM_P33B4', 'ORDEM_P34A', 'ORDEM_P36', 'ORDEM_P02F3', 'ORDEM_P02F4', 'ORDEM_P02G', 'ORDEM_P39A', 'ORDEM_P39B', 'ORDEM_P44A', 'ORDEM_P44A2', 'ORDEM_P44B', 'ORDEM_P44E', 'ORDEM_P44H', 'ORDEM_P44D', 'ORDEM_R18', 'ORDEM_R11', 'ORDEM_R16A', 'ORDEM_R05A', 'ORDEM_R05B', 'ORDEM_R06', 'ORDEM_R09A', 'ORDEM_R09B', 'ORDEM_R10A', 'ORDEM_BA_A', 'ORDEM_BA_C', 'ORDEM_V35A', 'ORDEM_P49', 'ORDEM_P50', 'ORDEM_P50B', 'ORDEM_P50B2A', 'ORDEM_P50B2B', 'ORDEM_AMA', 'ORDEM_AMB', 'ORDEM_AMC1', 'ORDEM_R1', 'ORDEM_P11', 'ORDEM_P37', 'ORDEM_P29A', 'ORDEM_P29D', 'ORDEM_B1A', 'ORDEM_B1B', 'ORDEM_B1C', 'ORDEM_R24', 'ORDEM_B2B', 'ORDEM_B2C', 'ORDEM_B3A', 'ORDEM_B3B', 'ORDEM_B3C', 'ORDEM_B4A', 'ORDEM_B4B', 'ORDEM_B4C', 'ORDEM_B4D1', 'ORDEM_B4D2A', 'ORDEM_B4D2B', 'ORDEM_R27A', 'ORDEM_R27C', 'ORDEM_P39E', 'ORDEM_B5A', 'ORDEM_B5B', 'ORDEM_B5C1', 'ORDEM_B5C2', 'ORDEM_B5D', 'ORDEM_B5E', 'ORDEM_B5F', 'ORDEM_B6A', 'ORDEM_R31', 'ORDEM_B6B', 'ORDEM_B6C', 'ORDEM_B7A', 'ORDEM_B7B3', 'ORDEM_B7C1', 'ORDEM_B7C2', 'ORDEM_B7D', 'ORDEM_B7E', 'ORDEM_B7F', 'ORDEM_P52A', 'ORDEM_P52B', 'ORDEM_B7G2', 'ORDEM_B7G4', 'ORDEM_P53', 'ORDEM_PF1', 'ORDEM_PF2', 'ORDEM_PF3', 'ORDEM_PF4', 'ORDEM_P31A', 'ORDEM_P25A', 'ORDEM_P09A', 'ORDEM_P09C', 'ORDEM_P40A', 'ORDEM_I2', 'ORDEM_I4A', 'ORDEM_I5', 'ORDEM_I6A', 'ORDEM_I6B']
ordem = []
for k in PACOTES:
    for f in ns[k]:
        if f not in ordem and '/MIG/' not in f:
            ordem.append(f)
# Function nova chamada por outra mais antiga: entra logo antes dela (o pacote dela e mais novo).
ANTES = {'objetos/COBR/COBR.fn_COBR_Retorno_Parcela.sql': 'objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql',
         'objetos/COBR/COBR.fn_COBR_Pix_Copia_Cola.sql': 'objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql',
         'objetos/COBR/COBR.fn_COBR_Retorno_Outro_Caminho.sql': 'objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql',
         'objetos/COBR/COBR.fn_COBR_Retorno_Pagamento.sql': 'objetos/COBR/COBR.fn_COBR_Retorno_Titulos.sql',
         'objetos/CAD/CAD.fn_CAD_Documento_Checar.sql': 'objetos/CAD/CAD.fn_CAD_Documento_Valido.sql',
         'objetos/FIN/FIN.fn_FIN_Lancamento_Pendencias_Simular.sql': 'objetos/FIN/FIN.fn_FIN_Lancamento_Pendencias.sql',
         'objetos/SIS/SIS.fn_SIS_Parametro_Numerar.sql': 'objetos/SIS/SIS.fn_SIS_Email_Aviso_Teste.sql'}
# P02f2: a fn_FIN_Agenda_Base (04h) chama a fn_FIN_Ocorrencia_Datas (P02), que depende das functions de feriado e dia util
# (P01): a cadeia toda entra logo antes dela, nesta ordem.
for _f in ['SIS/SIS.fn_SIS_Pascoa', 'SIS/SIS.fn_SIS_Feriado_Datas', 'SIS/SIS.fn_SIS_Dia_Util', 'SIS/SIS.fn_SIS_Dia_Util_Ajustar',
           'SIS/SIS.fn_SIS_Dia_Util_Somar', 'FIN/FIN.fn_FIN_Vencimento_Ajustar', 'FIN/FIN.fn_FIN_Ocorrencia_Serie', 'FIN/FIN.fn_FIN_Ocorrencia_Datas']:
    ANTES['objetos/' + _f + '.sql'] = 'objetos/FIN/FIN.fn_FIN_Agenda_Base.sql'
# v3.4 (3.6, PF1): a fn_FIN_Baixa_Sugerir v1.1 (inline), mais antiga que a agenda, tambem usa a fn_SIS_Dia_Util_Ajustar.
for _f in ['fn_SIS_Pascoa', 'fn_SIS_Feriado_Datas', 'fn_SIS_Dia_Util', 'fn_SIS_Dia_Util_Ajustar']:
    ANTES['objetos/SIS/SIS.' + _f + '.sql'] = 'objetos/FIN/FIN.fn_FIN_Baixa_Sugerir.sql'
for f, alvo in ANTES.items():
    if f in ordem and alvo in ordem and ordem.index(f) > ordem.index(alvo):
        ordem.remove(f); ordem.insert(ordem.index(alvo), f)

def ler(p):
    return open(os.path.join(BASE, p), encoding='utf-8-sig').read().replace('\r\n', '\n')

ESPECIAL = {'objetos/CAD/CAD.Empresa_Pasta_OFX.sql': 3, 'objetos/CAD/CAD.FK_Conta_Padrao.sql': 3, 'objetos/CAD/CAD.vw_CAD_Plano_Conta.sql': 4.9,
            'objetos/SIS/SIS.rl_sistemacmj_api.sql': 8.5, 'objetos/SIS/Carga_SIS_Saida_Acoes.sql': 9.7, 'objetos/SIS/Carga_SIS_Perfil_Padrao.sql': 9.75, 'objetos/SIS/Carga_SIS_Tela_Codigo.sql': 9.8, 'objetos/SIS/Carga_SIS_Parametro_Numero.sql': 9.85, 'objetos/SIS/Carga_SIS_Tela_Parametro.sql': 9.87, 'objetos/SIS/Carga_SIS_Finalizar.sql': 9.9,
            'objetos/SIS/Carga_SIS_Versao.sql': 9.95}
def parte(f):
    if f in ESPECIAL: return ESPECIAL[f]
    n = os.path.basename(f); t = ler(f)
    if n == 'Schemas.sql': return 2
    if n.startswith('Carga_'): return 9
    if re.search(r'CREATE\s+(OR\s+ALTER\s+)?PROC', t, re.I): return 7
    if re.search(r'CREATE\s+(OR\s+ALTER\s+)?TRIGGER', t, re.I): return 8
    if re.search(r'CREATE\s+(OR\s+ALTER\s+)?VIEW', t, re.I): return 6
    if re.search(r'CREATE\s+(OR\s+ALTER\s+)?FUNCTION', t, re.I): return 5
    if re.search(r'CREATE\s+SEQUENCE', t, re.I) and not re.search(r'CREATE\s+TABLE', t, re.I): return 4
    if re.search(r'CREATE\s+TABLE', t, re.I): return 3
    raise SystemExit('Nao sei classificar: ' + f)

NOMES = {2: '2. SCHEMAS', 3: '3. TABELAS E RESTRICOES', 4: '4. SEQUENCES', 4.9: '4b. VIEW DO PLANO DE CONTAS (so le tabelas; usada pela fn_FIN_Custo_Linhas)', 5: '5. FUNCTIONS', 6: '6. VIEWS',
         7: '7. PROCEDURES', 8: '8. TRIGGERS', 8.5: '8b. SEGURANCA (papel da API)', 9: '9. PARAMETROS E CARGA INICIAL',
         9.7: '9. (fim) ACOES DE SAIDA (P39a, depois de todas as cargas de telas)', 9.75: '9. (fim) PERFIS DE FABRICA (depois das telas de todos os modulos)', 9.8: '9. (fim) CODIGO CURTO DAS TELAS (P34, depois de todas as cargas de telas)', 9.85: '9. (fim) NUMERO DOS PARAMETROS (P50, depois de todas as cargas de parametros)', 9.87: '9. (fim) PARAMETROS QUE CADA TELA USA (P50b-2a)', 9.9: '9. (fim) FINALIZACAO DA INSTALACAO', 9.95: '9. (fim) REGISTRO DA VERSAO DO BANCO'}
grupos = {}
for f in ordem:
    grupos.setdefault(parte(f), []).append(f)

hoje = datetime.date.today().strftime('%d/%m/%Y')
cab = """/*******************************************************************************
  Arquivo     : SISTEMACMJ_MASTER_Instalacao.sql   (MASTER v""" + VERSAO + """)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Gerado em   : """ + hoje + """ por sql/ferramentas/montar_master.py, juntando os
                arquivos de sql/objetos aprovados (pacotes 02a a p30d), sem o schema
                MIG (regra 60). NAO EDITAR ESTE ARQUIVO: corrigir o arquivo do
                objeto e gerar o MASTER de novo.
  Descricao   : Instala (ou atualiza) TODO o banco do SisCMJ no servidor do
                cliente, de uma vez (PADRAO_SQL regras 58 a 60). Idempotente:
                roda de novo sem erro e sem perder dado.
  Ordem       : 1) conferencia do banco, 2) schemas, 3) tabelas e restricoes,
                4) sequences, 5) functions, 6) views, 7) procedures,
                8) triggers, 8b) seguranca, 9) parametros e carga inicial.
  Banco       : SISTEMACMJ (o banco ja tem de existir:
                sql/MASTER/SISTEMACMJ_00_Criar_Banco.sql).
  Depois      : criar o login da API e colocar o usuario no papel
                rl_sistemacmj_api (roteiro de instalacao; a senha nao fica em
                arquivo).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > conferir o banco > F5.
  Objetos     : """ + str(len(ordem)) + """ arquivos.
*******************************************************************************/
"""
partes = [cab, """-- =============================================================================
-- 1. CONFERENCIA DO BANCO
-- =============================================================================
IF DB_NAME() <> N'SISTEMACMJ'
BEGIN
    RAISERROR(N'Banco errado: o MASTER so roda no banco SISTEMACMJ. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO
PRINT N'MASTER v""" + VERSAO + """: inicio da instalacao em ' + DB_NAME() + N' (' + CONVERT(NVARCHAR(30), SYSDATETIME(), 120) + N').';
GO
"""]
for p in sorted(grupos):
    partes.append('\n-- =============================================================================\n-- ' + NOMES[p] + '\n-- =============================================================================\n')
    partes.append("PRINT N'" + NOMES[p] + "';\nGO\n")
    for f in grupos[p]:
        partes.append('\n-- -----------------------------------------------------------------------------\n-- Arquivo: sql/' + f + '\n-- -----------------------------------------------------------------------------\n')
        partes.append(ler(f).rstrip('\n') + '\nGO\n')
partes.append("\nPRINT N'MASTER v" + VERSAO + " concluido sem erro.';\nGO\n\nSET NOEXEC OFF;\nGO\n")
texto = ''.join(partes).replace('\n', '\r\n')
os.makedirs(os.path.join(BASE, 'MASTER'), exist_ok=True)
dados = texto.encode('utf-8')
if any(ord(c) > 127 for c in texto): dados = b'\xef\xbb\xbf' + dados
open(os.path.join(BASE, 'MASTER', 'SISTEMACMJ_MASTER_Instalacao.sql'), 'wb').write(dados)
for p in sorted(grupos): print(NOMES[p], len(grupos[p]))
print('total', len(ordem))
