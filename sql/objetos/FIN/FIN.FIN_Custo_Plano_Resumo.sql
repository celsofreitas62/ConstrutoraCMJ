/*******************************************************************************
  Objeto      : [FIN].[FIN_Custo_Plano_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Quadros da aba "Por plano de contas" da tela Financeiro › Custo
                por empresa/obra (P44a2 / P45; o "Relatório Custos Empresa" do
                Access, "Posição da empresa"): Receitas, Despesas e Saldo atual,
                cada um com ACUMULADA (antes do período, com o saldo inicial do
                Access), PERIODO, TOTAL e TOTAL SEM PERMUTA.
                Regras do Access (aprovadas pelo Celso em 13/12/2026, "igual ao
                Access"):
                  - receitas = créditos recebidos (NATUREZA R), despesas =
                    débitos pagos (NATUREZA D), da fn_FIN_Custo_Linhas;
                  - soma com 4 casas (VALOR_EXATO) e arredonda só o total;
                  - total sem permuta = total menos a permuta DO PERÍODO
                    (crédito - débito das linhas de permuta do período, como
                    as consultas "Custos Permuta Receita/Despesas");
                  - saldo = receitas - despesas, em cada coluna.
                Mesmas validações do FIN_Custo_Resumo. Permissão: VER em
                FIN_CUSTO. Devolve 1 linha.
  Changelog:
    v1.0 (13/12/2026) - Criação (P44a2).

  Homologação (ensaio SISTEMACMJ):
    -- EXEC FIN.FIN_Custo_Plano_Resumo @IdUsuario = 2, @IdCentro = 49, @DtDe = '20261101', @DtAte = '20261130';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Custo_Plano_Resumo]
    @IdUsuario  INT,
    @IdEmpresa  INT  = NULL,
    @IdCentro   INT  = NULL,
    @DtDe       DATE = NULL,
    @DtAte      DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Custo_Plano_Resumo]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MaxDias    INT;
    DECLARE @Alvo       NVARCHAR(200);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CUSTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o custo por empresa/obra.', 1;

        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_CUSTO_MAX_DIAS'), 3700);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial do período é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período longo demais para o relatório (parâmetro FIN_CUSTO_MAX_DIAS).', 1;

        SET @EtapaAtual = 'Alvo';
        SET @Alvo = CASE
                        WHEN @IdCentro IS NOT NULL THEN (SELECT TOP (1) cc.DESCRICAO + N' - ' + e.RAZAO_SOCIAL
                                                         FROM CAD.Centro_Custo cc WITH (NOLOCK)
                                                         INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = cc.ID_EMPRESA
                                                         WHERE cc.ID_CENTRO_CUSTO = @IdCentro)
                        WHEN @IdEmpresa IS NOT NULL THEN (SELECT TOP (1) e.RAZAO_SOCIAL FROM CAD.Empresa e WITH (NOLOCK) WHERE e.ID_EMPRESA = @IdEmpresa)
                        ELSE N'Todas as empresas'
                    END;
        IF @Alvo IS NULL
            THROW 50001, N'Empresa ou obra não encontrada.', 1;

        SET @EtapaAtual = 'Totais';
        ;WITH S AS (
            SELECT ISNULL(SUM(CASE WHEN x.NATUREZA = 'R' AND (x.TIPO_LINHA = 'SALDO_INICIAL' OR x.DT_PAGAMENTO < @DtDe) THEN x.VALOR_EXATO END), 0) AS REC_ANT,
                   ISNULL(SUM(CASE WHEN x.NATUREZA = 'R' AND x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @DtDe THEN x.VALOR_EXATO END), 0) AS REC_PER,
                   ISNULL(SUM(CASE WHEN x.NATUREZA = 'D' AND (x.TIPO_LINHA = 'SALDO_INICIAL' OR x.DT_PAGAMENTO < @DtDe) THEN x.VALOR_EXATO END), 0) AS DESP_ANT,
                   ISNULL(SUM(CASE WHEN x.NATUREZA = 'D' AND x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @DtDe THEN x.VALOR_EXATO END), 0) AS DESP_PER,
                   -- permuta do período: crédito - débito (como o Access)
                   ISNULL(SUM(CASE WHEN x.PERMUTA = 'R' AND x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @DtDe
                                   THEN CASE WHEN x.NATUREZA = 'R' THEN x.VALOR_EXATO ELSE -x.VALOR_EXATO END END), 0) AS PERM_REC,
                   ISNULL(SUM(CASE WHEN x.PERMUTA = 'D' AND x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @DtDe
                                   THEN CASE WHEN x.NATUREZA = 'R' THEN x.VALOR_EXATO ELSE -x.VALOR_EXATO END END), 0) AS PERM_DESP,
                   COUNT(CASE WHEN x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @DtDe THEN 1 END) AS QTD
            FROM FIN.fn_FIN_Custo_Linhas(@IdEmpresa, @IdCentro, @DtAte) x)
        SELECT @DtDe AS DT_DE, @DtAte AS DT_ATE, CAST(@Alvo AS NVARCHAR(200)) AS ALVO,
               CAST(S.REC_ANT AS DECIMAL(18,2))                                              AS REC_ACUMULADA,
               CAST(S.REC_PER AS DECIMAL(18,2))                                              AS REC_PERIODO,
               CAST(S.REC_ANT + S.REC_PER AS DECIMAL(18,2))                                  AS REC_TOTAL,
               CAST(S.REC_ANT + S.REC_PER - S.PERM_REC AS DECIMAL(18,2))                     AS REC_SEM_PERMUTA,
               CAST(S.DESP_ANT AS DECIMAL(18,2))                                             AS DESP_ACUMULADA,
               CAST(S.DESP_PER AS DECIMAL(18,2))                                             AS DESP_PERIODO,
               CAST(S.DESP_ANT + S.DESP_PER AS DECIMAL(18,2))                                AS DESP_TOTAL,
               CAST(S.DESP_ANT + S.DESP_PER + S.PERM_DESP AS DECIMAL(18,2))                  AS DESP_SEM_PERMUTA,
               CAST(S.REC_ANT - S.DESP_ANT AS DECIMAL(18,2))                                 AS SALDO_ACUMULADO,
               CAST(S.REC_PER - S.DESP_PER AS DECIMAL(18,2))                                 AS SALDO_PERIODO,
               CAST(S.REC_ANT + S.REC_PER - S.DESP_ANT - S.DESP_PER AS DECIMAL(18,2))        AS SALDO_TOTAL,
               CAST((S.REC_ANT + S.REC_PER - S.PERM_REC) - (S.DESP_ANT + S.DESP_PER + S.PERM_DESP) AS DECIMAL(18,2)) AS SALDO_SEM_PERMUTA,
               CAST(S.QTD AS INT)                                                            AS QTD_LINHAS,
               CAST(ISNULL(SIS.fn_SIS_Parametro('FIN_CUSTO_MIGRADO_ATE'), N'') AS VARCHAR(10)) AS MIGRADO_ATE
        FROM S;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
