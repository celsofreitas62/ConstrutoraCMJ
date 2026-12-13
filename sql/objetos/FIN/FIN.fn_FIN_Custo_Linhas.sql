/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Custo_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Fonte ÚNICA das despesas pagas por obra/centro de custo
                (relatório de custo por empresa/obra, P39; o "Custo empresa
                fornec." do Access). Uma linha por pagamento, até @DtAte:
                  - ACCESS : FIN.Custo_Linha_Migrada até FIN_CUSTO_MIGRADO_ATE
                             (linhas do Access e o saldo inicial de despesas);
                  - SISTEMA: baixas do SisCMJ depois de FIN_CUSTO_MIGRADO_ATE
                             (ou todas, com o parâmetro vazio) de lançamentos
                             a pagar com centro de custo, fora os "só contábil"
                             e as contas de receita (como o Access: Plano1 <> 1
                             e sem "Somente integração"). Valor = o que foi
                             pago pela despesa (principal + juros + multa +
                             correção - desconto - abatimento; retenção e
                             tarifa não mudam o custo); estorno entra negativo
                             e anula a baixa.
                Empresa = a do centro de custo. @IdEmpresa e @IdCentro vazios
                = todos. Leitura em linha (sem efeito colateral).
                v1.1 (P44a1): devolve também as RECEITAS (NATUREZA = R):
                  - ACCESS : créditos recebidos do Access e o saldo inicial
                             de receitas (FIN.Custo_Linha_Migrada);
                  - SISTEMA: baixas de lançamentos a receber com centro de
                             custo, fora os "só contábil" (valor recebido:
                             principal + juros + multa + correção -
                             desconto - abatimento).
                  Despesas = NATUREZA D (regras do P39, sem mudança).
                  PERMUTA: '' / D (despesa de permuta) / R (receita de
                  permuta). No Access vem da migração (Plano1 25 e Plano3
                  410); no SisCMJ, conta do plano que está em
                  FIN_CUSTO_PERMUTA_CONTAS (códigos separados por ';': o
                  código da conta, ou do grupo/subgrupo, que vale para
                  todas as contas dele); D ou R pelo tipo do grupo.
                  Quem quer só despesas filtra NATUREZA = 'D'.
                  VALOR_EXATO: valor com 4 casas (linhas do Access) para
                  somar como o Access, que só arredonda o total; VALOR =
                  arredondado (para mostrar a linha).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
    v1.1 (13/12/2026) - P44a1: receitas (NATUREZA), permuta (PERMUTA) e
                        conta do plano pela vw_CAD_Plano_Conta; VALOR_EXATO.

  Homologação (LOCAL):
    -- SELECT ORIGEM, NATUREZA, PERMUTA, COUNT(*), SUM(VALOR) FROM FIN.fn_FIN_Custo_Linhas(NULL, 54, '20261130') GROUP BY ORIGEM, NATUREZA, PERMUTA;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Custo_Linhas] (@IdEmpresa INT, @IdCentro INT, @DtAte DATE)
RETURNS TABLE
AS
RETURN
WITH P AS (SELECT TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_CUSTO_MIGRADO_ATE'), N''))), N''), 23) AS MIGRADO_ATE,
                  CAST(ISNULL(SIS.fn_SIS_Parametro('FIN_CUSTO_PERMUTA_CONTAS'), N'') AS NVARCHAR(400)) AS PERMUTA_CONTAS)
SELECT CAST('ACCESS' AS VARCHAR(10))             AS ORIGEM,
       m.TIPO_LINHA,
       m.ID_CENTRO_CUSTO,
       cc.ID_EMPRESA,
       m.DT_PAGAMENTO,
       m.DT_MOVIMENTO,
       m.DT_VENCIMENTO,
       m.VALOR,
       m.ID_PESSOA,
       CAST(ISNULL(pe.NOME, m.PARCEIRO) AS NVARCHAR(150)) AS PARCEIRO,
       m.DOCUMENTO,
       m.ID_PLANO_CONTA,
       CAST(m.PLANO AS NVARCHAR(200))            AS PLANO_TEXTO,
       CAST(m.HISTORICO AS NVARCHAR(300))        AS HISTORICO,
       CAST(NULL AS BIGINT)                      AS ID_LANCAMENTO,
       m.NUM_ACCESS,
       m.ID_LINHA                                AS ORDEM_ID,
       m.NATUREZA,
       m.PERMUTA,
       CAST(ISNULL(m.VALOR_EXATO, m.VALOR) AS DECIMAL(18,4)) AS VALOR_EXATO
