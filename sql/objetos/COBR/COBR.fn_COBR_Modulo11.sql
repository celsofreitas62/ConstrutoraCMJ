/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Modulo11]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Dígito verificador módulo 11 do Sicredi (manual CNAB 240 v2.9, itens
                4.5, 10.4 e 10.5): pesos de 2 a 9 da direita para a esquerda; dígito =
                11 - resto. Resultado maior que 9: 0 no nosso número e no campo livre
                (@CodigoBarras = 0) ou 1 no dígito geral do código de barras (= 1).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).

  Homologação (LOCAL):
    -- SELECT COBR.fn_COBR_Modulo11('0165020062307200003', 0);  -- 1 (exemplo do manual)
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Modulo11] (@Digitos VARCHAR(60), @CodigoBarras BIT)
RETURNS CHAR(1)
AS
BEGIN
    DECLARE @Soma INT, @Dv INT;

    IF ISNULL(@Digitos, '') = '' OR @Digitos LIKE '%[^0-9]%' RETURN '';

    SELECT @Soma = SUM((ASCII(SUBSTRING(@Digitos, LEN(@Digitos) + 1 - n.N, 1)) - 48) * (2 + (n.N - 1) % 8))
    FROM (SELECT d.D * 10 + u.U + 1 AS N
          FROM (VALUES (0),(1),(2),(3),(4),(5)) d (D)
          CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) u (U)) n
    WHERE n.N <= LEN(@Digitos);

    SET @Dv = 11 - @Soma % 11;
    IF @Dv > 9 SET @Dv = CASE WHEN @CodigoBarras = 1 THEN 1 ELSE 0 END;

    RETURN CONVERT(CHAR(1), @Dv);
END;
GO
