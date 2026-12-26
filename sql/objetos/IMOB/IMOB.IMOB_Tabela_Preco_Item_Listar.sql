/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Item_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Preços de uma tabela, na ordem do prédio. No rascunho vêm também as unidades à venda
                que ainda não têm preço (PRECO vazio). PRECO_M2 é sobre a área privativa.
                A situação é a de hoje, e não a da época da tabela.
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Item_Listar @IdUsuario = 2, @IdTabela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Item_Listar]
    @IdUsuario  INT,
    @IdTabela   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Item_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WITH (NOLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela)
            THROW 50001, N'Tabela de preços não encontrada.', 1;

        SELECT u.ID_UNIDADE, u.ID_BLOCO, u.BLOCO, u.NOME, u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, u.PAVIMENTO, u.PAVIMENTO_NOME, u.SITUACAO, u.SITUACAO_NOME, u.ATIVO, u.VAGAS,
               u.AREA_PRIVATIVA, u.AREA_TOTAL, i.PRECO, i.PRECO_ANTERIOR, ISNULL(i.ORIGEM_PRECO, '') AS ORIGEM_PRECO,
               CAST((i.PRECO - i.PRECO_ANTERIOR) * 100 / NULLIF(i.PRECO_ANTERIOR, 0) AS DECIMAL(12,4)) AS VARIACAO_PERC,
               CAST(i.PRECO / NULLIF(u.AREA_PRIVATIVA, 0) AS DECIMAL(18,2)) AS PRECO_M2,
               CAST(CASE WHEN c.ID_CONDICAO IS NULL THEN 0 ELSE 1 END AS BIT) AS CONDICAO_PROPRIA
        FROM IMOB.Tabela_Preco t WITH (NOLOCK)
        INNER JOIN IMOB.vw_IMOB_Unidade u WITH (NOLOCK) ON u.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO
        LEFT  JOIN IMOB.Tabela_Preco_Item i WITH (NOLOCK) ON i.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND i.ID_UNIDADE = u.ID_UNIDADE
        LEFT  JOIN IMOB.Condicao c WITH (NOLOCK) ON c.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND c.ID_UNIDADE = u.ID_UNIDADE
        WHERE t.ID_TABELA_PRECO = @IdTabela
          AND (i.ID_TABELA_PRECO_ITEM IS NOT NULL
               OR (t.SITUACAO = 'RASCUNHO' AND u.ATIVO = 1 AND u.NA_LIXEIRA = 0 AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA')))
        ORDER BY u.BLOCO_ORDEM, u.BLOCO, u.PAVIMENTO, u.TIPO, TRY_CONVERT(INT, u.NUMERO), u.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os preços. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
