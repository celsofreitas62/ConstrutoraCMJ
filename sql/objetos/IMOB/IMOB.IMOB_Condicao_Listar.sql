/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Condicao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condições de pagamento de uma tabela: primeiro o modelo da obra (ID_UNIDADE vazio),
                depois as próprias de cada unidade. Uma linha por parte.
                Permissão: VER em Tabela de preços. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Condicao_Listar @IdUsuario = 2, @IdTabela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Condicao_Listar]
    @IdUsuario  INT,
    @IdTabela   INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Condicao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as tabelas de preços.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco t WITH (NOLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela)
            THROW 50001, N'Tabela de preços não encontrada.', 1;

        SELECT c.ID_CONDICAO, c.ID_UNIDADE, CAST(CASE WHEN u.ID_UNIDADE IS NULL THEN N'' ELSE IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) END AS NVARCHAR(40)) AS UNIDADE, c.OBSERVACAO,
               i.ORDEM, i.TIPO, IMOB.fn_IMOB_Condicao_Tipo_Nome(i.TIPO) AS TIPO_NOME, i.QTD_PARCELAS, i.PERCENTUAL, i.PRIMEIRO_MES
        FROM IMOB.Condicao c WITH (NOLOCK)
        INNER JOIN IMOB.Condicao_Item i WITH (NOLOCK) ON i.ID_CONDICAO = c.ID_CONDICAO
        LEFT  JOIN IMOB.Unidade u WITH (NOLOCK) ON u.ID_UNIDADE = c.ID_UNIDADE
        WHERE c.ID_TABELA_PRECO = @IdTabela
        ORDER BY CASE WHEN c.ID_UNIDADE IS NULL THEN 0 ELSE 1 END, c.ID_UNIDADE, i.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as condições de pagamento. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
