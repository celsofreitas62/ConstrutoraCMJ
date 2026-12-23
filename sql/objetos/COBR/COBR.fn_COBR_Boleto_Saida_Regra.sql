/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Saida_Regra]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Regra completa de uma saída do boleto: a da impressão (fn_COBR_Boleto_Impressao) e,
                no e-mail ao cliente (@Acao = ENVIAR), também não sai o que o banco já informou
                como pago e ainda não foi baixado (B6, regra 1). Usada na prévia do e-mail, na
                lista do PDF e no registro da saída. CODIGO vazio = pode.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Saida_Regra] (@IdBoleto BIGINT, @Situacao VARCHAR(12), @Homologacao BIT, @Conferencia BIT, @Acao VARCHAR(20))
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(CASE WHEN r.CODIGO = '' AND pg.TEXTO IS NOT NULL THEN 'PAGO_NO_BANCO' ELSE r.CODIGO END AS VARCHAR(40)) AS CODIGO,
           CAST(CASE WHEN r.CODIGO = '' AND pg.TEXTO IS NOT NULL THEN LEFT(N'Já foi pago: não vai ao cliente. ' + pg.TEXTO, 400) ELSE r.MENSAGEM END AS NVARCHAR(400)) AS MENSAGEM
    FROM COBR.fn_COBR_Boleto_Impressao(@Situacao, @Homologacao, @Conferencia, @Acao) r
    OUTER APPLY (SELECT p.TEXTO FROM COBR.fn_COBR_Boleto_Pago_Pendente(@IdBoleto) p WHERE @Acao = 'ENVIAR') pg
);
GO
