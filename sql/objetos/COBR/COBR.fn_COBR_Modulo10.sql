/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Modulo10]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Dígito verificador módulo 10 dos campos 1, 2 e 3 da linha digitável
                (manual CNAB 240 v2.9, item 10.9.3): pesos 2 e 1 da direita para a
                esquerda, somando os algarismos de cada produto.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).

  Homologação (LOCAL):
    -- SELECT COBR.fn_COBR_Modulo10('0000310165');  -- 6 (exemplo do manual)
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Modulo10] (@Digitos VARCHAR(20))
RETURNS CHAR(1)
AS
BEGIN
    DECLARE @Soma INT;

    IF ISNULL(@Digitos, '') = '' OR @Digitos LIKE '%[^0-9]%' RETURN '';

    SELECT @Soma = SUM(p.P / 10 + p.P % 10)
    FROM (SELECT (ASCII(SUBSTRING(@Digitos, LEN(@Digitos) + 1 - n.N, 1)) - 48) * CASE WHEN n.N % 2 = 1 THEN 2 ELSE 1 END AS P
          FROM (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17),(18),(19),(20)) n (N)
          WHERE n.N <= LEN(@Digitos)) p;

    RETURN CONVERT(CHAR(1), (10 - @Soma % 10) % 10);
END;
GO
