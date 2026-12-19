/*******************************************************************************
  Objeto      : [FIN].[FIN_Aplicacao_Rendimentos_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Demonstrativo dos rendimentos das aplicações financeiras para o
                IR e a CSLL trimestrais (R10 da Renata, M9; tela Financeiro ›
                Aplicações financeiras, FIN-0015): por empresa e mês do
                trimestre, pela data do resgate (data do recebimento/pagamento
                da baixa), o rendimento bruto (contas a receber na conta do
                plano FIN_APLIC_PLANO_RENDIMENTO), o IR retido (contas a pagar
                em FIN_APLIC_PLANO_IRRF) e o líquido. Só baixas vivas (sem
                estorno e não estornadas). Entram também os lançados à mão
                nessas contas do plano.
                @IdEmpresa vazio = todas. @Trimestre 1 a 4; vazio = o trimestre
                anterior ao de hoje.
                Permissão: VER em FIN_APLICACOES.
                Devolve: ID_EMPRESA, EMPRESA, CNPJ, REGIME_TRIBUTARIO, ANO, MES,
                RENDIMENTO, IR_RETIDO, LIQUIDO, QTD_RESGATES (dias com resgate),
                uma linha por empresa e mês do trimestre (meses sem movimento
                vêm zerados, para o quadro do trimestre ficar completo).
  Changelog:
    v1.0 (19/12/2026) - Criação (R10, M9a).
  Homologação (LOCAL): ver sql/testes/FIN/R10_Homologacao_Aplicacoes.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Aplicacao_Rendimentos_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT      = NULL,
    @Ano        SMALLINT = NULL,
    @Trimestre  TINYINT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Aplicacao_Rendimentos_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @DtDe       DATE;
    DECLARE @DtAte      DATE;
    DECLARE @CodRend    VARCHAR(20) = LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_APLIC_PLANO_RENDIMENTO'), '20.4.01')));
    DECLARE @CodIr      VARCHAR(20) = LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_APLIC_PLANO_IRRF'), '14.1.11')));
    DECLARE @PlanoRend  INT;
    DECLARE @PlanoIr    INT;
    DECLARE @Ref        DATE;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_APLICACOES', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as aplicações financeiras.', 1;

        IF @Ano IS NULL OR @Trimestre IS NULL
        BEGIN
            SET @Ref = DATEADD(MONTH, -3, CONVERT(DATE, SYSDATETIME()));
            SELECT @Ano = YEAR(@Ref), @Trimestre = (MONTH(@Ref) + 2) / 3;
        END;
        IF @Trimestre NOT BETWEEN 1 AND 4 OR @Ano NOT BETWEEN 2000 AND 2100
            THROW 50001, N'Trimestre ou ano inválido.', 1;
        SET @DtDe  = DATEFROMPARTS(@Ano, (@Trimestre - 1) * 3 + 1, 1);
        SET @DtAte = EOMONTH(DATEADD(MONTH, 2, @DtDe));

        SELECT @PlanoRend = v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.CODIGO = @CodRend;
        SELECT @PlanoIr   = v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.CODIGO = @CodIr;

        SET @EtapaAtual = 'Linhas';
        ;WITH B AS
        (
            SELECT l.ID_EMPRESA, YEAR(b.DT_PAGAMENTO) AS ANO, MONTH(b.DT_PAGAMENTO) AS MES, b.DT_PAGAMENTO,
                   CASE WHEN l.TIPO = 'R' AND l.ID_PLANO_CONTA = @PlanoRend THEN b.VALOR_PRINCIPAL ELSE 0 END AS RENDIMENTO,
                   CASE WHEN l.TIPO = 'P' AND l.ID_PLANO_CONTA = @PlanoIr   THEN b.VALOR_PRINCIPAL ELSE 0 END AS IR
            FROM FIN.Baixa b WITH (NOLOCK)
            INNER JOIN FIN.Parcela p WITH (NOLOCK)    ON p.ID_PARCELA = b.ID_PARCELA
            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE b.DT_PAGAMENTO BETWEEN @DtDe AND @DtAte
              AND b.ID_BAIXA_ESTORNADA IS NULL
              AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
              AND ((l.TIPO = 'R' AND l.ID_PLANO_CONTA = @PlanoRend) OR (l.TIPO = 'P' AND l.ID_PLANO_CONTA = @PlanoIr))
              AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
        ),
        M AS (SELECT n AS MES FROM (VALUES (0), (1), (2)) v (n)),
        E AS (SELECT DISTINCT ID_EMPRESA FROM B)
        SELECT e.ID_EMPRESA, CAST(ce.RAZAO_SOCIAL AS NVARCHAR(150)) AS EMPRESA, ce.CNPJ, ce.REGIME_TRIBUTARIO,
               CAST(@Ano AS SMALLINT) AS ANO, CAST(MONTH(DATEADD(MONTH, m.MES, @DtDe)) AS TINYINT) AS MES,
               CAST(ISNULL(SUM(b.RENDIMENTO), 0) AS DECIMAL(18,2)) AS RENDIMENTO,
               CAST(ISNULL(SUM(b.IR), 0) AS DECIMAL(18,2)) AS IR_RETIDO,
               CAST(ISNULL(SUM(b.RENDIMENTO), 0) - ISNULL(SUM(b.IR), 0) AS DECIMAL(18,2)) AS LIQUIDO,
               CAST(COUNT(DISTINCT CASE WHEN b.RENDIMENTO > 0 THEN b.DT_PAGAMENTO END) AS INT) AS QTD_RESGATES
        FROM E e
        CROSS JOIN M m
        INNER JOIN CAD.Empresa ce WITH (NOLOCK) ON ce.ID_EMPRESA = e.ID_EMPRESA
        LEFT JOIN B b ON b.ID_EMPRESA = e.ID_EMPRESA AND b.MES = MONTH(DATEADD(MONTH, m.MES, @DtDe))
        GROUP BY e.ID_EMPRESA, ce.RAZAO_SOCIAL, ce.CNPJ, ce.REGIME_TRIBUTARIO, m.MES
        ORDER BY ce.RAZAO_SOCIAL, m.MES;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
