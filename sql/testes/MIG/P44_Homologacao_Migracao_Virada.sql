/*******************************************************************************
  Teste       : P44 (fase 8, item 2, aprovado pelo Celso em 23/11/2026) - teste
                automático da migração, para rodar no ensaio da virada (banco
                SISTEMACMJ do notebook, depois da rodada completa) e antes de
                levar o banco à CMJ. Tudo tem de dar OK; senão, a virada para.
                  1. títulos por ano e tipo: Access × SisCMJ, diferença zero;
                  2. nenhum caso da migração ainda como CASO com valor em
                     aberto no Access;
                  3. saldo devedor por contrato de venda: igual ao Access ou
                     explicado pelo abatimento (MIG_Saldo_Contrato_Conferencia);
                  4. custo por empresa/obra: despesas e receitas migradas =
                     Access (mesma regra do MIG_Custo_Processar);
                  5. notas fiscais recebidas: migradas = Access.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 13/12/2026 (v1.0). Só leitura.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @Corte DATE = TRY_CONVERT(DATE, SIS.fn_SIS_Parametro('FIN_CUSTO_MIGRADO_ATE'), 23);
DECLARE @CorteNF DATE = TRY_CONVERT(DATE, SIS.fn_SIS_Parametro('FIN_NF_MIGRADO_ATE'), 23);

-- 1) Títulos por ano
;WITH T AS (
    SELECT YEAR(l.DT_EMISSAO) AS ANO, l.TIPO, SUM(l.VALOR_TOTAL) AS SIS, SUM(m.VALOR_DEBITO + m.VALOR_CREDITO) AS ACC
    FROM MIG.Linha_Destino d
    INNER JOIN MIG.Movimento m ON m.ORIGEM = d.ORIGEM AND m.NUM = d.NUM
    INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = d.ID_LANCAMENTO
    WHERE d.PAPEL = 'TITULO'
    GROUP BY YEAR(l.DT_EMISSAO), l.TIPO)
INSERT @r SELECT N'títulos por ano e tipo: anos com diferença Access × SisCMJ', N'0',
       CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM T WHERE SIS <> ACC)) + ISNULL(N' (' + (SELECT STRING_AGG(CAST(CONVERT(VARCHAR(4), ANO) + TIPO AS VARCHAR(20)), ', ') FROM T WHERE SIS <> ACC) + N')', N'');

-- 2) Casos com valor em aberto
INSERT @r SELECT N'casos da migração ainda como CASO com valor em aberto', N'0',
       CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM MIG.Caso c
                              WHERE c.REGRA_ATUAL = 'CASO'
                                AND EXISTS (SELECT 1 FROM MIG.fn_MIG_Linhas_Documento(c.UNIDADE) d
                                            INNER JOIN MIG.Movimento m ON m.ORIGEM = d.ORIGEM AND m.NUM = d.NUM
                                            LEFT JOIN MIG.Caso_Correcao_Linha o ON o.ORIGEM = m.ORIGEM AND o.NUM = m.NUM
                                            WHERE ISNULL(o.IGNORAR_LINHA, 0) = 0
                                              AND COALESCE(o.CONFIRMADO, m.CONFIRMADO) = 0
                                              AND NULLIF(COALESCE(o.DT_PAGTO, m.DT_PAGTO), '1900-01-01') IS NULL
                                              AND COALESCE(o.VALOR_DEBITO, m.VALOR_DEBITO) + COALESCE(o.VALOR_CREDITO, m.VALOR_CREDITO) > 0)));

-- 3) Saldo devedor por contrato
DECLARE @sc TABLE (CONTRATO VARCHAR(40), OBRA NVARCHAR(200), IMOVEL NVARCHAR(200), CLIENTE NVARCHAR(200), PARCELAS_ACCESS INT, SALDO_ACCESS DECIMAL(18,2),
                   PARCELAS_SISCMJ INT, SALDO_SISCMJ DECIMAL(18,2), DIFERENCA DECIMAL(18,2), ABATIDO DECIMAL(18,2), SITUACAO NVARCHAR(40), ORDEM INT);
INSERT @sc EXEC MIG.MIG_Saldo_Contrato_Conferencia_Listar @SoDiferencas = 0;
INSERT @r SELECT N'saldo por contrato: diferenças sem explicação', N'0',
       CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM @sc WHERE ORDEM = 0 AND SITUACAO NOT IN (N'igual', N'explicada pelo abatimento (crédito)')))
       + ISNULL(N' (' + (SELECT STRING_AGG(CAST(CONTRATO AS VARCHAR(40)), ', ') FROM @sc WHERE ORDEM = 0 AND SITUACAO NOT IN (N'igual', N'explicada pelo abatimento (crédito)')) + N')', N'');

-- 4) Custo por empresa/obra (despesas e receitas, até o corte)
;WITH A AS (
    SELECT TRY_CONVERT(INT, t.EmpVinculada) AS VINC,
           SUM(ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0)) AS D, SUM(ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorCredito), 0)) AS R
    FROM (SELECT EmpVinculada, Plano1, SomenteIntegracao, DataPagto, ValorDebito, ValorCredito FROM MIG.Access_Movimento
          UNION ALL SELECT EmpVinculada, Plano1, SomenteIntegracao, DataPagto, ValorDebito, ValorCredito FROM MIG.Access_ArquivoMorto) t
    WHERE ISNULL(t.Plano1, N'') <> N'1' AND ISNULL(t.SomenteIntegracao, N'') <> N'True' AND TRY_CONVERT(DATE, t.DataPagto) <= @Corte
      AND TRY_CONVERT(INT, t.EmpVinculada) IN (SELECT DISTINCT VINCULADA_ACCESS FROM FIN.Custo_Linha_Migrada)
    GROUP BY TRY_CONVERT(INT, t.EmpVinculada)),
M AS (
    SELECT VINCULADA_ACCESS AS VINC, SUM(CASE WHEN NATUREZA = 'D' THEN VALOR_EXATO ELSE 0 END) AS D, SUM(CASE WHEN NATUREZA = 'R' THEN VALOR_EXATO ELSE 0 END) AS R
    FROM FIN.Custo_Linha_Migrada WHERE TIPO_LINHA = 'MOVIMENTO' GROUP BY VINCULADA_ACCESS)
INSERT @r SELECT N'custo: obras com despesas ou receitas diferentes do Access', N'0',
       CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM A FULL JOIN M ON M.VINC = A.VINC WHERE ISNULL(A.D, 0) <> ISNULL(M.D, 0) OR ISNULL(A.R, 0) <> ISNULL(M.R, 0)));

-- 5) Notas fiscais recebidas (até o corte)
;WITH A AS (
    SELECT SUM(ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0)) AS V
    FROM (SELECT EmpVinculada, DataMovto, ReferenteNotaFiscal, CodigoParceiro, ValorDebito, Integracao FROM MIG.Access_Movimento
          UNION ALL SELECT EmpVinculada, DataMovto, ReferenteNotaFiscal, CodigoParceiro, ValorDebito, Integracao FROM MIG.Access_ArquivoMorto) t
    WHERE LTRIM(RTRIM(ISNULL(t.ReferenteNotaFiscal, N''))) <> N'' AND ISNULL(t.Integracao, N'') = N'True'
      AND ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0) <> 0 AND ISNULL(TRY_CONVERT(INT, t.CodigoParceiro), 0) <> 1
      AND TRY_CONVERT(DATE, t.DataMovto) <= @CorteNF
      AND TRY_CONVERT(INT, t.EmpVinculada) IN (SELECT d.CODIGO_VINCULADA FROM MIG.DePara_Centro d WHERE d.ID_CENTRO_CUSTO IS NOT NULL))
INSERT @r SELECT N'notas fiscais: total migrado = Access', N'S',
       CASE WHEN (SELECT V FROM A) = (SELECT SUM(VALOR_EXATO) FROM FIN.Nota_Fiscal_Migrada) THEN N'S' ELSE N'N' END;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
