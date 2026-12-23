/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Lancamento_Boletos_Site]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Boletos feitos no site do Sicredi nas parcelas de um lançamento, com a frase
                do aviso ao cancelar ou excluir o lançamento inteiro (B5c2, regra 7 do
                desenho): só avisa, não bloqueia. Sempre uma linha; QTD = 0 e MENSAGEM vazia
                quando não há marca. Usada pelo cancelamento, pela lixeira e pelo desfazer
                do lote das ocorrências.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5c2).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Lancamento_Boletos_Site(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Lancamento_Boletos_Site] (@IdLancamento BIGINT)
RETURNS TABLE
AS
RETURN
(
    SELECT r.QTD,
           CAST(CASE WHEN r.QTD = 0 THEN N''
                     WHEN r.QTD = 1 THEN N'A parcela ' + CONVERT(NVARCHAR(5), r.NUMERO) + N' tem boleto feito no site do Sicredi, que continua valendo. Cancele também no site do banco.'
                     ELSE CONVERT(NVARCHAR(5), r.QTD) + N' parcelas têm boleto feito no site do Sicredi, e eles continuam valendo. Cancele também no site do banco.' END AS NVARCHAR(400)) AS MENSAGEM
    FROM (SELECT COUNT(*) AS QTD, MIN(p.NUMERO) AS NUMERO
          FROM FIN.Parcela p
          INNER JOIN COBR.Boleto_Site s ON s.ID_PARCELA = p.ID_PARCELA AND s.ATIVO = 1
          WHERE p.ID_LANCAMENTO = @IdLancamento) r
);
GO
