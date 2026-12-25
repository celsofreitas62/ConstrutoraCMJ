/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Unidade_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Nome curto da unidade para telas, avisos e relatórios: "Apto. 5", "Sala 105",
                "Loja 1". Nunca NULL.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Unidade_Nome('SALA', '105');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Unidade_Nome] (@Tipo VARCHAR(12), @Numero VARCHAR(20))
RETURNS NVARCHAR(40)
AS
BEGIN
    RETURN LTRIM(RTRIM(CASE @Tipo WHEN 'APARTAMENTO' THEN N'Apto. ' WHEN 'SALA' THEN N'Sala ' WHEN 'LOJA' THEN N'Loja ' WHEN 'CASA' THEN N'Casa ' WHEN 'LOTE' THEN N'Lote ' ELSE N'' END
           + CONVERT(NVARCHAR(20), ISNULL(@Numero, ''))));
END;
GO
