/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Valor_Extenso]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Valor em reais por extenso, para recibos, contratos, termos de
                quitação e declarações. Ex.: 1234.56 = "mil duzentos e trinta e
                quatro reais e cinquenta e seis centavos".
                Vai até 999 trilhões. NULL, negativo ou acima disso devolve
                texto vazio (nunca NULL): quem chama confere.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).

  Homologação (LOCAL):
    -- SELECT SIS.fn_SIS_Valor_Extenso(1234.56);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Valor_Extenso] (@Valor DECIMAL(18,2))
RETURNS NVARCHAR(600)
AS
BEGIN
    IF @Valor IS NULL OR @Valor < 0 OR @Valor >= 1000000000000000 RETURN N'';
    IF @Valor = 0 RETURN N'zero reais';

    DECLARE @I     BIGINT = CONVERT(BIGINT, FLOOR(@Valor));
    DECLARE @Cent  INT    = CONVERT(INT, (@Valor - FLOOR(@Valor)) * 100);
    DECLARE @Res   NVARCHAR(600) = N'';
    DECLARE @T     NVARCHAR(100);
    DECLARE @K     INT = 4;           -- 4 trilhão, 3 bilhão, 2 milhão, 1 mil, 0 unidade, -1 centavos
    DECLARE @Ant   INT = NULL;        -- último grupo escrito
    DECLARE @Pot   BIGINT;
    DECLARE @G     INT;
    DECLARE @D     INT;

    WHILE @K >= -1
    BEGIN
        IF @K >= 0
        BEGIN
            SET @Pot = POWER(CAST(1000 AS BIGINT), @K);
            SET @G   = CONVERT(INT, (@I / @Pot) % 1000);
        END
        ELSE
            SET @G = @Cent;

        IF @G > 0
        BEGIN
            -- o grupo de até três algarismos
            SET @D = @G % 100;
            SET @T = CASE WHEN @G = 100 THEN N'cem'
                          WHEN @G > 100 THEN CHOOSE(@G / 100, N'cento', N'duzentos', N'trezentos', N'quatrocentos', N'quinhentos',
                                                    N'seiscentos', N'setecentos', N'oitocentos', N'novecentos')
                          ELSE N'' END;
            IF @D > 0
                SET @T = @T + CASE WHEN @T <> N'' THEN N' e ' ELSE N'' END
                       + CASE WHEN @D < 20
                              THEN CHOOSE(@D, N'um', N'dois', N'três', N'quatro', N'cinco', N'seis', N'sete', N'oito', N'nove', N'dez', N'onze',
                                          N'doze', N'treze', N'quatorze', N'quinze', N'dezesseis', N'dezessete', N'dezoito', N'dezenove')
                              ELSE CHOOSE(@D / 10 - 1, N'vinte', N'trinta', N'quarenta', N'cinquenta', N'sessenta', N'setenta', N'oitenta', N'noventa')
                                   + CASE WHEN @D % 10 > 0
                                          THEN N' e ' + CHOOSE(@D % 10, N'um', N'dois', N'três', N'quatro', N'cinco', N'seis', N'sete', N'oito', N'nove')
                                          ELSE N'' END END;

            IF @K = -1
                SET @Res = @Res + CASE WHEN @Res <> N'' THEN N' e ' ELSE N'' END + @T + CASE WHEN @G = 1 THEN N' centavo' ELSE N' centavos' END;
            ELSE
            BEGIN
                SET @T = CASE WHEN @K = 1 AND @G = 1 THEN N'mil'
                              ELSE @T + CASE @K WHEN 4 THEN CASE WHEN @G = 1 THEN N' trilhão' ELSE N' trilhões' END
                                                WHEN 3 THEN CASE WHEN @G = 1 THEN N' bilhão'  ELSE N' bilhões'  END
                                                WHEN 2 THEN CASE WHEN @G = 1 THEN N' milhão'  ELSE N' milhões'  END
                                                WHEN 1 THEN N' mil' ELSE N'' END END;
                SET @Res = @Res
                         + CASE WHEN @Res = N'' THEN N''
                                WHEN @I % @Pot = 0 AND (@G <= 100 OR @G % 100 = 0) THEN N' e '
                                WHEN @Ant = 1 THEN N' '
                                ELSE N', ' END
                         + @T;
                SET @Ant = @K;
            END;
        END;

        IF @K = 0 AND @I > 0
            SET @Res = @Res + CASE WHEN @I = 1 THEN N' real' WHEN @I % 1000000 = 0 THEN N' de reais' ELSE N' reais' END;
        SET @K = @K - 1;
    END;

    RETURN @Res;
END;
GO
