/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Site_Recusa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Por que uma parcela não pode receber a marca "Boleto feito no site do
                Sicredi" (B5a). MOTIVO vazio = pode. Regra única da lista da janela e da
                gravação. Parcela vencida pode: o boleto do site já existe.
                Tirar a marca é sempre permitido e não passa por aqui.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5a).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Boleto_Site_Recusa(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Site_Recusa] (@IdParcela BIGINT)
RETURNS TABLE
AS
RETURN
    SELECT CAST(CASE WHEN l.TIPO <> 'R' THEN N'Boleto é só para contas a receber.'
                     WHEN l.SITUACAO = 'CANCELADO' OR p.SITUACAO = 'CANCELADA' OR l.DT_EXCLUSAO IS NOT NULL THEN N'A parcela ou o lançamento está cancelado ou na lixeira.'
                     WHEN b.NOSSO_NUMERO_TEXTO IS NOT NULL THEN N'A parcela já tem o boleto ' + b.NOSSO_NUMERO_TEXTO + N', emitido pelo SisCMJ.'
                     WHEN p.SALDO <= 0 THEN N'A parcela não tem saldo em aberto.'
                     ELSE N'' END AS NVARCHAR(200)) AS MOTIVO
    FROM FIN.Parcela p
    INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
    OUTER APPLY (SELECT TOP (1) x.NOSSO_NUMERO_TEXTO FROM COBR.Boleto x
                 WHERE x.ID_PARCELA = p.ID_PARCELA AND x.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY x.ID_BOLETO DESC) b
    WHERE p.ID_PARCELA = @IdParcela;
GO
