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
