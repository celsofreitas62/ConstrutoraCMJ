/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Preco_Arredondar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Arredonda o preço para o múltiplo mais próximo de @Multiplo, em R$ (0,01 = centavos;
                100 = de cem em cem). Múltiplo vazio ou inválido: centavos.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Preco_Arredondar(451234.56789, 100);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Preco_Arredondar] (@Valor DECIMAL(24,8), @Multiplo DECIMAL(9,2))
RETURNS DECIMAL(18,2)
AS
BEGIN
    IF ISNULL(@Multiplo, 0) < 0.01 SET @Multiplo = 0.01;
    RETURN CAST(ROUND(ISNULL(@Valor, 0) / @Multiplo, 0) * @Multiplo AS DECIMAL(18,2));
END;
GO
