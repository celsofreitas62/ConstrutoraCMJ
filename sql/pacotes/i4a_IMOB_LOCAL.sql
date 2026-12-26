/*******************************************************************************
  Pacote      : I4a - tabela de precos: precos por unidade, condicao de pagamento, reajuste com previa e entrada em vigor (tela IMB-0005 desligada, parametros 238 a 241); banco continua 3.6
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 26/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote i3b ja rodado (banco 3.6).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/IMOB/I4a_Homologacao_Tabela_Preco.sql, I2, I3a, I3b, 02a, 02b, 02c, 02d, 04b, P30, P34a, P50, P50b2a e PF3.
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
-- Arquivo: sql/objetos/IMOB/IMOB.Tabela_Preco.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[Tabela_Preco]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Tabela de preços da obra, com o mês-base (regra 4 do desenho I1). Preço nunca é
                apagado: reajuste ou correção cria outra tabela, e a anterior fica no histórico.
                SITUACAO: RASCUNHO (uma por obra; a única que se altera), VIGENTE (uma por obra),
                ANTERIOR (já valeu) ou CANCELADA (rascunho descartado, com motivo).
                ORIGEM: MANUAL (a primeira da obra), INDICE, PERCENTUAL ou DIGITADO (reajustes).
                FATOR: o que multiplicou os preços (8 casas). INDICE: NUMERO_ATE ÷ NUMERO_DE.
                ARREDONDAMENTO: múltiplo do preço reajustado, em R$ (0,01 = centavos).
                MES_BASE vira a data-base do contrato no módulo de Vendas.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Tabela_Preco]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Tabela_Preco]
    (
        ID_TABELA_PRECO         INT             IDENTITY(1,1) NOT NULL,
        ID_EMPREENDIMENTO       INT             NOT NULL,
        MES_BASE                DATE            NOT NULL,
        SITUACAO                VARCHAR(10)     NOT NULL CONSTRAINT DF_Tabela_Preco_SITUACAO   DEFAULT ('RASCUNHO'),
        ORIGEM                  VARCHAR(10)     NOT NULL,
        ID_TABELA_ANTERIOR      INT             NULL,
        ID_INDICE               INT             NULL,
        INDICE_MES_DE           DATE            NULL,
        INDICE_MES_ATE          DATE            NULL,
        INDICE_NUMERO_DE        DECIMAL(18,6)   NULL,
        INDICE_NUMERO_ATE       DECIMAL(18,6)   NULL,
        PERCENTUAL              DECIMAL(9,4)    NULL,
        FATOR                   DECIMAL(18,8)   NULL,
        ARREDONDAMENTO          DECIMAL(9,2)    NOT NULL CONSTRAINT DF_Tabela_Preco_ARREDONDA  DEFAULT (0.01),
        OBSERVACAO              NVARCHAR(1000)  NOT NULL CONSTRAINT DF_Tabela_Preco_OBSERVACAO DEFAULT (N''),
        DT_VIGENCIA             DATETIME2(0)    NULL,
        USUARIO_VIGENCIA        NVARCHAR(100)   NULL,
        DT_FIM_VIGENCIA         DATETIME2(0)    NULL,
        DT_CANCELAMENTO         DATETIME2(0)    NULL,
        USUARIO_CANCELAMENTO    NVARCHAR(100)   NULL,
        MOTIVO_CANCELAMENTO     NVARCHAR(400)   NOT NULL CONSTRAINT DF_Tabela_Preco_MOTIVO     DEFAULT (N''),
        ID_LOTE                 BIGINT          NULL,
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Tabela_Preco_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Tabela_Preco_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        CONSTRAINT PK_Tabela_Preco                PRIMARY KEY CLUSTERED (ID_TABELA_PRECO),
        CONSTRAINT FK_Tabela_Preco_Empreendimento FOREIGN KEY (ID_EMPREENDIMENTO)  REFERENCES [IMOB].[Empreendimento] (ID_EMPREENDIMENTO),
        CONSTRAINT FK_Tabela_Preco_Anterior       FOREIGN KEY (ID_TABELA_ANTERIOR) REFERENCES [IMOB].[Tabela_Preco] (ID_TABELA_PRECO),
        CONSTRAINT FK_Tabela_Preco_Indice         FOREIGN KEY (ID_INDICE)          REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT FK_Tabela_Preco_Lote           FOREIGN KEY (ID_LOTE)            REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Tabela_Preco_MES            CHECK (DAY(MES_BASE) = 1),
        CONSTRAINT CK_Tabela_Preco_SITUACAO       CHECK (SITUACAO IN ('RASCUNHO', 'VIGENTE', 'ANTERIOR', 'CANCELADA')),
        CONSTRAINT CK_Tabela_Preco_ORIGEM         CHECK (ORIGEM IN ('MANUAL', 'INDICE', 'PERCENTUAL', 'DIGITADO')),
        CONSTRAINT CK_Tabela_Preco_NUMEROS        CHECK (ARREDONDAMENTO >= 0.01 AND ISNULL(FATOR, 1) > 0)
    );
    CREATE NONCLUSTERED INDEX IX_Tabela_Preco_OBRA ON [IMOB].[Tabela_Preco] (ID_EMPREENDIMENTO, MES_BASE);
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UQ_Tabela_Preco_VIGENTE' AND object_id = OBJECT_ID(N'[IMOB].[Tabela_Preco]'))
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Tabela_Preco_VIGENTE ON [IMOB].[Tabela_Preco] (ID_EMPREENDIMENTO) WHERE SITUACAO = 'VIGENTE';
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UQ_Tabela_Preco_RASCUNHO' AND object_id = OBJECT_ID(N'[IMOB].[Tabela_Preco]'))
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Tabela_Preco_RASCUNHO ON [IMOB].[Tabela_Preco] (ID_EMPREENDIMENTO) WHERE SITUACAO = 'RASCUNHO';
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.Tabela_Preco_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[Tabela_Preco_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Preço de cada unidade numa tabela de preços. PRECO_ANTERIOR: o da tabela em vigor
                quando esta nasceu; vazio = a unidade não tinha preço.
                ORIGEM_PRECO: REAJUSTE, MANTIDO (igual ao anterior) ou DIGITADO.
                Só muda enquanto a tabela é rascunho (tg_IMOB_Tabela_Preco_Item_Trava).

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Tabela_Preco_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Tabela_Preco_Item]
    (
        ID_TABELA_PRECO_ITEM    INT             IDENTITY(1,1) NOT NULL,
        ID_TABELA_PRECO         INT             NOT NULL,
        ID_UNIDADE              INT             NOT NULL,
        PRECO                   DECIMAL(18,2)   NOT NULL,
        PRECO_ANTERIOR          DECIMAL(18,2)   NULL,
        ORIGEM_PRECO            VARCHAR(10)     NOT NULL,
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Tabela_Preco_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Tabela_Preco_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        CONSTRAINT PK_Tabela_Preco_Item         PRIMARY KEY CLUSTERED (ID_TABELA_PRECO_ITEM),
        CONSTRAINT UQ_Tabela_Preco_Item_UNIDADE UNIQUE (ID_TABELA_PRECO, ID_UNIDADE),
        CONSTRAINT FK_Tabela_Preco_Item_Tabela  FOREIGN KEY (ID_TABELA_PRECO) REFERENCES [IMOB].[Tabela_Preco] (ID_TABELA_PRECO),
        CONSTRAINT FK_Tabela_Preco_Item_Unidade FOREIGN KEY (ID_UNIDADE)      REFERENCES [IMOB].[Unidade] (ID_UNIDADE),
        CONSTRAINT CK_Tabela_Preco_Item_PRECO   CHECK (PRECO > 0),
        CONSTRAINT CK_Tabela_Preco_Item_ORIGEM  CHECK (ORIGEM_PRECO IN ('REAJUSTE', 'MANTIDO', 'DIGITADO'))
    );
    CREATE NONCLUSTERED INDEX IX_Tabela_Preco_Item_UNIDADE ON [IMOB].[Tabela_Preco_Item] (ID_UNIDADE, ID_TABELA_PRECO);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.Condicao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[Condicao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condição de pagamento de uma tabela de preços (regra 6 do desenho I1).
                ID_UNIDADE vazio = o modelo da obra; preenchido = condição própria da unidade.
                Pertence à tabela, e não à obra: a tabela nova leva uma cópia, e a anterior guarda a
                condição que valia. Só muda enquanto a tabela é rascunho.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Condicao]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Condicao]
    (
        ID_CONDICAO             INT             IDENTITY(1,1) NOT NULL,
        ID_TABELA_PRECO         INT             NOT NULL,
        ID_UNIDADE              INT             NULL,
        OBSERVACAO              NVARCHAR(400)   NOT NULL CONSTRAINT DF_Condicao_OBSERVACAO DEFAULT (N''),
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Condicao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Condicao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        CONSTRAINT PK_Condicao         PRIMARY KEY CLUSTERED (ID_CONDICAO),
        CONSTRAINT UQ_Condicao_UNIDADE UNIQUE (ID_TABELA_PRECO, ID_UNIDADE),
        CONSTRAINT FK_Condicao_Tabela  FOREIGN KEY (ID_TABELA_PRECO) REFERENCES [IMOB].[Tabela_Preco] (ID_TABELA_PRECO),
        CONSTRAINT FK_Condicao_Unidade FOREIGN KEY (ID_UNIDADE)      REFERENCES [IMOB].[Unidade] (ID_UNIDADE)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.Condicao_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[Condicao_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Partes da condição de pagamento, na ordem em que aparecem. PERCENTUAL é o da parte
                inteira (24 mensais somando 30% = 30), e as partes somam 100.
                PRIMEIRO_MES: meses entre a assinatura e a primeira parcela da parte (0 = no ato).

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Condicao_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Condicao_Item]
    (
        ID_CONDICAO_ITEM        INT             IDENTITY(1,1) NOT NULL,
        ID_CONDICAO             INT             NOT NULL,
        ORDEM                   SMALLINT        NOT NULL,
        TIPO                    VARCHAR(15)     NOT NULL,
        QTD_PARCELAS            SMALLINT        NOT NULL,
        PERCENTUAL              DECIMAL(9,4)    NOT NULL,
        PRIMEIRO_MES            SMALLINT        NOT NULL CONSTRAINT DF_Condicao_Item_PRIMEIRO_MES DEFAULT (0),
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Condicao_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Condicao_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        CONSTRAINT PK_Condicao_Item          PRIMARY KEY CLUSTERED (ID_CONDICAO_ITEM),
        CONSTRAINT UQ_Condicao_Item_ORDEM    UNIQUE (ID_CONDICAO, ORDEM),
        CONSTRAINT FK_Condicao_Item_Condicao FOREIGN KEY (ID_CONDICAO) REFERENCES [IMOB].[Condicao] (ID_CONDICAO),
        CONSTRAINT CK_Condicao_Item_TIPO     CHECK (TIPO IN ('AVISTA', 'RESERVA', 'ENTRADA', 'APORTE', 'MENSAL', 'SEMESTRAL', 'ANUAL', 'CHAVES', 'FINANCIAMENTO')),
        CONSTRAINT CK_Condicao_Item_NUMEROS  CHECK (QTD_PARCELAS BETWEEN 1 AND 480 AND PERCENTUAL > 0 AND PERCENTUAL <= 100 AND PRIMEIRO_MES BETWEEN 0 AND 600)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.fn_IMOB_Condicao_Tipo_Nome.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Condicao_Tipo_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Nome da parte da condição de pagamento como aparece nas telas. Nunca NULL.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Condicao_Tipo_Nome('MENSAL');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Condicao_Tipo_Nome] (@Tipo VARCHAR(15))
RETURNS NVARCHAR(20)
AS
BEGIN
    RETURN CASE @Tipo WHEN 'AVISTA' THEN N'À vista' WHEN 'RESERVA' THEN N'Reserva' WHEN 'ENTRADA' THEN N'Entrada' WHEN 'APORTE' THEN N'Aporte'
                      WHEN 'MENSAL' THEN N'Mensal' WHEN 'SEMESTRAL' THEN N'Semestral' WHEN 'ANUAL' THEN N'Anual' WHEN 'CHAVES' THEN N'Chaves'
                      WHEN 'FINANCIAMENTO' THEN N'Financiamento' ELSE N'' END;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.fn_IMOB_Preco_Arredondar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Preco_Arredondar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Arredonda o preço para o múltiplo mais próximo de @Multiplo, em R$ (0,01 = centavos;
                100 = de cem em cem). Múltiplo vazio ou inválido: centavos.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Preco_Arredondar(451234.56789, 100);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Preco_Arredondar] (@Valor DECIMAL(24,8), @Multiplo DECIMAL(9,2))
RETURNS DECIMAL(18,2)
AS
BEGIN
    IF ISNULL(@Multiplo, 0) < 0.01 SET @Multiplo = 0.01;
    RETURN CAST(ROUND(ISNULL(@Valor, 0) / @Multiplo, 0) * @Multiplo AS DECIMAL(18,2));
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.fn_IMOB_Preco_Plano.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Preco_Plano]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condição de pagamento em reais, para um preço. A soma das partes fecha sempre com o
                preço, ao centavo (cada parte é a diferença entre dois acumulados arredondados), e a
                última parcela de cada parte absorve os centavos dela. Sem reajuste.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.fn_IMOB_Preco_Plano(450000.01, 1) ORDER BY ORDEM;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Preco_Plano] (@Preco DECIMAL(18,2), @IdCondicao INT)
RETURNS TABLE
AS
RETURN
WITH A AS
(
    SELECT i.ORDEM, i.TIPO, i.QTD_PARCELAS, i.PERCENTUAL, i.PRIMEIRO_MES,
           CAST(SUM(i.PERCENTUAL) OVER (ORDER BY i.ORDEM ROWS UNBOUNDED PRECEDING) AS DECIMAL(9,4)) AS ACUMULADO
    FROM IMOB.Condicao_Item i WHERE i.ID_CONDICAO = @IdCondicao
),
V AS
(
    SELECT a.*, CAST(ROUND(@Preco * a.ACUMULADO / 100, 2) - ROUND(@Preco * CAST(a.ACUMULADO - a.PERCENTUAL AS DECIMAL(9,4)) / 100, 2) AS DECIMAL(18,2)) AS VALOR_TOTAL FROM A a
)
SELECT v.ORDEM, v.TIPO, IMOB.fn_IMOB_Condicao_Tipo_Nome(v.TIPO) AS TIPO_NOME, v.QTD_PARCELAS, v.PERCENTUAL, v.PRIMEIRO_MES,
       p.VALOR_PARCELA, CAST(v.VALOR_TOTAL - p.VALOR_PARCELA * (v.QTD_PARCELAS - 1) AS DECIMAL(18,2)) AS VALOR_ULTIMA, v.VALOR_TOTAL
FROM V v
CROSS APPLY (SELECT CAST(ROUND(v.VALOR_TOTAL / v.QTD_PARCELAS, 2, 1) AS DECIMAL(18,2)) AS VALOR_PARCELA) p;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.fn_IMOB_Tabela_Preco_Conferencia.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Tabela_Preco_Conferencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : O que conferir num rascunho antes de pôr em vigor. Uma linha por achado; nenhuma linha
                = tudo certo (ou a tabela não é rascunho). NIVEL: BLOQUEIO, AVISO ou INFORMA.
                Parâmetros: IMOB_TABELA_SEM_PRECO, IMOB_PRECO_VARIACAO_MAX e IMOB_REAJUSTE_RESERVADA.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.fn_IMOB_Tabela_Preco_Conferencia(1) ORDER BY ORDEM;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Tabela_Preco_Conferencia] (@IdTabela INT)
RETURNS TABLE
AS
RETURN
WITH T AS
(
    SELECT t.ID_TABELA_PRECO, t.ID_EMPREENDIMENTO, t.MES_BASE, v.ID_TABELA_PRECO AS ID_VIGENTE, v.MES_BASE AS MES_VIGENTE
    FROM IMOB.Tabela_Preco t
    LEFT JOIN IMOB.Tabela_Preco v ON v.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO AND v.SITUACAO = 'VIGENTE'
    WHERE t.ID_TABELA_PRECO = @IdTabela AND t.SITUACAO = 'RASCUNHO'
),
U AS
(
    SELECT u.ID_UNIDADE, u.SITUACAO, u.ATIVO, IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) AS NOME, i.PRECO, a.PRECO AS PRECO_VIGENTE
    FROM T t
    INNER JOIN IMOB.Unidade u ON u.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO AND u.DT_EXCLUSAO IS NULL
    LEFT  JOIN IMOB.Tabela_Preco_Item i ON i.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND i.ID_UNIDADE = u.ID_UNIDADE
    LEFT  JOIN IMOB.Tabela_Preco_Item a ON a.ID_TABELA_PRECO = t.ID_VIGENTE AND a.ID_UNIDADE = u.ID_UNIDADE
),
P AS
(
    SELECT SIS.fn_SIS_Parametro('IMOB_TABELA_SEM_PRECO') AS SEM_PRECO, SIS.fn_SIS_Parametro_Decimal('IMOB_PRECO_VARIACAO_MAX') AS VARIACAO, SIS.fn_SIS_Parametro('IMOB_REAJUSTE_RESERVADA') AS RESERVADA
)
SELECT CAST(x.CODIGO AS VARCHAR(20)) AS CODIGO, CAST(x.NIVEL AS VARCHAR(10)) AS NIVEL, CAST(x.MENSAGEM AS NVARCHAR(400)) AS MENSAGEM, x.QTD, x.ORDEM
FROM (
    SELECT 'SEM_ITEM' AS CODIGO, 'BLOQUEIO' AS NIVEL, N'A tabela não tem preço de nenhuma unidade à venda.' AS MENSAGEM, 1 AS QTD, 10 AS ORDEM
    FROM T t WHERE NOT EXISTS (SELECT 1 FROM U u WHERE u.PRECO IS NOT NULL AND u.ATIVO = 1 AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA'))
    UNION ALL
    SELECT 'CONDICAO_SOMA', 'BLOQUEIO', N'Há condição de pagamento que não soma 100% do preço.', COUNT(*), 20
    FROM T t INNER JOIN IMOB.Condicao c ON c.ID_TABELA_PRECO = t.ID_TABELA_PRECO
    OUTER APPLY (SELECT SUM(i.PERCENTUAL) AS SOMA FROM IMOB.Condicao_Item i WHERE i.ID_CONDICAO = c.ID_CONDICAO) s
    WHERE ISNULL(s.SOMA, 0) <> 100
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'SEM_CONDICAO', 'AVISO', N'A tabela está sem a condição de pagamento da obra.', 1, 30
    FROM T t WHERE NOT EXISTS (SELECT 1 FROM IMOB.Condicao c WHERE c.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND c.ID_UNIDADE IS NULL)
    UNION ALL
    SELECT 'SEM_PRECO', CASE WHEN MAX(p.SEM_PRECO) = N'BLOQUEIO' THEN 'BLOQUEIO' ELSE 'AVISO' END,
           LEFT(N'Unidades à venda sem preço: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), u.NOME), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 40
    FROM U u CROSS JOIN P p WHERE u.PRECO IS NULL AND u.ATIVO = 1 AND u.SITUACAO IN ('DISPONIVEL', 'RESERVADA') AND p.SEM_PRECO <> N'NAO'
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'VARIACAO', 'AVISO', LEFT(N'Preço com variação acima de ' + REPLACE(CONVERT(NVARCHAR(20), CAST(MAX(p.VARIACAO) AS DECIMAL(9,2))), N'.', N',') + N'% sobre a tabela em vigor: '
           + STRING_AGG(CONVERT(NVARCHAR(MAX), u.NOME), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 50
    FROM U u CROSS JOIN P p WHERE u.PRECO_VIGENTE > 0 AND p.VARIACAO > 0 AND ABS(u.PRECO - u.PRECO_VIGENTE) * 100 > p.VARIACAO * u.PRECO_VIGENTE AND u.ATIVO = 1 AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA')
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'RESERVADA_MUDOU', 'AVISO', LEFT(N'Unidade reservada com preço diferente do que está em vigor: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), u.NOME), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 60
    FROM U u CROSS JOIN P p WHERE u.SITUACAO = 'RESERVADA' AND u.PRECO <> u.PRECO_VIGENTE AND p.RESERVADA <> N'S'
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'MES_ANTERIOR', 'AVISO', N'O mês-base (' + RIGHT(CONVERT(NVARCHAR(10), t.MES_BASE, 103), 7) + N') é antes do da tabela em vigor (' + RIGHT(CONVERT(NVARCHAR(10), t.MES_VIGENTE, 103), 7) + N').', 1, 70
    FROM T t WHERE t.MES_BASE < t.MES_VIGENTE
    UNION ALL
    SELECT 'VENDIDA_DEPOIS', 'INFORMA', LEFT(N'Saem da tabela ao entrar em vigor, porque não estão mais à venda: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), u.NOME), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 80
    FROM U u WHERE u.PRECO IS NOT NULL AND (u.SITUACAO IN ('VENDIDA', 'PERMUTADA') OR u.ATIVO = 0)
    HAVING COUNT(*) > 0
) x;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.vw_IMOB_Preco_Vigente.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[vw_IMOB_Preco_Vigente]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Preço em vigor de cada unidade. Fonte única para a ficha, o espelho e Vendas. A unidade
                vendida depois da tabela continua aqui: quem chama olha a situação dela.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.vw_IMOB_Preco_Vigente;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [IMOB].[vw_IMOB_Preco_Vigente]
AS
SELECT i.ID_UNIDADE, t.ID_EMPREENDIMENTO, t.ID_TABELA_PRECO, t.MES_BASE, t.DT_VIGENCIA, i.PRECO,
       ISNULL(cp.ID_CONDICAO, co.ID_CONDICAO) AS ID_CONDICAO, CAST(CASE WHEN cp.ID_CONDICAO IS NULL THEN 0 ELSE 1 END AS BIT) AS CONDICAO_PROPRIA
FROM IMOB.Tabela_Preco t
INNER JOIN IMOB.Tabela_Preco_Item i ON i.ID_TABELA_PRECO = t.ID_TABELA_PRECO
LEFT  JOIN IMOB.Condicao cp ON cp.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND cp.ID_UNIDADE = i.ID_UNIDADE
LEFT  JOIN IMOB.Condicao co ON co.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND co.ID_UNIDADE IS NULL
WHERE t.SITUACAO = 'VIGENTE';
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Condicao_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Condicao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Grava a condição de pagamento de um rascunho: o modelo da obra (@IdUnidade vazio) ou a
                própria de uma unidade. Troca a condição inteira. As partes têm de somar 100% do preço
                (regra 6 do desenho).
                @Itens (JSON), na ordem: [{"tipo": "ENTRADA", "qtd": 1, "percentual": 10, "primeiroMes": 0}].
                Lista vazia ([]) na unidade: ela volta a usar o modelo da obra.
                Permissão: ALTERAR em IMOB_TABELA_PRECO. Devolve SUCESSO, MENSAGEM, ID (da condição).

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Condicao_Gravar @IdUsuario = 2, @IdTabela = 1, @Itens = N'[{"tipo":"AVISTA","qtd":1,"percentual":100}]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Condicao_Gravar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @IdUnidade  INT            = NULL,
    @Itens      NVARCHAR(MAX),
    @Observacao NVARCHAR(400)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Condicao_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Situacao VARCHAR(10), @Obra INT, @IdCondicao INT, @Soma DECIMAL(18,4), @Qtd INT;
    DECLARE @I TABLE (ORDEM SMALLINT NOT NULL, TIPO VARCHAR(15) NULL, QTD INT NULL, PERCENTUAL DECIMAL(9,4) NULL, PRIMEIRO_MES INT NULL);

    BEGIN TRY
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        IF ISJSON(@Itens) = 1
            INSERT INTO @I (ORDEM, TIPO, QTD, PERCENTUAL, PRIMEIRO_MES)
            SELECT CONVERT(SMALLINT, j.[key]) + 1, UPPER(LEFT(JSON_VALUE(j.value, '$.tipo'), 15)), TRY_CONVERT(INT, JSON_VALUE(j.value, '$.qtd')),
                   TRY_CONVERT(DECIMAL(9,4), JSON_VALUE(j.value, '$.percentual')), TRY_CONVERT(INT, ISNULL(JSON_VALUE(j.value, '$.primeiroMes'), '0'))
            FROM OPENJSON(@Itens) j WHERE j.type = 5;
        SELECT @Qtd = COUNT(*), @Soma = SUM(i.PERCENTUAL) FROM @I i;

        BEGIN TRANSACTION;
        SELECT @Situacao = t.SITUACAO, @Obra = t.ID_EMPREENDIMENTO FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;
        SELECT @IdCondicao = c.ID_CONDICAO FROM IMOB.Condicao c WHERE c.ID_TABELA_PRECO = @IdTabela AND ISNULL(c.ID_UNIDADE, 0) = ISNULL(@IdUnidade, 0);

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'ALTERAR') = 0 THEN N'Você não tem permissão para alterar a condição de pagamento.'
            WHEN @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Situacao <> 'RASCUNHO' THEN N'Só o rascunho pode ser alterado. Para mudar a condição, crie outra tabela.'
            WHEN @IdUnidade IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade AND u.ID_EMPREENDIMENTO = @Obra AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL) THEN N'A unidade não é desta obra ou está desativada.'
            WHEN EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade AND u.SITUACAO IN ('VENDIDA', 'PERMUTADA')) THEN N'Unidade vendida ou permutada não entra na tabela de preços.'
            WHEN ISNULL(ISJSON(@Itens), 0) = 0 THEN N'Informe as partes da condição de pagamento.'
            WHEN @Qtd = 0 AND @IdUnidade IS NULL THEN N'Informe pelo menos uma parte da condição de pagamento.'
            WHEN EXISTS (SELECT 1 FROM @I i WHERE i.TIPO IS NULL OR IMOB.fn_IMOB_Condicao_Tipo_Nome(i.TIPO) = N'') THEN N'Há parte com tipo inválido na condição de pagamento.'
            WHEN EXISTS (SELECT 1 FROM @I i WHERE i.QTD IS NULL OR i.QTD NOT BETWEEN 1 AND 480) THEN N'A quantidade de parcelas vai de 1 a 480.'
            WHEN EXISTS (SELECT 1 FROM @I i WHERE i.PERCENTUAL IS NULL OR i.PERCENTUAL <= 0) THEN N'O percentual de cada parte tem de ser maior que zero.'
            WHEN EXISTS (SELECT 1 FROM @I i WHERE i.PRIMEIRO_MES IS NULL OR i.PRIMEIRO_MES NOT BETWEEN 0 AND 600) THEN N'O início de cada parte vai de 0 (no ato) a 600 meses.'
            WHEN @Qtd > 0 AND @Soma <> 100 THEN N'As partes somam ' + FORMAT(@Soma, N'0.####', N'pt-BR') + N'% do preço, e não 100%.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdCondicao AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        DELETE i FROM IMOB.Condicao_Item i WHERE i.ID_CONDICAO = @IdCondicao;
        IF @Qtd = 0
        BEGIN
            DELETE c FROM IMOB.Condicao c WHERE c.ID_CONDICAO = @IdCondicao;
            SET @IdCondicao = NULL;
        END
        ELSE
        BEGIN
            IF @IdCondicao IS NULL
            BEGIN
                INSERT INTO IMOB.Condicao (ID_TABELA_PRECO, ID_UNIDADE, OBSERVACAO, USUARIO_CRIACAO) VALUES (@IdTabela, @IdUnidade, @Observacao, @Usuario);
                SET @IdCondicao = SCOPE_IDENTITY();
            END
            ELSE
                UPDATE c SET c.OBSERVACAO = @Observacao, c.DT_ALTERACAO = SYSDATETIME(), c.USUARIO_ALTERACAO = @Usuario FROM IMOB.Condicao c WHERE c.ID_CONDICAO = @IdCondicao;
            INSERT INTO IMOB.Condicao_Item (ID_CONDICAO, ORDEM, TIPO, QTD_PARCELAS, PERCENTUAL, PRIMEIRO_MES, USUARIO_CRIACAO)
            SELECT @IdCondicao, i.ORDEM, i.TIPO, i.QTD, i.PERCENTUAL, i.PRIMEIRO_MES, @Usuario FROM @I i ORDER BY i.ORDEM;
        END;
        UPDATE t SET t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Qtd = 0 THEN N'A unidade volta a usar a condição da obra.' ELSE N'Condição de pagamento gravada.' END AS NVARCHAR(400)) AS MENSAGEM, @IdCondicao AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a condição de pagamento. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Condicao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Condicao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condições de pagamento de uma tabela: primeiro o modelo da obra (ID_UNIDADE vazio),
                depois as próprias de cada unidade. Uma linha por parte.
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Condicao_Listar @IdUsuario = 2, @IdTabela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Condicao_Listar]
    @IdUsuario  INT,
    @IdTabela   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Condicao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WITH (NOLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela)
            THROW 50001, N'Tabela de preços não encontrada.', 1;

        SELECT c.ID_CONDICAO, c.ID_UNIDADE, CAST(CASE WHEN u.ID_UNIDADE IS NULL THEN N'' ELSE IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) END AS NVARCHAR(40)) AS UNIDADE, c.OBSERVACAO,
               i.ORDEM, i.TIPO, IMOB.fn_IMOB_Condicao_Tipo_Nome(i.TIPO) AS TIPO_NOME, i.QTD_PARCELAS, i.PERCENTUAL, i.PRIMEIRO_MES
        FROM IMOB.Condicao c WITH (NOLOCK)
        INNER JOIN IMOB.Condicao_Item i WITH (NOLOCK) ON i.ID_CONDICAO = c.ID_CONDICAO
        LEFT  JOIN IMOB.Unidade u WITH (NOLOCK) ON u.ID_UNIDADE = c.ID_UNIDADE
        WHERE c.ID_TABELA_PRECO = @IdTabela
        ORDER BY CASE WHEN c.ID_UNIDADE IS NULL THEN 0 ELSE 1 END, c.ID_UNIDADE, i.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as condições de pagamento. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Preco_Plano_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Preco_Plano_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condição de pagamento da unidade em reais, pelo preço dela na tabela: a própria, se
                houver; senão, o modelo da obra. Sem condição: nenhuma linha. Sem reajuste.
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Preco_Plano_Listar @IdUsuario = 2, @IdTabela = 1, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Preco_Plano_Listar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @IdUnidade  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Preco_Plano_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        DECLARE @Preco DECIMAL(18,2), @IdCondicao INT, @Propria BIT;
        SELECT @Preco = i.PRECO FROM IMOB.Tabela_Preco_Item i WITH (NOLOCK) WHERE i.ID_TABELA_PRECO = @IdTabela AND i.ID_UNIDADE = @IdUnidade;
        IF @Preco IS NULL
            THROW 50001, N'A unidade não tem preço nesta tabela.', 1;

        SELECT TOP 1 @IdCondicao = c.ID_CONDICAO, @Propria = CASE WHEN c.ID_UNIDADE IS NULL THEN 0 ELSE 1 END
        FROM IMOB.Condicao c WITH (NOLOCK) WHERE c.ID_TABELA_PRECO = @IdTabela AND (c.ID_UNIDADE = @IdUnidade OR c.ID_UNIDADE IS NULL)
        ORDER BY CASE WHEN c.ID_UNIDADE IS NULL THEN 1 ELSE 0 END;

        SELECT p.ORDEM, p.TIPO, p.TIPO_NOME, p.QTD_PARCELAS, p.PERCENTUAL, p.PRIMEIRO_MES, p.VALOR_PARCELA, p.VALOR_ULTIMA, p.VALOR_TOTAL, @Preco AS PRECO, @Propria AS CONDICAO_PROPRIA
        FROM IMOB.fn_IMOB_Preco_Plano(@Preco, @IdCondicao) p ORDER BY p.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível calcular a condição de pagamento. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Cancelar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Cancelar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Descarta um rascunho, com motivo. Os preços ficam guardados, só para consulta.
                Permissão: CANCELAR em IMOB_TABELA_PRECO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Cancelar @IdUsuario = 2, @IdTabela = 1, @Motivo = N'Percentual errado';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Cancelar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @Motivo     NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Cancelar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Situacao VARCHAR(10), @Obra INT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        BEGIN TRANSACTION;
        SELECT @Situacao = t.SITUACAO, @Obra = t.ID_EMPREENDIMENTO FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;
        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'CANCELAR') = 0 THEN N'Você não tem permissão para descartar tabelas de preços.'
            WHEN @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Situacao <> 'RASCUNHO' THEN N'Só o rascunho pode ser descartado: a tabela que já valeu fica no histórico.'
            WHEN LEN(@Motivo) < 5 THEN N'Informe o motivo (pelo menos 5 letras).'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        UPDATE t SET t.SITUACAO = 'CANCELADA', t.DT_CANCELAMENTO = SYSDATETIME(), t.USUARIO_CANCELAMENTO = @Usuario, t.MOTIVO_CANCELAMENTO = @Motivo, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Rascunho descartado.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível descartar o rascunho. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Conferencia_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Conferencia_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : O que conferir num rascunho antes de pôr em vigor (fn_IMOB_Tabela_Preco_Conferencia).
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Conferencia_Listar @IdUsuario = 2, @IdTabela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Conferencia_Listar]
    @IdUsuario  INT,
    @IdTabela   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Conferencia_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WITH (NOLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela)
            THROW 50001, N'Tabela de preços não encontrada.', 1;

        SELECT c.CODIGO, c.NIVEL, c.MENSAGEM, c.QTD FROM IMOB.fn_IMOB_Tabela_Preco_Conferencia(@IdTabela) c ORDER BY c.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível conferir a tabela de preços. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Cria a primeira tabela de preços da obra (@IdTabela vazio), em rascunho e sem preços, ou
                altera o mês-base e a observação de um rascunho. Com tabela em vigor, a próxima nasce
                pela IMOB_Tabela_Preco_Reajustar. Um rascunho por obra.
                O mês-base do reajuste pelo índice não muda: o fator foi calculado com ele.
                Permissão: INCLUIR ou ALTERAR em IMOB_TABELA_PRECO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @MesBase = '2026-12-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Gravar]
    @IdUsuario         INT,
    @IdTabela          INT             = NULL,
    @IdEmpreendimento  INT             = NULL,
    @MesBase           DATE,
    @Observacao        NVARCHAR(1000)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Nova BIT = CASE WHEN @IdTabela IS NULL THEN 1 ELSE 0 END, @Situacao VARCHAR(10), @Origem VARCHAR(10), @MesAntes DATE;

    BEGIN TRY
        SET @MesBase = DATEFROMPARTS(YEAR(@MesBase), MONTH(@MesBase), 1);
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));

        BEGIN TRANSACTION;
        IF @Nova = 0
            SELECT @Situacao = t.SITUACAO, @Origem = t.ORIGEM, @MesAntes = t.MES_BASE, @IdEmpreendimento = t.ID_EMPREENDIMENTO FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', CASE WHEN @Nova = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0 THEN N'Você não tem permissão para gravar tabelas de preços.'
            WHEN @Nova = 0 AND @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Nova = 0 AND @Situacao <> 'RASCUNHO' THEN N'Só o rascunho pode ser alterado. Para mudar preços, crie outra tabela.'
            WHEN @MesBase IS NULL THEN N'Informe o mês-base da tabela.'
            WHEN @MesBase < '2000-01-01' OR @MesBase > DATEADD(MONTH, 12, SYSDATETIME()) THEN N'Confira o mês-base: está fora do esperado.'
            WHEN @Origem = 'INDICE' AND @MesBase <> @MesAntes THEN N'O reajuste foi calculado com o índice deste mês-base. Descarte o rascunho e refaça o reajuste.'
            WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
            WHEN @Nova = 1 AND EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.SITUACAO = 'RASCUNHO') THEN N'A obra já tem uma tabela em rascunho: termine ou descarte antes.'
            WHEN @Nova = 1 AND EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.SITUACAO = 'VIGENTE') THEN N'A obra já tem tabela em vigor: a próxima é feita pelo reajuste.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        IF @Nova = 1
        BEGIN
            INSERT INTO IMOB.Tabela_Preco (ID_EMPREENDIMENTO, MES_BASE, ORIGEM, OBSERVACAO, USUARIO_CRIACAO) VALUES (@IdEmpreendimento, @MesBase, 'MANUAL', @Observacao, @Usuario);
            SET @IdTabela = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE t SET t.MES_BASE = @MesBase, t.OBSERVACAO = @Observacao, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Nova = 1 THEN N'Tabela criada em rascunho: informe os preços e a condição de pagamento.' ELSE N'Tabela gravada.' END AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Outra pessoa acabou de criar uma tabela em rascunho para esta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a tabela de preços. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Item_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Item_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Grava o preço de uma ou mais unidades num rascunho, tudo ou nada.
                @Precos (JSON): [{"idUnidade": 1, "preco": 450000.00}]; preço nulo tira a unidade da
                tabela. Quem não vem na lista fica como está.
                Unidade vendida ou permutada não entra (regra 5 do desenho).
                Permissão: ALTERAR em IMOB_TABELA_PRECO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Item_Gravar @IdUsuario = 2, @IdTabela = 1, @Precos = N'[{"idUnidade":1,"preco":450000}]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Item_Gravar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @Precos     NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Item_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Situacao VARCHAR(10), @Obra INT, @Vigente INT, @Qtd INT;
    DECLARE @P TABLE (ID_UNIDADE INT NULL, TEXTO NVARCHAR(50) NULL, PRECO DECIMAL(18,2) NULL);

    BEGIN TRY
        IF ISJSON(@Precos) = 1
            INSERT INTO @P (ID_UNIDADE, TEXTO, PRECO)
            SELECT TRY_CONVERT(INT, JSON_VALUE(j.value, '$.idUnidade')), JSON_VALUE(j.value, '$.preco'), TRY_CONVERT(DECIMAL(18,2), JSON_VALUE(j.value, '$.preco'))
            FROM OPENJSON(@Precos) j WHERE j.type = 5;

        BEGIN TRANSACTION;
        SELECT @Situacao = t.SITUACAO, @Obra = t.ID_EMPREENDIMENTO FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;
        SELECT @Vigente = t.ID_TABELA_PRECO FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @Obra AND t.SITUACAO = 'VIGENTE';

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'ALTERAR') = 0 THEN N'Você não tem permissão para alterar preços.'
            WHEN @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Situacao <> 'RASCUNHO' THEN N'Só o rascunho pode ser alterado. Para mudar preços, crie outra tabela.'
            WHEN NOT EXISTS (SELECT 1 FROM @P) THEN N'Informe o preço de pelo menos uma unidade.'
            WHEN EXISTS (SELECT 1 FROM @P p GROUP BY p.ID_UNIDADE HAVING COUNT(*) > 1) THEN N'Há unidade repetida na lista de preços.'
            WHEN EXISTS (SELECT 1 FROM @P p WHERE (p.TEXTO IS NOT NULL AND ISNULL(p.PRECO, 0) <= 0)) THEN N'O preço tem de ser um valor maior que zero.'
            WHEN EXISTS (SELECT 1 FROM @P p WHERE NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = p.ID_UNIDADE AND u.ID_EMPREENDIMENTO = @Obra AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL))
                 THEN N'Há unidade que não é desta obra ou está desativada.'
            WHEN EXISTS (SELECT 1 FROM @P p INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = p.ID_UNIDADE WHERE u.SITUACAO IN ('VENDIDA', 'PERMUTADA')) THEN N'Unidade vendida ou permutada não entra na tabela de preços.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SELECT @Qtd = COUNT(*) FROM @P;
        DELETE i FROM IMOB.Tabela_Preco_Item i INNER JOIN @P p ON p.ID_UNIDADE = i.ID_UNIDADE WHERE i.ID_TABELA_PRECO = @IdTabela AND p.PRECO IS NULL;
        UPDATE i SET i.PRECO = p.PRECO, i.ORIGEM_PRECO = 'DIGITADO', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Tabela_Preco_Item i INNER JOIN @P p ON p.ID_UNIDADE = i.ID_UNIDADE WHERE i.ID_TABELA_PRECO = @IdTabela AND p.PRECO <> i.PRECO;
        INSERT INTO IMOB.Tabela_Preco_Item (ID_TABELA_PRECO, ID_UNIDADE, PRECO, PRECO_ANTERIOR, ORIGEM_PRECO, USUARIO_CRIACAO)
        SELECT @IdTabela, p.ID_UNIDADE, p.PRECO, v.PRECO, 'DIGITADO', @Usuario
        FROM @P p LEFT JOIN IMOB.Tabela_Preco_Item v ON v.ID_TABELA_PRECO = @Vigente AND v.ID_UNIDADE = p.ID_UNIDADE
        WHERE p.PRECO IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco_Item x WHERE x.ID_TABELA_PRECO = @IdTabela AND x.ID_UNIDADE = p.ID_UNIDADE);
        UPDATE t SET t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Qtd = 1 THEN N'Preço gravado.' ELSE N'Preços gravados: ' + CONVERT(NVARCHAR(10), @Qtd) + N'.' END AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar os preços. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Item_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Item_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Preços de uma tabela, na ordem do prédio. No rascunho vêm também as unidades à venda
                que ainda não têm preço (PRECO vazio). PRECO_M2 é sobre a área privativa.
                A situação é a de hoje, e não a da época da tabela.
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Item_Listar @IdUsuario = 2, @IdTabela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Item_Listar]
    @IdUsuario  INT,
    @IdTabela   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Item_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WITH (NOLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela)
            THROW 50001, N'Tabela de preços não encontrada.', 1;

        SELECT u.ID_UNIDADE, u.ID_BLOCO, u.BLOCO, u.NOME, u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, u.PAVIMENTO, u.PAVIMENTO_NOME, u.SITUACAO, u.SITUACAO_NOME, u.ATIVO, u.VAGAS,
               u.AREA_PRIVATIVA, u.AREA_TOTAL, i.PRECO, i.PRECO_ANTERIOR, ISNULL(i.ORIGEM_PRECO, '') AS ORIGEM_PRECO,
               CAST((i.PRECO - i.PRECO_ANTERIOR) * 100 / NULLIF(i.PRECO_ANTERIOR, 0) AS DECIMAL(12,4)) AS VARIACAO_PERC,
               CAST(i.PRECO / NULLIF(u.AREA_PRIVATIVA, 0) AS DECIMAL(18,2)) AS PRECO_M2,
               CAST(CASE WHEN c.ID_CONDICAO IS NULL THEN 0 ELSE 1 END AS BIT) AS CONDICAO_PROPRIA
        FROM IMOB.Tabela_Preco t WITH (NOLOCK)
        INNER JOIN IMOB.vw_IMOB_Unidade u WITH (NOLOCK) ON u.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO
        LEFT  JOIN IMOB.Tabela_Preco_Item i WITH (NOLOCK) ON i.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND i.ID_UNIDADE = u.ID_UNIDADE
        LEFT  JOIN IMOB.Condicao c WITH (NOLOCK) ON c.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND c.ID_UNIDADE = u.ID_UNIDADE
        WHERE t.ID_TABELA_PRECO = @IdTabela
          AND (i.ID_TABELA_PRECO_ITEM IS NOT NULL
               OR (t.SITUACAO = 'RASCUNHO' AND u.ATIVO = 1 AND u.NA_LIXEIRA = 0 AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA')))
        ORDER BY u.BLOCO_ORDEM, u.BLOCO, u.PAVIMENTO, u.TIPO, TRY_CONVERT(INT, u.NUMERO), u.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os preços. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Tabelas de preços, da mais nova para a mais antiga. As descartadas só com @ComCanceladas.
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT          = NULL,
    @Situacao          VARCHAR(10)  = NULL,
    @ComCanceladas     BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT t.ID_TABELA_PRECO, t.ID_EMPREENDIMENTO, e.NOME AS EMPREENDIMENTO, t.MES_BASE, t.SITUACAO,
               CASE t.SITUACAO WHEN 'RASCUNHO' THEN N'Rascunho' WHEN 'VIGENTE' THEN N'Em vigor' WHEN 'ANTERIOR' THEN N'Anterior' ELSE N'Descartada' END AS SITUACAO_NOME,
               t.ORIGEM, CASE t.ORIGEM WHEN 'MANUAL' THEN N'Primeira tabela' WHEN 'INDICE' THEN N'Reajuste pelo índice' WHEN 'PERCENTUAL' THEN N'Reajuste por percentual' ELSE N'Preços digitados' END AS ORIGEM_NOME,
               t.ID_TABELA_ANTERIOR, t.ID_INDICE, ISNULL(ix.CODIGO, '') AS INDICE_CODIGO, t.INDICE_MES_DE, t.INDICE_MES_ATE, t.INDICE_NUMERO_DE, t.INDICE_NUMERO_ATE,
               t.PERCENTUAL, t.FATOR, t.ARREDONDAMENTO, t.OBSERVACAO, ISNULL(q.QTD, 0) AS QTD_UNIDADES, ISNULL(q.TOTAL, 0) AS VALOR_TOTAL, q.MENOR AS MENOR_PRECO, q.MAIOR AS MAIOR_PRECO,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM IMOB.Condicao c WITH (NOLOCK) WHERE c.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND c.ID_UNIDADE IS NULL) THEN 1 ELSE 0 END AS BIT) AS TEM_CONDICAO,
               t.DT_VIGENCIA, ISNULL(t.USUARIO_VIGENCIA, N'') AS USUARIO_VIGENCIA, t.DT_FIM_VIGENCIA, t.DT_CANCELAMENTO, ISNULL(t.USUARIO_CANCELAMENTO, N'') AS USUARIO_CANCELAMENTO,
               t.MOTIVO_CANCELAMENTO, t.DT_CRIACAO, t.USUARIO_CRIACAO, t.DT_ALTERACAO, ISNULL(t.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Tabela_Preco t WITH (NOLOCK)
        INNER JOIN IMOB.Empreendimento e WITH (NOLOCK) ON e.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO
        LEFT  JOIN CAD.Indice ix WITH (NOLOCK) ON ix.ID_INDICE = t.ID_INDICE
        OUTER APPLY (SELECT COUNT(*) AS QTD, SUM(i.PRECO) AS TOTAL, MIN(i.PRECO) AS MENOR, MAX(i.PRECO) AS MAIOR FROM IMOB.Tabela_Preco_Item i WITH (NOLOCK) WHERE i.ID_TABELA_PRECO = t.ID_TABELA_PRECO) q
        WHERE e.DT_EXCLUSAO IS NULL
          AND (@IdEmpreendimento IS NULL OR t.ID_EMPREENDIMENTO = @IdEmpreendimento)
          AND (ISNULL(@Situacao, '') = '' OR t.SITUACAO = @Situacao)
          AND (ISNULL(@ComCanceladas, 0) = 1 OR t.SITUACAO <> 'CANCELADA' OR @Situacao = 'CANCELADA')
        ORDER BY e.NOME, CASE t.SITUACAO WHEN 'RASCUNHO' THEN 0 WHEN 'VIGENTE' THEN 1 ELSE 2 END, t.MES_BASE DESC, t.ID_TABELA_PRECO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as tabelas de preços. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Cabeçalho de uma tabela de preços, com a quantidade de unidades e o valor total.
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Obter @IdUsuario = 2, @IdTabela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Obter]
    @IdUsuario  INT,
    @IdTabela   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WITH (NOLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela)
            THROW 50001, N'Tabela de preços não encontrada.', 1;

        SELECT t.ID_TABELA_PRECO, t.ID_EMPREENDIMENTO, e.NOME AS EMPREENDIMENTO, t.MES_BASE, t.SITUACAO,
               CASE t.SITUACAO WHEN 'RASCUNHO' THEN N'Rascunho' WHEN 'VIGENTE' THEN N'Em vigor' WHEN 'ANTERIOR' THEN N'Anterior' ELSE N'Descartada' END AS SITUACAO_NOME,
               t.ORIGEM, CASE t.ORIGEM WHEN 'MANUAL' THEN N'Primeira tabela' WHEN 'INDICE' THEN N'Reajuste pelo índice' WHEN 'PERCENTUAL' THEN N'Reajuste por percentual' ELSE N'Preços digitados' END AS ORIGEM_NOME,
               t.ID_TABELA_ANTERIOR, t.ID_INDICE, ISNULL(ix.CODIGO, '') AS INDICE_CODIGO, t.INDICE_MES_DE, t.INDICE_MES_ATE, t.INDICE_NUMERO_DE, t.INDICE_NUMERO_ATE,
               t.PERCENTUAL, t.FATOR, t.ARREDONDAMENTO, t.OBSERVACAO, ISNULL(q.QTD, 0) AS QTD_UNIDADES, ISNULL(q.TOTAL, 0) AS VALOR_TOTAL, q.MENOR AS MENOR_PRECO, q.MAIOR AS MAIOR_PRECO,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM IMOB.Condicao c WITH (NOLOCK) WHERE c.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND c.ID_UNIDADE IS NULL) THEN 1 ELSE 0 END AS BIT) AS TEM_CONDICAO,
               t.DT_VIGENCIA, ISNULL(t.USUARIO_VIGENCIA, N'') AS USUARIO_VIGENCIA, t.DT_FIM_VIGENCIA, t.DT_CANCELAMENTO, ISNULL(t.USUARIO_CANCELAMENTO, N'') AS USUARIO_CANCELAMENTO,
               t.MOTIVO_CANCELAMENTO, t.DT_CRIACAO, t.USUARIO_CRIACAO, t.DT_ALTERACAO, ISNULL(t.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Tabela_Preco t WITH (NOLOCK)
        INNER JOIN IMOB.Empreendimento e WITH (NOLOCK) ON e.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO
        LEFT  JOIN CAD.Indice ix WITH (NOLOCK) ON ix.ID_INDICE = t.ID_INDICE
        OUTER APPLY (SELECT COUNT(*) AS QTD, SUM(i.PRECO) AS TOTAL, MIN(i.PRECO) AS MENOR, MAX(i.PRECO) AS MAIOR FROM IMOB.Tabela_Preco_Item i WITH (NOLOCK) WHERE i.ID_TABELA_PRECO = t.ID_TABELA_PRECO) q
        WHERE t.ID_TABELA_PRECO = @IdTabela;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a tabela de preços. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Reajustar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Reajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Cria o rascunho da próxima tabela a partir da que está em vigor (regra 4 do desenho).
                @SomenteConferir = 1 (padrão): só a prévia, sem gravar.
                @Tipo: INDICE (número do @MesAte ÷ número do @MesDe; vazios = mês-base novo e o da
                tabela em vigor; índice vazio = o da obra), PERCENTUAL (@Percentual, negativo reduz) ou
                DIGITADO (@Precos: [{"idUnidade": 1, "preco": 450000.00}]; quem não vem mantém o preço).
                Vendida, permutada e desativada não entram. A reservada mantém o preço, salvo com o
                parâmetro IMOB_REAJUSTE_RESERVADA = S ou preço digitado para ela.
                Leva uma cópia das condições de pagamento. A tabela em vigor não muda: a nova só vale
                depois da IMOB_Tabela_Preco_Vigorar.
                Permissão: INCLUIR em IMOB_TABELA_PRECO.
                Devolve SUCESSO, MENSAGEM, ID, QTD, FATOR, TOTAL_ANTES, TOTAL_DEPOIS e ITENS (JSON).

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Reajustar @IdUsuario = 2, @IdEmpreendimento = 1, @MesBase = '2026-12-01', @Tipo = 'PERCENTUAL', @Percentual = 2.5;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Reajustar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT,
    @MesBase           DATE,
    @Tipo              VARCHAR(10),
    @IdIndice          INT             = NULL,
    @MesDe             DATE            = NULL,
    @MesAte            DATE            = NULL,
    @Percentual        DECIMAL(9,4)    = NULL,
    @Precos            NVARCHAR(MAX)   = NULL,
    @Arredondamento    DECIMAL(9,2)    = NULL,
    @Observacao        NVARCHAR(1000)  = NULL,
    @SomenteConferir   BIT             = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Reajustar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @IdTabela INT, @Vigente INT, @MesVigente DATE, @NumeroDe DECIMAL(18,6), @NumeroAte DECIMAL(18,6), @Fator DECIMAL(18,8), @Casas INT, @IdLote BIGINT, @Descricao NVARCHAR(400);
    DECLARE @Qtd INT = 0, @Antes DECIMAL(18,2) = 0, @Depois DECIMAL(18,2) = 0, @Itens NVARCHAR(MAX) = N'[]', @IndiceCodigo VARCHAR(20);
    DECLARE @ReajustaReservada BIT = SIS.fn_SIS_Parametro_SN('IMOB_REAJUSTE_RESERVADA');
    DECLARE @P TABLE (ID_UNIDADE INT NULL, TEXTO NVARCHAR(50) NULL, PRECO DECIMAL(18,2) NULL);
    DECLARE @I TABLE (ID_UNIDADE INT NOT NULL PRIMARY KEY, NOME NVARCHAR(40) NOT NULL, SITUACAO VARCHAR(12) NOT NULL, ANTES DECIMAL(18,2) NULL, DEPOIS DECIMAL(18,2) NOT NULL, ORIGEM VARCHAR(10) NOT NULL);

    BEGIN TRY
        SET @Tipo = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @MesBase = DATEFROMPARTS(YEAR(@MesBase), MONTH(@MesBase), 1);
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @Arredondamento = COALESCE(@Arredondamento, NULLIF(SIS.fn_SIS_Parametro_Decimal('IMOB_PRECO_ARREDONDAMENTO'), 0), 0.01);
        SET @Casas = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        IF @Casas NOT BETWEEN 4 AND 8 SET @Casas = 8;
        IF @Tipo = 'DIGITADO' AND ISJSON(@Precos) = 1
            INSERT INTO @P (ID_UNIDADE, TEXTO, PRECO)
            SELECT TRY_CONVERT(INT, JSON_VALUE(j.value, '$.idUnidade')), ISNULL(JSON_VALUE(j.value, '$.preco'), N''), TRY_CONVERT(DECIMAL(18,2), JSON_VALUE(j.value, '$.preco'))
            FROM OPENJSON(@Precos) j WHERE j.type = 5;

        BEGIN TRANSACTION;
        SELECT @IdIndice = CASE WHEN @Tipo = 'INDICE' THEN ISNULL(@IdIndice, e.ID_INDICE_OBRA) END FROM IMOB.Empreendimento e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento;
        SELECT @Vigente = t.ID_TABELA_PRECO, @MesVigente = t.MES_BASE FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.SITUACAO = 'VIGENTE';
        IF @Tipo = 'INDICE'
        BEGIN
            SET @MesDe  = ISNULL(DATEFROMPARTS(YEAR(@MesDe), MONTH(@MesDe), 1), @MesVigente);
            SET @MesAte = ISNULL(DATEFROMPARTS(YEAR(@MesAte), MONTH(@MesAte), 1), @MesBase);
            SELECT @IndiceCodigo = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice AND i.ATIVO = 1;
            SET @NumeroDe  = CAD.fn_CAD_Indice_Numero(@IndiceCodigo, @MesDe);
            SET @NumeroAte = CAD.fn_CAD_Indice_Numero(@IndiceCodigo, @MesAte);
            SET @Fator = CAST(ROUND(@NumeroAte / NULLIF(@NumeroDe, 0), @Casas) AS DECIMAL(18,8));
        END
        ELSE
            SELECT @MesDe = NULL, @MesAte = NULL, @Fator = CASE WHEN @Tipo = 'PERCENTUAL' THEN CAST(1 + @Percentual / 100 AS DECIMAL(18,8)) END;
        IF @Tipo <> 'PERCENTUAL' SET @Percentual = NULL;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'INCLUIR') = 0 THEN N'Você não tem permissão para reajustar tabelas de preços.'
            WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
            WHEN @Vigente IS NULL THEN N'A obra não tem tabela em vigor para reajustar: crie a primeira.'
            WHEN EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.SITUACAO = 'RASCUNHO') THEN N'A obra já tem uma tabela em rascunho: termine ou descarte antes.'
            WHEN @MesBase IS NULL THEN N'Informe o mês-base da tabela.'
            WHEN @MesBase < '2000-01-01' OR @MesBase > DATEADD(MONTH, 12, SYSDATETIME()) THEN N'Confira o mês-base: está fora do esperado.'
            WHEN @Tipo NOT IN ('INDICE', 'PERCENTUAL', 'DIGITADO') THEN N'Escolha o reajuste: por índice, por percentual ou preços digitados.'
            WHEN @Arredondamento < 0.01 THEN N'O arredondamento tem de ser de pelo menos um centavo.'
            WHEN @Tipo = 'PERCENTUAL' AND ISNULL(@Percentual, 0) = 0 THEN N'Informe o percentual do reajuste.'
            WHEN @Tipo = 'PERCENTUAL' AND @Percentual <= -100 THEN N'O percentual não pode zerar o preço.'
            WHEN @Tipo = 'INDICE' AND @IndiceCodigo IS NULL THEN N'Escolha o índice do reajuste (a ficha da obra não tem índice, ou ele está desativado).'
            WHEN @Tipo = 'INDICE' AND @MesAte <= @MesDe THEN N'O mês final do índice tem de ser depois do inicial (' + RIGHT(CONVERT(NVARCHAR(10), @MesDe, 103), 7) + N').'
            WHEN @Tipo = 'INDICE' AND (@NumeroDe IS NULL OR @NumeroAte IS NULL) THEN N'O ' + CONVERT(NVARCHAR(20), @IndiceCodigo) + N' de ' + RIGHT(CONVERT(NVARCHAR(10), CASE WHEN @NumeroDe IS NULL THEN @MesDe ELSE @MesAte END, 103), 7) + N' não está cadastrado (Cadastros › Índices).'
            WHEN @Tipo = 'DIGITADO' AND NOT EXISTS (SELECT 1 FROM @P) THEN N'Informe o preço de pelo menos uma unidade.'
            WHEN EXISTS (SELECT 1 FROM @P p GROUP BY p.ID_UNIDADE HAVING COUNT(*) > 1) THEN N'Há unidade repetida na lista de preços.'
            WHEN EXISTS (SELECT 1 FROM @P p WHERE (p.TEXTO IS NOT NULL AND ISNULL(p.PRECO, 0) <= 0)) THEN N'O preço tem de ser um valor maior que zero.'
            WHEN EXISTS (SELECT 1 FROM @P p WHERE NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = p.ID_UNIDADE AND u.ID_EMPREENDIMENTO = @IdEmpreendimento AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL))
                 THEN N'Há unidade que não é desta obra ou está desativada.'
            WHEN EXISTS (SELECT 1 FROM @P p INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = p.ID_UNIDADE WHERE u.SITUACAO IN ('VENDIDA', 'PERMUTADA')) THEN N'Unidade vendida ou permutada não entra na tabela de preços.'
            ELSE N'' END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Cálculo';
            INSERT INTO @I (ID_UNIDADE, NOME, SITUACAO, ANTES, DEPOIS, ORIGEM)
            SELECT u.ID_UNIDADE, IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO), u.SITUACAO, a.PRECO,
                   CASE WHEN x.ORIGEM = 'REAJUSTE' THEN IMOB.fn_IMOB_Preco_Arredondar(a.PRECO * @Fator, @Arredondamento) WHEN x.ORIGEM = 'DIGITADO' THEN p.PRECO ELSE a.PRECO END, x.ORIGEM
            FROM IMOB.Unidade u
            LEFT JOIN IMOB.Tabela_Preco_Item a ON a.ID_TABELA_PRECO = @Vigente AND a.ID_UNIDADE = u.ID_UNIDADE
            LEFT JOIN @P p ON p.ID_UNIDADE = u.ID_UNIDADE
            CROSS APPLY (SELECT CASE WHEN p.PRECO <> ISNULL(a.PRECO, 0) THEN 'DIGITADO' WHEN @Tipo = 'DIGITADO' OR (u.SITUACAO = 'RESERVADA' AND @ReajustaReservada = 0) THEN 'MANTIDO' ELSE 'REAJUSTE' END AS ORIGEM) x
            WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA')
              AND (a.PRECO IS NOT NULL OR p.PRECO IS NOT NULL);
            SELECT @Qtd = COUNT(*), @Antes = ISNULL(SUM(i.ANTES), 0), @Depois = ISNULL(SUM(i.DEPOIS), 0) FROM @I i;
            SET @Recusa = CASE WHEN @Qtd = 0 THEN N'Nenhuma unidade da tabela em vigor continua à venda.'
                               WHEN EXISTS (SELECT 1 FROM @I i WHERE i.DEPOIS <= 0) THEN N'O reajuste zera o preço de alguma unidade: confira o percentual e o arredondamento.' ELSE N'' END;
        END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
            RETURN;
        END;
        SET @Itens = ISNULL((SELECT i.ID_UNIDADE AS idUnidade, i.NOME AS nome, i.SITUACAO AS situacao, i.ANTES AS antes, i.DEPOIS AS depois,
                                    CAST((i.DEPOIS - i.ANTES) * 100 / NULLIF(i.ANTES, 0) AS DECIMAL(12,4)) AS variacao, i.ORIGEM AS origem
                             FROM @I i INNER JOIN IMOB.vw_IMOB_Unidade u ON u.ID_UNIDADE = i.ID_UNIDADE
                             ORDER BY u.BLOCO_ORDEM, u.BLOCO, u.PAVIMENTO, u.TIPO, TRY_CONVERT(INT, u.NUMERO), u.NUMERO FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        IF @SomenteConferir = 1
        BEGIN
            COMMIT TRANSACTION;   -- só a prévia
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia de ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidade(s). Nada foi gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Descricao = LEFT(N'Tabela de preços ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N': ' + (SELECT e.NOME FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento), 400);
        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'IMOB_TABELA_PRECO', @Descricao = @Descricao, @TabelaReferencia = N'IMOB.Empreendimento', @IdReferencia = @IdEmpreendimento, @IdLote = @IdLote OUTPUT;
        INSERT INTO IMOB.Tabela_Preco (ID_EMPREENDIMENTO, MES_BASE, ORIGEM, ID_TABELA_ANTERIOR, ID_INDICE, INDICE_MES_DE, INDICE_MES_ATE, INDICE_NUMERO_DE, INDICE_NUMERO_ATE, PERCENTUAL, FATOR, ARREDONDAMENTO, OBSERVACAO, ID_LOTE, USUARIO_CRIACAO)
        VALUES (@IdEmpreendimento, @MesBase, @Tipo, @Vigente, @IdIndice, @MesDe, @MesAte, @NumeroDe, @NumeroAte, @Percentual, @Fator, @Arredondamento, @Observacao, @IdLote, @Usuario);
        SET @IdTabela = SCOPE_IDENTITY();
        INSERT INTO IMOB.Tabela_Preco_Item (ID_TABELA_PRECO, ID_UNIDADE, PRECO, PRECO_ANTERIOR, ORIGEM_PRECO, USUARIO_CRIACAO)
        SELECT @IdTabela, i.ID_UNIDADE, i.DEPOIS, i.ANTES, i.ORIGEM, @Usuario FROM @I i ORDER BY i.ID_UNIDADE;
        INSERT INTO IMOB.Condicao (ID_TABELA_PRECO, ID_UNIDADE, OBSERVACAO, USUARIO_CRIACAO)
        SELECT @IdTabela, c.ID_UNIDADE, c.OBSERVACAO, @Usuario FROM IMOB.Condicao c
        WHERE c.ID_TABELA_PRECO = @Vigente AND (c.ID_UNIDADE IS NULL OR EXISTS (SELECT 1 FROM @I i WHERE i.ID_UNIDADE = c.ID_UNIDADE));
        INSERT INTO IMOB.Condicao_Item (ID_CONDICAO, ORDEM, TIPO, QTD_PARCELAS, PERCENTUAL, PRIMEIRO_MES, USUARIO_CRIACAO)
        SELECT n.ID_CONDICAO, ci.ORDEM, ci.TIPO, ci.QTD_PARCELAS, ci.PERCENTUAL, ci.PRIMEIRO_MES, @Usuario
        FROM IMOB.Condicao n
        INNER JOIN IMOB.Condicao c ON c.ID_TABELA_PRECO = @Vigente AND ISNULL(c.ID_UNIDADE, 0) = ISNULL(n.ID_UNIDADE, 0)
        INNER JOIN IMOB.Condicao_Item ci ON ci.ID_CONDICAO = c.ID_CONDICAO
        WHERE n.ID_TABELA_PRECO = @IdTabela;
        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Tabela de ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N' criada em rascunho, com ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidade(s). Confira e ponha em vigor.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Outra pessoa acabou de criar uma tabela em rascunho para esta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível reajustar a tabela de preços. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, @Qtd AS QTD, @Fator AS FATOR, @Antes AS TOTAL_ANTES, @Depois AS TOTAL_DEPOIS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Tabela_Preco_Vigorar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Vigorar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Põe o rascunho em vigor: a tabela que valia passa a Anterior, e as unidades vendidas,
                permutadas ou desativadas depois do rascunho saem dele. Não mexe em unidade vendida nem
                em parcela de cliente (regra 5 do desenho).
                Confere pela fn_IMOB_Tabela_Preco_Conferencia: BLOQUEIO recusa; AVISO espera a
                confirmação em @AvisosConfirmados (códigos separados por vírgula), que fica registrada.
                Permissão: APROVAR em IMOB_TABELA_PRECO.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON), como no Financeiro.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Vigorar @IdUsuario = 2, @IdTabela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Vigorar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @AvisosConfirmados NVARCHAR(1000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Vigorar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Situacao VARCHAR(10), @Obra INT, @MesBase DATE, @Avisos NVARCHAR(MAX) = N'[]', @Sairam INT = 0;
    DECLARE @Regra TABLE (CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, ORDEM INT NOT NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        BEGIN TRANSACTION;
        SELECT @Situacao = t.SITUACAO, @Obra = t.ID_EMPREENDIMENTO, @MesBase = t.MES_BASE FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;
        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'APROVAR') = 0 THEN N'Você não tem permissão para pôr tabela de preços em vigor.'
            WHEN @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Situacao <> 'RASCUNHO' THEN N'Só um rascunho pode ser posto em vigor.'
            WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_EMPREENDIMENTO = @Obra AND e.ATIVO = 1) THEN N'O empreendimento está desativado: reative-o antes.'
            ELSE N'' END;
        IF @Recusa = N''
        BEGIN
            INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM, ORDEM) SELECT c.CODIGO, c.NIVEL, c.MENSAGEM, c.ORDEM FROM IMOB.fn_IMOB_Tabela_Preco_Conferencia(@IdTabela) c WHERE c.NIVEL IN ('BLOQUEIO', 'AVISO');
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, '' AS campo FROM @Regra r ORDER BY r.ORDEM FOR JSON PATH), N'[]');
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
        END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM @Regra r WHERE NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
        BEGIN
            COMMIT TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Confira os avisos antes de pôr em vigor.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, CAST(1 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        -- saem do rascunho as que não estão mais à venda (e a condição própria delas)
        DELETE ci FROM IMOB.Condicao_Item ci INNER JOIN IMOB.Condicao c ON c.ID_CONDICAO = ci.ID_CONDICAO INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = c.ID_UNIDADE
        WHERE c.ID_TABELA_PRECO = @IdTabela AND (u.SITUACAO IN ('VENDIDA', 'PERMUTADA') OR u.ATIVO = 0);
        DELETE c FROM IMOB.Condicao c INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = c.ID_UNIDADE WHERE c.ID_TABELA_PRECO = @IdTabela AND (u.SITUACAO IN ('VENDIDA', 'PERMUTADA') OR u.ATIVO = 0);
        DELETE i FROM IMOB.Tabela_Preco_Item i INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = i.ID_UNIDADE WHERE i.ID_TABELA_PRECO = @IdTabela AND (u.SITUACAO IN ('VENDIDA', 'PERMUTADA') OR u.ATIVO = 0);
        SET @Sairam = @@ROWCOUNT;

        UPDATE t SET t.SITUACAO = 'ANTERIOR', t.DT_FIM_VIGENCIA = SYSDATETIME(), t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @Obra AND t.SITUACAO = 'VIGENTE';
        UPDATE t SET t.SITUACAO = 'VIGENTE', t.DT_VIGENCIA = SYSDATETIME(), t.USUARIO_VIGENCIA = @Usuario, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'IMOB.Tabela_Preco', @IdTabela, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', @IdUsuario, @Usuario FROM @Regra r;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Tabela de ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N' em vigor.' + CASE WHEN @Sairam > 0 THEN N' Saíram ' + CONVERT(NVARCHAR(10), @Sairam) + N' unidade(s) que não estão mais à venda.' ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível pôr a tabela em vigor. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.tg_IMOB_Tabela_Preco_Item_Trava.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[tg_IMOB_Tabela_Preco_Item_Trava]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Preço nunca é apagado nem trocado (regra 4 do desenho I1): só o rascunho muda.
                As procedures já recusam antes; isto protege de script e de rotina nova.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [IMOB].[tg_IMOB_Tabela_Preco_Item_Trava]
ON [IMOB].[Tabela_Preco_Item]
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM (SELECT i.ID_TABELA_PRECO AS ID FROM inserted i UNION SELECT d.ID_TABELA_PRECO FROM deleted d) x
               INNER JOIN IMOB.Tabela_Preco t ON t.ID_TABELA_PRECO = x.ID
               WHERE t.SITUACAO <> 'RASCUNHO')
        THROW 50001, N'A tabela de preços já valeu ou foi cancelada: preço e condição não mudam. Crie outra tabela.', 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.tg_IMOB_Condicao_Trava.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[tg_IMOB_Condicao_Trava]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : A condição de uma tabela que já valeu não muda: só a do rascunho.
                As procedures já recusam antes; isto protege de script e de rotina nova.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [IMOB].[tg_IMOB_Condicao_Trava]
ON [IMOB].[Condicao]
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM (SELECT i.ID_TABELA_PRECO AS ID FROM inserted i UNION SELECT d.ID_TABELA_PRECO FROM deleted d) x
               INNER JOIN IMOB.Tabela_Preco t ON t.ID_TABELA_PRECO = x.ID
               WHERE t.SITUACAO <> 'RASCUNHO')
        THROW 50001, N'A tabela de preços já valeu ou foi cancelada: preço e condição não mudam. Crie outra tabela.', 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.tg_IMOB_Condicao_Item_Trava.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[tg_IMOB_Condicao_Item_Trava]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : As partes da condição de uma tabela que já valeu não mudam: só as do rascunho.
                As procedures já recusam antes; isto protege de script e de rotina nova.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [IMOB].[tg_IMOB_Condicao_Item_Trava]
ON [IMOB].[Condicao_Item]
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM (SELECT i.ID_CONDICAO AS ID FROM inserted i UNION SELECT d.ID_CONDICAO FROM deleted d) x
               INNER JOIN IMOB.Condicao c ON c.ID_CONDICAO = x.ID INNER JOIN IMOB.Tabela_Preco t ON t.ID_TABELA_PRECO = c.ID_TABELA_PRECO
               WHERE t.SITUACAO <> 'RASCUNHO')
        THROW 50001, N'A tabela de preços já valeu ou foi cancelada: preço e condição não mudam. Crie outra tabela.', 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Registro_Conflito_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Registro_Conflito_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : PF2 (pente fino da 3.6): dois usuários no mesmo registro. A ficha
                manda a data da última alteração que ela leu (cabeçalho
                X-Registro-Lido); se o registro mudou depois disso, devolve
                CONFLITO = 1 com quem mudou e quando, e a tela pergunta antes de
                gravar por cima. Só consulta. Chamada pela API
                (Infra/ConflitoMiddleware.cs) antes da gravação.
                @Registro: LANCAMENTO, OCORRENCIA, PARCEIRO, EMPRESA, CENTRO,
                CONTA, PLANO_1, PLANO_2 ou PLANO_3 (nível do plano de contas),
                EMPREENDIMENTO, UNIDADE, VAGA ou TABELA_PRECO.
                @Lido: DT_ALTERACAO lida (sem alteração = DT_CRIACAO).
                Registro não encontrado ou nome desconhecido: CONFLITO = 0 (quem
                grava dá a resposta certa).
                Devolve 1 linha: CONFLITO, MENSAGEM.
  Changelog:
    v1.0 (24/12/2026) - Criação (PF2).
    v1.1 (25/12/2026) - I2: EMPREENDIMENTO, UNIDADE e VAGA.
    v1.2 (26/12/2026) - I4a: TABELA_PRECO.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Registro_Conflito_Obter @Registro = 'PARCEIRO', @IdRegistro = 1689, @Lido = '2026-01-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Registro_Conflito_Obter]
    @Registro    VARCHAR(20),
    @IdRegistro  BIGINT,
    @Lido        DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Atual   DATETIME2(0);
    DECLARE @Login   NVARCHAR(100);
    DECLARE @Quem    NVARCHAR(150);

    IF @Registro = 'LANCAMENTO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM FIN.Lancamento t WHERE t.ID_LANCAMENTO = @IdRegistro;
    ELSE IF @Registro = 'OCORRENCIA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM FIN.Ocorrencia t WHERE t.ID_OCORRENCIA = @IdRegistro;
    ELSE IF @Registro = 'PARCEIRO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Pessoa t WHERE t.ID_PESSOA = @IdRegistro;
    ELSE IF @Registro = 'EMPRESA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Empresa t WHERE t.ID_EMPRESA = @IdRegistro;
    ELSE IF @Registro = 'CENTRO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Centro_Custo t WHERE t.ID_CENTRO_CUSTO = @IdRegistro;
    ELSE IF @Registro = 'CONTA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM BANCO.Conta t WHERE t.ID_CONTA = @IdRegistro;
    ELSE IF @Registro = 'PLANO_1'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Grupo t WHERE t.ID_PLANO_GRUPO = @IdRegistro;
    ELSE IF @Registro = 'PLANO_2'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Subgrupo t WHERE t.ID_PLANO_SUBGRUPO = @IdRegistro;
    ELSE IF @Registro = 'PLANO_3'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Conta t WHERE t.ID_PLANO_CONTA = @IdRegistro;
    ELSE IF @Registro = 'EMPREENDIMENTO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Empreendimento t WHERE t.ID_EMPREENDIMENTO = @IdRegistro;
    ELSE IF @Registro = 'UNIDADE'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Unidade t WHERE t.ID_UNIDADE = @IdRegistro;
    ELSE IF @Registro = 'VAGA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Vaga t WHERE t.ID_VAGA = @IdRegistro;
    ELSE IF @Registro = 'TABELA_PRECO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdRegistro;

    SELECT @Quem = u.NOME FROM SIS.Usuario u WHERE u.LOGIN = @Login;

    SELECT CAST(CASE WHEN @Atual > @Lido THEN 1 ELSE 0 END AS BIT) AS CONFLITO,
           CAST(CASE WHEN @Atual > @Lido
                     THEN N'Depois que você abriu esta ficha, ela foi alterada por ' + COALESCE(@Quem, @Login, N'outra pessoa') + N' em ' + FORMAT(@Atual, 'dd/MM/yyyy') + N' às ' + FORMAT(@Atual, 'HH:mm')
                          + N'. Se você gravar por cima, as mudanças feitas nesse meio tempo podem se perder.'
                     ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/Carga_IMOB_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do IMOB
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas do módulo Imóveis. A
                IMOB.Unidade_Situacao já é um histórico: não é auditada.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
    v1.1 (26/12/2026) - I4a: tabela de preços e condição de pagamento.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Empreendimento', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Bloco', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Unidade', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Vaga', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Tabela_Preco', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Tabela_Preco_Item', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Condicao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Condicao_Item', @Criar = 1;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.rl_sistemacmj_api.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : papel [rl_sistemacmj_api]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Papel do banco usado pelo login da API e do serviço do
                sistema (CLAUDE.md seção 2): só EXECUTA procedures e
                functions dos schemas do sistema; não lê nem grava tabela
                direto (as procedures fazem isso por encadeamento de dono).
                Proteções a mais:
                  - DENY de INSERT/UPDATE/DELETE em SIS.Auditoria (além da
                    trigger de proteção);
                  - DENY de EXECUTE no gerador de triggers (só instalação);
                  - DENY de EXECUTE no registro de atualização (só o atualizar.cmd);
                  - DENY de EXECUTE nas procedures internas da lixeira e do
                    desfazer (só chamadas por dentro, pelas procedures das
                    telas, com EXECUTE AS OWNER).
                O login e o usuário do banco (ex.: sistemacmj_api) são
                criados na instalação do servidor (instalador / MASTER), que
                também coloca o usuário neste papel: a senha nunca fica em
                arquivo do projeto.
                Idempotente: pode rodar de novo.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (22/11/2026) - DENY em SIS_Atualizacao_Registrar (etapa 03h).
    v1.2 (22/11/2026) - Etapa 04b (P20): DENY nas procedures internas da
                        lixeira e do desfazer.
    v1.3 (25/11/2026) - Etapa 04f: DENY na trava própria do lançamento
                        (FIN_Lancamento_Trava_Conferir).
    v1.4 (30/11/2026) - Etapa 04i2a: DENY no motor da conciliação automática
                        (BANCO_Conciliacao_Auto_Aplicar).
    v1.5 (25/12/2026) - I2: DENY na trava própria das unidades e vagas.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF DATABASE_PRINCIPAL_ID(N'rl_sistemacmj_api') IS NULL
    CREATE ROLE [rl_sistemacmj_api] AUTHORIZATION [dbo];
GO

DECLARE @Sql NVARCHAR(MAX) = N'';

SELECT @Sql = @Sql + N'GRANT EXECUTE ON SCHEMA::' + QUOTENAME(s.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.schemas s
WHERE s.name IN (N'SIS', N'CAD', N'BANCO', N'IMOB', N'VENDA', N'FIN', N'COBR', N'OBRA', N'GER', N'COMP');

EXEC sys.sp_executesql @Sql;
GO

DENY INSERT, UPDATE, DELETE ON [SIS].[Auditoria] TO [rl_sistemacmj_api];
DENY EXECUTE ON [SIS].[SIS_Auditoria_Trigger_Gerar] TO [rl_sistemacmj_api];
IF OBJECT_ID(N'[SIS].[SIS_Atualizacao_Registrar]', N'P') IS NOT NULL
    DENY EXECUTE ON [SIS].[SIS_Atualizacao_Registrar] TO [rl_sistemacmj_api];
GO

DECLARE @Internas NVARCHAR(MAX) = N'';
SELECT @Internas = @Internas + N'DENY EXECUTE ON ' + QUOTENAME(OBJECT_SCHEMA_NAME(o.object_id)) + N'.' + QUOTENAME(o.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.objects o
WHERE o.type = 'P'
  AND o.object_id IN (OBJECT_ID(N'[SIS].[SIS_Lixeira_Marcar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Apagar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Referencias]'),
                      OBJECT_ID(N'[SIS].[SIS_Tabela_Trava_Conferir]'), OBJECT_ID(N'[SIS].[SIS_Historico_Desfazer_Montar]'),
                      OBJECT_ID(N'[FIN].[FIN_Lancamento_Trava_Conferir]'), OBJECT_ID(N'[BANCO].[BANCO_Conciliacao_Auto_Aplicar]'),
                      OBJECT_ID(N'[IMOB].[IMOB_Unidade_Trava_Conferir]'));
EXEC sys.sp_executesql @Internas;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/Carga_IMOB_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga das telas do módulo Imóveis em [SIS].[Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Telas do módulo IMOB e as ações de cada uma. Nascem desligadas; as páginas são
                feitas na I3a (empreendimentos) e na I3b (unidades e vagas). Idempotente.
                SITUACAO (só em Unidades): mudar a situação da unidade, com motivo; nasce só dos
                administradores (regra 9 do desenho).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
    v1.1 (26/12/2026) - I4a: IMOB_TABELA_PRECO (página na I4b). Pôr em vigor = APROVAR;
                        descartar o rascunho = CANCELAR. Sem EXCLUIR: preço não se apaga.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'IMOB_EMPREENDIMENTO', N'Empreendimentos', 'TELA', 'imob/empreendimentos.html', 10, 0, 0, 'IMOB.Empreendimento,IMOB.Bloco'
FROM SIS.Modulo m
WHERE m.CODIGO = 'IMOB'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'IMOB_EMPREENDIMENTO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXCLUIR'), ('DESFAZER'), ('EXPORTAR'), ('IMPRIMIR'), ('ENVIAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'IMOB_EMPREENDIMENTO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'IMOB_UNIDADE', N'Unidades', 'TELA', 'imob/unidades.html', 20, 0, 0, 'IMOB.Unidade,IMOB.Vaga,IMOB.Unidade_Situacao'
FROM SIS.Modulo m
WHERE m.CODIGO = 'IMOB'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'IMOB_UNIDADE');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXCLUIR'), ('DESFAZER'), ('EXPORTAR'), ('IMPRIMIR'), ('ENVIAR'), ('SITUACAO')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'IMOB_UNIDADE'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'IMOB_TABELA_PRECO', N'Tabela de preços', 'TELA', 'imob/tabelas-preco.html', 30, 0, 0, 'IMOB.Tabela_Preco,IMOB.Tabela_Preco_Item,IMOB.Condicao,IMOB.Condicao_Item'
FROM SIS.Modulo m
WHERE m.CODIGO = 'IMOB'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'IMOB_TABELA_PRECO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('APROVAR'), ('CANCELAR'), ('EXPORTAR'), ('IMPRIMIR'), ('ENVIAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'IMOB_TABELA_PRECO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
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
    P25a (24/12/2026) - FIN_CONFERENCIA = FIN-0017.
    P09a (24/12/2026) - FIN_CREDITO = FIN-0018.
    v1.6 (22/12/2026) - B1a: COBR_BOLETO = COB-0001 e COBR_CONVENIO = COB-0002.
    v1.7 (25/12/2026) - I2: IMOB_EMPREENDIMENTO = IMB-0001 e IMOB_UNIDADE = IMB-0003.
    v1.8 (25/12/2026) - I3a: ficha do empreendimento = IMB-0002.
    v1.9 (26/12/2026) - I3b: ficha da unidade = IMB-0004.
    v2.0 (26/12/2026) - I4a: IMOB_TABELA_PRECO = IMB-0005.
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
        -- Imóveis (IMB-0002 e IMB-0004: fichas da obra e da unidade, nas I3a e I3b)
        ('IMOB_EMPREENDIMENTO', 'IMB-0001'),
        ('IMOB_UNIDADE',        'IMB-0003'),
        ('IMOB_TABELA_PRECO',   'IMB-0005'),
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
        ('FIN_CONFERENCIA',     'FIN-0017'),
        ('FIN_CREDITO',         'FIN-0018'),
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
        ('IMOB',  'IMB-0002', N'Ficha do empreendimento',    'imob/empreendimento.html', 'IMOB_EMPREENDIMENTO'),
        ('IMOB',  'IMB-0004', N'Ficha da unidade',           'imob/unidade.html',     'IMOB_UNIDADE'),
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
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tabela_Config.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Tabela_Config] e do grupo de e-mail da lixeira
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Configuração do desfazer e da lixeira por tabela (P20,
                docs/requisitos/Lixeira_Desfazer.md). Inclui o que falta e
                acerta a parte técnica (filhas, campos, descrição) das que já
                existem; o prazo próprio (DIAS_GUARDA) é da CMJ e nunca é
                mudado por aqui.
                Grupo de e-mail LIXEIRA_AVISO (aviso do que será apagado):
                nasce com o e-mail interno do sistema; a CMJ ajusta na tela
                Grupos de e-mail.
                Idempotente.
  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04b).
    v1.1 (25/11/2026) - Etapa 04d: CAD.Pessoa_Tipo (filha da Pessoa) e CAD.Parceiro_Tipo.
    v1.2 (25/11/2026) - Etapa 04f: FIN.Lancamento (lixeira, parcelas vão junto,
                        trava própria FIN_Lancamento_Trava_Conferir: só manual,
                        sem baixa, mês fechado de conta contábil) e FIN.Parcela
                        (desfazer; inclusão de parcela não é desfeita).
                        PROC_VALIDAR entra também pela carga.
    v1.3 (26/11/2026) - Etapa 04f2c (P27): FIN.Lancamento_Pendencia (filha
                        do lançamento) e FIN.Pendencia_Tipo (lixeira).
    v1.4 (05/12/2026) - P01b: SIS.Feriado (histórico e desfazer; sem lixeira:
                        feriado se desativa).
    v1.5 (05/12/2026) - P02a: FIN.Ocorrencia (histórico e desfazer; sem
                        lixeira: a ocorrência se encerra).
    v1.6 (06/12/2026) - P33a1: CAD.Indice, CAD.Indice_Valor e
                        FIN.Parcela_Reajuste (histórico e desfazer).
    v1.7 (21/12/2026) - P49: BANCO.Conta não desfaz SALDO_INICIAL nem
                        DT_SALDO_INICIAL pelo histórico (só pelo botão Corrigir
                        saldo inicial, que confere fechamentos e pede motivo).
    v1.8 (24/12/2026) - P53: SIS.Grupo_Email com os endereços no histórico (sem
                        desfazer: muda-se pela tela Grupos de e-mail).
    v1.9 (25/12/2026) - I2: IMOB.Empreendimento, Bloco, Unidade e Vaga (lixeira,
                        histórico e desfazer; a situação da unidade e a
                        ligação da vaga só mudam pelas telas).
    v2.0 (26/12/2026) - I4a: tabela de preços e condição de pagamento (só
                        histórico: preço não se desfaz nem se apaga, cria-se
                        outra tabela).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaConfig;

SELECT v.TABELA, v.DESFAZER, v.LIXEIRA, v.BLOQUEADOS, v.UNICOS, v.FILHAS, v.INCLUSAO, v.EXCLUSAO, v.DESCRICAO
INTO #CargaConfig
FROM (VALUES
        (CAST(N'CAD.Pessoa' AS NVARCHAR(256)), CAST(1 AS BIT), CAST(1 AS BIT), CAST(N'' AS NVARCHAR(1000)), CAST(N'CPF_CNPJ' AS NVARCHAR(400)),
         CAST(N'CAD.Pessoa_Contato.ID_PESSOA,CAD.Pessoa_Vinculo.ID_PESSOA,CAD.Pessoa_Dado_Bancario.ID_PESSOA,CAD.Pessoa_Tipo.ID_PESSOA' AS NVARCHAR(1000)),
         CAST('LIXEIRA' AS VARCHAR(10)), CAST('RECUSAR' AS VARCHAR(10)),
         CAST(N't.NOME + CASE WHEN t.CPF_CNPJ <> '''' THEN N'' ('' + CONVERT(NVARCHAR(20), t.CPF_CNPJ) + N'')'' ELSE N'''' END' AS NVARCHAR(1000))),
        (N'CAD.Pessoa_Contato',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(20), t.TIPO) + N'': '' + t.VALOR'),
        (N'CAD.Pessoa_Tipo',          1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Tipo '' + CAST(t.ID_PARCEIRO_TIPO AS NVARCHAR(10))'),
        (N'CAD.Parceiro_Tipo',        1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Pessoa_Vinculo',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Vínculo '' + CONVERT(NVARCHAR(30), t.TIPO)'),
        (N'CAD.Pessoa_Dado_Bancario', 1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Conta '' + CONVERT(NVARCHAR(20), t.AGENCIA) + N'' / '' + CONVERT(NVARCHAR(30), t.CONTA)'),
        (N'CAD.Empresa',              1, 1, N'', N'CNPJ', N'', 'LIXEIRA', 'RECUSAR', N't.RAZAO_SOCIAL'),
        (N'CAD.Centro_Custo',         1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N'CONVERT(NVARCHAR(30), t.CODIGO) + N'' - '' + t.DESCRICAO'),
        (N'CAD.Plano_Grupo',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Subgrupo',       1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Conta',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Conta',              1, 1, N'SALDO_INICIAL,DT_SALDO_INICIAL', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Banco',              1, 0, N'', N'', N'', 'RECUSAR', 'RECUSAR', N'CONVERT(NVARCHAR(10), t.CODIGO) + N'' - '' + t.NOME'),
        (N'SIS.Usuario',              1, 0, N'SENHA_HASH,SENHA_SALT,SENHA_ITERACOES,SENHA_ALGORITMO,DT_SENHA,TROCAR_SENHA,TENTATIVAS_ERRADAS,DT_ULTIMO_LOGIN,BLOQUEADO,DT_BLOQUEIO,INTERNO',
         N'', N'SIS.Usuario_Permissao.ID_USUARIO', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(100), t.LOGIN) + N'' - '' + t.NOME'),
        (N'SIS.Usuario_Permissao',    1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'SIS.Perfil',               1, 0, N'NIVEL_ADMIN', N'', N'SIS.Perfil_Permissao.ID_PERFIL', 'DESATIVAR', 'RECUSAR', N't.NOME'),
        (N'SIS.Perfil_Permissao',     1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'FIN.Lancamento',           1, 1, N'TIPO,ORIGEM,ID_ORIGEM,ID_LOTE,CODIGO_ACCESS,ORIGEM_ACCESS,ID_PEDIDO_COMPRA', N'', N'FIN.Parcela.ID_LANCAMENTO,FIN.Lancamento_Pendencia.ID_LANCAMENTO', 'LIXEIRA', 'RECUSAR',
         N'CASE t.TIPO WHEN ''P'' THEN N''A pagar '' ELSE N''A receber '' END + CASE WHEN t.DOCUMENTO <> N'''' THEN N''doc. '' + t.DOCUMENTO + N'' - '' ELSE N'''' END + t.HISTORICO + N'' ('' + CONVERT(NVARCHAR(30), t.VALOR_TOTAL) + N'')'''),
        (N'FIN.Parcela',              1, 0, N'VALOR_BAIXADO,SITUACAO,ID_LANCAMENTO,CODIGO_ACCESS,ID_LOTE', N'', N'', 'RECUSAR', 'RECUSAR',
         N'N''Parcela '' + CONVERT(NVARCHAR(5), t.NUMERO) + N''/'' + CONVERT(NVARCHAR(5), t.QTD_PARCELAS) + N'' venc. '' + CONVERT(NVARCHAR(10), t.DT_VENCIMENTO, 103)')
        ,(N'FIN.Lancamento_Pendencia', 1, 0, N'ID_LANCAMENTO,ORIGEM', N'', N'', 'DESATIVAR', 'RECUSAR',
         N'N''Pendência '' + CASE t.SITUACAO WHEN ''RESOLVIDA'' THEN N''resolvida'' ELSE N''aberta'' END + N'' (tipo '' + CAST(t.ID_PENDENCIA_TIPO AS NVARCHAR(10)) + N'')'''),
        (N'FIN.Pendencia_Tipo',       1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'SIS.Feriado',              1, 0, N'SISTEMA,CODIGO', N'', N'', 'DESATIVAR', 'RECUSAR', N't.DESCRICAO'),
        (N'FIN.Ocorrencia',           1, 0, N'TIPO,FREQUENCIA,COMPETENCIA_INICIO,ULTIMA_COMPETENCIA,QTD_GERADAS,CODIGO_ACCESS', N'', N'', 'RECUSAR', 'RECUSAR',
         N'CASE t.TIPO WHEN ''P'' THEN N''A pagar: '' ELSE N''A receber: '' END + t.DESCRICAO'),
        (N'CAD.Indice',               1, 0, N'CODIGO,SISTEMA', N'CODIGO', N'', 'RECUSAR', 'RECUSAR', N'CONVERT(NVARCHAR(20), t.CODIGO) + N'' - '' + t.NOME'),
        (N'CAD.Indice_Valor',         1, 0, N'ID_INDICE,MES', N'', N'', 'RECUSAR', 'RECUSAR', N'N''Índice de '' + RIGHT(CONVERT(NVARCHAR(10), t.MES, 103), 7)'),
        (N'FIN.Parcela_Reajuste',     1, 0, N'ID_PARCELA,GRUPO_ACCESS', N'', N'', 'RECUSAR', 'RECUSAR', N'N''Reajuste da parcela '' + CONVERT(NVARCHAR(20), t.ID_PARCELA)'),
        (N'SIS.Grupo_Email',          0, 0, N'CODIGO', N'CODIGO', N'SIS.Grupo_Email_Destinatario.ID_GRUPO_EMAIL', 'RECUSAR', 'RECUSAR', N't.NOME'),
        (N'IMOB.Empreendimento',      1, 1, N'ID_CENTRO_CUSTO,SITUACAO', N'', N'IMOB.Bloco.ID_EMPREENDIMENTO', 'LIXEIRA', 'RECUSAR', N't.NOME'),
        (N'IMOB.Bloco',               1, 1, N'ID_EMPREENDIMENTO', N'', N'', 'LIXEIRA', 'RECUSAR', N't.NOME'),
        (N'IMOB.Unidade',             1, 1, N'ID_EMPREENDIMENTO,SITUACAO,ID_LOTE,CODIGO_ACCESS', N'', N'IMOB.Unidade_Situacao.ID_UNIDADE', 'LIXEIRA', 'RECUSAR', N'IMOB.fn_IMOB_Unidade_Nome(t.TIPO, t.NUMERO)'),
        (N'IMOB.Vaga',                1, 1, N'ID_EMPREENDIMENTO,ID_UNIDADE,ID_LOTE', N'', N'', 'LIXEIRA', 'RECUSAR', N'N''Vaga '' + CONVERT(NVARCHAR(10), t.NUMERO)'),
        (N'IMOB.Tabela_Preco',        0, 0, N'', N'', N'IMOB.Tabela_Preco_Item.ID_TABELA_PRECO,IMOB.Condicao.ID_TABELA_PRECO', 'RECUSAR', 'RECUSAR', N'N''Tabela de preços '' + RIGHT(CONVERT(NVARCHAR(10), t.MES_BASE, 103), 7)'),
        (N'IMOB.Tabela_Preco_Item',   0, 0, N'', N'', N'', 'RECUSAR', 'RECUSAR', N'N''Preço da unidade '' + CONVERT(NVARCHAR(10), t.ID_UNIDADE)'),
        (N'IMOB.Condicao',            0, 0, N'', N'', N'IMOB.Condicao_Item.ID_CONDICAO', 'RECUSAR', 'RECUSAR', N'N''Condição de pagamento'''),
        (N'IMOB.Condicao_Item',       0, 0, N'', N'', N'', 'RECUSAR', 'RECUSAR', N'IMOB.fn_IMOB_Condicao_Tipo_Nome(t.TIPO)')
     ) v (TABELA, DESFAZER, LIXEIRA, BLOQUEADOS, UNICOS, FILHAS, INCLUSAO, EXCLUSAO, DESCRICAO);

INSERT INTO SIS.Tabela_Config (TABELA, PERMITE_DESFAZER, PERMITE_LIXEIRA, CAMPOS_BLOQUEADOS, CAMPOS_UNICOS, TABELAS_FILHAS, DESFAZER_INCLUSAO, DESFAZER_EXCLUSAO, DESCRICAO_SQL, USUARIO_CRIACAO)
SELECT c.TABELA, c.DESFAZER, c.LIXEIRA, c.BLOQUEADOS, c.UNICOS, c.FILHAS, c.INCLUSAO, c.EXCLUSAO, c.DESCRICAO, N'instalacao'
FROM #CargaConfig c
WHERE OBJECT_ID(c.TABELA, N'U') IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM SIS.Tabela_Config t WHERE t.TABELA = c.TABELA);

UPDATE t
   SET t.PERMITE_DESFAZER = c.DESFAZER, t.PERMITE_LIXEIRA = c.LIXEIRA, t.CAMPOS_BLOQUEADOS = c.BLOQUEADOS, t.CAMPOS_UNICOS = c.UNICOS,
       t.TABELAS_FILHAS = c.FILHAS, t.DESFAZER_INCLUSAO = c.INCLUSAO, t.DESFAZER_EXCLUSAO = c.EXCLUSAO, t.DESCRICAO_SQL = c.DESCRICAO,
       t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN #CargaConfig c ON c.TABELA = t.TABELA
WHERE t.PERMITE_DESFAZER <> c.DESFAZER OR t.PERMITE_LIXEIRA <> c.LIXEIRA OR t.CAMPOS_BLOQUEADOS <> c.BLOQUEADOS OR t.CAMPOS_UNICOS <> c.UNICOS
   OR t.TABELAS_FILHAS <> c.FILHAS OR t.DESFAZER_INCLUSAO <> c.INCLUSAO OR t.DESFAZER_EXCLUSAO <> c.EXCLUSAO OR t.DESCRICAO_SQL <> c.DESCRICAO;

UPDATE t
   SET t.PROC_VALIDAR = v.PROC_VALIDAR, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN (VALUES (CAST(N'FIN.Lancamento' AS NVARCHAR(256)), CAST(N'FIN.FIN_Lancamento_Trava_Conferir' AS NVARCHAR(256))),
                   (N'FIN.Parcela', N'FIN.FIN_Lancamento_Trava_Conferir'),
                   (N'IMOB.Unidade', N'IMOB.IMOB_Unidade_Trava_Conferir'), (N'IMOB.Vaga', N'IMOB.IMOB_Unidade_Trava_Conferir')) v (TABELA, PROC_VALIDAR) ON v.TABELA = t.TABELA
WHERE t.PROC_VALIDAR <> v.PROC_VALIDAR;

DROP TABLE IF EXISTS #CargaConfig;
GO

INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'LIXEIRA_AVISO', N'Aviso da lixeira', N'Recebem o aviso diário do que será apagado de vez da lixeira (Sistema › Lixeira).', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'LIXEIRA_AVISO');

INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
SELECT g.ID_GRUPO_EMAIL, N'construtora.m.judice@gmail.com', N'Administração do sistema', N'instalacao'
FROM SIS.Grupo_Email g
WHERE g.CODIGO = 'LIXEIRA_AVISO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email_Destinatario d WHERE d.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL);
GO

-- P25a: grupo que recebe a conferência diária dos lançamentos (só a administração; a CMJ ajusta na tela Grupos de e-mail)
INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'CONFERENCIA_DIARIA', N'Conferência diária', N'Recebem os casos novos da conferência diária dos lançamentos (Financeiro › Conferência diária).', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'CONFERENCIA_DIARIA');

IF @@ROWCOUNT = 1   -- só quando o grupo nasce: endereço retirado depois não volta
    INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
    SELECT g.ID_GRUPO_EMAIL, N'construtora.m.judice@gmail.com', N'Administração do sistema', N'instalacao'
    FROM SIS.Grupo_Email g
    WHERE g.CODIGO = 'CONFERENCIA_DIARIA';
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/Carga_IMOB_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros do módulo Imóveis em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Só insere o que falta (regra 39): nunca sobrescreve o valor que a CMJ alterou.
                Parâmetro NOVO: pôr também o número no fim da Carga_SIS_Parametro_Numero.sql
                (P50), no mesmo pacote.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
    v1.1 (26/12/2026) - I4a: tabela de preços (nº 238 a 241).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;
SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('IMOB_SEM_REGISTRO' AS VARCHAR(60)), CAST(N'AVISO' AS NVARCHAR(4000)), CAST('TEXTO' AS VARCHAR(10)),
         CAST(N'Imóveis: pôr a obra à venda sem o número do registro da incorporação no cartório. AVISO = avisa e deixa confirmar; BLOQUEIO = não deixa; NAO = não confere.' AS NVARCHAR(400)), 1, CAST(N'AVISO;BLOQUEIO;NAO' AS NVARCHAR(400))),
        ('IMOB_FRACAO_TOLERANCIA', N'0.20', 'DECIMAL',
         N'Imóveis: diferença aceita, em pontos percentuais, entre a soma das frações ideais da obra e 100% (o contrato arredonda cada uma em 2 casas).', 1, N''),
        ('IMOB_AREA_TOLERANCIA', N'0.05', 'DECIMAL',
         N'Imóveis: diferença aceita, em m², entre a área total da unidade e a soma das partes.', 1, N''),
        ('IMOB_LOTE_MAX', N'300', 'INTEIRO',
         N'Imóveis: máximo de unidades ou de vagas incluídas de uma vez. Protege contra erro de digitação.', 1, N''),
        ('IMOB_PRECO_ARREDONDAMENTO', N'0.01', 'DECIMAL',
         N'Imóveis: arredondamento do preço reajustado, em R$, para o múltiplo mais próximo. 0.01 = centavos; 100 = de cem em cem reais. Dá para mudar em cada reajuste.', 1, N''),
        ('IMOB_PRECO_VARIACAO_MAX', N'20', 'DECIMAL',
         N'Imóveis: variação do preço, em %, sobre a tabela em vigor, acima da qual o sistema avisa antes de pôr a tabela nova em vigor. Protege contra erro de digitação. 0 = não avisa.', 1, N''),
        ('IMOB_REAJUSTE_RESERVADA', N'N', 'SN',
         N'Imóveis: S = o reajuste da tabela de preços também muda o preço da unidade reservada; N = ela mantém o preço da reserva.', 1, N''),
        ('IMOB_TABELA_SEM_PRECO', N'AVISO', 'TEXTO',
         N'Imóveis: pôr em vigor uma tabela de preços com unidade à venda sem preço. AVISO = avisa e deixa confirmar; BLOQUEIO = não deixa; NAO = não confere.', 1, N'AVISO;BLOQUEIO;NAO')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'IMOB'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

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
    v1.3 (22/12/2026) - P37 e P38: 191 a 193.
    v1.4 (22/12/2026) - P29a (recibo): 194 a 196.
    v1.5 (22/12/2026) - P29d (recibo por e-mail): 197 e 198.
    v1.6 (22/12/2026) - B2b (boleto): 199 (COBR_BOLETO_AVISO_GOLPE).
    v1.7 (22/12/2026) - B2c (boleto): 200 (COBR_BOLETO_PDF_MAX).
    v1.8 (23/12/2026) - B3c (boleto): 201 (COBR_REMESSA_HORA_LIMITE).
    v1.9 (23/12/2026) - B4d2a (boleto, conciliação): 202 (BANCO_CONCILIA_SOMA_MAX).
    v2.0 (23/12/2026) - R27c: 203 (FIN_REAJUSTE_CONTAS_VENDA).
    v2.1 (23/12/2026) - B6a (e-mail do boleto): 204 a 208.
    v2.2 (23/12/2026) - B7a (API do Sicredi): 209 a 213.
    v2.3 (24/12/2026) - B7c1 (214) e B7e (215 a 218).
    v2.4 (24/12/2026) - B7g: 214 aposentado; 219 (ROTINA_HISTORICO_DIAS).
    v2.5 (25/12/2026) - Cópia dos anexos: 233 (BACKUP_ANEXOS).
    v2.6 (25/12/2026) - I2 (Imóveis): 234 a 237.
    v2.7 (26/12/2026) - I4a (tabela de preços): 238 a 241.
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
        ('FIN_ARQ_MORTO_MAX_RETORNAR', 190),
        ('FIN_PEND_SEM_NF_DIAS', 191),
        ('FIN_DOCS_VALIDADE_DIAS', 192),
        ('FIN_DOCS_AVISO_GRUPO', 193),
        ('FIN_RECIBO_RESSALVA', 194),
        ('FIN_RECIBO_CHEQUE_TEXTO', 195),
        ('FIN_RECIBO_ASSINANTE', 196),
        ('FIN_RECIBO_EMAIL_ASSUNTO', 197),
        ('FIN_RECIBO_EMAIL_TEXTO', 198),
        ('COBR_BOLETO_AVISO_GOLPE', 199),
        ('COBR_BOLETO_PDF_MAX', 200),
        ('COBR_REMESSA_HORA_LIMITE', 201),
        ('BANCO_CONCILIA_SOMA_MAX', 202),
        ('FIN_REAJUSTE_CONTAS_VENDA', 203),
        ('COBR_EMAIL_ASSUNTO', 204),
        ('COBR_EMAIL_TEXTO', 205),
        ('COBR_EMAIL_VENCIDO_ASSUNTO', 206),
        ('COBR_EMAIL_VENCIDO_TEXTO', 207),
        ('COBR_BOLETO_INSTRUCAO', 208),
        ('COBR_API_LIGADA', 209),
        ('COBR_API_TENTATIVAS_MAX', 210),
        ('COBR_API_FALHAS_AVISO', 211),
        ('COBR_API_MINUTOS_PRESO', 212),
        ('COBR_API_AVISO_GRUPO', 213),
        ('COBR_API_QRCODE_DIAS', 214),   -- aposentado em 24/12/2026 (B7g2), nunca chegou à CMJ
        ('COBR_API_PAGOS_MINUTOS', 215),
        ('COBR_API_PAGOS_INICIO', 216),
        ('COBR_API_PAGOS_FIM', 217),
        ('COBR_API_PAGOS_DIAS', 218),
        ('ROTINA_HISTORICO_DIAS', 219),
        ('FIN_CONF_A_PARTIR_DE', 220),
        ('FIN_CONF_AVISO_GRUPO', 221),
        ('FIN_CONF_DATA_FUTURA', 222),
        ('FIN_CONF_PAGTO_REPETIDO', 223),
        ('FIN_CONF_TRANSF_DOBRO', 224),
        ('FIN_CONF_CONTA_REPETIDA', 225),
        ('FIN_CONF_SEM_MOVIMENTO', 226),
        ('FIN_CONF_VENC_EMISSAO', 227),
        ('FIN_CONF_VENC_ANOS', 228),
        ('FIN_CONF_TOTAIS', 229),
        ('FIN_CREDITO_CLIENTE', 230),
        ('FIN_RENEGOCIACAO', 231),
        ('FIN_RENEGOCIACAO_MAX_PARCELAS', 232),
        ('BACKUP_ANEXOS', 233),
        ('IMOB_SEM_REGISTRO', 234),
        ('IMOB_FRACAO_TOLERANCIA', 235),
        ('IMOB_AREA_TOLERANCIA', 236),
        ('IMOB_LOTE_MAX', 237),
        ('IMOB_PRECO_ARREDONDAMENTO', 238),
        ('IMOB_PRECO_VARIACAO_MAX', 239),
        ('IMOB_REAJUSTE_RESERVADA', 240),
        ('IMOB_TABELA_SEM_PRECO', 241)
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
    v1.18 (25/12/2026) - I2: IMB-0001 (Empreendimentos) e IMB-0003 (Unidades).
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
        ('FIN-0003', 'FIN_CREDITO_CLIENTE FIN_RENEGOCIACAO COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'FIN_CREDITO_CLIENTE FIN_RENEGOCIACAO FIN_RENEGOCIACAO_MAX_PARCELAS CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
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
        ('FIN-0017', 'FIN_CONF_A_PARTIR_DE FIN_CONF_AVISO_GRUPO FIN_CONF_DATA_FUTURA FIN_CONF_PAGTO_REPETIDO FIN_CONF_TRANSF_DOBRO FIN_CONF_CONTA_REPETIDA '
            + 'FIN_CONF_SEM_MOVIMENTO FIN_CONF_VENC_EMISSAO FIN_CONF_VENC_ANOS FIN_CONF_TOTAIS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conferência diária
        ('FIN-0018', 'FIN_CREDITO_CLIENTE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Créditos de clientes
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
        ('SIS-0005', 'CALENDARIO_AVISO_GRUPO EMAIL_ADMIN_ALERTA FIN_CONF_AVISO_GRUPO FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO LOG_PASSO_DIAS_RETENCAO ROTINA_HISTORICO_DIAS SAUDE_DIARIA_GRUPO'),   -- Rotinas automáticas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0012', 'BANCO_SALDO_INICIAL_AVISO_GRUPO CALENDARIO_AVISO_GRUPO COBR_API_AVISO_GRUPO FIN_CONF_AVISO_GRUPO FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_LIVRO_ENTREGA_GRUPO FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO SAUDE_DIARIA_GRUPO VERSAO_AVISO_GRUPO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Grupos de e-mail
        ('SIS-0014', 'EMAIL_RODAPE_CNPJ EMPRESA_COR_PRINCIPAL EMPRESA_LOGO_EMAIL SISTEMA_NOME'),   -- Comunicados
        ('SIS-0018', 'LIXEIRA_ATIVA LIXEIRA_AVISO_DIAS LIXEIRA_AVISO_GRUPO LIXEIRA_DIAS_GUARDA LIXEIRA_LIMPEZA_ATIVA'),   -- Lixeira
        ('SIS-0019', 'NOVIDADES_AVISO_ATIVO NOVIDADES_VERSOES_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS VERSAO_AVISO_EMAIL_ATIVO VERSAO_AVISO_GRUPO'),   -- Versões
        ('SIS-0020', 'BACKUP_DIAS_ALERTA_TESTE BACKUP_DIAS_MANTER BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG '
            + 'BACKUP_NUVEM_LOGS BACKUP_NUVEM_MANTER BACKUP_NUVEM_SUBPASTA BACKUP_PASTA BACKUP_PASTA_EXTERNA '
            + 'BACKUP_RESTAURACAO_MOTIVO_MINIMO EMAIL_ADMIN_ALERTA'),   -- Backups
        -- Imóveis
        ('IMB-0001', 'LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Empreendimentos
        ('IMB-0002', 'IMOB_AREA_TOLERANCIA IMOB_FRACAO_TOLERANCIA IMOB_SEM_REGISTRO SELETOR_LIMITE CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL '
            + 'CEP_URL_RESERVA CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do empreendimento
        ('IMB-0003', 'IMOB_LOTE_MAX LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Unidades
        ('IMB-0004', 'IMOB_AREA_TOLERANCIA IMOB_FRACAO_TOLERANCIA ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da unidade
        ('IMB-0005', 'IMOB_PRECO_ARREDONDAMENTO IMOB_PRECO_VARIACAO_MAX IMOB_REAJUSTE_RESERVADA IMOB_TABELA_SEM_PRECO FIN_REAJUSTE_CASAS_FATOR '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tabela de preços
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

PRINT N'Pacote i4a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
