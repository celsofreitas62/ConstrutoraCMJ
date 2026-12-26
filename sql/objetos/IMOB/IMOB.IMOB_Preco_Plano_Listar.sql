/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Preco_Plano_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condição de pagamento da unidade em reais, pelo preço dela na tabela: a própria, se
                houver; senão, o modelo da obra. Sem condição: nenhuma linha. Sem reajuste.
                @IdUnidade vazio: todas as unidades com preço na tabela (impressão para o cliente).
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
    v1.1 (26/12/2026) - I4b: todas as unidades de uma vez e a coluna ID_UNIDADE.

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Preco_Plano_Listar @IdUsuario = 2, @IdTabela = 1, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Preco_Plano_Listar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @IdUnidade  INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Preco_Plano_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        IF @IdUnidade IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco_Item i WITH (NOLOCK) WHERE i.ID_TABELA_PRECO = @IdTabela AND i.ID_UNIDADE = @IdUnidade)
            THROW 50001, N'A unidade não tem preço nesta tabela.', 1;

        SELECT p.ORDEM, p.TIPO, p.TIPO_NOME, p.QTD_PARCELAS, p.PERCENTUAL, p.PRIMEIRO_MES, p.VALOR_PARCELA, p.VALOR_ULTIMA, p.VALOR_TOTAL, i.PRECO, c.PROPRIA AS CONDICAO_PROPRIA, i.ID_UNIDADE
        FROM IMOB.Tabela_Preco_Item i WITH (NOLOCK)
        CROSS APPLY (SELECT TOP 1 x.ID_CONDICAO, CAST(CASE WHEN x.ID_UNIDADE IS NULL THEN 0 ELSE 1 END AS BIT) AS PROPRIA
                     FROM IMOB.Condicao x WITH (NOLOCK) WHERE x.ID_TABELA_PRECO = @IdTabela AND (x.ID_UNIDADE = i.ID_UNIDADE OR x.ID_UNIDADE IS NULL)
                     ORDER BY CASE WHEN x.ID_UNIDADE IS NULL THEN 1 ELSE 0 END) c
        CROSS APPLY IMOB.fn_IMOB_Preco_Plano(i.PRECO, c.ID_CONDICAO) p
        WHERE i.ID_TABELA_PRECO = @IdTabela AND (@IdUnidade IS NULL OR i.ID_UNIDADE = @IdUnidade)
        ORDER BY i.ID_UNIDADE, p.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível calcular a condição de pagamento. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
