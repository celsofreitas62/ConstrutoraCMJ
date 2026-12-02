/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Texto_Chave]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Texto-chave do histórico do extrato para as regras de
                classificação (etapa 04i4b, aprovado em 02/12/2026): maiúsculas,
                sem acento, hífen e barra viram espaço e saem as palavras com
                algum número (datas, CPF/CNPJ, número do cheque, terminal),
                para "TARIFA PACOTE 11/2026" e "TARIFA PACOTE 12/2026" caírem
                na mesma regra. Ex.: "PAGAMENTO PIX-PIX_DEB 04843666610 José
                Messias" = "PAGAMENTO PIX PIX_DEB JOSE MESSIAS". Até 200
                caracteres; nunca NULL (texto vazio quando não sobra nada).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
  Homologação (LOCAL):
    -- SELECT BANCO.fn_BANCO_Texto_Chave(N'TARIFA PACOTE 11/2026');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Texto_Chave] (@Texto NVARCHAR(400))
RETURNS NVARCHAR(200)
AS
BEGIN
    DECLARE @T NVARCHAR(400) = UPPER(TRANSLATE(ISNULL(@Texto, N''), N'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ-/', N'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN  '));
    RETURN ISNULL(LEFT((SELECT STRING_AGG(s.value, N' ') WITHIN GROUP (ORDER BY s.ordinal)
                        FROM STRING_SPLIT(@T, N' ', 1) s
                        WHERE s.value <> N'' AND s.value NOT LIKE N'%[0-9]%'), 200), N'');
END;
GO
