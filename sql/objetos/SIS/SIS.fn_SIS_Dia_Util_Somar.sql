/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Dia_Util_Somar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Soma (ou subtrai, com @Dias negativo) dias ÚTEIS a uma data
                (P01): @Dias = 1 devolve o próximo dia útil depois da data;
                -1, o dia útil anterior; 0, a própria data. Ex.: "boleto
                pago, crédito em 2 dias úteis". @Calendario: 'BANCO' ou
                'EMPRESA'. Limite de 3.000 dias úteis; data nula volta nula.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT SIS.fn_SIS_Dia_Util_Somar('2026-12-24', 1, 'BANCO');   -- 2026-12-28
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Dia_Util_Somar] (@Data DATE, @Dias INT, @Calendario VARCHAR(7))
RETURNS DATE
AS
BEGIN
    DECLARE @Resultado DATE;
    DECLARE @Empresa   BIT = CASE WHEN UPPER(ISNULL(@Calendario, 'BANCO')) = 'EMPRESA' THEN 1 ELSE 0 END;
    DECLARE @Qtd       INT = ABS(ISNULL(@Dias, 0));
    DECLARE @Sentido   INT = CASE WHEN ISNULL(@Dias, 0) < 0 THEN -1 ELSE 1 END;

    IF @Data IS NULL OR @Qtd = 0 RETURN @Data;
    IF @Qtd > 3000 SET @Qtd = 3000;

    WITH Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
    Num AS (
        SELECT a.n * 1000 + b.n * 100 + c.n * 10 + d.n + 1 AS n
        FROM Digito a CROSS JOIN Digito b CROSS JOIN Digito c CROSS JOIN Digito d
        WHERE a.n * 1000 + b.n * 100 + c.n * 10 + d.n + 1 <= @Qtd * 2 + 60
    ),
    Util AS (
        SELECT x.DT, ROW_NUMBER() OVER (ORDER BY Num.n) AS ORDEM
        FROM Num
        CROSS APPLY (SELECT DATEADD(DAY, Num.n * @Sentido, @Data) AS DT) x
        LEFT JOIN SIS.Calendario c ON c.DT = x.DT
        WHERE CASE WHEN c.DT IS NULL THEN SIS.fn_SIS_Dia_Util(x.DT, @Calendario)
                   WHEN @Empresa = 1 THEN c.UTIL_EMPRESA
                   ELSE c.UTIL_BANCO END = 1
    )
    SELECT @Resultado = u.DT
    FROM Util u
    WHERE u.ORDEM = @Qtd;

    RETURN ISNULL(@Resultado, @Data);
END;
GO
