/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_De_Fora_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : O pagamento de boleto emitido fora do SisCMJ pode ser baixado? Regra única (B4d1), para
                a lista e para a baixa. Mesmas regras de valor e data da fn_COBR_Retorno_Titulos.
                Devolve 1 linha se o item existe. CODIGO vazio = pode escolher a parcela. Senão:
                NAO_PENDENTE, HOMOLOGACAO, VALOR_NAO_FECHA, SEM_DATA, ACRESCIMO_SEM_ATRASO,
                PAGO_DUAS_VEZES (o mesmo número já foi resolvido em outro retorno), CREDITO_FUTURO.
                MULTA e JUROS: o banco manda um valor só; multa até o percentual do convênio (vazio =
                parâmetro FIN_BAIXA_MULTA_PERC) e o resto é juros. Pela API já vêm separados: valem os do banco.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
    v1.1 (24/12/2026) - B7e: NOME; multa e juros já separados pela API.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_De_Fora_Item] (@IdRetornoItem BIGINT, @Hoje DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT i.ID_RETORNO_ITEM, i.ID_RETORNO, r.NUMERO, r.NOME, r.ID_CONVENIO, c.ID_CONTA, c.ID_EMPRESA, i.NOSSO_NUMERO,
           CAST(CASE WHEN LEN(i.NOSSO_NUMERO) = 9 THEN LEFT(i.NOSSO_NUMERO, 2) + '/' + SUBSTRING(i.NOSSO_NUMERO, 3, 6) + '-' + RIGHT(i.NOSSO_NUMERO, 1) ELSE i.NOSSO_NUMERO END AS VARCHAR(20)) AS NOSSO_NUMERO_TEXTO,
           i.PAGADOR_NOME, i.PAGADOR_CPF_CNPJ, i.DT_VENCIMENTO, i.VALOR, i.ACRESCIMO, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO,
           m.MULTA, CAST(i.ACRESCIMO - m.MULTA AS DECIMAL(18,2)) AS JUROS,
           CAST(q.CODIGO AS VARCHAR(40)) AS CODIGO, CAST(q.TEXTO AS NVARCHAR(400)) AS TEXTO
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO
    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
    INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
    CROSS APPLY (SELECT CAST(ROUND(i.VALOR * ISNULL(v.MULTA_PERC, SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC')) / 100.0, 2) AS DECIMAL(18,2)) AS CHEIA) h
    CROSS APPLY (SELECT CASE WHEN i.ACRESCIMO > 0 AND i.MULTA + i.JUROS = i.ACRESCIMO THEN i.MULTA WHEN i.ACRESCIMO < h.CHEIA THEN i.ACRESCIMO ELSE h.CHEIA END AS MULTA) m
    CROSS APPLY
    (
        SELECT TOP (1) x.CODIGO, x.TEXTO
        FROM (VALUES
            (1, CASE WHEN i.ACAO <> 'DE_FORA' OR i.SITUACAO <> 'PENDENTE' OR i.VALOR_PAGO <= 0 OR NOT EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() t WHERE t.CODIGO = i.MOVIMENTO AND t.ACAO = 'PAGAR') THEN 1 ELSE 0 END,
                'NAO_PENDENTE', N'Este pagamento não está esperando a escolha da parcela.'),
            (2, CAST(r.HOMOLOGACAO AS INT), 'HOMOLOGACAO', N'É boleto de homologação: não gera baixa.'),
            (3, CASE WHEN i.DESCONTO <> 0 OR i.ABATIMENTO <> 0 OR i.IOF <> 0 OR i.OUTRAS_DESPESAS <> 0 OR i.OUTROS_CREDITOS <> 0
                          OR i.VALOR_PAGO <> i.VALOR + i.ACRESCIMO OR i.VALOR_LIQUIDO <> i.VALOR_PAGO THEN 1 ELSE 0 END,
                'VALOR_NAO_FECHA', N'O valor pago não fecha com o valor do boleto mais juros e multa.'),
            (4, CASE WHEN i.DT_CREDITO IS NULL OR i.DT_OCORRENCIA IS NULL THEN 1 ELSE 0 END, 'SEM_DATA', N'O banco não informou a data do pagamento ou do crédito.'),
            (5, CASE WHEN i.ACRESCIMO > 0 AND i.DT_OCORRENCIA <= i.DT_VENCIMENTO THEN 1 ELSE 0 END, 'ACRESCIMO_SEM_ATRASO', N'O banco cobrou juros ou multa de boleto pago em dia.'),
            (6, CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item o INNER JOIN COBR.Retorno s ON s.ID_RETORNO = o.ID_RETORNO
                                  WHERE s.ID_CONVENIO = r.ID_CONVENIO AND s.HOMOLOGACAO = 0 AND o.NOSSO_NUMERO = i.NOSSO_NUMERO AND o.ID_RETORNO_ITEM <> i.ID_RETORNO_ITEM
                                    AND o.ACAO = 'DE_FORA' AND o.ID_PARCELA IS NOT NULL) THEN 1 ELSE 0 END,
                'PAGO_DUAS_VEZES', N'O banco já tinha informado um pagamento deste boleto: o cliente pode ter pago duas vezes.'),
            (7, CASE WHEN i.DT_CREDITO > @Hoje THEN 1 ELSE 0 END, 'CREDITO_FUTURO', N'O crédito só cai em ' + CONVERT(NVARCHAR(10), i.DT_CREDITO, 103) + N': escolha a parcela a partir dessa data.'),
            (9, 1, '', N'')
        ) x (ORDEM, VALE, CODIGO, TEXTO)
        WHERE x.VALE = 1 ORDER BY x.ORDEM
    ) q
    WHERE i.ID_RETORNO_ITEM = @IdRetornoItem
);
GO
