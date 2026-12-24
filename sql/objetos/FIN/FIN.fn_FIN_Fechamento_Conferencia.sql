/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Fechamento_Conferencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : O que ainda falta no mês de uma empresa antes do fechamento
                contábil (P31). Uma linha por caso:
                  ITEM   EXTRATO_PENDENTE  linha do extrato do banco sem tratar;
                         SEM_EXTRATO       conta com movimento e sem extrato
                                           importado no mês;
                         SEM_CONCILIAR     movimento sem par no extrato (só em
                                           conta com extrato do mês);
                         CAIXA_ABERTO      caixa com movimento depois do último
                                           fechamento do mês;
                         SEM_NOTA          despesa paga que vai para a
                                           contabilidade sem número de documento
                                           e sem nota anexada (mesma regra da
                                           pendência "Falta a nota fiscal");
                         LIVRO_SEM_ENTREGA livro caixa do mês sem entrega
                                           registrada, ou mudado depois dela;
                         SEM_ARQUIVO       pagamento com número de documento e
                                           nenhum arquivo anexado (só informa: o
                                           papel pode ir impresso).
                  NIVEL  PENDENCIA ou INFO. LINK = tela onde se resolve.
                Só conta o que é da empresa e depois do saldo inicial da conta.
                Extrato: só conta de banco (caixa e permuta não têm extrato).
                O caixa do livro (FIN_LIVRO_CAIXA_CONTABIL) não tem dinheiro para
                contar, por isso não entra em CAIXA_ABERTO.
                @Mes: qualquer dia do mês.
  Changelog:
    v1.0 (24/12/2026) - Criação (P31a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Fechamento_Conferencia] (@IdEmpresa INT, @Mes DATE)
