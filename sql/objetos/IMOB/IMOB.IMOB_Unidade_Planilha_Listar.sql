/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Planilha_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Unidades de uma obra com todos os campos da planilha (tela Unidades, botão Baixar
                planilha), na ordem do prédio. Só as em uso: a carga recusa desativada e lixeira.
                Obra ainda sem unidade devolve uma linha com o nome dela e ID_UNIDADE NULL
                (planilha em branco). As vagas vêm da IMOB_Vaga_Listar.
                Permissão: VER e EXPORTAR em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I6b).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Planilha_Listar @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Planilha_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Planilha_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0 OR SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'EXPORTAR') = 0
            THROW 50001, N'Você não tem permissão para baixar a planilha de unidades.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1)
            THROW 50001, N'Escolha um empreendimento ativo.', 1;

        SELECT e.NOME AS EMPREENDIMENTO, u.ID_UNIDADE, u.ID_BLOCO, u.BLOCO, u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, u.PAVIMENTO, u.SITUACAO_NOME,
               u.DORMITORIOS, u.SUITES, u.BANHEIROS, u.FRACAO_IDEAL, u.AREA_PRIVATIVA, u.AREA_PRIVATIVA_PADRAO, u.AREA_PRIVATIVA_DIFERENTE,
               u.AREA_VARANDA, u.AREA_GARAGEM, u.AREA_COMUM, u.AREA_TOTAL, u.AREA_DESCOBERTA, u.FRACAO_TERRENO,
               u.MATRICULA, u.COMODOS, u.CONFRONTACOES, u.OBSERVACAO, u.CODIGO_ACCESS
        FROM IMOB.Empreendimento e WITH (NOLOCK)
        LEFT JOIN IMOB.vw_IMOB_Unidade u WITH (NOLOCK) ON u.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND u.ATIVO = 1 AND u.NA_LIXEIRA = 0
        WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento
        ORDER BY u.BLOCO_ORDEM, u.BLOCO, u.PAVIMENTO, u.TIPO, TRY_CONVERT(INT, u.NUMERO), u.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível montar a planilha de unidades. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
