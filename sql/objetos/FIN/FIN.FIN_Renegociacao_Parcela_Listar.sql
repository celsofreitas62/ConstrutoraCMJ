/*******************************************************************************
  Objeto      : [FIN].[FIN_Renegociacao_Parcela_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Parcelas em aberto que podem ser renegociadas junto com uma
                (P40, regra 1): as da mesma compra, isto é, mesmo cliente,
                empresa, centro de custo, conta do plano, integração, índice e
                data-base. MOTIVO vazio = pode. ESCOLHIDA = a própria.
                Permissão: RENEGOCIAR em FIN_RECEBER. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Renegociacao_Parcela_Listar @IdUsuario = 2, @IdParcela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Renegociacao_Parcela_Listar]
    @IdUsuario  INT,
    @IdParcela  BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Renegociacao_Parcela_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'RENEGOCIAR') = 0
            THROW 50001, N'Você não tem permissão para renegociar contas a receber.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT p.ID_PARCELA, p.ID_LANCAMENTO, ISNULL(r.NUMERO_PARCELA, p.NUMERO) AS NUMERO, ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS) AS QTD_PARCELAS, p.DT_VENCIMENTO, p.VALOR, p.SALDO,
               ISNULL(r.TIPO_PARCELA, N'') AS TIPO_PARCELA, CAST(l.HISTORICO AS NVARCHAR(200)) AS HISTORICO, CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)) AS CLIENTE,
               CAST(CASE WHEN p.ID_PARCELA = @IdParcela THEN 1 ELSE 0 END AS BIT) AS ESCOLHIDA,
               CAST(CASE WHEN p.DT_VENCIMENTO < CONVERT(DATE, SYSDATETIME()) THEN 1 ELSE 0 END AS BIT) AS VENCIDA,
               CAST(ISNULL((SELECT TOP 1 N'tem o boleto ' + b.NOSSO_NUMERO_TEXTO + N' valendo: cancele antes' FROM COBR.Boleto b WITH (NOLOCK)
                            WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY b.ID_BOLETO DESC), N'') AS NVARCHAR(200)) AS MOTIVO
        FROM FIN.Parcela p0 WITH (NOLOCK)
        INNER JOIN FIN.Lancamento l0 WITH (NOLOCK)      ON l0.ID_LANCAMENTO = p0.ID_LANCAMENTO
        LEFT  JOIN FIN.Parcela_Reajuste r0 WITH (NOLOCK) ON r0.ID_PARCELA = p0.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK)       ON l.ID_PESSOA = l0.ID_PESSOA AND l.ID_EMPRESA = l0.ID_EMPRESA AND l.INTEGRACAO = l0.INTEGRACAO
                                                       AND ISNULL(l.ID_CENTRO_CUSTO, 0) = ISNULL(l0.ID_CENTRO_CUSTO, 0) AND ISNULL(l.ID_PLANO_CONTA, 0) = ISNULL(l0.ID_PLANO_CONTA, 0)
        INNER JOIN FIN.Parcela p WITH (NOLOCK)          ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
        LEFT  JOIN FIN.Parcela_Reajuste r WITH (NOLOCK) ON r.ID_PARCELA = p.ID_PARCELA
        LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)          ON pe.ID_PESSOA = l.ID_PESSOA
        WHERE p0.ID_PARCELA = @IdParcela
          AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0 AND l.INTEGRACAO <> 'SO_CONTABIL'
          AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO > 0
          AND ISNULL(CAST(r.SOFRE_REAJUSTE AS INT), -1) = ISNULL(CAST(r0.SOFRE_REAJUSTE AS INT), -1) AND ISNULL(r.ID_INDICE, 0) = ISNULL(r0.ID_INDICE, 0)
          AND ISNULL(r.MES_BASE, '19000101') = ISNULL(r0.MES_BASE, '19000101') AND ISNULL(r.NUMERO_INDICE_BASE, 0) = ISNULL(r0.NUMERO_INDICE_BASE, 0)
        ORDER BY p.DT_VENCIMENTO, p.ID_LANCAMENTO, p.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível listar as parcelas do cliente. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
