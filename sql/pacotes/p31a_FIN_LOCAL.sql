/*******************************************************************************
  Pacote      : P31a - fechamento contabil do mes (tela FIN-0016, nasce desligada): conferencia, fechar e reabrir, documentos e extrato para o pacote; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote pf4 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P31_Homologacao_Fechamento.sql.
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
-- Arquivo: sql/objetos/FIN/FIN.Mes_Fechado.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Mes_Fechado]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Fechamento de mês por empresa (item 10 da seção 3.3 e pedido 10).
                Mês fechado bloqueia incluir, alterar, baixar e estornar só os
                lançamentos em conta do plano marcada como CONTABIL. Reabrir exige
                permissão e fica na auditoria. MES = primeiro dia do mês.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (24/12/2026) - P31a: quem fechou e quem reabriu, quando e por quê
                        (tela Fechamento contábil, FIN-0016).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Mes_Fechado]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Mes_Fechado]
    (
        ID_MES_FECHADO     INT            IDENTITY(1,1) NOT NULL,
        ID_EMPRESA         INT            NOT NULL,
        MES                DATE           NOT NULL,
        FECHADO            BIT            NOT NULL CONSTRAINT DF_Mes_Fechado_FECHADO DEFAULT (1),
        OBSERVACAO         NVARCHAR(400)  NOT NULL CONSTRAINT DF_Mes_Fechado_OBSERVACAO DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Mes_Fechado_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Mes_Fechado_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Mes_Fechado          PRIMARY KEY CLUSTERED (ID_MES_FECHADO),
        CONSTRAINT UQ_Mes_Fechado_MES      UNIQUE (ID_EMPRESA, MES),
        CONSTRAINT FK_Mes_Fechado_Empresa  FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT CK_Mes_Fechado_MES      CHECK (DAY(MES) = 1)
    );
END;
GO

IF COL_LENGTH(N'FIN.Mes_Fechado', N'DT_FECHAMENTO') IS NULL
    ALTER TABLE [FIN].[Mes_Fechado] ADD
        DT_FECHAMENTO       DATETIME2(0)   NULL,
        USUARIO_FECHAMENTO  NVARCHAR(100)  NULL,
        DT_REABERTURA       DATETIME2(0)   NULL,
        USUARIO_REABERTURA  NVARCHAR(100)  NULL,
        MOTIVO_REABERTURA   NVARCHAR(400)  NULL;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do FIN e do BANCO (03c)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas de negócio da 03c. Não
                entram: Arquivo_Morto (só consulta, carga da migração) e as linhas
                do extrato (vêm do arquivo do banco). CAD.Empresa é regerada por
                causa da coluna nova PASTA_OFX.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (26/11/2026) - Etapa 04f2c (P27): FIN.Pendencia_Tipo e
                        FIN.Lancamento_Pendencia.
    v1.2 (26/11/2026) - Etapa 04g: BANCO.Caixa_Fechamento.
    v1.3 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao.
    v1.4 (05/12/2026) - P02a: FIN.Ocorrencia (o controle da geração,
                        ULTIMA_COMPETENCIA e QTD_GERADAS, fica no registro da
                        própria geração).
    v1.5 (06/12/2026) - P33a1: FIN.Parcela_Reajuste.
    v1.6 (06/12/2026) - P33a2: FIN.Reajuste (os itens não mudam depois de gravados).
    v1.7 (06/12/2026) - P33b1: FIN.Livro_Abertura. P33b2: FIN.Livro_Entrega.
    v1.8 (22/12/2026) - P29a: FIN.Recibo (os itens não mudam depois de gravados).
    v1.9 (23/12/2026) - R27a: FIN.Reajuste_Dados (os itens não mudam depois de gravados).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Empresa',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Historico_Padrao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Mes_Fechado',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Transferencia',    @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Movimento',      @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento',       @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Parcela',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Baixa',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Pendencia_Tipo',   @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Lancamento_Pendencia', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Caixa_Fechamento', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Regra_Classificacao', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Ocorrencia', @Criar = 1, @CamposIgnorados = N'ULTIMA_COMPETENCIA,QTD_GERADAS';
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Parcela_Reajuste', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Reajuste', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Livro_Abertura', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Livro_Entrega', @Criar = 1, @CamposIgnorados = N'DT_AVISO_DESATUALIZADA';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Recibo', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'FIN.Reajuste_Dados', @Criar = 1;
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
    P31a (24/12/2026)   - tela FIN_FECHAMENTO (Fechamento contábil do mês;
                        nasce desligada): VER, INCLUIR (fechar), REABRIR e
                        EXPORTAR (pacote do mês).
    AM-c1 (21/12/2026)  - ação RETORNAR no Arquivo morto (nenhum perfil recebe).
    R27c (23/12/2026)   - FIN.Reajuste_Dados nas tabelas da tela FIN_REAJUSTE.
    R1 (21/12/2026)     - ação CORRIGIR_PARCEIRO em pagar e receber (nenhum perfil recebe).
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

-- LIBERAR_PENDENCIA, DESCONTO_LIMITE e CORRIGIR_PARCEIRO (R1): nascem sem ninguém
INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('LIBERAR_PENDENCIA' AS VARCHAR(20))), ('DESCONTO_LIMITE'), ('CORRIGIR_PARCEIRO')) v (ACAO)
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
SELECT m.ID_MODULO, NULL, 'FIN_REAJUSTE', N'Reajuste das parcelas de venda', 'TELA', 'fin/reajuste.html', 35, 0, 0, 'FIN.Reajuste,FIN.Parcela_Reajuste,FIN.Reajuste_Dados'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_REAJUSTE');

-- R27c: item que já existia (só muda por carga)
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Reajuste,FIN.Parcela_Reajuste,FIN.Reajuste_Dados', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO = 'FIN_REAJUSTE'
  AND i.TABELAS_DA_TELA <> 'FIN.Reajuste,FIN.Parcela_Reajuste,FIN.Reajuste_Dados';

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

-- P31a: Fechamento contábil do mês
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_FECHAMENTO', N'Fechamento contábil', 'TELA', 'fin/fechamento.html', 37, 0, 0, 'FIN.Mes_Fechado'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_FECHAMENTO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('REABRIR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_FECHAMENTO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Codigo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do código curto das telas (P34)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 07/12/2026
  Descrição   : Fonte ÚNICA do código curto de cada tela e ficha (prefixo do
                módulo + 4 dígitos, ex.: FIN-0036), pedido P34 do Celso, para
                os usuários se referirem a uma tela ("ponha um filtro de data
                na FIN-0008") e abrirem a tela pela busca do topo, como a
                transação do SAP.
                Regras:
                  - o código é FIXO: uma vez dado, nunca muda nem é
                    reaproveitado (tela ou ficha que sair fica desativada e
                    continua com ele); por isso a carga só preenche o que está
                    vazio e PARA com erro se o banco tiver outro código;
                  - numeração por módulo, na ordem do menu, com a ficha logo
                    depois da sua lista; tela nova recebe o próximo número
                    livre do módulo (o teste P34a mostra qual é);
                  - TODA tela nova (SIS.Item TIPO = 'TELA') e toda ficha nova
                    entram AQUI, no mesmo pacote que cria a tela: a
                    conferência do fim para a instalação se faltar código.
                Prefixos (SIS.Modulo.PREFIXO_TELA, só preenche vazio): CAD,
                IMB, VEN, FIN, COM, BCO (BANCO, decisão do Celso 07/12/2026),
                COB, OBR, GER, SIS.
                A tela MIG_CASOS só existe onde a migração roda; o código dela
                também é dado pela Carga_MIG_Tela_Casos (v1.1).
                No MASTER, vai depois de todas as cargas de telas (montar_master,
                ESPECIAL 9.8).

  Changelog:
    v1.0 (07/12/2026) - Criação (P34a).
    v1.1 (13/12/2026) - P39b: FIN_CUSTO = FIN-0011.
    v1.2 (13/12/2026) - P44b: FIN_NOTAS_FISCAIS = FIN-0012.
    v1.3 (13/12/2026) - P44e: ficha Valor atualizado das parcelas = FIN-0013.
    v1.4 (19/12/2026) - R16: FIN_RECEITAS_RECEBIDAS = FIN-0014.
    v1.5 (19/12/2026) - R10: FIN_APLICACOES = FIN-0015.
    P31a (24/12/2026) - FIN_FECHAMENTO = FIN-0016.
    v1.6 (22/12/2026) - B1a: COBR_BOLETO = COB-0001 e COBR_CONVENIO = COB-0002.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Prefixo das telas de cada módulo (só preenche o que está vazio). */
