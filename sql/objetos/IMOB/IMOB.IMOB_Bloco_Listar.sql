/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Bloco_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Blocos de uma obra, com a quantidade de unidades. Não lista a lixeira.
                Permissão: VER em Empreendimentos ou em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Bloco_Listar @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Bloco_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT,
    @SomenteAtivos     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Bloco_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os blocos.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT b.ID_BLOCO, b.ID_EMPREENDIMENTO, b.NOME, b.ORDEM,
               (SELECT COUNT(*) FROM IMOB.Unidade u WITH (NOLOCK) WHERE u.ID_BLOCO = b.ID_BLOCO AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL) AS QTD_UNIDADES,
               b.ATIVO, b.DT_CRIACAO, b.DT_ALTERACAO, ISNULL(b.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Bloco b WITH (NOLOCK)
        WHERE b.ID_EMPREENDIMENTO = @IdEmpreendimento
          AND b.DT_EXCLUSAO IS NULL
          AND (ISNULL(@SomenteAtivos, 0) = 0 OR b.ATIVO = 1)
        ORDER BY b.ORDEM, b.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os blocos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
