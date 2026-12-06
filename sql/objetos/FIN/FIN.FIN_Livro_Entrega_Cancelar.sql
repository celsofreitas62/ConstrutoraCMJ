/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Entrega_Cancelar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Cancela um registro de entrega do livro caixa feito por engano
                (P33b2): situação CANCELADA, com motivo obrigatório, quem e
                quando. Nada é apagado; o e-mail já enviado não volta.
                Permissão: CANCELAR em FIN_LIVRO_CAIXA. Devolve SUCESSO, MENSAGEM.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Entrega_Cancelar]
    @IdUsuario  INT,
    @IdEntrega  INT,
    @Motivo     NVARCHAR(400) = N''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Livro_Entrega_Cancelar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Situacao   VARCHAR(10), @Linhas INT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SELECT @Situacao = e.SITUACAO FROM FIN.Livro_Entrega e WHERE e.ID_LIVRO_ENTREGA = @IdEntrega;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'CANCELAR') = 0
            SET @Recusa = N'Você não tem permissão para cancelar registros de entrega do livro caixa.';
        ELSE IF @Situacao IS NULL
            SET @Recusa = N'Entrega não encontrada.';
        ELSE IF @Situacao = 'CANCELADA'
            SET @Recusa = N'Esta entrega já está cancelada.';
        ELSE IF @Motivo = N''
            SET @Recusa = N'Informe o motivo do cancelamento.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
        UPDATE FIN.Livro_Entrega
           SET SITUACAO = 'CANCELADA', DT_CANCELAMENTO = SYSDATETIME(), USUARIO_CANCELAMENTO = @Usuario, MOTIVO_CANCELAMENTO = @Motivo,
               DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
        WHERE ID_LIVRO_ENTREGA = @IdEntrega AND SITUACAO = 'ENTREGUE';
        SET @Linhas = @@ROWCOUNT;

        SELECT CAST(CASE WHEN @Linhas = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 1 THEN N'Registro de entrega cancelado.' ELSE N'Esta entrega já está cancelada.' END AS NVARCHAR(400)) AS MENSAGEM;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível cancelar a entrega. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM;
    END CATCH;
END;
GO
