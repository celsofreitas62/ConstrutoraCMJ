/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Segunda_Via_Data_Recusa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : A data escolhida para o pagamento da segunda via serve (B6c)? Vale de hoje até
                um ano (limite técnico, contra erro de digitação). NULL = hoje. '' = pode.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Segunda_Via_Data_Recusa] (@Data DATE)
RETURNS NVARCHAR(200)
AS
BEGIN
    DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
    RETURN CASE WHEN @Data IS NULL THEN N''
                WHEN @Data < @Hoje THEN N'A data do pagamento já passou: escolha a de hoje ou outra mais adiante.'
                WHEN @Data > DATEADD(YEAR, 1, @Hoje) THEN N'A data do pagamento está longe demais: escolha até ' + CONVERT(NVARCHAR(10), DATEADD(YEAR, 1, @Hoje), 103) + N'.'
                ELSE N'' END;
END;
GO
