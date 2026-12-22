/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Codigo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Código de barras (44) e linha digitável (47, só dígitos) do boleto
                Sicredi (manual CNAB 240 v2.9, itens 10.2 a 10.9):
                748 9 DV fator(4) valor(10) campo livre(25); campo livre = 1 (com
                registro) + 1 (carteira simples) + nosso número + cooperativa + posto +
                beneficiário + 1 (há valor) + 0 + dígito módulo 11.
                Fator de vencimento: dias desde 07/10/1997; depois de 9999
                (21/02/2025) volta a 1000 em 22/02/2025.
                O exemplo impresso no item 10.9.3 do manual é de cobrança antiga (tipo
                3, sem registro); a mesma conta reproduz aquele exemplo com o tipo 3.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Boleto_Codigo('072000031', '0165', '02', '00623', 150.35, '2007-12-20');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Codigo] (@NossoNumero VARCHAR(9), @Cooperativa CHAR(4), @Posto CHAR(2), @Beneficiario CHAR(5), @Valor DECIMAL(18,2), @Vencimento DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(b.CODIGO AS VARCHAR(44)) AS CODIGO_BARRAS,
           CAST('7489' + LEFT(l.CAMPO, 5)          + COBR.fn_COBR_Modulo10('7489' + LEFT(l.CAMPO, 5))
                + SUBSTRING(l.CAMPO, 6, 10)        + COBR.fn_COBR_Modulo10(SUBSTRING(l.CAMPO, 6, 10))
                + SUBSTRING(l.CAMPO, 16, 10)       + COBR.fn_COBR_Modulo10(SUBSTRING(l.CAMPO, 16, 10))
                + SUBSTRING(b.CODIGO, 5, 1) + f.FATOR_VALOR AS VARCHAR(47)) AS LINHA_DIGITAVEL
    FROM (SELECT '11' + @NossoNumero + @Cooperativa + @Posto + @Beneficiario + '10' AS BASE) x
    CROSS APPLY (SELECT x.BASE + COBR.fn_COBR_Modulo11(x.BASE, 0) AS CAMPO) l
    CROSS APPLY (SELECT CONVERT(VARCHAR(4), CASE WHEN DATEDIFF(DAY, '19971007', @Vencimento) <= 9999 THEN DATEDIFF(DAY, '19971007', @Vencimento)
                                                 ELSE (DATEDIFF(DAY, '19971007', @Vencimento) - 1000) % 9000 + 1000 END)
                        + RIGHT('0000000000' + CONVERT(VARCHAR(20), CONVERT(BIGINT, @Valor * 100)), 10) AS FATOR_VALOR) f
    CROSS APPLY (SELECT '7489' + COBR.fn_COBR_Modulo11('7489' + f.FATOR_VALOR + l.CAMPO, 1) + f.FATOR_VALOR + l.CAMPO AS CODIGO) b
    WHERE LEN(@NossoNumero) = 9 AND @Valor > 0 AND @Valor <= 99999999.99 AND @Vencimento >= '20000703'
);
GO