UPDATE m
   SET m.PREFIXO_TELA      = v.PREFIXO,
       m.DT_ALTERACAO      = SYSDATETIME(),
       m.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Modulo m
INNER JOIN (VALUES (CAST('CAD' AS VARCHAR(10)), CAST('CAD' AS VARCHAR(5))),
                   ('IMOB', 'IMB'), ('VENDA', 'VEN'), ('FIN', 'FIN'), ('COMP', 'COM'),
                   ('BANCO', 'BCO'), ('COBR', 'COB'), ('OBRA', 'OBR'), ('GER', 'GER'), ('SIS', 'SIS')
           ) v (MODULO, PREFIXO) ON v.MODULO = m.CODIGO
WHERE m.PREFIXO_TELA = '';
GO

/* 2. Telas do menu. */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Tela;
SELECT v.CODIGO, v.CODIGO_CURTO
INTO #Tela
FROM (VALUES
        -- Cadastros
        (CAST('CAD_EMPRESA' AS VARCHAR(40)), CAST('CAD-0001' AS VARCHAR(10))),
        ('CAD_PESSOA',          'CAD-0003'),
        ('CAD_PARCEIRO_TIPO',   'CAD-0005'),
        ('CAD_CENTRO_CUSTO',    'CAD-0006'),
        ('CAD_PLANO_CONTA',     'CAD-0008'),
        ('CAD_FERIADO',         'CAD-0009'),
        ('CAD_INDICE',          'CAD-0010'),
        -- Financeiro
        ('FIN_AGENDA',          'FIN-0001'),
        ('FIN_PAGAR',           'FIN-0002'),
        ('FIN_RECEBER',         'FIN-0003'),
        ('FIN_OCORRENCIA',      'FIN-0005'),
        ('FIN_REAJUSTE',        'FIN-0007'),
        ('FIN_LIVRO_CAIXA',     'FIN-0008'),
        ('FIN_PENDENCIA_TIPO',  'FIN-0009'),
        ('FIN_ARQUIVO_MORTO',   'FIN-0010'),
        ('FIN_CUSTO',           'FIN-0011'),
        ('FIN_NOTAS_FISCAIS',   'FIN-0012'),
        ('FIN_RECEITAS_RECEBIDAS', 'FIN-0014'),
        ('FIN_APLICACOES',      'FIN-0015'),
        ('FIN_FECHAMENTO',      'FIN-0016'),
        -- Bancos
        ('BANCO_CONTA',         'BCO-0001'),
        ('BANCO_BANCO',         'BCO-0003'),
        ('BANCO_TRANSFERENCIA', 'BCO-0004'),
        ('BANCO_EXTRATO',       'BCO-0005'),
        ('BANCO_CAIXA',         'BCO-0006'),
        ('BANCO_CONCILIACAO',   'BCO-0007'),
        -- Cobrança
        ('COBR_BOLETO',         'COB-0001'),
        ('COBR_CONVENIO',       'COB-0002'),
        -- Sistema
        ('SIS_LICENCA',         'SIS-0001'),
        ('SIS_PARAMETRO',       'SIS-0002'),
        ('SIS_PARAMETRO_USO',   'SIS-0003'),
        ('SIS_MODULO',          'SIS-0004'),
        ('SIS_ROTINA',          'SIS-0005'),
        ('SIS_INSTALACAO',      'SIS-0006'),
        ('SIS_AJUDA_GERAL',     'SIS-0007'),
        ('SIS_USUARIO',         'SIS-0008'),
        ('SIS_PERFIL',          'SIS-0010'),
        ('SIS_GRUPO_EMAIL',     'SIS-0012'),
        ('SIS_EMAIL_FILA',      'SIS-0013'),
        ('SIS_COMUNICADO',      'SIS-0014'),
        ('SIS_LOG_ERRO',        'SIS-0015'),
        ('SIS_AUDITORIA',       'SIS-0016'),
        ('SIS_LOTE',            'SIS-0017'),
        ('SIS_LIXEIRA',         'SIS-0018'),
        ('SIS_VERSOES',         'SIS-0019'),
        ('SIS_BACKUP',          'SIS-0020'),
        ('MIG_CASOS',           'SIS-0021')
     ) v (CODIGO, CODIGO_CURTO);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), i.CODIGO + ' (' + i.CODIGO_CURTO + ' no banco, ' + t.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Tela t
INNER JOIN SIS.Item i ON i.CODIGO = t.CODIGO
WHERE i.CODIGO_CURTO <> '' AND i.CODIGO_CURTO <> t.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Tela;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

UPDATE i
   SET i.CODIGO_CURTO      = t.CODIGO_CURTO,
       i.DT_ALTERACAO      = SYSDATETIME(),
       i.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item i
INNER JOIN #Tela t ON t.CODIGO = i.CODIGO
WHERE i.CODIGO_CURTO = ''
  AND i.TIPO = 'TELA';

DROP TABLE IF EXISTS #Tela;
GO

/* 3. Fichas (abertas pela lista; não estão no menu). */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Ficha;
SELECT v.MODULO, v.CODIGO_CURTO, v.NOME, v.CAMINHO, v.ITENS_LISTA
INTO #Ficha
FROM (VALUES
        (CAST('CAD' AS VARCHAR(10)), CAST('CAD-0002' AS VARCHAR(10)), CAST(N'Ficha da empresa' AS NVARCHAR(80)), CAST('cad/empresa.html' AS VARCHAR(200)), CAST('CAD_EMPRESA' AS VARCHAR(400))),
        ('CAD',   'CAD-0004', N'Ficha do parceiro',          'cad/pessoa.html',       'CAD_PESSOA'),
        ('CAD',   'CAD-0007', N'Ficha do centro de custo',   'cad/centro-custo.html', 'CAD_CENTRO_CUSTO'),
        ('FIN',   'FIN-0004', N'Ficha do lançamento',        'fin/lancamento.html',   'FIN_PAGAR,FIN_RECEBER'),
        ('FIN',   'FIN-0013', N'Valor atualizado das parcelas', 'fin/valor-atualizado.html', 'FIN_RECEBER'),
        ('FIN',   'FIN-0006', N'Ficha da ocorrência mensal', 'fin/ocorrencia.html',   'FIN_OCORRENCIA'),
        ('BANCO', 'BCO-0002', N'Ficha da conta bancária',    'banco/conta.html',      'BANCO_CONTA'),
        ('SIS',   'SIS-0009', N'Ficha do usuário',           'sis/usuario.html',      'SIS_USUARIO'),
        ('SIS',   'SIS-0011', N'Ficha do perfil',            'sis/perfil.html',       'SIS_PERFIL'),
        ('SIS',   'SIS-0022', N'Minhas preferências',        'sis/preferencias.html', '')
     ) v (MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), f.CAMINHO + ' (' + f.CODIGO_CURTO + ' no banco, ' + x.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Ficha x
