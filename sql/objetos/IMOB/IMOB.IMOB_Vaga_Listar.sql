/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Vaga_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Vagas de uma obra ou de uma unidade, com o dono. @SomenteLivres = 1: só as sem
                unidade. Não lista a lixeira. Permissão: VER em Unidades.
                Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Vaga_Listar @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Vaga_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT = NULL,
    @IdUnidade         INT = NULL,
    @SomenteLivres     BIT = 0,
    @SomenteAtivos     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Vaga_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as vagas.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT v.ID_VAGA, v.ID_EMPREENDIMENTO, e.NOME AS EMPREENDIMENTO, v.ID_BLOCO, ISNULL(b.NOME, N'') AS BLOCO, v.NUMERO, v.LOCAL_VAGA, v.COBERTA, v.AREA,
               v.ID_UNIDADE, CASE WHEN u.ID_UNIDADE IS NULL THEN N'' ELSE IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) END AS UNIDADE, ISNULL(u.SITUACAO, '') AS UNIDADE_SITUACAO,
               v.OBSERVACAO, v.ID_LOTE, v.ATIVO, v.DT_CRIACAO, v.DT_ALTERACAO, ISNULL(v.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Vaga v WITH (NOLOCK)
        INNER JOIN IMOB.Empreendimento e WITH (NOLOCK) ON e.ID_EMPREENDIMENTO = v.ID_EMPREENDIMENTO
        LEFT  JOIN IMOB.Bloco b WITH (NOLOCK) ON b.ID_BLOCO = v.ID_BLOCO
        LEFT  JOIN IMOB.Unidade u WITH (NOLOCK) ON u.ID_UNIDADE = v.ID_UNIDADE
        WHERE v.DT_EXCLUSAO IS NULL
          AND (@IdEmpreendimento IS NULL OR v.ID_EMPREENDIMENTO = @IdEmpreendimento)
          AND (@IdUnidade IS NULL OR v.ID_UNIDADE = @IdUnidade)
          AND (ISNULL(@SomenteLivres, 0) = 0 OR v.ID_UNIDADE IS NULL)
          AND (ISNULL(@SomenteAtivos, 0) = 0 OR v.ATIVO = 1)
        ORDER BY e.NOME, ISNULL(b.ORDEM, 0), b.NOME, TRY_CONVERT(INT, v.NUMERO), v.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as vagas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
