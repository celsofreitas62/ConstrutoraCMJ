/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Dia_Util_Ajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Data que cai em dia não útil vai para outro dia útil (P01).
                @Regra: 'PROXIMO' (padrão; próximo dia útil), 'ANTERIOR' (dia
                útil anterior) ou 'MANTER' (devolve a própria data). Data que
                já é útil volta igual. @Calendario: 'BANCO' ou 'EMPRESA'
                (ver SIS.fn_SIS_Dia_Util). Procura até 100 dias; data nula
                volta nula (não há data segura para pôr no lugar).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT SIS.fn_SIS_Dia_Util_Ajustar('2026-12-25', 'BANCO', 'PROXIMO');   -- 2026-12-28
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Dia_Util_Ajustar] (@Data DATE, @Calendario VARCHAR(7), @Regra VARCHAR(8))
RETURNS DATE
AS
BEGIN
    DECLARE @Resultado DATE;
    DECLARE @Empresa   BIT = CASE WHEN UPPER(ISNULL(@Calendario, 'BANCO')) = 'EMPRESA' THEN 1 ELSE 0 END;
    DECLARE @Sentido   INT = CASE WHEN UPPER(ISNULL(@Regra, 'PROXIMO')) = 'ANTERIOR' THEN -1 ELSE 1 END;

    IF @Data IS NULL OR UPPER(ISNULL(@Regra, 'PROXIMO')) = 'MANTER' RETURN @Data;
    IF SIS.fn_SIS_Dia_Util(@Data, @Calendario) = 1 RETURN @Data;

    WITH Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
    Num AS (SELECT a.n * 10 + b.n + 1 AS n FROM Digito a CROSS JOIN Digito b)
    SELECT TOP 1 @Resultado = x.DT
    FROM Num
    CROSS APPLY (SELECT DATEADD(DAY, Num.n * @Sentido, @Data) AS DT) x
    LEFT JOIN SIS.Calendario c ON c.DT = x.DT
    WHERE CASE WHEN c.DT IS NULL THEN SIS.fn_SIS_Dia_Util(x.DT, @Calendario)
               WHEN @Empresa = 1 THEN c.UTIL_EMPRESA
               ELSE c.UTIL_BANCO END = 1
    ORDER BY Num.n;

    RETURN ISNULL(@Resultado, @Data);
END;
GO