INNER JOIN SIS.Item_Ficha f ON f.CAMINHO = x.CAMINHO
WHERE f.CODIGO_CURTO <> x.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Ficha;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

INSERT INTO SIS.Item_Ficha (ID_MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA, USUARIO_CRIACAO)
SELECT m.ID_MODULO, x.CODIGO_CURTO, x.NOME, x.CAMINHO, x.ITENS_LISTA, N'carga P34'
FROM #Ficha x
INNER JOIN SIS.Modulo m ON m.CODIGO = x.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CAMINHO = x.CAMINHO);

UPDATE f
   SET f.NOME              = x.NOME,
       f.ITENS_LISTA       = x.ITENS_LISTA,
       f.ATIVO             = 1,
       f.DT_ALTERACAO      = SYSDATETIME(),
       f.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item_Ficha f
INNER JOIN #Ficha x ON x.CAMINHO = f.CAMINHO
WHERE f.NOME <> x.NOME OR f.ITENS_LISTA <> x.ITENS_LISTA OR f.ATIVO = 0;

DROP TABLE IF EXISTS #Ficha;
GO

/* 4. Conferência: toda tela com código, prefixo certo, nenhum código repetido. */
DECLARE @Falta NVARCHAR(2000) = N'';

SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), i.CODIGO), N', '), N'')
FROM SIS.Item i
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CODIGO_CURTO = '';
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: tela sem código curto (incluir na carga): ' + @Falta;
    THROW 50001, @Falta, 1;
END;

WITH Codigos AS
(
    SELECT i.ID_MODULO, i.CODIGO_CURTO, CAST(i.CODIGO AS VARCHAR(200)) AS ORIGEM FROM SIS.Item i WHERE i.CODIGO_CURTO <> ''
    UNION ALL
    SELECT f.ID_MODULO, f.CODIGO_CURTO, f.CAMINHO FROM SIS.Item_Ficha f
)
SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), c.ORIGEM + ' = ' + c.CODIGO_CURTO), N', '), N'')
FROM Codigos c
INNER JOIN SIS.Modulo m ON m.ID_MODULO = c.ID_MODULO
WHERE m.PREFIXO_TELA = ''
   OR c.CODIGO_CURTO NOT LIKE m.PREFIXO_TELA + '-[0-9][0-9][0-9][0-9]'
   OR (SELECT COUNT(*) FROM Codigos d WHERE d.CODIGO_CURTO = c.CODIGO_CURTO) > 1;
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: código curto repetido ou fora do prefixo do módulo: ' + @Falta;
    THROW 50001, @Falta, 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Saida_Acoes.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga das ações de saída das telas (P42, conversa P39)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Menu "Saídas" em toda tela de consulta e relatório: toda tela
                que tem EXPORTAR passa a ter também IMPRIMIR e ENVIAR (e-mail
                com o arquivo anexado). Ações separadas para a empresa poder
                tirar uma sem tirar as outras (tela Perfis e Usuários).
                Quem já tinha EXPORTAR numa tela (perfil ou permissão própria
                do usuário) recebe IMPRIMIR e ENVIAR nessa tela, mas SÓ quando
                a ação acaba de nascer nela: rodar de novo (todo MASTER) não
                devolve uma permissão que o administrador tirou depois.
                Tela nova com EXPORTAR ganha as duas na próxima atualização.
                No MASTER, vai depois de todas as cargas de telas
                (montar_master, ESPECIAL 9.7).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Novas TABLE (ID_ITEM_ACAO INT NOT NULL PRIMARY KEY, ID_ITEM INT NOT NULL);

BEGIN TRANSACTION;

    INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
    OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM INTO @Novas (ID_ITEM_ACAO, ID_ITEM)
    SELECT ia.ID_ITEM, n.ID_ACAO
    FROM SIS.Item_Acao ia
    INNER JOIN SIS.Acao e ON e.ID_ACAO = ia.ID_ACAO AND e.CODIGO = 'EXPORTAR'
    CROSS JOIN SIS.Acao n
    WHERE n.CODIGO IN ('IMPRIMIR', 'ENVIAR')
      AND ia.ATIVO = 1
      AND NOT EXISTS (SELECT 1 FROM SIS.Item_Acao x WHERE x.ID_ITEM = ia.ID_ITEM AND x.ID_ACAO = n.ID_ACAO);

    -- perfis que têm EXPORTAR na tela recebem as ações novas dela
    INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
    SELECT pp.ID_PERFIL, nv.ID_ITEM_ACAO
    FROM @Novas nv
    INNER JOIN SIS.Item_Acao ie ON ie.ID_ITEM = nv.ID_ITEM
    INNER JOIN SIS.Acao e ON e.ID_ACAO = ie.ID_ACAO AND e.CODIGO = 'EXPORTAR'
    INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ie.ID_ITEM_ACAO
    WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = nv.ID_ITEM_ACAO);

    -- usuário com EXPORTAR concedido (C) ou retirado (R) na tela fica igual nas ações novas
    INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
    SELECT up.ID_USUARIO, nv.ID_ITEM_ACAO, up.TIPO
    FROM @Novas nv
    INNER JOIN SIS.Item_Acao ie ON ie.ID_ITEM = nv.ID_ITEM
    INNER JOIN SIS.Acao e ON e.ID_ACAO = ie.ID_ACAO AND e.CODIGO = 'EXPORTAR'
    INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ie.ID_ITEM_ACAO
    WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = nv.ID_ITEM_ACAO);

COMMIT TRANSACTION;

