/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Cancelar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Cancela o boleto que ainda não foi ao banco (ou de homologação) ou pede
                a baixa do que já foi (B1b). O pedido de baixa entra na próxima remessa
                (B3) ou vai pela API (B7); a parcela só destrava quando o banco confirma.
                Motivo obrigatório. Permissão: CANCELAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, SITUACAO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
    v1.1 (23/12/2026) - B5c2: recusa o boleto que o banco já informou como pago e que
                        ainda não foi baixado (não há o que cancelar no banco).
    v1.2 (23/12/2026) - B7a: mensagem do canal API (o pedido vai sozinho, sem remessa).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Cancelar]
    @IdUsuario  INT,
    @IdBoleto   BIGINT,
    @Motivo     NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Cancelar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Situacao   VARCHAR(12);
    DECLARE @Nova       VARCHAR(12)   = '';
    DECLARE @Homologa   BIT;
    DECLARE @Canal      VARCHAR(10);

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        BEGIN TRANSACTION;

        SELECT @Situacao = b.SITUACAO, @Homologa = b.HOMOLOGACAO, @Canal = b.CANAL FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO = @IdBoleto;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'CANCELAR') = 0
            SET @Recusa = N'Você não tem permissão para cancelar boletos.';
        IF @Recusa = N'' AND @Situacao IS NULL
            SET @Recusa = N'Boleto não encontrado.';
        IF @Recusa = N'' AND @Situacao = 'BAIXA_PEDIDA'
            SET @Recusa = N'A baixa deste boleto já foi pedida: falta o banco confirmar.';
        IF @Recusa = N'' AND @Situacao NOT IN ('EMITIDO', 'ENVIADO', 'REGISTRADO')
            SET @Recusa = N'Este boleto já está encerrado.';
        IF @Recusa = N''
            SELECT @Recusa = N'Este boleto já foi pago e não pode ser cancelado. ' + LEFT(pg.TEXTO, 300) FROM COBR.fn_COBR_Boleto_Pago_Pendente(@IdBoleto) pg;
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            SET @Nova = CASE WHEN @Situacao = 'EMITIDO' OR @Homologa = 1 THEN 'CANCELADO' ELSE 'BAIXA_PEDIDA' END;
            UPDATE b SET b.SITUACAO = @Nova, b.MOTIVO_SITUACAO = @Motivo, b.DT_ALTERACAO = SYSDATETIME(), b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b WHERE b.ID_BOLETO = @IdBoleto;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Nova = 'CANCELADO' THEN N'Boleto cancelado.'
                         WHEN @Canal = 'API' THEN N'Pedido de baixa registrado: o sistema envia ao Sicredi e espera a confirmação.'
                         ELSE N'Pedido de baixa registrado: vai ao banco na próxima remessa.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdBoleto AS ID, CAST(ISNULL(NULLIF(@Nova, ''), ISNULL(@Situacao, '')) AS VARCHAR(12)) AS SITUACAO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível cancelar o boleto. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdBoleto AS ID, CAST(ISNULL(@Situacao, '') AS VARCHAR(12)) AS SITUACAO;
    END CATCH;
END;
GO
