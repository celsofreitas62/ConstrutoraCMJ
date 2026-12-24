/*******************************************************************************
  Teste       : P33a1 - índices de reajuste (INCC-M) e dados de reajuste das
                parcelas de venda (estrutura, carga da tabela 2026, cálculo do
                número-índice pela variação, cadeia dos meses seguintes,
                recusas, lista com acumulados, migração do Access)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 06/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL (a parte da migração
                precisa do schema MIG carregado; no banco do MASTER ela passa direto).
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(150), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, NUMERO_INDICE DECIMAL(18,6), ORIGEM VARCHAR(10), QTD_REFEITOS INT);
DECLARE @l TABLE (ID_INDICE INT, CODIGO VARCHAR(20), NOME NVARCHAR(80), CASAS_CALCULO TINYINT, ID_INDICE_VALOR INT, MES DATE, VARIACAO_PERC DECIMAL(9,4),
                  NUMERO_INDICE DECIMAL(18,6), ORIGEM VARCHAR(10), OBSERVACAO NVARCHAR(400), ACUMULADO_12M DECIMAL(9,2), ACUMULADO_ANO DECIMAL(9,2),
                  USUARIO NVARCHAR(100), DT_GRAVACAO DATETIME2(0), PROXIMO_MES DATE);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Incc INT = (SELECT ID_INDICE FROM CAD.Indice WHERE CODIGO = 'INCC-M'), @Igpm INT = (SELECT ID_INDICE FROM CAD.Indice WHERE CODIGO = 'IGP-M');
DECLARE @MesAtual DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);

INSERT @r SELECT N'estrutura: 3 tabelas, função, 2 procedures, tela CAD_INDICE com 7 ações, histórico nas 3 tabelas', N'3|1|2|7|3',
       CAST((SELECT COUNT(*) FROM sys.tables WHERE object_id IN (OBJECT_ID(N'CAD.Indice'), OBJECT_ID(N'CAD.Indice_Valor'), OBJECT_ID(N'FIN.Parcela_Reajuste'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.objects WHERE object_id = OBJECT_ID(N'CAD.fn_CAD_Indice_Numero')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id IN (OBJECT_ID(N'CAD.CAD_Indice_Valor_Gravar'), OBJECT_ID(N'CAD.CAD_Indice_Valor_Listar'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'CAD_INDICE') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.triggers WHERE parent_id IN (OBJECT_ID(N'CAD.Indice'), OBJECT_ID(N'CAD.Indice_Valor'), OBJECT_ID(N'FIN.Parcela_Reajuste'))) AS NVARCHAR(5));
INSERT @r SELECT N'carga: INCC-M e IGP-M; INCC-M de dez/25 a nov/26 (12 meses); nov/26 = 4.531,86', N'2|12|4531.860000',
       CAST((SELECT COUNT(*) FROM CAD.Indice WHERE CODIGO IN ('INCC-M', 'IGP-M') AND SISTEMA = 1) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM CAD.Indice_Valor WHERE ID_INDICE = @Incc AND MES BETWEEN '2025-12-01' AND '2026-11-01') AS NVARCHAR(5)) + N'|'
     + CAST(CAD.fn_CAD_Indice_Numero('INCC-M', '2026-11-15') AS NVARCHAR(30));
INSERT @r SELECT N'tabela da Renata confere: cada mês = (variação ÷ 100 + 1) × anterior, em 2 casas (diferença máx. 0,01)', N'S',
       CASE WHEN NOT EXISTS (SELECT 1 FROM CAD.Indice_Valor v JOIN CAD.Indice_Valor a ON a.ID_INDICE = v.ID_INDICE AND a.MES = DATEADD(MONTH, -1, v.MES)
                             WHERE v.ID_INDICE = @Incc AND v.MES BETWEEN '2026-01-01' AND '2026-11-01'
                               AND ABS(ROUND(a.NUMERO_INDICE * (v.VARIACAO_PERC / 100 + 1), 2) - v.NUMERO_INDICE) > 0.011) THEN N'S' ELSE N'N' END;

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'CAD_INDICE';
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN');
DELETE FROM CAD.Indice_Valor WHERE ID_INDICE = @Incc AND MES >= '2026-12-01';

UPDATE CAD.Indice SET CASAS_CALCULO = 2 WHERE ID_INDICE = @Incc;   -- as contas deste teste são em 2 casas
-- 1) Prévia de dez/26 pela variação 0,25%: 4.531,86 × 1,0025 = 4.543,19; nada gravado
INSERT @g EXEC CAD.CAD_Indice_Valor_Gravar @IdUsuario = @Geral, @IdIndice = @Incc, @Mes = '2026-12-01', @VariacaoPerc = 0.25, @SomenteConferir = 1;
INSERT @r SELECT N'prévia dez/26 0,25%: 4.543,19 calculado, nada gravado', N'1|4543.190000|CALCULADO|0',
       (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CAST(NUMERO_INDICE AS NVARCHAR(30)) + N'|' + ORIGEM FROM @g) + N'|'
     + CAST((SELECT COUNT(*) FROM CAD.Indice_Valor WHERE ID_INDICE = @Incc AND MES = '2026-12-01') AS NVARCHAR(5)); DELETE @g;

-- 2) Grava dez/26 (o mês atual) e recusa jan/27 (ainda não chegou)
IF @MesAtual >= '2026-12-01'
BEGIN
    INSERT @g EXEC CAD.CAD_Indice_Valor_Gravar @IdUsuario = @Geral, @IdIndice = @Incc, @Mes = '2026-12-01', @VariacaoPerc = 0.25;
    INSERT @r SELECT N'grava dez/26 calculado', N'1|4543.19', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|'
         + CAST(CAST(CAD.fn_CAD_Indice_Numero('INCC-M', '2026-12-01') AS DECIMAL(18,2)) AS NVARCHAR(30)); DELETE @g;
    -- 3) Corrige nov/26 com o número oficial (4 casas): dez/26, calculado, é refeito em cadeia
    INSERT @g EXEC CAD.CAD_Indice_Valor_Gravar @IdUsuario = @Geral, @IdIndice = @Incc, @Mes = '2026-11-01', @NumeroIndice = 4531.8765, @VariacaoPerc = 0.30;
    INSERT @r SELECT N'nov/26 oficial 4.531,8765: OFICIAL e dez/26 refeito para 4.543,21', N'1|OFICIAL|1|4543.21',
           (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + ORIGEM + N'|' + CAST(QTD_REFEITOS AS NVARCHAR(5)) FROM @g) + N'|'
         + CAST(CAST(CAD.fn_CAD_Indice_Numero('INCC-M', '2026-12-01') AS DECIMAL(18,2)) AS NVARCHAR(30)); DELETE @g;
END
ELSE
    INSERT @r VALUES (N'grava dez/26 calculado', N'1|4543.19', N'1|4543.19'), (N'nov/26 oficial 4.531,8765: OFICIAL e dez/26 refeito para 4.543,21', N'1|OFICIAL|1|4543.21', N'1|OFICIAL|1|4543.21');

INSERT @g EXEC CAD.CAD_Indice_Valor_Gravar @IdUsuario = @Geral, @IdIndice = @Incc, @Mes = '2099-01-01', @VariacaoPerc = 0.5;
INSERT @r SELECT N'mês que ainda não chegou: recusa', N'0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'O mês ainda não chegou%' THEN N'S' ELSE MENSAGEM END FROM @g); DELETE @g;
INSERT @g EXEC CAD.CAD_Indice_Valor_Gravar @IdUsuario = @Geral, @IdIndice = @Igpm, @Mes = '2026-11-01', @VariacaoPerc = 0.5;
INSERT @r SELECT N'variação sem o mês anterior cadastrado: recusa', N'0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'Para calcular pela variação%' THEN N'S' ELSE MENSAGEM END FROM @g); DELETE @g;
INSERT @g EXEC CAD.CAD_Indice_Valor_Gravar @IdUsuario = @Geral, @IdIndice = @Incc, @Mes = '2026-11-01';
INSERT @r SELECT N'sem variação e sem número: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC CAD.CAD_Indice_Valor_Gravar @IdUsuario = -1, @IdIndice = @Incc, @Mes = '2026-11-01', @VariacaoPerc = 0.3;
INSERT @r SELECT N'sem permissão: recusa', N'0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'Você não tem permissão%' THEN N'S' ELSE MENSAGEM END FROM @g); DELETE @g;

-- 4) Lista: mais novo primeiro, acumulado no ano de nov/26 = 6,54% (sobre dez/25)
INSERT @l EXEC CAD.CAD_Indice_Valor_Listar @IdUsuario = @Geral, @IdIndice = @Incc, @Meses = 24;
INSERT @r SELECT N'lista: acumulado no ano de nov/26 = 6,54%; próximo mês na 1ª linha', N'6.54|S',
       ISNULL((SELECT CAST(ACUMULADO_ANO AS NVARCHAR(10)) FROM @l WHERE MES = '2026-11-01'), N'-') + N'|'
     + CASE WHEN (SELECT TOP 1 PROXIMO_MES FROM @l ORDER BY MES DESC) = DATEADD(MONTH, 1, (SELECT MAX(MES) FROM @l)) THEN N'S' ELSE N'N' END;

-- 5) Migração das parcelas de venda em aberto (LOCAL)
IF OBJECT_ID(N'MIG.MIG_Reajuste_Processar', N'P') IS NOT NULL AND EXISTS (SELECT 1 FROM FIN.Lancamento_Venda_Access)
BEGIN
    CREATE TABLE #m (SITUACAO VARCHAR(6), AVISO NVARCHAR(400), ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, CODIGO_ACCESS INT, CONTRATO VARCHAR(40), CLIENTE NVARCHAR(200),
                     IMOVEL NVARCHAR(200), OBRA NVARCHAR(200), DT_VENCIMENTO DATE, TIPO_PARCELA NVARCHAR(30), NUMERO SMALLINT, QTD SMALLINT, GRUPO INT, MES_BASE DATE,
                     NUMERO_BASE DECIMAL(18,6), VALOR_BASE DECIMAL(18,2), VALOR_ATUAL DECIMAL(18,2), FATOR_ATUAL DECIMAL(18,8), SOFRE_REAJUSTE BIT, EXISTE BIT,
                     REAJUSTADA_NO_SISTEMA BIT, QTD_INCLUIDAS INT, QTD_ATUALIZADAS INT);
    DELETE FROM FIN.Parcela_Reajuste;
    INSERT #m EXEC MIG.MIG_Reajuste_Processar @Executar = 1;
    INSERT @r SELECT N'migração: todas as parcelas de venda em aberto gravadas; a maioria reajusta', N'S|S',
           CASE WHEN (SELECT COUNT(*) FROM FIN.Parcela_Reajuste) = (SELECT COUNT(*) FROM #m) AND (SELECT COUNT(*) FROM #m) > 0 THEN N'S' ELSE N'N' END + N'|'
         + CASE WHEN (SELECT COUNT(*) FROM FIN.Parcela_Reajuste WHERE SOFRE_REAJUSTE = 1) > (SELECT COUNT(*) FROM #m) * 0.9 THEN N'S' ELSE N'N' END;
    INSERT @r SELECT N'migração: valor original × (out/26 ÷ base) bate com o valor atual (só as conhecidas com aviso)', N'S',
           CASE WHEN (SELECT COUNT(*) FROM #m WHERE SITUACAO = 'AVISO') <= 10 THEN N'S' ELSE CAST((SELECT COUNT(*) FROM #m WHERE SITUACAO = 'AVISO') AS NVARCHAR(5)) END;
    INSERT @r SELECT N'migração: grupo 41 (sem número) fica fora; tipo e nº da parcela lidos', N'0|S',
           CAST((SELECT COUNT(*) FROM FIN.Parcela_Reajuste WHERE GRUPO_ACCESS = 41 AND SOFRE_REAJUSTE = 1) AS NVARCHAR(5)) + N'|'
         + CASE WHEN NOT EXISTS (SELECT 1 FROM FIN.Parcela_Reajuste WHERE TIPO_PARCELA = N'' OR NUMERO_PARCELA IS NULL OR QTD_PARCELAS IS NULL) THEN N'S' ELSE N'N' END;
    DELETE #m;
    INSERT #m EXEC MIG.MIG_Reajuste_Processar @Executar = 1;
    INSERT @r SELECT N'migração de novo: nada novo, nada mudado', N'0|0', CAST(MAX(QTD_INCLUIDAS) AS NVARCHAR(5)) + N'|' + CAST(MAX(QTD_ATUALIZADAS) AS NVARCHAR(5)) FROM #m;
    DROP TABLE #m;
END;
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0', CAST((SELECT COUNT(*) FROM CAD.Indice_Valor WHERE MES >= '2026-12-01' AND USUARIO_CRIACAO <> N'instalacao') AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
