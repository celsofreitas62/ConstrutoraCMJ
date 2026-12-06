/*******************************************************************************
  Pacote      : P33a2 - reajuste das parcelas de venda: FIN.Reajuste e itens, aplicar (previa, lote), desfazer, historico, planilha do mes; parametros FIN_REAJUSTE_*; tela FIN_REAJUSTE desligada; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p33a1 e p33a1_mig já rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P33a2_Homologacao_Reajuste.sql, CAD/P33a1 e FIN/04f.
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
-- Arquivo: sql/objetos/FIN/FIN.Reajuste.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Reajuste] e [FIN].[Reajuste_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Histórico dos reajustes das parcelas de venda (P33a2, pedido da
                Renata de 06/12/2026). Um reajuste = um índice num mês (ex.:
                INCC-M de nov/26) aplicado às parcelas em aberto que vencem a
                partir de VENCIMENTO_DE (e às vencidas, com o parâmetro
                FIN_REAJUSTE_VENCIDAS = S), de uma empresa ou de todas. Cada
                parcela mudada vira um item com o valor antes e depois, o fator e
                o que a FIN.Parcela_Reajuste tinha antes (para desfazer).
                SITUACAO: APLICADO ou DESFEITO (com motivo, quem e quando).
                ID_LOTE: o lote do reajuste (a auditoria das parcelas e dos
                lançamentos fica ligada a ele).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Reajuste]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Reajuste]
    (
        ID_REAJUSTE        INT            IDENTITY(1,1) NOT NULL,
        ID_INDICE          INT            NOT NULL,
        MES_INDICE         DATE           NOT NULL,
        NUMERO_INDICE      DECIMAL(18,6)  NOT NULL,
        VENCIMENTO_DE      DATE           NOT NULL,
        INCLUI_VENCIDAS    BIT            NOT NULL CONSTRAINT DF_Reajuste_VENCIDAS DEFAULT (0),
        ID_EMPRESA         INT            NULL,
        SITUACAO           VARCHAR(10)    NOT NULL CONSTRAINT DF_Reajuste_SITUACAO DEFAULT ('APLICADO'),
        QTD_PARCELAS       INT            NOT NULL CONSTRAINT DF_Reajuste_QTD      DEFAULT (0),
        VALOR_ANTES        DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Reajuste_ANTES    DEFAULT (0),
        VALOR_DEPOIS       DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Reajuste_DEPOIS   DEFAULT (0),
        ID_LOTE            BIGINT         NULL,
        MOTIVO_DESFEITO    NVARCHAR(400)  NOT NULL CONSTRAINT DF_Reajuste_MOTIVO   DEFAULT (N''),
        DT_DESFEITO        DATETIME2(0)   NULL,
        USUARIO_DESFEITO   NVARCHAR(100)  NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Reajuste_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Reajuste_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Reajuste          PRIMARY KEY CLUSTERED (ID_REAJUSTE),
        CONSTRAINT FK_Reajuste_Indice   FOREIGN KEY (ID_INDICE)  REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT FK_Reajuste_Empresa  FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Reajuste_Lote     FOREIGN KEY (ID_LOTE)    REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Reajuste_MES      CHECK (DAY(MES_INDICE) = 1),
        CONSTRAINT CK_Reajuste_SITUACAO CHECK (SITUACAO IN ('APLICADO', 'DESFEITO'))
    );
    CREATE NONCLUSTERED INDEX IX_Reajuste_INDICE ON [FIN].[Reajuste] (ID_INDICE, MES_INDICE, SITUACAO);
END;
GO

IF OBJECT_ID(N'[FIN].[Reajuste_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Reajuste_Item]
    (
        ID_REAJUSTE_ITEM     BIGINT         IDENTITY(1,1) NOT NULL,
        ID_REAJUSTE          INT            NOT NULL,
        ID_PARCELA           BIGINT         NOT NULL,
        ID_LANCAMENTO        BIGINT         NOT NULL,
        NUMERO_INDICE_BASE   DECIMAL(18,6)  NOT NULL,
        FATOR                DECIMAL(18,8)  NOT NULL,
        VALOR_ANTES          DECIMAL(18,2)  NOT NULL,
        VALOR_DEPOIS         DECIMAL(18,2)  NOT NULL,
        ULTIMO_MES_ANTES     DATE           NULL,
        ULTIMO_FATOR_ANTES   DECIMAL(18,8)  NULL,
        DT_ULTIMO_ANTES      DATETIME2(0)   NULL,
        CONSTRAINT PK_Reajuste_Item          PRIMARY KEY CLUSTERED (ID_REAJUSTE_ITEM),
        CONSTRAINT FK_Reajuste_Item_Reajuste FOREIGN KEY (ID_REAJUSTE) REFERENCES [FIN].[Reajuste] (ID_REAJUSTE),
        CONSTRAINT FK_Reajuste_Item_Parcela  FOREIGN KEY (ID_PARCELA)  REFERENCES [FIN].[Parcela] (ID_PARCELA),
        CONSTRAINT UQ_Reajuste_Item          UNIQUE (ID_REAJUSTE, ID_PARCELA)
    );
    CREATE NONCLUSTERED INDEX IX_Reajuste_Item_PARCELA ON [FIN].[Reajuste_Item] (ID_PARCELA, ID_REAJUSTE);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Tipo_Parcela_Nome.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Tipo_Parcela_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Nome do tipo de parcela de venda para a planilha (P33a2):
                @Modo 'ACCESS' = como veio do Access; 'ARRUMADO' = nome padrão
                (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva,
                Sinal), mantendo o número quando houver ("Mensal 2"). O modo
                vem do parâmetro FIN_REAJUSTE_TIPO_PARCELA (pergunta 10 do
                questionário P33a).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
  Homologação:
    -- SELECT FIN.fn_FIN_Tipo_Parcela_Nome(N'Semestral4', 'ARRUMADO'), FIN.fn_FIN_Tipo_Parcela_Nome(N'Aual', 'ARRUMADO');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Tipo_Parcela_Nome] (@Tipo NVARCHAR(30), @Modo VARCHAR(10))
RETURNS NVARCHAR(30)
AS
BEGIN
    DECLARE @t NVARCHAR(30) = LTRIM(RTRIM(ISNULL(@Tipo, N'')));
    IF ISNULL(@Modo, 'ACCESS') <> 'ARRUMADO' OR @t = N'' RETURN @t;

    DECLARE @Num NVARCHAR(5) = N'';
    DECLARE @i INT = LEN(@t);
    WHILE @i > 0 AND SUBSTRING(@t, @i, 1) LIKE N'[0-9]' SET @i -= 1;
    IF @i < LEN(@t) SELECT @Num = SUBSTRING(@t, @i + 1, 5), @t = RTRIM(LEFT(@t, @i));

    SET @t = CASE
                 WHEN @t LIKE N'Mensa%'     THEN N'Mensal'
                 WHEN @t LIKE N'Semest%'    THEN N'Semestral'
                 WHEN @t LIKE N'A%ual%' OR @t LIKE N'Anua%' THEN N'Anual'
                 WHEN @t LIKE N'Chave%'     THEN N'Chaves'
                 WHEN @t LIKE N'Aporte%'    THEN N'Aporte'
                 WHEN @t LIKE N'Entrada%'   THEN N'Entrada'
                 WHEN @t LIKE N'Reserva%'   THEN N'Reserva'
                 WHEN @t LIKE N'Sinal%'     THEN N'Sinal'
                 WHEN @t LIKE N'Bimest%'    THEN N'Bimestral'
                 WHEN @t LIKE N'Trimest%'   THEN N'Trimestral'
                 ELSE UPPER(LEFT(@t, 1)) + LOWER(SUBSTRING(@t, 2, 30)) END;
    RETURN LEFT(@t + CASE WHEN @Num <> N'' THEN N' ' + @Num ELSE N'' END, 30);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Reajuste das parcelas de venda pelo índice de um mês (P33a2,
                pedido da Renata de 06/12/2026; contrato, cláusula 7ª):
                  valor novo = VALOR_BASE × fator, fator = número-índice do mês
                  (CAD.Indice_Valor) ÷ número-índice da data-base da parcela
                  (FIN.Parcela_Reajuste), com FIN_REAJUSTE_CASAS_FATOR casas
                  (fábrica 8) e o valor em 2 casas.
                Quais parcelas: as de FIN.Parcela_Reajuste do índice, que
                sofrem reajuste, ABERTAS, de lançamento ativo, que vencem a
                partir de VENCIMENTO_DE = 1º dia do mês do índice +
                FIN_REAJUSTE_MESES_APOS_INDICE meses (fábrica 2: o INCC-M de
                novembro, aplicado em dezembro, reajusta a partir de janeiro);
                com FIN_REAJUSTE_VENCIDAS = S também as vencidas antes disso
                (como o Access faz; pergunta 4 do questionário). @IdEmpresa
                limita a uma empresa.
                Ficam de fora, com o motivo (SITUACAO FORA): parcela com baixa
                parcial, mês do lançamento fechado (conta contábil), data-base
                depois do mês do índice. IGUAL: o valor não muda.
                Recusa: mês do índice sem número cadastrado; o mesmo índice e
                mês já aplicado (desfaça antes); índice de um mês anterior a
                outro já aplicado; nada a reajustar.
                @SomenteConferir = 1 (padrão): só a prévia. Gravação: as OK de
                uma vez (tudo ou nada), num lote REAJUSTE; grava FIN.Reajuste e
                os itens, muda o valor da parcela e do lançamento e o último mês
                e fator da FIN.Parcela_Reajuste.
                Permissão: GERAR na tela FIN_REAJUSTE.
                Devolve a lista (uma linha por parcela; sem @SemResultado) e
                @Sucesso, @Mensagem, @IdReajuste, @QtdReajustadas em OUTPUT.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
  Homologação (LOCAL):
    -- EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = 2, @MesIndice = '2026-11-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Aplicar]
    @IdUsuario        INT,
    @MesIndice        DATE,
    @IdIndice         INT           = NULL,
    @IdEmpresa        INT           = NULL,
    @SomenteConferir  BIT           = 1,
    @SemResultado     BIT           = 0,
    @Sucesso          BIT           = NULL OUTPUT,
    @Mensagem         NVARCHAR(400) = NULL OUTPUT,
    @IdReajuste       INT           = NULL OUTPUT,
    @QtdReajustadas   INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Aplicar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Numero DECIMAL(18,6), @CodIndice VARCHAR(20), @VencDe DATE, @Vencidas BIT, @Casas INT, @MesesApos INT, @IdLote BIGINT, @Nulo BIGINT, @Trava INT;
    DECLARE @DescLote NVARCHAR(400);

    SELECT @Sucesso = 0, @Mensagem = N'', @IdReajuste = NULL, @QtdReajustadas = 0;
    DROP TABLE IF EXISTS #P;
    CREATE TABLE #P (ID_PARCELA BIGINT PRIMARY KEY, ID_LANCAMENTO BIGINT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), OBRA NVARCHAR(200), UNIDADE NVARCHAR(200),
                     CLIENTE NVARCHAR(200), TIPO_PARCELA NVARCHAR(30), NUMERO SMALLINT, QTD SMALLINT, DT_VENCIMENTO DATE, VALOR_BASE DECIMAL(18,2),
                     MES_BASE DATE, NUMERO_BASE DECIMAL(18,6), FATOR DECIMAL(18,8), VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2),
                     SITUACAO VARCHAR(6) NOT NULL DEFAULT ('OK'), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), SIT_PARCELA VARCHAR(10),
                     ULTIMO_MES DATE, ULTIMO_FATOR DECIMAL(18,8), DT_ULTIMO DATETIME2(0));

    BEGIN TRY
        SET @MesIndice = DATEFROMPARTS(YEAR(@MesIndice), MONTH(@MesIndice), 1);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @IdIndice = ISNULL(@IdIndice, (SELECT i.ID_INDICE FROM CAD.Indice i WHERE i.CODIGO = 'INCC-M'));
        SELECT @CodIndice = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice;
        SELECT @Numero = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesIndice;
        SET @Casas     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        SET @MesesApos = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 2);
        SET @Vencidas  = CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_REAJUSTE_VENCIDAS'), N'N')))) = N'S' THEN 1 ELSE 0 END;
        IF @Casas NOT BETWEEN 4 AND 10 SET @Casas = 8;
        IF @MesesApos NOT BETWEEN 0 AND 6 SET @MesesApos = 2;
        SET @VencDe = DATEADD(MONTH, @MesesApos, @MesIndice);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'GERAR') = 0
            SET @Mensagem = N'Você não tem permissão para reajustar as parcelas.';
        ELSE IF @CodIndice IS NULL
            SET @Mensagem = N'Índice não encontrado.';
        ELSE IF @Numero IS NULL
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' ainda não foi cadastrado (Cadastros › Índices de reajuste).';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE = @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' já foi aplicado. Para refazer, desfaça o reajuste antes.';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE > @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'Já existe reajuste com um mês mais novo do ' + @CodIndice + N'. Não dá para aplicar um índice mais antigo por cima.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Seleção';
            INSERT INTO #P (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, EMPRESA, OBRA, UNIDADE, CLIENTE, TIPO_PARCELA, NUMERO, QTD, DT_VENCIMENTO,
                            VALOR_BASE, MES_BASE, NUMERO_BASE, VALOR_ANTES, SIT_PARCELA, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO)
            SELECT p.ID_PARCELA, l.ID_LANCAMENTO, l.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL),
                   ISNULL(NULLIF(va.OBRA, N''), ISNULL(CONVERT(NVARCHAR(20), c.CODIGO) + N' - ' + c.DESCRICAO, N'')),
                   ISNULL(va.IMOVEL, N''), ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N'')),
                   r.TIPO_PARCELA, ISNULL(r.NUMERO_PARCELA, p.NUMERO), ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS), p.DT_VENCIMENTO,
                   r.VALOR_BASE, r.MES_BASE, r.NUMERO_INDICE_BASE, p.VALOR, p.SITUACAO, r.ULTIMO_MES_INDICE, r.ULTIMO_FATOR, r.DT_ULTIMO_REAJUSTE
            FROM FIN.Parcela_Reajuste r
            INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = r.ID_PARCELA
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            INNER JOIN CAD.Empresa e    ON e.ID_EMPRESA = l.ID_EMPRESA
            LEFT JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            LEFT JOIN CAD.Pessoa pe     ON pe.ID_PESSOA = l.ID_PESSOA
            LEFT JOIN FIN.Lancamento_Venda_Access va ON va.ID_LANCAMENTO = l.ID_LANCAMENTO
            WHERE r.SOFRE_REAJUSTE = 1
              AND r.ID_INDICE = @IdIndice
              AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
              AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND (p.DT_VENCIMENTO >= @VencDe OR @Vencidas = 1)
              AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa);

            UPDATE #P
               SET FATOR = CAST(ROUND(@Numero / NUMERO_BASE, @Casas) AS DECIMAL(18,8));
            UPDATE #P
               SET VALOR_DEPOIS = CAST(ROUND(VALOR_BASE * FATOR, 2) AS DECIMAL(18,2));

            UPDATE #P SET SITUACAO = 'FORA', MENSAGEM = N'Parcela com baixa parcial: o valor não muda.' WHERE SIT_PARCELA = 'PARCIAL';
            UPDATE #P SET SITUACAO = 'FORA', MENSAGEM = N'Data-base (' + RIGHT(CONVERT(NVARCHAR(10), MES_BASE, 103), 7) + N') depois do mês do índice.'
            WHERE SITUACAO = 'OK' AND MES_BASE > @MesIndice;
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Mês ' + RIGHT(CONVERT(NVARCHAR(10), l.DT_COMPETENCIA, 103), 7) + N' fechado para a empresa (conta contábil).'
            FROM #P x
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = x.ID_LANCAMENTO
            INNER JOIN FIN.Mes_Fechado m ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
            INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
            WHERE x.SITUACAO = 'OK';
            UPDATE #P SET SITUACAO = 'IGUAL', MENSAGEM = N'O valor não muda.' WHERE SITUACAO = 'OK' AND VALOR_DEPOIS = VALOR_ANTES;

            IF NOT EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'OK')
                SELECT @Sucesso = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN 1 ELSE 0 END,
                       @Mensagem = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN N'Nenhuma parcela muda de valor com este índice.'
                                        ELSE N'Nenhuma parcela de venda em aberto para reajustar a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N'.' END;
            ELSE IF @SomenteConferir = 1
                SELECT @Sucesso = 1,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK') AS NVARCHAR(10)) + N' parcela(s) prontas para reajustar ('
                                 + FORMAT((SELECT SUM(VALOR_ANTES) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N' passam a '
                                 + FORMAT((SELECT SUM(VALOR_DEPOIS) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficam de fora' ELSE N'' END + N'.';
        END;

        -- Gravação
        IF @Mensagem = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Outro reajuste está em andamento. Tente de novo em alguns segundos.';
            END
            ELSE IF EXISTS (SELECT 1 FROM #P x INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = x.ID_PARCELA
                            WHERE x.SITUACAO = 'OK' AND (p.VALOR <> x.VALOR_ANTES OR p.SITUACAO <> 'ABERTA'))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Alguma parcela mudou enquanto a prévia estava aberta. Abra a prévia de novo.';
            END
            ELSE
            BEGIN
                SET @DescLote = N'Reajuste ' + @CodIndice + N' ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7)
                              + N' (vencimentos a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N')';
                EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE', @Descricao = @DescLote,
                     @TabelaReferencia = N'FIN.Reajuste', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

                INSERT INTO FIN.Reajuste (ID_INDICE, MES_INDICE, NUMERO_INDICE, VENCIMENTO_DE, INCLUI_VENCIDAS, ID_EMPRESA, QTD_PARCELAS, VALOR_ANTES, VALOR_DEPOIS, ID_LOTE, USUARIO_CRIACAO)
                SELECT @IdIndice, @MesIndice, @Numero, @VencDe, @Vencidas, @IdEmpresa, COUNT(*), SUM(VALOR_ANTES), SUM(VALOR_DEPOIS), @IdLote, @Usuario
                FROM #P WHERE SITUACAO = 'OK';
                SET @IdReajuste = SCOPE_IDENTITY();

                INSERT INTO FIN.Reajuste_Item (ID_REAJUSTE, ID_PARCELA, ID_LANCAMENTO, NUMERO_INDICE_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES_ANTES, ULTIMO_FATOR_ANTES, DT_ULTIMO_ANTES)
                SELECT @IdReajuste, ID_PARCELA, ID_LANCAMENTO, NUMERO_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO
                FROM #P WHERE SITUACAO = 'OK';

                UPDATE p SET p.VALOR = x.VALOR_DEPOIS, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela p INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA WHERE x.SITUACAO = 'OK';

                UPDATE l SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento l
                INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO IN (SELECT ID_LANCAMENTO FROM #P WHERE SITUACAO = 'OK') AND p.SITUACAO <> 'CANCELADA'
                            GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
                WHERE l.VALOR_TOTAL <> s.TOTAL;

                UPDATE r SET r.ULTIMO_MES_INDICE = @MesIndice, r.ULTIMO_FATOR = x.FATOR, r.DT_ULTIMO_REAJUSTE = SYSDATETIME(),
                             r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela_Reajuste r INNER JOIN #P x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.SITUACAO = 'OK';

                SET @QtdReajustadas = (SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK');
                EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdReajustadas;
                COMMIT TRANSACTION;

                SELECT @Sucesso = 1,
                       @Mensagem = CAST(@QtdReajustadas AS NVARCHAR(10)) + N' parcela(s) reajustada(s) com o ' + @CodIndice + N' de '
                                 + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' (reajuste nº ' + CAST(@IdReajuste AS NVARCHAR(10)) + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficaram de fora' ELSE N'' END + N'.';
            END;
        END;

        IF ISNULL(@SemResultado, 0) = 0
            SELECT x.ID_PARCELA, x.ID_LANCAMENTO, x.ID_EMPRESA, x.EMPRESA, x.OBRA, x.UNIDADE, x.CLIENTE, x.TIPO_PARCELA, x.NUMERO, x.QTD, x.DT_VENCIMENTO,
                   x.VALOR_BASE, x.MES_BASE, x.NUMERO_BASE, x.FATOR, x.VALOR_ANTES, x.VALOR_DEPOIS, CAST(x.VALOR_DEPOIS - x.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
                   x.SITUACAO, x.MENSAGEM, @Numero AS NUMERO_INDICE, @VencDe AS VENCIMENTO_DE, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @IdReajuste AS ID_REAJUSTE
            FROM #P x
            ORDER BY CASE x.SITUACAO WHEN 'FORA' THEN 0 WHEN 'OK' THEN 1 ELSE 2 END, x.EMPRESA, x.OBRA, x.CLIENTE, x.DT_VENCIMENTO;
        DROP TABLE IF EXISTS #P;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Mensagem = N'Não foi possível reajustar as parcelas. O erro foi registrado para análise.', @IdReajuste = NULL, @QtdReajustadas = 0;
        IF ISNULL(@SemResultado, 0) = 0
            SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL;
        DROP TABLE IF EXISTS #P;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Desfazer.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Desfaz um reajuste das parcelas de venda (P33a2): volta o valor
                de antes em cada parcela e no lançamento e o último mês e fator
                da FIN.Parcela_Reajuste. Tudo ou nada: só o reajuste mais novo
                do índice (os de cima dependem dele) e só se nenhuma parcela
                mudou depois (baixa, alteração na ficha ou outro reajuste);
                a recusa lista quantas mudaram. Motivo obrigatório.
                @SomenteConferir = 1: só diz se dá para desfazer.
                Permissão: DESFAZER na tela FIN_REAJUSTE.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_PARCELAS, QTD_MUDARAM.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Desfazer]
    @IdUsuario        INT,
    @IdReajuste       INT,
    @Motivo           NVARCHAR(400) = N'',
    @SomenteConferir  BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Desfazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa NVARCHAR(400) = N'', @Situacao VARCHAR(10), @IdIndice INT, @Mes DATE, @Qtd INT = 0, @Mudaram INT = 0, @IdLote BIGINT, @Nulo BIGINT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SELECT @Situacao = r.SITUACAO, @IdIndice = r.ID_INDICE, @Mes = r.MES_INDICE FROM FIN.Reajuste r WHERE r.ID_REAJUSTE = @IdReajuste;
        SELECT @Qtd = COUNT(*),
               @Mudaram = SUM(CASE WHEN p.VALOR <> i.VALOR_DEPOIS OR p.SITUACAO <> 'ABERTA' OR p.VALOR_BAIXADO <> 0 THEN 1 ELSE 0 END)
        FROM FIN.Reajuste_Item i INNER JOIN FIN.Parcela p ON p.ID_PARCELA = i.ID_PARCELA
        WHERE i.ID_REAJUSTE = @IdReajuste;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'DESFAZER') = 0
            SET @Recusa = N'Você não tem permissão para desfazer reajustes.';
        ELSE IF @Situacao IS NULL
            SET @Recusa = N'Reajuste não encontrado.';
        ELSE IF @Situacao <> 'APLICADO'
            SET @Recusa = N'Este reajuste já foi desfeito.';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.SITUACAO = 'APLICADO' AND r.ID_REAJUSTE <> @IdReajuste
                          AND (r.MES_INDICE > @Mes OR (r.MES_INDICE = @Mes AND r.ID_REAJUSTE > @IdReajuste)))
            SET @Recusa = N'Há um reajuste mais novo deste índice: desfaça o mais novo primeiro.';
        ELSE IF @Mudaram > 0
            SET @Recusa = CAST(@Mudaram AS NVARCHAR(10)) + N' parcela(s) mudaram depois do reajuste (baixa ou alteração): não dá para desfazer.';
        ELSE IF @SomenteConferir = 0 AND @Motivo = N''
            SET @Recusa = N'Informe o motivo para desfazer o reajuste.';

        IF @Recusa <> N'' OR ISNULL(@SomenteConferir, 0) = 1
        BEGIN
            SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CASE WHEN @Recusa <> N'' THEN @Recusa ELSE CAST(@Qtd AS NVARCHAR(10)) + N' parcela(s) voltam ao valor de antes.' END AS MENSAGEM,
                   @Qtd AS QTD_PARCELAS, ISNULL(@Mudaram, 0) AS QTD_MUDARAM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @IdLote = (SELECT r.ID_LOTE FROM FIN.Reajuste r WHERE r.ID_REAJUSTE = @IdReajuste);
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
        BEGIN TRANSACTION;

        UPDATE p SET p.VALOR = i.VALOR_ANTES, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela p INNER JOIN FIN.Reajuste_Item i ON i.ID_PARCELA = p.ID_PARCELA
        WHERE i.ID_REAJUSTE = @IdReajuste;

        UPDATE l SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Lancamento l
        INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                    WHERE p.ID_LANCAMENTO IN (SELECT i.ID_LANCAMENTO FROM FIN.Reajuste_Item i WHERE i.ID_REAJUSTE = @IdReajuste) AND p.SITUACAO <> 'CANCELADA'
                    GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
        WHERE l.VALOR_TOTAL <> s.TOTAL;

        UPDATE r SET r.ULTIMO_MES_INDICE = i.ULTIMO_MES_ANTES, r.ULTIMO_FATOR = i.ULTIMO_FATOR_ANTES, r.DT_ULTIMO_REAJUSTE = i.DT_ULTIMO_ANTES,
                     r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela_Reajuste r INNER JOIN FIN.Reajuste_Item i ON i.ID_PARCELA = r.ID_PARCELA
        WHERE i.ID_REAJUSTE = @IdReajuste;

        UPDATE FIN.Reajuste
           SET SITUACAO = 'DESFEITO', MOTIVO_DESFEITO = @Motivo, DT_DESFEITO = SYSDATETIME(), USUARIO_DESFEITO = @Usuario,
               DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
        WHERE ID_REAJUSTE = @IdReajuste;

        COMMIT TRANSACTION;
        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(@Qtd AS NVARCHAR(10)) + N' parcela(s) voltaram ao valor de antes do reajuste.' AS MENSAGEM,
               @Qtd AS QTD_PARCELAS, 0 AS QTD_MUDARAM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, N'Não foi possível desfazer o reajuste. O erro foi registrado para análise.' AS MENSAGEM, 0 AS QTD_PARCELAS, 0 AS QTD_MUDARAM;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Histórico dos reajustes das parcelas de venda (P33a2), do mais
                novo para o mais antigo: índice e mês, número-índice, a partir
                de qual vencimento, empresa, quantidade, total antes e depois,
                situação, quem fez e quando, e se ainda dá para desfazer
                (PODE_DESFAZER: o mais novo do índice, aplicado, sem parcela que
                mudou depois). @Meses = quantos meses para trás (padrão 24).
                Permissão: VER em FIN_REAJUSTE. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Listar]
    @IdUsuario  INT,
    @Meses      INT = 24
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os reajustes.', 1;
        SET @Meses = CASE WHEN ISNULL(@Meses, 24) BETWEEN 1 AND 600 THEN @Meses ELSE 24 END;

        SELECT r.ID_REAJUSTE, i.CODIGO AS INDICE, r.MES_INDICE, r.NUMERO_INDICE, r.VENCIMENTO_DE, r.INCLUI_VENCIDAS, r.ID_EMPRESA,
               ISNULL(NULLIF(e.NOME_FANTASIA, N''), ISNULL(e.RAZAO_SOCIAL, N'Todas')) AS EMPRESA,
               r.QTD_PARCELAS, r.VALOR_ANTES, r.VALOR_DEPOIS, CAST(r.VALOR_DEPOIS - r.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
               r.SITUACAO, r.MOTIVO_DESFEITO, r.DT_DESFEITO, r.USUARIO_DESFEITO, r.ID_LOTE, r.DT_CRIACAO, r.USUARIO_CRIACAO,
               CAST(CASE WHEN r.SITUACAO = 'APLICADO'
                          AND NOT EXISTS (SELECT 1 FROM FIN.Reajuste x WHERE x.ID_INDICE = r.ID_INDICE AND x.SITUACAO = 'APLICADO' AND x.ID_REAJUSTE <> r.ID_REAJUSTE
                                            AND (x.MES_INDICE > r.MES_INDICE OR (x.MES_INDICE = r.MES_INDICE AND x.ID_REAJUSTE > r.ID_REAJUSTE)))
                          AND NOT EXISTS (SELECT 1 FROM FIN.Reajuste_Item it INNER JOIN FIN.Parcela p ON p.ID_PARCELA = it.ID_PARCELA
                                          WHERE it.ID_REAJUSTE = r.ID_REAJUSTE AND (p.VALOR <> it.VALOR_DEPOIS OR p.SITUACAO <> 'ABERTA' OR p.VALOR_BAIXADO <> 0))
                         THEN 1 ELSE 0 END AS BIT) AS PODE_DESFAZER
        FROM FIN.Reajuste r WITH (NOLOCK)
        INNER JOIN CAD.Indice i WITH (NOLOCK) ON i.ID_INDICE = r.ID_INDICE
        LEFT JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = r.ID_EMPRESA
        WHERE r.DT_CRIACAO >= DATEADD(MONTH, -@Meses, SYSDATETIME())
        ORDER BY r.MES_INDICE DESC, r.ID_REAJUSTE DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os reajustes. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Planilha_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Planilha_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Linhas da planilha das parcelas de venda de um mês (P33a2,
                pedido da Renata: "data de vencimento, tipo de parcela, nº da
                parcela, nome do cliente e valor da parcela a vencer, para o
                mês seguinte ao reajuste"): todas as parcelas de venda
                (FIN.Parcela_Reajuste) ABERTAS ou PARCIAIS que vencem no mês
                @MesVencimento (padrão: o mês seguinte ao atual), as que sofrem
                reajuste e as de valor fixo, com a empresa, a obra e a unidade
                (para a planilha por empresa) e o saldo. Tipo pelo parâmetro
                FIN_REAJUSTE_TIPO_PARCELA (ACCESS ou ARRUMADO). @IdEmpresa
                limita a uma empresa. Permissão: EXPORTAR em FIN_REAJUSTE.
                Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Planilha_Listar]
    @IdUsuario      INT,
    @MesVencimento  DATE = NULL,
    @IdEmpresa      INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Planilha_Listar]';
    DECLARE @De DATE, @Ate DATE, @Modo VARCHAR(10);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'EXPORTAR') = 0
            THROW 50001, N'Você não tem permissão para gerar a planilha das parcelas.', 1;

        SET @De  = DATEFROMPARTS(YEAR(ISNULL(@MesVencimento, DATEADD(MONTH, 1, SYSDATETIME()))), MONTH(ISNULL(@MesVencimento, DATEADD(MONTH, 1, SYSDATETIME()))), 1);
        SET @Ate = EOMONTH(@De);
        SET @Modo = CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_REAJUSTE_TIPO_PARCELA'), N'ACCESS')))) = N'ARRUMADO' THEN 'ARRUMADO' ELSE 'ACCESS' END;

        SELECT ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)                                    AS EMPRESA,
               ISNULL(NULLIF(va.OBRA, N''), ISNULL(CONVERT(NVARCHAR(20), c.CODIGO) + N' - ' + c.DESCRICAO, N'')) AS OBRA,
               ISNULL(va.IMOVEL, N'')                                                                 AS UNIDADE,
               p.DT_VENCIMENTO,
               FIN.fn_FIN_Tipo_Parcela_Nome(r.TIPO_PARCELA, @Modo)                                     AS TIPO_PARCELA,
               CONVERT(NVARCHAR(5), ISNULL(r.NUMERO_PARCELA, p.NUMERO)) + N'/' + CONVERT(NVARCHAR(5), ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS)) AS NUMERO_PARCELA,
               ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N''))                                    AS CLIENTE,
               p.VALOR,
               p.SALDO,
               r.SOFRE_REAJUSTE,
               r.ULTIMO_MES_INDICE,
               r.ULTIMO_FATOR,
               p.ID_PARCELA, l.ID_LANCAMENTO, l.ID_EMPRESA, @De AS MES_VENCIMENTO
        FROM FIN.Parcela_Reajuste r WITH (NOLOCK)
        INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = r.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN CAD.Empresa e    WITH (NOLOCK) ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT JOIN CAD.Centro_Custo c WITH (NOLOCK) ON c.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT JOIN FIN.Lancamento_Venda_Access va WITH (NOLOCK) ON va.ID_LANCAMENTO = l.ID_LANCAMENTO
        WHERE p.DT_VENCIMENTO BETWEEN @De AND @Ate
          AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
          AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
          AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
        ORDER BY ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL), p.DT_VENCIMENTO, ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N'')), p.ID_PARCELA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível montar a planilha das parcelas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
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
  Changelog:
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
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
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
        ('FIN_REAJUSTE_MESES_APOS_INDICE', N'2', 'INTEIRO',
         N'Reajuste das parcelas de venda: o índice de um mês reajusta as parcelas que vencem a partir de quantos meses depois (2 = o INCC-M de novembro, aplicado em dezembro, vale para os vencimentos a partir de janeiro).', 1, N''),
        ('FIN_REAJUSTE_VENCIDAS', N'N', 'SN',
         N'Reajuste das parcelas de venda: S = reajusta também as parcelas vencidas e não pagas (como o Access fazia); N = vencida fica com o valor do mês do vencimento (contrato, cláusula 7ª).', 1, N''),
        ('FIN_REAJUSTE_CASAS_FATOR', N'8', 'INTEIRO',
         N'Reajuste das parcelas de venda: casas decimais do fator (número-índice do mês ÷ número-índice da data-base). O valor da parcela fica sempre com 2 casas.', 1, N''),
        ('FIN_REAJUSTE_TIPO_PARCELA', N'ACCESS', 'TEXTO',
         N'Planilha das parcelas: ACCESS = tipo de parcela como veio do Access; ARRUMADO = nome padrão (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva) com o número.', 1, N'ACCESS;ARRUMADO')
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

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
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
FROM (VALUES (CAST('FIN_ARQUIVO_MORTO' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('FIN_ARQUIVO_MORTO', 'EXPORTAR')) v (ITEM, ACAO)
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
GO

PRINT N'Pacote p33a2 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
