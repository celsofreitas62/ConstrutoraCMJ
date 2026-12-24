/*******************************************************************************
  Objeto      : [FIN].[FIN_Credito_Parcela_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Parcelas em aberto em que um crédito pode ser usado (P09): a
                receber, do mesmo cliente e da mesma empresa. MOTIVO preenchido =
                não pode agora (boleto valendo). Permissão: BAIXAR em FIN_RECEBER.
  Changelog:
    v1.0 (24/12/2026) - Criação (P09a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Credito_Parcela_Listar]
    @IdUsuario  INT,
    @IdCredito  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Credito_Parcela_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            THROW 50001, N'Você não tem permissão para baixar contas a receber.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT p.ID_PARCELA, p.ID_LANCAMENTO, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.VALOR, p.SALDO, l.DOCUMENTO, CAST(l.HISTORICO AS NVARCHAR(200)) AS HISTORICO,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(150)) AS CENTRO,
               CAST(ISNULL((SELECT TOP 1 N'tem o boleto ' + b.NOSSO_NUMERO_TEXTO + N' valendo: cancele antes' FROM COBR.Boleto b WITH (NOLOCK)
                            WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY b.ID_BOLETO DESC), N'') AS NVARCHAR(200)) AS MOTIVO
        FROM FIN.vw_FIN_Credito c
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_PESSOA = c.ID_PESSOA AND l.ID_EMPRESA = c.ID_EMPRESA
        INNER JOIN FIN.Parcela p WITH (NOLOCK)    ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        WHERE c.ID_CREDITO = @IdCredito AND c.SALDO > 0 AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0
          AND l.INTEGRACAO <> 'SO_CONTABIL' AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO > 0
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
