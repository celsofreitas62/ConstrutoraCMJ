/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Titulos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Regra única do que fazer com cada título do retorno (B4a), usada pela prévia e pela
                gravação. Não grava nada. Regras aprovadas pelo Celso em 23/12/2026.
                ACAO:
                  REGISTRAR      o banco aceitou o boleto
                  RECUSAR        o banco recusou o registro; a parcela fica livre
                  PAGAR          baixar a parcela, com MULTA e JUROS separados
                  BAIXAR         o banco baixou sem pagamento; a parcela continua em aberto
                  RECUSA_PEDIDO  o pedido de baixa não foi aceito e pode ir de novo
                  QRCODE         só o código PIX chegou
                  INFORMAR       nada a fazer
                  CONFERIR       não fecha: a pessoa resolve (CODIGO diz o quê)
                  DE_FORA        boleto que não saiu do SisCMJ
                Pago: data do crédito; valor pago = valor do boleto + acréscimo. Multa até o
                percentual do boleto; o resto é juros. Homologação nunca vira PAGAR.
                Parcela já recebida: JA_BAIXADA quando é o mesmo dinheiro (forma Boleto, ou mesma
                conta e valor com data próxima do crédito, parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA:
                o extrato pode ter chegado antes); senão PAGO_DUAS_VEZES.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (23/12/2026) - B4b: o ID do boleto é conferido em todas as ações que gravam; recusa junto com
                        registro ou baixa no mesmo arquivo vai para conferir; código PIX fora do
                        padrão avisa; registro de boleto com a baixa já pedida diz isso.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Titulos]
