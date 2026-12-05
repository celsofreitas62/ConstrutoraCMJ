/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Vencimento_Ajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Vencimento que cai em dia sem expediente bancário (P01):
                aplica a regra do parâmetro FIN_VENC_NAO_UTIL_PAGAR (@Tipo
                'P') ou FIN_VENC_NAO_UTIL_RECEBER (@Tipo 'R'): PROXIMO
                (padrão aprovado pelo Celso em 05/12/2026), ANTERIOR ou
                MANTER, sempre pelo calendário BANCO. Usada pelas
                ocorrências mensais (P02), parcelas de venda e boletos.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- SELECT FIN.fn_FIN_Vencimento_Ajustar('2026-11-15', 'P');   -- 2026-11-16
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Vencimento_Ajustar] (@Data DATE, @Tipo CHAR(1))
RETURNS DATE
AS
BEGIN
    DECLARE @Regra VARCHAR(8) = UPPER(LTRIM(RTRIM(CAST(ISNULL(SIS.fn_SIS_Parametro(
                                    CASE WHEN @Tipo = 'P' THEN 'FIN_VENC_NAO_UTIL_PAGAR' ELSE 'FIN_VENC_NAO_UTIL_RECEBER' END), N'') AS VARCHAR(8)))));

    IF @Regra NOT IN ('PROXIMO', 'ANTERIOR', 'MANTER') SET @Regra = 'PROXIMO';

    RETURN SIS.fn_SIS_Dia_Util_Ajustar(@Data, 'BANCO', @Regra);
END;
GO
