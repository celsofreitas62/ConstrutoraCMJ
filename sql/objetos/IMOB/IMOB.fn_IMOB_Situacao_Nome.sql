/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Situacao_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Nome da situação da unidade como aparece nas telas. Nunca NULL.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Situacao_Nome('FORA_VENDA');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Situacao_Nome] (@Situacao VARCHAR(12))
RETURNS NVARCHAR(20)
AS
BEGIN
    RETURN CASE @Situacao WHEN 'DISPONIVEL' THEN N'Disponível' WHEN 'RESERVADA' THEN N'Reservada' WHEN 'VENDIDA' THEN N'Vendida'
                          WHEN 'PERMUTADA' THEN N'Permutada' WHEN 'FORA_VENDA' THEN N'Fora de venda' ELSE N'' END;
END;
GO
