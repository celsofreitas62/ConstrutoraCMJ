/*******************************************************************************
  Pacote      : P33a1 - indices de reajuste (CAD.Indice, CAD.Indice_Valor, INCC-M 2026), dados de reajuste das parcelas de venda (FIN.Parcela_Reajuste), tela CAD_INDICE desligada; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p01a a p02e2b já rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/CAD/P33a1_Homologacao_Indices_Reajuste.sql.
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
-- Arquivo: sql/objetos/CAD/CAD.Indice.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[Indice] e [CAD].[Indice_Valor]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Índices de reajuste (P33a1, pedido da Renata de 06/12/2026):
                INCC-M e IGP-M da FGV, com o número-índice de cada mês
                (Dez/1992 = 1 no INCC-M). Usados pelo reajuste das parcelas de
                venda (FIN.Parcela_Reajuste) e, na fase 5, pelos contratos.
                CAD.Indice: CASAS_CALCULO = casas do número-índice que o sistema
                calcula enquanto a FGV não publica (fábrica 2, a confirmar com a
                Renata; pergunta 2 do questionário P33a). SISTEMA = 1: índice de
                fábrica (o código não muda).
                CAD.Indice_Valor: um mês por linha (MES = dia 1º). ORIGEM:
                  CALCULADO = (variação ÷ 100 + 1) × número-índice do mês
                              anterior, arredondado em CASAS_CALCULO;
                  OFICIAL   = número publicado pela FGV, digitado;
                  INFORMADO = carga da tabela da CMJ (2026).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[CAD].[Indice]', N'U') IS NULL
BEGIN
    CREATE TABLE [CAD].[Indice]
    (
        ID_INDICE          INT            IDENTITY(1,1) NOT NULL,
        CODIGO             VARCHAR(20)    NOT NULL,
        NOME               NVARCHAR(80)   NOT NULL,
        FONTE              NVARCHAR(80)   NOT NULL CONSTRAINT DF_Indice_FONTE           DEFAULT (N''),
        CASAS_CALCULO      TINYINT        NOT NULL CONSTRAINT DF_Indice_CASAS           DEFAULT (2),
        OBSERVACAO         NVARCHAR(400)  NOT NULL CONSTRAINT DF_Indice_OBSERVACAO      DEFAULT (N''),
        SISTEMA            BIT            NOT NULL CONSTRAINT DF_Indice_SISTEMA         DEFAULT (0),
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Indice_ATIVO           DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Indice_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Indice_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Indice        PRIMARY KEY CLUSTERED (ID_INDICE),
        CONSTRAINT UQ_Indice_CODIGO UNIQUE (CODIGO),
        CONSTRAINT CK_Indice_CODIGO CHECK (CODIGO <> ''),
        CONSTRAINT CK_Indice_NOME   CHECK (NOME <> N''),
        CONSTRAINT CK_Indice_CASAS  CHECK (CASAS_CALCULO BETWEEN 0 AND 6)
    );
END;
GO

IF OBJECT_ID(N'[CAD].[Indice_Valor]', N'U') IS NULL
BEGIN
    CREATE TABLE [CAD].[Indice_Valor]
    (
        ID_INDICE_VALOR    INT            IDENTITY(1,1) NOT NULL,
        ID_INDICE          INT            NOT NULL,
        MES                DATE           NOT NULL,
        VARIACAO_PERC      DECIMAL(9,4)   NULL,
        NUMERO_INDICE      DECIMAL(18,6)  NOT NULL,
        ORIGEM             VARCHAR(10)    NOT NULL,
        OBSERVACAO         NVARCHAR(400)  NOT NULL CONSTRAINT DF_Indice_Valor_OBSERVACAO      DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Indice_Valor_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Indice_Valor_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Indice_Valor        PRIMARY KEY CLUSTERED (ID_INDICE_VALOR),
        CONSTRAINT UQ_Indice_Valor_MES    UNIQUE (ID_INDICE, MES),
        CONSTRAINT FK_Indice_Valor_Indice FOREIGN KEY (ID_INDICE) REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT CK_Indice_Valor_MES    CHECK (DAY(MES) = 1),
        CONSTRAINT CK_Indice_Valor_NUMERO CHECK (NUMERO_INDICE > 0),
        CONSTRAINT CK_Indice_Valor_ORIGEM CHECK (ORIGEM IN ('CALCULADO', 'OFICIAL', 'INFORMADO'))
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.Parcela_Reajuste.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Parcela_Reajuste]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Dados do reajuste de cada parcela de venda (P33a1, pedido da
                Renata de 06/12/2026; contrato, cláusula 7ª): o valor original
                (do contrato, na data-base), o índice, o mês e o número-índice
                da data-base, o tipo e o número da parcela. O reajuste (P33a2)
                faz valor novo = VALOR_BASE × (número-índice do mês ÷
                NUMERO_INDICE_BASE) e guarda o último mês e fator usados.
                Liga-se ao módulo de venda de imóveis da fase 5 (pedido do
                Celso de 06/12/2026): ID_VENDA fica nulo até lá; a venda do
                Access de cada parcela está em FIN.Lancamento_Venda_Access
                (CONTRATO = imóvel + cliente) e o grupo de data-base do Access
                em GRUPO_ACCESS. Vale para as parcelas migradas e para as que a
                venda gerar depois.
                SOFRE_REAJUSTE = 0: parcela de valor fixo (fica fora do
                reajuste, mas entra na planilha do mês).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Parcela_Reajuste]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Parcela_Reajuste]
    (
        ID_PARCELA           BIGINT         NOT NULL,
        SOFRE_REAJUSTE       BIT            NOT NULL CONSTRAINT DF_Parcela_Reajuste_SOFRE   DEFAULT (1),
        ID_INDICE            INT            NULL,
        MES_BASE             DATE           NULL,
        NUMERO_INDICE_BASE   DECIMAL(18,6)  NULL,
        VALOR_BASE           DECIMAL(18,2)  NOT NULL,
        TIPO_PARCELA         NVARCHAR(30)   NOT NULL CONSTRAINT DF_Parcela_Reajuste_TIPO    DEFAULT (N''),
        NUMERO_PARCELA       SMALLINT       NULL,
        QTD_PARCELAS         SMALLINT       NULL,
        GRUPO_ACCESS         INT            NULL,
        ID_VENDA             BIGINT         NULL,
        ULTIMO_MES_INDICE    DATE           NULL,
        ULTIMO_FATOR         DECIMAL(18,8)  NULL,
        DT_ULTIMO_REAJUSTE   DATETIME2(0)   NULL,
        OBSERVACAO           NVARCHAR(400)  NOT NULL CONSTRAINT DF_Parcela_Reajuste_OBS     DEFAULT (N''),
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Parcela_Reajuste_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Parcela_Reajuste_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO         DATETIME2(0)   NULL,
        USUARIO_ALTERACAO    NVARCHAR(100)  NULL,
        CONSTRAINT PK_Parcela_Reajuste         PRIMARY KEY CLUSTERED (ID_PARCELA),
        CONSTRAINT FK_Parcela_Reajuste_Parcela FOREIGN KEY (ID_PARCELA) REFERENCES [FIN].[Parcela] (ID_PARCELA),
        CONSTRAINT FK_Parcela_Reajuste_Indice  FOREIGN KEY (ID_INDICE) REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT CK_Parcela_Reajuste_VALOR   CHECK (VALOR_BASE >= 0),
        CONSTRAINT CK_Parcela_Reajuste_MES     CHECK (MES_BASE IS NULL OR DAY(MES_BASE) = 1),
        CONSTRAINT CK_Parcela_Reajuste_INDICE  CHECK (SOFRE_REAJUSTE = 0 OR (ID_INDICE IS NOT NULL AND NUMERO_INDICE_BASE > 0))
    );
    CREATE NONCLUSTERED INDEX IX_Parcela_Reajuste_INDICE ON [FIN].[Parcela_Reajuste] (SOFRE_REAJUSTE, ID_INDICE) INCLUDE (NUMERO_INDICE_BASE, VALOR_BASE);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.fn_CAD_Indice_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[fn_CAD_Indice_Numero]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Número-índice de um índice (código, ex.: 'INCC-M') num mês
                (qualquer dia do mês serve). NULL se o mês não estiver
                cadastrado (P33a1).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
  Homologação:
    -- SELECT CAD.fn_CAD_Indice_Numero('INCC-M', '2026-11-01');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [CAD].[fn_CAD_Indice_Numero] (@Codigo VARCHAR(20), @Mes DATE)
RETURNS DECIMAL(18,6)
AS
BEGIN
    RETURN (SELECT v.NUMERO_INDICE
            FROM CAD.Indice i
            INNER JOIN CAD.Indice_Valor v ON v.ID_INDICE = i.ID_INDICE
            WHERE i.CODIGO = @Codigo
              AND v.MES = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1));
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.CAD_Indice_Valor_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[CAD_Indice_Valor_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Grava o índice de um mês (P33a1, pedido da Renata de 06/12/2026):
                  - com @NumeroIndice: número publicado pela FGV (OFICIAL);
                  - só com @VariacaoPerc: o sistema calcula, como a Renata faz
                    no dia da publicação: (variação ÷ 100 + 1) × número-índice
                    do mês anterior, arredondado em CAD.Indice.CASAS_CALCULO
                    (CALCULADO). Precisa do mês anterior cadastrado.
                Depois de gravar, refaz em cadeia os meses seguintes que foram
                CALCULADOS (o número deles depende deste). Mês já usado num
                reajuste gravado não muda (P33a2: a regra entra junto com o
                reajuste). @SomenteConferir = 1: só mostra o número, nada é
                gravado. Permissão: INCLUIR ou ALTERAR em CAD_INDICE.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, NUMERO_INDICE, ORIGEM,
                QTD_REFEITOS (meses seguintes recalculados).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
  Homologação (LOCAL):
    -- EXEC CAD.CAD_Indice_Valor_Gravar @IdUsuario = 2, @IdIndice = 1, @Mes = '2026-12-01', @VariacaoPerc = 0.25, @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Indice_Valor_Gravar]
    @IdUsuario        INT,
    @IdIndice         INT,
    @Mes              DATE,
    @VariacaoPerc     DECIMAL(9,4)  = NULL,
    @NumeroIndice     DECIMAL(18,6) = NULL,
    @Observacao       NVARCHAR(400) = N'',
    @SomenteConferir  BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[CAD].[CAD_Indice_Valor_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Casas      TINYINT, @Anterior DECIMAL(18,6), @Origem VARCHAR(10), @Id INT, @Existe BIT = 0, @Refeitos INT = 0;
    DECLARE @MesSeg DATE, @Var DECIMAL(9,4), @Num DECIMAL(18,6);

    BEGIN TRY
        SET @Mes          = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1);
        SET @Observacao   = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);
        SELECT @Casas = i.CASAS_CALCULO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice AND i.ATIVO = 1;
        SELECT @Id = v.ID_INDICE_VALOR, @Existe = 1 FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @Mes;
        SELECT @Anterior = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = DATEADD(MONTH, -1, @Mes);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_INDICE', CASE WHEN @Existe = 1 THEN 'ALTERAR' ELSE 'INCLUIR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar os índices.';
        ELSE IF @Casas IS NULL
            SET @Recusa = N'Índice não encontrado ou desativado.';
        ELSE IF @Mes IS NULL
            SET @Recusa = N'Informe o mês.';
        ELSE IF @Mes > DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1)
            SET @Recusa = N'O mês ainda não chegou: o índice só sai depois do mês.';
        ELSE IF @NumeroIndice IS NULL AND @VariacaoPerc IS NULL
            SET @Recusa = N'Informe a variação do mês (%) ou o número-índice publicado.';
        ELSE IF @NumeroIndice IS NOT NULL AND @NumeroIndice <= 0
            SET @Recusa = N'O número-índice precisa ser maior que zero.';
        ELSE IF @VariacaoPerc IS NOT NULL AND (@VariacaoPerc <= -100 OR @VariacaoPerc > 100)
            SET @Recusa = N'Variação fora do esperado: confira (é em %, ex.: 0,30).';
        ELSE IF @NumeroIndice IS NULL AND @Anterior IS NULL
            SET @Recusa = N'Para calcular pela variação, o mês anterior (' + RIGHT(CONVERT(NVARCHAR(10), DATEADD(MONTH, -1, @Mes), 103), 7)
                        + N') precisa estar cadastrado. Cadastre-o antes ou informe o número-índice publicado.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, @Recusa AS MENSAGEM, CAST(NULL AS INT) AS ID, CAST(NULL AS DECIMAL(18,6)) AS NUMERO_INDICE,
                   CAST(NULL AS VARCHAR(10)) AS ORIGEM, 0 AS QTD_REFEITOS;
            RETURN;
        END;

        SET @Origem = CASE WHEN @NumeroIndice IS NOT NULL THEN 'OFICIAL' ELSE 'CALCULADO' END;
        IF @NumeroIndice IS NULL
            SET @NumeroIndice = ROUND(@Anterior * (@VariacaoPerc / 100 + 1), @Casas);

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO,
                   CAST(N'Número-índice de ' + RIGHT(CONVERT(NVARCHAR(10), @Mes, 103), 7) + N': ' + FORMAT(@NumeroIndice, 'N' + CAST(@Casas AS VARCHAR(1)), 'pt-BR')
                        + CASE WHEN @Origem = 'CALCULADO' THEN N' (calculado pela variação; nada foi gravado).' ELSE N' (publicado; nada foi gravado).' END AS NVARCHAR(400)) AS MENSAGEM,
                   @Id AS ID, @NumeroIndice AS NUMERO_INDICE, @Origem AS ORIGEM, 0 AS QTD_REFEITOS;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
        BEGIN TRANSACTION;

        IF @Existe = 1
            UPDATE CAD.Indice_Valor
               SET VARIACAO_PERC = @VariacaoPerc, NUMERO_INDICE = @NumeroIndice, ORIGEM = @Origem, OBSERVACAO = @Observacao,
                   DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
            WHERE ID_INDICE_VALOR = @Id;
        ELSE
        BEGIN
            INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, VARIACAO_PERC, NUMERO_INDICE, ORIGEM, OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdIndice, @Mes, @VariacaoPerc, @NumeroIndice, @Origem, @Observacao, @Usuario);
            SET @Id = SCOPE_IDENTITY();
        END;

        -- Meses seguintes calculados: refaz em cadeia enquanto forem consecutivos e CALCULADOS
        SET @EtapaAtual = 'Meses seguintes';
        SET @MesSeg = DATEADD(MONTH, 1, @Mes); SET @Num = @NumeroIndice;
        WHILE EXISTS (SELECT 1 FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesSeg AND v.ORIGEM = 'CALCULADO' AND v.VARIACAO_PERC IS NOT NULL)
        BEGIN
            SELECT @Var = v.VARIACAO_PERC FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesSeg;
            SET @Num = ROUND(@Num * (@Var / 100 + 1), @Casas);
            UPDATE CAD.Indice_Valor SET NUMERO_INDICE = @Num, DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
            WHERE ID_INDICE = @IdIndice AND MES = @MesSeg AND NUMERO_INDICE <> @Num;
            SET @Refeitos += @@ROWCOUNT;
            SET @MesSeg = DATEADD(MONTH, 1, @MesSeg);
        END;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Índice de ' + RIGHT(CONVERT(NVARCHAR(10), @Mes, 103), 7) + N' gravado: ' + FORMAT(@NumeroIndice, 'N' + CAST(@Casas AS VARCHAR(1)), 'pt-BR')
                    + CASE WHEN @Origem = 'CALCULADO' THEN N' (calculado pela variação)' ELSE N' (publicado)' END
                    + CASE WHEN @Refeitos > 0 THEN N'; ' + CAST(@Refeitos AS NVARCHAR(5)) + N' mês(es) seguinte(s) recalculado(s)' ELSE N'' END + N'.' AS NVARCHAR(400)) AS MENSAGEM,
               @Id AS ID, @NumeroIndice AS NUMERO_INDICE, @Origem AS ORIGEM, @Refeitos AS QTD_REFEITOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, N'Não foi possível gravar o índice. O erro foi registrado para análise.' AS MENSAGEM,
               CAST(NULL AS INT) AS ID, CAST(NULL AS DECIMAL(18,6)) AS NUMERO_INDICE, CAST(NULL AS VARCHAR(10)) AS ORIGEM, 0 AS QTD_REFEITOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.CAD_Indice_Valor_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[CAD_Indice_Valor_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Meses de um índice (P33a1), do mais novo para o mais antigo,
                com a variação, o número-índice, a origem, o acumulado em 12
                meses e no ano (calculados pelo número-índice) e o próximo mês
                que falta (PROXIMO_MES, na primeira linha). @IdIndice NULL = o
                primeiro índice ativo (INCC-M). @Meses = quantos meses (padrão
                36). Permissão: VER em CAD_INDICE. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
  Homologação (LOCAL):
    -- EXEC CAD.CAD_Indice_Valor_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Indice_Valor_Listar]
    @IdUsuario  INT,
    @IdIndice   INT = NULL,
    @Meses      INT = 36
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[CAD].[CAD_Indice_Valor_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_INDICE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os índices.', 1;

        SET @IdIndice = ISNULL(@IdIndice, (SELECT TOP (1) i.ID_INDICE FROM CAD.Indice i WITH (NOLOCK) WHERE i.ATIVO = 1 ORDER BY i.ID_INDICE));
        SET @Meses = CASE WHEN ISNULL(@Meses, 36) BETWEEN 1 AND 1200 THEN @Meses ELSE 36 END;

        SELECT TOP (@Meses)
               i.ID_INDICE, i.CODIGO, i.NOME, i.CASAS_CALCULO,
               v.ID_INDICE_VALOR, v.MES, v.VARIACAO_PERC, v.NUMERO_INDICE, v.ORIGEM, v.OBSERVACAO,
               CAST(CASE WHEN a12.NUMERO_INDICE > 0 THEN (v.NUMERO_INDICE / a12.NUMERO_INDICE - 1) * 100 END AS DECIMAL(9,2)) AS ACUMULADO_12M,
               CAST(CASE WHEN dez.NUMERO_INDICE > 0 THEN (v.NUMERO_INDICE / dez.NUMERO_INDICE - 1) * 100 END AS DECIMAL(9,2)) AS ACUMULADO_ANO,
               ISNULL(v.USUARIO_ALTERACAO, v.USUARIO_CRIACAO) AS USUARIO, ISNULL(v.DT_ALTERACAO, v.DT_CRIACAO) AS DT_GRAVACAO,
               CASE WHEN ROW_NUMBER() OVER (ORDER BY v.MES DESC) = 1 THEN DATEADD(MONTH, 1, v.MES) END AS PROXIMO_MES
        FROM CAD.Indice i WITH (NOLOCK)
        INNER JOIN CAD.Indice_Valor v WITH (NOLOCK) ON v.ID_INDICE = i.ID_INDICE
        LEFT JOIN CAD.Indice_Valor a12 WITH (NOLOCK) ON a12.ID_INDICE = v.ID_INDICE AND a12.MES = DATEADD(MONTH, -12, v.MES)
        LEFT JOIN CAD.Indice_Valor dez WITH (NOLOCK) ON dez.ID_INDICE = v.ID_INDICE AND dez.MES = DATEFROMPARTS(YEAR(v.MES) - 1, 12, 1)
        WHERE i.ID_INDICE = @IdIndice
        ORDER BY v.MES DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os índices. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/Carga_CAD_Indice.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [CAD].[Indice] e [CAD].[Indice_Valor]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Índices de fábrica (P33a1): INCC-M (FGV, Dez/1992 = 1; reajuste
                durante a obra) e IGP-M (FGV; depois do habite-se, contrato,
                cláusula 7ª b). CASAS_CALCULO do INCC-M = 2 (como a tabela da
                Renata; a confirmar, pergunta 2 do questionário P33a).
                Valores: a tabela do INCC-M 2026 enviada pela Renata em
                06/12/2026 (jan a nov, variação e número-índice, INFORMADO) e
                dez/2025 = 4.253,55 (deduzido do acumulado no ano e do grupo
                "Orion Dez2025" do Access, a confirmar). Só insere o que falta
                (regra 39): nunca sobrescreve o que a CMJ gravou.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO CAD.Indice (CODIGO, NOME, FONTE, CASAS_CALCULO, OBSERVACAO, SISTEMA, USUARIO_CRIACAO)
SELECT v.CODIGO, v.NOME, v.FONTE, v.CASAS, v.OBS, 1, N'instalacao'
FROM (VALUES
        ('INCC-M', N'INCC-M (Índice Nacional de Custo da Construção - Mercado)', N'FGV - IBRE', CAST(2 AS TINYINT),
         N'Número-índice Dez/1992 = 1. Reajuste das parcelas durante a obra (contrato, cláusula 7ª a).'),
        ('IGP-M', N'IGP-M (Índice Geral de Preços - Mercado)', N'FGV - IBRE', CAST(2 AS TINYINT),
         N'Reajuste depois da certidão de construção (habite-se), continuando o reajuste anterior (contrato, cláusula 7ª b).')
     ) v (CODIGO, NOME, FONTE, CASAS, OBS)
WHERE NOT EXISTS (SELECT 1 FROM CAD.Indice i WHERE i.CODIGO = v.CODIGO);

INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, VARIACAO_PERC, NUMERO_INDICE, ORIGEM, OBSERVACAO, USUARIO_CRIACAO)
SELECT i.ID_INDICE, v.MES, v.VAR, v.NUM, 'INFORMADO', v.OBS, N'instalacao'
FROM CAD.Indice i
CROSS JOIN (VALUES
        (CAST('2025-12-01' AS DATE), CAST(NULL AS DECIMAL(9,4)), CAST(4253.55 AS DECIMAL(18,6)), N'Deduzido (acumulado no ano de 2026 e grupo "Orion Dez2025" do Access); confirmar com a tabela da FGV.'),
        ('2026-01-01', 0.63, 4280.34, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-02-01', 0.34, 4294.90, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-03-01', 0.36, 4310.36, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-04-01', 1.04, 4355.18, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-05-01', 0.77, 4388.72, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-06-01', 0.85, 4426.02, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-07-01', 0.62, 4453.47, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-08-01', 0.85, 4491.32, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-09-01', 0.25, 4502.55, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-10-01', 0.35, 4518.31, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-11-01', 0.30, 4531.86, N'Tabela INCC-M 2026 da Renata (06/12/2026).')
     ) v (MES, VAR, NUM, OBS)
WHERE i.CODIGO = 'INCC-M'
  AND NOT EXISTS (SELECT 1 FROM CAD.Indice_Valor x WHERE x.ID_INDICE = i.ID_INDICE AND x.MES = v.MES);
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/Carga_CAD_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Item] e [SIS].[Item_Acao] dos módulos CAD e BANCO
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Telas da etapa 03a no menu: Cadastros (Empresas, Pessoas, Centros de
                custo, Plano de contas) e Bancos (Contas bancárias, Bancos), com as
                ações de cada tela. Só insere o que falta (regra 39). Telas de módulo
                novo nascem DESABILITADAS (HABILITADO = 0): o administrador geral liga
                na tela "Módulos e telas" quando quiser liberar. Acertado também em
                item já existente: TABELAS_DA_TELA (itens só mudam por carga).

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 03a).
    v1.1 (22/11/2026) - Etapa 04b (P20): ações DESATIVAR (o antigo Excluir) e
                        DESFAZER nas telas de cadastro; DESATIVAR nasce com
                        quem já tinha EXCLUIR (perfil e exceção do usuário),
                        porque até aqui o Excluir só desativava.
    v1.2 (25/11/2026) - Etapa 04d (P12): tela CAD_PARCEIRO_TIPO (Tipos de
                        parceiro) e CAD.Pessoa_Tipo nas tabelas da tela CAD_PESSOA.
    v1.3 (05/12/2026) - P01b: tela CAD_FERIADO (Feriados, tabela SIS.Feriado;
                        nasce desligada, liberada em Sistema › Módulos e telas).
    v1.4 (06/12/2026) - P33a1: tela CAD_INDICE (Índices de reajuste, tabelas
                        CAD.Indice e CAD.Indice_Valor; nasce desligada).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaItem;

SELECT v.MODULO, v.CODIGO, v.NOME, v.CAMINHO, v.ORDEM, v.TABELAS
INTO #CargaItem
FROM (VALUES
        (CAST('CAD' AS VARCHAR(10)), CAST('CAD_EMPRESA' AS VARCHAR(40)), CAST(N'Empresas' AS NVARCHAR(80)), CAST('cad/empresas.html' AS VARCHAR(200)),
         CAST(10 AS SMALLINT), CAST('CAD.Empresa' AS VARCHAR(500))),
        ('CAD',   'CAD_PESSOA',       N'Pessoas',          'cad/pessoas.html',        20, 'CAD.Pessoa,CAD.Pessoa_Contato,CAD.Pessoa_Vinculo,CAD.Pessoa_Dado_Bancario,CAD.Pessoa_Tipo'),
        ('CAD',   'CAD_PARCEIRO_TIPO', N'Tipos de parceiro', 'cad/parceiro-tipos.html', 25, 'CAD.Parceiro_Tipo'),
        ('CAD',   'CAD_FERIADO',      N'Feriados',         'cad/feriados.html',       50, 'SIS.Feriado'),
        ('CAD',   'CAD_INDICE',       N'Índices de reajuste', 'cad/indices.html',     55, 'CAD.Indice,CAD.Indice_Valor'),
        ('CAD',   'CAD_CENTRO_CUSTO', N'Centros de custo', 'cad/centros-custo.html',  30, 'CAD.Centro_Custo'),
        ('CAD',   'CAD_PLANO_CONTA',  N'Plano de contas',  'cad/plano-contas.html',   40, 'CAD.Plano_Grupo,CAD.Plano_Subgrupo,CAD.Plano_Conta'),
        ('BANCO', 'BANCO_CONTA',      N'Contas bancárias', 'banco/contas.html',       10, 'BANCO.Conta'),
        ('BANCO', 'BANCO_BANCO',      N'Bancos',           'banco/bancos.html',       20, 'BANCO.Banco')
     ) v (MODULO, CODIGO, NOME, CAMINHO, ORDEM, TABELAS);

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, c.CODIGO, c.NOME, 'TELA', c.CAMINHO, c.ORDEM, 0, 0, c.TABELAS
FROM #CargaItem c
INNER JOIN SIS.Modulo m ON m.CODIGO = c.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = c.CODIGO);

UPDATE i
   SET i.TABELAS_DA_TELA = c.TABELAS, i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
INNER JOIN #CargaItem c ON c.CODIGO = i.CODIGO
WHERE i.TABELAS_DA_TELA <> c.TABELAS;

DROP TABLE IF EXISTS #CargaItem;
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES
        (CAST('CAD_EMPRESA' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))),
        ('CAD_EMPRESA', 'INCLUIR'), ('CAD_EMPRESA', 'ALTERAR'), ('CAD_EMPRESA', 'EXCLUIR'), ('CAD_EMPRESA', 'EXPORTAR'),
        ('CAD_PESSOA', 'VER'), ('CAD_PESSOA', 'INCLUIR'), ('CAD_PESSOA', 'ALTERAR'), ('CAD_PESSOA', 'EXCLUIR'), ('CAD_PESSOA', 'EXPORTAR'),
        ('CAD_CENTRO_CUSTO', 'VER'), ('CAD_CENTRO_CUSTO', 'INCLUIR'), ('CAD_CENTRO_CUSTO', 'ALTERAR'), ('CAD_CENTRO_CUSTO', 'EXCLUIR'), ('CAD_CENTRO_CUSTO', 'EXPORTAR'),
        ('CAD_PLANO_CONTA', 'VER'), ('CAD_PLANO_CONTA', 'INCLUIR'), ('CAD_PLANO_CONTA', 'ALTERAR'), ('CAD_PLANO_CONTA', 'EXCLUIR'), ('CAD_PLANO_CONTA', 'EXPORTAR'),
        ('BANCO_CONTA', 'VER'), ('BANCO_CONTA', 'INCLUIR'), ('BANCO_CONTA', 'ALTERAR'), ('BANCO_CONTA', 'EXCLUIR'), ('BANCO_CONTA', 'EXPORTAR'),
        ('BANCO_BANCO', 'VER'), ('BANCO_BANCO', 'INCLUIR'), ('BANCO_BANCO', 'ALTERAR'), ('BANCO_BANCO', 'EXPORTAR'),
        ('CAD_PARCEIRO_TIPO', 'VER'), ('CAD_PARCEIRO_TIPO', 'INCLUIR'), ('CAD_PARCEIRO_TIPO', 'ALTERAR'), ('CAD_PARCEIRO_TIPO', 'EXCLUIR'),
        ('CAD_PARCEIRO_TIPO', 'DESATIVAR'), ('CAD_PARCEIRO_TIPO', 'EXPORTAR'), ('CAD_PARCEIRO_TIPO', 'DESFAZER'),
        ('CAD_FERIADO', 'VER'), ('CAD_FERIADO', 'INCLUIR'), ('CAD_FERIADO', 'ALTERAR'), ('CAD_FERIADO', 'DESATIVAR'),
        ('CAD_FERIADO', 'EXPORTAR'), ('CAD_FERIADO', 'DESFAZER'),
        ('CAD_INDICE', 'VER'), ('CAD_INDICE', 'INCLUIR'), ('CAD_INDICE', 'ALTERAR'), ('CAD_INDICE', 'EXPORTAR'), ('CAD_INDICE', 'DESFAZER')
     ) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

DECLARE @NovosDesativar TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL);
DECLARE @IdExcluir INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'EXCLUIR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM INTO @NovosDesativar (ID_ITEM_ACAO, ID_ITEM)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('CAD_EMPRESA' AS VARCHAR(40))), ('CAD_PESSOA'), ('CAD_CENTRO_CUSTO'), ('CAD_PLANO_CONTA'), ('BANCO_CONTA')) v (ITEM)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = 'DESATIVAR'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

-- quem tinha EXCLUIR (que desativava) recebe DESATIVAR, só quando a ação nasce
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosDesativar n
INNER JOIN SIS.Item_Acao ie ON ie.ID_ITEM = n.ID_ITEM AND ie.ID_ACAO = @IdExcluir
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ie.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosDesativar n
INNER JOIN SIS.Item_Acao ie ON ie.ID_ITEM = n.ID_ITEM AND ie.ID_ACAO = @IdExcluir
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ie.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('CAD_EMPRESA' AS VARCHAR(40))), ('CAD_PESSOA'), ('CAD_CENTRO_CUSTO'), ('CAD_PLANO_CONTA'), ('BANCO_CONTA'), ('BANCO_BANCO')) v (ITEM)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = 'DESFAZER'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/Carga_CAD_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do CAD e do BANCO
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas 11 tabelas da etapa 03a, gerando cada
                trigger com SIS.SIS_Auditoria_Trigger_Gerar (@Criar = 1). Pode rodar de
                novo: recria as triggers com a estrutura atual das tabelas. No MASTER
                fica na parte 8 (triggers).

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 03a).
    v1.1 (06/12/2026) - P33a1: CAD.Indice e CAD.Indice_Valor.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Banco',               @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Empresa',               @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'BANCO.Conta',               @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Centro_Custo',          @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa',                @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa_Contato',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa_Vinculo',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa_Dado_Bancario',  @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Pessoa_Tipo',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Parceiro_Tipo',         @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Plano_Grupo',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Plano_Subgrupo',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Plano_Conta',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Indice',                @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'CAD.Indice_Valor',          @Criar = 1;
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
        (N'BANCO.Conta',              1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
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
        (N'FIN.Parcela_Reajuste',     1, 0, N'ID_PARCELA,GRUPO_ACCESS', N'', N'', 'RECUSAR', 'RECUSAR', N'N''Reajuste da parcela '' + CONVERT(NVARCHAR(20), t.ID_PARCELA)')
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
                   (N'FIN.Parcela', N'FIN.FIN_Lancamento_Trava_Conferir')) v (TABELA, PROC_VALIDAR) ON v.TABELA = t.TABELA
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

PRINT N'Pacote p33a1 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
