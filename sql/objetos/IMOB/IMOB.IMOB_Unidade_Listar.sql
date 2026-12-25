/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Tela Unidades: filtros por obra, bloco, tipo, situação, pavimento e busca (número,
                número da unidade, vaga ou obra). Ordem do prédio: bloco, pavimento, número.
                Não lista a lixeira. Permissão: VER em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT           = NULL,
    @IdBloco           INT           = NULL,
    @Tipo              VARCHAR(12)   = NULL,
    @Situacao          VARCHAR(12)   = NULL,
    @Pavimento         SMALLINT      = NULL,
    @Busca             NVARCHAR(60)  = NULL,
    @SomenteAtivos     BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as unidades.', 1;

        SET @EtapaAtual = 'Consulta';
        SET @Busca = REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Busca, N''))), N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]');

        SELECT u.ID_UNIDADE, u.ID_EMPREENDIMENTO, u.EMPREENDIMENTO, u.ID_BLOCO, u.BLOCO, u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, u.NOME, u.PAVIMENTO, u.PAVIMENTO_NOME,
               u.SITUACAO, u.SITUACAO_NOME, u.DORMITORIOS, u.SUITES, u.BANHEIROS, u.AREA_PRIVATIVA, u.AREA_COMUM, u.AREA_TOTAL, u.AREA_DESCOBERTA, u.FRACAO_IDEAL,
               u.QTD_VAGAS, u.VAGAS, u.ATIVO, u.DT_ALTERACAO, u.USUARIO_ALTERACAO
        FROM IMOB.vw_IMOB_Unidade u WITH (NOLOCK)
        WHERE u.NA_LIXEIRA = 0
          AND (@IdEmpreendimento IS NULL OR u.ID_EMPREENDIMENTO = @IdEmpreendimento)
          AND (@IdBloco IS NULL OR u.ID_BLOCO = @IdBloco)
          AND (ISNULL(@Tipo, '') = '' OR u.TIPO = @Tipo)
          AND (ISNULL(@Situacao, '') = '' OR u.SITUACAO = @Situacao)
          AND (@Pavimento IS NULL OR u.PAVIMENTO = @Pavimento)
          AND (ISNULL(@SomenteAtivos, 0) = 0 OR u.ATIVO = 1)
          AND (@Busca = N'' OR u.NOME COLLATE Latin1_General_CI_AI LIKE N'%' + @Busca + N'%' OR u.EMPREENDIMENTO COLLATE Latin1_General_CI_AI LIKE N'%' + @Busca + N'%'
               OR u.NUMERO_UNIDADE LIKE @Busca
               OR EXISTS (SELECT 1 FROM IMOB.Vaga v WITH (NOLOCK) WHERE v.ID_UNIDADE = u.ID_UNIDADE AND v.DT_EXCLUSAO IS NULL AND v.NUMERO LIKE @Busca))
        ORDER BY u.EMPREENDIMENTO, u.BLOCO_ORDEM, u.BLOCO, u.PAVIMENTO, u.TIPO, TRY_CONVERT(INT, u.NUMERO), u.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as unidades. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
