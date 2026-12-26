/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Preco_Plano_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condição de pagamento da unidade em reais, pelo preço dela na tabela: a própria, se
                houver; senão, o modelo da obra. Sem condição: nenhuma linha. Sem reajuste.
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Preco_Plano_Listar @IdUsuario = 2, @IdTabela = 1, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Preco_Plano_Listar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @IdUnidade  INT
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
        DECLARE @Preco DECIMAL(18,2), @IdCondicao INT, @Propria BIT;
        SELECT @Preco = i.PRECO FROM IMOB.Tabela_Preco_Item i WITH (NOLOCK) WHERE i.ID_TABELA_PRECO = @IdTabela AND i.ID_UNIDADE = @IdUnidade;
        IF @Preco IS NULL
            THROW 50001, N'A unidade não tem preço nesta tabela.', 1;

        SELECT TOP 1 @IdCondicao = c.ID_CONDICAO, @Propria = CASE WHEN c.ID_UNIDADE IS NULL THEN 0 ELSE 1 END
        FROM IMOB.Condicao c WITH (NOLOCK) WHERE c.ID_TABELA_PRECO = @IdTabela AND (c.ID_UNIDADE = @IdUnidade OR c.ID_UNIDADE IS NULL)
        ORDER BY CASE WHEN c.ID_UNIDADE IS NULL THEN 1 ELSE 0 END;

        SELECT p.ORDEM, p.TIPO, p.TIPO_NOME, p.QTD_PARCELAS, p.PERCENTUAL, p.PRIMEIRO_MES, p.VALOR_PARCELA, p.VALOR_ULTIMA, p.VALOR_TOTAL, @Preco AS PRECO, @Propria AS CONDICAO_PROPRIA
        FROM IMOB.fn_IMOB_Preco_Plano(@Preco, @IdCondicao) p ORDER BY p.ORDEM;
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
