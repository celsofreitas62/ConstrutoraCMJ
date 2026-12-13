/*******************************************************************************
  Objeto      : [FIN].[FIN_Custo_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Quadro do relatório de custo por empresa/obra (P39, tela
                Financeiro › Custo por empresa/obra, FIN_CUSTO): despesas pagas
                ANTERIOR (tudo antes de @DtDe, com o saldo inicial de despesas
                do Access), NO PERÍODO (@DtDe a @DtAte) e TOTAL, como a
                "Posição da empresa" do Access. Fonte: fn_FIN_Custo_Linhas.
                @IdCentro = uma obra/centro; @IdEmpresa = todos os centros da
                empresa; os dois vazios = todas as empresas.
                Período vazio = mês anterior (fechamento do mês). Período maior
                que FIN_CUSTO_MAX_DIAS é recusado.
                Permissão: VER em FIN_CUSTO.
                Devolve 1 linha: DT_DE, DT_ATE, ALVO (nome da obra/empresa),
                ANTERIOR, PERIODO, TOTAL, QTD_LINHAS, MIGRADO_ATE.
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
    v1.1 (13/12/2026) - P44a1: a fn_FIN_Custo_Linhas passou a trazer também
                        as receitas; aqui continuam só as despesas
                        (NATUREZA = 'D').

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Custo_Resumo @IdUsuario = 2, @IdEmpresa = NULL, @IdCentro = 54, @DtDe = '20261101', @DtAte = '20261130';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Custo_Resumo]
    @IdUsuario  INT,
    @IdEmpresa  INT  = NULL,
    @IdCentro   INT  = NULL,
    @DtDe       DATE = NULL,
    @DtAte      DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Custo_Resumo]';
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
        SELECT @DtDe AS DT_DE, @DtAte AS DT_ATE, CAST(@Alvo AS NVARCHAR(200)) AS ALVO,
               CAST(ISNULL(SUM(CASE WHEN x.TIPO_LINHA = 'SALDO_INICIAL' OR x.DT_PAGAMENTO < @DtDe THEN x.VALOR END), 0) AS DECIMAL(18,2)) AS ANTERIOR,
               CAST(ISNULL(SUM(CASE WHEN x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @DtDe THEN x.VALOR END), 0) AS DECIMAL(18,2)) AS PERIODO,
               CAST(ISNULL(SUM(x.VALOR), 0) AS DECIMAL(18,2)) AS TOTAL,
               CAST(ISNULL(SUM(CASE WHEN x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @DtDe THEN 1 ELSE 0 END), 0) AS INT) AS QTD_LINHAS,
               CAST(ISNULL(SIS.fn_SIS_Parametro('FIN_CUSTO_MIGRADO_ATE'), N'') AS VARCHAR(10)) AS MIGRADO_ATE
        FROM FIN.fn_FIN_Custo_Linhas(@IdEmpresa, @IdCentro, @DtAte) x
        WHERE x.NATUREZA = 'D';
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
