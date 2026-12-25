/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Vaga_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Desativa (ou reativa, @Reativar = 1) uma vaga. A que é de uma
                unidade precisa ficar livre antes.
                O botão Excluir manda para a lixeira (SIS_Lixeira_Excluir).
                Permissão: DESATIVAR em IMOB_UNIDADE. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Vaga_Excluir @IdUsuario = 2, @IdVaga = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Vaga_Excluir]
    @IdUsuario  INT,
    @IdVaga  INT,
    @Reativar   BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Vaga_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Ativo      BIT;

    BEGIN TRY
        SET @Reativar = ISNULL(@Reativar, 0);
        SELECT @Ativo = t.ATIVO FROM IMOB.Vaga t WHERE t.ID_VAGA = @IdVaga;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'DESATIVAR') = 0 THEN N'Você não tem permissão para desativar ou reativar vagas.'
            WHEN @Ativo IS NULL THEN N'Registro não encontrado.'
            WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Vaga', @IdVaga) = 1 THEN N'O registro está na lixeira: recupere-o antes (Sistema › Lixeira).'
            WHEN @Ativo = 1 AND @Reativar = 1 THEN N'O registro já está ativo.'
            WHEN @Ativo = 0 AND @Reativar = 0 THEN N'O registro já está desativado.'
            WHEN @Reativar = 0 AND EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_VAGA = @IdVaga AND v.ID_UNIDADE IS NOT NULL) THEN N'A vaga é de uma unidade: deixe-a livre antes.'
            WHEN @Reativar = 1 AND NOT EXISTS (SELECT 1 FROM IMOB.Vaga t INNER JOIN IMOB.Empreendimento e ON e.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO WHERE t.ID_VAGA = @IdVaga AND e.ATIVO = 1) THEN N'O empreendimento está desativado: reative-o antes.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        UPDATE t
           SET t.ATIVO = @Reativar, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Vaga t
        WHERE t.ID_VAGA = @IdVaga AND t.ATIVO <> @Reativar;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Reativar = 1 THEN N'Registro reativado.' ELSE N'Registro desativado (continua no histórico).' END AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível alterar a situação do registro. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID;
    END CATCH;
END;
GO
