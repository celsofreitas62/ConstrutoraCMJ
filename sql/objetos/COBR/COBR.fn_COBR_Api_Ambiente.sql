/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Api_Ambiente]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Com qual Sicredi o sistema pode falar (B7a, regra 6 aprovada pelo Celso em 23/12/2026):
                SIMULADOR  qualquer banco de dados que não seja o SISTEMACMJ (ex.: _LOCAL);
                TESTE      ambiente de testes do Sicredi: boleto de homologação ou sistema
                           com AMBIENTE diferente de PRODUCAO;
                PRODUCAO   só boleto de verdade, no sistema oficial.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Api_Ambiente] (@Homologacao BIT)
RETURNS VARCHAR(10)
AS
BEGIN
    IF DB_NAME() <> N'SISTEMACMJ' RETURN 'SIMULADOR';
    IF ISNULL(@Homologacao, 1) = 1 OR UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'')))) <> N'PRODUCAO' RETURN 'TESTE';
    RETURN 'PRODUCAO';
END;
GO
