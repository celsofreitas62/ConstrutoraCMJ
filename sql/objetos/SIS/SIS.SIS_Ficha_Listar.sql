/*******************************************************************************
  Objeto      : [SIS].[SIS_Ficha_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 07/12/2026
  Descrição   : Fichas que o usuário logado pode abrir (P34: código curto da
                tela no caminho, na busca do topo e nos avisos). Vale a ficha
                cuja lista (SIS.Item_Ficha.ITENS_LISTA) o usuário vê (VER, pela
                mesma permissão efetiva do menu); lista vazia = todos.
                Uma linha por ficha:
                  CODIGO_CURTO, NOME, CAMINHO (página da ficha),
                  CAMINHO_LISTA (a primeira lista que ele vê, na ordem de
                  ITENS_LISTA; vazio quando a ficha não tem lista),
                  CODIGO_LISTA (código curto dessa lista).
                Sem conferência de permissão: é o próprio menu do usuário.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (07/12/2026) - Criação (P34a).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Ficha_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Ficha_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Ficha_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Listas que o usuário vê';

    DROP TABLE IF EXISTS #Lista;

    BEGIN TRY
        SELECT f.ID_ITEM_FICHA, i.CODIGO_CURTO AS CODIGO_LISTA, i.CAMINHO AS CAMINHO_LISTA,
               ROW_NUMBER() OVER (PARTITION BY f.ID_ITEM_FICHA ORDER BY CHARINDEX(',' + i.CODIGO + ',', ',' + f.ITENS_LISTA + ',')) AS POSICAO
        INTO #Lista
        FROM SIS.Item_Ficha f WITH (NOLOCK)
        CROSS APPLY STRING_SPLIT(f.ITENS_LISTA, ',') s
        INNER JOIN SIS.Item i WITH (NOLOCK) ON i.CODIGO = LTRIM(RTRIM(s.value)) AND i.TIPO = 'TELA' AND i.ATIVO = 1
        WHERE f.ATIVO = 1
          AND f.ITENS_LISTA <> ''
          AND EXISTS (SELECT 1 FROM SIS.vw_SIS_Permissao_Efetiva v
                      WHERE v.ID_USUARIO = @IdUsuario AND v.ID_ITEM = i.ID_ITEM AND v.ACAO_CODIGO = 'VER');

        SET @EtapaAtual = 'Montagem';
        SELECT CAST(f.CODIGO_CURTO AS VARCHAR(10))                   AS CODIGO_CURTO,
               CAST(f.NOME AS NVARCHAR(80))                          AS NOME,
               CAST(f.CAMINHO AS VARCHAR(200))                       AS CAMINHO,
               CAST(ISNULL(l.CAMINHO_LISTA, '') AS VARCHAR(200))     AS CAMINHO_LISTA,
               CAST(ISNULL(l.CODIGO_LISTA, '') AS VARCHAR(10))       AS CODIGO_LISTA
        FROM SIS.Item_Ficha f WITH (NOLOCK)
        LEFT JOIN #Lista l ON l.ID_ITEM_FICHA = f.ID_ITEM_FICHA AND l.POSICAO = 1
        WHERE f.ATIVO = 1
          AND (f.ITENS_LISTA = '' OR l.ID_ITEM_FICHA IS NOT NULL)
        ORDER BY f.CODIGO_CURTO;

        DROP TABLE IF EXISTS #Lista;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Lista;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;

        THROW 50001, N'Não foi possível listar as fichas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
