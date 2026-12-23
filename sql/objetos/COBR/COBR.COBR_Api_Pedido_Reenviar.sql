/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Reenviar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Põe de novo na fila o pedido à API do Sicredi que parou com erro (B7a). Se houve alguma
                tentativa incerta, o sistema consulta o banco antes de mandar.
                Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Reenviar]
    @IdUsuario  INT,
    @IdPedido   BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Reenviar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para enviar boletos ao banco.';
        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            UPDATE p
               SET p.STATUS = 'PENDENTE', p.TENTATIVAS = 0, p.PROXIMA_TENTATIVA = SYSDATETIME(), p.RECUSA_BANCO = N'', p.DT_ACEITE = NULL,
                   p.CONSULTAR_ANTES = CASE WHEN p.TIPO = 'BAIXAR' THEN 1 ELSE p.TEVE_INCERTO END,
                   p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema')
            FROM COBR.Api_Pedido p WHERE p.ID_API_PEDIDO = @IdPedido AND p.STATUS = 'ERRO';
            IF @@ROWCOUNT = 0 SET @Recusa = N'Este pedido não está parado com erro: não há o que reenviar.';
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Pedido de volta na fila: o sistema tenta de novo em instantes.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM, @IdPedido AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível reenviar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdPedido AS ID;
    END CATCH;
END;
GO
