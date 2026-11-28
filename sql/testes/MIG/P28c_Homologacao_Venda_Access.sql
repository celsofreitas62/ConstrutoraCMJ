/*******************************************************************************
  Teste       : P28c - referência da venda do Access nos lançamentos migrados
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 28/11/2026 (v1.0). Roda no SISTEMACMJ_LOCAL depois da migração
                (sql/local/03c2b_Migracao_Movimento_LOCAL.sql). Só leitura.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @Id BIGINT, @IdUsuario INT = (SELECT TOP 1 ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'celso');
DECLARE @o TABLE (VENDA_ACCESS NVARCHAR(1000));

INSERT @r SELECT N'tabela FIN.Lancamento_Venda_Access existe', N'U', ISNULL(CONVERT(NVARCHAR(2), (SELECT type FROM sys.objects WHERE object_id = OBJECT_ID(N'FIN.Lancamento_Venda_Access'))), N'-');
INSERT @r SELECT N'toda parcela de venda migrada tem a referência', N'0',
       CAST((SELECT COUNT(*) FROM MIG.DePara_Venda d WHERE NOT EXISTS (SELECT 1 FROM FIN.Lancamento_Venda_Access r WHERE r.ID_LANCAMENTO = d.ID_LANCAMENTO)) AS NVARCHAR(10));
INSERT @r SELECT N'referência só em lançamento a receber da migração', N'0',
       CAST((SELECT COUNT(*) FROM FIN.Lancamento_Venda_Access r INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = r.ID_LANCAMENTO WHERE l.ORIGEM <> 'MIGRACAO' OR l.TIPO <> 'R') AS NVARCHAR(10));
INSERT @r SELECT N'nº do Access igual ao do lançamento', N'0',
       CAST((SELECT COUNT(*) FROM FIN.Lancamento_Venda_Access r INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = r.ID_LANCAMENTO WHERE ISNULL(l.CODIGO_ACCESS, -1) <> r.CODIGO_ACCESS) AS NVARCHAR(10));
INSERT @r SELECT N'vínculo da parcela (LinkVenda) preenchido e sem repetir', N'0|0', CAST((SELECT COUNT(*) FROM FIN.Lancamento_Venda_Access WHERE LINK_VENDA <= 0) AS NVARCHAR(10))
       + N'|' + CAST((SELECT COUNT(*) FROM (SELECT LINK_VENDA FROM FIN.Lancamento_Venda_Access GROUP BY LINK_VENDA HAVING COUNT(*) > 1) x) AS NVARCHAR(10));
INSERT @r SELECT N'contrato preenchido (imóvel:cliente)', N'0', CAST((SELECT COUNT(*) FROM FIN.Lancamento_Venda_Access WHERE CONTRATO NOT LIKE '%:%') AS NVARCHAR(10));
INSERT @r SELECT N'imóvel com nome do Access', N'0', CAST((SELECT COUNT(*) FROM FIN.Lancamento_Venda_Access WHERE COD_IMOVEL IS NOT NULL AND IMOVEL = N'') AS NVARCHAR(10));
INSERT @r SELECT N'cliente com nome do Access', N'0', CAST((SELECT COUNT(*) FROM FIN.Lancamento_Venda_Access WHERE COD_CLIENTE IS NOT NULL AND CLIENTE = N'') AS NVARCHAR(10));
INSERT @r SELECT N'obra com nome do Access', N'0', CAST((SELECT COUNT(*) FROM FIN.Lancamento_Venda_Access WHERE COD_OBRA <> N'' AND OBRA = N'') AS NVARCHAR(10));
INSERT @r SELECT N'contrato com um só imóvel e um só cliente', N'0',
       CAST((SELECT COUNT(*) FROM (SELECT CONTRATO FROM FIN.Lancamento_Venda_Access GROUP BY CONTRATO HAVING COUNT(DISTINCT COD_IMOVEL) > 1 OR COUNT(DISTINCT COD_CLIENTE) > 1) x) AS NVARCHAR(10));
INSERT @r SELECT N'cliente do contrato = parceiro do lançamento (mesma pessoa)', N'0',
       CAST((SELECT COUNT(*) FROM (SELECT r.CONTRATO FROM FIN.Lancamento_Venda_Access r INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = r.ID_LANCAMENTO GROUP BY r.CONTRATO HAVING COUNT(DISTINCT l.ID_PESSOA) > 1) x) AS NVARCHAR(10));
INSERT @r SELECT N'venda 14662 (Orival, abatimento) tem referência', N'S', CASE WHEN EXISTS (SELECT 1 FROM FIN.Lancamento_Venda_Access WHERE LINK_VENDA = 14662) THEN N'S' ELSE N'N' END;

SELECT TOP (1) @Id = ID_LANCAMENTO FROM FIN.Lancamento_Venda_Access WHERE IMOVEL <> N'' AND CLIENTE <> N'' ORDER BY ID_LANCAMENTO;
INSERT @r SELECT N'ficha do lançamento mostra a venda (VENDA_ACCESS)', N'S',
       CASE WHEN (SELECT CONTRATO + N' · ' + IMOVEL FROM FIN.Lancamento_Venda_Access WHERE ID_LANCAMENTO = @Id) IS NOT NULL
             AND EXISTS (SELECT 1 FROM sys.dm_exec_describe_first_result_set(N'EXEC FIN.FIN_Lancamento_Obter @IdUsuario = 1, @IdLancamento = 1', NULL, 0) WHERE name = 'VENDA_ACCESS')
            THEN N'S' ELSE N'N' END;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
-- amostra para conferir à vista
SELECT TOP (5) r.ID_LANCAMENTO, r.LINK_VENDA, r.CONTRATO, r.DOCUMENTO, r.IMOVEL, r.OBRA, r.CLIENTE FROM FIN.Lancamento_Venda_Access r ORDER BY r.LINK_VENDA DESC, r.ID_LANCAMENTO;
-- contratos e parcelas
SELECT COUNT(DISTINCT CONTRATO) AS CONTRATOS, COUNT(*) AS PARCELAS FROM FIN.Lancamento_Venda_Access;
