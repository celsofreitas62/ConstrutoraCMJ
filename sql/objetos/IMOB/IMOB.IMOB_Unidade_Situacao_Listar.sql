/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Situacao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Histórico da situação de uma unidade, da mais nova para a mais antiga.
                Permissão: VER em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Situacao_Listar @IdUsuario = 2, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Situacao_Listar]
    @IdUsuario  INT,
    @IdUnidade  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Situacao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as unidades.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT s.ID_UNIDADE_SITUACAO, s.SITUACAO_ANTES, IMOB.fn_IMOB_Situacao_Nome(s.SITUACAO_ANTES) AS SITUACAO_ANTES_NOME,
               s.SITUACAO, IMOB.fn_IMOB_Situacao_Nome(s.SITUACAO) AS SITUACAO_NOME, s.MOTIVO, s.ORIGEM, s.DT_CRIACAO, s.USUARIO_CRIACAO
        FROM IMOB.Unidade_Situacao s WITH (NOLOCK)
        WHERE s.ID_UNIDADE = @IdUnidade
        ORDER BY s.ID_UNIDADE_SITUACAO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o histórico da situação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
