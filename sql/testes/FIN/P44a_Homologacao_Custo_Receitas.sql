/*******************************************************************************
  Teste       : P44a1 - custo por plano com receitas e saldo (P45): receitas,
                permuta e valor exato em FIN.Custo_Linha_Migrada e na
                fn_FIN_Custo_Linhas.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 13/12/2026 (v1.0). Roda no banco de ensaio SISTEMACMJ (Access
                de 12/12) depois da migração (MIG.MIG_Custo_Processar); no LOCAL
                o Access é mais antigo e o período de novembro não bate.
                Não muda nada (ROLLBACK no fim).
  Conferência : Orion (centro do Access 75, "67 - Orion"), novembro/2026, com
                a tela do Access "Relatório Custos Empresa" da Renata
                (Testes_SisCMJ/12-12-2026/Custo empresa por plano de conta.png):
                Receitas 9.447.244,65 / 207.984,15 / 9.655.228,80;
                Despesas 6.877.460,42 / 291.606,06 / 7.169.066,48;
                Saldo    2.569.784,22 / -83.621,91 / 2.486.162,31.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @Orion INT = (SELECT TOP 1 ID_CENTRO_CUSTO FROM FIN.Custo_Linha_Migrada WHERE VINCULADA_ACCESS = 75);
DECLARE @I DATE = '20261101', @F DATE = '20261130';
DECLARE @q TABLE (NATUREZA CHAR(1), ACUM DECIMAL(18,4), PER DECIMAL(18,4));

-- 0) Estrutura
INSERT @r SELECT N'colunas NATUREZA, PERMUTA e VALOR_EXATO; parâmetro de permuta', N'1|1|1|1',
       CAST(CASE WHEN COL_LENGTH(N'FIN.Custo_Linha_Migrada', N'NATUREZA') IS NULL THEN 0 ELSE 1 END AS NVARCHAR(1)) + N'|'
       + CAST(CASE WHEN COL_LENGTH(N'FIN.Custo_Linha_Migrada', N'PERMUTA') IS NULL THEN 0 ELSE 1 END AS NVARCHAR(1)) + N'|'
       + CAST(CASE WHEN COL_LENGTH(N'FIN.Custo_Linha_Migrada', N'VALOR_EXATO') IS NULL THEN 0 ELSE 1 END AS NVARCHAR(1)) + N'|'
       + CAST((SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE = 'FIN_CUSTO_PERMUTA_CONTAS') AS NVARCHAR(5));

-- 1) Orion nov/2026 igual ao Access (só no banco do ensaio, com os dados de 12/12/2026; o LOCAL tem outra carga) (somando com 4 casas, como o Access)
INSERT @q
SELECT x.NATUREZA,
       SUM(CASE WHEN x.TIPO_LINHA = 'SALDO_INICIAL' OR x.DT_PAGAMENTO < @I THEN x.VALOR_EXATO ELSE 0 END),
       SUM(CASE WHEN x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @I THEN x.VALOR_EXATO ELSE 0 END)
FROM FIN.fn_FIN_Custo_Linhas(NULL, @Orion, @F) x
GROUP BY x.NATUREZA;
IF DB_NAME() = N'SISTEMACMJ' INSERT @r SELECT N'Orion nov/2026: receitas (acumulada|período|total)', N'9447244.65|207984.15|9655228.80',
       (SELECT CONVERT(NVARCHAR(20), CAST(ACUM AS DECIMAL(18,2))) + N'|' + CONVERT(NVARCHAR(20), CAST(PER AS DECIMAL(18,2))) + N'|'
               + CONVERT(NVARCHAR(20), CAST(ACUM + PER AS DECIMAL(18,2))) FROM @q WHERE NATUREZA = 'R');
IF DB_NAME() = N'SISTEMACMJ' INSERT @r SELECT N'Orion nov/2026: despesas (acumulada|período|total)', N'6877460.42|291606.06|7169066.48',
       (SELECT CONVERT(NVARCHAR(20), CAST(ACUM AS DECIMAL(18,2))) + N'|' + CONVERT(NVARCHAR(20), CAST(PER AS DECIMAL(18,2))) + N'|'
               + CONVERT(NVARCHAR(20), CAST(ACUM + PER AS DECIMAL(18,2))) FROM @q WHERE NATUREZA = 'D');
IF DB_NAME() = N'SISTEMACMJ' INSERT @r SELECT N'Orion nov/2026: saldo (acumulado|período|total)', N'2569784.22|-83621.91|2486162.31',
       CONVERT(NVARCHAR(20), CAST((SELECT ACUM FROM @q WHERE NATUREZA = 'R') - (SELECT ACUM FROM @q WHERE NATUREZA = 'D') AS DECIMAL(18,2))) + N'|'
       + CONVERT(NVARCHAR(20), CAST((SELECT PER FROM @q WHERE NATUREZA = 'R') - (SELECT PER FROM @q WHERE NATUREZA = 'D') AS DECIMAL(18,2))) + N'|'
       + CONVERT(NVARCHAR(20), CAST((SELECT ACUM + PER FROM @q WHERE NATUREZA = 'R') - (SELECT ACUM + PER FROM @q WHERE NATUREZA = 'D') AS DECIMAL(18,2)));

-- 2) Regras da migração
INSERT @r SELECT N'linhas do Access: VALOR = VALOR_EXATO arredondado', N'0',
       CAST((SELECT COUNT(*) FROM FIN.Custo_Linha_Migrada WHERE VALOR <> CAST(ROUND(ISNULL(VALOR_EXATO, VALOR), 2) AS DECIMAL(18,2))) AS NVARCHAR(10));
INSERT @r SELECT N'permuta só nas naturezas certas (D com D, R com R) no Access', N'0',
       CAST((SELECT COUNT(*) FROM FIN.Custo_Linha_Migrada WHERE PERMUTA <> '' AND PERMUTA <> NATUREZA AND TIPO_LINHA = 'MOVIMENTO'
             AND NOT EXISTS (SELECT 1 FROM FIN.Custo_Linha_Migrada y WHERE y.NUM_ACCESS = Custo_Linha_Migrada.NUM_ACCESS AND y.NATUREZA = y.PERMUTA)) AS NVARCHAR(10));
INSERT @r SELECT N'P39 continua só com despesas (Resumo/Listar filtram D)', N'S',
       CASE WHEN EXISTS (SELECT 1 FROM sys.sql_modules WHERE object_id = OBJECT_ID(N'FIN.FIN_Custo_Resumo') AND definition LIKE N'%NATUREZA = ''D''%')
             AND EXISTS (SELECT 1 FROM sys.sql_modules WHERE object_id = OBJECT_ID(N'FIN.FIN_Custo_Listar') AND definition LIKE N'%NATUREZA = ''D''%')
            THEN N'S' ELSE N'N' END;

BEGIN TRAN;
-- 3) Depois do corte: receitas do SisCMJ e permuta pelo parâmetro
DECLARE @Corte DATE = TRY_CONVERT(DATE, SIS.fn_SIS_Parametro('FIN_CUSTO_MIGRADO_ATE'), 23);
UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'FIN_CUSTO_MIGRADO_ATE';
DECLARE @SisR INT = (SELECT COUNT(*) FROM FIN.fn_FIN_Custo_Linhas(NULL, NULL, '20991231') WHERE ORIGEM = 'SISTEMA' AND NATUREZA = 'R');
DECLARE @BaixasR INT = (SELECT COUNT(*) FROM FIN.Baixa b JOIN FIN.Parcela pa ON pa.ID_PARCELA = b.ID_PARCELA JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = pa.ID_LANCAMENTO
                        WHERE l.TIPO = 'R' AND l.ID_CENTRO_CUSTO IS NOT NULL AND l.INTEGRACAO <> 'SO_CONTABIL');
INSERT @r SELECT N'SisCMJ: toda baixa a receber com centro (fora só contábil) é receita', CAST(@BaixasR AS NVARCHAR(10)), CAST(@SisR AS NVARCHAR(10));
UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'FIN_CUSTO_PERMUTA_CONTAS';
INSERT @r SELECT N'parâmetro de permuta vazio: nenhuma linha do SisCMJ é permuta', N'0',
       CAST((SELECT COUNT(*) FROM FIN.fn_FIN_Custo_Linhas(NULL, NULL, '20991231') WHERE ORIGEM = 'SISTEMA' AND PERMUTA <> '') AS NVARCHAR(10));
UPDATE SIS.Parametro SET VALOR = N'00;20.1.02' WHERE CHAVE = 'FIN_CUSTO_PERMUTA_CONTAS';
INSERT @r SELECT N'permuta 00;20.1.02: grupo 00 = D e conta 20.1.02 = R (SisCMJ)', N'S',
       CASE WHEN NOT EXISTS (SELECT 1 FROM FIN.fn_FIN_Custo_Linhas(NULL, NULL, '20991231') x
                             LEFT JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = x.ID_PLANO_CONTA
                             WHERE x.ORIGEM = 'SISTEMA'
                               AND x.PERMUTA <> CASE WHEN v.CODIGO LIKE '00.%' THEN 'D' WHEN v.CODIGO = '20.1.02' THEN 'R' ELSE '' END)
            THEN N'S' ELSE N'N' END;
UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), @Corte, 23) WHERE CHAVE = 'FIN_CUSTO_MIGRADO_ATE';
ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
