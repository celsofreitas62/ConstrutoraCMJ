/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Lancamento_Pendencias_Simular]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/11/2026
  Descrição   : Corpo único das pendências de um lançamento (P27), com a
                opção de simular um parâmetro FIN_PEND_* com outro valor
                (@Chave/@Valor; NULL = valores gravados). Usada:
                  - por FIN.fn_FIN_Lancamento_Pendencias (sem simulação),
                    que é a fonte das listas, contadores e ficha;
                  - por SIS.SIS_Parametro_Conferir, para mostrar o efeito de
                    um parâmetro de pendência antes de gravar (sugestão (a)
                    da 04f2d).
                Regras: ver a descrição de FIN.fn_FIN_Lancamento_Pendencias.
                @Valor no formato canônico do parâmetro (data aaaa-mm-dd,
                decimal com ponto).
  Changelog:
    v1.0 (26/11/2026) - Criação (etapa 04f2d): corpo trazido da
                        fn_FIN_Lancamento_Pendencias v1.0, sem mudança de regra.
    v1.1 (22/12/2026) - P37: regra SEM_NF (FIN_PEND_SEM_NF_DIAS).
  Homologação (LOCAL):
    -- SELECT f.* FROM FIN.fn_FIN_Lancamento_Pendencias_Simular(1, 'FIN_PEND_VENCIDA_DIAS', N'5') f;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Lancamento_Pendencias_Simular] (@IdLancamento BIGINT, @Chave VARCHAR(60), @Valor NVARCHAR(4000))
