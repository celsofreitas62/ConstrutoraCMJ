/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Conferencia_Achados]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : O que a conferência diária (P25) acha agora, uma linha
                por regra ligada e registro. Só leitura.
                Entra o que tem data a partir de FIN_CONF_A_PARTIR_DE ou ainda
                está em aberto; mês contábil fechado fica fora.
                De propósito NÃO é erro: baixa "só contábil" sem movimento (não
                passa no banco); cheque ainda não compensado (pré-datado); mesmo
                valor em obras, contas do plano ou históricos diferentes (rateio,
                salas iguais); aviso que a pessoa já confirmou ao gravar; valor
                igual com cada movimento conciliado numa linha do extrato.
                Usar com OPTION (RECOMPILE).
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
    v1.1 (24/12/2026) - P09c: CREDITO_CLIENTE (usado maior que o crédito, ou
                        crédito e uso que não batem com as baixas deles).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Conferencia_Achados] (@Hoje DATE)
RETURNS TABLE
AS
RETURN
    WITH Cfg AS
    (
        SELECT ISNULL((SELECT TRY_CONVERT(DATE, p.VALOR) FROM SIS.Parametro p WITH (NOLOCK) WHERE p.CHAVE = 'FIN_CONF_A_PARTIR_DE'), '19000101') AS CORTE,
               ISNULL((SELECT TRY_CONVERT(INT, p.VALOR) FROM SIS.Parametro p WITH (NOLOCK) WHERE p.CHAVE = 'FIN_CONF_VENC_ANOS'), 0) AS ANOS
    ),
    Lanc AS
    (
        SELECT l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.ID_CENTRO_CUSTO, l.ID_PLANO_CONTA, l.DOCUMENTO, l.HISTORICO, l.DT_EMISSAO, l.VALOR_TOTAL, l.INTEGRACAO, l.DT_CRIACAO
        FROM FIN.Lancamento l WITH (NOLOCK)
        WHERE l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL
    ),
    Aberta AS
    (
        SELECT p.ID_PARCELA, p.NUMERO, p.DT_VENCIMENTO, p.VALOR, p.SALDO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.ID_CENTRO_CUSTO, l.ID_PLANO_CONTA, l.DOCUMENTO, l.HISTORICO, l.DT_EMISSAO
        FROM FIN.Parcela p WITH (NOLOCK)
        INNER JOIN Lanc l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE p.SITUACAO IN ('ABERTA', 'PARCIAL')
    ),
    Pago AS   -- baixas vivas (sem estorno) da data de corte em diante
    (
        SELECT b.ID_BAIXA, b.DT_PAGAMENTO, b.ID_CONTA, b.VALOR_PRINCIPAL, b.VALOR_LIQUIDO, b.ID_MOVIMENTO, b.COMPENSADO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.ID_CENTRO_CUSTO, l.ID_PLANO_CONTA,
               l.DOCUMENTO, l.HISTORICO, l.INTEGRACAO, ISNULL(m.CONCILIADO, 0) AS CONCILIADO
        FROM FIN.Baixa b WITH (NOLOCK)
        CROSS JOIN Cfg
        INNER JOIN FIN.Parcela p WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN Lanc l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        WHERE b.DT_PAGAMENTO >= Cfg.CORTE AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
    ),
    PagoRep AS
    (
        SELECT g.*, ROW_NUMBER() OVER (PARTITION BY g.TIPO, g.ID_PESSOA, g.DOCUMENTO, g.HISTORICO, g.ID_CENTRO_CUSTO, g.ID_PLANO_CONTA, g.ID_CONTA, g.DT_PAGAMENTO, g.VALOR_PRINCIPAL ORDER BY g.ID_BAIXA) AS SEQ,
               MIN(g.ID_LANCAMENTO) OVER (PARTITION BY g.TIPO, g.ID_PESSOA, g.DOCUMENTO, g.HISTORICO, g.ID_CENTRO_CUSTO, g.ID_PLANO_CONTA, g.ID_CONTA, g.DT_PAGAMENTO, g.VALOR_PRINCIPAL) AS PRIMEIRO,
               MIN(CAST(g.CONCILIADO AS INT)) OVER (PARTITION BY g.TIPO, g.ID_PESSOA, g.DOCUMENTO, g.HISTORICO, g.ID_CENTRO_CUSTO, g.ID_PLANO_CONTA, g.ID_CONTA, g.DT_PAGAMENTO, g.VALOR_PRINCIPAL) AS TODOS_CONCILIADOS
        FROM Pago g WHERE g.ID_PESSOA IS NOT NULL
    ),
    AbertaRep AS
    (
        SELECT a.*, ROW_NUMBER() OVER (PARTITION BY a.TIPO, a.ID_PESSOA, a.DOCUMENTO, a.HISTORICO, a.ID_CENTRO_CUSTO, a.ID_PLANO_CONTA, a.VALOR, a.DT_VENCIMENTO ORDER BY a.ID_PARCELA) AS SEQ,
               MIN(a.ID_LANCAMENTO) OVER (PARTITION BY a.TIPO, a.ID_PESSOA, a.DOCUMENTO, a.HISTORICO, a.ID_CENTRO_CUSTO, a.ID_PLANO_CONTA, a.VALOR, a.DT_VENCIMENTO) AS PRIMEIRO
        FROM Aberta a WHERE a.ID_PESSOA IS NOT NULL
    ),
    Transf AS
    (
        SELECT t.ID_TRANSFERENCIA, t.DT_TRANSFERENCIA, t.VALOR, t.HISTORICO, co.DESCRICAO AS ORIGEM, cd.DESCRICAO AS DESTINO, co.ID_EMPRESA
        FROM FIN.Transferencia t WITH (NOLOCK)
        CROSS JOIN Cfg
        INNER JOIN BANCO.Conta co WITH (NOLOCK) ON co.ID_CONTA = t.ID_CONTA_ORIGEM
        INNER JOIN BANCO.Conta cd WITH (NOLOCK) ON cd.ID_CONTA = t.ID_CONTA_DESTINO
        WHERE t.SITUACAO = 'ATIVA' AND t.DT_TRANSFERENCIA >= Cfg.CORTE
    ),
    Soma AS   -- o que entrou ou saiu por baixa, na conta e no dia: por parceiro e por movimento
    (
        SELECT g.ID_CONTA, g.DT_PAGAMENTO, SUM(CASE g.TIPO WHEN 'R' THEN g.VALOR_LIQUIDO ELSE -g.VALOR_LIQUIDO END) AS VALOR, MIN(CAST(g.CONCILIADO AS INT)) AS CONCILIADO
        FROM Pago g WHERE g.ID_MOVIMENTO IS NOT NULL AND g.ID_PESSOA IS NOT NULL
        GROUP BY g.ID_CONTA, g.DT_PAGAMENTO, g.TIPO, g.ID_PESSOA
        UNION
        SELECT g.ID_CONTA, g.DT_PAGAMENTO, SUM(CASE g.TIPO WHEN 'R' THEN g.VALOR_LIQUIDO ELSE -g.VALOR_LIQUIDO END), MIN(CAST(g.CONCILIADO AS INT))
        FROM Pago g WHERE g.ID_MOVIMENTO IS NOT NULL
        GROUP BY g.ID_CONTA, g.DT_PAGAMENTO, g.ID_MOVIMENTO
    ),
    Achado AS
    (
        SELECT CAST('DATA_FUTURA' AS VARCHAR(20)) AS REGRA, g.ID_BAIXA AS ID_REGISTRO, g.ID_LANCAMENTO, g.TIPO, g.ID_EMPRESA, g.ID_PESSOA, g.DT_PAGAMENTO AS DATA, g.VALOR_LIQUIDO AS VALOR,
               CAST(g.HISTORICO AS NVARCHAR(400)) AS DETALHE, CAST(1 AS BIT) AS PELO_MES
        FROM Pago g WHERE g.DT_PAGAMENTO > @Hoje AND g.COMPENSADO = 1

        UNION ALL
        SELECT 'PAGTO_REPETIDO', g.ID_BAIXA, g.ID_LANCAMENTO, g.TIPO, g.ID_EMPRESA, g.ID_PESSOA, g.DT_PAGAMENTO, g.VALOR_LIQUIDO,
               CASE WHEN g.PRIMEIRO = g.ID_LANCAMENTO THEN N'duas vezes no mesmo lançamento' ELSE N'igual ao do lançamento nº ' + CONVERT(NVARCHAR(20), g.PRIMEIRO) END, 1
        FROM PagoRep g
        WHERE g.SEQ > 1 AND g.TODOS_CONCILIADOS = 0
          AND NOT EXISTS (SELECT 1 FROM SIS.Aviso_Confirmado a WITH (NOLOCK) WHERE a.TABELA = N'FIN.Baixa' AND a.ID_REGISTRO = g.ID_BAIXA AND a.CODIGO_REGRA = 'BAIXA_REPETIDA')

        UNION ALL
        SELECT 'SEM_MOVIMENTO', g.ID_BAIXA, g.ID_LANCAMENTO, g.TIPO, g.ID_EMPRESA, g.ID_PESSOA, g.DT_PAGAMENTO, g.VALOR_LIQUIDO, g.HISTORICO, 1
        FROM Pago g WHERE g.ID_MOVIMENTO IS NULL AND g.VALOR_LIQUIDO <> 0 AND g.COMPENSADO = 1 AND g.INTEGRACAO <> 'SO_CONTABIL'

        UNION ALL
        SELECT 'TRANSF_DOBRO', t.ID_TRANSFERENCIA, NULL, NULL, t.ID_EMPRESA, NULL, t.DT_TRANSFERENCIA, t.VALOR, t.ORIGEM + N' para ' + t.DESTINO + N': ' + t.HISTORICO, 1
        FROM Transf t
        WHERE EXISTS (SELECT 1 FROM BANCO.Movimento m WITH (NOLOCK)
                      INNER JOIN Soma s ON s.ID_CONTA = m.ID_CONTA AND s.DT_PAGAMENTO = m.DT_MOVIMENTO AND s.VALOR = m.VALOR
                      WHERE m.ID_TRANSFERENCIA = t.ID_TRANSFERENCIA AND m.SITUACAO = 'ATIVO' AND NOT (m.CONCILIADO = 1 AND s.CONCILIADO = 1))

        UNION ALL
        SELECT 'TRANSF_INCOMPLETA', t.ID_TRANSFERENCIA, NULL, NULL, t.ID_EMPRESA, NULL, t.DT_TRANSFERENCIA, t.VALOR, t.ORIGEM + N' para ' + t.DESTINO + N': ' + t.HISTORICO, 1
        FROM Transf t
        WHERE (SELECT COUNT(*) FROM BANCO.Movimento m WITH (NOLOCK) WHERE m.ID_TRANSFERENCIA = t.ID_TRANSFERENCIA AND m.SITUACAO = 'ATIVO') <> 2

        UNION ALL
        SELECT 'CONTA_REPETIDA', a.ID_PARCELA, a.ID_LANCAMENTO, a.TIPO, a.ID_EMPRESA, a.ID_PESSOA, a.DT_VENCIMENTO, a.SALDO,
               CASE WHEN a.PRIMEIRO = a.ID_LANCAMENTO THEN N'duas parcelas iguais no mesmo lançamento' ELSE N'igual à do lançamento nº ' + CONVERT(NVARCHAR(20), a.PRIMEIRO) END, 0
        FROM AbertaRep a
        WHERE a.SEQ > 1
          AND NOT EXISTS (SELECT 1 FROM SIS.Aviso_Confirmado c WITH (NOLOCK) WHERE c.TABELA = N'FIN.Lancamento' AND c.ID_REGISTRO = a.ID_LANCAMENTO AND c.CODIGO_REGRA IN ('DUPLIC_VALOR', 'DUPLIC_DOCUMENTO'))

        UNION ALL
        SELECT 'VENC_EMISSAO', a.ID_PARCELA, a.ID_LANCAMENTO, a.TIPO, a.ID_EMPRESA, a.ID_PESSOA, a.DT_VENCIMENTO, a.SALDO, N'emissão em ' + CONVERT(NVARCHAR(10), a.DT_EMISSAO, 103) + N'. ' + a.HISTORICO, 0
        FROM Aberta a
        WHERE a.DT_VENCIMENTO < a.DT_EMISSAO
          AND NOT EXISTS (SELECT 1 FROM SIS.Aviso_Confirmado c WITH (NOLOCK) WHERE c.TABELA = N'FIN.Lancamento' AND c.ID_REGISTRO = a.ID_LANCAMENTO AND c.CODIGO_REGRA = 'VENC_ANTES_EMISSAO')

        UNION ALL
        SELECT 'VENC_LONGE', a.ID_PARCELA, a.ID_LANCAMENTO, a.TIPO, a.ID_EMPRESA, a.ID_PESSOA, a.DT_VENCIMENTO, a.SALDO, a.HISTORICO, 0
        FROM Aberta a CROSS JOIN Cfg
        WHERE Cfg.ANOS > 0 AND a.DT_VENCIMENTO > DATEADD(YEAR, CASE WHEN Cfg.ANOS > 100 THEN 100 ELSE Cfg.ANOS END, @Hoje)

        UNION ALL
        SELECT 'SOMA_PARCELAS', l.ID_LANCAMENTO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.DT_EMISSAO, l.VALOR_TOTAL, N'as parcelas somam ' + SIS.fn_SIS_Formatar_Moeda(ISNULL(s.SOMA, 0)), 0
        FROM Lanc l
        CROSS JOIN Cfg
        OUTER APPLY (SELECT SUM(p.VALOR) AS SOMA, MAX(CASE WHEN p.SITUACAO IN ('ABERTA', 'PARCIAL') THEN 1 ELSE 0 END) AS ABERTA
                     FROM FIN.Parcela p WITH (NOLOCK) WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA') s
        WHERE ISNULL(s.SOMA, 0) <> l.VALOR_TOTAL AND (s.ABERTA = 1 OR l.DT_CRIACAO >= Cfg.CORTE)

        UNION ALL
        SELECT 'SALDO_PARCELA', p.ID_PARCELA, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, p.DT_VENCIMENTO, p.SALDO, N'situação ' + p.SITUACAO + N', saldo ' + SIS.fn_SIS_Formatar_Moeda(p.SALDO), 0
        FROM FIN.Parcela p WITH (NOLOCK)
        INNER JOIN Lanc l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE p.SALDO < 0 OR (p.SITUACAO = 'PAGA' AND p.SALDO > 0) OR (p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO = 0 AND p.VALOR > 0)

        UNION ALL
        SELECT 'MOV_DIFERENTE', m.ID_MOVIMENTO, s.ID_LANCAMENTO, s.TIPO, c.ID_EMPRESA, s.ID_PESSOA, m.DT_MOVIMENTO, m.VALOR, c.DESCRICAO + N': as baixas somam ' + SIS.fn_SIS_Formatar_Moeda(ISNULL(s.SOMA, 0)), 1
        FROM BANCO.Movimento m WITH (NOLOCK)
        CROSS JOIN Cfg
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = m.ID_CONTA
        OUTER APPLY (SELECT SUM(CASE l.TIPO WHEN 'R' THEN b.VALOR_LIQUIDO ELSE -b.VALOR_LIQUIDO END) AS SOMA, MIN(l.ID_LANCAMENTO) AS ID_LANCAMENTO, MIN(l.TIPO) AS TIPO, MIN(l.ID_PESSOA) AS ID_PESSOA
                     FROM FIN.Baixa b WITH (NOLOCK)
                     INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
                     INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                     WHERE b.ID_MOVIMENTO = m.ID_MOVIMENTO) s
        WHERE m.TIPO = 'BAIXA' AND m.DT_MOVIMENTO >= Cfg.CORTE AND ISNULL(s.SOMA, 0) <> m.VALOR

        UNION ALL
        SELECT 'EMPRESA_CENTRO', l.ID_LANCAMENTO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, l.DT_EMISSAO, l.VALOR_TOTAL, N'a obra é ' + cc.DESCRICAO, 0
        FROM Lanc l
        CROSS JOIN Cfg
        INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO AND cc.ID_EMPRESA <> l.ID_EMPRESA
        WHERE l.DT_CRIACAO >= Cfg.CORTE OR EXISTS (SELECT 1 FROM FIN.Parcela p WITH (NOLOCK) WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL'))

        UNION ALL
        SELECT 'CREDITO_CLIENTE', c.ID_CREDITO, l.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, l.ID_PESSOA, c.DT_CREDITO, c.VALOR, N'crédito nº ' + CONVERT(NVARCHAR(10), c.ID_CREDITO) + N', usado ' + SIS.fn_SIS_Formatar_Moeda(u.USADO), 0
        FROM FIN.Credito c WITH (NOLOCK)
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = c.ID_LANCAMENTO
        INNER JOIN FIN.Baixa b WITH (NOLOCK)      ON b.ID_BAIXA = c.ID_BAIXA
        CROSS APPLY (SELECT CASE WHEN EXISTS (SELECT 1 FROM FIN.Baixa x WITH (NOLOCK) WHERE x.ID_BAIXA_ESTORNADA = c.ID_BAIXA) THEN 1 ELSE 0 END AS ESTORNADO) e
        CROSS APPLY (SELECT ISNULL(SUM(cu.VALOR), 0) AS USADO,
                            ISNULL(MAX(f.ERRADO), 0) AS ERRADO
                     FROM FIN.Credito_Uso cu WITH (NOLOCK)
                     INNER JOIN FIN.Baixa bu WITH (NOLOCK)      ON bu.ID_BAIXA = cu.ID_BAIXA
                     INNER JOIN FIN.Parcela pu WITH (NOLOCK)    ON pu.ID_PARCELA = cu.ID_PARCELA
                     INNER JOIN FIN.Lancamento lu WITH (NOLOCK) ON lu.ID_LANCAMENTO = pu.ID_LANCAMENTO
                     LEFT  JOIN FIN.Baixa xu WITH (NOLOCK)      ON xu.ID_BAIXA_ESTORNADA = cu.ID_BAIXA
                     CROSS APPLY (SELECT CASE WHEN bu.VALOR_PRINCIPAL <> cu.VALOR OR lu.ID_EMPRESA <> l.ID_EMPRESA OR ISNULL(lu.ID_PESSOA, 0) <> ISNULL(l.ID_PESSOA, 0) OR xu.ID_BAIXA IS NOT NULL THEN 1 ELSE 0 END AS ERRADO) f
                     WHERE cu.ID_CREDITO = c.ID_CREDITO AND cu.SITUACAO = 'ATIVO') u
        WHERE u.USADO > c.VALOR OR u.ERRADO = 1 OR b.VALOR_PRINCIPAL <> c.VALOR
           OR (c.SITUACAO = 'ATIVO' AND (e.ESTORNADO = 1 OR l.SITUACAO <> 'ATIVO')) OR (c.SITUACAO = 'ESTORNADO' AND (e.ESTORNADO = 0 OR u.USADO > 0))
    )
    SELECT a.REGRA, a.ID_REGISTRO, a.ID_EMPRESA, a.DATA, CAST(a.VALOR AS DECIMAL(18,2)) AS VALOR,
           CAST(LEFT(CASE WHEN a.ID_LANCAMENTO IS NULL THEN N'' ELSE ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'(sem parceiro)') + N', lançamento nº ' + CONVERT(NVARCHAR(20), a.ID_LANCAMENTO) + CASE WHEN a.DETALHE = N'' THEN N'' ELSE N': ' END END + a.DETALHE, 400) AS NVARCHAR(400)) AS DESCRICAO,
           CAST(CASE WHEN a.ID_LANCAMENTO IS NOT NULL THEN 'fin/lancamento.html?tipo=' + a.TIPO + '&id=' + CONVERT(VARCHAR(20), a.ID_LANCAMENTO)
                     WHEN a.REGRA IN ('TRANSF_DOBRO', 'TRANSF_INCOMPLETA') THEN 'banco/transferencias.html?de=' + CONVERT(CHAR(10), a.DATA, 23) + '&ate=' + CONVERT(CHAR(10), a.DATA, 23) + '&destacar=' + CONVERT(VARCHAR(20), a.ID_REGISTRO)
                     ELSE 'banco/extrato.html' END AS VARCHAR(200)) AS LINK
    FROM Achado a
    INNER JOIN FIN.fn_FIN_Conferencia_Regras() r ON r.CODIGO = a.REGRA AND r.LIGADA = 1
    LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = a.ID_PESSOA
    WHERE a.PELO_MES = 0
       OR NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado f WITH (NOLOCK) WHERE f.ID_EMPRESA = a.ID_EMPRESA AND f.FECHADO = 1 AND f.MES = DATEFROMPARTS(YEAR(a.DATA), MONTH(a.DATA), 1));
GO
