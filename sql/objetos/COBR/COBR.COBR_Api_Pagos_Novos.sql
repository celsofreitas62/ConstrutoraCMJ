/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Novos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Usada só pelo serviço (B7e): da lista de pagos do dia, os boletos que ainda não estão gravados.
                Só esses são consultados um a um no banco, para saber a data do crédito.
                Devolve NOSSO_NUMERO, sem repetir.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Novos]
    @IdConvenio  INT,
    @Itens       NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY
        SELECT v.NOSSO_NUMERO FROM COBR.fn_COBR_Api_Pagos_Ler(@IdConvenio, @Itens) v WHERE v.NOVO = 1 GROUP BY v.NOSSO_NUMERO ORDER BY MIN(v.ORDEM);
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[COBR].[COBR_Api_Pagos_Novos]', 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
