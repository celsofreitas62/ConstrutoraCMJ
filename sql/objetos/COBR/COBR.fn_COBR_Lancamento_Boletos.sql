/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Lancamento_Boletos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Boletos ATIVOS de um lançamento (B1b), com a frase pronta para a recusa
                das travas do P16 (B1c): fonte única para as telas e rotinas.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Lancamento_Boletos(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Lancamento_Boletos] (@IdLancamento BIGINT)
RETURNS TABLE
AS
RETURN
(
    SELECT b.ID_BOLETO, b.ID_PARCELA, b.SITUACAO, b.NOSSO_NUMERO_TEXTO,
           CAST(N'A parcela ' + CONVERT(NVARCHAR(5), b.PARCELA) + N'/' + CONVERT(NVARCHAR(5), b.QTD_PARCELAS) + N' tem o boleto ' + b.NOSSO_NUMERO_TEXTO
                + CASE WHEN b.SITUACAO = 'EMITIDO' OR b.HOMOLOGACAO = 1 THEN N', que ainda não foi ao banco: cancele o boleto antes de alterar.'
                       WHEN b.SITUACAO = 'BAIXA_PEDIDA' THEN N', com a baixa pedida: espere o banco confirmar antes de alterar.'
                       ELSE N', que já foi ao banco: peça a baixa do boleto e espere a confirmação antes de alterar.' END AS NVARCHAR(400)) AS MENSAGEM
    FROM COBR.Boleto b
    WHERE b.ID_LANCAMENTO = @IdLancamento
      AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
);
GO