DECLARE @Qtd INT = (SELECT COUNT(*) FROM @Novas);
PRINT N'Ações de saída (IMPRIMIR/ENVIAR) criadas agora: ' + CONVERT(NVARCHAR(10), @Qtd) + N'.';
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
    v1.4 (22/12/2026) - B2b: COB-0001 (Boletos).
    v1.5 (22/12/2026) - B2c: COB-0001 com COBR_BOLETO_PDF_MAX.
    v1.6 (23/12/2026) - B3c: COB-0001 com COBR_REMESSA_HORA_LIMITE.
    v1.7 (23/12/2026) - B4d2a: BCO-0007 com BANCO_CONCILIA_SOMA_MAX.
    v1.8 (23/12/2026) - R27c: FIN-0004 e FIN-0007 com FIN_REAJUSTE_CONTAS_VENDA.
    v1.9 (23/12/2026) - B5b: COB-0002 (Convênios de cobrança).
    v1.10 (23/12/2026) - B5c1: COB-0001 com os parâmetros do menu Saídas.
    v1.11 (23/12/2026) - B5e: COB-0001 com os parâmetros do retorno.
    v1.12 (23/12/2026) - B6a: COB-0001 com os textos do e-mail e a instrução; COB-0002 com a instrução.
    v1.13 (23/12/2026) - B7a: COB-0001 e COB-0002 com os parâmetros da API do Sicredi.
    v1.14 (24/12/2026) - B7e: COB-0001 com COBR_API_PAGOS_*.
    v1.15 (24/12/2026) - P52a: SIS-0005 (Rotinas automáticas).
    v1.16 (24/12/2026) - B7g: COB-0001 sem COBR_API_QRCODE_DIAS; SIS-0005 com
                         ROTINA_HISTORICO_DIAS e LOG_PASSO_DIAS_RETENCAO.
    v1.17 (24/12/2026) - P53: SIS-0012 (Grupos de e-mail).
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
        ('CAD-0008', 'FIN_PEND_SEM_NF_DIAS LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Plano de contas
        ('CAD-0009', 'CALENDARIO_ANO_INICIAL CALENDARIO_ANOS_FRENTE CALENDARIO_AVISO_ANOS CALENDARIO_AVISO_GRUPO '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Feriados
        ('CAD-0010', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Índices
        -- Cobrança
        ('COB-0001', 'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_LIGADA COBR_API_MINUTOS_PRESO COBR_API_PAGOS_DIAS COBR_API_PAGOS_FIM COBR_API_PAGOS_INICIO COBR_API_PAGOS_MINUTOS COBR_API_TENTATIVAS_MAX BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_INSTRUCAO COBR_BOLETO_PDF_MAX COBR_EMAIL_ASSUNTO COBR_EMAIL_TEXTO '
            + 'COBR_EMAIL_VENCIDO_ASSUNTO COBR_EMAIL_VENCIDO_TEXTO COBR_REMESSA_HORA_LIMITE FIN_BAIXA_MULTA_PERC FIN_LISTA_POR_PAGINA '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Boletos
        ('COB-0002', 'COBR_API_LIGADA COBR_BOLETO_INSTRUCAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC'),   -- Convênios de cobrança
        -- Financeiro
        ('FIN-0001', 'AGENDA_ATUALIZAR_MIN AGENDA_PERIODO_MAX_DIAS FIN_DOCS_AVISO_GRUPO FIN_DOCS_VALIDADE_DIAS FIN_PEND_SEM_NF_DIAS FIN_LISTA_POR_PAGINA INICIO_ANOS_PADRAO '
            + 'INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Agenda (tela inicial)
        ('FIN-0002', 'SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DIAS_FUTURO '
            + 'FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a pagar
        ('FIN-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CONTAS_VENDA FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_CONTAS_VENDA FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
        ('FIN-0008', 'FIN_LIVRO_AUTO_DESDE FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CAIXA_CONTABIL FIN_LIVRO_CONFERIR_MESES '
            + 'FIN_LIVRO_CONTRAPARTIDA FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO FIN_LIVRO_CONTRAPARTIDA_TEXTO '
            + 'FIN_LIVRO_ENTREGA_DIA_LIMITE FIN_LIVRO_ENTREGA_GRUPO FIN_LIVRO_INCLUI_SO_CONTABIL FIN_LIVRO_MAX_DIAS '
            + 'FIN_LIVRO_MIGRADO_ATE FIN_LIVRO_MODO FIN_LIVRO_PLANILHA_ARQUIVO FIN_LIVRO_PLANILHA_COLUNAS '
            + 'FIN_LIVRO_SO_CENTRO_CONTABIL FIN_LIVRO_SUPRIMENTO FIN_LIVRO_SUPRIMENTO_FORMAS FIN_LIVRO_SUPRIMENTO_TEXTO'),   -- Livro caixa contábil
        ('FIN-0009', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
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
        ('FIN-0016', 'ANEXO_PASTA_RAIZ FIN_CAIXA_FECHAMENTO_TIPOS FIN_LIVRO_PLANILHA_COLUNAS FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Fechamento contábil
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
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_CONCILIA_SOMA_MAX BANCO_EXTRATO_MAX_DIAS '
            + 'BANCO_LIQUIDACAO_TEXTOS BANCO_OFX_PREFERE_CORRENTE BANCO_OFX_TAMANHO_MAX_KB BANCO_REGRA_LANCAR_AUTOMATICO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conciliação
        -- Sistema
        ('SIS-0004', 'MODULOS_AVISO_TELAS_NOVAS MODULOS_MOTIVO_OBRIGATORIO'),   -- Módulos e telas
        ('SIS-0005', 'CALENDARIO_AVISO_GRUPO EMAIL_ADMIN_ALERTA FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO LOG_PASSO_DIAS_RETENCAO ROTINA_HISTORICO_DIAS SAUDE_DIARIA_GRUPO'),   -- Rotinas automáticas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0012', 'BANCO_SALDO_INICIAL_AVISO_GRUPO CALENDARIO_AVISO_GRUPO COBR_API_AVISO_GRUPO FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_LIVRO_ENTREGA_GRUPO FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO SAUDE_DIARIA_GRUPO VERSAO_AVISO_GRUPO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Grupos de e-mail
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
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Fechamento_Conferencia.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Fechamento_Conferencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : O que ainda falta no mês de uma empresa antes do fechamento
                contábil (P31). Uma linha por caso:
                  ITEM   EXTRATO_PENDENTE  linha do extrato do banco sem tratar;
                         SEM_EXTRATO       conta com movimento e sem extrato
                                           importado no mês;
                         SEM_CONCILIAR     movimento sem par no extrato (só em
                                           conta com extrato do mês);
                         CAIXA_ABERTO      caixa com movimento depois do último
                                           fechamento do mês;
                         SEM_NOTA          despesa paga que vai para a
                                           contabilidade sem número de documento
                                           e sem nota anexada (mesma regra da
                                           pendência "Falta a nota fiscal");
                         LIVRO_SEM_ENTREGA livro caixa do mês sem entrega
                                           registrada, ou mudado depois dela;
                         SEM_ARQUIVO       pagamento com número de documento e
                                           nenhum arquivo anexado (só informa: o
                                           papel pode ir impresso).
                  NIVEL  PENDENCIA ou INFO. LINK = tela onde se resolve.
                Só conta o que é da empresa e depois do saldo inicial da conta.
                Extrato: só conta de banco (caixa e permuta não têm extrato).
                O caixa do livro (FIN_LIVRO_CAIXA_CONTABIL) não tem dinheiro para
                contar, por isso não entra em CAIXA_ABERTO.
                @Mes: qualquer dia do mês.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Fechamento_Conferencia] (@IdEmpresa INT, @Mes DATE)
RETURNS TABLE
AS
RETURN
    WITH Ref AS
    (
        SELECT DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1) AS DE, EOMONTH(@Mes) AS ATE,
               CONVERT(CHAR(10), DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1), 23) AS DE_T, CONVERT(CHAR(10), EOMONTH(@Mes), 23) AS ATE_T,
               (SELECT N',' + REPLACE(UPPER(p.VALOR), N' ', N'') + N',' FROM SIS.Parametro p WITH (NOLOCK) WHERE p.CHAVE = 'FIN_CAIXA_FECHAMENTO_TIPOS') AS TIPOS_CAIXA,
               ISNULL((SELECT LTRIM(RTRIM(p.VALOR)) FROM SIS.Parametro p WITH (NOLOCK) WHERE p.CHAVE = 'FIN_LIVRO_CAIXA_CONTABIL'), N'') AS CAIXA_LIVRO
    ),
    Conta AS
    (
        SELECT c.ID_CONTA, c.DESCRICAO, c.TIPO, c.CONCILIA, ISNULL(c.DT_SALDO_INICIAL, '19000101') AS DT_INI,
               CASE WHEN EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (NOLOCK) CROSS JOIN Ref WHERE e.ID_CONTA = c.ID_CONTA AND e.DT_LANCAMENTO BETWEEN Ref.DE AND Ref.ATE) THEN 1 ELSE 0 END AS TEM_EXTRATO
        FROM BANCO.Conta c WITH (NOLOCK)
        WHERE c.ID_EMPRESA = @IdEmpresa AND c.DT_EXCLUSAO IS NULL
    ),
    Pago AS   -- despesas pagas no mês que vão para a contabilidade, uma vez por lançamento
    (
        SELECT l.ID_LANCAMENTO, l.DOCUMENTO, l.ID_PESSOA, l.ID_PLANO_CONTA, MIN(b.DT_PAGAMENTO) AS DT_PAGAMENTO, SUM(b.VALOR_LIQUIDO) AS VALOR
        FROM FIN.Baixa b WITH (NOLOCK)
        CROSS JOIN Ref
        INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        WHERE b.DT_PAGAMENTO BETWEEN Ref.DE AND Ref.ATE
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
          AND l.ID_EMPRESA = @IdEmpresa AND l.TIPO = 'P' AND l.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL') AND ISNULL(cc.CONTABIL, 1) = 1
        GROUP BY l.ID_LANCAMENTO, l.DOCUMENTO, l.ID_PESSOA, l.ID_PLANO_CONTA
    )
    SELECT CAST('EXTRATO_PENDENTE' AS VARCHAR(20)) AS ITEM, CAST('PENDENCIA' AS VARCHAR(10)) AS NIVEL, e.ID_EXTRATO_LINHA AS ID_REGISTRO, e.DT_LANCAMENTO AS DATA,
           CAST(c.DESCRICAO + N': ' + e.HISTORICO AS NVARCHAR(400)) AS DESCRICAO, CAST(e.VALOR AS DECIMAL(18,2)) AS VALOR,
           CAST('banco/conciliacao.html?conta=' + CONVERT(VARCHAR(12), c.ID_CONTA) + '&de=' + Ref.DE_T + '&ate=' + Ref.ATE_T AS VARCHAR(200)) AS LINK
    FROM BANCO.Extrato_Linha e WITH (NOLOCK)
    CROSS JOIN Ref
    INNER JOIN Conta c ON c.ID_CONTA = e.ID_CONTA
    WHERE e.SITUACAO = 'PENDENTE' AND e.DT_LANCAMENTO BETWEEN Ref.DE AND Ref.ATE AND e.DT_LANCAMENTO >= c.DT_INI

    UNION ALL
    SELECT 'SEM_EXTRATO', 'PENDENCIA', c.ID_CONTA, x.ULTIMO, CAST(c.DESCRICAO + N': ' + CONVERT(NVARCHAR(10), x.QTD) + N' movimento(s) no mês e nenhum extrato do banco importado.' AS NVARCHAR(400)),
           NULL, CAST('banco/conciliacao.html?conta=' + CONVERT(VARCHAR(12), c.ID_CONTA) + '&de=' + Ref.DE_T + '&ate=' + Ref.ATE_T AS VARCHAR(200))
    FROM Conta c
    CROSS JOIN Ref
    CROSS APPLY (SELECT COUNT(*) AS QTD, MAX(m.DT_MOVIMENTO) AS ULTIMO FROM BANCO.Movimento m WITH (NOLOCK)
                 WHERE m.ID_CONTA = c.ID_CONTA AND m.SITUACAO = 'ATIVO' AND m.DT_MOVIMENTO BETWEEN Ref.DE AND Ref.ATE AND m.DT_MOVIMENTO >= c.DT_INI) x
    WHERE c.CONCILIA = 1 AND c.TIPO NOT IN ('CAIXA', 'PERMUTA') AND c.TEM_EXTRATO = 0 AND x.QTD > 0

    UNION ALL
    SELECT 'SEM_CONCILIAR', 'PENDENCIA', m.ID_MOVIMENTO, m.DT_MOVIMENTO, CAST(c.DESCRICAO + N': ' + m.HISTORICO AS NVARCHAR(400)), m.VALOR,
           CAST('banco/conciliacao.html?conta=' + CONVERT(VARCHAR(12), c.ID_CONTA) + '&de=' + Ref.DE_T + '&ate=' + Ref.ATE_T AS VARCHAR(200))
    FROM BANCO.Movimento m WITH (NOLOCK)
    CROSS JOIN Ref
    INNER JOIN Conta c ON c.ID_CONTA = m.ID_CONTA
    WHERE c.CONCILIA = 1 AND c.TIPO NOT IN ('CAIXA', 'PERMUTA') AND c.TEM_EXTRATO = 1 AND m.SITUACAO = 'ATIVO' AND m.CONCILIADO = 0
      AND m.DT_MOVIMENTO BETWEEN Ref.DE AND Ref.ATE AND m.DT_MOVIMENTO >= c.DT_INI

    UNION ALL
    SELECT 'CAIXA_ABERTO', 'PENDENCIA', c.ID_CONTA, x.ULTIMO,
           CAST(c.DESCRICAO + N': movimento em ' + CONVERT(NVARCHAR(10), x.ULTIMO, 103) + CASE WHEN f.FECHADO IS NULL THEN N' e nenhum fechamento de caixa.' ELSE N', e o último fechamento é de ' + CONVERT(NVARCHAR(10), f.FECHADO, 103) + N'.' END AS NVARCHAR(400)),
           NULL, CAST('banco/caixa.html?conta=' + CONVERT(VARCHAR(12), c.ID_CONTA) AS VARCHAR(200))
    FROM Conta c
    CROSS JOIN Ref
    CROSS APPLY (SELECT MAX(m.DT_MOVIMENTO) AS ULTIMO FROM BANCO.Movimento m WITH (NOLOCK)
                 WHERE m.ID_CONTA = c.ID_CONTA AND m.SITUACAO = 'ATIVO' AND m.DT_MOVIMENTO BETWEEN Ref.DE AND Ref.ATE AND m.DT_MOVIMENTO >= c.DT_INI) x
    OUTER APPLY (SELECT MAX(k.DT_FECHAMENTO) AS FECHADO FROM BANCO.Caixa_Fechamento k WITH (NOLOCK) WHERE k.ID_CONTA = c.ID_CONTA AND k.SITUACAO = 'FECHADO') f
    WHERE CHARINDEX(N',' + c.TIPO + N',', Ref.TIPOS_CAIXA) > 0 AND c.DESCRICAO <> Ref.CAIXA_LIVRO AND x.ULTIMO IS NOT NULL AND ISNULL(f.FECHADO, '19000101') < x.ULTIMO

    UNION ALL
    SELECT CASE WHEN LTRIM(RTRIM(g.DOCUMENTO)) = N'' THEN 'SEM_NOTA' ELSE 'SEM_ARQUIVO' END,
           CASE WHEN LTRIM(RTRIM(g.DOCUMENTO)) = N'' THEN 'PENDENCIA' ELSE 'INFO' END, g.ID_LANCAMENTO, g.DT_PAGAMENTO,
           CAST(ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'(sem parceiro)') + CASE WHEN g.DOCUMENTO <> N'' THEN N', documento ' + g.DOCUMENTO ELSE N'' END AS NVARCHAR(400)), g.VALOR,
           CAST('fin/lancamento.html?tipo=P&id=' + CONVERT(VARCHAR(20), g.ID_LANCAMENTO) + '#anexos' AS VARCHAR(200))
    FROM Pago g
    LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = g.ID_PESSOA
    WHERE NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta pc WITH (NOLOCK) WHERE pc.ID_PLANO_CONTA = g.ID_PLANO_CONTA AND pc.DISPENSA_NF = 1)
      AND NOT EXISTS (SELECT 1 FROM SIS.Anexo a WITH (NOLOCK) INNER JOIN SIS.Anexo_Tipo t WITH (NOLOCK) ON t.ID_ANEXO_TIPO = a.ID_ANEXO_TIPO
                      WHERE a.TABELA_REFERENCIA = N'FIN.Lancamento' AND a.ID_REFERENCIA = g.ID_LANCAMENTO AND a.SITUACAO = 'ATIVO'
                        AND (LTRIM(RTRIM(g.DOCUMENTO)) <> N'' OR t.CODIGO = 'NOTA_FISCAL'))

    UNION ALL
    SELECT 'LIVRO_SEM_ENTREGA', 'PENDENCIA', ISNULL(en.ID_LIVRO_ENTREGA, 0), Ref.ATE,
           CASE WHEN en.ID_LIVRO_ENTREGA IS NULL THEN N'O livro caixa do mês ainda não foi registrado como entregue à contabilidade.'
                ELSE N'O livro caixa mudou depois da entrega de ' + CONVERT(NVARCHAR(10), en.DT_HORA_ENTREGA, 103) + N': entregue de novo.' END,
           NULL, CAST('fin/livro-caixa.html#entregas' AS VARCHAR(200))
    FROM Ref
    OUTER APPLY (SELECT TOP (1) v.ID_LIVRO_ENTREGA, v.DT_HORA_ENTREGA, v.ASSINATURA, v.ID_EMPRESA, v.DT_DE, v.DT_ATE, v.MODO, v.CAIXA_CONTABIL, v.SO_CENTRO_CONTABIL, v.INCLUI_SO_CONTABIL
                 FROM FIN.Livro_Entrega v WITH (NOLOCK)
                 WHERE v.SITUACAO = 'ENTREGUE' AND (v.ID_EMPRESA = @IdEmpresa OR v.ID_EMPRESA IS NULL) AND v.DT_DE <= Ref.DE AND v.DT_ATE >= Ref.ATE
                 ORDER BY v.DT_HORA_ENTREGA DESC, v.ID_LIVRO_ENTREGA DESC) en
    OUTER APPLY (SELECT s.ASSINATURA FROM FIN.fn_FIN_Livro_Assinatura(en.ID_EMPRESA, en.DT_DE, en.DT_ATE, en.MODO, en.CAIXA_CONTABIL, en.SO_CENTRO_CONTABIL, en.INCLUI_SO_CONTABIL) s
                 WHERE en.ID_LIVRO_ENTREGA IS NOT NULL) s
    WHERE en.ID_LIVRO_ENTREGA IS NULL OR s.ASSINATURA <> en.ASSINATURA;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Fechamento_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Fechamento_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Fechamento contábil do mês (P31, tela FIN_FECHAMENTO, FIN-0016):
                uma linha por empresa que vai para a contabilidade
                (CAD.Empresa.LIVRO_CONTABIL = 1), com a situação do mês, o que
                falta (CONFERENCIA, JSON: item, nivel, qtd, valor), a última
                entrega do livro caixa e quantos documentos há para o pacote.
                @Mes: qualquer dia do mês (padrão: mês passado).
                Permissão: VER em FIN_FECHAMENTO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Fechamento_Listar]
    @IdUsuario  INT,
    @Mes        DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Fechamento_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje       DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @De         DATE, @Ate DATE;
    DECLARE @PodeFechar BIT, @PodeReabrir BIT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o fechamento contábil.', 1;
        SET @Mes = ISNULL(@Mes, EOMONTH(@Hoje, -1));
        SET @De  = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1);
        SET @Ate = EOMONTH(@Mes);
        SET @PodeFechar  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'INCLUIR');
        SET @PodeReabrir = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'REABRIR');

        SET @EtapaAtual = 'Conferência';
        CREATE TABLE #F (ID_EMPRESA INT NOT NULL, ITEM VARCHAR(20) NOT NULL, NIVEL VARCHAR(10) NOT NULL, QTD INT NOT NULL, VALOR DECIMAL(18,2) NULL);
        DECLARE @Id INT = 0;
        WHILE 1 = 1
        BEGIN
            SELECT @Id = MIN(e.ID_EMPRESA) FROM CAD.Empresa e WHERE e.ID_EMPRESA > @Id AND e.LIVRO_CONTABIL = 1 AND e.ATIVO = 1 AND e.DT_EXCLUSAO IS NULL;
            IF @Id IS NULL BREAK;
            INSERT INTO #F (ID_EMPRESA, ITEM, NIVEL, QTD, VALOR)
            SELECT @Id, c.ITEM, c.NIVEL, COUNT(*), SUM(ABS(c.VALOR))
            FROM FIN.fn_FIN_Fechamento_Conferencia(@Id, @De) c
            GROUP BY c.ITEM, c.NIVEL
            OPTION (RECOMPILE);
        END;

        SET @EtapaAtual = 'Consulta';
        SELECT e.ID_EMPRESA, CAST(ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS NVARCHAR(150)) AS EMPRESA, @De AS MES,
               CAST(ISNULL(m.FECHADO, 0) AS BIT) AS FECHADO, m.DT_FECHAMENTO, ISNULL(m.USUARIO_FECHAMENTO, N'') AS USUARIO_FECHAMENTO, ISNULL(m.OBSERVACAO, N'') AS OBSERVACAO,
               m.DT_REABERTURA, ISNULL(m.USUARIO_REABERTURA, N'') AS USUARIO_REABERTURA, ISNULL(m.MOTIVO_REABERTURA, N'') AS MOTIVO_REABERTURA,
               CAST(CASE WHEN @Ate < @Hoje THEN 1 ELSE 0 END AS BIT) AS MES_TERMINADO,
               CAST(ISNULL((SELECT SUM(f.QTD) FROM #F f WHERE f.ID_EMPRESA = e.ID_EMPRESA AND f.NIVEL = 'PENDENCIA'), 0) AS INT) AS QTD_PENDENCIAS,
               CAST(ISNULL((SELECT f.ITEM AS item, f.NIVEL AS nivel, f.QTD AS qtd, f.VALOR AS valor FROM #F f WHERE f.ID_EMPRESA = e.ID_EMPRESA ORDER BY f.ITEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]') AS NVARCHAR(MAX)) AS CONFERENCIA,
               en.DT_HORA_ENTREGA, ISNULL(en.DESTINATARIO, N'') AS DESTINATARIO, ISNULL(en.FORMA, '') AS FORMA_ENTREGA,
               CAST(ISNULL((SELECT COUNT(DISTINCT a.ID_ANEXO)
                            FROM FIN.Baixa b WITH (NOLOCK)
                            INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
                            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                            INNER JOIN SIS.Anexo a      WITH (NOLOCK) ON a.TABELA_REFERENCIA = N'FIN.Lancamento' AND a.ID_REFERENCIA = l.ID_LANCAMENTO AND a.SITUACAO = 'ATIVO'
                            WHERE b.DT_PAGAMENTO BETWEEN @De AND @Ate AND l.ID_EMPRESA = e.ID_EMPRESA AND l.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL')), 0) AS INT) AS QTD_ARQUIVOS,
               @PodeFechar AS PODE_FECHAR, @PodeReabrir AS PODE_REABRIR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'EXPORTAR') AS PODE_BAIXAR
        FROM CAD.Empresa e WITH (NOLOCK)
        LEFT JOIN FIN.Mes_Fechado m WITH (NOLOCK) ON m.ID_EMPRESA = e.ID_EMPRESA AND m.MES = @De
        OUTER APPLY (SELECT TOP (1) v.DT_HORA_ENTREGA, v.DESTINATARIO, v.FORMA FROM FIN.Livro_Entrega v WITH (NOLOCK)
                     WHERE v.SITUACAO = 'ENTREGUE' AND (v.ID_EMPRESA = e.ID_EMPRESA OR v.ID_EMPRESA IS NULL) AND v.DT_DE <= @De AND v.DT_ATE >= @Ate
                     ORDER BY v.DT_HORA_ENTREGA DESC, v.ID_LIVRO_ENTREGA DESC) en
        WHERE e.LIVRO_CONTABIL = 1 AND e.ATIVO = 1 AND e.DT_EXCLUSAO IS NULL
        ORDER BY EMPRESA;
        DROP TABLE IF EXISTS #F;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1 DROP TABLE IF EXISTS #F;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível conferir o mês. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Fechamento_Conferencia_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Fechamento_Conferencia_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Os casos de um item da conferência do mês (P31): o que está na
                fn_FIN_Fechamento_Conferencia, para abrir e resolver um a um.
                @Item vazio = todos. Até 1.000 linhas, com o total em QTD_TOTAL.
                Permissão: VER em FIN_FECHAMENTO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Fechamento_Conferencia_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT,
    @Mes        DATE,
    @Item       VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Fechamento_Conferencia_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @De DATE = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1), @Ate DATE = EOMONTH(@Mes);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o fechamento contábil.', 1;
        IF @Mes IS NULL OR NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa AND e.LIVRO_CONTABIL = 1)
            THROW 50001, N'Escolha o mês e uma empresa que vai para a contabilidade.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT TOP (1000) c.ITEM, c.NIVEL, c.ID_REGISTRO, c.DATA, c.DESCRICAO, c.VALOR, c.LINK, COUNT(*) OVER () AS QTD_TOTAL
        FROM FIN.fn_FIN_Fechamento_Conferencia(@IdEmpresa, @De) c
        WHERE NULLIF(@Item, '') IS NULL OR c.ITEM = @Item
        ORDER BY c.ITEM, c.DATA, c.ID_REGISTRO
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível conferir o mês. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Fechamento_Documento_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Fechamento_Documento_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Documentos do mês para o pacote da contabilidade (P31): cada
                pagamento e recebimento integrado (COMPLETA ou SO_CONTABIL) do
                mês, com os arquivos anexados ao lançamento (uma linha por
                arquivo; sem arquivo = uma linha com ID_ANEXO vazio, para a
                relação do que falta). CAMINHO_COMPLETO fica só na API.
                Permissão: EXPORTAR em FIN_FECHAMENTO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Fechamento_Documento_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT,
    @Mes        DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Fechamento_Documento_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @De DATE = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1), @Ate DATE = EOMONTH(@Mes);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'EXPORTAR') = 0
            THROW 50001, N'Você não tem permissão para baixar o pacote da contabilidade.', 1;
        IF @Mes IS NULL OR NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa AND e.LIVRO_CONTABIL = 1)
            THROW 50001, N'Escolha o mês e uma empresa que vai para a contabilidade.', 1;

        SET @EtapaAtual = 'Consulta';
        DECLARE @Raiz NVARCHAR(4000) = SIS.fn_SIS_Parametro('ANEXO_PASTA_RAIZ');
        IF RIGHT(@Raiz, 1) <> N'\' SET @Raiz = @Raiz + N'\';

        SELECT b.ID_BAIXA, b.DT_PAGAMENTO, CAST(l.TIPO AS CHAR(1)) AS TIPO, l.ID_LANCAMENTO, l.INTEGRACAO,
               CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)) AS PARCEIRO, CAST(l.DOCUMENTO AS NVARCHAR(60)) AS DOCUMENTO,
               CAST(CONVERT(NVARCHAR(5), p.NUMERO) + N'/' + CONVERT(NVARCHAR(5), p.QTD_PARCELAS) AS NVARCHAR(12)) AS PARCELA,
               CAST(ISNULL(CONVERT(NVARCHAR(12), pc.CODIGO) + N' ' + pc.DESCRICAO, N'') AS NVARCHAR(200)) AS PLANO,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(200)) AS CENTRO, CAST(ISNULL(k.DESCRICAO, N'') AS NVARCHAR(100)) AS CONTA,
               b.VALOR_LIQUIDO AS VALOR, CAST(ISNULL(np.DISPENSA_NF, 0) AS BIT) AS DISPENSA_NF,
               a.ID_ANEXO, CAST(ISNULL(t.NOME, N'') AS NVARCHAR(100)) AS TIPO_ANEXO, CAST(ISNULL(a.NOME_ORIGINAL, N'') AS NVARCHAR(260)) AS NOME_ORIGINAL,
               ISNULL(a.EXTENSAO, '') AS EXTENSAO, ISNULL(a.TAMANHO_BYTES, 0) AS TAMANHO_BYTES, a.HASH_SHA256,
               CAST(CASE WHEN a.ID_ANEXO IS NOT NULL THEN @Raiz + CASE WHEN a.PASTA_RELATIVA = '' THEN N'' ELSE CONVERT(NVARCHAR(50), a.PASTA_RELATIVA) + N'\' END + CONVERT(NVARCHAR(100), a.NOME_ARQUIVO) END AS NVARCHAR(4000)) AS CAMINHO_COMPLETO
        FROM FIN.Baixa b WITH (NOLOCK)
        INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN CAD.Pessoa pe    WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta pc WITH (NOLOCK) ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
        LEFT  JOIN CAD.Plano_Conta np WITH (NOLOCK) ON np.ID_PLANO_CONTA = l.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN BANCO.Conta k    WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN SIS.Anexo a      WITH (NOLOCK) ON a.TABELA_REFERENCIA = N'FIN.Lancamento' AND a.ID_REFERENCIA = l.ID_LANCAMENTO AND a.SITUACAO = 'ATIVO'
        LEFT  JOIN SIS.Anexo_Tipo t WITH (NOLOCK) ON t.ID_ANEXO_TIPO = a.ID_ANEXO_TIPO
        WHERE b.DT_PAGAMENTO BETWEEN @De AND @Ate
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
          AND l.ID_EMPRESA = @IdEmpresa AND l.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL') AND ISNULL(cc.CONTABIL, 1) = 1
        ORDER BY l.TIPO, b.DT_PAGAMENTO, PARCEIRO, b.ID_BAIXA, a.ID_ANEXO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar os documentos do mês. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Fechamento_Extrato_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Fechamento_Extrato_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Extrato do banco do mês, por conta da empresa, como importado do
                OFX (P31), com o que aconteceu com cada linha na conciliação.
                Permissão: EXPORTAR em FIN_FECHAMENTO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Fechamento_Extrato_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT,
    @Mes        DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Fechamento_Extrato_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @De DATE = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1), @Ate DATE = EOMONTH(@Mes);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', 'EXPORTAR') = 0
            THROW 50001, N'Você não tem permissão para baixar o pacote da contabilidade.', 1;
        IF @Mes IS NULL OR NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa AND e.LIVRO_CONTABIL = 1)
            THROW 50001, N'Escolha o mês e uma empresa que vai para a contabilidade.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT c.ID_CONTA, CAST(c.DESCRICAO AS NVARCHAR(100)) AS CONTA, CAST(ISNULL(b.NOME, N'') AS NVARCHAR(100)) AS BANCO, e.DT_LANCAMENTO, e.HISTORICO, e.DOCUMENTO, e.VALOR,
               CAST(e.SITUACAO AS VARCHAR(12)) AS SITUACAO, CAST(ISNULL(e.MOTIVO, N'') AS NVARCHAR(400)) AS MOTIVO
        FROM BANCO.Extrato_Linha e WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = e.ID_CONTA
        LEFT  JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO
        WHERE c.ID_EMPRESA = @IdEmpresa AND e.DT_LANCAMENTO BETWEEN @De AND @Ate
        ORDER BY c.DESCRICAO, c.ID_CONTA, e.DT_LANCAMENTO, e.ID_EXTRATO_LINHA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível ler o extrato do mês. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Fechamento_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Fechamento_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Fecha ou reabre o mês contábil de uma empresa (P31). Fechado
                (FIN.Mes_Fechado), as travas que já existem passam a valer:
                lançamento, baixa, estorno e transferência com data no mês são
                recusados nas contas contábeis.
                FECHAR   só mês terminado; com pendência na conferência, só com
                         @Confirmado = 1 e motivo (fica em OBSERVACAO, com o que
                         faltava). Mês anterior aberto só avisa.
                REABRIR  motivo obrigatório; mês seguinte fechado impede (reabrir
                         antes o mais novo, porque o saldo dele parte deste).
                @SomenteConferir = 1: prévia, sem gravar.
                Permissão em FIN_FECHAMENTO: INCLUIR (fechar) e REABRIR.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE (falta confirmar),
                QTD_PENDENCIAS, AVISO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Fechamento_Gravar]
    @IdUsuario        INT,
    @IdEmpresa        INT,
    @Mes              DATE,
    @Acao             VARCHAR(10),
    @Motivo           NVARCHAR(400) = NULL,
    @Confirmado       BIT           = 0,
    @SomenteConferir  BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Fechamento_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Aviso       NVARCHAR(400) = N'';
    DECLARE @Falta       NVARCHAR(400) = N'';
    DECLARE @Empresa     NVARCHAR(150);
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Id          INT;
    DECLARE @Fechado     BIT;
    DECLARE @Outro       DATE;
    DECLARE @Qtd         INT = 0;
    DECLARE @Pendente    BIT = 0;
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();
    DECLARE @Texto       NVARCHAR(7);

    BEGIN TRY
        SET @Acao   = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Mes    = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1);
        SET @Texto  = RIGHT(CONVERT(NVARCHAR(10), @Mes, 103), 7);
        SELECT @Empresa = ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa AND e.LIVRO_CONTABIL = 1;
        SELECT @Id = m.ID_MES_FECHADO, @Fechado = m.FECHADO FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes;

        IF @Acao NOT IN ('FECHAR', 'REABRIR')
            SET @Recusa = N'Ação inválida.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_FECHAMENTO', CASE @Acao WHEN 'FECHAR' THEN 'INCLUIR' ELSE 'REABRIR' END) = 0
            SET @Recusa = CASE @Acao WHEN 'FECHAR' THEN N'Você não tem permissão para fechar o mês.' ELSE N'Você não tem permissão para reabrir o mês.' END;
        ELSE IF @Mes IS NULL OR @Empresa IS NULL
            SET @Recusa = N'Escolha o mês e uma empresa que vai para a contabilidade.';
        ELSE IF @Acao = 'FECHAR' AND ISNULL(@Fechado, 0) = 1
            SET @Recusa = N'O mês ' + @Texto + N' de ' + @Empresa + N' já está fechado.';
        ELSE IF @Acao = 'FECHAR' AND EOMONTH(@Mes) >= CONVERT(DATE, @Agora)
            SET @Recusa = N'O mês ' + @Texto + N' ainda não terminou.';
        ELSE IF @Acao = 'REABRIR' AND ISNULL(@Fechado, 0) = 0
            SET @Recusa = N'O mês ' + @Texto + N' de ' + @Empresa + N' está aberto.';

        IF @Recusa = N'' AND @Acao = 'REABRIR'
        BEGIN
            SELECT @Outro = MAX(m.MES) FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.FECHADO = 1 AND m.MES > @Mes;
            IF @Outro IS NOT NULL
                SET @Recusa = N'Reabra antes o mês ' + RIGHT(CONVERT(NVARCHAR(10), @Outro, 103), 7) + N': o saldo dele parte deste.';
        END;

        IF @Recusa = N'' AND @Acao = 'FECHAR'
        BEGIN
            SET @EtapaAtual = 'Conferência';
            SELECT @Qtd = ISNULL(SUM(x.QTD), 0), @Falta = LEFT(ISNULL(STRING_AGG(x.TEXTO, N'; ') WITHIN GROUP (ORDER BY x.ITEM), N''), 400)
            FROM (SELECT c.ITEM, COUNT(*) AS QTD,
                         CONVERT(NVARCHAR(10), COUNT(*)) + N' ' + CASE c.ITEM WHEN 'EXTRATO_PENDENTE' THEN N'linha(s) do extrato sem tratar' WHEN 'SEM_EXTRATO' THEN N'conta(s) sem extrato' WHEN 'SEM_CONCILIAR' THEN N'movimento(s) sem conciliar'
                              WHEN 'CAIXA_ABERTO' THEN N'caixa(s) sem fechar' WHEN 'SEM_NOTA' THEN N'pagamento(s) sem nota' ELSE N'livro caixa sem entrega' END AS TEXTO
                  FROM FIN.fn_FIN_Fechamento_Conferencia(@IdEmpresa, @Mes) c WHERE c.NIVEL = 'PENDENCIA' GROUP BY c.ITEM) x
            OPTION (RECOMPILE);
            IF NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = DATEADD(MONTH, -1, @Mes) AND m.FECHADO = 1)
               AND EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES < @Mes AND m.FECHADO = 1)
                SET @Aviso = N'O mês anterior está aberto: quem mudar algo nele muda o saldo deste.';
            IF @Qtd > 0 AND (@Confirmado = 0 OR LEN(@Motivo) < 5) SET @Pendente = 1;
        END;
        IF @Recusa = N'' AND @Acao = 'REABRIR' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo da reabertura (pelo menos 5 letras).';

        IF @Recusa <> N'' OR @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @Recusa = N'' AND @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Pendente = 1 THEN N'Ainda falta: ' + @Falta + N'.' ELSE N'Pronto para ' + LOWER(@Acao) + N'.' END AS NVARCHAR(400)) AS MENSAGEM,
                   @Id AS ID, @Pendente AS PENDENTE, @Qtd AS QTD_PENDENCIAS, @Aviso AS AVISO;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        BEGIN TRANSACTION;

        IF @Acao = 'FECHAR'
        BEGIN
            IF @Qtd > 0 SET @Motivo = LEFT(@Motivo + N' (faltava: ' + @Falta + N')', 400);
            UPDATE m
               SET m.FECHADO = 1, m.OBSERVACAO = @Motivo, m.DT_FECHAMENTO = @Agora, m.USUARIO_FECHAMENTO = @Usuario, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Mes_Fechado m WITH (UPDLOCK, HOLDLOCK)
            WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes AND m.FECHADO = 0;
            IF @@ROWCOUNT = 0
                INSERT INTO FIN.Mes_Fechado (ID_EMPRESA, MES, FECHADO, OBSERVACAO, DT_FECHAMENTO, USUARIO_FECHAMENTO, USUARIO_CRIACAO)
                SELECT @IdEmpresa, @Mes, 1, @Motivo, @Agora, @Usuario, @Usuario
                WHERE NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes);
        END
        ELSE
            UPDATE m
               SET m.FECHADO = 0, m.DT_REABERTURA = @Agora, m.USUARIO_REABERTURA = @Usuario, m.MOTIVO_REABERTURA = @Motivo, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Mes_Fechado m
            WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes AND m.FECHADO = 1;

        SELECT @Id = m.ID_MES_FECHADO FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @IdEmpresa AND m.MES = @Mes;
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
        VALUES (N'FIN.Mes_Fechado', @Id, CASE @Acao WHEN 'FECHAR' THEN 'MES_FECHAR' ELSE 'MES_REABRIR' END, 'MOTIVO',
                CASE @Acao WHEN 'FECHAR' THEN N'Mês ' + @Texto + N' fechado.' ELSE N'Mês ' + @Texto + N' reaberto.' END, @Motivo, @IdUsuario, @Usuario);

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Mês ' + @Texto + N' de ' + @Empresa + CASE @Acao WHEN 'FECHAR' THEN N' fechado.' ELSE N' reaberto.' END AS NVARCHAR(400)) AS MENSAGEM,
               @Id AS ID, CAST(0 AS BIT) AS PENDENTE, @Qtd AS QTD_PENDENCIAS, @Aviso AS AVISO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível concluir o fechamento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @Id AS ID, CAST(0 AS BIT) AS PENDENTE, 0 AS QTD_PENDENCIAS, CAST(N'' AS NVARCHAR(400)) AS AVISO;
    END CATCH;
END;
GO

PRINT N'Pacote p31a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
