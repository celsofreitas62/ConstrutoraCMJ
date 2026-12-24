/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Baixa_Encargo_Acordo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Quanto de uma baixa paga os encargos (juros e multa antigos) que
                a renegociação pôs dentro da parcela (P40, regra 5): o dinheiro
                cobre primeiro os encargos, depois o principal. Conta as baixas
                vivas da parcela na ordem da data. Sempre uma linha; 0 quando a
                parcela não é de renegociação.
                O valor nunca passa do que entrou de verdade nesta baixa
                (principal menos desconto, abatimento e retenção).
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).

  Homologação (LOCAL):
    -- SELECT * FROM FIN.fn_FIN_Baixa_Encargo_Acordo(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Baixa_Encargo_Acordo] (@IdBaixa BIGINT)
RETURNS TABLE
AS
RETURN
    SELECT CAST(ISNULL(MAX(CASE WHEN c.PARTE <= 0 THEN 0 WHEN c.PARTE > c.DINHEIRO THEN c.DINHEIRO ELSE c.PARTE END), 0) AS DECIMAL(18,2)) AS ENCARGO
    FROM FIN.Baixa b
    INNER JOIN FIN.Renegociacao_Parcela r ON r.ID_PARCELA = b.ID_PARCELA
    CROSS APPLY (SELECT ISNULL(SUM(a.VALOR_PRINCIPAL), 0) AS ANTES
                 FROM FIN.Baixa a
                 WHERE a.ID_PARCELA = b.ID_PARCELA AND a.ID_BAIXA_ESTORNADA IS NULL
                   AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = a.ID_BAIXA)
                   AND (a.DT_PAGAMENTO < b.DT_PAGAMENTO OR (a.DT_PAGAMENTO = b.DT_PAGAMENTO AND a.ID_BAIXA < b.ID_BAIXA))) s
    CROSS APPLY (SELECT CASE WHEN r.ENCARGOS - s.ANTES < b.VALOR_PRINCIPAL THEN r.ENCARGOS - s.ANTES ELSE b.VALOR_PRINCIPAL END AS PARTE,
                        CASE WHEN b.VALOR_PRINCIPAL - b.DESCONTO - b.ABATIMENTO - b.RETENCAO > 0 THEN b.VALOR_PRINCIPAL - b.DESCONTO - b.ABATIMENTO - b.RETENCAO ELSE 0 END AS DINHEIRO) c
    WHERE b.ID_BAIXA = @IdBaixa AND b.ID_BAIXA_ESTORNADA IS NULL;
GO
