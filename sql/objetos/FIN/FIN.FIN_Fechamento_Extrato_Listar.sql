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
