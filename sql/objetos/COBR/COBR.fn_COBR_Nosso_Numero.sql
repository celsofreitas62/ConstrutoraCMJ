/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Nosso_Numero]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Nosso número do Sicredi com 9 dígitos, AABXXXXXD (sem barra e hífen):
                ano com 2 dígitos, byte de geração, sequencial com 5 e o dígito módulo
                11 de cooperativa + posto + beneficiário + ano + byte + sequencial.
                Vazio quando algum dado é inválido.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).

  Homologação (LOCAL):
    -- SELECT COBR.fn_COBR_Nosso_Numero('0165', '02', '00623', 2007, 2, 3);  -- 072000031 (exemplo do manual)
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Nosso_Numero] (@Cooperativa CHAR(4), @Posto CHAR(2), @Beneficiario CHAR(5), @Ano SMALLINT, @Byte TINYINT, @Sequencial INT)
RETURNS VARCHAR(9)
AS
BEGIN
    DECLARE @Base VARCHAR(8), @Dv CHAR(1);

    IF @Byte NOT BETWEEN 1 AND 9 OR @Sequencial NOT BETWEEN 0 AND 99999 OR @Ano NOT BETWEEN 2000 AND 2099 RETURN '';

    SET @Base = RIGHT(CONVERT(VARCHAR(4), @Ano), 2) + CONVERT(CHAR(1), @Byte) + RIGHT('00000' + CONVERT(VARCHAR(5), @Sequencial), 5);
    SET @Dv   = COBR.fn_COBR_Modulo11(@Cooperativa + @Posto + @Beneficiario + @Base, 0);

    RETURN CASE WHEN @Dv = '' OR @Base IS NULL THEN '' ELSE @Base + @Dv END;
END;
GO
