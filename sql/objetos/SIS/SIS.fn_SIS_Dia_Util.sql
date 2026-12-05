/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Dia_Util]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : 1 se a data é dia útil, 0 se não é (P01).
                @Calendario: 'BANCO' (padrão; sábado, domingo e feriados em
                que o banco fecha) ou 'EMPRESA' (expediente da empresa: domingo,
                sábado conforme CALENDARIO_SABADO_EMPRESA e feriados em que a
                empresa fecha). Lê o SIS.Calendario; data fora da faixa do
                calendário é calculada na hora pela mesma fonte
                (SIS.fn_SIS_Feriado_Datas). Data nula devolve 0.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT SIS.fn_SIS_Dia_Util('2026-12-25', 'BANCO');   -- 0 (Natal)
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Dia_Util] (@Data DATE, @Calendario VARCHAR(7))
RETURNS BIT
AS
BEGIN
    DECLARE @Util       BIT;
    DECLARE @Empresa    BIT = CASE WHEN UPPER(ISNULL(@Calendario, 'BANCO')) = 'EMPRESA' THEN 1 ELSE 0 END;
    DECLARE @DiaSemana  INT;

    IF @Data IS NULL RETURN CAST(0 AS BIT);

    SELECT @Util = CASE WHEN @Empresa = 1 THEN c.UTIL_EMPRESA ELSE c.UTIL_BANCO END
    FROM SIS.Calendario c
    WHERE c.DT = @Data;

    IF @Util IS NOT NULL RETURN @Util;

    -- Fora da faixa do calendário: calcula pela mesma regra
    SET @DiaSemana = DATEDIFF(DAY, '19000107', @Data) % 7 + 1;   -- 1 = domingo
    IF @DiaSemana = 1 RETURN CAST(0 AS BIT);
    IF @DiaSemana = 7 AND (@Empresa = 0 OR SIS.fn_SIS_Parametro_SN('CALENDARIO_SABADO_EMPRESA') = 0) RETURN CAST(0 AS BIT);

    IF EXISTS (SELECT 1
               FROM SIS.fn_SIS_Feriado_Datas(YEAR(@Data), YEAR(@Data)) f
               WHERE f.DT = @Data
                 AND ((@Empresa = 1 AND f.EMPRESA_FECHA = 1) OR (@Empresa = 0 AND f.BANCO_FECHA = 1)))
        RETURN CAST(0 AS BIT);

    RETURN CAST(1 AS BIT);
END;
GO
