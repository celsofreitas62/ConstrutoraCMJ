/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Conferencia_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : O que não fecha no cadastro da obra (fn_IMOB_Empreendimento_Conferencia): soma
                das frações, áreas, quantidade, repetidas e vagas livres. Sem linha = tudo certo.
                Permissão: VER em Empreendimentos ou em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Conferencia_Listar @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Conferencia_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Conferencia_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os empreendimentos.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT c.CODIGO, c.NIVEL, c.MENSAGEM, c.QTD
        FROM IMOB.fn_IMOB_Empreendimento_Conferencia(@IdEmpreendimento) c
        ORDER BY c.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível conferir o empreendimento. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
