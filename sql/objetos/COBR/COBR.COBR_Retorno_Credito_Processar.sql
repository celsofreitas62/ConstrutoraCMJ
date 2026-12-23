/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Credito_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Rotina agendada BOLETO_CREDITO_BAIXAR (todo dia às 05:50; B4c): baixa os boletos pagos que
                já vieram no retorno do banco e esperavam a data do crédito (COBR_Retorno_Baixar, com o
                usuário interno "sistema"). A pessoa já confirmou esses pagamentos na importação.
                Sem nada na data, sai sem fazer nada. O que não puder baixar continua pendente, com o
                motivo. Erro técnico: nada é baixado e a rotina fica com erro.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Credito_Processar]
    @Hoje  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @IdSistema INT = (SELECT u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema');
    DECLARE @Ok        BIT;
    SET @Hoje = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));

    IF NOT EXISTS (SELECT 1 FROM COBR.Retorno_Item i WHERE i.ACAO = 'PAGAR' AND i.SITUACAO = 'PENDENTE' AND i.DT_CREDITO <= @Hoje) RETURN;

    EXEC COBR.COBR_Retorno_Baixar @IdUsuario = @IdSistema, @Hoje = @Hoje, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT;
    IF ISNULL(@Ok, 0) = 0
        THROW 50001, N'Os boletos pagos com crédito na data não foram baixados. O motivo está no log de erros, na etapa da COBR_Retorno_Baixar.', 1;
END;
GO
