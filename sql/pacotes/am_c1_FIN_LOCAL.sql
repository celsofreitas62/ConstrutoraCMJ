/*******************************************************************************
  Pacote      : AM-c1 - arquivo morto: Retornar ao movimento, banco (FIN.Arquivo_Morto_Retorno, FIN_Arquivo_Morto_Retornar, FIN_Arquivo_Morto_Retorno_Desfazer, acao RETORNAR, parametro n. 190, de-para); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 21/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote am_b ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/AMc_Homologacao_Retornar.sql, AMa, P50, P50b2a e 02d.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Acao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Acao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Ações que as telas podem ter. Só insere o que falta
                (regra 39). Ação nova de um módulo futuro entra aqui.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02b).
    v1.1 (16/11/2026) - Ação EXECUTAR (rotinas e comandos; etapa 02d).
    v1.2 (20/11/2026) - Ação RESTAURAR (restauração de backup pela tela; etapa 03d2).
    v1.3 (22/11/2026) - Etapa 04b (P20): DESATIVAR (o antigo "Excluir", que só
                        desativava), DESFAZER (pelo histórico), RECUPERAR e
                        ESVAZIAR (lixeira); EXCLUIR passa a mandar para a
                        lixeira (nome acertado).
    v1.4 (25/11/2026) - Etapa 04f: LANCAR_RETROATIVO (lançar fora da trava de
                        datas do financeiro, com motivo; decisão de 18/11/2026).
    v1.5 (26/11/2026) - Etapa 04f2c (P27): PENDENCIA (incluir, resolver e
                        reabrir pendências dos lançamentos).
    v1.6 (26/11/2026) - Etapa 04g: LIBERAR_PENDENCIA (baixar parcela com
                        pendência que bloqueia, com justificativa) e
                        DESCONTO_LIMITE (desconto na baixa acima do
                        limite do parâmetro, com motivo).
    v1.7 (27/11/2026) - Etapa 04g2: AJUSTE_CAIXA (gerar o movimento de
                        ajuste da diferença no fechamento de caixa).
    v1.8 (27/11/2026) - Etapa 04h1 (P04): VER_TOTAIS (ver os totais D/C/Saldo
                        e o saldo previsto na tela inicial).
    v1.9 (05/12/2026) - P02b: GERAR (gerar e desfazer os lotes das ocorrências
                        mensais).
    v2.0 (13/12/2026) - P39a (P42, menu "Saídas"): IMPRIMIR (imprimir pelo
                        menu Saídas); EXPORTAR passa a se chamar "Exportar
                        (Excel ou PDF)" (só o nome, nos bancos já instalados
                        também). IMPRIMIR e ENVIAR entram nas telas com
                        EXPORTAR pela Carga_SIS_Saida_Acoes.
    v2.1 (21/12/2026) - P49: SALDO_INICIAL (corrigir o saldo inicial de conta
                        que já tem movimento, com motivo).
    v2.2 (21/12/2026) - AM-c1: RETORNAR (arquivo morto: linha volta ao
                        movimento; só os administradores).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Acao (CODIGO, NOME, ORDEM)
SELECT v.CODIGO, v.NOME, v.ORDEM
FROM (VALUES
        (CAST('VER' AS VARCHAR(20)), CAST(N'Ver / consultar' AS NVARCHAR(60)), CAST(10 AS SMALLINT)),
        ('INCLUIR',          N'Incluir',                     20),
        ('ALTERAR',          N'Alterar',                     30),
        ('EXCLUIR',          N'Excluir / cancelar registro', 40),
        ('EXPORTAR',         N'Exportar (Excel ou PDF)',     50),
        ('IMPORTAR',         N'Importar arquivo',            60),
        ('BAIXAR',           N'Baixar (pagar/receber)',      70),
        ('ESTORNAR',         N'Estornar',                    80),
        ('CANCELAR',         N'Cancelar (contrato, boleto)', 90),
        ('REABRIR',          N'Reabrir (mês, contrato)',    100),
        ('APROVAR',          N'Aprovar',                    110),
        ('ENVIAR',           N'Enviar (e-mail, remessa)',   120),
        ('DESBLOQUEAR',      N'Desbloquear usuário',        130),
        ('REDEFINIR_SENHA',  N'Definir senha provisória',   140),
        ('EXECUTAR',         N'Executar (rotina, comando)', 150),
        ('RESTAURAR',        N'Restaurar backup do banco',  160),
        ('DESATIVAR',        N'Desativar / reativar',        45),
        ('DESFAZER',         N'Desfazer pelo histórico',    170),
        ('RECUPERAR',        N'Recuperar da lixeira',       180),
        ('ESVAZIAR',         N'Esvaziar a lixeira (apagar de vez)', 190),
        ('LANCAR_RETROATIVO', N'Lançar fora da trava de datas (com motivo)', 200),
        ('PENDENCIA',        N'Pendências (incluir, resolver, reabrir)', 210),
        ('LIBERAR_PENDENCIA', N'Baixar com pendência que bloqueia (com justificativa)', 220),
        ('DESCONTO_LIMITE', N'Desconto na baixa acima do limite (com motivo)', 230),
        ('AJUSTE_CAIXA',     N'Ajustar a diferença no fechamento de caixa', 240),
        ('VER_TOTAIS',       N'Ver totais e saldos (tela inicial)', 250),
        ('GERAR',            N'Gerar (ocorrências mensais, lotes)', 260),
        ('IMPRIMIR',         N'Imprimir',                    55),
        ('SALDO_INICIAL',    N'Corrigir o saldo inicial da conta (com motivo)', 270),
        ('RETORNAR',         N'Retornar ao movimento (só administradores)', 280)
     ) v (CODIGO, NOME, ORDEM)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Acao a WHERE a.CODIGO = v.CODIGO);
GO

UPDATE a
   SET a.NOME = N'Excluir (vai para a lixeira) / cancelar', a.DT_ALTERACAO = SYSDATETIME(), a.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Acao a
WHERE a.CODIGO = 'EXCLUIR' AND a.NOME = N'Excluir / cancelar registro';
GO

-- v2.0: nome novo do EXPORTAR também nos bancos já instalados (só o nome; regra 39)
UPDATE SIS.Acao SET NOME = N'Exportar (Excel ou PDF)' WHERE CODIGO = 'EXPORTAR' AND NOME = N'Exportar para Excel';
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Perfil_Padrao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial dos perfis comuns de [SIS].[Perfil]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Perfis de fábrica para o administrador da empresa começar
                (pendência 9 da seção 6 do CLAUDE.md; sugestão aprovada pelo
                Celso em 22/11/2026, conversa 04a). Depois de criados, quem
                manda é a tela Perfis e permissões: o administrador ajusta à
                vontade.
                  Financeiro: todas as ações nas telas de Cadastros,
                      Financeiro, Bancos e Cobrança, menos REABRIR (mês
                      fechado); só consulta em Imóveis, Vendas, Custos de obra
                      e Painel.
                  Consulta: só VER em todas as telas fora do módulo Sistema.
                As permissões são dadas SÓ quando o perfil nasce (neste mesmo
                lote). Perfil que já existe não é tocado: rodar o MASTER de novo
                (atualização) nunca devolve uma permissão que o administrador
                tirou. Telas novas de versões futuras entram desmarcadas: o
                administrador marca na tela.
                Telas exclusivas do administrador geral nunca entram.
                Depende das cargas de SIS.Item e SIS.Item_Acao de todos os
                módulos (vai depois delas).

  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04a).
    v1.1 (22/11/2026) - Etapa 04b (P20): Financeiro não recebe DESFAZER
                        (liberável por perfil; decisão do Celso).
    v1.2 (25/11/2026) - Etapa 04f: Financeiro também não recebe
                        LANCAR_RETROATIVO (por padrão só os administradores).
    v1.3 (27/11/2026) - Etapa 04g2: Financeiro também não recebe
                        LIBERAR_PENDENCIA, DESCONTO_LIMITE e AJUSTE_CAIXA
                        (decisão de 26/11/2026: nascem sem ninguém; os
                        administradores dão pela tela Perfis e permissões).
    v1.4 (27/11/2026) - Etapa 04h1 (P04): Financeiro também não recebe
                        VER_TOTAIS (totais da tela inicial: dados pelos
                        administradores).
    v1.5 (21/12/2026) - P49: Financeiro também não recebe SALDO_INICIAL (só os
                        administradores corrigem o saldo inicial da conta).
    v1.6 (21/12/2026) - AM-c1: Financeiro também não recebe RETORNAR.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DECLARE @Novos TABLE (ID_PERFIL INT NOT NULL, NOME NVARCHAR(60) NOT NULL);

INSERT INTO SIS.Perfil (NOME, DESCRICAO, NIVEL_ADMIN, ATIVO)
OUTPUT inserted.ID_PERFIL, inserted.NOME INTO @Novos (ID_PERFIL, NOME)
SELECT v.NOME, v.DESCRICAO, 0, 1
FROM (VALUES
        (CAST(N'Financeiro' AS NVARCHAR(60)),
         CAST(N'Contas a pagar e a receber, baixas, bancos e cobrança, com os cadastros. Não reabre mês fechado. Só consulta imóveis, vendas, obras e painel.' AS NVARCHAR(400))),
        (N'Consulta',
         N'Só consulta: vê as telas dos módulos liberados, sem incluir, alterar, excluir nem exportar.')
     ) v (NOME, DESCRICAO)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil p WHERE p.NOME = v.NOME);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
SELECT n.ID_PERFIL, ia.ID_ITEM_ACAO
FROM @Novos n
CROSS JOIN SIS.Item_Acao ia
INNER JOIN SIS.Item   i ON i.ID_ITEM   = ia.ID_ITEM AND i.TIPO = 'TELA' AND i.EXCLUSIVO_GERAL = 0
INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
INNER JOIN SIS.Acao   a ON a.ID_ACAO   = ia.ID_ACAO
WHERE ia.ATIVO = 1
  AND m.CODIGO <> 'SIS'
  AND (   (n.NOME = N'Consulta'   AND a.CODIGO = 'VER')
       OR (n.NOME = N'Financeiro' AND m.CODIGO IN ('CAD', 'FIN', 'BANCO', 'COBR') AND a.CODIGO NOT IN ('REABRIR', 'DESFAZER', 'LANCAR_RETROATIVO', 'LIBERAR_PENDENCIA', 'DESCONTO_LIMITE', 'AJUSTE_CAIXA', 'VER_TOTAIS', 'SALDO_INICIAL', 'RETORNAR'))
       OR (n.NOME = N'Financeiro' AND m.CODIGO NOT IN ('CAD', 'FIN', 'BANCO', 'COBR') AND a.CODIGO = 'VER'))
  AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = n.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Item] e [SIS].[Item_Acao] do módulo FIN
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Tela "Arquivo morto" (só consulta: VER e EXPORTAR, sem incluir,
                alterar ou excluir). Nasce DESABILITADA, como toda tela de módulo
                novo. As telas de lançamento, baixa e conciliação entram na fase 4.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (25/11/2026) - Etapa 04f: telas "Contas a pagar" (FIN_PAGAR) e
                        "Contas a receber" (FIN_RECEBER), mesma tela com o tipo
                        no endereço, permissões separadas; nascem desabilitadas.
    v1.2 (26/11/2026) - Etapa 04f2c (P27): tela "Tipos de pendência"
                        (FIN_PENDENCIA_TIPO, nasce desabilitada); ação PENDENCIA
                        nas telas de pagar e receber, dada (só quando nasce) a
                        quem já tinha ALTERAR; FIN.Lancamento_Pendencia nas
                        tabelas das duas telas.
    v1.3 (26/11/2026) - Etapa 04g: ações BAIXAR e ESTORNAR nas telas de
                        pagar e receber, dadas (só quando nascem) a quem já
                        tinha ALTERAR; LIBERAR_PENDENCIA e
                        DESCONTO_LIMITE nascem sem ninguém (os
                        administradores dão pela tela Perfis e permissões);
                        FIN.Baixa nas tabelas das duas telas.
    v1.4 (27/11/2026) - Etapa 04g2: telas do módulo Bancos "Transferências"
                        (BANCO_TRANSFERENCIA), "Extrato e saldos"
                        (BANCO_EXTRATO) e "Fechamento de caixa"
                        (BANCO_CAIXA), nascem desabilitadas. Ações do dia a
                        dia (ver, incluir, estornar, exportar, fechar o
                        caixa) dadas, só quando nascem, a quem já tinha
                        ALTERAR em Contas a pagar; LANCAR_RETROATIVO,
                        REABRIR e AJUSTE_CAIXA nascem sem ninguém.
    v1.5 (27/11/2026) - Etapa 04h1 (P03, P04): tela "Agenda financeira"
                        (FIN_AGENDA = a tela inicial, index.html), nasce
                        desabilitada, com VER, EXPORTAR e VER_TOTAIS. Só
                        quando nascem: VER para quem já via Contas a pagar
                        ou a receber e EXPORTAR para quem já exportava
                        numa delas (perfil e permissão individual);
                        VER_TOTAIS nasce sem ninguém (P04: dada pelos
                        administradores).
    v1.6 (30/11/2026) - Etapa 04i1: tela do módulo Bancos "Conciliação"
                        (BANCO_CONCILIACAO, banco/conciliacao.html), nasce
                        desabilitada, com VER, IMPORTAR (importar o OFX),
                        ALTERAR (conciliar, desfazer, ignorar), INCLUIR
                        (lançamento a partir da linha do extrato), EXCLUIR
                        (desfazer a importação) e EXPORTAR. Só quando
                        nascem: todas para quem já tinha ALTERAR em Contas
                        a pagar (perfil e permissão individual), como as
                        outras telas do Bancos.
    v1.7 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao entra nas
                        tabelas da tela BANCO_CONCILIACAO (histórico).
    v1.8 (05/12/2026) - P02a: tela FIN_OCORRENCIA (Ocorrências mensais, tabela
                        FIN.Ocorrencia; nasce desligada). P02b: ação GERAR.
    v1.9 (06/12/2026) - P33a2: tela FIN_REAJUSTE (Reajuste das parcelas de
                        venda; nasce desligada): VER, GERAR (aplicar),
                        DESFAZER e EXPORTAR (planilha do mês).
    v2.0 (06/12/2026) - P33b1: tela FIN_LIVRO_CAIXA (Livro caixa contábil;
                        nasce desligada): VER e EXPORTAR (planilha); a entrega
                        à contabilidade entra no P33b2.
    v2.1 (06/12/2026) - P33b2: ações ENVIAR (registrar/enviar a entrega) e
                        CANCELAR (cancelar registro de entrega) em
                        FIN_LIVRO_CAIXA; FIN.Livro_Entrega nas tabelas da tela.
    v2.2 (06/12/2026) - P33b3: ação ALTERAR em FIN_LIVRO_CAIXA (saldos de
                        abertura do livro).
    v2.3 (13/12/2026) - P39b: tela FIN_CUSTO (Custo por empresa/obra; o
                        "Custo empresa fornec." do Access; nasce desligada):
                        VER e EXPORTAR (IMPRIMIR e ENVIAR vêm pela
                        Carga_SIS_Saida_Acoes).
    v2.4 (13/12/2026) - P44b: tela FIN_NOTAS_FISCAIS (Notas fiscais recebidas;
                        o "Notas Fiscais Periodo" do Access; nasce
                        desligada): VER e EXPORTAR.
    v2.5 (19/12/2026) - R16 (Renata): tela FIN_RECEITAS_RECEBIDAS (Receitas
                        recebidas no mês, por empresa e cliente; nasce
                        desligada): VER e EXPORTAR.
    v2.6 (19/12/2026) - R10 (Renata): tela FIN_APLICACOES (Aplicações
                        financeiras: resgate e rendimentos para o IR/CSLL;
                        nasce desligada): VER, INCLUIR e EXPORTAR.
    AM-c1 (21/12/2026)  - ação RETORNAR no Arquivo morto (nenhum perfil recebe).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_ARQUIVO_MORTO', N'Arquivo morto', 'TELA', 'fin/arquivo-morto.html', 90, 0, 0, 'FIN.Arquivo_Morto'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_ARQUIVO_MORTO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_ARQUIVO_MORTO' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('FIN_ARQUIVO_MORTO', 'EXPORTAR'), ('FIN_ARQUIVO_MORTO', 'RETORNAR')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, 'FIN.Lancamento,FIN.Parcela'
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40)), CAST(N'Contas a pagar' AS NVARCHAR(80)), CAST('fin/lancamentos.html?tipo=P' AS VARCHAR(200)), CAST(10 AS SMALLINT)),
             ('FIN_RECEBER', N'Contas a receber', 'fin/lancamentos.html?tipo=R', 20)) v (CODIGO, NOME, CAMINHO, ORDEM)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('CANCELAR'), ('EXCLUIR'), ('EXPORTAR'), ('DESFAZER'), ('LANCAR_RETROATIVO')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Etapa 04f2c (P27): tabelas das telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia';
GO

-- Tela Financeiro › Tipos de pendência
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_PENDENCIA_TIPO', N'Tipos de pendência', 'TELA', 'fin/pendencia-tipos.html', 80, 0, 0, 'FIN.Pendencia_Tipo'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_PENDENCIA_TIPO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('EXCLUIR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_PENDENCIA_TIPO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Ação PENDENCIA nas telas de pagar e receber: quem tinha ALTERAR recebe, só quando a ação nasce
DECLARE @NovosPendencia TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM INTO @NovosPendencia (ID_ITEM_ACAO, ID_ITEM)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) v (ITEM)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = 'PENDENCIA'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- Etapa 04g: baixa e estorno nas telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa';
GO

-- BAIXAR e ESTORNAR: quem tinha ALTERAR recebe, só quando a ação nasce na tela
DECLARE @NovosBaixa TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL, ACAO VARCHAR(20) NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM, '' INTO @NovosBaixa (ID_ITEM_ACAO, ID_ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('BAIXAR' AS VARCHAR(20))), ('ESTORNAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT DISTINCT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- LIBERAR_PENDENCIA e DESCONTO_LIMITE: nascem sem ninguém
INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('LIBERAR_PENDENCIA' AS VARCHAR(20))), ('DESCONTO_LIMITE')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- 04g2: telas do módulo Bancos
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, v.TABELAS
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST(N'Transferências' AS NVARCHAR(80)), CAST('banco/transferencias.html' AS VARCHAR(200)), CAST(30 AS SMALLINT), CAST('FIN.Transferencia,BANCO.Movimento' AS VARCHAR(400))),
             ('BANCO_EXTRATO', N'Extrato e saldos',    'banco/extrato.html', 40, 'BANCO.Movimento'),
             ('BANCO_CAIXA',   N'Fechamento de caixa', 'banco/caixa.html',   50, 'BANCO.Caixa_Fechamento')) v (CODIGO, NOME, CAMINHO, ORDEM, TABELAS)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'BANCO'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

DECLARE @NovosBanco TABLE (ID_ITEM_ACAO INT NOT NULL, ITEM VARCHAR(40) NULL, ACAO VARCHAR(20) NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL, NULL INTO @NovosBanco (ID_ITEM_ACAO, ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('BANCO_TRANSFERENCIA', 'INCLUIR'),
             ('BANCO_TRANSFERENCIA', 'ESTORNAR'), ('BANCO_TRANSFERENCIA', 'EXPORTAR'), ('BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO'),
             ('BANCO_EXTRATO', 'VER'), ('BANCO_EXTRATO', 'EXPORTAR'),
             ('BANCO_CAIXA', 'VER'), ('BANCO_CAIXA', 'INCLUIR'), ('BANCO_CAIXA', 'EXPORTAR'), ('BANCO_CAIXA', 'REABRIR'),
             ('BANCO_CAIXA', 'AJUSTE_CAIXA')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ITEM = i.CODIGO, n.ACAO = a.CODIGO
FROM @NovosBanco n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

DELETE FROM @NovosBanco WHERE ACAO IN ('LANCAR_RETROATIVO', 'REABRIR', 'AJUSTE_CAIXA');

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04h1: tela inicial = Agenda financeira (P03, P04)
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_AGENDA', N'Agenda financeira', 'TELA', 'index.html', 5, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_AGENDA');
GO

DECLARE @NovosAgenda TABLE (ID_ITEM_ACAO INT NOT NULL, ACAO VARCHAR(20) NULL);

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL INTO @NovosAgenda (ID_ITEM_ACAO, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR'), ('VER_TOTAIS')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_AGENDA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ACAO = a.CODIGO
FROM @NovosAgenda n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

-- VER e EXPORTAR: para quem já tinha a mesma ação em Contas a pagar ou a receber (só quando nascem)
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, 'C', N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO AND up.TIPO = 'C'
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO)
GROUP BY up.ID_USUARIO, n.ID_ITEM_ACAO;
GO

-- 04i1: conciliação pelo OFX
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'BANCO_CONCILIACAO', N'Conciliação', 'TELA', 'banco/conciliacao.html', 60, 0, 0,
       'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento'
FROM SIS.Modulo m
WHERE m.CODIGO = 'BANCO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'BANCO_CONCILIACAO');
GO

DECLARE @NovosConc TABLE (ID_ITEM_ACAO INT NOT NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO INTO @NovosConc (ID_ITEM_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('IMPORTAR'), ('ALTERAR'), ('INCLUIR'), ('EXCLUIR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'BANCO_CONCILIACAO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04i4b: regras de classificação na tela da conciliação
UPDATE SIS.Item
   SET TABELAS_DA_TELA = 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao'
WHERE CODIGO = 'BANCO_CONCILIACAO'
  AND TABELAS_DA_TELA <> 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao';
GO

-- P02a: Ocorrências mensais
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_OCORRENCIA', N'Ocorrências mensais', 'TELA', 'fin/ocorrencias.html', 30, 0, 0, 'FIN.Ocorrencia'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_OCORRENCIA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER'), ('GERAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_OCORRENCIA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P33a2: Reajuste das parcelas de venda
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_REAJUSTE', N'Reajuste das parcelas de venda', 'TELA', 'fin/reajuste.html', 35, 0, 0, 'FIN.Reajuste,FIN.Parcela_Reajuste'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_REAJUSTE');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('GERAR'), ('DESFAZER'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_REAJUSTE'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P33b1: Livro caixa contábil
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_LIVRO_CAIXA', N'Livro caixa contábil', 'TELA', 'fin/livro-caixa.html', 36, 0, 0, 'FIN.Livro_Abertura,FIN.Livro_Entrega'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_LIVRO_CAIXA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR'), ('ENVIAR'), ('CANCELAR'), ('ALTERAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_LIVRO_CAIXA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

UPDATE SIS.Item SET TABELAS_DA_TELA = 'FIN.Livro_Abertura,FIN.Livro_Entrega'
WHERE CODIGO = 'FIN_LIVRO_CAIXA' AND TABELAS_DA_TELA = 'FIN.Livro_Abertura';
GO

-- P39b: Custo por empresa/obra
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_CUSTO', N'Custo por empresa/obra', 'TELA', 'fin/custo.html', 37, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_CUSTO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_CUSTO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P44b: Notas fiscais recebidas
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_NOTAS_FISCAIS', N'Notas fiscais recebidas', 'TELA', 'fin/notas-fiscais.html', 38, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_NOTAS_FISCAIS');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_NOTAS_FISCAIS'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- R16: Receitas recebidas no mês
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_RECEITAS_RECEBIDAS', N'Receitas recebidas', 'TELA', 'fin/receitas-recebidas.html', 39, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_RECEITAS_RECEBIDAS');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_RECEITAS_RECEBIDAS'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- R10: Aplicações financeiras
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_APLICACOES', N'Aplicações financeiras', 'TELA', 'fin/aplicacoes.html', 40, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_APLICACOES');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_APLICACOES'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros do financeiro em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Trava de datas (aprovada em 18/11/2026) e proteções contra
                erro de digitação nos lançamentos (P17, aprovado em 25/11/2026).
                Regras FIN_REGRA_*: AVISO (pede confirmação, que fica
                registrada), BLOQUEIO (não deixa gravar) ou NAO (desligada).
                Só insere o que falta (regra 39): nunca sobrescreve o valor
                que a CMJ já alterou. NIVEL_MINIMO e OPCOES são da instalação
                e são acertados sempre. Os parâmetros de uso têm NIVEL_MINIMO
                1 (os dois administradores alteram em "Parâmetros de uso").
                Parâmetro NOVO: pôr também o número dele no fim da
                Carga_SIS_Parametro_Numero.sql (P50), no mesmo pacote.
  Changelog:
    v4.2 (21/12/2026) - AM-a: FIN_ARQ_MORTO_MAX_EXPORTAR (20000).
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (25/11/2026) - Etapa 04f2a: parâmetros da lista (dias "a vencer",
                        situação e visão ao abrir, canceladas em "todas").
    v1.2 (26/11/2026) - Etapa 04f2c (P27): regras das pendências automáticas
                        FIN_PEND_* (todas só para lançamentos em aberto;
                        data de corte e valor do anexo alteráveis pela
                        administradora, pedido do Celso em 26/11/2026).
    v1.3 (26/11/2026) - Etapa 04g: baixa (juros, multa, carência, cálculo
                        no a pagar, limite de desconto) e fechamento de caixa
                        (tipos de conta, aviso na transferência entre
                        empresas). Aprovado pelo Celso em 26/11/2026.
    v1.4 (27/11/2026) - Etapa 04g2: BANCO_EXTRATO_MAX_DIAS (período máximo do
                        extrato) e FIN_CAIXA_FECHAMENTO_ATRASO_DIAS (dias sem
                        fechar o caixa até a conta aparecer como atrasada).
    v1.5 (27/11/2026) - Etapa 04g3: FIN_BAIXA_FORMA_PADRAO (forma de pagamento
                        que a janela de baixa já traz escolhida). Aprovado
                        pelo Celso em 27/11/2026.
    v1.6 (30/11/2026) - Etapa 04i1 (conciliação pelo OFX, aprovada pelo
                        Celso em 30/11/2026): BANCO_OFX_TAMANHO_MAX_KB,
                        BANCO_CONCILIA_DIAS_TOLERANCIA,
                        BANCO_CONCILIA_AUTOMATICA e
                        BANCO_CONCILIA_ATRASO_DIAS (aviso de conta sem
                        conciliar, sugestão 3 aprovada).
    v1.7 (02/12/2026) - Etapa 04i4 (lançar pela linha e regras, aprovado pelo
                        Celso em 02/12/2026): BANCO_LIQUIDACAO_TEXTOS (aviso
                        de liquidação de cobrança ao lançar pela linha) e
                        BANCO_REGRA_LANCAR_AUTOMATICO (regras marcadas lançam
                        sozinhas; nasce N).
    v1.8 (05/12/2026) - P01 (feriados e dias úteis, aprovado pelo Celso em
                        05/12/2026): FIN_VENC_NAO_UTIL_PAGAR e
                        FIN_VENC_NAO_UTIL_RECEBER (vencimento em dia sem
                        expediente bancário vai para o próximo dia útil).
    v1.9 (06/12/2026) - P02e1 (geração automática das ocorrências mensais,
                        decisões do Celso de 06/12/2026):
                        FIN_OCORRENCIA_AUTO_ATIVA (nasce N), _DIAS_ANTES (5),
                        _MESES_FRENTE (1) e _GRUPO (SISTEMA_AVISO).
    v2.0 (06/12/2026) - P33a2 (reajuste das parcelas de venda; padrões até a
                        Renata responder o questionário P33a):
                        FIN_REAJUSTE_MESES_APOS_INDICE (2),
                        FIN_REAJUSTE_VENCIDAS (N), FIN_REAJUSTE_CASAS_FATOR (8)
                        e FIN_REAJUSTE_TIPO_PARCELA (ACCESS).
    v2.1 (06/12/2026) - P33b1 (livro caixa contábil; padrões como o Access até
                        a Renata responder o questionário P33b): FIN_LIVRO_MODO
                        (INTEGRADOS; REAL = movimento real das contas, escolha
                        do Celso 06/12/2026), FIN_LIVRO_CAIXA_CONTABIL (Caixa
                        contábil), FIN_LIVRO_SO_CENTRO_CONTABIL (S),
                        FIN_LIVRO_INCLUI_SO_CONTABIL (S) e FIN_LIVRO_MAX_DIAS
                        (400).
    v2.2 (06/12/2026) - P33b2 (entregas do livro caixa): FIN_LIVRO_ENTREGA_GRUPO
                        (CONTABILIDADE), FIN_LIVRO_AVISO_GRUPO (SISTEMA_AVISO)
                        e FIN_LIVRO_CONFERIR_MESES (12).
    v2.3 (06/12/2026) - P33b3: FIN_LIVRO_PLANILHA_ARQUIVO (UNICO = um arquivo com
                        o resumo e uma aba por empresa; POR_EMPRESA = um arquivo
                        por empresa).
    v3.0 (13/12/2026) - P39b (custo por empresa/obra): FIN_CUSTO_MIGRADO_ATE
                        (período trazido do Access, preenchido pela migração)
                        e FIN_CUSTO_MAX_DIAS (3700, cerca de 10 anos).
    v3.1 (13/12/2026) - P44a1 (custo por plano com receitas e saldo):
                        FIN_CUSTO_PERMUTA_CONTAS (contas de permuta, para o
                        "total sem permuta"; preenchido pela migração).
    v3.2 (13/12/2026) - P44b (relação das notas fiscais recebidas):
                        FIN_NF_MIGRADO_ATE (preenchido pela migração) e
                        FIN_NF_MAX_DIAS (400).
    v3.3 (14/12/2026) - P44 (achado 01 da Renata): FIN_LISTA_OCULTA_SO_CONTABIL
                        (S: os "só contábil" ficam fora das listas de contas
                        a pagar/receber e da movimentação do parceiro).
    v3.4 (19/12/2026) - R18 (Renata): FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO (S).
    v3.5 (19/12/2026) - R11 (Renata): BANCO_OFX_PREFERE_CORRENTE (S).
    v3.6 (19/12/2026) - R16 (Renata): FIN_RECEITAS_INTEGRACOES.
    v3.7 (19/12/2026) - R05 (Renata): FIN_BAIXA_MOVIMENTO_POR_PARCELA (S) e
                        FIN_BAIXA_MOVIMENTO_UNICO_FORMAS (CHEQUE).
    v3.8 (19/12/2026) - R06 (Renata): BANCO_CONCILIA_BAIXA_DIAS (10) e
                        BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL (N).
    v3.9 (19/12/2026) - R10 (Renata): FIN_APLIC_PLANO_RENDIMENTO (20.4.01),
                        FIN_APLIC_PLANO_IRRF (14.1.11) e FIN_APLIC_INTEGRACAO
                        (NENHUMA).
    v4.0 (19/12/2026) - BA-a (baixa automática na conciliação):
                        BANCO_CONCILIA_BAIXA_AUTO (S), BANCO_CONCILIA_BAIXA_AUTO_DIAS
                        (5) e BANCO_CONCILIA_BAIXA_AUTO_TIPOS (R).
    v4.1 (21/12/2026) - P49: BANCO_SALDO_INICIAL_AVISO_GRUPO (SISTEMA_AVISO).
    v2.9 (12/12/2026) - P02g M2b1: FIN_LIVRO_INCLUI_SO_CONTABIL = S (como o
                        Access; troca o N antigo) e FIN_LIVRO_MIGRADO_ATE
                        (período do livro trazido do Access).
    v2.8 (12/12/2026) - P02g: FIN_REAJUSTE_MESES_APOS_INDICE = 1 (índice de
                        novembro vale a partir das parcelas de dezembro; decisão
                        do Celso, teste da Renata); troca o valor antigo 2.
    v2.7 (08/12/2026) - P02f5: FIN_LIVRO_ENTREGA_DIA_LIMITE (7).
    v2.6 (08/12/2026) - P02f3c (respostas da Renata, P33b e P35): FIN_LIVRO_AUTO_DESDE,
                        FIN_LIVRO_CONTRAPARTIDA(_TEXTO), FIN_LIVRO_SUPRIMENTO(_FORMAS,
                        _TEXTO): contrapartida e suprimento de caixa automáticos.
    v2.5 (07/12/2026) - P02f3b (respostas da Renata, questionário P33b):
                        FIN_LIVRO_INCLUI_SO_CONTABIL = N, FIN_LIVRO_PLANILHA_ARQUIVO
                        = POR_EMPRESA e FIN_LIVRO_PLANILHA_COLUNAS (as do Access).
    v2.4 (07/12/2026) - P02f3a (respostas da Renata, questionário P33a):
                        FIN_REAJUSTE_VENCIDAS = S (vencidas não pagas também
                        reajustam) e FIN_REAJUSTE_TIPO_PARCELA = ARRUMADO.
    v4.3 (21/12/2026) - AM-c1: FIN_ARQ_MORTO_MAX_RETORNAR (50).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;

SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('FIN_TRAVA_DATAS_ATIVA' AS VARCHAR(60)), CAST(N'S' AS NVARCHAR(4000)), CAST('SN' AS VARCHAR(10)),
         CAST(N'Liga a trava de datas dos lançamentos (datas muito antigas ou futuras são recusadas; quem tem a permissão "Lançar fora da trava de datas" grava informando o motivo).' AS NVARCHAR(400)),
         CAST(1 AS TINYINT), CAST(N'' AS NVARCHAR(200))),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', N'5', 'INTEIRO',
         N'Data anterior ao 1º dia do mês atual é recusada, menos até este dia do mês, quando o mês anterior ainda é aceito.', 1, N''),
        ('FIN_EMISSAO_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de emissão do documento pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_BAIXA_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de pagamento, recebimento, transferência ou movimento bancário pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_VENCIMENTO_ANOS_FUTURO', N'35', 'INTEIRO',
         N'Até quantos anos à frente um vencimento pode ser lançado.', 1, N''),
        ('FIN_DATA_AVISO_DIAS', N'3', 'INTEIRO',
         N'Data de emissão (ou vencimento no passado) a mais destes dias de hoje, mesmo dentro do permitido: a tela pede para confirmar a data.', 1, N''),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', N'BLOQUEIO', 'TEXTO',
         N'Mesmo parceiro e mesmo número de documento já lançado (no mesmo tipo, a pagar ou a receber). Vale para documento com número.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_DUPLIC_VALOR', N'AVISO', 'TEXTO',
         N'Possível duplicidade: mesmo parceiro, mesmo valor de parcela e vencimento próximo (dias em FIN_DUPLIC_VALOR_DIAS).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_DUPLIC_VALOR_DIAS', N'5', 'INTEIRO',
         N'Diferença de dias no vencimento para considerar possível duplicidade.', 1, N''),
        ('FIN_REGRA_VALOR_FORA_PADRAO', N'AVISO', 'TEXTO',
         N'Valor fora do padrão: maior que FIN_VALOR_FORA_PADRAO_VEZES vezes a média dos lançamentos do mesmo parceiro e conta do plano.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_VALOR_FORA_PADRAO_VEZES', N'3', 'DECIMAL',
         N'Quantas vezes acima da média o valor precisa estar para o aviso de valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', N'3', 'INTEIRO',
         N'Quantos lançamentos anteriores (mesmo parceiro e conta) são necessários para calcular a média do valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MESES', N'12', 'INTEIRO',
         N'Quantos meses para trás entram na média do valor fora do padrão.', 1, N''),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', N'AVISO', 'TEXTO',
         N'Vencimento de alguma parcela antes da data de emissão do documento.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', N'AVISO', 'TEXTO',
         N'Mês de competência distante do mês de emissão (mais que FIN_COMPETENCIA_MESES meses).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_COMPETENCIA_MESES', N'3', 'INTEIRO',
         N'Diferença máxima, em meses, entre a competência e a emissão antes do aviso.', 1, N''),
        ('FIN_REGRA_TIPO_PARCEIRO', N'AVISO', 'TEXTO',
         N'Parceiro sem o tipo Fornecedor (contas a pagar) ou Cliente (contas a receber); o aviso oferece marcar o tipo.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_TIPO_CONTA', N'AVISO', 'TEXTO',
         N'Conta do plano de receita usada em contas a pagar, ou de despesa em contas a receber.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_LISTA_POR_PAGINA', N'100', 'INTEIRO',
         N'Quantas linhas por página nas listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_DIAS_A_VENCER', N'7', 'INTEIRO',
         N'Quantos dias à frente contam como "a vencer" no contador e no filtro das listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_SITUACAO_INICIAL', N'EM_ABERTO', 'TEXTO',
         N'Situação já escolhida ao abrir as listas de contas a pagar e a receber (TODAS = sem filtro).', 1, N'EM_ABERTO;VENCIDA;HOJE;A_VENCER;TODAS'),
        ('FIN_LISTA_VISAO_INICIAL', N'PARCELA', 'TEXTO',
         N'Visão ao abrir as listas: PARCELA (uma linha por vencimento) ou LANCAMENTO (uma linha por lançamento).', 1, N'PARCELA;LANCAMENTO'),
        ('FIN_LISTA_OCULTA_CANCELADAS', N'S', 'SN',
         N'S = a situação "Todas" não mostra as parcelas canceladas (aparecem só escolhendo "Cancelada").', 1, N''),
        ('FIN_PEND_SEM_CENTRO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem centro de custo.', 1, N''),
        ('FIN_PEND_SEM_PLANO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem conta do plano de contas.', 1, N''),
        ('FIN_PEND_SEM_DOCUMENTO', N'P', 'TEXTO',
         N'Pendência automática: lançamento em aberto sem número de documento. P = só contas a pagar, R = só a receber, A = ambos, N = desligada.', 1, N'P;R;A;N'),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', N'1000.00', 'DECIMAL',
         N'Pendência automática: conta a pagar em aberto com valor total acima deste, sem nenhum anexo (nota, boleto, contrato). 0 = desligada.', 1, N''),
        ('FIN_PEND_RECEBER_NAO_APTO', N'S', 'SN',
         N'Pendência automática: conta a receber em aberto de parceiro com o cadastro não apto para cobrança (falta CPF/CNPJ, endereço completo ou e-mail de cobrança).', 1, N''),
        ('FIN_PEND_VENCIDA_DIAS', N'30', 'INTEIRO',
         N'Pendência automática: parcela em aberto vencida há mais destes dias. 0 = desligada.', 1, N''),
        ('FIN_PEND_A_PARTIR_DE', N'2022-01-01', 'DATA',
         N'As pendências automáticas só olham os lançamentos em aberto com emissão a partir desta data. 01/01/2022 (início dos dados migrados) = todos.', 1, N''),
        ('FIN_BAIXA_MULTA_PERC', N'2.00', 'DECIMAL',
         N'Baixa com atraso: multa sugerida, em % do saldo da parcela (uma vez). 0 = sem multa.', 1, N''),
        ('FIN_BAIXA_JUROS_MES_PERC', N'1.00', 'DECIMAL',
         N'Baixa com atraso: juros sugeridos, em % ao mês, proporcionais aos dias de atraso (pro rata). 0 = sem juros.', 1, N''),
        ('FIN_BAIXA_CARENCIA_DIAS', N'0', 'INTEIRO',
         N'Baixa: dias depois do vencimento sem multa nem juros. Passou da carência, conta desde o vencimento.', 1, N''),
        ('FIN_BAIXA_CALCULA_PAGAR', N'N', 'SN',
         N'Calcular juros e multa também nas contas a pagar (N = o valor informado pelo fornecedor é digitado).', 1, N''),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', N'5.00', 'DECIMAL',
         N'Desconto máximo na baixa a receber, em % do saldo da parcela. Acima disso, só com a ação "Desconto acima do limite" e motivo. 0 = sem limite.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', N'CAIXA', 'TEXTO',
         N'Tipos de conta que usam o fechamento de caixa, separados por vírgula (CAIXA, CORRENTE, POUPANCA, APLICACAO, PERMUTA). Vazio = nenhum.', 1, N''),
        ('FIN_TRANSF_ENTRE_EMPRESAS', N'AVISO', 'TEXTO',
         N'Transferência entre contas de empresas diferentes do grupo: AVISO (pede confirmação), BLOQUEIO (não deixa) ou NAO (sem aviso).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('BANCO_SALDO_INICIAL_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Contas bancárias: grupo de e-mail avisado quando alguém corrige o saldo inicial de uma conta (valor ou data). Vazio = não avisa.', 1, N''),
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', N'S', 'SN',
         N'Baixa de várias parcelas de uma vez: S = uma saída (ou entrada) no banco para cada parcela, como o banco mostra no extrato, para conciliar cada uma; N = um movimento só pelo total.', 1, N''),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', N'CHEQUE', 'TEXTO',
         N'Baixa de várias parcelas: formas que continuam com um movimento só pelo total (ex.: um cheque que paga várias parcelas), separadas por vírgula.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
        ('BANCO_CONCILIA_BAIXA_DIAS', N'10', 'INTEIRO',
         N'Conciliação, baixar pela linha do extrato: contas em aberto com vencimento até estes dias antes ou depois da data da linha.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', N'N', 'SN',
         N'Conciliação, baixar pela linha do extrato: S = mostrar só as contas com o saldo igual ao valor da linha; N = também as outras (para juntar várias).', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO', N'S', 'SN',
         N'Conciliação, baixa automática: S = ao importar o OFX, o sistema separa as linhas que têm uma única conta em aberto com o mesmo valor, da mesma empresa e com vencimento próximo, para baixar com um clique (sempre com prévia); N = não separa.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', N'5', 'INTEIRO',
         N'Conciliação, baixa automática: diferença máxima de dias entre a data da linha do extrato e o vencimento da conta em aberto.', 1, N''),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', N'R', 'TEXTO',
         N'Conciliação, baixa automática: tipos de conta que entram, separados por vírgula (R = a receber; P = a pagar).', 1, N''),
        ('BANCO_OFX_PREFERE_CORRENTE', N'S', 'SN',
         N'Importação do OFX: S = quando mais de uma conta tem o número do arquivo (aplicação com o mesmo número da corrente), usar a que tem "Concilia pelo extrato" e, entre elas, a conta corrente; N = pedir para escolher a conta.', 1, N''),
        ('BANCO_OFX_TAMANHO_MAX_KB', N'5120', 'INTEIRO',
         N'Conciliação: tamanho máximo de cada arquivo OFX importado, em KB.', 1, N''),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', N'3', 'INTEIRO',
         N'Conciliação: diferença máxima de dias entre a data do extrato e a do movimento do sistema para formar um par (mesmo valor).', 1, N''),
        ('BANCO_CONCILIA_AUTOMATICA', N'S', 'SN',
         N'Conciliação: conciliar sozinho na importação quando houver um único par possível (N = tudo vira sugestão para o usuário confirmar).', 1, N''),
        ('BANCO_CONCILIA_ATRASO_DIAS', N'7', 'INTEIRO',
         N'Conciliação: dias com movimento sem conciliar até a conta aparecer como "conciliação atrasada" na tela de saldos. 0 = não avisa.', 1, N''),
        ('BANCO_LIQUIDACAO_TEXTOS', N'LIQ.COBRANCA,RECEB. COB', 'TEXTO',
         N'Conciliação: trechos do histórico do extrato (separados por vírgula) que indicam liquidação de cobrança (crédito agrupado das parcelas). Ao lançar uma linha assim, o sistema avisa para usar "Procurar outros movimentos" e não duplicar a receita.', 1, N''),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', N'N', 'SN',
         N'Conciliação: S = as regras de classificação marcadas "lançar sozinho" criam o lançamento já baixado e conciliado na importação (só quando não há aviso). N = as regras só sugerem.', 1, N''),
        ('FIN_VENC_NAO_UTIL_PAGAR', N'PROXIMO', 'TEXTO',
         N'Contas a pagar: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_VENC_NAO_UTIL_RECEBER', N'PROXIMO', 'TEXTO',
         N'Contas a receber: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_OCORRENCIA_AUTO_ATIVA', N'N', 'SN',
         N'Ocorrências mensais: S = a rotina diária "Ocorrências mensais: gerar" lança sozinha as ocorrências marcadas "geração automática". Nasce N: ligue na virada do Access, para não lançar em dobro.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', N'5', 'INTEIRO',
         N'Ocorrências mensais: quantos dias antes da virada do mês a geração automática já lança o(s) mês(es) seguinte(s).', 1, N''),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', N'1', 'INTEIRO',
         N'Ocorrências mensais: quantos meses à frente a geração automática lança (1 = só o mês seguinte; máximo 12). Os meses mais distantes aparecem na agenda como previsão.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Ocorrências mensais: grupo de e-mail que recebe o resumo da geração automática e o alerta das ocorrências recusadas (Sistema › E-mails › Grupos de e-mail).', 1, N''),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', N'1', 'INTEIRO',
         N'Reajuste das parcelas de venda: o índice de um mês reajusta as parcelas que vencem a partir de quantos meses depois (1 = o INCC-M de novembro vale para os vencimentos a partir de dezembro; 2 = a partir de janeiro).', 1, N''),
        ('FIN_REAJUSTE_VENCIDAS', N'S', 'SN',
         N'Reajuste das parcelas de venda: S = reajusta também as parcelas vencidas e não pagas (como o Access fazia); N = vencida fica com o valor do mês do vencimento (contrato, cláusula 7ª).', 1, N''),
        ('FIN_REAJUSTE_CASAS_FATOR', N'8', 'INTEIRO',
         N'Reajuste das parcelas de venda: casas decimais do fator (número-índice do mês ÷ número-índice da data-base). O valor da parcela fica sempre com 2 casas.', 1, N''),
        ('FIN_REAJUSTE_TIPO_PARCELA', N'ARRUMADO', 'TEXTO',
         N'Planilha das parcelas: ACCESS = tipo de parcela como veio do Access; ARRUMADO = nome padrão (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva) com o número.', 1, N'ACCESS;ARRUMADO'),
        ('FIN_LIVRO_MODO', N'INTEGRADOS', 'TEXTO',
         N'Livro caixa contábil: INTEGRADOS = como o "Extrato Movimento Contábil" do Access (só lançamentos com integração, empresa do lançamento, transferências só do lado do Caixa contábil); REAL = tudo o que passou nas contas da empresa (bate com o extrato do banco).', 1, N'INTEGRADOS;REAL'),
        ('FIN_LIVRO_CAIXA_CONTABIL', N'Caixa contábil', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): nome das contas que fazem o papel do caixa contábil (os antigos créditos e débitos soltos do Access); as transferências entram só do lado dessas contas.', 1, N''),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = só lançamentos de centros de custo marcados como contábeis (como as obras "Contábil" do Access); N = todos os centros.', 1, N''),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = os lançamentos "só contábil" pagos também entram (como no Access); N = só os de integração completa.', 1, N''),
        ('FIN_LIVRO_MIGRADO_ATE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): até esta data (AAAA-MM-DD) o livro mostra as linhas trazidas do Access na migração, iguais ao Access; depois dela, as do SisCMJ. Preenchido pela migração. Vazio = não há período migrado.', 2, N''),
        ('FIN_LIVRO_MAX_DIAS', N'400', 'INTEIRO',
         N'Livro caixa contábil: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_LIVRO_ENTREGA_GRUPO', N'CONTABILIDADE', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail da contabilidade (Sistema › E-mails › Grupos de e-mail); quem já vem como destinatário no envio do livro pelo sistema.', 1, N''),
        ('FIN_LIVRO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail que recebe o aviso de livro alterado depois de entregue à contabilidade.', 1, N''),
        ('FIN_LIVRO_CONFERIR_MESES', N'12', 'INTEIRO',
         N'Livro caixa contábil: quantos meses para trás a rotina diária confere se alguma entrega ficou desatualizada.', 1, N''),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', N'POR_EMPRESA', 'TEXTO',
         N'Livro caixa contábil, planilha de todas as empresas: UNICO = um arquivo .xlsx com a aba Resumo e uma aba por empresa; POR_EMPRESA = um arquivo .xlsx por empresa (no download vêm juntos num .zip; no e-mail, um anexo por empresa).', 1, N'UNICO;POR_EMPRESA'),
        ('FIN_LIVRO_PLANILHA_COLUNAS', N'DATA,HISTORICO_PADRAO,DOCUMENTO,COMPLEMENTO,PARCEIRO,DEBITO,CREDITO', 'TEXTO',
         N'Livro caixa contábil: colunas da planilha de cada empresa, na ordem, separadas por vírgula. Podem ser: DATA (data do pagamento), CONTA, HISTORICO_PADRAO (histórico), DOCUMENTO, COMPLEMENTO (texto do lançamento), PARCELA, PARCEIRO, PLANO, CODIGO_CONTABIL, CENTRO, DEBITO (saída), CREDITO (entrada), SALDO. Padrão = as do Access.', 1, N''),
        ('FIN_LIVRO_AUTO_DESDE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): a partir desta data (AAAA-MM-DD; na CMJ, o dia da virada) o sistema gera sozinho a contrapartida dos pagamentos feitos pelo banco e o suprimento de caixa dos pagamentos sem nota fiscal. Antes dela valem os lançamentos manuais da migração. Vazio = não gera.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA', N'S', 'SN',
         N'Livro caixa contábil: S = cada pagamento que entra no livro, feito por conta de banco, ganha uma entrada do mesmo valor (contrapartida: o dinheiro saiu do banco, não do caixa). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', N'Pagamento pelo banco', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de contrapartida (o sistema acrescenta a conta do banco).', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', N'S', 'SN',
         N'Livro caixa contábil: S = a contrapartida só entra quando o pagamento foi feito pela conta bancária padrão da empresa do lançamento (por outra conta, a despesa fica no livro paga pelo caixa); N = por qualquer conta de banco.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO', N'S', 'SN',
         N'Livro caixa contábil: S = pagamento sem integração contábil (sem nota fiscal) feito por conta de banco nas formas de FIN_LIVRO_SUPRIMENTO_FORMAS entra no livro como suprimento de caixa (uma linha por pagamento, com o nº do cheque). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', N'CHEQUE,CARTAO', 'TEXTO',
         N'Livro caixa contábil: formas de pagamento que viram suprimento de caixa, separadas por vírgula (CHEQUE, CARTAO = saque com cartão, DINHEIRO, PIX, TED, DOC, DEBITO, BOLETO, OUTRA).', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', N'Suprimento de caixa', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de suprimento de caixa (o sistema acrescenta a conta do banco e o nº do cheque).', 1, N''),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', N'7', 'INTEIRO',
         N'Livro caixa contábil: neste dia do mês, se o livro do mês anterior de alguma empresa que vai para a contabilidade ainda não foi registrado como entregue, sai um e-mail de aviso (grupo FIN_LIVRO_AVISO_GRUPO). 0 = não avisa.', 1, N''),
        ('FIN_CUSTO_MIGRADO_ATE', N'', 'TEXTO',
         N'Custo por empresa/obra: até esta data (AAAA-MM-DD) o relatório usa as despesas pagas trazidas do Access na migração (iguais ao "Custo empresa fornec." do Access); depois dela, as baixas do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_CUSTO_MAX_DIAS', N'3700', 'INTEIRO',
         N'Custo por empresa/obra: maior período (em dias) aceito no relatório.', 1, N''),
        ('FIN_CUSTO_PERMUTA_CONTAS', N'', 'TEXTO',
         N'Custo por empresa/obra: contas do plano que são permuta (para o "total sem permuta"), pelo código, separadas por ponto e vírgula. O código de um grupo ou subgrupo vale para todas as contas dele (ex.: 00 = grupo Permutas). Conta de grupo de receita = receita de permuta; as demais = despesa de permuta. Preenchido pela migração quando vazio.', 1, N''),
        ('FIN_NF_MIGRADO_ATE', N'', 'TEXTO',
         N'Notas fiscais recebidas: até esta data (AAAA-MM-DD, pela data do movimento) a relação usa as notas trazidas do Access na migração (iguais ao relatório "Notas Fiscais Periodo" do Access); depois dela, os lançamentos a pagar do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_APLIC_PLANO_RENDIMENTO', N'20.4.01', 'TEXTO',
         N'Aplicações financeiras: código da conta do plano do rendimento (receita) lançado em cada resgate.', 1, N''),
        ('FIN_APLIC_PLANO_IRRF', N'14.1.11', 'TEXTO',
         N'Aplicações financeiras: código da conta do plano do IR retido pelo banco no resgate ("IRRF sobre aplicações financeiras").', 1, N''),
        ('FIN_APLIC_INTEGRACAO', N'NENHUMA', 'TEXTO',
         N'Aplicações financeiras: integração contábil do rendimento e do IR lançados no resgate (NENHUMA = controle só para o imposto, fora do livro caixa).', 1, N'COMPLETA;SO_CONTABIL;NENHUMA'),
        ('FIN_RECEITAS_INTEGRACOES', N'COMPLETA,SO_CONTABIL', 'TEXTO',
         N'Receitas recebidas (relatório do mês para o contador): integrações dos lançamentos a receber que entram, separadas por vírgula (COMPLETA, SO_CONTABIL, NENHUMA).', 1, N''),
        ('FIN_ARQ_MORTO_MAX_EXPORTAR', N'20000', 'INTEIRO',
         N'Arquivo morto: maior quantidade de linhas que sai numa planilha (até 100000). Acima disso a tela pede para usar os filtros.', 1, N''),
        ('FIN_ARQ_MORTO_MAX_RETORNAR', N'50', 'INTEIRO',
         N'Arquivo morto: quantas linhas podem voltar ao movimento de uma vez pelo botão "Retornar ao movimento" (de 1 a 1000).', 1, N''),
        ('FIN_NF_MAX_DIAS', N'400', 'INTEIRO',
         N'Notas fiscais recebidas: maior período (em dias) aceito na relação.', 1, N''),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', N'S', 'SN',
         N'Contas a pagar e a receber e movimentação do parceiro: S = os lançamentos "só contábil" (registro só para a contabilidade, que não é conta do cliente nem do fornecedor) ficam fora da lista e dos totais; aparecem pelo filtro "Só contábil". Continuam no livro caixa contábil.', 1, N'')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

-- v2.8 (P02g, decisão do Celso 12/12/2026): o índice de novembro reajusta a partir de dezembro.
-- Troca só o valor antigo de fábrica (2); se a CMJ já escolheu outro, fica.
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_REAJUSTE_MESES_APOS_INDICE' AND VALOR = N'2';
-- v2.9 (P02g M2b, aprovado pelo Celso 12/12/2026): o livro do Access inclui os "só contábil" pagos.
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_LIVRO_INCLUI_SO_CONTABIL' AND VALOR = N'N';

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do número único dos parâmetros (P50)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do número de cada parâmetro (1, 2, 3...), pedido
                P50 do Celso, para facilitar a comunicação ("mude o parâmetro
                nº 37"). Mesma ideia do código curto das telas (P34).
                Regras:
                  - o número é FIXO, igual em todas as instalações: nunca muda
                    nem é reaproveitado. Parâmetro que sair do sistema: a linha
                    dele continua aqui, com o comentário "aposentado";
                  - numeração única, independente do módulo; os 188 primeiros
                    foram dados na ordem do módulo e do nome;
                  - parâmetro NOVO recebe o próximo número livre, no FIM da
                    lista, no mesmo pacote que cria o parâmetro (o teste P50
                    mostra qual é o próximo);
                  - a carga só preenche o que está vazio e PARA com erro se o
                    banco tiver outro número, se houver número repetido ou se
                    algum parâmetro ficar sem número.
                Não mexe em DT_ALTERACAO nem em USUARIO_ALTERACAO: a tela
                mostra ali quem mudou o VALOR.
                No MASTER, vai depois de todas as cargas de parâmetros
                (montar_master, ESPECIAL 9.85).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50): números 1 a 188.
    v1.1 (21/12/2026) - AM-a: 189 (FIN_ARQ_MORTO_MAX_EXPORTAR).
    v1.2 (21/12/2026) - AM-c1: 190 (FIN_ARQ_MORTO_MAX_RETORNAR).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Numero;
SELECT v.CHAVE, v.NUMERO
INTO #Numero
FROM (VALUES
        -- Cadastros
        (CAST('CENTRO_ENCERRADO_BLOQUEIA' AS VARCHAR(60)), CAST(1 AS INT)),
        ('CEP_CACHE_DIAS', 2),
        ('CEP_CONSULTA_ATIVA', 3),
        ('CEP_URL_PRINCIPAL', 4),
        ('CEP_URL_RESERVA', 5),
        ('CIDADE_PADRAO', 6),
        ('CNPJ_CONSULTA_ATIVA', 7),
        ('CNPJ_URL', 8),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', 9),
        ('COBRANCA_APTO_EXIGE_EMAIL', 10),
        ('COBRANCA_APTO_EXIGE_ENDERECO', 11),
        ('COBRANCA_APTO_EXIGE_TELEFONE', 12),
        ('CONSULTA_TEMPO_LIMITE_SEG', 13),
        ('PARCEIRO_ROTULO', 14),
        ('PARCEIRO_ROTULO_PLURAL', 15),
        ('SELETOR_LIMITE', 16),
        -- Financeiro e bancos
        ('AGENDA_ATUALIZAR_MIN', 17),
        ('AGENDA_PERIODO_MAX_DIAS', 18),
        ('BANCO_CONCILIA_ATRASO_DIAS', 19),
        ('BANCO_CONCILIA_AUTOMATICA', 20),
        ('BANCO_CONCILIA_BAIXA_AUTO', 21),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', 22),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', 23),
        ('BANCO_CONCILIA_BAIXA_DIAS', 24),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', 25),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', 26),
        ('BANCO_EXTRATO_MAX_DIAS', 27),
        ('BANCO_LIQUIDACAO_TEXTOS', 28),
        ('BANCO_OFX_PREFERE_CORRENTE', 29),
        ('BANCO_OFX_TAMANHO_MAX_KB', 30),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', 31),
        ('BANCO_SALDO_INICIAL_AVISO_GRUPO', 32),
        ('FIN_APLIC_INTEGRACAO', 33),
        ('FIN_APLIC_PLANO_IRRF', 34),
        ('FIN_APLIC_PLANO_RENDIMENTO', 35),
        ('FIN_BAIXA_CALCULA_PAGAR', 36),
        ('FIN_BAIXA_CARENCIA_DIAS', 37),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', 38),
        ('FIN_BAIXA_DIAS_FUTURO', 39),
        ('FIN_BAIXA_FORMA_PADRAO', 40),
        ('FIN_BAIXA_JUROS_MES_PERC', 41),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', 42),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', 43),
        ('FIN_BAIXA_MULTA_PERC', 44),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', 45),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', 46),
        ('FIN_COMPETENCIA_MESES', 47),
        ('FIN_CUSTO_MAX_DIAS', 48),
        ('FIN_CUSTO_MIGRADO_ATE', 49),
        ('FIN_CUSTO_PERMUTA_CONTAS', 50),
        ('FIN_DATA_AVISO_DIAS', 51),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', 52),
        ('FIN_DUPLIC_VALOR_DIAS', 53),
        ('FIN_EMISSAO_DIAS_FUTURO', 54),
        ('FIN_LISTA_DIAS_A_VENCER', 55),
        ('FIN_LISTA_OCULTA_CANCELADAS', 56),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', 57),
        ('FIN_LISTA_POR_PAGINA', 58),
        ('FIN_LISTA_SITUACAO_INICIAL', 59),
        ('FIN_LISTA_VISAO_INICIAL', 60),
        ('FIN_LIVRO_AUTO_DESDE', 61),
        ('FIN_LIVRO_AVISO_GRUPO', 62),
        ('FIN_LIVRO_CAIXA_CONTABIL', 63),
        ('FIN_LIVRO_CONFERIR_MESES', 64),
        ('FIN_LIVRO_CONTRAPARTIDA', 65),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', 66),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', 67),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', 68),
        ('FIN_LIVRO_ENTREGA_GRUPO', 69),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', 70),
        ('FIN_LIVRO_MAX_DIAS', 71),
        ('FIN_LIVRO_MIGRADO_ATE', 72),
        ('FIN_LIVRO_MODO', 73),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', 74),
        ('FIN_LIVRO_PLANILHA_COLUNAS', 75),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', 76),
        ('FIN_LIVRO_SUPRIMENTO', 77),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', 78),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', 79),
        ('FIN_NF_MAX_DIAS', 80),
        ('FIN_NF_MIGRADO_ATE', 81),
        ('FIN_OCORRENCIA_AUTO_ATIVA', 82),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', 83),
        ('FIN_OCORRENCIA_AUTO_GRUPO', 84),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', 85),
        ('FIN_PEND_A_PARTIR_DE', 86),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', 87),
        ('FIN_PEND_RECEBER_NAO_APTO', 88),
        ('FIN_PEND_SEM_CENTRO', 89),
        ('FIN_PEND_SEM_DOCUMENTO', 90),
        ('FIN_PEND_SEM_PLANO', 91),
        ('FIN_PEND_VENCIDA_DIAS', 92),
        ('FIN_REAJUSTE_CASAS_FATOR', 93),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', 94),
        ('FIN_REAJUSTE_TIPO_PARCELA', 95),
        ('FIN_REAJUSTE_VENCIDAS', 96),
        ('FIN_RECEITAS_INTEGRACOES', 97),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', 98),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', 99),
        ('FIN_REGRA_DUPLIC_VALOR', 100),
        ('FIN_REGRA_TIPO_CONTA', 101),
        ('FIN_REGRA_TIPO_PARCEIRO', 102),
        ('FIN_REGRA_VALOR_FORA_PADRAO', 103),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', 104),
        ('FIN_TRANSF_ENTRE_EMPRESAS', 105),
        ('FIN_TRAVA_DATAS_ATIVA', 106),
        ('FIN_VALOR_FORA_PADRAO_MESES', 107),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', 108),
        ('FIN_VALOR_FORA_PADRAO_VEZES', 109),
        ('FIN_VENC_NAO_UTIL_PAGAR', 110),
        ('FIN_VENC_NAO_UTIL_RECEBER', 111),
        ('FIN_VENCIMENTO_ANOS_FUTURO', 112),
        ('INICIO_ANOS_PADRAO', 113),
        ('INICIO_INCLUI_PROJECAO_PADRAO', 114),
        ('INICIO_INCLUI_REALIZADO_PADRAO', 115),
        ('INICIO_PERIODO_PADRAO', 116),
        ('INICIO_SALDO_ACUMULADO_PADRAO', 117),
        ('INICIO_VISAO_PADRAO', 118),
        -- Sistema
        ('AMBIENTE', 119),
        ('AMBIENTE_TESTE_DICAS', 120),
        ('AMBIENTE_TESTE_EMAILS', 121),
        ('ANEXO_PASTA_RAIZ', 122),
        ('ANEXO_TAMANHO_MAX_MB', 123),
        ('ATUALIZACAO_PASTA', 124),
        ('BACKUP_DIAS_ALERTA_TESTE', 125),
        ('BACKUP_DIAS_MANTER', 126),
        ('BACKUP_HORAS_ALERTA_COMPLETO', 127),
        ('BACKUP_HORAS_ALERTA_LOG', 128),
        ('BACKUP_NUVEM_LOGS', 129),
        ('BACKUP_NUVEM_MANTER', 130),
        ('BACKUP_NUVEM_SUBPASTA', 131),
        ('BACKUP_PASTA', 132),
        ('BACKUP_PASTA_EXTERNA', 133),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', 134),
        ('CALENDARIO_ANO_INICIAL', 135),
        ('CALENDARIO_ANOS_FRENTE', 136),
        ('CALENDARIO_AVISO_ANOS', 137),
        ('CALENDARIO_AVISO_GRUPO', 138),
        ('CALENDARIO_SABADO_EMPRESA', 139),
        ('EMAIL_ADMIN_ALERTA', 140),
        ('EMAIL_COR_ALERTA', 141),
        ('EMAIL_COR_SUCESSO', 142),
        ('EMAIL_DOMINIO_INTERNO', 143),
        ('EMAIL_LOCAL_LIBERADOS', 144),
        ('EMAIL_LOGO_ENDERECO', 145),
        ('EMAIL_LOGO_MODO', 146),
        ('EMAIL_LOGO_NOME_ARQUIVO', 147),
        ('EMAIL_MINUTOS_PRESO', 148),
        ('EMAIL_RODAPE_CNPJ', 149),
        ('EMAIL_TENTATIVAS_MAX', 150),
        ('EMAIL_TESTE', 151),
        ('EMPRESA_COR_PRINCIPAL', 152),
        ('EMPRESA_COR_SECUNDARIA', 153),
        ('EMPRESA_LOGO', 154),
        ('EMPRESA_LOGO_EMAIL', 155),
        ('EMPRESA_LOGO_HORIZONTAL', 156),
        ('EMPRESA_LOGO_SIMBOLO', 157),
        ('ENTER_PROXIMO_CAMPO_PADRAO', 158),
        ('FILTRO_SALVO_MAX', 159),
        ('FONTE_TAMANHO_PADRAO', 160),
        ('IDENTIDADE_PASTA', 161),
        ('LIXEIRA_ATIVA', 162),
        ('LIXEIRA_AVISO_DIAS', 163),
        ('LIXEIRA_AVISO_GRUPO', 164),
        ('LIXEIRA_DIAS_GUARDA', 165),
        ('LIXEIRA_LIMPEZA_ATIVA', 166),
        ('LOG_PASSO_DIAS_RETENCAO', 167),
        ('LOGIN_COMPUTADOR_MINUTOS', 168),
        ('LOGIN_COMPUTADOR_TENTATIVAS', 169),
        ('MODULOS_AVISO_TELAS_NOVAS', 170),
        ('MODULOS_MOTIVO_OBRIGATORIO', 171),
        ('NOVIDADES_AVISO_ATIVO', 172),
        ('NOVIDADES_VERSOES_MAX', 173),
        ('SAIDA_EMAIL_CONTA', 174),
        ('SAIDA_EMAIL_MAX_DESTINATARIOS', 175),
        ('SAIDA_PDF_MAX_LINHAS', 176),
        ('SAUDE_DIARIA_GRUPO', 177),
        ('SAUDE_DIARIA_SEM_NOVIDADE', 178),
        ('SENHA_PBKDF2_ITERACOES', 179),
        ('SENHA_PROVISORIA_HORAS', 180),
        ('SENHA_PROVISORIA_PADRAO', 181),
        ('SENHA_TAMANHO_MINIMO', 182),
        ('SENHA_TENTATIVAS_BLOQUEIO', 183),
        ('SESSAO_MINUTOS_INATIVIDADE', 184),
        ('SISTEMA_NOME', 185),
        ('TEMA_PADRAO', 186),
        ('VERSAO_AVISO_EMAIL_ATIVO', 187),
        ('VERSAO_AVISO_GRUPO', 188),
        -- Incluídos depois da P50 (na ordem em que nasceram)
        ('FIN_ARQ_MORTO_MAX_EXPORTAR', 189),
        ('FIN_ARQ_MORTO_MAX_RETORNAR', 190)
     ) v (CHAVE, NUMERO);

DECLARE @Erro NVARCHAR(2000) = N'';

-- 1. A própria lista: nem chave nem número repetido.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), n.CHAVE + ' = ' + CONVERT(VARCHAR(10), n.NUMERO)), N', '), N'')
FROM #Numero n
WHERE n.NUMERO <= 0
   OR EXISTS (SELECT 1 FROM #Numero d WHERE d.NUMERO = n.NUMERO AND d.CHAVE <> n.CHAVE)
   OR (SELECT COUNT(*) FROM #Numero d WHERE d.CHAVE = n.CHAVE) > 1;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número ou parâmetro repetido na carga: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 2. Número já dado é fixo.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), p.CHAVE + ' (' + CONVERT(VARCHAR(10), p.NUMERO) + ' no banco, ' + CONVERT(VARCHAR(10), n.NUMERO) + ' na carga)'), N', '), N'')
FROM #Numero n
INNER JOIN SIS.Parametro p ON p.CHAVE = n.CHAVE
WHERE p.NUMERO <> 0 AND p.NUMERO <> n.NUMERO;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número já dado é fixo e não pode mudar: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 3. Preenche só o que está vazio.
UPDATE p
   SET p.NUMERO = n.NUMERO
FROM SIS.Parametro p
INNER JOIN #Numero n ON n.CHAVE = p.CHAVE
WHERE p.NUMERO = 0;

DROP TABLE IF EXISTS #Numero;

-- 4. Ninguém sem número.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), p.CHAVE), N', '), N'')
FROM SIS.Parametro p
WHERE p.NUMERO = 0;
IF @Erro <> N''
BEGIN
    SET @Erro = N'Carga_SIS_Parametro_Numero: parâmetro sem número (incluir no fim da carga): ' + @Erro;
    THROW 50001, @Erro, 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros que cada tela usa (P50b-2a)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do quadro "Parâmetros que esta tela usa" da ajuda
                (SIS.Tela_Parametro). Uma linha por tela ou ficha: o código
                curto e as chaves dos parâmetros, separadas por espaço.
                Regras:
                  - tela, ficha ou parâmetro novo: acrescentar AQUI, no mesmo
                    pacote. O teste das telas acusa a chave que está num campo
                    (data-parametro) e falta no quadro da tela;
                  - entram também os parâmetros sem campo próprio e os das
                    rotinas ligadas à tela (ex.: aviso do livro caixa);
                  - o número não é escrito aqui: vem de SIS.Parametro.NUMERO;
                  - a carga deixa a tabela igual à lista (inclui o que falta e
                    tira o que saiu) e PARA com erro se houver código de tela
                    ou parâmetro que não existe.
                No MASTER, vai depois das cargas do código das telas e do
                número dos parâmetros (montar_master, ESPECIAL 9.87).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).
    v1.1 (21/12/2026) - AM-a: FIN-0010 (Arquivo morto).
    v1.2 (21/12/2026) - AM-b: FIN-0010 com os parâmetros do menu Saídas.
    v1.3 (21/12/2026) - AM-c1: FIN-0010 com FIN_ARQ_MORTO_MAX_RETORNAR.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Uso;
SELECT DISTINCT v.CODIGO_CURTO, CAST(LTRIM(RTRIM(s.value)) AS VARCHAR(60)) AS CHAVE
INTO #Uso
FROM (VALUES
        -- Cadastros
        (CAST('CAD-0001' AS VARCHAR(10)), CAST('SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS' AS VARCHAR(MAX))),   -- Empresas
        ('CAD-0002', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da empresa
        ('CAD-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE PARCEIRO_ROTULO_PLURAL SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Parceiros
        ('CAD-0004', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE CONSULTA_TEMPO_LIMITE_SEG PARCEIRO_ROTULO SELETOR_LIMITE '
            + 'FIN_LISTA_OCULTA_SO_CONTABIL ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ficha do parceiro
        ('CAD-0006', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Centros de custo
        ('CAD-0007', 'CENTRO_ENCERRADO_BLOQUEIA SELETOR_LIMITE ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do centro de custo
        ('CAD-0008', 'LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Plano de contas
        ('CAD-0009', 'CALENDARIO_ANO_INICIAL CALENDARIO_ANOS_FRENTE CALENDARIO_AVISO_ANOS CALENDARIO_AVISO_GRUPO '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Feriados
        ('CAD-0010', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Índices
        -- Financeiro
        ('FIN-0001', 'AGENDA_ATUALIZAR_MIN AGENDA_PERIODO_MAX_DIAS FIN_LISTA_POR_PAGINA INICIO_ANOS_PADRAO '
            + 'INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Agenda (tela inicial)
        ('FIN-0002', 'SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DIAS_FUTURO '
            + 'FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a pagar
        ('FIN-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
        ('FIN-0008', 'FIN_LIVRO_AUTO_DESDE FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CAIXA_CONTABIL FIN_LIVRO_CONFERIR_MESES '
            + 'FIN_LIVRO_CONTRAPARTIDA FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO FIN_LIVRO_CONTRAPARTIDA_TEXTO '
            + 'FIN_LIVRO_ENTREGA_DIA_LIMITE FIN_LIVRO_ENTREGA_GRUPO FIN_LIVRO_INCLUI_SO_CONTABIL FIN_LIVRO_MAX_DIAS '
            + 'FIN_LIVRO_MIGRADO_ATE FIN_LIVRO_MODO FIN_LIVRO_PLANILHA_ARQUIVO FIN_LIVRO_PLANILHA_COLUNAS '
            + 'FIN_LIVRO_SO_CENTRO_CONTABIL FIN_LIVRO_SUPRIMENTO FIN_LIVRO_SUPRIMENTO_FORMAS FIN_LIVRO_SUPRIMENTO_TEXTO'),   -- Livro caixa contábil
        ('FIN-0009', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tipos de pendência
        ('FIN-0010', 'FIN_ARQ_MORTO_MAX_EXPORTAR FIN_ARQ_MORTO_MAX_RETORNAR FIN_LISTA_POR_PAGINA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Arquivo morto
        ('FIN-0011', 'FIN_CUSTO_MAX_DIAS FIN_CUSTO_MIGRADO_ATE FIN_CUSTO_PERMUTA_CONTAS SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Custo por empresa/obra
        ('FIN-0012', 'FIN_NF_MAX_DIAS FIN_NF_MIGRADO_ATE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Notas fiscais recebidas
        ('FIN-0013', 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CASAS_FATOR '
            + 'FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Valor atualizado
        ('FIN-0014', 'FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Receitas recebidas
        ('FIN-0015', 'SELETOR_LIMITE FIN_APLIC_INTEGRACAO FIN_APLIC_PLANO_IRRF FIN_APLIC_PLANO_RENDIMENTO SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Aplicações financeiras
        -- Bancos
        ('BCO-0001', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas bancárias
        ('BCO-0002', 'SELETOR_LIMITE BANCO_SALDO_INICIAL_AVISO_GRUPO ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da conta
        ('BCO-0003', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Bancos
        ('BCO-0004', 'SELETOR_LIMITE FIN_BAIXA_DIAS_FUTURO FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_LISTA_POR_PAGINA '
            + 'FIN_TRANSF_ENTRE_EMPRESAS FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Transferências
        ('BCO-0005', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_EXTRATO_MAX_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS '
            + 'FIN_CAIXA_FECHAMENTO_TIPOS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Extrato e saldos
        ('BCO-0006', 'BANCO_CONCILIA_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_TIPOS '
            + 'FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Fechamento de caixa
        ('BCO-0007', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_CONCILIA_AUTOMATICA BANCO_CONCILIA_BAIXA_AUTO '
            + 'BANCO_CONCILIA_BAIXA_AUTO_DIAS BANCO_CONCILIA_BAIXA_AUTO_TIPOS BANCO_CONCILIA_BAIXA_DIAS '
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_EXTRATO_MAX_DIAS '
            + 'BANCO_LIQUIDACAO_TEXTOS BANCO_OFX_PREFERE_CORRENTE BANCO_OFX_TAMANHO_MAX_KB BANCO_REGRA_LANCAR_AUTOMATICO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conciliação
        -- Sistema
        ('SIS-0004', 'MODULOS_AVISO_TELAS_NOVAS MODULOS_MOTIVO_OBRIGATORIO'),   -- Módulos e telas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0014', 'EMAIL_RODAPE_CNPJ EMPRESA_COR_PRINCIPAL EMPRESA_LOGO_EMAIL SISTEMA_NOME'),   -- Comunicados
        ('SIS-0018', 'LIXEIRA_ATIVA LIXEIRA_AVISO_DIAS LIXEIRA_AVISO_GRUPO LIXEIRA_DIAS_GUARDA LIXEIRA_LIMPEZA_ATIVA'),   -- Lixeira
        ('SIS-0019', 'NOVIDADES_AVISO_ATIVO NOVIDADES_VERSOES_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS VERSAO_AVISO_EMAIL_ATIVO VERSAO_AVISO_GRUPO'),   -- Versões
        ('SIS-0020', 'BACKUP_DIAS_ALERTA_TESTE BACKUP_DIAS_MANTER BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG '
            + 'BACKUP_NUVEM_LOGS BACKUP_NUVEM_MANTER BACKUP_NUVEM_SUBPASTA BACKUP_PASTA BACKUP_PASTA_EXTERNA '
            + 'BACKUP_RESTAURACAO_MOTIVO_MINIMO EMAIL_ADMIN_ALERTA'),   -- Backups
        ('SIS-0022', 'INICIO_ANOS_PADRAO INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO ENTER_PROXIMO_CAMPO_PADRAO FONTE_TAMANHO_PADRAO '
            + 'TEMA_PADRAO')    -- Minhas preferências
     ) v (CODIGO_CURTO, CHAVES)
CROSS APPLY STRING_SPLIT(v.CHAVES, ' ') s
WHERE LTRIM(RTRIM(s.value)) <> '';

DECLARE @Erro NVARCHAR(2000) = N'';

SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), x.NOME), N', '), N'')
FROM (SELECT DISTINCT u.CODIGO_CURTO AS NOME FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO_CURTO = u.CODIGO_CURTO)
        AND NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CODIGO_CURTO = u.CODIGO_CURTO)
      UNION
      SELECT DISTINCT u.CHAVE FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = u.CHAVE)) x;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Uso;
    SET @Erro = N'Carga_SIS_Tela_Parametro: tela ou parâmetro que não existe: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

BEGIN TRANSACTION;

DELETE t
FROM SIS.Tela_Parametro t
INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO
WHERE NOT EXISTS (SELECT 1 FROM #Uso u WHERE u.CODIGO_CURTO = t.CODIGO_CURTO AND u.CHAVE = p.CHAVE);

INSERT INTO SIS.Tela_Parametro (CODIGO_CURTO, ID_PARAMETRO, USUARIO_CRIACAO)
SELECT u.CODIGO_CURTO, p.ID_PARAMETRO, N'carga P50b'
FROM #Uso u
INNER JOIN SIS.Parametro p ON p.CHAVE = u.CHAVE
WHERE NOT EXISTS (SELECT 1 FROM SIS.Tela_Parametro t WHERE t.CODIGO_CURTO = u.CODIGO_CURTO AND t.ID_PARAMETRO = p.ID_PARAMETRO);

COMMIT TRANSACTION;

DROP TABLE IF EXISTS #Uso;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.Arquivo_Morto.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Arquivo_Morto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Lançamentos antigos do Access (antes de 2018, decisão do Celso de
                16 e 17/11/2026), guardados como eram, já em texto legível, só para
                consulta (sem manutenção nenhuma). Sem FK para o modelo novo: o que
                mudar no cadastro novo não altera o passado; ID_PESSOA/ID_EMPRESA/
                ID_CONTA só ajudam a busca quando há de-para. Carga pela migração.
                Saldos de cada conta na data do corte: FIN.Arquivo_Morto_Saldo.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (21/12/2026) - AM-c1: ID_CENTRO_CUSTO, ID_PLANO_CONTA, INTEGRACAO e
                        TIPO_LINHA, para o "Retornar ao movimento" (preenchidos
                        pela Carga_FIN_Arquivo_Morto_DePara, com os ID_*).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Arquivo_Morto]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Arquivo_Morto]
    (
        ID_ARQUIVO_MORTO    BIGINT         IDENTITY(1,1) NOT NULL,
        ORIGEM_ACCESS       VARCHAR(20)    NOT NULL,
        CODIGO_ACCESS       INT            NOT NULL,
        EMPRESA             NVARCHAR(150)  NOT NULL CONSTRAINT DF_Arquivo_Morto_EMPRESA     DEFAULT (N''),
        OBRA                NVARCHAR(150)  NOT NULL CONSTRAINT DF_Arquivo_Morto_OBRA        DEFAULT (N''),
        PESSOA              NVARCHAR(150)  NOT NULL CONSTRAINT DF_Arquivo_Morto_PESSOA      DEFAULT (N''),
        CONTA               NVARCHAR(80)   NOT NULL CONSTRAINT DF_Arquivo_Morto_CONTA       DEFAULT (N''),
        PLANO1              NVARCHAR(80)   NOT NULL CONSTRAINT DF_Arquivo_Morto_PLANO1      DEFAULT (N''),
        PLANO2              NVARCHAR(80)   NOT NULL CONSTRAINT DF_Arquivo_Morto_PLANO2      DEFAULT (N''),
        PLANO3              NVARCHAR(120)  NOT NULL CONSTRAINT DF_Arquivo_Morto_PLANO3      DEFAULT (N''),
        HISTORICO           NVARCHAR(80)   NOT NULL CONSTRAINT DF_Arquivo_Morto_HISTORICO   DEFAULT (N''),
        COMPLEMENTO         NVARCHAR(255)  NOT NULL CONSTRAINT DF_Arquivo_Morto_COMPLEMENTO DEFAULT (N''),
        DOCUMENTO           NVARCHAR(60)   NOT NULL CONSTRAINT DF_Arquivo_Morto_DOCUMENTO   DEFAULT (N''),
        NOTA_FISCAL         NVARCHAR(60)   NOT NULL CONSTRAINT DF_Arquivo_Morto_NOTA_FISCAL DEFAULT (N''),
        IMOVEL              NVARCHAR(150)  NOT NULL CONSTRAINT DF_Arquivo_Morto_IMOVEL      DEFAULT (N''),
        OBSERVACAO          NVARCHAR(2000) NOT NULL CONSTRAINT DF_Arquivo_Morto_OBSERVACAO  DEFAULT (N''),
        VALOR_DEBITO        DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Arquivo_Morto_DEBITO      DEFAULT (0),
        VALOR_CREDITO       DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Arquivo_Morto_CREDITO     DEFAULT (0),
        DT_MOVIMENTO        DATE           NULL,
        DT_VENCIMENTO       DATE           NULL,
        DT_PAGAMENTO        DATE           NULL,
        CONFIRMADO          BIT            NOT NULL CONSTRAINT DF_Arquivo_Morto_CONFIRMADO  DEFAULT (0),
        EFETUADO            BIT            NOT NULL CONSTRAINT DF_Arquivo_Morto_EFETUADO    DEFAULT (0),
        ID_EMPRESA          INT            NULL,
        ID_PESSOA           INT            NULL,
        ID_CONTA            INT            NULL,
        DT_CARGA            DATETIME2(0)   NOT NULL CONSTRAINT DF_Arquivo_Morto_DT_CARGA    DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Arquivo_Morto        PRIMARY KEY CLUSTERED (ID_ARQUIVO_MORTO),
        CONSTRAINT UQ_Arquivo_Morto_ACCESS UNIQUE (ORIGEM_ACCESS, CODIGO_ACCESS)
    );
    CREATE INDEX IX_Arquivo_Morto_DATA   ON [FIN].[Arquivo_Morto] (DT_MOVIMENTO);
    CREATE INDEX IX_Arquivo_Morto_PESSOA ON [FIN].[Arquivo_Morto] (PESSOA);
END;
GO

IF COL_LENGTH(N'FIN.Arquivo_Morto', N'ID_CENTRO_CUSTO') IS NULL
    ALTER TABLE [FIN].[Arquivo_Morto] ADD ID_CENTRO_CUSTO INT NULL;
GO
IF COL_LENGTH(N'FIN.Arquivo_Morto', N'ID_PLANO_CONTA') IS NULL
    ALTER TABLE [FIN].[Arquivo_Morto] ADD ID_PLANO_CONTA INT NULL;
GO
IF COL_LENGTH(N'FIN.Arquivo_Morto', N'INTEGRACAO') IS NULL
    ALTER TABLE [FIN].[Arquivo_Morto] ADD INTEGRACAO VARCHAR(12) NOT NULL CONSTRAINT DF_Arquivo_Morto_INTEGRACAO DEFAULT ('');
GO
IF COL_LENGTH(N'FIN.Arquivo_Morto', N'TIPO_LINHA') IS NULL
    ALTER TABLE [FIN].[Arquivo_Morto] ADD TIPO_LINHA VARCHAR(15) NOT NULL CONSTRAINT DF_Arquivo_Morto_TIPO_LINHA DEFAULT ('');
GO

IF OBJECT_ID(N'[FIN].[Arquivo_Morto_Saldo]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Arquivo_Morto_Saldo]
    (
        ID_ARQUIVO_MORTO_SALDO  INT            IDENTITY(1,1) NOT NULL,
        CONTA                   NVARCHAR(80)   NOT NULL,
        ID_CONTA                INT            NULL,
        DT_SALDO                DATE           NOT NULL,
        SALDO                   DECIMAL(18,2)  NOT NULL,
        DT_CARGA                DATETIME2(0)   NOT NULL CONSTRAINT DF_Arquivo_Morto_Saldo_DT_CARGA DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Arquivo_Morto_Saldo       PRIMARY KEY CLUSTERED (ID_ARQUIVO_MORTO_SALDO),
        CONSTRAINT UQ_Arquivo_Morto_Saldo_CONTA UNIQUE (CONTA, DT_SALDO)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.Arquivo_Morto_Retorno.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Arquivo_Morto_Retorno]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Linhas do arquivo morto que voltaram ao movimento (AM-c, botão
                "Retornar ao movimento"). Uma linha por retorno: o lançamento
                criado, o lote, o motivo e quem fez. A linha do arquivo morto
                não muda. Desfazer marca DESFEITO = 1 (o registro fica).
                O índice único garante um só retorno vigente por linha.
                A ligação com o arquivo morto é por ORIGEM_ACCESS e
                CODIGO_ACCESS (chave única dele), sem FK: a carga da migração
                apaga e refaz o arquivo morto, com outro ID.

  Changelog:
    v1.0 (21/12/2026) - Criação (AM-c1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Arquivo_Morto_Retorno]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Arquivo_Morto_Retorno]
    (
        ID_ARQUIVO_MORTO_RETORNO  BIGINT         IDENTITY(1,1) NOT NULL,
        ORIGEM_ACCESS             VARCHAR(20)    NOT NULL,
        CODIGO_ACCESS             INT            NOT NULL,
        ID_LANCAMENTO             BIGINT         NOT NULL,
        ID_LOTE                   BIGINT         NOT NULL,
        PAGO                      BIT            NOT NULL,
        MOTIVO                    NVARCHAR(400)  NOT NULL,
        DESFEITO                  BIT            NOT NULL CONSTRAINT DF_Arquivo_Morto_Retorno_DESFEITO DEFAULT (0),
        DT_DESFEITO               DATETIME2(0)   NULL,
        USUARIO_DESFEITO          NVARCHAR(100)  NULL,
        MOTIVO_DESFEITO           NVARCHAR(400)  NOT NULL CONSTRAINT DF_Arquivo_Morto_Retorno_MOTIVO_DESFEITO DEFAULT (N''),
        DT_CRIACAO                DATETIME2(0)   NOT NULL CONSTRAINT DF_Arquivo_Morto_Retorno_DT_CRIACAO DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO           NVARCHAR(100)  NOT NULL CONSTRAINT DF_Arquivo_Morto_Retorno_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Arquivo_Morto_Retorno      PRIMARY KEY CLUSTERED (ID_ARQUIVO_MORTO_RETORNO),
        CONSTRAINT FK_Arquivo_Morto_Retorno_Lote FOREIGN KEY (ID_LOTE) REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Arquivo_Morto_Retorno_DESFEITO CHECK ((DESFEITO = 0 AND DT_DESFEITO IS NULL) OR (DESFEITO = 1 AND DT_DESFEITO IS NOT NULL))
    );
    CREATE UNIQUE INDEX UQ_Arquivo_Morto_Retorno_VIGENTE ON [FIN].[Arquivo_Morto_Retorno] (ORIGEM_ACCESS, CODIGO_ACCESS) WHERE DESFEITO = 0;
    CREATE INDEX IX_Arquivo_Morto_Retorno_LANCAMENTO ON [FIN].[Arquivo_Morto_Retorno] (ID_LANCAMENTO);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Arquivo_Morto_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Arquivo_Morto_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Consulta do arquivo morto (só leitura; tela Financeiro › Arquivo
                morto, FIN_ARQUIVO_MORTO). Permissão: VER. Filtros: período
                (pela data do movimento, do vencimento ou do pagamento),
                empresa, obra, parceiro (parte do nome), conta, plano (3
                níveis), faixa de valor (débito ou crédito) e busca por parte
                do texto ou valor exato, sem diferença de acento.
                Resumos "Sd Acum" do Access (saldo transportado na virada de
                ano, documento = "Sd Acum"; não são movimento) ficam de fora,
                salvo @Resumos = COM (junto) ou SO (só eles).
                Devolve uma página (FIN_LISTA_POR_PAGINA) com os totais do
                filtro inteiro em todas as linhas. @Tudo = 1 (menu Saídas)
                devolve todas, até o limite do @Formato: XLSX (planilha) =
                FIN_ARQ_MORTO_MAX_EXPORTAR; PDF (PDF e impressão) =
                SAIDA_PDF_MAX_LINHAS (0 = o da planilha). Acima disso recusa.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v2.0 (21/12/2026) - AM-a: filtros da tela, resumos "Sd Acum" separados,
                        ordem, paginação, totais do filtro e @Tudo (Excel).
                        Sai o @Limite; colunas novas no fim.
    v2.1 (21/12/2026) - AM-b: @Formato, com o limite próprio do PDF.
    v2.2 (21/12/2026) - AM-c1: linha retornada ao movimento (RETORNO_*, no
                        fim), TIPO_LINHA e o filtro @Retorno (TODA, SEM, SO).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = 2, @Busca = N'pintor', @DtInicio = '2010-01-01', @DtFim = '2010-12-31';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Arquivo_Morto_Listar]
    @IdUsuario  INT,
    @Busca      NVARCHAR(100) = NULL,
    @DtInicio   DATE          = NULL,
    @DtFim      DATE          = NULL,
    @Conta      NVARCHAR(80)  = NULL,
    @CampoData  VARCHAR(12)   = 'MOVIMENTO',
    @Empresa    NVARCHAR(150) = NULL,
    @Obra       NVARCHAR(150) = NULL,
    @Pessoa     NVARCHAR(100) = NULL,
    @Plano1     NVARCHAR(80)  = NULL,
    @Plano2     NVARCHAR(80)  = NULL,
    @Plano3     NVARCHAR(120) = NULL,
    @ValorDe    DECIMAL(18,2) = NULL,
    @ValorAte   DECIMAL(18,2) = NULL,
    @Resumos    VARCHAR(4)    = 'SEM',
    @Ordem      VARCHAR(12)   = 'RECENTES',
    @Pagina     INT           = 1,
    @PorPagina  INT           = NULL,
    @Tudo       BIT           = 0,
    @Formato    VARCHAR(4)    = 'XLSX',
    @Retorno    VARCHAR(4)    = 'TODA'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Arquivo_Morto_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Like       NVARCHAR(210);
    DECLARE @LikePessoa NVARCHAR(210);
    DECLARE @Valor      DECIMAL(18,2);
    DECLARE @Linhas     INT = 0;
    DECLARE @Debito     DECIMAL(18,2) = 0;
    DECLARE @Credito    DECIMAL(18,2) = 0;
    DECLARE @Maximo     INT;
    DECLARE @MaximoPdf  INT;
    DECLARE @Erro       NVARCHAR(400);

    DROP TABLE IF EXISTS #F;
    DROP TABLE IF EXISTS #Pg;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_ARQUIVO_MORTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para consultar o arquivo morto.', 1;

        SET @EtapaAtual = 'Validação';
        SET @Busca      = LTRIM(RTRIM(ISNULL(@Busca, N'')));
        SET @Pessoa     = LTRIM(RTRIM(ISNULL(@Pessoa, N'')));
        SET @Conta      = LTRIM(RTRIM(ISNULL(@Conta, N'')));
        SET @Empresa    = LTRIM(RTRIM(ISNULL(@Empresa, N'')));
        SET @Obra       = LTRIM(RTRIM(ISNULL(@Obra, N'')));
        SET @Plano1     = LTRIM(RTRIM(ISNULL(@Plano1, N'')));
        SET @Plano2     = LTRIM(RTRIM(ISNULL(@Plano2, N'')));
        SET @Plano3     = LTRIM(RTRIM(ISNULL(@Plano3, N'')));
        SET @CampoData  = CASE UPPER(ISNULL(@CampoData, '')) WHEN 'VENCIMENTO' THEN 'VENCIMENTO' WHEN 'PAGAMENTO' THEN 'PAGAMENTO' ELSE 'MOVIMENTO' END;
        SET @Resumos    = CASE UPPER(ISNULL(@Resumos, '')) WHEN 'COM' THEN 'COM' WHEN 'SO' THEN 'SO' ELSE 'SEM' END;
        SET @Retorno    = CASE UPPER(ISNULL(@Retorno, '')) WHEN 'SEM' THEN 'SEM' WHEN 'SO' THEN 'SO' ELSE 'TODA' END;
        SET @Ordem      = CASE WHEN UPPER(ISNULL(@Ordem, '')) IN ('ANTIGAS', 'PARCEIRO', 'VALOR') THEN UPPER(@Ordem) ELSE 'RECENTES' END;
        SET @Pagina     = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE @Pagina END;
        SET @PorPagina  = ISNULL(@PorPagina, ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 100));
        IF @PorPagina NOT BETWEEN 10 AND 1000 SET @PorPagina = 100;
        SET @Tudo       = ISNULL(@Tudo, 0);
        SET @Formato    = CASE UPPER(ISNULL(@Formato, '')) WHEN 'PDF' THEN 'PDF' ELSE 'XLSX' END;
        SET @Like       = N'%' + REPLACE(REPLACE(REPLACE(@Busca, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @LikePessoa = N'%' + REPLACE(REPLACE(REPLACE(@Pessoa, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @Valor      = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Busca, N'.', N''), N',', N'.'));

        IF @DtInicio > @DtFim
            THROW 50001, N'A data inicial do período é depois da final.', 1;
        IF @ValorDe > @ValorAte
            THROW 50001, N'O valor inicial é maior que o final.', 1;

        SET @EtapaAtual = 'Filtro';
        SELECT a.ID_ARQUIVO_MORTO, a.DT_MOVIMENTO, a.PESSOA, a.VALOR_DEBITO, a.VALOR_CREDITO
        INTO #F
        FROM FIN.Arquivo_Morto a WITH (NOLOCK)
        CROSS APPLY (SELECT CASE @CampoData WHEN 'VENCIMENTO' THEN a.DT_VENCIMENTO WHEN 'PAGAMENTO' THEN a.DT_PAGAMENTO ELSE a.DT_MOVIMENTO END AS DT) d
        WHERE (@DtInicio IS NULL OR d.DT >= @DtInicio)
          AND (@DtFim    IS NULL OR d.DT <= @DtFim)
          AND (   @Resumos = 'COM'
               OR (@Resumos = 'SEM' AND a.DOCUMENTO <> N'Sd Acum')
               OR (@Resumos = 'SO'  AND a.DOCUMENTO =  N'Sd Acum'))
          AND (   @Retorno = 'TODA'
               OR (@Retorno = 'SO'  AND EXISTS     (SELECT 1 FROM FIN.Arquivo_Morto_Retorno t WHERE t.ORIGEM_ACCESS = a.ORIGEM_ACCESS AND t.CODIGO_ACCESS = a.CODIGO_ACCESS AND t.DESFEITO = 0))
               OR (@Retorno = 'SEM' AND NOT EXISTS (SELECT 1 FROM FIN.Arquivo_Morto_Retorno t WHERE t.ORIGEM_ACCESS = a.ORIGEM_ACCESS AND t.CODIGO_ACCESS = a.CODIGO_ACCESS AND t.DESFEITO = 0)))
          AND (@Empresa = N'' OR a.EMPRESA = @Empresa)
          AND (@Obra    = N'' OR a.OBRA    = @Obra)
          AND (@Conta   = N'' OR a.CONTA   = @Conta)
          AND (@Plano1  = N'' OR a.PLANO1  = @Plano1)
          AND (@Plano2  = N'' OR a.PLANO2  = @Plano2)
          AND (@Plano3  = N'' OR a.PLANO3  = @Plano3)
          AND (@Pessoa  = N'' OR a.PESSOA COLLATE Latin1_General_CI_AI LIKE @LikePessoa)
          AND (   (@ValorDe IS NULL AND @ValorAte IS NULL)
               OR (a.VALOR_DEBITO  <> 0 AND a.VALOR_DEBITO  >= ISNULL(@ValorDe, a.VALOR_DEBITO)  AND a.VALOR_DEBITO  <= ISNULL(@ValorAte, a.VALOR_DEBITO))
               OR (a.VALOR_CREDITO <> 0 AND a.VALOR_CREDITO >= ISNULL(@ValorDe, a.VALOR_CREDITO) AND a.VALOR_CREDITO <= ISNULL(@ValorAte, a.VALOR_CREDITO)))
          AND (   @Busca = N''
               OR a.PESSOA      COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.OBRA        COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.EMPRESA     COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.COMPLEMENTO COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.OBSERVACAO  COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.IMOVEL      COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.PLANO3      COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.HISTORICO   COLLATE Latin1_General_CI_AI LIKE @Like
               OR a.DOCUMENTO   LIKE @Like
               OR a.NOTA_FISCAL LIKE @Like
               OR (@Valor IS NOT NULL AND (a.VALOR_DEBITO = @Valor OR a.VALOR_CREDITO = @Valor)))
        OPTION (RECOMPILE);

        SELECT @Linhas = COUNT(*), @Debito = ISNULL(SUM(f.VALOR_DEBITO), 0), @Credito = ISNULL(SUM(f.VALOR_CREDITO), 0) FROM #F f;

        IF @Tudo = 1
        BEGIN
            SET @Maximo = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_ARQ_MORTO_MAX_EXPORTAR'), 20000);
            IF @Maximo NOT BETWEEN 1 AND 100000 SET @Maximo = 20000;
            IF @Formato = 'PDF'
            BEGIN
                SET @MaximoPdf = ISNULL(SIS.fn_SIS_Parametro_Inteiro('SAIDA_PDF_MAX_LINHAS'), 3000);
                IF @MaximoPdf > 0 AND @Linhas > @MaximoPdf
                BEGIN
                    SET @Erro = N'São ' + CONVERT(NVARCHAR(12), @Linhas) + N' linhas, mais que o limite de ' + CONVERT(NVARCHAR(12), @MaximoPdf)
                              + N' para PDF e impressão (parâmetro SAIDA_PDF_MAX_LINHAS). Use os filtros para diminuir ou escolha o Excel.';
                    THROW 50001, @Erro, 1;
                END;
            END;
            IF @Linhas > @Maximo
            BEGIN
                SET @Erro = N'São ' + CONVERT(NVARCHAR(12), @Linhas) + N' linhas, mais que o limite de ' + CONVERT(NVARCHAR(12), @Maximo)
                          + N' da planilha (parâmetro FIN_ARQ_MORTO_MAX_EXPORTAR). Use os filtros para diminuir, por exemplo um ano de cada vez.';
                THROW 50001, @Erro, 1;
            END;
            SELECT @Pagina = 1, @PorPagina = CASE WHEN @Linhas < 1 THEN 1 ELSE @Linhas END;
        END;

        SET @EtapaAtual = 'Página';
        CREATE TABLE #Pg (ORDEM INT NOT NULL, ID_ARQUIVO_MORTO BIGINT NOT NULL);
        INSERT INTO #Pg (ORDEM, ID_ARQUIVO_MORTO)
        SELECT x.ORDEM, x.ID_ARQUIVO_MORTO
        FROM (SELECT f.ID_ARQUIVO_MORTO,
                     ROW_NUMBER() OVER (ORDER BY CASE WHEN @Ordem = 'PARCEIRO' THEN f.PESSOA END,
                                                 CASE WHEN @Ordem = 'VALOR'    THEN f.VALOR_DEBITO + f.VALOR_CREDITO END DESC,
                                                 CASE WHEN @Ordem = 'ANTIGAS'  THEN f.DT_MOVIMENTO END,
                                                 CASE WHEN @Ordem = 'ANTIGAS'  THEN f.ID_ARQUIVO_MORTO END,
                                                 f.DT_MOVIMENTO DESC, f.ID_ARQUIVO_MORTO DESC) AS ORDEM
              FROM #F f) x
        WHERE x.ORDEM > CONVERT(BIGINT, @Pagina - 1) * @PorPagina
          AND x.ORDEM <= CONVERT(BIGINT, @Pagina) * @PorPagina;

        SET @EtapaAtual = 'Consulta';
        SELECT a.ID_ARQUIVO_MORTO, a.DT_MOVIMENTO, a.DT_VENCIMENTO, a.DT_PAGAMENTO,
               a.EMPRESA, a.OBRA, a.PESSOA, a.CONTA, a.PLANO1, a.PLANO2, a.PLANO3,
               a.HISTORICO, a.COMPLEMENTO, a.DOCUMENTO, a.NOTA_FISCAL, a.IMOVEL,
               a.VALOR_DEBITO, a.VALOR_CREDITO, a.CONFIRMADO, a.ORIGEM_ACCESS, a.CODIGO_ACCESS,
               a.EFETUADO, a.OBSERVACAO,
               @Linhas AS TOTAL_LINHAS, @Debito AS TOTAL_DEBITO, @Credito AS TOTAL_CREDITO, @PorPagina AS POR_PAGINA,
               a.TIPO_LINHA, t.ID_LANCAMENTO AS RETORNO_LANCAMENTO, t.DT_CRIACAO AS RETORNO_DATA, t.USUARIO_CRIACAO AS RETORNO_USUARIO, t.MOTIVO AS RETORNO_MOTIVO
        FROM #Pg p
        INNER JOIN FIN.Arquivo_Morto a WITH (NOLOCK) ON a.ID_ARQUIVO_MORTO = p.ID_ARQUIVO_MORTO
        LEFT  JOIN FIN.Arquivo_Morto_Retorno t WITH (NOLOCK) ON t.ORIGEM_ACCESS = a.ORIGEM_ACCESS AND t.CODIGO_ACCESS = a.CODIGO_ACCESS AND t.DESFEITO = 0
        ORDER BY p.ORDEM;

        DROP TABLE IF EXISTS #F;
        DROP TABLE IF EXISTS #Pg;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #F;
            DROP TABLE IF EXISTS #Pg;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar o arquivo morto. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Arquivo_Morto_Retornar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Arquivo_Morto_Retornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : "Retornar ao movimento" (AM-c, pedido do Celso de 17/11/2026,
                regras aprovadas em 21/12/2026): cada linha marcada do arquivo
                morto vira um lançamento com uma parcela (débito = a pagar,
                crédito = a receber). Tudo-ou-nada.
                @Linhas: JSON [{"id":1,"idCentroCusto":null,"idPessoa":null,
                "idPlanoConta":null,"idConta":null}]; o que vier preenchido
                vale no lugar do de-para da migração.
                Linha PAGA (Confirmado, ou Efetuado com data de pagamento, como
                na migração) volta paga na data original; sem data, usa o
                vencimento (ou a data do movimento), com aviso. A baixa NÃO
                gera movimento no banco: não muda saldo nem conciliação. Livro
                caixa, custo e notas não mudam, porque até *_MIGRADO_ATE eles
                usam as linhas do Access; por isso pagamento depois do menor
                desses limites é recusado.
                Linha NÃO PAGA volta em aberto, sem baixa.
                Não voltam: resumo "Sd Acum", contrapartida ("Creditos" e
                "Debitos"), movimento entre contas, total de pagamento em lote, linha sem valor ou com
                débito e crédito, linha já retornada ou que já existe no
                movimento e linha de mês fechado (conta contábil).
                Cadastro antigo inativo é aceito (é história).
                ORIGEM do lançamento = MIGRACAO (veio do Access: pode ser
                cancelado, não vai para a lixeira); lote ARQ_MORTO_RETORNO.
                Senha: a API confere e manda @SenhaConferida (como na
                restauração de backup). Motivo obrigatório.
                @SomenteConferir = 1: prévia (sem senha nem motivo).
                Permissão: RETORNAR em FIN_ARQUIVO_MORTO e ser administrador
                (perfil comum não faz, mesmo com a ação marcada). Limite por
                vez: FIN_ARQ_MORTO_MAX_RETORNAR.
                Devolve uma linha por linha pedida (ou uma só, na recusa
                geral), com SUCESSO, MENSAGEM, PENDENTE (falta escolher algo ou
                há linha que não volta) e ID_LOTE repetidos. SITUACAO: PRONTA,
                ESCOLHER (CAMPOS diz o que falta) ou NAO_VOLTA.

  Changelog:
    v1.0 (21/12/2026) - Criação (AM-c1).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = 2, @Linhas = N'[{"id":1}]', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Arquivo_Morto_Retornar]
    @IdUsuario        INT,
    @Linhas           NVARCHAR(MAX)  = NULL,
    @Motivo           NVARCHAR(400)  = NULL,
    @SenhaConferida   BIT            = 0,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Arquivo_Morto_Retornar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Maximo      INT;
    DECLARE @Qtd         INT = 0;
    DECLARE @Pendente    BIT = 0;
    DECLARE @Gravou      BIT = 0;
    DECLARE @IdLote      BIGINT;
    DECLARE @Nulo        BIGINT = NULL;
    DECLARE @MigradoAte  DATE;
    DECLARE @Descricao   NVARCHAR(400);

    DROP TABLE IF EXISTS #R;
    DROP TABLE IF EXISTS #Mapa;
    CREATE TABLE #R (ORDEM INT NOT NULL, ID_ARQUIVO_MORTO BIGINT NULL, ID_CENTRO_CUSTO INT NULL, ID_PESSOA INT NULL, ID_PLANO_CONTA INT NULL, ID_CONTA INT NULL,
                     ACHOU BIT NOT NULL DEFAULT (0), ORIGEM_ACCESS VARCHAR(20) NULL, CODIGO_ACCESS INT NULL, TIPO_LINHA VARCHAR(15) NULL,
                     TIPO CHAR(1) NULL, VALOR DECIMAL(18,2) NULL, PAGO BIT NOT NULL DEFAULT (0), ID_EMPRESA INT NULL,
                     DT_EMISSAO DATE NULL, DT_VENCIMENTO DATE NULL, DT_PAGAMENTO DATE NULL, INTEGRACAO VARCHAR(12) NULL, ID_HISTORICO_PADRAO INT NULL,
                     DOCUMENTO NVARCHAR(40) NULL, HISTORICO NVARCHAR(200) NULL, OBSERVACAO NVARCHAR(2000) NULL,
                     SITUACAO VARCHAR(10) NOT NULL DEFAULT ('PRONTA'), CAMPOS VARCHAR(100) NOT NULL DEFAULT (''), AVISO NVARCHAR(400) NOT NULL DEFAULT (N''));
    CREATE TABLE #Mapa (ORDEM INT NOT NULL PRIMARY KEY, ID_LANCAMENTO BIGINT NOT NULL);

    BEGIN TRY
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);
        SET @Maximo          = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_ARQ_MORTO_MAX_RETORNAR'), 50);
        IF @Maximo NOT BETWEEN 1 AND 1000 SET @Maximo = 50;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_ARQUIVO_MORTO', 'RETORNAR') = 0 OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1
            SET @Recusa = N'Só os administradores podem retornar linhas do arquivo morto ao movimento.';
        IF @Recusa = N'' AND ISNULL(ISJSON(@Linhas), 0) = 0
            SET @Recusa = N'Marque pelo menos uma linha.';

        IF @Recusa = N''
        BEGIN
            INSERT INTO #R (ORDEM, ID_ARQUIVO_MORTO, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_CONTA)
            SELECT CONVERT(INT, j.[key]) + 1, x.id, x.idCentroCusto, x.idPessoa, x.idPlanoConta, x.idConta
            FROM OPENJSON(@Linhas) j
            CROSS APPLY OPENJSON(j.[value]) WITH (id BIGINT, idCentroCusto INT, idPessoa INT, idPlanoConta INT, idConta INT) x
            WHERE j.[type] = 5;
            SET @Qtd = @@ROWCOUNT;

            IF @Qtd = 0
                SET @Recusa = N'Marque pelo menos uma linha.';
            ELSE IF @Qtd > @Maximo
                SET @Recusa = N'São ' + CONVERT(NVARCHAR(12), @Qtd) + N' linhas, mais que o limite de ' + CONVERT(NVARCHAR(12), @Maximo)
                            + N' por vez (parâmetro FIN_ARQ_MORTO_MAX_RETORNAR).';
            ELSE IF EXISTS (SELECT 1 FROM #R r GROUP BY r.ID_ARQUIVO_MORTO HAVING COUNT(*) > 1)
                SET @Recusa = N'A mesma linha foi marcada mais de uma vez.';
        END;
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do retorno (pelo menos 5 letras).';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND ISNULL(@SenhaConferida, 0) = 0
            SET @Recusa = N'Senha não confere. Digite a sua senha de entrada no sistema.';

        IF @Recusa = N''
        BEGIN
            ---------------------------------------------------------------------
            -- 1) Dados da linha (o que o administrador escolheu vale antes do de-para)
            ---------------------------------------------------------------------
            SET @EtapaAtual = 'Dados das linhas';
            SELECT @MigradoAte = MIN(TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(p.VALOR)), N''), 23))
            FROM SIS.Parametro p
            WHERE p.CHAVE IN ('FIN_LIVRO_MIGRADO_ATE', 'FIN_CUSTO_MIGRADO_ATE', 'FIN_NF_MIGRADO_ATE');

            UPDATE r
               SET r.ACHOU = 1, r.ORIGEM_ACCESS = a.ORIGEM_ACCESS, r.CODIGO_ACCESS = a.CODIGO_ACCESS, r.TIPO_LINHA = a.TIPO_LINHA,
                   r.TIPO            = CASE WHEN a.VALOR_DEBITO <> 0 THEN 'P' ELSE 'R' END,
                   r.VALOR           = a.VALOR_DEBITO + a.VALOR_CREDITO,
                   r.PAGO            = v.PAGO,
                   r.ID_CENTRO_CUSTO = COALESCE(r.ID_CENTRO_CUSTO, a.ID_CENTRO_CUSTO),
                   r.ID_PESSOA       = COALESCE(r.ID_PESSOA, a.ID_PESSOA),
                   r.ID_PLANO_CONTA  = COALESCE(r.ID_PLANO_CONTA, a.ID_PLANO_CONTA),
                   r.ID_CONTA        = COALESCE(r.ID_CONTA, a.ID_CONTA),
                   r.DT_EMISSAO      = COALESCE(a.DT_MOVIMENTO, a.DT_VENCIMENTO, a.DT_PAGAMENTO),
                   r.DT_VENCIMENTO   = COALESCE(a.DT_VENCIMENTO, a.DT_MOVIMENTO, a.DT_PAGAMENTO),
                   r.DT_PAGAMENTO    = CASE WHEN v.PAGO = 1 THEN COALESCE(a.DT_PAGAMENTO, a.DT_VENCIMENTO, a.DT_MOVIMENTO) END,
                   r.INTEGRACAO      = CASE WHEN a.INTEGRACAO = '' THEN 'COMPLETA' ELSE a.INTEGRACAO END,
                   r.ID_HISTORICO_PADRAO = h.ID_HISTORICO_PADRAO,
                   r.DOCUMENTO       = LEFT(a.DOCUMENTO, 40),
                   r.HISTORICO       = LEFT(ISNULL(NULLIF(a.COMPLEMENTO, N''), a.HISTORICO), 200),
                   r.OBSERVACAO      = LEFT(CONCAT_WS(N' | ', N'Retornado do arquivo morto (' + a.ORIGEM_ACCESS + N' ' + CONVERT(NVARCHAR(12), a.CODIGO_ACCESS) + N')',
                                                      N'NF: ' + NULLIF(a.NOTA_FISCAL, N''), N'Imóvel: ' + NULLIF(a.IMOVEL, N''), NULLIF(a.OBSERVACAO, N'')), 2000),
                   r.AVISO           = CASE WHEN v.PAGO = 1 AND a.DT_PAGAMENTO IS NULL
                                            THEN N'Paga no Access sem data de pagamento: usa ' + CASE WHEN a.DT_VENCIMENTO IS NOT NULL THEN N'o vencimento.' ELSE N'a data do movimento.' END
                                            ELSE N'' END
            FROM #R r
            INNER JOIN FIN.Arquivo_Morto a ON a.ID_ARQUIVO_MORTO = r.ID_ARQUIVO_MORTO
            CROSS APPLY (SELECT CAST(CASE WHEN a.CONFIRMADO = 1 OR (a.EFETUADO = 1 AND a.DT_PAGAMENTO IS NOT NULL) THEN 1 ELSE 0 END AS BIT) AS PAGO) v
            OUTER APPLY (SELECT TOP (1) x.ID_HISTORICO_PADRAO FROM FIN.Historico_Padrao x
                         WHERE a.HISTORICO <> N'' AND x.DESCRICAO = a.HISTORICO ORDER BY x.ID_HISTORICO_PADRAO) h;

            -- empresa = a do centro de custo; paga sem conta conhecida = a conta padrão da empresa (só informativa: não há movimento no banco)
            UPDATE r SET r.ID_EMPRESA = c.ID_EMPRESA
            FROM #R r INNER JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = r.ID_CENTRO_CUSTO;
            UPDATE r SET r.ID_CONTA = e.ID_CONTA_BANCARIA_PADRAO
            FROM #R r INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = r.ID_EMPRESA
            WHERE r.ID_CONTA IS NULL AND r.PAGO = 1;

            ---------------------------------------------------------------------
            -- 2) O que não volta (a primeira regra que pega é a mostrada)
            ---------------------------------------------------------------------
            SET @EtapaAtual = 'Regras';
            UPDATE r
               SET r.SITUACAO = 'NAO_VOLTA', r.AVISO = n.TEXTO
            FROM #R r
            CROSS APPLY (SELECT CAST(CASE
                    WHEN r.ACHOU = 0 THEN N'Linha não encontrada no arquivo morto.'
                    WHEN EXISTS (SELECT 1 FROM FIN.Arquivo_Morto_Retorno t WHERE t.ORIGEM_ACCESS = r.ORIGEM_ACCESS AND t.CODIGO_ACCESS = r.CODIGO_ACCESS AND t.DESFEITO = 0)
                         THEN N'Esta linha já foi retornada ao movimento.'
                    WHEN r.TIPO_LINHA = 'RESUMO'        THEN N'Resumo de saldo do Access ("Sd Acum"): não é movimento.'
                    WHEN r.TIPO_LINHA = 'CONTRAPARTIDA' THEN N'Contrapartida do Access (contas "Creditos" e "Debitos"): não é conta a pagar nem a receber.'
                    WHEN r.TIPO_LINHA = 'TRANSFERENCIA' THEN N'Movimento entre contas (suprimento de caixa, depósito): não é conta a pagar nem a receber.'
                    WHEN r.TIPO_LINHA = 'PAGTO_LOTE'    THEN N'Total de um pagamento em lote: retorne as contas que ele pagou, não o total.'
                    WHEN EXISTS (SELECT 1 FROM FIN.Arquivo_Morto a WHERE a.ID_ARQUIVO_MORTO = r.ID_ARQUIVO_MORTO AND a.VALOR_DEBITO <> 0 AND a.VALOR_CREDITO <> 0)
                         THEN N'Linha com débito e crédito juntos: inclua pela tela de contas a pagar ou a receber.'
                    WHEN r.VALOR <= 0 THEN N'Linha sem valor, ou com valor negativo.'
                    WHEN r.DT_EMISSAO IS NULL THEN N'Linha sem nenhuma data.'
                    WHEN EXISTS (SELECT 1 FROM FIN.Lancamento l WHERE l.ORIGEM_ACCESS = r.ORIGEM_ACCESS AND l.CODIGO_ACCESS = r.CODIGO_ACCESS)
                         THEN N'Esta conta do Access já existe no movimento.'
                    WHEN r.DT_PAGAMENTO > @Hoje THEN N'A data do pagamento seria futura.'
                    WHEN r.DT_PAGAMENTO > @MigradoAte THEN N'Pagamento depois de ' + CONVERT(NVARCHAR(10), @MigradoAte, 103) + N' (fim dos dados do Access): mudaria o livro caixa e o custo. Inclua pela tela normal.'
                    WHEN EXISTS (SELECT 1 FROM FIN.Mes_Fechado f
                                 INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = r.ID_PLANO_CONTA AND pc.CONTABIL = 1
                                 WHERE f.ID_EMPRESA = r.ID_EMPRESA AND f.FECHADO = 1
                                   AND f.MES IN (DATEFROMPARTS(YEAR(r.DT_EMISSAO), MONTH(r.DT_EMISSAO), 1), DATEFROMPARTS(YEAR(ISNULL(r.DT_PAGAMENTO, r.DT_EMISSAO)), MONTH(ISNULL(r.DT_PAGAMENTO, r.DT_EMISSAO)), 1)))
                         THEN N'O mês desta conta está fechado nesta empresa (conta contábil).'
                    ELSE N'' END AS NVARCHAR(400)) AS TEXTO) n
            WHERE n.TEXTO <> N'';

            ---------------------------------------------------------------------
            -- 3) O que falta escolher (não existe no cadastro novo, ou está na lixeira)
            ---------------------------------------------------------------------
            UPDATE r
               SET r.CAMPOS = c.LISTA, r.SITUACAO = 'ESCOLHER'
            FROM #R r
            CROSS APPLY (SELECT CAST(CONCAT_WS(',',
                    CASE WHEN r.ID_EMPRESA IS NULL OR SIS.fn_SIS_Na_Lixeira(N'CAD.Centro_Custo', r.ID_CENTRO_CUSTO) = 1 THEN 'CENTRO' END,
                    CASE WHEN NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = r.ID_PESSOA) OR SIS.fn_SIS_Na_Lixeira(N'CAD.Pessoa', r.ID_PESSOA) = 1 THEN 'PESSOA' END,
                    CASE WHEN NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta p WHERE p.ID_PLANO_CONTA = r.ID_PLANO_CONTA) OR SIS.fn_SIS_Na_Lixeira(N'CAD.Plano_Conta', r.ID_PLANO_CONTA) = 1 THEN 'PLANO' END,
                    CASE WHEN r.PAGO = 1 AND NOT EXISTS (SELECT 1 FROM BANCO.Conta k WHERE k.ID_CONTA = r.ID_CONTA) THEN 'CONTA' END) AS VARCHAR(100)) AS LISTA) c
            WHERE r.SITUACAO = 'PRONTA' AND c.LISTA <> '';

            IF EXISTS (SELECT 1 FROM #R r WHERE r.SITUACAO <> 'PRONTA') SET @Pendente = 1;
            IF @SomenteConferir = 0 AND @Pendente = 1
                SET @Recusa = N'Nada foi gravado: há linha que não pode voltar ou com dado a escolher. Confira a lista.';
        END;

        IF @Recusa = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario    = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            SET @Descricao  = LEFT(N'Retorno do arquivo morto ao movimento: ' + @Motivo, 400);

            BEGIN TRANSACTION;

            EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'ARQ_MORTO_RETORNO', @Descricao = @Descricao,
                 @TabelaReferencia = N'FIN.Lancamento', @IdLote = @IdLote OUTPUT;

            MERGE FIN.Lancamento AS d
            USING #R AS s ON 1 = 0
            WHEN NOT MATCHED THEN INSERT (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, DOCUMENTO, DT_EMISSAO, DT_COMPETENCIA,
                                          HISTORICO, OBSERVACAO, VALOR_TOTAL, ORIGEM, ID_LOTE, INTEGRACAO, CODIGO_ACCESS, ORIGEM_ACCESS, USUARIO_CRIACAO)
                 VALUES (s.TIPO, s.ID_EMPRESA, s.ID_CENTRO_CUSTO, s.ID_PESSOA, s.ID_PLANO_CONTA, s.ID_HISTORICO_PADRAO, s.DOCUMENTO, s.DT_EMISSAO,
                         DATEFROMPARTS(YEAR(s.DT_EMISSAO), MONTH(s.DT_EMISSAO), 1), s.HISTORICO, s.OBSERVACAO, s.VALOR, 'MIGRACAO', @IdLote, s.INTEGRACAO,
                         s.CODIGO_ACCESS, s.ORIGEM_ACCESS, @Usuario)
            OUTPUT s.ORDEM, inserted.ID_LANCAMENTO INTO #Mapa (ORDEM, ID_LANCAMENTO);

            INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
            SELECT m.ID_LANCAMENTO, 1, 1, r.DT_VENCIMENTO, r.VALOR, k.ID_CONTA, @IdLote, r.CODIGO_ACCESS, @Usuario
            FROM #R r
            INNER JOIN #Mapa m ON m.ORDEM = r.ORDEM
            LEFT  JOIN BANCO.Conta k ON k.ID_CONTA = r.ID_CONTA AND (r.PAGO = 1 OR k.ATIVO = 1);

            INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, ID_MOVIMENTO, COMPENSADO, DT_COMPENSACAO, OBSERVACAO, ID_LOTE, CODIGO_ACCESS, USUARIO_CRIACAO)
            SELECT p.ID_PARCELA, r.DT_PAGAMENTO, r.ID_CONTA, 'OUTRA', r.VALOR, NULL, 1, r.DT_PAGAMENTO,
                   LEFT(N'Retornado do arquivo morto: sem movimento no banco. ' + r.AVISO, 400), @IdLote, r.CODIGO_ACCESS, @Usuario
            FROM #R r
            INNER JOIN #Mapa m ON m.ORDEM = r.ORDEM
            INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = m.ID_LANCAMENTO
            WHERE r.PAGO = 1;

            -- o índice único barra o mesmo retorno feito ao mesmo tempo por outra pessoa
            INSERT INTO FIN.Arquivo_Morto_Retorno (ORIGEM_ACCESS, CODIGO_ACCESS, ID_LANCAMENTO, ID_LOTE, PAGO, MOTIVO, USUARIO_CRIACAO)
            SELECT r.ORIGEM_ACCESS, r.CODIGO_ACCESS, m.ID_LANCAMENTO, @IdLote, r.PAGO, @Motivo, @Usuario
            FROM #R r INNER JOIN #Mapa m ON m.ORDEM = r.ORDEM;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
            SELECT N'FIN.Lancamento', m.ID_LANCAMENTO, 'ARQ_MORTO_RETORNO', 'MOTIVO',
                   LEFT(N'Retornado do arquivo morto ' + CASE WHEN r.PAGO = 1 THEN N'como pago em ' + CONVERT(NVARCHAR(10), r.DT_PAGAMENTO, 103) + N'. ' ELSE N'em aberto. ' END + r.AVISO, 400),
                   @Motivo, r.ID_ARQUIVO_MORTO, @IdUsuario, @Usuario
            FROM #R r INNER JOIN #Mapa m ON m.ORDEM = r.ORDEM;

            EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
            COMMIT TRANSACTION;
            SET @Gravou = 1;
            EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;

        IF ERROR_NUMBER() IN (2601, 2627)
            SET @Recusa = N'Uma destas linhas acabou de ser retornada por outra pessoa. Nada foi gravado: busque de novo.';
        ELSE
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            SET @Recusa = N'Não foi possível retornar as linhas. Nada foi gravado; o erro foi registrado para análise.';
        END;
        SELECT @Gravou = 0, @IdLote = NULL;
        DELETE FROM #Mapa;
    END CATCH;

    SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
           CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                     WHEN @Gravou = 1 AND @Qtd = 1 THEN N'1 linha retornada ao movimento.'
                     WHEN @Gravou = 1 THEN CONVERT(NVARCHAR(12), @Qtd) + N' linhas retornadas ao movimento.'
                     ELSE N'Prévia do retorno.' END AS NVARCHAR(400)) AS MENSAGEM,
           @Pendente AS PENDENTE, @IdLote AS ID_LOTE,
           r.ID_ARQUIVO_MORTO, r.SITUACAO, r.CAMPOS, r.AVISO, r.TIPO, r.PAGO, r.VALOR, r.DT_EMISSAO, r.DT_VENCIMENTO, r.DT_PAGAMENTO,
           r.ID_EMPRESA, CAST(ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS NVARCHAR(200)) AS EMPRESA,
           r.ID_CENTRO_CUSTO, c.DESCRICAO AS CENTRO_CUSTO, r.ID_PESSOA, p.NOME AS PESSOA, r.ID_PLANO_CONTA, r.ID_CONTA, k.DESCRICAO AS CONTA,
           a.PESSOA AS PESSOA_ACCESS, a.OBRA AS OBRA_ACCESS, a.PLANO3 AS PLANO_ACCESS, a.CONTA AS CONTA_ACCESS, r.DOCUMENTO, r.HISTORICO, m.ID_LANCAMENTO
    FROM (SELECT 1 AS UM) u
    LEFT JOIN #R r                ON 1 = 1
    LEFT JOIN #Mapa m             ON m.ORDEM = r.ORDEM
    LEFT JOIN FIN.Arquivo_Morto a ON a.ID_ARQUIVO_MORTO = r.ID_ARQUIVO_MORTO
    LEFT JOIN CAD.Empresa e       ON e.ID_EMPRESA = r.ID_EMPRESA
    LEFT JOIN CAD.Centro_Custo c  ON c.ID_CENTRO_CUSTO = r.ID_CENTRO_CUSTO
    LEFT JOIN CAD.Pessoa p        ON p.ID_PESSOA = r.ID_PESSOA
    LEFT JOIN BANCO.Conta k       ON k.ID_CONTA = r.ID_CONTA
    ORDER BY r.ORDEM;

    DROP TABLE IF EXISTS #R;
    DROP TABLE IF EXISTS #Mapa;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Arquivo_Morto_Retorno_Desfazer.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Arquivo_Morto_Retorno_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Desfaz o "Retornar ao movimento" (AM-c) de uma linha do arquivo
                morto: apaga o lançamento, a parcela e a baixa criados por ele e
                libera a linha para voltar de novo. O registro do retorno fica,
                com quem desfez e o motivo, e a auditoria guarda o que saiu.
                Só enquanto ninguém mexeu: recusa se o lançamento ou a parcela
                foi alterado, se há baixa ou estorno além do original, anexo,
                pendência ou reajuste, ou se o mês foi fechado (conta contábil).
                Permissão: a mesma do retorno (RETORNAR e administrador).
                Motivo obrigatório. Devolve 1 linha: SUCESSO, MENSAGEM e ID.

  Changelog:
    v1.0 (21/12/2026) - Criação (AM-c1).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Arquivo_Morto_Retorno_Desfazer @IdUsuario = 2, @IdArquivoMorto = 1, @Motivo = N'marcada por engano';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Arquivo_Morto_Retorno_Desfazer]
    @IdUsuario       INT,
    @IdArquivoMorto  BIGINT,
    @Motivo          NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc      NVARCHAR(128) = N'[FIN].[FIN_Arquivo_Morto_Retorno_Desfazer]';
    DECLARE @EtapaAtual    VARCHAR(100)  = 'Validação';
    DECLARE @Recusa        NVARCHAR(400) = N'';
    DECLARE @Usuario       NVARCHAR(100);
    DECLARE @IdRetorno     BIGINT;
    DECLARE @IdLancamento  BIGINT;
    DECLARE @IdLote        BIGINT;
    DECLARE @Pago          BIT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_ARQUIVO_MORTO', 'RETORNAR') = 0 OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1
            SET @Recusa = N'Só os administradores podem desfazer o retorno do arquivo morto.';
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo para desfazer (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;

            SELECT @IdRetorno = t.ID_ARQUIVO_MORTO_RETORNO, @IdLancamento = t.ID_LANCAMENTO, @IdLote = t.ID_LOTE, @Pago = t.PAGO
            FROM FIN.Arquivo_Morto a
            INNER JOIN FIN.Arquivo_Morto_Retorno t WITH (UPDLOCK, HOLDLOCK) ON t.ORIGEM_ACCESS = a.ORIGEM_ACCESS AND t.CODIGO_ACCESS = a.CODIGO_ACCESS AND t.DESFEITO = 0
            WHERE a.ID_ARQUIVO_MORTO = @IdArquivoMorto;

            IF @IdRetorno IS NULL
                SET @Recusa = N'Esta linha não está retornada ao movimento.';
            ELSE IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (UPDLOCK, HOLDLOCK)
                                WHERE l.ID_LANCAMENTO = @IdLancamento AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.DT_ALTERACAO IS NULL)
                 OR (SELECT COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento) <> 1
                 OR EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND (p.DT_ALTERACAO IS NOT NULL OR p.ID_LOTE <> @IdLote))
                 OR (SELECT COUNT(*) FROM FIN.Baixa b WITH (UPDLOCK, HOLDLOCK) INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                     WHERE p.ID_LANCAMENTO = @IdLancamento) <> CONVERT(INT, @Pago)
                 OR EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                            WHERE p.ID_LANCAMENTO = @IdLancamento AND (ISNULL(b.ID_LOTE, 0) <> @IdLote OR b.ID_MOVIMENTO IS NOT NULL OR b.DT_ALTERACAO IS NOT NULL))
                 OR EXISTS (SELECT 1 FROM FIN.Lancamento_Pendencia d WHERE d.ID_LANCAMENTO = @IdLancamento)
                 OR EXISTS (SELECT 1 FROM FIN.Parcela_Reajuste d INNER JOIN FIN.Parcela p ON p.ID_PARCELA = d.ID_PARCELA WHERE p.ID_LANCAMENTO = @IdLancamento)
                 OR EXISTS (SELECT 1 FROM FIN.Reajuste_Item d INNER JOIN FIN.Parcela p ON p.ID_PARCELA = d.ID_PARCELA WHERE p.ID_LANCAMENTO = @IdLancamento)
                 OR EXISTS (SELECT 1 FROM SIS.Anexo x WHERE x.TABELA_REFERENCIA = N'FIN.Lancamento' AND x.ID_REFERENCIA = @IdLancamento)
                SET @Recusa = N'O lançamento nº ' + CONVERT(NVARCHAR(20), @IdLancamento) + N' já foi alterado, baixado, cancelado ou recebeu anexo ou pendência: acerte pela ficha dele.';
            ELSE IF EXISTS (SELECT 1 FROM FIN.Lancamento l
                            INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
                            INNER JOIN FIN.Mes_Fechado f  ON f.ID_EMPRESA = l.ID_EMPRESA AND f.FECHADO = 1
                            WHERE l.ID_LANCAMENTO = @IdLancamento
                              AND (f.MES = l.DT_COMPETENCIA
                                   OR EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                                              WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND f.MES = DATEFROMPARTS(YEAR(b.DT_PAGAMENTO), MONTH(b.DT_PAGAMENTO), 1))))
                SET @Recusa = N'O mês do lançamento está fechado (conta contábil).';

            IF @Recusa = N''
            BEGIN
                SET @EtapaAtual = 'Gravação';
                DELETE b FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA WHERE p.ID_LANCAMENTO = @IdLancamento;
                DELETE FROM FIN.Parcela WHERE ID_LANCAMENTO = @IdLancamento;
                DELETE FROM FIN.Lancamento WHERE ID_LANCAMENTO = @IdLancamento;

                UPDATE FIN.Arquivo_Morto_Retorno
                   SET DESFEITO = 1, DT_DESFEITO = SYSDATETIME(), USUARIO_DESFEITO = @Usuario, MOTIVO_DESFEITO = @Motivo
                WHERE ID_ARQUIVO_MORTO_RETORNO = @IdRetorno;

                -- lote sem nenhum retorno vigente = desfeito por inteiro
                UPDATE x
                   SET x.SITUACAO = 'CANCELADO', x.DT_ALTERACAO = SYSDATETIME(), x.USUARIO_ALTERACAO = @Usuario
                FROM SIS.Lote x
                WHERE x.ID_LOTE = @IdLote AND NOT EXISTS (SELECT 1 FROM FIN.Arquivo_Morto_Retorno t WHERE t.ID_LOTE = @IdLote AND t.DESFEITO = 0);
            END;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado: só solta os bloqueios
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Recusa = N'Não foi possível desfazer o retorno. Nada foi gravado; o erro foi registrado para análise.';
    END CATCH;

    SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
           CAST(CASE WHEN @Recusa = N'' THEN N'Retorno desfeito: a linha voltou a ficar só no arquivo morto.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
           @IdArquivoMorto AS ID;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Arquivo_Morto_DePara.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do de-para do arquivo morto (FIN.Arquivo_Morto)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : AM-c1: preenche em FIN.Arquivo_Morto o que o "Retornar ao
                movimento" precisa e que só a migração sabe (schema MIG):
                obra/centro de custo, parceiro, conta do plano e conta bancária
                do cadastro novo, integração contábil e TIPO_LINHA:
                  TITULO        conta a pagar ou a receber (pode voltar);
                  CONTRAPARTIDA linha das contas "Creditos" e "Debitos";
                  PAGTO_LOTE    saída do banco pelo total de um pagamento em
                                lote (os títulos do lote são as outras linhas;
                                lote sem título nenhum = a linha é o título);
                  TRANSFERENCIA movimento entre contas (grupo 1 do plano do
                                Access, "Movimento Contas": suprimento de caixa,
                                depósito...; também fica fora do custo);
                  RESUMO        "Sd Acum".
                Título pago em lote: ID_CONTA = o banco que pagou o lote.
                Só preenche linha ainda sem TIPO_LINHA (idempotente). Sem o
                schema MIG no banco, só separa os resumos e os títulos.
                Nova carga do arquivo morto pela migração: rodar de novo.

  Changelog:
    v1.0 (21/12/2026) - Criação (AM-c1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
SET XACT_ABORT ON;

IF OBJECT_ID(N'MIG.Movimento', N'U') IS NOT NULL AND OBJECT_ID(N'MIG.DePara_Centro', N'U') IS NOT NULL AND OBJECT_ID(N'MIG.DePara_Plano', N'U') IS NOT NULL
   AND EXISTS (SELECT 1 FROM FIN.Arquivo_Morto a WHERE a.TIPO_LINHA = '')
BEGIN
    DROP TABLE IF EXISTS #Lote;

    -- pagamento em lote: o banco que pagou (só quando é um só)
    SELECT m.UNIDADE, MIN(k.ID_CONTA) AS ID_CONTA
    INTO #Lote
    FROM MIG.Movimento m
    INNER JOIN BANCO.Conta k ON k.CODIGO_ACCESS = m.CONTA
    WHERE m.UNIDADE LIKE 'L:%' AND m.TIPO_CONTA = 'BCO' AND m.LADO = 'D'
    GROUP BY m.UNIDADE
    HAVING COUNT(DISTINCT k.ID_CONTA) = 1;

    -- lotes que têm pelo menos um título
    DROP TABLE IF EXISTS #ComTitulo;
    SELECT DISTINCT m.UNIDADE INTO #ComTitulo
    FROM MIG.Movimento m
    WHERE m.UNIDADE LIKE 'L:%' AND m.TIPO_CONTA = 'LOTE' AND m.LADO = 'D';

    UPDATE a
       SET a.TIPO_LINHA      = CASE WHEN a.DOCUMENTO = N'Sd Acum' THEN 'RESUMO'
                                    WHEN m.TIPO_CONTA IN ('CRED', 'DEB') THEN 'CONTRAPARTIDA'
                                    WHEN m.UNIDADE LIKE 'L:%' AND m.TIPO_CONTA IN ('BCO', 'NA') AND m.LADO = 'D' AND t.UNIDADE IS NOT NULL THEN 'PAGTO_LOTE'
                                    WHEN m.PLANO1 = 1 THEN 'TRANSFERENCIA'
                                    ELSE 'TITULO' END,
           a.ID_CENTRO_CUSTO = COALESCE(dp.ID_CENTRO_CUSTO, dc.ID_CENTRO_CUSTO),
           a.ID_EMPRESA      = COALESCE(cc.ID_EMPRESA, dc.ID_EMPRESA),
           a.ID_PESSOA       = p.ID_PESSOA,
           a.ID_PLANO_CONTA  = dp.ID_PLANO_CONTA,
           a.ID_CONTA        = CASE WHEN m.TIPO_CONTA = 'BCO' THEN k.ID_CONTA WHEN m.TIPO_CONTA = 'LOTE' THEN l.ID_CONTA END,
           a.INTEGRACAO      = CASE WHEN m.SOMENTE_INTEGRACAO = 1 THEN 'SO_CONTABIL' WHEN m.INTEGRACAO = 1 THEN 'COMPLETA' ELSE 'NENHUMA' END
    FROM FIN.Arquivo_Morto a
    INNER JOIN MIG.Movimento m     ON m.ORIGEM = a.ORIGEM_ACCESS AND m.NUM = a.CODIGO_ACCESS
    LEFT  JOIN MIG.DePara_Centro dc ON dc.CODIGO_VINCULADA = m.EMP_VINCULADA
    LEFT  JOIN MIG.DePara_Plano dp  ON dp.PLANO3_ACCESS = m.PLANO3
    LEFT  JOIN CAD.Centro_Custo cc  ON cc.ID_CENTRO_CUSTO = dp.ID_CENTRO_CUSTO
    LEFT  JOIN CAD.Pessoa p         ON p.CODIGO_ACCESS = m.PARCEIRO AND m.PARCEIRO > 1
    LEFT  JOIN BANCO.Conta k        ON k.CODIGO_ACCESS = m.CONTA
    LEFT  JOIN #Lote l              ON l.UNIDADE = m.UNIDADE
    LEFT  JOIN #ComTitulo t         ON t.UNIDADE = m.UNIDADE
    WHERE a.TIPO_LINHA = '';

    DROP TABLE IF EXISTS #Lote;
    DROP TABLE IF EXISTS #ComTitulo;
END;
GO

UPDATE a
   SET a.TIPO_LINHA = CASE WHEN a.DOCUMENTO = N'Sd Acum' THEN 'RESUMO' ELSE 'TITULO' END
FROM FIN.Arquivo_Morto a
WHERE a.TIPO_LINHA = '';
GO

PRINT N'Pacote am_c1 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