RETURNS TABLE
AS
RETURN
(
    WITH cfg AS (   -- parâmetros lidos direto da tabela (função escalar por linha deixava a lista lenta)
        SELECT MAX(CASE WHEN p.CHAVE = 'FIN_PEND_SEM_CENTRO'       AND UPPER(LTRIM(RTRIM(p.VALOR))) = N'S' THEN 1 ELSE 0 END) AS SEM_CENTRO,
               MAX(CASE WHEN p.CHAVE = 'FIN_PEND_SEM_PLANO'        AND UPPER(LTRIM(RTRIM(p.VALOR))) = N'S' THEN 1 ELSE 0 END) AS SEM_PLANO,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_PEND_SEM_DOCUMENTO' THEN CONVERT(VARCHAR(1), UPPER(LTRIM(p.VALOR))) END), 'N') AS SEM_DOCUMENTO,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_PEND_PAGAR_SEM_ANEXO_VALOR' THEN TRY_CONVERT(DECIMAL(18,2), REPLACE(p.VALOR, N',', N'.')) END), 0) AS ANEXO_VALOR,
               MAX(CASE WHEN p.CHAVE = 'FIN_PEND_RECEBER_NAO_APTO' AND UPPER(LTRIM(RTRIM(p.VALOR))) = N'S' THEN 1 ELSE 0 END) AS NAO_APTO,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_PEND_VENCIDA_DIAS' THEN TRY_CONVERT(INT, p.VALOR) END), 0) AS VENCIDA_DIAS,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_PEND_SEM_NF_DIAS' THEN TRY_CONVERT(INT, p.VALOR) END), 0) AS NF_DIAS,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_PEND_A_PARTIR_DE' THEN TRY_CONVERT(DATE, p.VALOR, 23) END), CAST('19000101' AS DATE)) AS A_PARTIR_DE,
               CAST(SYSDATETIME() AS DATE) AS HOJE
        FROM (SELECT x.CHAVE, CASE WHEN x.CHAVE = @Chave THEN ISNULL(@Valor, x.VALOR) ELSE x.VALOR END AS VALOR
              FROM SIS.Parametro x WITH (NOLOCK)
              WHERE x.CHAVE LIKE 'FIN[_]PEND[_]%') p
    ),
    lanc AS (
        SELECT l.ID_LANCAMENTO, l.TIPO, l.ID_PESSOA, l.ID_CENTRO_CUSTO, l.ID_PLANO_CONTA, l.DOCUMENTO, l.VALOR_TOTAL, l.DT_EMISSAO, l.INTEGRACAO, l.PREVISAO
        FROM FIN.Lancamento l
        WHERE l.ID_LANCAMENTO = @IdLancamento
          AND l.SITUACAO = 'ATIVO'
          AND l.DT_EXCLUSAO IS NULL
    ),
    aberto AS (
        SELECT l.*, c.*
        FROM lanc l
        CROSS JOIN cfg c
        WHERE l.DT_EMISSAO >= c.A_PARTIR_DE
          AND EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL'))
    )
    SELECT a.ID_LANCAMENTO, CAST(NULL AS BIGINT) AS ID_PARCELA, CAST(NULL AS BIGINT) AS ID_LANCAMENTO_PENDENCIA,
           CAST('AUTOMATICA' AS VARCHAR(10)) AS ORIGEM, CAST('SEM_CENTRO' AS VARCHAR(20)) AS CODIGO,
           CAST(N'Sem centro de custo' AS NVARCHAR(400)) AS DESCRICAO,
           CAST(N'Informe o centro de custo (obra) na ficha do lançamento.' AS NVARCHAR(400)) AS ORIENTACAO,
           CAST(0 AS BIT) AS BLOQUEIA_BAIXA, CAST(0 AS BIT) AS ATRASADA,
           CAST(NULL AS INT) AS ID_PENDENCIA_TIPO, CAST(NULL AS INT) AS ID_USUARIO_RESPONSAVEL, CAST(NULL AS DATE) AS DT_PREVISAO
    FROM aberto a
    WHERE a.SEM_CENTRO = 1 AND a.ID_CENTRO_CUSTO IS NULL

    UNION ALL
    SELECT a.ID_LANCAMENTO, NULL, NULL, 'AUTOMATICA', 'SEM_PLANO', N'Sem conta do plano de contas',
           N'Informe a conta do plano de contas na ficha do lançamento.', 0, 0, NULL, NULL, NULL
    FROM aberto a
    WHERE a.SEM_PLANO = 1 AND a.ID_PLANO_CONTA IS NULL

    UNION ALL
    SELECT a.ID_LANCAMENTO, NULL, NULL, 'AUTOMATICA', 'SEM_DOCUMENTO', N'Sem número de documento',
           N'Informe o número do documento (nota fiscal, boleto, contrato) na ficha do lançamento.', 0, 0, NULL, NULL, NULL
    FROM aberto a
    WHERE a.DOCUMENTO = N'' AND (a.SEM_DOCUMENTO = 'A' OR a.SEM_DOCUMENTO = a.TIPO)

    UNION ALL
    SELECT a.ID_LANCAMENTO, NULL, NULL, 'AUTOMATICA', 'SEM_ANEXO',
           N'Sem anexo (valor acima de ' + SIS.fn_SIS_Formatar_Moeda(a.ANEXO_VALOR) + N')',
           N'Anexe a nota fiscal, o boleto ou o contrato na aba Anexos.', 0, 0, NULL, NULL, NULL
    FROM aberto a
    WHERE a.TIPO = 'P' AND a.ANEXO_VALOR > 0 AND a.VALOR_TOTAL > a.ANEXO_VALOR
      AND NOT EXISTS (SELECT 1 FROM SIS.Anexo x
                      WHERE x.TABELA_REFERENCIA = N'FIN.Lancamento' AND x.ID_REFERENCIA = a.ID_LANCAMENTO AND x.SITUACAO = 'ATIVO')

    UNION ALL   -- P37: despesa que vai para a contabilidade, perto de vencer (ou vencida), sem número de documento e sem a nota anexada
    SELECT a.ID_LANCAMENTO, n.ID_PARCELA, NULL, 'AUTOMATICA', 'SEM_NF',
           N'Falta a nota fiscal (vencimento ' + CONVERT(NVARCHAR(10), n.DT_VENCIMENTO, 103) + N')',
           N'Informe o número da nota no campo Documento ou anexe a nota fiscal na aba Anexos. Se esta despesa não tem nota, marque "Dispensa nota fiscal" na conta do plano de contas.',
           0, 0, NULL, NULL, NULL
    FROM aberto a
    CROSS APPLY (SELECT TOP (1) p.ID_PARCELA, p.DT_VENCIMENTO
                 FROM FIN.Parcela p
                 WHERE p.ID_LANCAMENTO = a.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
                   AND p.DT_VENCIMENTO <= DATEADD(DAY, a.NF_DIAS, a.HOJE)
                 ORDER BY p.DT_VENCIMENTO, p.NUMERO) n
    WHERE a.TIPO = 'P' AND a.NF_DIAS > 0 AND a.PREVISAO = 0
      AND a.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL')
      AND LTRIM(RTRIM(a.DOCUMENTO)) = N''
      AND NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta pc WHERE pc.ID_PLANO_CONTA = a.ID_PLANO_CONTA AND pc.DISPENSA_NF = 1)
      AND NOT EXISTS (SELECT 1 FROM SIS.Anexo x INNER JOIN SIS.Anexo_Tipo xt ON xt.ID_ANEXO_TIPO = x.ID_ANEXO_TIPO
                      WHERE x.TABELA_REFERENCIA = N'FIN.Lancamento' AND x.ID_REFERENCIA = a.ID_LANCAMENTO
                        AND x.SITUACAO = 'ATIVO' AND xt.CODIGO = 'NOTA_FISCAL')

    UNION ALL
    SELECT a.ID_LANCAMENTO, NULL, NULL, 'AUTOMATICA', 'NAO_APTO',
           N'Parceiro não apto para cobrança: ' + ISNULL(f.PENDENCIA, N''),
           N'Complete o cadastro do parceiro (Cadastros › Parceiros, filtro "Pendências de cadastro").', 0, 0, NULL, NULL, NULL
    FROM aberto a
    CROSS APPLY (SELECT TOP (1) c.APTO, c.PENDENCIA FROM CAD.fn_CAD_Pessoa_Pendencia_Cobranca(a.ID_PESSOA) c) f   -- TOP: busca só o parceiro do lançamento
    WHERE a.TIPO = 'R' AND a.NAO_APTO = 1 AND f.APTO = 0

    UNION ALL
    SELECT a.ID_LANCAMENTO, NULL, NULL, 'AUTOMATICA', 'NAO_APTO', N'Sem parceiro para a cobrança',
           N'Informe o parceiro (cliente) na ficha do lançamento.', 0, 0, NULL, NULL, NULL
    FROM aberto a
    WHERE a.TIPO = 'R' AND a.NAO_APTO = 1 AND a.ID_PESSOA IS NULL

    UNION ALL
    SELECT a.ID_LANCAMENTO, v.ID_PARCELA, NULL, 'AUTOMATICA', 'VENCIDA',
           CASE WHEN v.QTD = 1 THEN N'Parcela vencida há mais de ' ELSE CONVERT(NVARCHAR(10), v.QTD) + N' parcelas vencidas há mais de ' END
             + CONVERT(NVARCHAR(10), a.VENCIDA_DIAS) + N' dias (desde ' + CONVERT(NVARCHAR(10), v.DT_VENCIMENTO, 103) + N')',
           CASE a.TIPO WHEN 'P' THEN N'Pague, renegocie ou corrija o vencimento.' ELSE N'Cobre o cliente, renegocie ou corrija o vencimento.' END,
           0, 0, NULL, NULL, NULL
    FROM aberto a
    CROSS APPLY (SELECT TOP (1) p.ID_PARCELA, p.DT_VENCIMENTO, COUNT(*) OVER () AS QTD
                 FROM FIN.Parcela p
                 WHERE p.ID_LANCAMENTO = a.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
                   AND p.DT_VENCIMENTO < DATEADD(DAY, -a.VENCIDA_DIAS, a.HOJE)
                 ORDER BY p.DT_VENCIMENTO, p.NUMERO) v
    WHERE a.VENCIDA_DIAS > 0

    UNION ALL
    SELECT lp.ID_LANCAMENTO, lp.ID_PARCELA, lp.ID_LANCAMENTO_PENDENCIA, 'MANUAL', t.CODIGO,
           t.DESCRICAO + CASE WHEN lp.OBSERVACAO <> N'' THEN N': ' + LEFT(lp.OBSERVACAO, 300) ELSE N'' END,
           t.ORIENTACAO, t.BLOQUEIA_BAIXA,
           CASE WHEN lp.DT_PREVISAO < c.HOJE THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END,
           lp.ID_PENDENCIA_TIPO, lp.ID_USUARIO_RESPONSAVEL, lp.DT_PREVISAO
    FROM lanc l
    CROSS JOIN cfg c
    INNER JOIN FIN.Lancamento_Pendencia lp ON lp.ID_LANCAMENTO = l.ID_LANCAMENTO AND lp.SITUACAO = 'ABERTA' AND lp.ATIVO = 1
    INNER JOIN FIN.Pendencia_Tipo t ON t.ID_PENDENCIA_TIPO = lp.ID_PENDENCIA_TIPO
);
GO
