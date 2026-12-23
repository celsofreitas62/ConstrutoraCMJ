/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Segunda_Via]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Fonte ÚNICA da segunda via atualizada (B6c, regras 5 e 6 do desenho do B6): uma
                linha só para o boleto que o cliente pode pagar e que está vencido HOJE
                (registrado, de produção e sem pagamento informado pelo banco), com multa, juros
                e total na data do pagamento (@Data NULL = hoje). É o mesmo boleto: muda só o que
                se mostra. Conta: fn_COBR_Boleto_Encargos. A data é conferida antes, pela
                fn_COBR_Segunda_Via_Data_Recusa. Usada na janela, no PDF e no e-mail.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6c).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Boleto_Segunda_Via(1, NULL);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Segunda_Via] (@IdBoleto BIGINT, @Data DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT b.ID_BOLETO, e.DT_PAGAMENTO, e.DIAS_ATRASO, e.VALOR, e.MULTA, e.JUROS, e.TOTAL
    FROM COBR.Boleto b
    CROSS APPLY COBR.fn_COBR_Boleto_Encargos(b.ID_BOLETO, NULL) h
    CROSS APPLY COBR.fn_COBR_Boleto_Encargos(b.ID_BOLETO, @Data) e
    WHERE b.ID_BOLETO = @IdBoleto AND b.SITUACAO = 'REGISTRADO' AND b.HOMOLOGACAO = 0 AND h.VENCIDO = 1
      AND NOT EXISTS (SELECT 1 FROM COBR.fn_COBR_Boleto_Pago_Pendente(b.ID_BOLETO))
);
GO
