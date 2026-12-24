/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Pagamento]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : O que fazer com o pagamento que o banco informou de um boleto do SisCMJ. Regra única do
                arquivo de retorno (fn_COBR_Retorno_Titulos) e da consulta pela API
                (COBR_Api_Pagos_Gravar), com as regras aprovadas pelo Celso em 23/12/2026.
                Devolve 1 linha: ACAO (PAGAR, INFORMAR ou CONFERIR), CODIGO, TEXTO e AVISO.
                @Origem: por onde a notícia chegou (CNAB ou API). O mesmo pagamento já trazido pelo outro
                caminho (mesmo valor, data até @Dias) é JA_FEITO: não vira pagamento em dobro.
                @Outros: soma de desconto, abatimento, IOF e outros valores (qualquer um = não fecha).
                @Vez: 1 = primeiro pagamento deste boleto na mesma leva.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e), com as regras que estavam na fn_COBR_Retorno_Titulos; JA_FEITO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Pagamento]
(
    @IdBoleto      BIGINT,
    @IdConta       INT,
    @Origem        VARCHAR(5),
    @Homologacao   BIT,
    @Valor         DECIMAL(18,2),
    @Acrescimo     DECIMAL(18,2),
    @Outros        DECIMAL(18,2),
    @ValorPago     DECIMAL(18,2),
    @ValorLiquido  DECIMAL(18,2),
    @DtOcorrencia  DATE,
    @DtCredito     DATE,
    @Vez           INT,
    @Hoje          DATE,
    @Dias          INT
)
RETURNS TABLE
AS
RETURN
(
    SELECT TOP (1) CAST(q.ACAO AS VARCHAR(15)) AS ACAO, CAST(q.CODIGO AS VARCHAR(40)) AS CODIGO, CAST(q.TEXTO AS NVARCHAR(400)) AS TEXTO, CAST(q.AVISO AS NVARCHAR(400)) AS AVISO
    FROM COBR.Boleto b
    CROSS APPLY COBR.fn_COBR_Retorno_Parcela(b.ID_PARCELA, @IdConta, b.VALOR, @ValorPago, @DtCredito, @Dias) g
    CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.ACAO = 'PAGAR') THEN 1 ELSE 0 END AS JA_VEIO,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Outro_Caminho(b.ID_CONVENIO, b.NOSSO_NUMERO, @Origem, @ValorPago, @DtOcorrencia, @Dias) o) THEN 1 ELSE 0 END AS OUTRO_CAMINHO,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto o WHERE o.ID_PARCELA = b.ID_PARCELA AND o.ID_BOLETO <> b.ID_BOLETO
                                                                       AND o.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')) THEN 1 ELSE 0 END AS OUTRO_ATIVO) h
    CROSS APPLY
    (VALUES
        (1, CASE WHEN @Homologacao = 1 OR b.HOMOLOGACAO = 1 THEN 1 ELSE 0 END, 'INFORMAR', 'HOMOLOGACAO', N' É boleto de homologação: não gera baixa.', N''),
        (1.5, CASE WHEN @Vez = 1 AND h.OUTRO_CAMINHO = 1 THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO',
            CASE @Origem WHEN 'API' THEN N' O SisCMJ já sabia deste pagamento, pelo arquivo de retorno.' ELSE N' O SisCMJ já sabia deste pagamento, pela API do Sicredi.' END, N''),
        (2, CASE WHEN @Outros <> 0 OR @ValorPago <> @Valor + @Acrescimo OR @ValorLiquido <> @ValorPago THEN 1 ELSE 0 END, 'CONFERIR', 'VALOR_NAO_FECHA',
            N' O valor pago não fecha com o valor do boleto mais juros e multa.', N''),
        (3, CASE WHEN @DtCredito IS NULL OR @DtOcorrencia IS NULL THEN 1 ELSE 0 END, 'CONFERIR', 'SEM_DATA', N' O banco não informou a data do pagamento ou do crédito.', N''),
        (4, CASE WHEN @Acrescimo > 0 AND @DtOcorrencia <= b.DT_VENCIMENTO THEN 1 ELSE 0 END, 'CONFERIR', 'ACRESCIMO_SEM_ATRASO', N' O banco cobrou juros ou multa de boleto pago em dia.', N''),
        (5, CASE WHEN @Vez > 1 OR h.JA_VEIO = 1 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' O banco já tinha informado um pagamento deste boleto: o cliente pode ter pago duas vezes.', N''),
        (6, CASE WHEN g.CODIGO <> '' THEN 1 ELSE 0 END, g.ACAO, g.CODIGO, g.TEXTO, g.AVISO),
        (10, 1, 'PAGAR', '', N'',
            CASE WHEN @DtCredito > @Hoje THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), @DtCredito, 103) + N'. ' ELSE N'' END
            + CASE WHEN @Acrescimo = 0 AND DATEDIFF(DAY, b.DT_VENCIMENTO, @DtOcorrencia) > 5 AND b.MULTA_PERC + b.JUROS_MES_PERC > 0 THEN N'Pago com atraso e o banco não cobrou juros nem multa. ' ELSE N'' END
            + CASE WHEN b.SITUACAO IN ('RECUSADO', 'BAIXADO', 'CANCELADO') THEN N'No SisCMJ este boleto já estava encerrado. ' ELSE N'' END
            + CASE WHEN h.OUTRO_ATIVO = 1 THEN N'A parcela tem outro boleto valendo: ele precisa ser baixado no banco.' ELSE N'' END)
    ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
    WHERE b.ID_BOLETO = @IdBoleto AND q.VALE = 1
    ORDER BY q.ORDEM
);
GO
