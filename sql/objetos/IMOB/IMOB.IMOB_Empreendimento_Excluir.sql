/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Desativa (ou reativa, @Reativar = 1) um empreendimento.
                O botão Excluir manda para a lixeira (SIS_Lixeira_Excluir).
                Permissão: DESATIVAR em IMOB_EMPREENDIMENTO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Excluir @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Excluir]
    @IdUsuario  INT,
    @IdEmpreendimento  INT,
    @Reativar   BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Ativo      BIT;

    BEGIN TRY
        SET @Reativar = ISNULL(@Reativar, 0);
        SELECT @Ativo = t.ATIVO FROM IMOB.Empreendimento t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'DESATIVAR') = 0 THEN N'Você não tem permissão para desativar ou reativar empreendimentos.'
            WHEN @Ativo IS NULL THEN N'Registro não encontrado.'
            WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Empreendimento', @IdEmpreendimento) = 1 THEN N'O registro está na lixeira: recupere-o antes (Sistema › Lixeira).'
            WHEN @Ativo = 1 AND @Reativar = 1 THEN N'O registro já está ativo.'
            WHEN @Ativo = 0 AND @Reativar = 0 THEN N'O registro já está desativado.'
            WHEN @Reativar = 1 AND NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e INNER JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND cc.ATIVO = 1) THEN N'O centro de custo desta obra está desativado: reative-o antes.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        UPDATE t
           SET t.ATIVO = @Reativar, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Empreendimento t
        WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.ATIVO <> @Reativar;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Reativar = 1 THEN N'Registro reativado.' ELSE N'Registro desativado (continua no histórico).' END AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível alterar a situação do registro. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID;
    END CATCH;
END;
GO
