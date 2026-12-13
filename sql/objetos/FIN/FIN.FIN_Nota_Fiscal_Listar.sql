/*******************************************************************************
  Objeto      : [FIN].[FIN_Nota_Fiscal_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Relação das notas fiscais recebidas no período (P44b / P46,
                tela Financeiro › Notas fiscais recebidas, FIN_NOTAS_FISCAIS;
                o "Relação das Notas Fiscais Recebidas no Período" do Access,
                que a Renata manda ao contador), pela data do movimento (data
                da nota), da empresa ou da obra/centro de custo (vazios =
                todas). Fonte: fn_FIN_Nota_Fiscal_Linhas. Permissão: VER em
                FIN_NOTAS_FISCAIS. Período máximo: FIN_NF_MAX_DIAS.
                Devolve: ORIGEM, ID_LANCAMENTO, ID_PARCELA, NUM_ACCESS (nº do
                movimento do Access), MOVIMENTO (nº mostrado: o do Access ou o
                do lançamento), DT_MOVIMENTO, DT_VENCIMENTO, NOTA_FISCAL,
                PARCELA, PARCEIRO, CENTRO, EMPRESA, VALOR, VALOR_EXATO, ordenado
                por obra, data do movimento e nº do movimento (como o Access).
  Changelog:
    v1.0 (13/12/2026) - Criação (P44b).

  Homologação (ensaio SISTEMACMJ):
    -- EXEC FIN.FIN_Nota_Fiscal_Listar @IdUsuario = 1, @IdCentro = 49, @DtDe = '20261101', @DtAte = '20261130';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Nota_Fiscal_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT  = NULL,
    @IdCentro   INT  = NULL,
    @DtDe       DATE = NULL,
    @DtAte      DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Nota_Fiscal_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MaxDias    INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_NOTAS_FISCAIS', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a relação das notas fiscais.', 1;

        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_NF_MAX_DIAS'), 400);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial do período é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período longo demais para a relação (parâmetro FIN_NF_MAX_DIAS).', 1;

        SET @EtapaAtual = 'Linhas';
        SELECT x.ORIGEM,
               x.ID_LANCAMENTO,
               x.ID_PARCELA,
               x.NUM_ACCESS,
               CAST(ISNULL(CONVERT(VARCHAR(20), x.NUM_ACCESS), CONVERT(VARCHAR(20), x.ID_LANCAMENTO)) AS VARCHAR(20)) AS MOVIMENTO,
               x.DT_MOVIMENTO,
               x.DT_VENCIMENTO,
               x.NOTA_FISCAL,
               x.PARCELA,
               x.PARCEIRO,
               CAST(cc.DESCRICAO AS NVARCHAR(100))   AS CENTRO,
               CAST(e.RAZAO_SOCIAL AS NVARCHAR(150)) AS EMPRESA,
               x.VALOR,
               x.VALOR_EXATO
        FROM FIN.fn_FIN_Nota_Fiscal_Linhas(@IdEmpresa, @IdCentro, @DtDe, @DtAte) x
        INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = x.ID_CENTRO_CUSTO
        INNER JOIN CAD.Empresa e WITH (NOLOCK)       ON e.ID_EMPRESA = x.ID_EMPRESA
        ORDER BY cc.DESCRICAO, x.DT_MOVIMENTO, x.ORIGEM, ISNULL(x.NUM_ACCESS, 0), x.ORDEM_ID;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
