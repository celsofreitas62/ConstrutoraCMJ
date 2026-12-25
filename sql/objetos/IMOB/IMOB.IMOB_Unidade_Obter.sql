/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Ficha de uma unidade: todos os campos, com as vagas dela.
                Permissão: VER em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Obter @IdUsuario = 2, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Obter]
    @IdUsuario  INT,
    @IdUnidade  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as unidades.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WITH (NOLOCK) WHERE u.ID_UNIDADE = @IdUnidade)
            THROW 50001, N'Unidade não encontrada.', 1;

        SELECT u.* FROM IMOB.vw_IMOB_Unidade u WITH (NOLOCK) WHERE u.ID_UNIDADE = @IdUnidade;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a unidade. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
