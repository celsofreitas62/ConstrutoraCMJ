/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Tipo_Parcela_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Nome do tipo de parcela de venda para a planilha (P33a2):
                @Modo 'ACCESS' = como veio do Access; 'ARRUMADO' = nome padrão
                (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva,
                Sinal), mantendo o número quando houver ("Mensal 2"). O modo
                vem do parâmetro FIN_REAJUSTE_TIPO_PARCELA (pergunta 10 do
                questionário P33a).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
  Homologação:
    -- SELECT FIN.fn_FIN_Tipo_Parcela_Nome(N'Semestral4', 'ARRUMADO'), FIN.fn_FIN_Tipo_Parcela_Nome(N'Aual', 'ARRUMADO');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Tipo_Parcela_Nome] (@Tipo NVARCHAR(30), @Modo VARCHAR(10))
RETURNS NVARCHAR(30)
AS
BEGIN
    DECLARE @t NVARCHAR(30) = LTRIM(RTRIM(ISNULL(@Tipo, N'')));
    IF ISNULL(@Modo, 'ACCESS') <> 'ARRUMADO' OR @t = N'' RETURN @t;

    DECLARE @Num NVARCHAR(5) = N'';
    DECLARE @i INT = LEN(@t);
    WHILE @i > 0 AND SUBSTRING(@t, @i, 1) LIKE N'[0-9]' SET @i -= 1;
    IF @i < LEN(@t) SELECT @Num = SUBSTRING(@t, @i + 1, 5), @t = RTRIM(LEFT(@t, @i));

    SET @t = CASE
                 WHEN @t LIKE N'Mensa%'     THEN N'Mensal'
                 WHEN @t LIKE N'Semest%'    THEN N'Semestral'
                 WHEN @t LIKE N'A%ual%' OR @t LIKE N'Anua%' THEN N'Anual'
                 WHEN @t LIKE N'Chave%'     THEN N'Chaves'
                 WHEN @t LIKE N'Aporte%'    THEN N'Aporte'
                 WHEN @t LIKE N'Entrada%'   THEN N'Entrada'
                 WHEN @t LIKE N'Reserva%'   THEN N'Reserva'
                 WHEN @t LIKE N'Sinal%'     THEN N'Sinal'
                 WHEN @t LIKE N'Bimest%'    THEN N'Bimestral'
                 WHEN @t LIKE N'Trimest%'   THEN N'Trimestral'
                 ELSE UPPER(LEFT(@t, 1)) + LOWER(SUBSTRING(@t, 2, 30)) END;
    RETURN LEFT(@t + CASE WHEN @Num <> N'' THEN N' ' + @Num ELSE N'' END, 30);
END;
GO
