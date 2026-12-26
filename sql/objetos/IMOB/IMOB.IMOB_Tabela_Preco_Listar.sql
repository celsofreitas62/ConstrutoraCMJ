/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Tabelas de preços, da mais nova para a mais antiga. As descartadas só com @ComCanceladas.
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT          = NULL,
    @Situacao          VARCHAR(10)  = NULL,
    @ComCanceladas     BIT          = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT t.ID_TABELA_PRECO, t.ID_EMPREENDIMENTO, e.NOME AS EMPREENDIMENTO, t.MES_BASE, t.SITUACAO,
               CASE t.SITUACAO WHEN 'RASCUNHO' THEN N'Rascunho' WHEN 'VIGENTE' THEN N'Em vigor' WHEN 'ANTERIOR' THEN N'Anterior' ELSE N'Descartada' END AS SITUACAO_NOME,
               t.ORIGEM, CASE t.ORIGEM WHEN 'MANUAL' THEN N'Primeira tabela' WHEN 'INDICE' THEN N'Reajuste pelo índice' WHEN 'PERCENTUAL' THEN N'Reajuste por percentual' ELSE N'Preços digitados' END AS ORIGEM_NOME,
               t.ID_TABELA_ANTERIOR, t.ID_INDICE, ISNULL(ix.CODIGO, '') AS INDICE_CODIGO, t.INDICE_MES_DE, t.INDICE_MES_ATE, t.INDICE_NUMERO_DE, t.INDICE_NUMERO_ATE,
               t.PERCENTUAL, t.FATOR, t.ARREDONDAMENTO, t.OBSERVACAO, ISNULL(q.QTD, 0) AS QTD_UNIDADES, ISNULL(q.TOTAL, 0) AS VALOR_TOTAL, q.MENOR AS MENOR_PRECO, q.MAIOR AS MAIOR_PRECO,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM IMOB.Condicao c WITH (NOLOCK) WHERE c.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND c.ID_UNIDADE IS NULL) THEN 1 ELSE 0 END AS BIT) AS TEM_CONDICAO,
               t.DT_VIGENCIA, ISNULL(t.USUARIO_VIGENCIA, N'') AS USUARIO_VIGENCIA, t.DT_FIM_VIGENCIA, t.DT_CANCELAMENTO, ISNULL(t.USUARIO_CANCELAMENTO, N'') AS USUARIO_CANCELAMENTO,
               t.MOTIVO_CANCELAMENTO, t.DT_CRIACAO, t.USUARIO_CRIACAO, t.DT_ALTERACAO, ISNULL(t.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Tabela_Preco t WITH (NOLOCK)
        INNER JOIN IMOB.Empreendimento e WITH (NOLOCK) ON e.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO
        LEFT  JOIN CAD.Indice ix WITH (NOLOCK) ON ix.ID_INDICE = t.ID_INDICE
        OUTER APPLY (SELECT COUNT(*) AS QTD, SUM(i.PRECO) AS TOTAL, MIN(i.PRECO) AS MENOR, MAX(i.PRECO) AS MAIOR FROM IMOB.Tabela_Preco_Item i WITH (NOLOCK) WHERE i.ID_TABELA_PRECO = t.ID_TABELA_PRECO) q
        WHERE e.DT_EXCLUSAO IS NULL
          AND (@IdEmpreendimento IS NULL OR t.ID_EMPREENDIMENTO = @IdEmpreendimento)
          AND (ISNULL(@Situacao, '') = '' OR t.SITUACAO = @Situacao)
          AND (ISNULL(@ComCanceladas, 0) = 1 OR t.SITUACAO <> 'CANCELADA' OR @Situacao = 'CANCELADA')
        ORDER BY e.NOME, CASE t.SITUACAO WHEN 'RASCUNHO' THEN 0 WHEN 'VIGENTE' THEN 1 ELSE 2 END, t.MES_BASE DESC, t.ID_TABELA_PRECO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as tabelas de preços. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