FROM FIN.Custo_Linha_Migrada m WITH (NOLOCK)
CROSS JOIN P
INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = m.ID_CENTRO_CUSTO
LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = m.ID_PESSOA
WHERE P.MIGRADO_ATE IS NOT NULL
  AND (m.TIPO_LINHA = 'SALDO_INICIAL' OR (m.DT_PAGAMENTO <= P.MIGRADO_ATE AND m.DT_PAGAMENTO <= @DtAte))
  AND (@IdCentro IS NULL OR m.ID_CENTRO_CUSTO = @IdCentro)
  AND (@IdEmpresa IS NULL OR cc.ID_EMPRESA = @IdEmpresa)
UNION ALL
SELECT CAST('SISTEMA' AS VARCHAR(10)),
       CAST('MOVIMENTO' AS VARCHAR(15)),
       l.ID_CENTRO_CUSTO,
       cc.ID_EMPRESA,
       b.DT_PAGAMENTO,
       l.DT_EMISSAO,
       pa.DT_VENCIMENTO,
       CAST(b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO AS DECIMAL(18,2)),
       l.ID_PESSOA,
       CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)),
       l.DOCUMENTO,
       l.ID_PLANO_CONTA,
       CAST(N'' AS NVARCHAR(200)),
       CAST(l.HISTORICO AS NVARCHAR(300)),
       l.ID_LANCAMENTO,
       CAST(NULL AS INT),
       b.ID_BAIXA,
       CAST(CASE WHEN l.TIPO = 'R' THEN 'R' ELSE 'D' END AS CHAR(1)),
       CAST(CASE WHEN vc.CODIGO IS NOT NULL
                  AND EXISTS (SELECT 1 FROM STRING_SPLIT(P.PERMUTA_CONTAS, N';') sp
                              WHERE LTRIM(RTRIM(sp.value)) <> N''
                                AND (vc.CODIGO = LTRIM(RTRIM(sp.value)) OR vc.CODIGO LIKE LTRIM(RTRIM(sp.value)) + N'.%'))
                 THEN CASE WHEN vc.TIPO = 'RECEITA' THEN 'R' ELSE 'D' END
                 ELSE '' END AS CHAR(1)),
       CAST(b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO AS DECIMAL(18,4))
FROM FIN.Baixa b WITH (NOLOCK)
CROSS JOIN P
INNER JOIN FIN.Parcela pa WITH (NOLOCK)        ON pa.ID_PARCELA = b.ID_PARCELA
INNER JOIN FIN.Lancamento l WITH (NOLOCK)      ON l.ID_LANCAMENTO = pa.ID_LANCAMENTO
INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK)   ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
LEFT  JOIN CAD.vw_CAD_Plano_Conta vc           ON vc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)         ON pe.ID_PESSOA = l.ID_PESSOA
WHERE l.TIPO IN ('P', 'R')
  AND l.INTEGRACAO <> 'SO_CONTABIL'
  AND (l.TIPO = 'R' OR ISNULL(vc.TIPO, '') <> 'RECEITA')
  AND b.DT_PAGAMENTO <= @DtAte
  AND (P.MIGRADO_ATE IS NULL OR b.DT_PAGAMENTO > P.MIGRADO_ATE)
  AND (@IdCentro IS NULL OR l.ID_CENTRO_CUSTO = @IdCentro)
  AND (@IdEmpresa IS NULL OR cc.ID_EMPRESA = @IdEmpresa);
GO
