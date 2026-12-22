/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Impressao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Fonte ÚNICA da regra do que pode sair impresso (B2c, regras aprovadas pelo
                Celso em 22/12/2026): para o cliente só o boleto já registrado no banco (o
                vencido também sai); antes disso, ou em homologação, só a via de conferência
                (@Conferencia = 1), que leva tarja e nunca vai por e-mail (@Acao = ENVIAR);
                encerrado ou com a baixa pedida não sai. CODIGO vazio = pode.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Impressao] (@Situacao VARCHAR(12), @Homologacao BIT, @Conferencia BIT, @Acao VARCHAR(20))
RETURNS TABLE
AS
RETURN
(
    SELECT k.CODIGO,
           CAST(CASE k.CODIGO
                    WHEN 'NAO_ENCONTRADO' THEN N'Boleto não encontrado.'
                    WHEN 'LIQUIDADO'      THEN N'Boleto já pago: não sai mais. Para o cliente, use o recibo.'
                    WHEN 'BAIXA_PEDIDA'   THEN N'A baixa deste boleto já foi pedida ao banco: não sai mais.'
                    WHEN 'BAIXADO'        THEN N'Boleto baixado no banco: não sai mais.'
                    WHEN 'CANCELADO'      THEN N'Boleto cancelado: não sai mais.'
                    WHEN 'RECUSADO'       THEN N'O banco recusou este boleto: corrija e emita outro.'
                    WHEN 'HOMOLOGACAO'    THEN N'Boleto de homologação: não vai para o cliente, só sai a via de conferência.'
                    WHEN 'NAO_REGISTRADO' THEN N'O banco ainda não confirmou este boleto: só sai a via de conferência.'
                    ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM
    FROM (SELECT CAST(CASE WHEN @Situacao IS NULL THEN 'NAO_ENCONTRADO'
                           WHEN @Situacao NOT IN ('EMITIDO', 'ENVIADO', 'REGISTRADO') THEN @Situacao
                           WHEN ISNULL(@Conferencia, 0) = 1 AND ISNULL(@Acao, '') <> 'ENVIAR' THEN ''
                           WHEN @Homologacao = 1 THEN 'HOMOLOGACAO'
                           WHEN @Situacao <> 'REGISTRADO' THEN 'NAO_REGISTRADO'
                           ELSE '' END AS VARCHAR(40)) AS CODIGO) k
);
GO
