/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Cancelar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Descarta um rascunho, com motivo. Os preços ficam guardados, só para consulta.
                Permissão: CANCELAR em IMOB_TABELA_PRECO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Cancelar @IdUsuario = 2, @IdTabela = 1, @Motivo = N'Percentual errado';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Cancelar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @Motivo     NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Cancelar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Situacao VARCHAR(10), @Obra INT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        BEGIN TRANSACTION;
        SELECT @Situacao = t.SITUACAO, @Obra = t.ID_EMPREENDIMENTO FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;
        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'CANCELAR') = 0 THEN N'Você não tem permissão para descartar tabelas de preços.'
            WHEN @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Situacao <> 'RASCUNHO' THEN N'Só o rascunho pode ser descartado: a tabela que já valeu fica no histórico.'
            WHEN LEN(@Motivo) < 5 THEN N'Informe o motivo (pelo menos 5 letras).'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        UPDATE t SET t.SITUACAO = 'CANCELADA', t.DT_CANCELAMENTO = SYSDATETIME(), t.USUARIO_CANCELAMENTO = @Usuario, t.MOTIVO_CANCELAMENTO = @Motivo, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Rascunho descartado.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível descartar o rascunho. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END CATCH;
END;
GO
