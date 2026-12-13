/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Nota_Fiscal_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Fonte ÚNICA da relação das notas fiscais recebidas (P44b / P46;
                o "Notas Fiscais Periodo" do Access), pela data do movimento
                (data da nota) entre @DtDe e @DtAte:
                  - ACCESS : FIN.Nota_Fiscal_Migrada até FIN_NF_MIGRADO_ATE;
                  - SISTEMA: depois de FIN_NF_MIGRADO_ATE (ou tudo, com o
                             parâmetro vazio), uma linha por parcela de
                             lançamento a pagar com obra/centro de custo, ativo
                             e não cancelado, com documento (o nº da nota),
                             integrado à contabilidade (COMPLETA ou só
                             contábil) e com parceiro que não seja o N/A do
                             Access (como o Access: ReferenteNotaFiscal
                             preenchido, Integracao, débito <> 0, parceiro
                             <> 1). Data do movimento = emissão do lançamento.
                Empresa = a do centro de custo. @IdEmpresa e @IdCentro vazios =
                todos. Leitura em linha.
  Changelog:
    v1.0 (13/12/2026) - Criação (P44b).

  Homologação (ensaio SISTEMACMJ):
    -- SELECT ORIGEM, COUNT(*), SUM(VALOR) FROM FIN.fn_FIN_Nota_Fiscal_Linhas(NULL, 49, '20261101', '20261130') GROUP BY ORIGEM;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Nota_Fiscal_Linhas] (@IdEmpresa INT, @IdCentro INT, @DtDe DATE, @DtAte DATE)
RETURNS TABLE
AS
RETURN
WITH P AS (SELECT TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_NF_MIGRADO_ATE'), N''))), N''), 23) AS MIGRADO_ATE)
SELECT CAST('ACCESS' AS VARCHAR(10))                 AS ORIGEM,
       m.ID_CENTRO_CUSTO,
       cc.ID_EMPRESA,
       m.DT_MOVIMENTO,
       m.DT_VENCIMENTO,
       m.DT_PAGAMENTO,
       CAST(m.NOTA_FISCAL AS NVARCHAR(60))           AS NOTA_FISCAL,
       m.ID_PESSOA,
       CAST(ISNULL(pe.NOME, m.PARCEIRO) AS NVARCHAR(150)) AS PARCEIRO,
       m.VALOR,
       m.VALOR_EXATO,
       CAST(NULL AS BIGINT)                          AS ID_LANCAMENTO,
       CAST(NULL AS BIGINT)                          AS ID_PARCELA,
       m.NUM_ACCESS,
       CAST(N'' AS NVARCHAR(10))                     AS PARCELA,
       m.ID_LINHA                                    AS ORDEM_ID
FROM FIN.Nota_Fiscal_Migrada m WITH (NOLOCK)
CROSS JOIN P
INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = m.ID_CENTRO_CUSTO
LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)       ON pe.ID_PESSOA = m.ID_PESSOA
WHERE P.MIGRADO_ATE IS NOT NULL
  AND m.DT_MOVIMENTO <= P.MIGRADO_ATE
  AND m.DT_MOVIMENTO BETWEEN @DtDe AND @DtAte
  AND (@IdCentro IS NULL OR m.ID_CENTRO_CUSTO = @IdCentro)
  AND (@IdEmpresa IS NULL OR cc.ID_EMPRESA = @IdEmpresa)
UNION ALL
SELECT CAST('SISTEMA' AS VARCHAR(10)),
       l.ID_CENTRO_CUSTO,
       cc.ID_EMPRESA,
       l.DT_EMISSAO,
       pa.DT_VENCIMENTO,
       CAST(NULL AS DATE),
       CAST(l.DOCUMENTO AS NVARCHAR(60)),
       l.ID_PESSOA,
       CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)),
       pa.VALOR,
       CAST(pa.VALOR AS DECIMAL(18,4)),
       l.ID_LANCAMENTO,
       pa.ID_PARCELA,
       CAST(NULL AS INT),
       CAST(CASE WHEN pa.QTD_PARCELAS > 1 THEN CONVERT(NVARCHAR(4), pa.NUMERO) + N'/' + CONVERT(NVARCHAR(4), pa.QTD_PARCELAS) ELSE N'' END AS NVARCHAR(10)),
       pa.ID_PARCELA
FROM FIN.Lancamento l WITH (NOLOCK)
CROSS JOIN P
INNER JOIN FIN.Parcela pa WITH (NOLOCK)       ON pa.ID_LANCAMENTO = l.ID_LANCAMENTO
INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK)  ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
INNER JOIN CAD.Pessoa pe WITH (NOLOCK)        ON pe.ID_PESSOA = l.ID_PESSOA
WHERE l.TIPO = 'P'
  AND l.ATIVO = 1
  AND l.SITUACAO = 'ATIVO'
  AND pa.SITUACAO <> 'CANCELADA'
  AND l.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL')
  AND LTRIM(RTRIM(l.DOCUMENTO)) <> N''
  AND ISNULL(pe.CODIGO_ACCESS, 0) <> 1
  AND l.DT_EMISSAO BETWEEN @DtDe AND @DtAte
  AND (P.MIGRADO_ATE IS NULL OR l.DT_EMISSAO > P.MIGRADO_ATE)
  AND (@IdCentro IS NULL OR l.ID_CENTRO_CUSTO = @IdCentro)
  AND (@IdEmpresa IS NULL OR cc.ID_EMPRESA = @IdEmpresa);
GO
