/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Texto_Cnab]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Texto como o Sicredi aceita no CNAB 240 (manual v2.9, item 6.4): maiúsculas, sem
                acento e só com os caracteres da lista do manual. Os símbolos de ordinal e de grau
                somem ("nº 10" vira "N 10"); os outros não aceitos viram espaço. @Tamanho corta no
                tamanho do campo; NULL = sem corte. Nunca devolve NULL.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).

  Homologação:
    -- SELECT COBR.fn_COBR_Texto_Cnab(N'Conceição D''Ávila & Cia – 1º andar', 40);  -- CONCEICAO D AVILA & CIA - 1 ANDAR
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Texto_Cnab]
(
    @Texto    NVARCHAR(400),
    @Tamanho  INT
)
RETURNS VARCHAR(400)
AS
BEGIN
    DECLARE @T NVARCHAR(400) = TRANSLATE(UPPER(ISNULL(@Texto, N'')) COLLATE Latin1_General_BIN2,
                                         N'ÁÀÂÃÄÅÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑÝ–—', N'AAAAAAEEEEIIIIOOOOOUUUUCNY--');
    DECLARE @S NVARCHAR(400);

    WITH D AS (SELECT v.N FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12), (13), (14), (15), (16), (17), (18), (19)) v (N)),
         P AS (SELECT a.N * 20 + b.N + 1 AS POS FROM D a CROSS JOIN D b)
    SELECT @S = STRING_AGG(CAST(CASE WHEN c.L LIKE N'[0-9A-Z]' COLLATE Latin1_General_BIN2 OR CHARINDEX(c.L, N' !*-$()[]{},.;:/\#%&@+=' COLLATE Latin1_General_BIN2) > 0 THEN c.L
                                     WHEN UNICODE(c.L) IN (170, 176, 186) OR UNICODE(c.L) BETWEEN 768 AND 879 THEN N''   -- ordinais, grau e acento solto
                                     ELSE N' ' END AS NVARCHAR(1)), N'') WITHIN GROUP (ORDER BY p.POS)
    FROM P p
    CROSS APPLY (SELECT SUBSTRING(@T, p.POS, 1) COLLATE Latin1_General_BIN2 AS L) c
    WHERE p.POS <= DATALENGTH(@T) / 2;

    SET @S = LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(ISNULL(@S, N''), N' ', N'<>'), N'><', N''), N'<>', N' ')));
    RETURN CAST(RTRIM(LEFT(@S, ISNULL(@Tamanho, 400))) AS VARCHAR(400));
END;
GO
