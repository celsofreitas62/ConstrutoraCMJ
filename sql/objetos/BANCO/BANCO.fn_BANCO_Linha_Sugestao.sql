/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Linha_Sugestao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : O que o sistema deduz de uma linha do extrato para lançá-la
                (etapa 04i4, aprovado em 02/12/2026): TIPO do lançamento (P
                para débito, R para crédito), FORMA de pagamento sugerida pelo
                tipo da transação e pelo histórico do OFX, e LIQUIDACAO = 1
                quando o crédito parece liquidação de cobrança (trechos do
                parâmetro BANCO_LIQUIDACAO_TEXTOS): essas linhas se resolvem
                por "Procurar outros movimentos", não por lançamento novo.
                Function em linha (fonte única para a ficha, a lista e a
                gravação).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4a).
  Homologação (LOCAL):
    -- SELECT TOP 20 l.HISTORICO, s.* FROM BANCO.Extrato_Linha l CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Linha_Sugestao] (@IdExtratoLinha BIGINT)
RETURNS TABLE
AS
RETURN
    SELECT l.ID_EXTRATO_LINHA,
           CAST(CASE WHEN l.VALOR < 0 THEN 'P' ELSE 'R' END AS CHAR(1)) AS TIPO,
           CAST(CASE WHEN l.TIPO_OFX = 'CHECK' OR h.H LIKE N'%CHEQUE%' THEN 'CHEQUE'
                     WHEN h.H LIKE N'%PIX%' THEN 'PIX'
                     WHEN h.H LIKE N'%TED%' THEN 'TED'
                     WHEN h.H LIKE N'%BOLETO%' OR h.H LIKE N'%COBRANCA%' OR h.H LIKE N'%COB %' THEN 'BOLETO'
                     WHEN h.H LIKE N'%DINHEIRO%' OR h.H LIKE N'%SAQUE%' THEN 'DINHEIRO'
                     WHEN l.VALOR < 0 THEN 'DEBITO'
                     ELSE 'OUTRA' END AS VARCHAR(12)) AS FORMA,
           CAST(CASE WHEN l.VALOR > 0
                      AND EXISTS (SELECT 1 FROM STRING_SPLIT(ISNULL(SIS.fn_SIS_Parametro('BANCO_LIQUIDACAO_TEXTOS'), N''), N',') s
                                  WHERE LTRIM(RTRIM(s.value)) <> N''
                                    AND h.H LIKE N'%' + UPPER(LTRIM(RTRIM(s.value))) + N'%')
                     THEN 1 ELSE 0 END AS BIT) AS LIQUIDACAO
    FROM BANCO.Extrato_Linha l WITH (NOLOCK)
    CROSS APPLY (SELECT UPPER(l.HISTORICO) AS H) h
    WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
GO
