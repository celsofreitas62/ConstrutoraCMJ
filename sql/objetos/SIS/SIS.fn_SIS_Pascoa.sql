/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Pascoa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Domingo de Páscoa do ano (calendário gregoriano, algoritmo de
                Meeus/Jones/Butcher). Base dos feriados móveis (P01):
                Carnaval, Sexta-feira da Paixão e Corpus Christi.
                Ano fora de 1583..9999 devolve 1º de janeiro do ano 2000
                (nunca NULL; ano assim não acontece no sistema).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT SIS.fn_SIS_Pascoa(2026);   -- 2026-04-05
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Pascoa] (@Ano SMALLINT)
RETURNS DATE
WITH SCHEMABINDING
AS
BEGIN
    IF @Ano IS NULL OR @Ano < 1583 OR @Ano > 9999
        RETURN CAST('20000101' AS DATE);

    DECLARE @a INT = @Ano % 19,
            @b INT = @Ano / 100,
            @c INT = @Ano % 100;
    DECLARE @d INT = @b / 4,
            @e INT = @b % 4,
            @f INT = (@b + 8) / 25;
    DECLARE @g INT = (@b - @f + 1) / 3;
    DECLARE @h INT = (19 * @a + @b - @d - @g + 15) % 30;
    DECLARE @i INT = @c / 4,
            @k INT = @c % 4;
    DECLARE @l INT = (32 + 2 * @e + 2 * @i - @h - @k) % 7;
    DECLARE @m INT = (@a + 11 * @h + 22 * @l) / 451;

    RETURN DATEFROMPARTS(@Ano, (@h + @l - 7 * @m + 114) / 31, ((@h + @l - 7 * @m + 114) % 31) + 1);
END;
GO
