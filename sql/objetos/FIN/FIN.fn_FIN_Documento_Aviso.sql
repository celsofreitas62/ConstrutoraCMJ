/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Documento_Aviso]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Fonte única do quadro Documentos da tela inicial e do e-mail
                diário (P37 e P38). Uma linha por item, GRUPO:
                  NOTA     : conta a pagar em aberto sem a nota fiscal
                    (pendência automática SEM_NF) ou com a pendência manual
                    "Aguardando nota fiscal", vencendo em até
                    FIN_PEND_SEM_NF_DIAS dias ou já vencida (0 = nenhuma);
                  VALIDADE : anexo ativo com DT_VALIDADE vencida ou em até
                    FIN_DOCS_VALIDADE_DIAS dias, de registro ativo. Se o mesmo
                    registro tem outro anexo do mesmo tipo com validade maior
                    (documento renovado), o antigo não é avisado.
  Changelog:
    v1.0 (22/12/2026) - Criação (P37 e P38, versão 3.6).
  Homologação (LOCAL):
    -- SELECT * FROM FIN.fn_FIN_Documento_Aviso(CAST(SYSDATETIME() AS DATE));
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Documento_Aviso] (@Hoje DATE)
RETURNS TABLE
AS
RETURN
(
    WITH cfg AS (
        SELECT ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_PEND_SEM_NF_DIAS'   THEN TRY_CONVERT(INT, p.VALOR) END), 0) AS NF_DIAS,
               ISNULL(MAX(CASE WHEN p.CHAVE = 'FIN_DOCS_VALIDADE_DIAS' THEN TRY_CONVERT(INT, p.VALOR) END), 0) AS VAL_DIAS
        FROM SIS.Parametro p WITH (NOLOCK)
        WHERE p.CHAVE IN ('FIN_PEND_SEM_NF_DIAS', 'FIN_DOCS_VALIDADE_DIAS')
    )
    SELECT CAST('NOTA' AS VARCHAR(10))                    AS GRUPO,
           CAST(N'FIN.Lancamento' AS NVARCHAR(256))       AS TABELA,
           l.ID_LANCAMENTO                                AS ID_REGISTRO,
           CAST('P' AS CHAR(1))                           AS TIPO_LANCAMENTO,
           CAST(ISNULL(pe.NOME, N'(sem parceiro)') AS NVARCHAR(200)) AS NOME,
           CAST(f.DESCRICAO AS NVARCHAR(400))             AS DETALHE,
           v.DT_VENCIMENTO                                AS DATA,
           DATEDIFF(DAY, @Hoje, v.DT_VENCIMENTO)          AS DIAS,
           CAST(v.SALDO AS DECIMAL(18,2))                 AS VALOR,
           f.BLOQUEIA_BAIXA                               AS BLOQUEIA
    FROM cfg
    INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.TIPO = 'P' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
    CROSS APPLY (SELECT TOP (1) p.DT_VENCIMENTO, p.SALDO
                 FROM FIN.Parcela p WITH (NOLOCK)
                 WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
                   AND p.DT_VENCIMENTO <= DATEADD(DAY, cfg.NF_DIAS, @Hoje)
                 ORDER BY p.DT_VENCIMENTO, p.NUMERO) v
    CROSS APPLY (SELECT TOP (1) x.DESCRICAO, x.BLOQUEIA_BAIXA
                 FROM FIN.fn_FIN_Lancamento_Pendencias(l.ID_LANCAMENTO) x
                 WHERE x.CODIGO IN ('SEM_NF', 'AGUARDA_NF')
                 ORDER BY CASE x.CODIGO WHEN 'AGUARDA_NF' THEN 0 ELSE 1 END) f
    LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
    WHERE cfg.NF_DIAS > 0

    UNION ALL
    SELECT 'VALIDADE', a.TABELA_REFERENCIA, a.ID_REFERENCIA, r.TIPO,
           CAST(r.NOME AS NVARCHAR(200)),
           CAST(t.NOME + N': ' + CASE WHEN a.DESCRICAO <> N'' THEN a.DESCRICAO ELSE a.NOME_ORIGINAL END AS NVARCHAR(400)),
           a.DT_VALIDADE, DATEDIFF(DAY, @Hoje, a.DT_VALIDADE), CAST(NULL AS DECIMAL(18,2)), CAST(0 AS BIT)
    FROM cfg
    INNER JOIN SIS.Anexo a WITH (NOLOCK) ON a.SITUACAO = 'ATIVO' AND a.DT_VALIDADE <= DATEADD(DAY, cfg.VAL_DIAS, @Hoje)
    INNER JOIN SIS.Anexo_Tipo t WITH (NOLOCK) ON t.ID_ANEXO_TIPO = a.ID_ANEXO_TIPO
    CROSS APPLY (
        SELECT CAST(e.RAZAO_SOCIAL AS NVARCHAR(200)) AS NOME, CAST(NULL AS CHAR(1)) AS TIPO
        FROM CAD.Empresa e WITH (NOLOCK)
        WHERE a.TABELA_REFERENCIA = N'CAD.Empresa' AND e.ID_EMPRESA = a.ID_REFERENCIA AND e.ATIVO = 1 AND e.DT_EXCLUSAO IS NULL
        UNION ALL
        SELECT p.NOME, NULL FROM CAD.Pessoa p WITH (NOLOCK)
        WHERE a.TABELA_REFERENCIA = N'CAD.Pessoa' AND p.ID_PESSOA = a.ID_REFERENCIA AND p.ATIVO = 1 AND p.DT_EXCLUSAO IS NULL
        UNION ALL
        SELECT c.DESCRICAO, NULL FROM CAD.Centro_Custo c WITH (NOLOCK)
        WHERE a.TABELA_REFERENCIA = N'CAD.Centro_Custo' AND c.ID_CENTRO_CUSTO = a.ID_REFERENCIA AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL
        UNION ALL
        SELECT b.DESCRICAO, NULL FROM BANCO.Conta b WITH (NOLOCK)
        WHERE a.TABELA_REFERENCIA = N'BANCO.Conta' AND b.ID_CONTA = a.ID_REFERENCIA AND b.ATIVO = 1 AND b.DT_EXCLUSAO IS NULL
        UNION ALL
        SELECT N'Lançamento nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO) + ISNULL(N' - ' + pe.NOME, N''), l.TIPO
        FROM FIN.Lancamento l WITH (NOLOCK)
        LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        WHERE a.TABELA_REFERENCIA = N'FIN.Lancamento' AND l.ID_LANCAMENTO = a.ID_REFERENCIA AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
    ) r
    WHERE NOT EXISTS (SELECT 1 FROM SIS.Anexo n WITH (NOLOCK)
                      WHERE n.TABELA_REFERENCIA = a.TABELA_REFERENCIA AND n.ID_REFERENCIA = a.ID_REFERENCIA
                        AND n.ID_ANEXO_TIPO = a.ID_ANEXO_TIPO AND n.SITUACAO = 'ATIVO' AND n.DT_VALIDADE > a.DT_VALIDADE
                        AND n.DESCRICAO = a.DESCRICAO)
);
GO
