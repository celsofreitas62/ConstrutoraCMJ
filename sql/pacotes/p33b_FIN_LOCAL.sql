/*******************************************************************************
  Pacote      : P33b - livro caixa contabil: FIN.Livro_Abertura, linhas e aberturas (fonte unica), listar e resumo; parametros FIN_LIVRO_*; tela FIN_LIVRO_CAIXA desligada; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p33a1 a p33a3 já rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/local/P33b_Habilitar_Livro_Caixa_LOCAL.sql e sql/testes/FIN/P33b_Homologacao_Livro_Caixa.sql.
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
-- Arquivo: sql/objetos/FIN/FIN.Livro_Abertura.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Livro_Abertura]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Saldo de abertura do livro caixa contábil (P33b), por empresa
                (ID_CONTA vazio = saldo da empresa) ou por conta. Vale no modo
                INTEGRADOS (FIN_LIVRO_MODO): a partir de DT_ABERTURA o saldo do
                livro = VALOR + linhas do dia em diante; linhas anteriores ficam
                como histórico (não contam no saldo), como o saldo inicial da
                conta bancária. No modo REAL vale o saldo inicial da própria
                conta (BANCO.Conta). Informado pela administradora (saldo que a
                contabilidade tem no dia) ou vindo da migração.
                ORIGEM: INFORMADO ou MIGRACAO.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Livro_Abertura]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Livro_Abertura]
    (
        ID_LIVRO_ABERTURA  INT            IDENTITY(1,1) NOT NULL,
        ID_EMPRESA         INT            NOT NULL,
        ID_CONTA           INT            NULL,
        DT_ABERTURA        DATE           NOT NULL,
        VALOR              DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Livro_Abertura_VALOR      DEFAULT (0),
        ORIGEM             VARCHAR(10)    NOT NULL CONSTRAINT DF_Livro_Abertura_ORIGEM     DEFAULT ('INFORMADO'),
        OBSERVACAO         NVARCHAR(400)  NOT NULL CONSTRAINT DF_Livro_Abertura_OBSERVACAO DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Livro_Abertura_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Livro_Abertura_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Livro_Abertura         PRIMARY KEY CLUSTERED (ID_LIVRO_ABERTURA),
        CONSTRAINT FK_Livro_Abertura_Empresa FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Livro_Abertura_Conta   FOREIGN KEY (ID_CONTA)   REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Livro_Abertura_ORIGEM  CHECK (ORIGEM IN ('INFORMADO', 'MIGRACAO'))
    );
    CREATE UNIQUE INDEX UQ_Livro_Abertura_EMPRESA ON [FIN].[Livro_Abertura] (ID_EMPRESA) WHERE ID_CONTA IS NULL;
    CREATE UNIQUE INDEX UQ_Livro_Abertura_CONTA   ON [FIN].[Livro_Abertura] (ID_EMPRESA, ID_CONTA) WHERE ID_CONTA IS NOT NULL;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Livro_Linhas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Livro_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Fonte única das linhas do livro caixa contábil (P33b), até
                @DtAte (todo o histórico; quem chama separa saldo anterior e
                período). VALOR positivo = entrada, negativo = saída.
                @Modo (parâmetro FIN_LIVRO_MODO, escolha do Celso 06/12/2026):
                  INTEGRADOS (padrão, como o "Extrato Movimento Contábil" do
                    Access): baixas dos lançamentos COMPLETA (e SO_CONTABIL com
                    @IncluiSoContabil = 1), da empresa DO LANÇAMENTO, só em
                    centro contábil com @SoCentroContabil = 1 (sem centro =
                    entra), em qualquer conta (as "só contábil" nem passam no
                    banco); transferências só do lado das contas "Caixa
                    contábil" (@CaixaContabil = descrição da conta: os antigos
                    créditos e débitos soltos); tarifas bancárias.
                  REAL: tudo o que passou nas contas da empresa (empresa DA
                    CONTA): baixas que geraram movimento (detalhadas: o
                    pagamento em lote vira uma linha por baixa), transferências
                    (as duas pontas), tarifas e ajustes. Soma igual à do
                    BANCO.Movimento (o saldo inicial da conta fica de fora).
                CONTA_SALDO = 0: linha antes do início do saldo (REAL: antes do
                DT_SALDO_INICIAL da conta; INTEGRADOS: antes da abertura em
                FIN.Livro_Abertura da conta, senão da empresa): aparece como
                histórico e não mexe no saldo.
                ESTORNADO = 1: faz parte de um par de estorno (o original e o
                inverso; o par soma zero).
                ORDEM: desempate dentro do dia (baixa, depois movimento).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).

  Homologação (LOCAL):
    -- SELECT TOP 50 * FROM FIN.fn_FIN_Livro_Linhas(29, '2026-10-31', 'INTEGRADOS', N'Caixa contábil', 1, 1) ORDER BY DATA DESC;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Livro_Linhas]
(
    @IdEmpresa         INT,
    @DtAte             DATE,
    @Modo              VARCHAR(10),
    @CaixaContabil     NVARCHAR(60),
    @SoCentroContabil  BIT,
    @IncluiSoContabil  BIT
)
RETURNS TABLE
AS
RETURN
    WITH Base AS
    (
        -- Baixas (os dois modos)
        SELECT CASE WHEN @Modo = 'REAL' THEN k.ID_EMPRESA ELSE l.ID_EMPRESA END AS ID_EMPRESA,
               b.ID_CONTA,
               b.DT_PAGAMENTO                                               AS DATA,
               CAST('BAIXA' AS VARCHAR(15))                                 AS ORIGEM,
               b.ID_BAIXA, l.ID_LANCAMENTO, b.ID_PARCELA,
               CAST(NULL AS BIGINT)                                         AS ID_TRANSFERENCIA,
               b.ID_MOVIMENTO,
               CAST(l.TIPO AS CHAR(1))                                      AS TIPO_LANCAMENTO,
               l.ID_PESSOA, l.ID_PLANO_CONTA, l.ID_CENTRO_CUSTO,
               CAST(ISNULL(NULLIF(l.DOCUMENTO, N''), ISNULL(m.DOCUMENTO, N'')) AS NVARCHAR(40)) AS DOCUMENTO,
               CAST(ISNULL(l.HISTORICO, N'') AS NVARCHAR(400))              AS HISTORICO,
               CAST(CASE WHEN l.TIPO = 'R' THEN b.VALOR_LIQUIDO ELSE -b.VALOR_LIQUIDO END AS DECIMAL(18,2)) AS VALOR,
               CAST(CASE WHEN b.ID_BAIXA_ESTORNADA IS NOT NULL
                           OR EXISTS (SELECT 1 FROM FIN.Baixa e WITH (NOLOCK) WHERE e.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
                         THEN 1 ELSE 0 END AS BIT)                          AS ESTORNADO,
               CAST(l.INTEGRACAO AS VARCHAR(12))                            AS INTEGRACAO,
               CAST(NULL AS INT)                                            AS ID_CONTA_OUTRA,
               b.ID_LOTE,
               CAST(1 AS TINYINT)                                           AS ORDEM,
               b.ID_BAIXA                                                   AS ID_ORDEM
        FROM FIN.Baixa b WITH (NOLOCK)
        INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l  WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN BANCO.Conta k     WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        WHERE b.DT_PAGAMENTO <= @DtAte
          AND (   (@Modo = 'REAL' AND b.ID_MOVIMENTO IS NOT NULL AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa))
               OR (@Modo <> 'REAL'
                   AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
                   AND (l.INTEGRACAO = 'COMPLETA' OR (l.INTEGRACAO = 'SO_CONTABIL' AND ISNULL(@IncluiSoContabil, 1) = 1))
                   AND (ISNULL(@SoCentroContabil, 1) = 0 OR ISNULL(cc.CONTABIL, 1) = 1)))

        UNION ALL

        -- Movimentos que não são baixa
        SELECT k.ID_EMPRESA, m.ID_CONTA, m.DT_MOVIMENTO,
               CAST(m.TIPO AS VARCHAR(15)),
               CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT),
               m.ID_TRANSFERENCIA, m.ID_MOVIMENTO,
               CAST('' AS CHAR(1)),
               CAST(NULL AS INT), CAST(NULL AS INT), CAST(NULL AS INT),
               CAST(ISNULL(m.DOCUMENTO, N'') AS NVARCHAR(40)),
               CAST(ISNULL(m.HISTORICO, N'') AS NVARCHAR(400)),
               m.VALOR,
               CAST(CASE WHEN m.SITUACAO = 'ESTORNADO' THEN 1 ELSE 0 END AS BIT),
               CAST('' AS VARCHAR(12)),
               CASE WHEN t.ID_CONTA_ORIGEM = m.ID_CONTA THEN t.ID_CONTA_DESTINO ELSE t.ID_CONTA_ORIGEM END,
               m.ID_LOTE,
               CAST(2 AS TINYINT),
               m.ID_MOVIMENTO
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = m.ID_CONTA
        LEFT  JOIN FIN.Transferencia t WITH (NOLOCK) ON t.ID_TRANSFERENCIA = m.ID_TRANSFERENCIA
        WHERE m.DT_MOVIMENTO <= @DtAte
          AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa)
          AND (   (@Modo = 'REAL' AND m.TIPO IN ('TRANSFERENCIA', 'TARIFA', 'AJUSTE'))
               OR (@Modo <> 'REAL' AND (m.TIPO = 'TARIFA'
                                        OR (m.TIPO = 'TRANSFERENCIA' AND k.DESCRICAO = ISNULL(@CaixaContabil, N'')))))
    )
    SELECT x.ID_EMPRESA, x.ID_CONTA, x.DATA, x.ORIGEM, x.ID_BAIXA, x.ID_LANCAMENTO, x.ID_PARCELA, x.ID_TRANSFERENCIA,
           x.ID_MOVIMENTO, x.TIPO_LANCAMENTO, x.ID_PESSOA, x.ID_PLANO_CONTA, x.ID_CENTRO_CUSTO, x.DOCUMENTO, x.HISTORICO,
           x.VALOR, x.ESTORNADO, x.INTEGRACAO, x.ID_CONTA_OUTRA, x.ID_LOTE, x.ORDEM, x.ID_ORDEM,
           CAST(CASE WHEN @Modo = 'REAL'
                     THEN CASE WHEN k.DT_SALDO_INICIAL IS NULL OR x.DATA >= k.DT_SALDO_INICIAL THEN 1 ELSE 0 END
                     ELSE CASE WHEN ab.DT_ABERTURA IS NULL OR x.DATA >= ab.DT_ABERTURA THEN 1 ELSE 0 END
                END AS BIT) AS CONTA_SALDO
    FROM Base x
    INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = x.ID_CONTA
    OUTER APPLY (SELECT TOP 1 a.DT_ABERTURA
                 FROM FIN.Livro_Abertura a WITH (NOLOCK)
                 WHERE a.ID_EMPRESA = x.ID_EMPRESA AND (a.ID_CONTA = x.ID_CONTA OR a.ID_CONTA IS NULL)
                 ORDER BY CASE WHEN a.ID_CONTA IS NULL THEN 1 ELSE 0 END) ab;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Livro_Aberturas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Livro_Aberturas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Saldos de abertura do livro caixa contábil (P33b) até @DtAte,
                no mesmo formato de conta/data/valor das linhas
                (FIN.fn_FIN_Livro_Linhas): INTEGRADOS = FIN.Livro_Abertura
                (ID_CONTA vazio = abertura da empresa); REAL = saldo inicial de
                cada conta da empresa (BANCO.Conta, com data). Não é entrada nem
                saída: só compõe o saldo.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Livro_Aberturas]
(
    @IdEmpresa  INT,
    @DtAte      DATE,
    @Modo       VARCHAR(10)
)
RETURNS TABLE
AS
RETURN
    SELECT a.ID_EMPRESA, a.ID_CONTA, a.DT_ABERTURA AS DATA, a.VALOR,
           CAST(CASE WHEN a.ORIGEM = 'MIGRACAO' THEN N'Saldo de abertura (migração)' ELSE N'Saldo de abertura' END
                + CASE WHEN a.OBSERVACAO <> N'' THEN N' - ' + a.OBSERVACAO ELSE N'' END AS NVARCHAR(400)) AS HISTORICO
    FROM FIN.Livro_Abertura a WITH (NOLOCK)
    WHERE @Modo <> 'REAL'
      AND a.DT_ABERTURA <= @DtAte
      AND (@IdEmpresa IS NULL OR a.ID_EMPRESA = @IdEmpresa)
    UNION ALL
    SELECT k.ID_EMPRESA, k.ID_CONTA, k.DT_SALDO_INICIAL, k.SALDO_INICIAL, CAST(N'Saldo inicial da conta' AS NVARCHAR(400))
    FROM BANCO.Conta k WITH (NOLOCK)
    WHERE @Modo = 'REAL'
      AND k.DT_SALDO_INICIAL IS NOT NULL
      AND k.DT_SALDO_INICIAL <= @DtAte
      AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Caixa_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Caixa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Linhas do livro caixa contábil no período (P33b, pedido da
                Renata): por empresa (@IdEmpresa vazio = todas), em ordem de
                data, com conta, documento, parceiro, plano de contas, centro,
                histórico, ENTRADA, SAIDA, SALDO_CONTA e SALDO_EMPRESA
                acumulados (a partir do saldo anterior). Linhas pela fonte
                única FIN.fn_FIN_Livro_Linhas + aberturas
                (FIN.fn_FIN_Livro_Aberturas); modo pelo parâmetro
                FIN_LIVRO_MODO (INTEGRADOS = como o Access; REAL = movimento
                real das contas), @Modo só para conferência.
                ORIGEM: BAIXA, TRANSFERENCIA, TARIFA, AJUSTE ou ABERTURA (saldo
                de abertura dentro do período: não é entrada nem saída).
                CONTA_SALDO = 0: histórico antes da abertura (não mexe no
                saldo). @OcultarEstornados e @Texto só escondem linhas (os
                saldos contam tudo). Todas as linhas trazem o MODO.
                Período padrão: mês anterior; no máximo FIN_LIVRO_MAX_DIAS.
                Permissão: VER em FIN_LIVRO_CAIXA (recusa por THROW 50001).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = 2, @IdEmpresa = 29, @DtDe = '2026-10-01', @DtAte = '2026-10-31';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Caixa_Listar]
    @IdUsuario          INT,
    @IdEmpresa          INT            = NULL,
    @DtDe               DATE           = NULL,
    @DtAte              DATE           = NULL,
    @IdConta            INT            = NULL,
    @OcultarEstornados  BIT            = 0,
    @Texto              NVARCHAR(100)  = NULL,
    @Modo               VARCHAR(10)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc          NVARCHAR(128) = N'[FIN].[FIN_Livro_Caixa_Listar]';
    DECLARE @EtapaAtual        VARCHAR(100)  = 'Permissão';
    DECLARE @MaxDias           INT;
    DECLARE @CaixaContabil     NVARCHAR(60);
    DECLARE @SoCentroContabil  BIT;
    DECLARE @IncluiSoContabil  BIT;

    DROP TABLE IF EXISTS #L;
    DROP TABLE IF EXISTS #SA;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o livro caixa contábil.', 1;

        SET @EtapaAtual = 'Período';
        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_MAX_DIAS'), 400);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período grande demais para o livro caixa: escolha no máximo o número de dias do parâmetro FIN_LIVRO_MAX_DIAS.', 1;
        IF @IdEmpresa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            THROW 50001, N'Empresa não encontrada.', 1;

        SET @Modo = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Modo)), ''), ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_MODO'), 'INTEGRADOS')));
        IF @Modo NOT IN ('INTEGRADOS', 'REAL')
            THROW 50001, N'Modo do livro caixa inválido (use INTEGRADOS ou REAL).', 1;
        SET @CaixaContabil    = ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_CAIXA_CONTABIL'), N'Caixa contábil');
        SET @SoCentroContabil = CASE WHEN ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_SO_CENTRO_CONTABIL'), 'S') = 'S' THEN 1 ELSE 0 END;
        SET @IncluiSoContabil = CASE WHEN ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_INCLUI_SO_CONTABIL'), 'S') = 'S' THEN 1 ELSE 0 END;

        SET @EtapaAtual = 'Linhas';
        CREATE TABLE #L
        (
            SEQ               INT IDENTITY(1,1) NOT NULL,
            ID_EMPRESA        INT            NOT NULL,
            ID_CONTA          INT            NULL,
            DATA              DATE           NOT NULL,
            ORIGEM            VARCHAR(15)    NOT NULL,
            ID_BAIXA          BIGINT         NULL,
            ID_LANCAMENTO     BIGINT         NULL,
            ID_PARCELA        BIGINT         NULL,
            ID_TRANSFERENCIA  BIGINT         NULL,
            ID_MOVIMENTO      BIGINT         NULL,
            TIPO_LANCAMENTO   CHAR(1)        NOT NULL,
            ID_PESSOA         INT            NULL,
            ID_PLANO_CONTA    INT            NULL,
            ID_CENTRO_CUSTO   INT            NULL,
            DOCUMENTO         NVARCHAR(40)   NOT NULL,
            HISTORICO         NVARCHAR(400)  NOT NULL,
            VALOR             DECIMAL(18,2)  NOT NULL,
            ESTORNADO         BIT            NOT NULL,
            INTEGRACAO        VARCHAR(12)    NOT NULL,
            ID_CONTA_OUTRA    INT            NULL,
            ORDEM             TINYINT        NOT NULL,
            ID_ORDEM          BIGINT         NOT NULL,
            CONTA_SALDO       BIT            NOT NULL
        );

        INSERT INTO #L (ID_EMPRESA, ID_CONTA, DATA, ORIGEM, ID_BAIXA, ID_LANCAMENTO, ID_PARCELA, ID_TRANSFERENCIA, ID_MOVIMENTO, TIPO_LANCAMENTO,
                        ID_PESSOA, ID_PLANO_CONTA, ID_CENTRO_CUSTO, DOCUMENTO, HISTORICO, VALOR, ESTORNADO, INTEGRACAO, ID_CONTA_OUTRA, ORDEM, ID_ORDEM, CONTA_SALDO)
        SELECT f.ID_EMPRESA, f.ID_CONTA, f.DATA, f.ORIGEM, f.ID_BAIXA, f.ID_LANCAMENTO, f.ID_PARCELA, f.ID_TRANSFERENCIA, f.ID_MOVIMENTO, ISNULL(f.TIPO_LANCAMENTO, ''),
               f.ID_PESSOA, f.ID_PLANO_CONTA, f.ID_CENTRO_CUSTO, ISNULL(f.DOCUMENTO, N''), ISNULL(f.HISTORICO, N''), ISNULL(f.VALOR, 0), ISNULL(f.ESTORNADO, 0),
               ISNULL(f.INTEGRACAO, ''), f.ID_CONTA_OUTRA, f.ORDEM, f.ID_ORDEM, f.CONTA_SALDO
        FROM FIN.fn_FIN_Livro_Linhas(@IdEmpresa, @DtAte, @Modo, @CaixaContabil, @SoCentroContabil, @IncluiSoContabil) f
        WHERE (@IdConta IS NULL OR f.ID_CONTA = @IdConta)
        UNION ALL
        SELECT a.ID_EMPRESA, a.ID_CONTA, a.DATA, 'ABERTURA', NULL, NULL, NULL, NULL, NULL, '', NULL, NULL, NULL, N'', ISNULL(a.HISTORICO, N''),
               ISNULL(a.VALOR, 0), 0, '', NULL, 0, 0, 1
        FROM FIN.fn_FIN_Livro_Aberturas(@IdEmpresa, @DtAte, @Modo) a
        WHERE (@IdConta IS NULL OR a.ID_CONTA = @IdConta);

        SET @EtapaAtual = 'Saldo anterior';
        SELECT l.ID_EMPRESA, l.ID_CONTA, CAST(SUM(l.VALOR) AS DECIMAL(18,2)) AS SALDO
        INTO #SA
        FROM #L l
        WHERE l.DATA < @DtDe AND l.CONTA_SALDO = 1
        GROUP BY l.ID_EMPRESA, l.ID_CONTA;

        SET @Texto = NULLIF(LTRIM(RTRIM(ISNULL(@Texto, N''))), N'');

        SET @EtapaAtual = 'Consulta';
        ;WITH p AS
        (
            SELECT l.*,
                   CAST(ISNULL((SELECT s.SALDO FROM #SA s WHERE s.ID_EMPRESA = l.ID_EMPRESA AND ISNULL(s.ID_CONTA, -1) = ISNULL(l.ID_CONTA, -1)), 0)
                        + SUM(CASE WHEN l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END)
                          OVER (PARTITION BY l.ID_EMPRESA, l.ID_CONTA ORDER BY l.DATA, l.ORDEM, l.ID_ORDEM, l.SEQ ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS SALDO_CONTA,
                   CAST(ISNULL((SELECT SUM(s.SALDO) FROM #SA s WHERE s.ID_EMPRESA = l.ID_EMPRESA), 0)
                        + SUM(CASE WHEN l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END)
                          OVER (PARTITION BY l.ID_EMPRESA ORDER BY l.DATA, l.ORDEM, l.ID_ORDEM, l.SEQ ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS SALDO_EMPRESA
            FROM #L l
            WHERE l.DATA BETWEEN @DtDe AND @DtAte
        )
        SELECT CAST(@Modo AS VARCHAR(10)) AS MODO,
               p.ID_EMPRESA, CAST(ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS NVARCHAR(120)) AS EMPRESA,
               ISNULL(p.ID_CONTA, 0) AS ID_CONTA,
               CAST(CASE WHEN p.ID_CONTA IS NULL THEN N'(saldo da empresa)'
                         ELSE k.DESCRICAO + CASE WHEN k.ID_EMPRESA <> p.ID_EMPRESA THEN N' (' + ISNULL(NULLIF(ek.NOME_FANTASIA, N''), ek.RAZAO_SOCIAL) + N')' ELSE N'' END
                    END AS NVARCHAR(200)) AS CONTA,
               p.DATA, p.ORIGEM,
               ISNULL(p.ID_LANCAMENTO, 0) AS ID_LANCAMENTO, ISNULL(p.ID_BAIXA, 0) AS ID_BAIXA, ISNULL(p.ID_TRANSFERENCIA, 0) AS ID_TRANSFERENCIA,
               p.TIPO_LANCAMENTO, p.DOCUMENTO,
               CAST(ISNULL(CONVERT(NVARCHAR(10), pa.NUMERO) + N'/' + CONVERT(NVARCHAR(10), pa.QTD_PARCELAS), N'') AS NVARCHAR(30)) AS PARCELA,
               CAST(ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'') AS NVARCHAR(200)) AS PARCEIRO,
               CAST(ISNULL(CONVERT(NVARCHAR(12), pc.CODIGO) + N' ' + pc.DESCRICAO, N'') AS NVARCHAR(200)) AS PLANO,
               CAST(ISNULL(pc.CONTA_CONTABIL_REF, '') AS VARCHAR(30)) AS CONTA_CONTABIL_REF,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(200)) AS CENTRO,
               CAST(CASE WHEN p.ORIGEM = 'TRANSFERENCIA' AND p.HISTORICO = N'' THEN N'Transferência' ELSE p.HISTORICO END AS NVARCHAR(400)) AS HISTORICO,
               CAST(ISNULL(ko.DESCRICAO, N'') AS NVARCHAR(60)) AS OUTRA_CONTA,
               CAST(CASE WHEN p.ORIGEM <> 'ABERTURA' AND p.VALOR > 0 THEN p.VALOR ELSE 0 END AS DECIMAL(18,2)) AS ENTRADA,
               CAST(CASE WHEN p.ORIGEM <> 'ABERTURA' AND p.VALOR < 0 THEN -p.VALOR ELSE 0 END AS DECIMAL(18,2)) AS SAIDA,
               p.VALOR, p.SALDO_CONTA, p.SALDO_EMPRESA, p.ESTORNADO, p.CONTA_SALDO, p.INTEGRACAO
        FROM p
        INNER JOIN CAD.Empresa e        WITH (NOLOCK) ON e.ID_EMPRESA = p.ID_EMPRESA
        LEFT  JOIN BANCO.Conta k        WITH (NOLOCK) ON k.ID_CONTA = p.ID_CONTA
        LEFT  JOIN CAD.Empresa ek       WITH (NOLOCK) ON ek.ID_EMPRESA = k.ID_EMPRESA
        LEFT  JOIN BANCO.Conta ko       WITH (NOLOCK) ON ko.ID_CONTA = p.ID_CONTA_OUTRA
        LEFT  JOIN FIN.Parcela pa       WITH (NOLOCK) ON pa.ID_PARCELA = p.ID_PARCELA
        LEFT  JOIN CAD.Pessoa pe        WITH (NOLOCK) ON pe.ID_PESSOA = p.ID_PESSOA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta pc WITH (NOLOCK) ON pc.ID_PLANO_CONTA = p.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo cc  WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = p.ID_CENTRO_CUSTO
        WHERE (ISNULL(@OcultarEstornados, 0) = 0 OR p.ESTORNADO = 0)
          AND (@Texto IS NULL OR p.HISTORICO LIKE N'%' + @Texto + N'%' OR p.DOCUMENTO LIKE N'%' + @Texto + N'%'
               OR ISNULL(pe.NOME, N'') LIKE N'%' + @Texto + N'%' OR ISNULL(pe.NOME_FANTASIA, N'') LIKE N'%' + @Texto + N'%')
        ORDER BY EMPRESA, p.ID_EMPRESA, p.DATA, p.ORDEM, p.ID_ORDEM, p.SEQ;

        DROP TABLE IF EXISTS #L;
        DROP TABLE IF EXISTS #SA;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L;
            DROP TABLE IF EXISTS #SA;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível montar o livro caixa. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Caixa_Resumo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Caixa_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Resumo do livro caixa contábil no período (P33b): por empresa e
                conta (NIVEL CONTA), total da empresa (NIVEL EMPRESA) e total
                geral (NIVEL GERAL, só com todas as empresas): SALDO_ANTERIOR,
                ENTRADAS, SAIDAS, ABERTURA (saldo de abertura dentro do
                período), SALDO_FINAL e QTD_LINHAS. Mesmas linhas do
                FIN_Livro_Caixa_Listar (fonte única). Conferência com o banco
                (sugestão aprovada pelo Celso, 06/12/2026), só no nível CONTA:
                SALDO_SISTEMA (saldo da conta no sistema em @DtAte,
                BANCO.fn_BANCO_Conta_Saldo), SALDO_EXTRATO e DT_SALDO_EXTRATO
                (último OFX importado até @DtAte) e DIFERENCA_SISTEMA
                (SALDO_FINAL - SALDO_SISTEMA; no modo INTEGRADOS a diferença é
                o que não é integrado, só para conferência interna).
                Contas aparecem quando têm linha ou abertura até @DtAte (no
                modo REAL também as contas ativas da empresa).
                Permissão: VER em FIN_LIVRO_CAIXA (recusa por THROW 50001).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = 2, @DtDe = '2026-10-01', @DtAte = '2026-10-31';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Caixa_Resumo]
    @IdUsuario  INT,
    @IdEmpresa  INT          = NULL,
    @DtDe       DATE         = NULL,
    @DtAte      DATE         = NULL,
    @Modo       VARCHAR(10)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc          NVARCHAR(128) = N'[FIN].[FIN_Livro_Caixa_Resumo]';
    DECLARE @EtapaAtual        VARCHAR(100)  = 'Permissão';
    DECLARE @MaxDias           INT;
    DECLARE @CaixaContabil     NVARCHAR(60);
    DECLARE @SoCentroContabil  BIT;
    DECLARE @IncluiSoContabil  BIT;
    DECLARE @IdConta           INT = NULL;

    DROP TABLE IF EXISTS #L;
    DROP TABLE IF EXISTS #C;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o livro caixa contábil.', 1;

        SET @EtapaAtual = 'Período';
        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_MAX_DIAS'), 400);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período grande demais para o livro caixa: escolha no máximo o número de dias do parâmetro FIN_LIVRO_MAX_DIAS.', 1;
        IF @IdEmpresa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            THROW 50001, N'Empresa não encontrada.', 1;

        SET @Modo = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Modo)), ''), ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_MODO'), 'INTEGRADOS')));
        IF @Modo NOT IN ('INTEGRADOS', 'REAL')
            THROW 50001, N'Modo do livro caixa inválido (use INTEGRADOS ou REAL).', 1;
        SET @CaixaContabil    = ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_CAIXA_CONTABIL'), N'Caixa contábil');
        SET @SoCentroContabil = CASE WHEN ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_SO_CENTRO_CONTABIL'), 'S') = 'S' THEN 1 ELSE 0 END;
        SET @IncluiSoContabil = CASE WHEN ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_INCLUI_SO_CONTABIL'), 'S') = 'S' THEN 1 ELSE 0 END;

        SET @EtapaAtual = 'Linhas';
        CREATE TABLE #L
        (
            SEQ               INT IDENTITY(1,1) NOT NULL,
            ID_EMPRESA        INT            NOT NULL,
            ID_CONTA          INT            NULL,
            DATA              DATE           NOT NULL,
            ORIGEM            VARCHAR(15)    NOT NULL,
            ID_BAIXA          BIGINT         NULL,
            ID_LANCAMENTO     BIGINT         NULL,
            ID_PARCELA        BIGINT         NULL,
            ID_TRANSFERENCIA  BIGINT         NULL,
            ID_MOVIMENTO      BIGINT         NULL,
            TIPO_LANCAMENTO   CHAR(1)        NOT NULL,
            ID_PESSOA         INT            NULL,
            ID_PLANO_CONTA    INT            NULL,
            ID_CENTRO_CUSTO   INT            NULL,
            DOCUMENTO         NVARCHAR(40)   NOT NULL,
            HISTORICO         NVARCHAR(400)  NOT NULL,
            VALOR             DECIMAL(18,2)  NOT NULL,
            ESTORNADO         BIT            NOT NULL,
            INTEGRACAO        VARCHAR(12)    NOT NULL,
            ID_CONTA_OUTRA    INT            NULL,
            ORDEM             TINYINT        NOT NULL,
            ID_ORDEM          BIGINT         NOT NULL,
            CONTA_SALDO       BIT            NOT NULL
        );

        INSERT INTO #L (ID_EMPRESA, ID_CONTA, DATA, ORIGEM, ID_BAIXA, ID_LANCAMENTO, ID_PARCELA, ID_TRANSFERENCIA, ID_MOVIMENTO, TIPO_LANCAMENTO,
                        ID_PESSOA, ID_PLANO_CONTA, ID_CENTRO_CUSTO, DOCUMENTO, HISTORICO, VALOR, ESTORNADO, INTEGRACAO, ID_CONTA_OUTRA, ORDEM, ID_ORDEM, CONTA_SALDO)
        SELECT f.ID_EMPRESA, f.ID_CONTA, f.DATA, f.ORIGEM, f.ID_BAIXA, f.ID_LANCAMENTO, f.ID_PARCELA, f.ID_TRANSFERENCIA, f.ID_MOVIMENTO, ISNULL(f.TIPO_LANCAMENTO, ''),
               f.ID_PESSOA, f.ID_PLANO_CONTA, f.ID_CENTRO_CUSTO, ISNULL(f.DOCUMENTO, N''), ISNULL(f.HISTORICO, N''), ISNULL(f.VALOR, 0), ISNULL(f.ESTORNADO, 0),
               ISNULL(f.INTEGRACAO, ''), f.ID_CONTA_OUTRA, f.ORDEM, f.ID_ORDEM, f.CONTA_SALDO
        FROM FIN.fn_FIN_Livro_Linhas(@IdEmpresa, @DtAte, @Modo, @CaixaContabil, @SoCentroContabil, @IncluiSoContabil) f
        WHERE (@IdConta IS NULL OR f.ID_CONTA = @IdConta)
        UNION ALL
        SELECT a.ID_EMPRESA, a.ID_CONTA, a.DATA, 'ABERTURA', NULL, NULL, NULL, NULL, NULL, '', NULL, NULL, NULL, N'', ISNULL(a.HISTORICO, N''),
               ISNULL(a.VALOR, 0), 0, '', NULL, 0, 0, 1
        FROM FIN.fn_FIN_Livro_Aberturas(@IdEmpresa, @DtAte, @Modo) a
        WHERE (@IdConta IS NULL OR a.ID_CONTA = @IdConta);

        SET @EtapaAtual = 'Contas';
        SELECT l.ID_EMPRESA, l.ID_CONTA,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA < @DtDe THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS SALDO_ANTERIOR,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA >= @DtDe AND l.ORIGEM <> 'ABERTURA' AND l.VALOR > 0 THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS ENTRADAS,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA >= @DtDe AND l.ORIGEM <> 'ABERTURA' AND l.VALOR < 0 THEN -l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS SAIDAS,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA >= @DtDe AND l.ORIGEM = 'ABERTURA' THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS ABERTURA,
               SUM(CASE WHEN l.DATA >= @DtDe AND l.ORIGEM <> 'ABERTURA' THEN 1 ELSE 0 END) AS QTD_LINHAS
        INTO #C
        FROM #L l
        GROUP BY l.ID_EMPRESA, l.ID_CONTA;

        IF @Modo = 'REAL'
            INSERT INTO #C (ID_EMPRESA, ID_CONTA, SALDO_ANTERIOR, ENTRADAS, SAIDAS, ABERTURA, QTD_LINHAS)
            SELECT k.ID_EMPRESA, k.ID_CONTA, 0, 0, 0, 0, 0
            FROM BANCO.Conta k WITH (NOLOCK)
            WHERE k.ATIVO = 1 AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa)
              AND NOT EXISTS (SELECT 1 FROM #C c WHERE c.ID_EMPRESA = k.ID_EMPRESA AND c.ID_CONTA = k.ID_CONTA);

        SET @EtapaAtual = 'Consulta';
        ;WITH g AS
        (
            SELECT CAST(CASE WHEN GROUPING(c.ID_EMPRESA) = 1 THEN 'GERAL' WHEN GROUPING(c.ID_CONTA) = 1 THEN 'EMPRESA' ELSE 'CONTA' END AS VARCHAR(10)) AS NIVEL,
                   c.ID_EMPRESA, c.ID_CONTA,
                   CAST(SUM(c.SALDO_ANTERIOR) AS DECIMAL(18,2)) AS SALDO_ANTERIOR,
                   CAST(SUM(c.ENTRADAS) AS DECIMAL(18,2)) AS ENTRADAS,
                   CAST(SUM(c.SAIDAS) AS DECIMAL(18,2)) AS SAIDAS,
                   CAST(SUM(c.ABERTURA) AS DECIMAL(18,2)) AS ABERTURA,
                   SUM(c.QTD_LINHAS) AS QTD_LINHAS
            FROM #C c
            GROUP BY GROUPING SETS ((c.ID_EMPRESA, c.ID_CONTA), (c.ID_EMPRESA), ())
        )
        SELECT CAST(@Modo AS VARCHAR(10)) AS MODO, g.NIVEL,
               ISNULL(g.ID_EMPRESA, 0) AS ID_EMPRESA,
               CAST(CASE WHEN g.NIVEL = 'GERAL' THEN N'Todas as empresas' ELSE ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) END AS NVARCHAR(120)) AS EMPRESA,
               ISNULL(g.ID_CONTA, 0) AS ID_CONTA,
               CAST(CASE WHEN g.NIVEL <> 'CONTA' THEN N''
                         WHEN g.ID_CONTA IS NULL THEN N'(saldo da empresa)'
                         ELSE k.DESCRICAO + CASE WHEN k.ID_EMPRESA <> g.ID_EMPRESA THEN N' (' + ISNULL(NULLIF(ek.NOME_FANTASIA, N''), ek.RAZAO_SOCIAL) + N')' ELSE N'' END
                    END AS NVARCHAR(200)) AS CONTA,
               CAST(ISNULL(k.TIPO, '') AS VARCHAR(10)) AS TIPO_CONTA,
               g.SALDO_ANTERIOR, g.ENTRADAS, g.SAIDAS, g.ABERTURA,
               CAST(g.SALDO_ANTERIOR + g.ENTRADAS - g.SAIDAS + g.ABERTURA AS DECIMAL(18,2)) AS SALDO_FINAL,
               g.QTD_LINHAS,
               CAST(s.SALDO AS DECIMAL(18,2)) AS SALDO_SISTEMA,
               CAST(x.SALDO_FINAL AS DECIMAL(18,2)) AS SALDO_EXTRATO,
               x.DT_SALDO_FINAL AS DT_SALDO_EXTRATO,
               CAST(CASE WHEN s.SALDO IS NULL THEN NULL ELSE g.SALDO_ANTERIOR + g.ENTRADAS - g.SAIDAS + g.ABERTURA - s.SALDO END AS DECIMAL(18,2)) AS DIFERENCA_SISTEMA,
               CAST(@DtDe AS DATE) AS DT_DE, CAST(@DtAte AS DATE) AS DT_ATE
        FROM g
        LEFT JOIN CAD.Empresa e  WITH (NOLOCK) ON e.ID_EMPRESA = g.ID_EMPRESA
        LEFT JOIN BANCO.Conta k  WITH (NOLOCK) ON g.NIVEL = 'CONTA' AND k.ID_CONTA = g.ID_CONTA
        LEFT JOIN CAD.Empresa ek WITH (NOLOCK) ON ek.ID_EMPRESA = k.ID_EMPRESA
        OUTER APPLY (SELECT TOP 1 bs.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(k.ID_CONTA, @DtAte) bs WHERE k.ID_CONTA IS NOT NULL AND bs.TEM_SALDO = 1) s
        OUTER APPLY (SELECT TOP 1 a.SALDO_FINAL, a.DT_SALDO_FINAL
                     FROM BANCO.Extrato_Arquivo a WITH (NOLOCK)
                     WHERE k.ID_CONTA IS NOT NULL AND a.ID_CONTA = k.ID_CONTA AND a.DT_SALDO_FINAL IS NOT NULL AND a.DT_SALDO_FINAL <= @DtAte
                     ORDER BY a.DT_SALDO_FINAL DESC, a.ID_EXTRATO_ARQUIVO DESC) x
        WHERE g.NIVEL <> 'GERAL' OR @IdEmpresa IS NULL
        ORDER BY CASE WHEN g.NIVEL = 'GERAL' THEN 1 ELSE 0 END, EMPRESA, g.ID_EMPRESA,
                 CASE g.NIVEL WHEN 'CONTA' THEN 0 ELSE 1 END, CONTA;

        DROP TABLE IF EXISTS #L;
        DROP TABLE IF EXISTS #C;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L;
            DROP TABLE IF EXISTS #C;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível montar o resumo do livro caixa. O erro foi registrado para análise.', 1;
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
    v2.1 (06/12/2026) - P33b1 (livro caixa contábil; padrões como o Access até
                        a Renata responder o questionário P33b): FIN_LIVRO_MODO
                        (INTEGRADOS; REAL = movimento real das contas, escolha
                        do Celso 06/12/2026), FIN_LIVRO_CAIXA_CONTABIL (Caixa
                        contábil), FIN_LIVRO_SO_CENTRO_CONTABIL (S),
                        FIN_LIVRO_INCLUI_SO_CONTABIL (S) e FIN_LIVRO_MAX_DIAS
                        (400).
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
         N'Planilha das parcelas: ACCESS = tipo de parcela como veio do Access; ARRUMADO = nome padrão (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva) com o número.', 1, N'ACCESS;ARRUMADO'),
        ('FIN_LIVRO_MODO', N'INTEGRADOS', 'TEXTO',
         N'Livro caixa contábil: INTEGRADOS = como o "Extrato Movimento Contábil" do Access (só lançamentos com integração, empresa do lançamento, transferências só do lado do Caixa contábil); REAL = tudo o que passou nas contas da empresa (bate com o extrato do banco).', 1, N'INTEGRADOS;REAL'),
        ('FIN_LIVRO_CAIXA_CONTABIL', N'Caixa contábil', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): nome das contas que fazem o papel do caixa contábil (os antigos créditos e débitos soltos do Access); as transferências entram só do lado dessas contas.', 1, N''),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = só lançamentos de centros de custo marcados como contábeis (como as obras "Contábil" do Access); N = todos os centros.', 1, N''),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = os lançamentos "só contábil" também entram (como no Access); N = só os de integração completa.', 1, N''),
        ('FIN_LIVRO_MAX_DIAS', N'400', 'INTEIRO',
         N'Livro caixa contábil: período máximo de uma consulta, em dias.', 1, N'')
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
    v2.0 (06/12/2026) - P33b1: tela FIN_LIVRO_CAIXA (Livro caixa contábil;
                        nasce desligada): VER e EXPORTAR (planilha); a entrega
                        à contabilidade entra no P33b2.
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

-- P33b1: Livro caixa contábil
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_LIVRO_CAIXA', N'Livro caixa contábil', 'TELA', 'fin/livro-caixa.html', 36, 0, 0, 'FIN.Livro_Abertura'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_LIVRO_CAIXA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_LIVRO_CAIXA'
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
    v1.7 (06/12/2026) - P33b1: FIN.Livro_Abertura.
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
GO

PRINT N'Pacote p33b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
