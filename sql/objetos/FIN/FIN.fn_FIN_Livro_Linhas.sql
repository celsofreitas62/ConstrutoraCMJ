/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Livro_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Fonte única das linhas do livro caixa contábil (P33b), até
                @DtAte (todo o histórico; quem chama separa saldo anterior e
                período). VALOR positivo = entrada, negativo = saída.
                @Modo (parâmetro FIN_LIVRO_MODO, escolha do Celso 06/12/2026):
                  INTEGRADOS (padrão, como o "Extrato Movimento Contábil" do
                    Access): baixas dos lançamentos COMPLETA (e SO_CONTABIL com
                    @IncluiSoContabil = 1), da empresa DO LANÇAMENTO, só em
                    centro contábil com @SoCentroContabil = 1 (sem centro =
                    entra), em qualquer conta (as "só contábil" nem passam no
                    banco); transferências só do lado das contas "Caixa
                    contábil" (@CaixaContabil = descrição da conta: os antigos
                    créditos e débitos soltos); tarifas bancárias.
                  REAL: tudo o que passou nas contas da empresa (empresa DA
                    CONTA): baixas que geraram movimento (detalhadas: o
                    pagamento em lote vira uma linha por baixa), transferências
                    (as duas pontas), tarifas e ajustes. Soma igual à do
                    BANCO.Movimento (o saldo inicial da conta fica de fora).
                CONTA_SALDO = 0: linha antes do início do saldo (REAL: antes do
                DT_SALDO_INICIAL da conta; INTEGRADOS: antes da abertura em
                FIN.Livro_Abertura da conta, senão da empresa): aparece como
                histórico e não mexe no saldo.
                ESTORNADO = 1: faz parte de um par de estorno (o original e o
                inverso; o par soma zero).
                ORDEM: desempate dentro do dia (baixa, depois movimento).
                Linhas automáticas (só INTEGRADOS, a partir de FIN_LIVRO_AUTO_DESDE;
                vazio = desligadas; P02f3c, respostas da Renata 07/12/2026), na
                conta do banco que pagou, uma por baixa de pagamento:
                  CONTRAPARTIDA (FIN_LIVRO_CONTRAPARTIDA = S): pagamento que
                    entra no livro, feito por conta de banco: entrada do mesmo
                    valor (o livro é o caixa da empresa; o dinheiro saiu do banco).
                  SUPRIMENTO (FIN_LIVRO_SUPRIMENTO = S): pagamento não integrado
                    (sem documento fiscal) feito por conta de banco nas formas de
                    FIN_LIVRO_SUPRIMENTO_FORMAS (cheque, saque com cartão): entrada
                    "Suprimento de caixa" (com o nº do cheque, se houver).
                  Antes da data, valem os lançamentos manuais da migração (os
                  créditos e débitos soltos = transferências do "Caixa contábil").
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).
    v1.1 (08/12/2026) - P02f3c: linhas automáticas CONTRAPARTIDA e SUPRIMENTO
                        (parâmetros lidos aqui; a assinatura da função não muda);
                        P02f3e: só empresas com CAD.Empresa.LIVRO_CONTABIL = 1.
    v1.3 (12/12/2026) - P02g M2b1: no modo INTEGRADOS, até FIN_LIVRO_MIGRADO_ATE
                        o livro usa as linhas trazidas do Access
                        (FIN.Livro_Linha_Migrada, ORIGEM MIGRACAO) no lugar das
                        linhas do SisCMJ (aprovado pelo Celso em 12/12/2026).
    v1.2 (12/12/2026) - P02g (teste da Renata): a linha de SUPRIMENTO entra no
                        livro da empresa da CONTA do cheque (não da empresa do
                        lançamento) e sem o parceiro.
    v1.4 (19/12/2026) - R18 (Renata): a CONTRAPARTIDA só entra quando o
                        pagamento foi pela conta padrão da empresa do
                        lançamento (CAD.Empresa.ID_CONTA_BANCARIA_PADRAO);
                        por outra conta (ex.: caixa físico de outra empresa)
                        a despesa fica no livro paga pelo caixa. Parâmetro
                        FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO (S; N = como antes).
    v1.5 (24/12/2026) - PF1: no modo REAL a linha da baixa usa a data do
                        movimento (o estorno de baixa anterior ao saldo inicial
                        fica na data do original), para o livro continuar com
                        a mesma soma do BANCO.Movimento. Mais rápido: as baixas do
                        período migrado são cortadas logo na leitura e os
                        parâmetros são lidos uma vez só.

  Homologação (LOCAL):
    -- SELECT TOP 50 * FROM FIN.fn_FIN_Livro_Linhas(29, '2026-10-31', 'INTEGRADOS', N'Caixa contábil', 1, 1) ORDER BY DATA DESC;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Livro_Linhas]
