/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Site_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas de um lançamento a receber para a janela "Boleto do site" (B5a).
                @Historico = 0 (padrão): uma linha por parcela, com a marca de hoje (MARCADA,
                NOSSO_NUMERO, quem e quando) e MOTIVO, vazio quando ela pode ser marcada.
                @Historico = 1: todas as marcas já feitas no lançamento, inclusive as
                retiradas e as de parcelas que saíram da ficha.
                Permissão: VER em COBR_BOLETO. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5a).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Site_Listar @IdUsuario = 2, @IdLancamento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Site_Listar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT,
    @Historico     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Boleto_Site_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os boletos.', 1;
        IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (NOLOCK) WHERE l.ID_LANCAMENTO = @IdLancamento AND l.TIPO = 'R')
            THROW 50001, N'Conta a receber não encontrada.', 1;

        IF ISNULL(@Historico, 0) = 1
            SELECT s.ID_BOLETO_SITE, s.ID_PARCELA, s.PARCELA, s.DT_VENCIMENTO, s.VALOR, s.NOSSO_NUMERO, s.ATIVO, s.USUARIO_CRIACAO, s.DT_CRIACAO, s.USUARIO_RETIRADA, s.DT_RETIRADA
            FROM COBR.Boleto_Site s WITH (NOLOCK)
            WHERE s.ID_LANCAMENTO = @IdLancamento
            ORDER BY s.ID_BOLETO_SITE DESC;
        ELSE
            SELECT p.ID_PARCELA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SALDO, p.SITUACAO, r.MOTIVO,
                   CAST(CASE WHEN s.ID_BOLETO_SITE IS NULL THEN 0 ELSE 1 END AS BIT) AS MARCADA,
                   ISNULL(s.NOSSO_NUMERO, '') AS NOSSO_NUMERO, ISNULL(s.USUARIO_CRIACAO, N'') AS USUARIO_MARCA, s.DT_CRIACAO AS DT_MARCA
            FROM FIN.Parcela p WITH (NOLOCK)
            CROSS APPLY COBR.fn_COBR_Boleto_Site_Recusa(p.ID_PARCELA) r
            LEFT JOIN COBR.Boleto_Site s WITH (NOLOCK) ON s.ID_PARCELA = p.ID_PARCELA AND s.ATIVO = 1
            WHERE p.ID_LANCAMENTO = @IdLancamento
            ORDER BY p.DT_VENCIMENTO, p.NUMERO, p.ID_PARCELA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os boletos do site. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