(
    @Conteudo     VARCHAR(MAX),
    @IdConvenio   INT,
    @Homologacao  BIT,
    @Hoje         DATE
)
RETURNS @T TABLE
(
        LINHA              INT            NOT NULL PRIMARY KEY,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL,
        ID_BOLETO          BIGINT         NULL,
        ACAO               VARCHAR(15)    NOT NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        MENSAGEM           NVARCHAR(400)  NOT NULL,
        AVISO              NVARCHAR(400)  NOT NULL,
        MULTA              DECIMAL(18,2)  NOT NULL,
        JUROS              DECIMAL(18,2)  NOT NULL
)
AS
BEGIN
    DECLARE @IdConta INT = (SELECT v.ID_CONTA FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio);
    DECLARE @Dias    INT = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);

    INSERT INTO @T (LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID,
                    ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS)
    SELECT t.LINHA, t.MOVIMENTO, t.MOTIVOS, t.NOSSO_NUMERO, t.SEU_NUMERO, t.USO_EMPRESA, t.DT_VENCIMENTO, t.VALOR, t.PAGADOR_CPF_CNPJ, t.PAGADOR_NOME, t.TARIFA, t.ACRESCIMO, t.DESCONTO, t.ABATIMENTO, t.IOF, t.VALOR_PAGO, t.VALOR_LIQUIDO, t.OUTRAS_DESPESAS, t.OUTROS_CREDITOS, t.DT_OCORRENCIA, t.DT_CREDITO, t.PIX_URL, t.PIX_TXID,
           b.ID_BOLETO,
           CASE WHEN m.CODIGO IS NULL THEN 'CONFERIR' WHEN b.ID_BOLETO IS NULL AND t.NOSSO_NUMERO NOT IN ('', REPLICATE('0', 20)) THEN 'DE_FORA' ELSE m.ACAO END,
           CASE WHEN m.CODIGO IS NULL THEN 'MOVIMENTO_NOVO' ELSE '' END,
           CASE WHEN m.CODIGO IS NULL THEN N'Movimento ' + t.MOVIMENTO + N' não está no manual do banco. Avise o suporte.'
                ELSE m.NOME + CASE WHEN x.TEXTO <> N'' THEN N': ' + x.TEXTO ELSE N'' END + N'.' END,
           N'', 0, 0
    FROM COBR.fn_COBR_Retorno_Ler(@Conteudo) t
    LEFT JOIN COBR.fn_COBR_Retorno_Movimentos() m ON m.CODIGO = t.MOVIMENTO
    OUTER APPLY COBR.fn_COBR_Retorno_Motivo(m.GRUPO, t.MOTIVOS) x
    LEFT JOIN COBR.Boleto b ON b.ID_CONVENIO = @IdConvenio AND b.NOSSO_NUMERO = t.NOSSO_NUMERO;

    -- o banco e o SisCMJ têm de falar do mesmo boleto
    UPDATE t SET t.ACAO = 'CONFERIR', t.CODIGO = 'DADOS_NAO_BATEM',
                 t.MENSAGEM = LEFT(t.MENSAGEM + N' O número do boleto, o vencimento ou o valor do arquivo é diferente do que está no SisCMJ.', 400)
    FROM @T t INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    WHERE (t.ACAO IN ('REGISTRAR', 'PAGAR') AND (t.VALOR <> b.VALOR OR ISNULL(t.DT_VENCIMENTO, '19000101') <> b.DT_VENCIMENTO))
       OR (t.ACAO IN ('REGISTRAR', 'PAGAR', 'RECUSAR', 'BAIXAR', 'RECUSA_PEDIDO', 'QRCODE')
           AND t.USO_EMPRESA <> '' AND ISNULL(TRY_CONVERT(BIGINT, t.USO_EMPRESA), -1) <> b.ID_BOLETO);

    ---------------------------------------------------------------------
    -- Registro, recusa, baixa pelo banco e pedido recusado
    ---------------------------------------------------------------------
    UPDATE t SET t.ACAO = r.ACAO, t.CODIGO = r.CODIGO, t.MENSAGEM = LEFT(t.MENSAGEM + r.TEXTO, 400), t.AVISO = r.AVISO
    FROM @T t
    INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto_Historico h WHERE h.ID_BOLETO = b.ID_BOLETO AND h.SITUACAO_DEPOIS = 'REGISTRADO')
                                  OR EXISTS (SELECT 1 FROM @T o WHERE o.ID_BOLETO = b.ID_BOLETO AND o.MOVIMENTO IN ('02', '09')) THEN 1 ELSE 0 END AS JA_FOI,
                        CASE WHEN t.PIX_URL = '' THEN '' ELSE COBR.fn_COBR_Pix_Copia_Cola(t.PIX_URL) END AS PIX,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.Remessa_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.MOVIMENTO = '02' AND i.ATIVO = 1) THEN 1 ELSE 0 END AS TEM_PEDIDO,
                        CASE WHEN '63' IN (SUBSTRING(t.MOTIVOS, 1, 2), SUBSTRING(t.MOTIVOS, 3, 2), SUBSTRING(t.MOTIVOS, 5, 2), SUBSTRING(t.MOTIVOS, 7, 2), SUBSTRING(t.MOTIVOS, 9, 2)) THEN 1 ELSE 0 END AS REPETIDO) h
    CROSS APPLY
    (
        SELECT TOP (1) q.ACAO, q.CODIGO, q.TEXTO, q.AVISO
        FROM (VALUES
            (1, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO IN ('EMITIDO', 'ENVIADO') THEN 1 ELSE 0 END, 'REGISTRAR', '', N'',
                CASE WHEN b.SITUACAO = 'EMITIDO' THEN N'No SisCMJ ele ainda não constava como enviado. ' ELSE N'' END
                + CASE WHEN b.HIBRIDO = 1 AND t.PIX_URL = '' THEN N'Veio sem o QR Code PIX.'
                       WHEN t.PIX_URL <> '' AND h.PIX = '' THEN N'O código PIX veio fora do padrão: o boleto sai sem o QR Code.' ELSE N'' END),
            (2, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO IN ('CANCELADO', 'RECUSADO') THEN 1 ELSE 0 END, 'CONFERIR', 'ATIVO_NO_BANCO',
                N' No SisCMJ ele está encerrado: peça a baixa pelo Sicredi Internet, para o cliente não pagar.', N''),
            (2.5, CASE WHEN t.ACAO = 'REGISTRAR' AND b.SITUACAO = 'BAIXA_PEDIDA' THEN 1 ELSE 0 END, 'INFORMAR', 'BAIXA_PEDIDA', N' A baixa já foi pedida: falta o banco confirmar.', N''),
            (3, CASE WHEN t.ACAO = 'REGISTRAR' THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO', N' O SisCMJ já sabia.', N''),
            (4, CASE WHEN t.ACAO = 'RECUSAR' AND b.SITUACAO = 'RECUSADO' THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO', N' O SisCMJ já sabia.', N''),
            (5, CASE WHEN t.ACAO = 'RECUSAR' AND (h.JA_FOI = 1 OR h.REPETIDO = 1 OR b.SITUACAO NOT IN ('EMITIDO', 'ENVIADO', 'BAIXA_PEDIDA')) THEN 1 ELSE 0 END, 'CONFERIR', 'RECUSA_DUVIDOSA',
                N' O boleto pode estar valendo no banco: confira no Sicredi Internet antes de emitir outro.', N''),
            (6, CASE WHEN t.ACAO = 'RECUSAR' THEN 1 ELSE 0 END, 'RECUSAR', '', N' A parcela fica livre para outro boleto.', N''),
            (7, CASE WHEN t.ACAO = 'BAIXAR' AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') THEN 1 ELSE 0 END, 'BAIXAR', '', N'',
                CASE WHEN b.SITUACAO <> 'BAIXA_PEDIDA' THEN N'A baixa não foi pedida pelo SisCMJ. A parcela continua em aberto.' ELSE N'' END),
            (8, CASE WHEN t.ACAO = 'BAIXAR' THEN 1 ELSE 0 END, 'INFORMAR', 'JA_FEITO', N' O SisCMJ já sabia.', N''),
            (9, CASE WHEN t.ACAO = 'RECUSA_PEDIDO' AND b.SITUACAO = 'BAIXA_PEDIDA' AND h.TEM_PEDIDO = 1 THEN 1 ELSE 0 END, 'RECUSA_PEDIDO', '', N' O pedido pode ir de novo na próxima remessa.', N''),
            (10, CASE WHEN t.ACAO = 'RECUSA_PEDIDO' THEN 1 ELSE 0 END, 'CONFERIR', 'PEDIDO_DESCONHECIDO', N' Não há pedido do SisCMJ para este boleto.', N''),
            (11, CASE WHEN t.ACAO = 'QRCODE' AND h.PIX = '' THEN 1 ELSE 0 END, 'INFORMAR', 'SEM_CODIGO_PIX', CASE WHEN t.PIX_URL = '' THEN N' O código não veio no arquivo.' ELSE N' O código veio fora do padrão.' END, N''),
            (12, CASE WHEN t.ACAO = 'QRCODE' THEN 1 ELSE 0 END, 'QRCODE', '', N'', N'')
        ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
        WHERE q.VALE = 1 ORDER BY q.ORDEM
    ) r;

    ---------------------------------------------------------------------
    -- Pagamento
    ---------------------------------------------------------------------
    UPDATE t SET t.MULTA = m.MULTA, t.JUROS = t.ACRESCIMO - m.MULTA
    FROM @T t
    INNER JOIN COBR.Boleto b ON b.ID_BOLETO = t.ID_BOLETO
    CROSS APPLY (SELECT CAST(ROUND(b.VALOR * b.MULTA_PERC / 100.0, 2) AS DECIMAL(18,2)) AS CHEIA) c
    CROSS APPLY (SELECT CASE WHEN t.ACRESCIMO < c.CHEIA THEN t.ACRESCIMO ELSE c.CHEIA END AS MULTA) m
    WHERE t.ACAO = 'PAGAR';

    WITH P AS
    (
        SELECT t.*, ROW_NUMBER() OVER (PARTITION BY t.ID_BOLETO ORDER BY t.LINHA) AS VEZ
        FROM @T t WHERE t.ACAO = 'PAGAR' AND t.ID_BOLETO IS NOT NULL
    )
    UPDATE t SET t.ACAO = r.ACAO, t.CODIGO = r.CODIGO, t.MENSAGEM = LEFT(t.MENSAGEM + r.TEXTO, 400), t.AVISO = LEFT(r.AVISO, 400)
    FROM P t
    INNER JOIN COBR.Boleto b     ON b.ID_BOLETO = t.ID_BOLETO
    LEFT JOIN FIN.Parcela p      ON p.ID_PARCELA = b.ID_PARCELA
    LEFT JOIN FIN.Lancamento l   ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
    OUTER APPLY
    (
        -- o recebimento que já existe na parcela: primeiro o que parece ser este mesmo dinheiro
        SELECT TOP (1) x.DT_PAGAMENTO, x.VALOR_LIQUIDO, x.FORMA, i.IGUAL
        FROM FIN.fn_FIN_Parcela_Baixa_Viva(b.ID_PARCELA) v
        INNER JOIN FIN.Baixa x ON x.ID_BAIXA = v.ID_BAIXA
        CROSS APPLY (SELECT CASE WHEN x.ID_CONTA = @IdConta AND x.VALOR_LIQUIDO = t.VALOR_PAGO AND ABS(DATEDIFF(DAY, x.DT_PAGAMENTO, t.DT_CREDITO)) <= @Dias THEN 1 ELSE 0 END AS IGUAL) i
        ORDER BY i.IGUAL DESC, CASE x.FORMA WHEN 'BOLETO' THEN 0 ELSE 1 END, x.ID_BAIXA DESC
    ) f
    CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM COBR.Retorno_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.ACAO = 'PAGAR') THEN 1 ELSE 0 END AS JA_VEIO,
                        CASE WHEN EXISTS (SELECT 1 FROM COBR.Boleto o WHERE o.ID_PARCELA = b.ID_PARCELA AND o.ID_BOLETO <> b.ID_BOLETO
                                                                       AND o.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')) THEN 1 ELSE 0 END AS OUTRO_ATIVO) h
    CROSS APPLY
    (
        SELECT TOP (1) q.ACAO, q.CODIGO, q.TEXTO, q.AVISO
        FROM (VALUES
            (1, CASE WHEN @Homologacao = 1 OR b.HOMOLOGACAO = 1 THEN 1 ELSE 0 END, 'INFORMAR', 'HOMOLOGACAO', N' É boleto de homologação: não gera baixa.', N''),
            (2, CASE WHEN t.DESCONTO <> 0 OR t.ABATIMENTO <> 0 OR t.IOF <> 0 OR t.OUTRAS_DESPESAS <> 0 OR t.OUTROS_CREDITOS <> 0
                          OR t.VALOR_PAGO <> t.VALOR + t.ACRESCIMO OR t.VALOR_LIQUIDO <> t.VALOR_PAGO THEN 1 ELSE 0 END, 'CONFERIR', 'VALOR_NAO_FECHA',
                N' O valor pago não fecha com o valor do boleto mais juros e multa.', N''),
            (3, CASE WHEN t.DT_CREDITO IS NULL OR t.DT_OCORRENCIA IS NULL THEN 1 ELSE 0 END, 'CONFERIR', 'SEM_DATA', N' O banco não informou a data do pagamento ou do crédito.', N''),
            (4, CASE WHEN t.ACRESCIMO > 0 AND t.DT_OCORRENCIA <= b.DT_VENCIMENTO THEN 1 ELSE 0 END, 'CONFERIR', 'ACRESCIMO_SEM_ATRASO', N' O banco cobrou juros ou multa de boleto pago em dia.', N''),
            (5, CASE WHEN t.VEZ > 1 OR h.JA_VEIO = 1 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' O banco já tinha informado um pagamento deste boleto: o cliente pode ter pago duas vezes.', N''),
            (6, CASE WHEN p.ID_PARCELA IS NULL OR p.SITUACAO = 'CANCELADA' OR l.SITUACAO <> 'ATIVO' OR l.ATIVO = 0 OR l.DT_EXCLUSAO IS NOT NULL THEN 1 ELSE 0 END, 'CONFERIR', 'PARCELA_INVALIDA',
                N' A parcela deste boleto não existe mais ou está cancelada.', N''),
            (7, CASE WHEN p.SALDO <= 0 AND f.DT_PAGAMENTO IS NOT NULL AND (f.IGUAL = 1 OR f.FORMA = 'BOLETO') THEN 1 ELSE 0 END, 'INFORMAR', 'JA_BAIXADA',
                N' A parcela já está baixada em ' + CONVERT(NVARCHAR(10), f.DT_PAGAMENTO, 103) + N': não baixa de novo.',
                CASE WHEN f.IGUAL = 0 THEN N'A baixa que existe tem conta, data ou valor diferente (R$ ' + FORMAT(f.VALOR_LIQUIDO, 'N2', 'pt-BR') + N'): confira.' ELSE N'' END),
            (8, CASE WHEN p.SALDO <= 0 THEN 1 ELSE 0 END, 'CONFERIR', 'PAGO_DUAS_VEZES', N' A parcela já tinha sido recebida de outra forma: o cliente pode ter pago duas vezes.', N''),
            (9, CASE WHEN p.SALDO <> b.VALOR THEN 1 ELSE 0 END, 'CONFERIR', 'SALDO_DIFERENTE', N' O saldo da parcela (R$ ' + FORMAT(ISNULL(p.SALDO, 0), 'N2', 'pt-BR') + N') é diferente do valor do boleto.', N''),
            (10, 1, 'PAGAR', '', N'',
                CASE WHEN t.DT_CREDITO > @Hoje THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), t.DT_CREDITO, 103) + N'. ' ELSE N'' END
                + CASE WHEN t.ACRESCIMO = 0 AND DATEDIFF(DAY, b.DT_VENCIMENTO, t.DT_OCORRENCIA) > 5 AND b.MULTA_PERC + b.JUROS_MES_PERC > 0 THEN N'Pago com atraso e o banco não cobrou juros nem multa. ' ELSE N'' END
                + CASE WHEN b.SITUACAO IN ('RECUSADO', 'BAIXADO', 'CANCELADO') THEN N'No SisCMJ este boleto já estava encerrado. ' ELSE N'' END
                + CASE WHEN h.OUTRO_ATIVO = 1 THEN N'A parcela tem outro boleto valendo: ele precisa ser baixado no banco.' ELSE N'' END)
        ) q (ORDEM, VALE, ACAO, CODIGO, TEXTO, AVISO)
        WHERE q.VALE = 1 ORDER BY q.ORDEM
    ) r;

    -- só separa juros e multa do que vai ser baixado
    UPDATE t SET t.MULTA = 0, t.JUROS = 0 FROM @T t WHERE t.ACAO <> 'PAGAR' AND (t.MULTA <> 0 OR t.JUROS <> 0);
    UPDATE t SET t.MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. ' + t.MENSAGEM, 400) FROM @T t WHERE t.ACAO = 'DE_FORA';

    RETURN;
END;
GO
