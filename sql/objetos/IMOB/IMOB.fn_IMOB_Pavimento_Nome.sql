/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Pavimento_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Nome do pavimento: 0 = "Térreo", 2 = "2º pavimento", -1 = "Subsolo 1".
                NULL = vazio. Nunca NULL.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Pavimento_Nome(-1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Pavimento_Nome] (@Pavimento SMALLINT)
RETURNS NVARCHAR(30)
AS
BEGIN
    RETURN CASE WHEN @Pavimento IS NULL THEN N''
                WHEN @Pavimento = 0 THEN N'Térreo'
                WHEN @Pavimento < 0 THEN N'Subsolo ' + CONVERT(NVARCHAR(6), -CONVERT(INT, @Pavimento))
                ELSE CONVERT(NVARCHAR(6), @Pavimento) + N'º pavimento' END;
END;
GO
