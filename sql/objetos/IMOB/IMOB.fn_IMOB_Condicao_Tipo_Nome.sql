/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Condicao_Tipo_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Nome da parte da condição de pagamento como aparece nas telas. Nunca NULL.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Condicao_Tipo_Nome('MENSAL');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Condicao_Tipo_Nome] (@Tipo VARCHAR(15))
RETURNS NVARCHAR(20)
AS
BEGIN
    RETURN CASE @Tipo WHEN 'AVISTA' THEN N'À vista' WHEN 'RESERVA' THEN N'Reserva' WHEN 'ENTRADA' THEN N'Entrada' WHEN 'APORTE' THEN N'Aporte'
                      WHEN 'MENSAL' THEN N'Mensal' WHEN 'SEMESTRAL' THEN N'Semestral' WHEN 'ANUAL' THEN N'Anual' WHEN 'CHAVES' THEN N'Chaves'
                      WHEN 'FINANCIAMENTO' THEN N'Financiamento' ELSE N'' END;
END;
GO
