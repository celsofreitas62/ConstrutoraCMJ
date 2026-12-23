/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Encargos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Fonte ÚNICA da conta da segunda via (B6, regra 6): quanto o cliente paga pelo boleto
                numa data (@Data NULL = hoje), com os percentuais gravados no boleto. Multa uma
                vez; juros por dia corrido desde o vencimento (mês de 30 dias), como na baixa.
                Vencimento em dia sem expediente bancário pago até o próximo dia útil
                (DT_LIMITE): sem multa nem juros, e VENCIDO = 0. Quem cobra o valor certo é o
                banco, na hora do pagamento: esta conta é para mostrar ao cliente.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6a).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Boleto_Encargos(1, NULL);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Encargos] (@IdBoleto BIGINT, @Data DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT x.ID_BOLETO, x.DT_PAGAMENTO, x.DT_LIMITE, x.VENCIDO, x.DIAS_ATRASO, x.VALOR, c.MULTA, c.JUROS,
           CAST(x.VALOR + c.MULTA + c.JUROS AS DECIMAL(18,2)) AS TOTAL
    FROM (SELECT b.ID_BOLETO, d.DT_PAGAMENTO, l.DT_LIMITE, b.VALOR, b.MULTA_PERC, b.JUROS_MES_PERC,
                 CAST(CASE WHEN d.DT_PAGAMENTO > l.DT_LIMITE THEN 1 ELSE 0 END AS BIT) AS VENCIDO,
                 CASE WHEN d.DT_PAGAMENTO > l.DT_LIMITE THEN DATEDIFF(DAY, b.DT_VENCIMENTO, d.DT_PAGAMENTO) ELSE 0 END AS DIAS_ATRASO
          FROM COBR.Boleto b
          CROSS APPLY (SELECT ISNULL(@Data, CONVERT(DATE, SYSDATETIME())) AS DT_PAGAMENTO) d
          CROSS APPLY (SELECT SIS.fn_SIS_Dia_Util_Ajustar(b.DT_VENCIMENTO, 'BANCO', 'PROXIMO') AS DT_LIMITE) l
          WHERE b.ID_BOLETO = @IdBoleto) x
    CROSS APPLY (SELECT CAST(CASE WHEN x.VENCIDO = 1 THEN ROUND(x.VALOR * x.MULTA_PERC / 100.0, 2) ELSE 0 END AS DECIMAL(18,2)) AS MULTA,
                        CAST(CASE WHEN x.VENCIDO = 1 THEN ROUND(x.VALOR * x.JUROS_MES_PERC / 100.0 / 30.0 * x.DIAS_ATRASO, 2) ELSE 0 END AS DECIMAL(18,2)) AS JUROS) c
);
GO
