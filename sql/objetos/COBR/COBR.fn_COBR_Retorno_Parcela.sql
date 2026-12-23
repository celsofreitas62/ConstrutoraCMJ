/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Parcela]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : A parcela aceita a baixa deste pagamento do banco? Regra única (B4c), usada quando o
                arquivo chega (fn_COBR_Retorno_Titulos) e de novo na hora de baixar
                (COBR_Retorno_Baixar), porque o crédito pode cair dias depois.
                Devolve sempre 1 linha. CODIGO vazio = pode baixar. Senão:
                  PARCELA_INVALIDA  não existe mais ou está cancelada
                  JA_BAIXADA        já recebida, e é o mesmo dinheiro (forma Boleto, ou mesma conta e
                                    valor com data até @Dias do crédito): nada a fazer
                  PAGO_DUAS_VEZES   já recebida de outra forma, ou por outro pagamento do retorno (a baixa
                                    que já pertence a um item do retorno nunca é este dinheiro)
                  SALDO_DIFERENTE   o saldo não é mais o valor do boleto
                ID_BAIXA = a baixa que já existe, só em JA_BAIXADA.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4c), com as regras que estavam na fn_COBR_Retorno_Titulos.
    v1.1 (23/12/2026) - B4d1: baixa que veio de outro pagamento do retorno = PAGO_DUAS_VEZES; ID_BAIXA.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Parcela]
(
    @IdParcela    BIGINT,
    @IdConta      INT,
    @ValorBoleto  DECIMAL(18,2),
    @ValorPago    DECIMAL(18,2),
    @DtCredito    DATE,
    @Dias         INT
)
RETURNS TABLE
AS
RETURN
(
    SELECT TOP (1) CAST(q.ACAO AS VARCHAR(15)) AS ACAO, CAST(q.CODIGO AS VARCHAR(40)) AS CODIGO, CAST(q.TEXTO AS NVARCHAR(400)) AS TEXTO, CAST(q.AVISO AS NVARCHAR(400)) AS AVISO,
           CASE WHEN q.CODIGO = 'JA_BAIXADA' THEN f.ID_BAIXA END AS ID_BAIXA
    FROM (SELECT 1 AS UMA) u
    LEFT JOIN FIN.Parcela p    ON p.ID_PARCELA = @IdParcela
    LEFT JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
    OUTER APPLY
    (
        -- o recebimento que já existe na parcela: primeiro o que parece ser este mesmo dinheiro
        SELECT TOP (1) x.ID_BAIXA, x.DT_PAGAMENTO, x.VALOR_LIQUIDO, x.FORMA, i.IGUAL, d.DE_RETORNO
        FROM FIN.fn_FIN_Parcela_Baixa_Viva(@IdParcela) v
        INNER JOIN FIN.Baixa x ON x.ID_BAIXA = v.ID_BAIXA
        CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item r WHERE r.ID_BAIXA = x.ID_BAIXA) THEN 1 ELSE 0 END AS DE_RETORNO) d
        CROSS APPLY (SELECT CASE WHEN d.DE_RETORNO = 0 AND x.ID_CONTA = @IdConta AND x.VALOR_LIQUIDO = @ValorPago AND ABS(DATEDIFF(DAY, x.DT_PAGAMENTO, @DtCredito)) <= @Dias THEN 1 ELSE 0 END AS IGUAL) i
        ORDER BY i.IGUAL DESC, d.DE_RETORNO, CASE x.FORMA WHEN 'BOLETO' THEN 0 ELSE 1 END, x.ID_BAIXA DESC
    ) f
    CROSS APPLY
    (VALUES
        (1, CASE WHEN p.ID_PARCELA IS NULL OR p.SITUACAO = 'CANCELADA' OR l.SITUACAO <> 'ATIVO' OR l.ATIVO = 0 OR l.DT_EXCLUSAO IS NOT NULL THEN 1 ELSE 0 END, 'CONFERIR', 'PARCELA_INVALIDA',
            N' A parcela deste boleto não existe mais ou está cancelada.', N''),
        (2, CASE WHEN p.SALDO <= 0 AND f.DT_PAGAMENTO IS NOT NULL AND (f.IGUAL = 1 OR (f.FORMA = 'BOLETO' AND f.DE_RETORNO = 0)) THEN 1 ELSE 0 END, 'INFORMAR', 'JA_BAIXADA',
            N' A parcela já está baixada em ' + CONVERT(NVARCHAR(10), f.DT_PAGAMENTO, 103) + N': não baixa de novo.',
            CASE WHEN f.IGUAL = 0 THEN N'A baixa que existe tem conta, data ou valor diferente (R$ ' + FORMAT(f.VALOR_LIQUIDO, 'N2', 'pt-BR') + N'): confira.' ELSE N'' END),
        (3, CASE WHEN p.SALDO <= 0 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' A parcela já tinha sido recebida ' + CASE WHEN f.DE_RETORNO = 1 THEN N'por outro boleto' ELSE N'de outra forma' END + N': o cliente pode ter pago duas vezes.', N''),
        (4, CASE WHEN p.SALDO <> @ValorBoleto THEN 1 ELSE 0 END, 'CONFERIR', 'SALDO_DIFERENTE', N' O saldo da parcela (R$ ' + FORMAT(ISNULL(p.SALDO, 0), 'N2', 'pt-BR') + N') é diferente do valor do boleto.', N''),
        (5, 1, '', '', N'', N'')
    ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
    WHERE q.VALE = 1
    ORDER BY q.ORDEM
);
GO
