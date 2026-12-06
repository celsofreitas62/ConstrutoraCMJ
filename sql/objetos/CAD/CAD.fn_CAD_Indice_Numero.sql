/*******************************************************************************
  Objeto      : [CAD].[fn_CAD_Indice_Numero]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Número-índice de um índice (código, ex.: 'INCC-M') num mês
                (qualquer dia do mês serve). NULL se o mês não estiver
                cadastrado (P33a1).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
  Homologação:
    -- SELECT CAD.fn_CAD_Indice_Numero('INCC-M', '2026-11-01');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [CAD].[fn_CAD_Indice_Numero] (@Codigo VARCHAR(20), @Mes DATE)
RETURNS DECIMAL(18,6)
AS
BEGIN
    RETURN (SELECT v.NUMERO_INDICE
            FROM CAD.Indice i
            INNER JOIN CAD.Indice_Valor v ON v.ID_INDICE = i.ID_INDICE
            WHERE i.CODIGO = @Codigo
              AND v.MES = DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1));
END;
GO
