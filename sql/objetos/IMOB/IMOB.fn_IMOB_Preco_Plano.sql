/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Preco_Plano]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condição de pagamento em reais, para um preço. A soma das partes fecha sempre com o
                preço, ao centavo (cada parte é a diferença entre dois acumulados arredondados), e a
                última parcela de cada parte absorve os centavos dela. Sem reajuste.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.fn_IMOB_Preco_Plano(450000.01, 1) ORDER BY ORDEM;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Preco_Plano] (@Preco DECIMAL(18,2), @IdCondicao INT)
RETURNS TABLE
AS
RETURN
WITH A AS
(
    SELECT i.ORDEM, i.TIPO, i.QTD_PARCELAS, i.PERCENTUAL, i.PRIMEIRO_MES,
           CAST(SUM(i.PERCENTUAL) OVER (ORDER BY i.ORDEM ROWS UNBOUNDED PRECEDING) AS DECIMAL(9,4)) AS ACUMULADO
    FROM IMOB.Condicao_Item i WHERE i.ID_CONDICAO = @IdCondicao
),
V AS
(
    SELECT a.*, CAST(ROUND(@Preco * a.ACUMULADO / 100, 2) - ROUND(@Preco * CAST(a.ACUMULADO - a.PERCENTUAL AS DECIMAL(9,4)) / 100, 2) AS DECIMAL(18,2)) AS VALOR_TOTAL FROM A a
)
SELECT v.ORDEM, v.TIPO, IMOB.fn_IMOB_Condicao_Tipo_Nome(v.TIPO) AS TIPO_NOME, v.QTD_PARCELAS, v.PERCENTUAL, v.PRIMEIRO_MES,
       p.VALOR_PARCELA, CAST(v.VALOR_TOTAL - p.VALOR_PARCELA * (v.QTD_PARCELAS - 1) AS DECIMAL(18,2)) AS VALOR_ULTIMA, v.VALOR_TOTAL
FROM V v
CROSS APPLY (SELECT CAST(ROUND(v.VALOR_TOTAL / v.QTD_PARCELAS, 2, 1) AS DECIMAL(18,2)) AS VALOR_PARCELA) p;
GO