(
    @IdEmpresa         INT,
    @DtAte             DATE,
    @Modo              VARCHAR(10),
    @CaixaContabil     NVARCHAR(60),
    @SoCentroContabil  BIT,
    @IncluiSoContabil  BIT
)
RETURNS TABLE
AS
RETURN
    -- os parâmetros lidos de uma vez (v1.5): função escalar aqui era chamada de novo a cada linha
    WITH Valores AS
    (
        SELECT ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_AUTO_DESDE' THEN p.VALOR END), N'') AS AUTO_DESDE,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_CONTRAPARTIDA' THEN p.VALOR END), N'') AS CONTRAPARTIDA,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_SUPRIMENTO' THEN p.VALOR END), N'') AS SUPRIMENTO,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_SUPRIMENTO_FORMAS' THEN p.VALOR END), N'') AS SUPRIMENTO_FORMAS,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_CONTRAPARTIDA_TEXTO' THEN p.VALOR END), N'') AS CONTRAPARTIDA_TEXTO,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_SUPRIMENTO_TEXTO' THEN p.VALOR END), N'') AS SUPRIMENTO_TEXTO,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_MIGRADO_ATE' THEN p.VALOR END), N'') AS MIGRADO_ATE,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO' THEN p.VALOR END), N'') AS CONTRAPARTIDA_SO_PADRAO
        FROM SIS.Parametro p WITH (NOLOCK)
        WHERE p.CHAVE IN ('FIN_LIVRO_AUTO_DESDE', 'FIN_LIVRO_CONTRAPARTIDA', 'FIN_LIVRO_SUPRIMENTO', 'FIN_LIVRO_SUPRIMENTO_FORMAS', 'FIN_LIVRO_CONTRAPARTIDA_TEXTO', 'FIN_LIVRO_SUPRIMENTO_TEXTO', 'FIN_LIVRO_MIGRADO_ATE', 'FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO')
    ),
    Regras AS
    (
        SELECT TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(v.AUTO_DESDE)), N''), 23) AS DESDE,
               CAST(CASE WHEN UPPER(ISNULL(v.CONTRAPARTIDA, N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS CONTRAPARTIDA,
               CAST(CASE WHEN UPPER(ISNULL(v.SUPRIMENTO, N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS SUPRIMENTO,
               CAST(N',' + REPLACE(UPPER(ISNULL(v.SUPRIMENTO_FORMAS, N'CHEQUE,CARTAO')), N' ', N'') + N',' AS NVARCHAR(200)) AS FORMAS,
               CAST(ISNULL(NULLIF(v.CONTRAPARTIDA_TEXTO, N''), N'Pagamento pelo banco') AS NVARCHAR(100)) AS TEXTO_CONTRAPARTIDA,
               CAST(ISNULL(NULLIF(v.SUPRIMENTO_TEXTO, N''), N'Suprimento de caixa') AS NVARCHAR(100)) AS TEXTO_SUPRIMENTO,
               TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(v.MIGRADO_ATE)), N''), 23) AS MIGRADO_ATE,
               CAST(CASE WHEN UPPER(ISNULL(v.CONTRAPARTIDA_SO_PADRAO, N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS SO_PADRAO
        FROM Valores v
    ),
    Base AS
    (
        -- Baixas (os dois modos)
        SELECT CASE WHEN @Modo = 'REAL' THEN k.ID_EMPRESA ELSE l.ID_EMPRESA END AS ID_EMPRESA,
               b.ID_CONTA,
               CAST(CASE WHEN @Modo = 'REAL' THEN ISNULL(m.DT_MOVIMENTO, b.DT_PAGAMENTO) ELSE b.DT_PAGAMENTO END AS DATE) AS DATA,
               CAST('BAIXA' AS VARCHAR(15))                                 AS ORIGEM,
               b.ID_BAIXA, l.ID_LANCAMENTO, b.ID_PARCELA,
               CAST(NULL AS BIGINT)                                         AS ID_TRANSFERENCIA,
               b.ID_MOVIMENTO,
               CAST(l.TIPO AS CHAR(1))                                      AS TIPO_LANCAMENTO,
               l.ID_PESSOA, l.ID_PLANO_CONTA, l.ID_CENTRO_CUSTO,
               CAST(ISNULL(NULLIF(l.DOCUMENTO, N''), ISNULL(m.DOCUMENTO, N'')) AS NVARCHAR(40)) AS DOCUMENTO,
               CAST(ISNULL(l.HISTORICO, N'') AS NVARCHAR(400))              AS HISTORICO,
               CAST(CASE WHEN l.TIPO = 'R' THEN b.VALOR_LIQUIDO ELSE -b.VALOR_LIQUIDO END AS DECIMAL(18,2)) AS VALOR,
               CAST(CASE WHEN b.ID_BAIXA_ESTORNADA IS NOT NULL
                           OR EXISTS (SELECT 1 FROM FIN.Baixa e WITH (NOLOCK) WHERE e.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
                         THEN 1 ELSE 0 END AS BIT)                          AS ESTORNADO,
               CAST(l.INTEGRACAO AS VARCHAR(12))                            AS INTEGRACAO,
               CAST(NULL AS INT)                                            AS ID_CONTA_OUTRA,
               b.ID_LOTE,
               CAST(1 AS TINYINT)                                           AS ORDEM,
               b.ID_BAIXA                                                   AS ID_ORDEM
        FROM FIN.Baixa b WITH (NOLOCK)
        CROSS JOIN Regras r
        INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l  WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN BANCO.Conta k     WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        WHERE CASE WHEN @Modo = 'REAL' THEN ISNULL(m.DT_MOVIMENTO, b.DT_PAGAMENTO) ELSE b.DT_PAGAMENTO END <= @DtAte
          -- v1.5: no período migrado valem só as linhas do Access (ver o fim); cortar já aqui é mais rápido
          AND (@Modo = 'REAL' OR r.MIGRADO_ATE IS NULL OR b.DT_PAGAMENTO > r.MIGRADO_ATE)
          AND (   (@Modo = 'REAL' AND b.ID_MOVIMENTO IS NOT NULL AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa))
               OR (@Modo <> 'REAL'
                   AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
                   AND (l.INTEGRACAO = 'COMPLETA' OR (l.INTEGRACAO = 'SO_CONTABIL' AND ISNULL(@IncluiSoContabil, 1) = 1))
                   AND (ISNULL(@SoCentroContabil, 1) = 0 OR ISNULL(cc.CONTABIL, 1) = 1)))

        UNION ALL

        -- Linhas automáticas (P02f3c): contrapartida e suprimento de caixa
        -- v1.2 (P02g): suprimento vai para a empresa da conta do cheque, sem parceiro
        SELECT CASE WHEN l.INTEGRACAO = 'NENHUMA' THEN ISNULL(k.ID_EMPRESA, l.ID_EMPRESA) ELSE l.ID_EMPRESA END,
               b.ID_CONTA, b.DT_PAGAMENTO,
               CAST(CASE WHEN l.INTEGRACAO = 'NENHUMA' THEN 'SUPRIMENTO' ELSE 'CONTRAPARTIDA' END AS VARCHAR(15)),
               b.ID_BAIXA, l.ID_LANCAMENTO, b.ID_PARCELA,
               CAST(NULL AS BIGINT), b.ID_MOVIMENTO,
               CAST(l.TIPO AS CHAR(1)),
               CASE WHEN l.INTEGRACAO = 'NENHUMA' THEN CAST(NULL AS INT) ELSE l.ID_PESSOA END,
               l.ID_PLANO_CONTA, l.ID_CENTRO_CUSTO,
               CAST(ISNULL(NULLIF(m.DOCUMENTO, N''), ISNULL(l.DOCUMENTO, N'')) AS NVARCHAR(40)),
               CAST(CASE WHEN l.INTEGRACAO = 'NENHUMA'
                         THEN r.TEXTO_SUPRIMENTO + N' – ' + k.DESCRICAO
                              + CASE WHEN b.FORMA = 'CHEQUE' AND ISNULL(m.DOCUMENTO, N'') <> N'' THEN N' – cheque nº ' + m.DOCUMENTO ELSE N'' END
                         ELSE r.TEXTO_CONTRAPARTIDA + N' – ' + k.DESCRICAO END AS NVARCHAR(400)),
               CAST(b.VALOR_LIQUIDO AS DECIMAL(18,2)),
               CAST(CASE WHEN b.ID_BAIXA_ESTORNADA IS NOT NULL
                           OR EXISTS (SELECT 1 FROM FIN.Baixa e WITH (NOLOCK) WHERE e.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
                         THEN 1 ELSE 0 END AS BIT),
               CAST(l.INTEGRACAO AS VARCHAR(12)),
               CAST(NULL AS INT),
               b.ID_LOTE,
               CAST(3 AS TINYINT),
               b.ID_BAIXA
        FROM FIN.Baixa b WITH (NOLOCK)
        CROSS JOIN Regras r
        INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l  WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN BANCO.Conta k     WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Empresa ep      WITH (NOLOCK) ON ep.ID_EMPRESA = l.ID_EMPRESA
        WHERE @Modo <> 'REAL'
          AND r.DESDE IS NOT NULL
          AND b.DT_PAGAMENTO >= r.DESDE
          AND (r.MIGRADO_ATE IS NULL OR b.DT_PAGAMENTO > r.MIGRADO_ATE)
          AND b.DT_PAGAMENTO <= @DtAte
          AND l.TIPO = 'P'
          AND k.TIPO IN ('CORRENTE', 'POUPANCA', 'APLICACAO')
          AND (@IdEmpresa IS NULL
               OR (l.INTEGRACAO <> 'NENHUMA' AND l.ID_EMPRESA = @IdEmpresa)
               OR (l.INTEGRACAO = 'NENHUMA' AND ISNULL(k.ID_EMPRESA, l.ID_EMPRESA) = @IdEmpresa))
          AND (   (r.CONTRAPARTIDA = 1
                   AND (l.INTEGRACAO = 'COMPLETA' OR (l.INTEGRACAO = 'SO_CONTABIL' AND ISNULL(@IncluiSoContabil, 1) = 1))
                   AND (ISNULL(@SoCentroContabil, 1) = 0 OR ISNULL(cc.CONTABIL, 1) = 1)
                   -- v1.4 (R18): só pela conta padrão da empresa do lançamento
                   AND (r.SO_PADRAO = 0 OR b.ID_CONTA = ep.ID_CONTA_BANCARIA_PADRAO))
               OR (r.SUPRIMENTO = 1
                   AND l.INTEGRACAO = 'NENHUMA'
                   AND CHARINDEX(N',' + b.FORMA + N',', r.FORMAS) > 0))

        UNION ALL

        -- v1.3 (P02g M2b1): linhas do livro trazidas do Access até FIN_LIVRO_MIGRADO_ATE
        SELECT g.ID_EMPRESA, g.ID_CONTA, g.DATA,
               CAST('MIGRACAO' AS VARCHAR(15)),
               CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT),
               CAST(CASE WHEN g.VALOR < 0 THEN 'P' ELSE 'R' END AS CHAR(1)),
               g.ID_PESSOA, g.ID_PLANO_CONTA, g.ID_CENTRO_CUSTO,
               CAST(g.DOCUMENTO AS NVARCHAR(40)),
               CAST(g.HISTORICO_PADRAO + N' – ' + g.COMPLEMENTO AS NVARCHAR(400)),
               g.VALOR,
               CAST(0 AS BIT),
               CAST(g.INTEGRACAO AS VARCHAR(12)),
               CAST(NULL AS INT),
               CAST(NULL AS BIGINT),
               CAST(1 AS TINYINT),
               g.ID_LINHA
        FROM FIN.Livro_Linha_Migrada g WITH (NOLOCK)
        CROSS JOIN Regras r
        WHERE @Modo <> 'REAL'
          AND r.MIGRADO_ATE IS NOT NULL
          AND g.DATA <= r.MIGRADO_ATE
          AND g.DATA <= @DtAte
          AND (@IdEmpresa IS NULL OR g.ID_EMPRESA = @IdEmpresa)
          AND (g.INTEGRACAO = 'COMPLETA' OR ISNULL(@IncluiSoContabil, 1) = 1)

        UNION ALL

        -- Movimentos que não são baixa
        SELECT k.ID_EMPRESA, m.ID_CONTA, m.DT_MOVIMENTO,
               CAST(m.TIPO AS VARCHAR(15)),
               CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT),
               m.ID_TRANSFERENCIA, m.ID_MOVIMENTO,
               CAST('' AS CHAR(1)),
               CAST(NULL AS INT), CAST(NULL AS INT), CAST(NULL AS INT),
               CAST(ISNULL(m.DOCUMENTO, N'') AS NVARCHAR(40)),
               CAST(ISNULL(m.HISTORICO, N'') AS NVARCHAR(400)),
               m.VALOR,
               CAST(CASE WHEN m.SITUACAO = 'ESTORNADO' THEN 1 ELSE 0 END AS BIT),
               CAST('' AS VARCHAR(12)),
               CASE WHEN t.ID_CONTA_ORIGEM = m.ID_CONTA THEN t.ID_CONTA_DESTINO ELSE t.ID_CONTA_ORIGEM END,
               m.ID_LOTE,
               CAST(2 AS TINYINT),
               m.ID_MOVIMENTO
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = m.ID_CONTA
        LEFT  JOIN FIN.Transferencia t WITH (NOLOCK) ON t.ID_TRANSFERENCIA = m.ID_TRANSFERENCIA
        WHERE m.DT_MOVIMENTO <= @DtAte
          AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa)
          AND (   (@Modo = 'REAL' AND m.TIPO IN ('TRANSFERENCIA', 'TARIFA', 'AJUSTE'))
               OR (@Modo <> 'REAL' AND (m.TIPO = 'TARIFA'
                                        OR (m.TIPO = 'TRANSFERENCIA' AND k.DESCRICAO = ISNULL(@CaixaContabil, N'')))))
    )
    SELECT x.ID_EMPRESA, x.ID_CONTA, x.DATA, x.ORIGEM, x.ID_BAIXA, x.ID_LANCAMENTO, x.ID_PARCELA, x.ID_TRANSFERENCIA,
           x.ID_MOVIMENTO, x.TIPO_LANCAMENTO, x.ID_PESSOA, x.ID_PLANO_CONTA, x.ID_CENTRO_CUSTO, x.DOCUMENTO, x.HISTORICO,
           x.VALOR, x.ESTORNADO, x.INTEGRACAO, x.ID_CONTA_OUTRA, x.ID_LOTE, x.ORDEM, x.ID_ORDEM,
           CAST(CASE WHEN @Modo = 'REAL'
                     THEN CASE WHEN k.DT_SALDO_INICIAL IS NULL OR x.DATA >= k.DT_SALDO_INICIAL THEN 1 ELSE 0 END
                     ELSE CASE WHEN ab.DT_ABERTURA IS NULL OR x.DATA >= ab.DT_ABERTURA THEN 1 ELSE 0 END
                END AS BIT) AS CONTA_SALDO
    FROM Base x
    CROSS JOIN Regras rg
    INNER JOIN CAD.Empresa le WITH (NOLOCK) ON le.ID_EMPRESA = x.ID_EMPRESA AND le.LIVRO_CONTABIL = 1
    INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = x.ID_CONTA
    OUTER APPLY (SELECT TOP 1 a.DT_ABERTURA
                 FROM FIN.Livro_Abertura a WITH (NOLOCK)
                 WHERE a.ID_EMPRESA = x.ID_EMPRESA AND (a.ID_CONTA = x.ID_CONTA OR a.ID_CONTA IS NULL)
                 ORDER BY CASE WHEN a.ID_CONTA IS NULL THEN 1 ELSE 0 END) ab
    -- v1.3: no período migrado (até FIN_LIVRO_MIGRADO_ATE) valem só as linhas do Access
    WHERE NOT (@Modo <> 'REAL' AND rg.MIGRADO_ATE IS NOT NULL AND x.ORIGEM <> 'MIGRACAO' AND x.DATA <= rg.MIGRADO_ATE);
GO
