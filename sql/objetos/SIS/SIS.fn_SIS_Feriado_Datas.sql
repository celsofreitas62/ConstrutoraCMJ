/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Feriado_Datas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : FONTE ÚNICA das datas dos feriados (P01): para cada ano da
                faixa, a data de cada feriado ativo de SIS.Feriado (fixo,
                móvel pela Páscoa ou data única), respeitando ANO_INICIO e
                ANO_FIM. Usada pela geração do SIS.Calendario e pelas
                funções de dia útil quando a data está fora do calendário.
                Uma linha por feriado (dois feriados na mesma data = duas
                linhas). Faixa limitada a 1.000 anos.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT * FROM SIS.fn_SIS_Feriado_Datas(2026, 2026) ORDER BY DT;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Feriado_Datas] (@AnoInicio SMALLINT, @AnoFim SMALLINT)
RETURNS TABLE
AS
RETURN
(
    WITH Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
    Ano AS (
        SELECT CAST(ISNULL(@AnoInicio, 2000) + a.n * 100 + b.n * 10 + c.n AS SMALLINT) AS ANO
        FROM Digito a CROSS JOIN Digito b CROSS JOIN Digito c
        WHERE ISNULL(@AnoInicio, 2000) + a.n * 100 + b.n * 10 + c.n <= ISNULL(@AnoFim, ISNULL(@AnoInicio, 2000))
    )
    SELECT x.DT,
           y.ANO,
           f.ID_FERIADO,
           f.CODIGO,
           f.DESCRICAO,
           f.TIPO,
           f.ABRANGENCIA,
           f.BANCO_FECHA,
           f.EMPRESA_FECHA
    FROM Ano y
    INNER JOIN SIS.Feriado f
            ON f.ATIVO = 1
           AND y.ANO BETWEEN ISNULL(f.ANO_INICIO, 1583) AND ISNULL(f.ANO_FIM, 9999)
           AND (f.TIPO <> 'DATA' OR YEAR(f.DT_FERIADO) = y.ANO)
    CROSS APPLY (SELECT CASE f.TIPO
                            WHEN 'FIXO'   THEN DATEFROMPARTS(y.ANO, f.MES, f.DIA)
                            WHEN 'PASCOA' THEN DATEADD(DAY, f.DIAS_PASCOA, SIS.fn_SIS_Pascoa(y.ANO))
                            ELSE f.DT_FERIADO
                        END AS DT) x
);
GO