RETURNS TABLE
AS
RETURN
    WITH Ref AS
    (
        SELECT DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1) AS DE, EOMONTH(@Mes) AS ATE,
               CONVERT(CHAR(10), DATEFROMPARTS(YEAR(@Mes), MONTH(@Mes), 1), 23) AS DE_T, CONVERT(CHAR(10), EOMONTH(@Mes), 23) AS ATE_T,
               (SELECT N',' + REPLACE(UPPER(p.VALOR), N' ', N'') + N',' FROM SIS.Parametro p WITH (NOLOCK) WHERE p.CHAVE = 'FIN_CAIXA_FECHAMENTO_TIPOS') AS TIPOS_CAIXA,
               ISNULL((SELECT LTRIM(RTRIM(p.VALOR)) FROM SIS.Parametro p WITH (NOLOCK) WHERE p.CHAVE = 'FIN_LIVRO_CAIXA_CONTABIL'), N'') AS CAIXA_LIVRO
    ),
    Conta AS
    (
        SELECT c.ID_CONTA, c.DESCRICAO, c.TIPO, c.CONCILIA, ISNULL(c.DT_SALDO_INICIAL, '19000101') AS DT_INI,
               CASE WHEN EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (NOLOCK) CROSS JOIN Ref WHERE e.ID_CONTA = c.ID_CONTA AND e.DT_LANCAMENTO BETWEEN Ref.DE AND Ref.ATE) THEN 1 ELSE 0 END AS TEM_EXTRATO
        FROM BANCO.Conta c WITH (NOLOCK)
        WHERE c.ID_EMPRESA = @IdEmpresa AND c.DT_EXCLUSAO IS NULL
    ),
    Pago AS   -- despesas pagas no mês que vão para a contabilidade, uma vez por lançamento
    (
        SELECT l.ID_LANCAMENTO, l.DOCUMENTO, l.ID_PESSOA, l.ID_PLANO_CONTA, MIN(b.DT_PAGAMENTO) AS DT_PAGAMENTO, SUM(b.VALOR_LIQUIDO) AS VALOR
        FROM FIN.Baixa b WITH (NOLOCK)
        CROSS JOIN Ref
        INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        WHERE b.DT_PAGAMENTO BETWEEN Ref.DE AND Ref.ATE
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
          AND l.ID_EMPRESA = @IdEmpresa AND l.TIPO = 'P' AND l.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL') AND ISNULL(cc.CONTABIL, 1) = 1
        GROUP BY l.ID_LANCAMENTO, l.DOCUMENTO, l.ID_PESSOA, l.ID_PLANO_CONTA
    )
    SELECT CAST('EXTRATO_PENDENTE' AS VARCHAR(20)) AS ITEM, CAST('PENDENCIA' AS VARCHAR(10)) AS NIVEL, e.ID_EXTRATO_LINHA AS ID_REGISTRO, e.DT_LANCAMENTO AS DATA,
           CAST(c.DESCRICAO + N': ' + e.HISTORICO AS NVARCHAR(400)) AS DESCRICAO, CAST(e.VALOR AS DECIMAL(18,2)) AS VALOR,
           CAST('banco/conciliacao.html?conta=' + CONVERT(VARCHAR(12), c.ID_CONTA) + '&de=' + Ref.DE_T + '&ate=' + Ref.ATE_T AS VARCHAR(200)) AS LINK
    FROM BANCO.Extrato_Linha e WITH (NOLOCK)
    CROSS JOIN Ref
    INNER JOIN Conta c ON c.ID_CONTA = e.ID_CONTA
    WHERE e.SITUACAO = 'PENDENTE' AND e.DT_LANCAMENTO BETWEEN Ref.DE AND Ref.ATE AND e.DT_LANCAMENTO >= c.DT_INI

    UNION ALL
    SELECT 'SEM_EXTRATO', 'PENDENCIA', c.ID_CONTA, x.ULTIMO, CAST(c.DESCRICAO + N': ' + CONVERT(NVARCHAR(10), x.QTD) + N' movimento(s) no mês e nenhum extrato do banco importado.' AS NVARCHAR(400)),
           NULL, CAST('banco/conciliacao.html?conta=' + CONVERT(VARCHAR(12), c.ID_CONTA) + '&de=' + Ref.DE_T + '&ate=' + Ref.ATE_T AS VARCHAR(200))
    FROM Conta c
    CROSS JOIN Ref
    CROSS APPLY (SELECT COUNT(*) AS QTD, MAX(m.DT_MOVIMENTO) AS ULTIMO FROM BANCO.Movimento m WITH (NOLOCK)
                 WHERE m.ID_CONTA = c.ID_CONTA AND m.SITUACAO = 'ATIVO' AND m.DT_MOVIMENTO BETWEEN Ref.DE AND Ref.ATE AND m.DT_MOVIMENTO >= c.DT_INI) x
    WHERE c.CONCILIA = 1 AND c.TIPO NOT IN ('CAIXA', 'PERMUTA') AND c.TEM_EXTRATO = 0 AND x.QTD > 0

    UNION ALL
    SELECT 'SEM_CONCILIAR', 'PENDENCIA', m.ID_MOVIMENTO, m.DT_MOVIMENTO, CAST(c.DESCRICAO + N': ' + m.HISTORICO AS NVARCHAR(400)), m.VALOR,
           CAST('banco/conciliacao.html?conta=' + CONVERT(VARCHAR(12), c.ID_CONTA) + '&de=' + Ref.DE_T + '&ate=' + Ref.ATE_T AS VARCHAR(200))
    FROM BANCO.Movimento m WITH (NOLOCK)
    CROSS JOIN Ref
    INNER JOIN Conta c ON c.ID_CONTA = m.ID_CONTA
    WHERE c.CONCILIA = 1 AND c.TIPO NOT IN ('CAIXA', 'PERMUTA') AND c.TEM_EXTRATO = 1 AND m.SITUACAO = 'ATIVO' AND m.CONCILIADO = 0
      AND m.DT_MOVIMENTO BETWEEN Ref.DE AND Ref.ATE AND m.DT_MOVIMENTO >= c.DT_INI

    UNION ALL
    SELECT 'CAIXA_ABERTO', 'PENDENCIA', c.ID_CONTA, x.ULTIMO,
           CAST(c.DESCRICAO + N': movimento em ' + CONVERT(NVARCHAR(10), x.ULTIMO, 103) + CASE WHEN f.FECHADO IS NULL THEN N' e nenhum fechamento de caixa.' ELSE N', e o último fechamento é de ' + CONVERT(NVARCHAR(10), f.FECHADO, 103) + N'.' END AS NVARCHAR(400)),
           NULL, CAST('banco/caixa.html?conta=' + CONVERT(VARCHAR(12), c.ID_CONTA) AS VARCHAR(200))
    FROM Conta c
    CROSS JOIN Ref
    CROSS APPLY (SELECT MAX(m.DT_MOVIMENTO) AS ULTIMO FROM BANCO.Movimento m WITH (NOLOCK)
                 WHERE m.ID_CONTA = c.ID_CONTA AND m.SITUACAO = 'ATIVO' AND m.DT_MOVIMENTO BETWEEN Ref.DE AND Ref.ATE AND m.DT_MOVIMENTO >= c.DT_INI) x
    OUTER APPLY (SELECT MAX(k.DT_FECHAMENTO) AS FECHADO FROM BANCO.Caixa_Fechamento k WITH (NOLOCK) WHERE k.ID_CONTA = c.ID_CONTA AND k.SITUACAO = 'FECHADO') f
    WHERE CHARINDEX(N',' + c.TIPO + N',', Ref.TIPOS_CAIXA) > 0 AND c.DESCRICAO <> Ref.CAIXA_LIVRO AND x.ULTIMO IS NOT NULL AND ISNULL(f.FECHADO, '19000101') < x.ULTIMO

    UNION ALL
    SELECT CASE WHEN LTRIM(RTRIM(g.DOCUMENTO)) = N'' THEN 'SEM_NOTA' ELSE 'SEM_ARQUIVO' END,
           CASE WHEN LTRIM(RTRIM(g.DOCUMENTO)) = N'' THEN 'PENDENCIA' ELSE 'INFO' END, g.ID_LANCAMENTO, g.DT_PAGAMENTO,
           CAST(ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'(sem parceiro)') + CASE WHEN g.DOCUMENTO <> N'' THEN N', documento ' + g.DOCUMENTO ELSE N'' END AS NVARCHAR(400)), g.VALOR,
           CAST('fin/lancamento.html?tipo=P&id=' + CONVERT(VARCHAR(20), g.ID_LANCAMENTO) + '#anexos' AS VARCHAR(200))
    FROM Pago g
    LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = g.ID_PESSOA
    WHERE NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta pc WITH (NOLOCK) WHERE pc.ID_PLANO_CONTA = g.ID_PLANO_CONTA AND pc.DISPENSA_NF = 1)
      AND NOT EXISTS (SELECT 1 FROM SIS.Anexo a WITH (NOLOCK) INNER JOIN SIS.Anexo_Tipo t WITH (NOLOCK) ON t.ID_ANEXO_TIPO = a.ID_ANEXO_TIPO
                      WHERE a.TABELA_REFERENCIA = N'FIN.Lancamento' AND a.ID_REFERENCIA = g.ID_LANCAMENTO AND a.SITUACAO = 'ATIVO'
                        AND (LTRIM(RTRIM(g.DOCUMENTO)) <> N'' OR t.CODIGO = 'NOTA_FISCAL'))

    UNION ALL
    SELECT 'LIVRO_SEM_ENTREGA', 'PENDENCIA', ISNULL(en.ID_LIVRO_ENTREGA, 0), Ref.ATE,
           CASE WHEN en.ID_LIVRO_ENTREGA IS NULL THEN N'O livro caixa do mês ainda não foi registrado como entregue à contabilidade.'
                ELSE N'O livro caixa mudou depois da entrega de ' + CONVERT(NVARCHAR(10), en.DT_HORA_ENTREGA, 103) + N': entregue de novo.' END,
           NULL, CAST('fin/livro-caixa.html#entregas' AS VARCHAR(200))
    FROM Ref
    OUTER APPLY (SELECT TOP (1) v.ID_LIVRO_ENTREGA, v.DT_HORA_ENTREGA, v.ASSINATURA, v.ID_EMPRESA, v.DT_DE, v.DT_ATE, v.MODO, v.CAIXA_CONTABIL, v.SO_CENTRO_CONTABIL, v.INCLUI_SO_CONTABIL
                 FROM FIN.Livro_Entrega v WITH (NOLOCK)
                 WHERE v.SITUACAO = 'ENTREGUE' AND (v.ID_EMPRESA = @IdEmpresa OR v.ID_EMPRESA IS NULL) AND v.DT_DE <= Ref.DE AND v.DT_ATE >= Ref.ATE
                 ORDER BY v.DT_HORA_ENTREGA DESC, v.ID_LIVRO_ENTREGA DESC) en
    OUTER APPLY (SELECT s.ASSINATURA FROM FIN.fn_FIN_Livro_Assinatura(en.ID_EMPRESA, en.DT_DE, en.DT_ATE, en.MODO, en.CAIXA_CONTABIL, en.SO_CENTRO_CONTABIL, en.INCLUI_SO_CONTABIL) s
                 WHERE en.ID_LIVRO_ENTREGA IS NOT NULL) s
    WHERE en.ID_LIVRO_ENTREGA IS NULL OR s.ASSINATURA <> en.ASSINATURA;
GO
