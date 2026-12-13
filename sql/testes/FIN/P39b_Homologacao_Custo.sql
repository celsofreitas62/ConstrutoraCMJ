/*******************************************************************************
  Teste       : P39b - custo por empresa/obra (fn_FIN_Custo_Linhas,
                FIN_Custo_Resumo, FIN_Custo_Listar analítico e sintético).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 13/12/2026 (v1.0; v1.1 em 13/12/2026, P44a1: "todas as empresas"
                só com as despesas, porque a tabela passou a ter receitas).
                Roda no SISTEMACMJ_LOCAL depois da migração
                (MIG.MIG_Custo_Processar). Não muda nada (ROLLBACK no fim).
  Conferência : Orion (centro do Access 75, "67 - Orion"), novembro/2026:
                "Anterior" igual ao do Access ao centavo (6.877.460,42, tela
                do Access de 13/12/2026).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @res TABLE (DT_DE DATE, DT_ATE DATE, ALVO NVARCHAR(200), ANTERIOR DECIMAL(18,2), PERIODO DECIMAL(18,2), TOTAL DECIMAL(18,2), QTD_LINHAS INT, MIGRADO_ATE VARCHAR(10));
DECLARE @an TABLE (ORIGEM VARCHAR(10), ID_LANCAMENTO BIGINT, NUM_ACCESS INT, DT_PAGAMENTO DATE, DT_MOVIMENTO DATE, DT_VENCIMENTO DATE, PARCEIRO NVARCHAR(150),
                   DOCUMENTO NVARCHAR(40), HISTORICO NVARCHAR(300), CENTRO NVARCHAR(100), EMPRESA NVARCHAR(150), CONTA_CODIGO VARCHAR(12), CONTA NVARCHAR(200),
                   GRUPO NVARCHAR(80), VALOR DECIMAL(18,2), ACUMULADO DECIMAL(18,2));
DECLARE @si TABLE (GRUPO_NUMERO SMALLINT, GRUPO NVARCHAR(80), SUBGRUPO_NUMERO SMALLINT, SUBGRUPO NVARCHAR(80), CONTA_CODIGO VARCHAR(12), CONTA NVARCHAR(200),
                   ANTERIOR DECIMAL(18,2), PERIODO DECIMAL(18,2), TOTAL DECIMAL(18,2), QTD_PERIODO INT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Orion INT = (SELECT TOP 1 ID_CENTRO_CUSTO FROM FIN.Custo_Linha_Migrada WHERE VINCULADA_ACCESS = 75);
DECLARE @Comum INT, @Erro NVARCHAR(400);

-- 0) Estrutura
INSERT @r SELECT N'tabela, função e 2 procedures; tela FIN_CUSTO = FIN-0011', N'1|1|2|FIN-0011',
       CAST((SELECT COUNT(*) FROM sys.tables WHERE object_id = OBJECT_ID(N'FIN.Custo_Linha_Migrada')) AS NVARCHAR(5)) + N'|'
       + CAST((SELECT COUNT(*) FROM sys.objects WHERE object_id = OBJECT_ID(N'FIN.fn_FIN_Custo_Linhas')) AS NVARCHAR(5)) + N'|'
       + CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id IN (OBJECT_ID(N'FIN.FIN_Custo_Resumo'), OBJECT_ID(N'FIN.FIN_Custo_Listar'))) AS NVARCHAR(5)) + N'|'
       + ISNULL((SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'FIN_CUSTO'), N'');
INSERT @r SELECT N'tela FIN_CUSTO com VER, EXPORTAR, IMPRIMIR e ENVIAR', N'4',
       CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
             WHERE i.CODIGO = 'FIN_CUSTO' AND a.CODIGO IN ('VER', 'EXPORTAR', 'IMPRIMIR', 'ENVIAR')) AS NVARCHAR(5));

-- 1) Orion, novembro/2026
INSERT @res EXEC FIN.FIN_Custo_Resumo @IdUsuario = @Geral, @IdCentro = @Orion, @DtDe = '20261101', @DtAte = '20261130';
INSERT @r SELECT N'Orion nov/2026: Anterior igual ao Access (6.877.460,42)', N'6877460.42', (SELECT CAST(ANTERIOR AS NVARCHAR(30)) FROM @res);
INSERT @r SELECT N'Total = Anterior + No período', N'S', (SELECT CASE WHEN TOTAL = ANTERIOR + PERIODO THEN N'S' ELSE N'N' END FROM @res);
INSERT @an EXEC FIN.FIN_Custo_Listar @IdUsuario = @Geral, @IdCentro = @Orion, @DtDe = '20261101', @DtAte = '20261130', @Visao = 'ANALITICO';
INSERT @r SELECT N'analítico: linhas = QTD e último acumulado = Total', N'S|S',
       CASE WHEN (SELECT COUNT(*) FROM @an) = (SELECT QTD_LINHAS FROM @res) THEN N'S' ELSE N'N' END + N'|'
       + CASE WHEN (SELECT TOP 1 ACUMULADO FROM @an ORDER BY ACUMULADO DESC) = (SELECT TOTAL FROM @res) OR NOT EXISTS (SELECT 1 FROM @an) THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'analítico: soma do período = No período', N'S',
       CASE WHEN ISNULL((SELECT SUM(VALOR) FROM @an), 0) = (SELECT PERIODO FROM @res) THEN N'S' ELSE N'N' END;
INSERT @si EXEC FIN.FIN_Custo_Listar @IdUsuario = @Geral, @IdCentro = @Orion, @DtDe = '20261101', @DtAte = '20261130', @Visao = 'SINTETICO';
INSERT @r SELECT N'sintético: somas iguais ao quadro (anterior|período|total)', N'S|S|S',
       CASE WHEN (SELECT SUM(ANTERIOR) FROM @si) = (SELECT ANTERIOR FROM @res) THEN N'S' ELSE N'N' END + N'|'
       + CASE WHEN (SELECT SUM(PERIODO) FROM @si) = (SELECT PERIODO FROM @res) THEN N'S' ELSE N'N' END + N'|'
       + CASE WHEN (SELECT SUM(TOTAL) FROM @si) = (SELECT TOTAL FROM @res) THEN N'S' ELSE N'N' END;
DELETE @res;
INSERT @res EXEC FIN.FIN_Custo_Resumo @IdUsuario = @Geral, @IdEmpresa = NULL, @IdCentro = NULL, @DtDe = '20261101', @DtAte = '20261130';
INSERT @r SELECT N'todas as empresas: total = soma de todas as linhas migradas até 30/11', N'S',
       CASE WHEN (SELECT TOTAL FROM @res) = (SELECT SUM(VALOR) FROM FIN.Custo_Linha_Migrada WHERE NATUREZA = 'D' AND (TIPO_LINHA = 'SALDO_INICIAL' OR DT_PAGAMENTO <= '20261130')) THEN N'S' ELSE N'N' END;

-- 2) Validações
BEGIN TRY EXEC FIN.FIN_Custo_Resumo @IdUsuario = @Geral, @IdCentro = @Orion, @DtDe = '20261130', @DtAte = '20261101'; SET @Erro = N'(aceitou)'; END TRY
BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'período invertido recusa', N'A data inicial do período é depois da final.', @Erro;

BEGIN TRAN;
-- 3) Depois do corte vale o SisCMJ: baixa nova entra; antes do corte, não
DECLARE @Corte DATE = TRY_CONVERT(DATE, SIS.fn_SIS_Parametro('FIN_CUSTO_MIGRADO_ATE'), 23);
DECLARE @Antes DECIMAL(18,2), @Depois DECIMAL(18,2);
SELECT @Antes = SUM(VALOR) FROM FIN.fn_FIN_Custo_Linhas(NULL, @Orion, '20991231');
UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), DATEADD(DAY, -40, @Corte), 23) WHERE CHAVE = 'FIN_CUSTO_MIGRADO_ATE';
INSERT @r SELECT N'corte 40 dias antes: Access até o corte + SisCMJ depois', N'S',
       CASE WHEN EXISTS (SELECT 1 FROM FIN.fn_FIN_Custo_Linhas(NULL, @Orion, '20991231') WHERE ORIGEM = 'SISTEMA')
             AND NOT EXISTS (SELECT 1 FROM FIN.fn_FIN_Custo_Linhas(NULL, @Orion, '20991231') WHERE ORIGEM = 'ACCESS' AND DT_PAGAMENTO > DATEADD(DAY, -40, @Corte))
            THEN N'S' ELSE N'N' END;
UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'FIN_CUSTO_MIGRADO_ATE';
INSERT @r SELECT N'parâmetro vazio: só o SisCMJ', N'0', CAST((SELECT COUNT(*) FROM FIN.fn_FIN_Custo_Linhas(NULL, @Orion, '20991231') WHERE ORIGEM = 'ACCESS') AS NVARCHAR(10));

-- 4) Permissão
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL)
SELECT 'hml.p39b', N'Homologação P39b', p.ID_PERFIL FROM SIS.Perfil p WHERE p.NIVEL_ADMIN = 0 ORDER BY p.ID_PERFIL OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;
SET @Comum = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'hml.p39b');
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, v.ID_ITEM_ACAO, 'R' FROM SIS.vw_SIS_Permissao_Efetiva v WHERE v.ID_USUARIO = @Comum;
BEGIN TRY EXEC FIN.FIN_Custo_Listar @IdUsuario = @Comum, @IdCentro = @Orion; SET @Erro = N'(aceitou)'; END TRY
BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'sem VER em FIN_CUSTO recusa', N'Você não tem permissão para ver o custo por empresa/obra.', @Erro;
ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
