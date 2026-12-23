/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Parcelas_Sem_Boleto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas a receber em aberto da empresa sem boleto ativo no SisCMJ e sem a
                marca "Boleto feito no site do Sicredi" (B5b, regra 4 do desenho): são as que
                a pessoa confere com o site antes de ligar a cobrança. Regra única da lista,
                da contagem dos convênios e da trava ao ligar.
                Vencida entra (o boleto do site pode existir). Previsão e só contábil ficam
                de fora: nunca geram boleto.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5b).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Parcelas_Sem_Boleto(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Parcelas_Sem_Boleto] (@IdEmpresa INT)
RETURNS TABLE
AS
RETURN
    SELECT p.ID_PARCELA, p.ID_LANCAMENTO, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SALDO, l.ID_PESSOA, l.HISTORICO, l.DOCUMENTO
    FROM FIN.Lancamento l
    INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO > 0
    WHERE l.ID_EMPRESA = @IdEmpresa
      AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
      AND l.PREVISAO = 0 AND l.INTEGRACAO <> 'SO_CONTABIL'
      AND NOT EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
      AND NOT EXISTS (SELECT 1 FROM COBR.Boleto_Site s WHERE s.ID_PARCELA = p.ID_PARCELA AND s.ATIVO = 1);
GO
