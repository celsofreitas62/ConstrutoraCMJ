/*******************************************************************************
  Objeto      : [SIS].[SIS_Calendario_Refazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Botão "Refazer calendário" da tela de Feriados (P01b, aprovado
                pelo Celso): só administradores (nível 1 ou 2). Chama
                SIS.SIS_Calendario_Gerar (só grava o que mudou).
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_ALTERADOS.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Calendario_Refazer]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Calendario_Refazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Qtd        INT           = 0;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_FERIADO', 'VER') = 0 OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Só os administradores do sistema refazem o calendário.' AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS INT) AS QTD_ALTERADOS;
            RETURN;
        END;

        SET @EtapaAtual = 'Geração';
        EXEC SIS.SIS_Calendario_Gerar @QtdAlterados = @Qtd OUTPUT;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Qtd = 0 THEN N'Calendário conferido: já estava em dia, nada precisou mudar.'
                         ELSE N'Calendário refeito: ' + CAST(@Qtd AS NVARCHAR(10)) + N' dia(s) atualizado(s).' END AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD_ALTERADOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível refazer o calendário. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS INT) AS QTD_ALTERADOS;
    END CATCH;
END;
GO
