/*******************************************************************************
  Teste       : P44b - relação das notas fiscais recebidas (Nota_Fiscal_Migrada,
                fn_FIN_Nota_Fiscal_Linhas, FIN_Nota_Fiscal_Listar).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 13/12/2026 (v1.0). Roda no banco de ensaio SISTEMACMJ (Access
                de 12/12) depois de MIG.MIG_Nota_Fiscal_Processar e da tela
                ligada (sql/local/P44b_Habilitar_Notas_Fiscais_LOCAL.sql). Não
                muda nada (ROLLBACK no fim).
  Conferência : Orion (centro do Access 75), novembro/2026, com a relação do
                Access da Renata (Testes_SisCMJ/12-12-2026/Relação de notas
                fiscais.png): 27 linhas, total R$ 63.134,07.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @t TABLE (ORIGEM VARCHAR(10), ID_LANCAMENTO BIGINT, ID_PARCELA BIGINT, NUM_ACCESS INT, MOVIMENTO VARCHAR(20), DT_MOVIMENTO DATE, DT_VENCIMENTO DATE,
                  NOTA_FISCAL NVARCHAR(60), PARCELA NVARCHAR(10), PARCEIRO NVARCHAR(150), CENTRO NVARCHAR(100), EMPRESA NVARCHAR(150), VALOR DECIMAL(18,2), VALOR_EXATO DECIMAL(18,4));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 ORDER BY u.ID_USUARIO);
DECLARE @Orion INT = (SELECT TOP 1 ID_CENTRO_CUSTO FROM FIN.Nota_Fiscal_Migrada WHERE VINCULADA_ACCESS = 75);
DECLARE @Comum INT, @Erro NVARCHAR(400);

-- 0) Estrutura
INSERT @r SELECT N'tabela, função, procedure; tela FIN_NOTAS_FISCAIS = FIN-0012', N'1|1|1|FIN-0012',
       CAST((SELECT COUNT(*) FROM sys.tables WHERE object_id = OBJECT_ID(N'FIN.Nota_Fiscal_Migrada')) AS NVARCHAR(5)) + N'|'
       + CAST((SELECT COUNT(*) FROM sys.objects WHERE object_id = OBJECT_ID(N'FIN.fn_FIN_Nota_Fiscal_Linhas')) AS NVARCHAR(5)) + N'|'
       + CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id = OBJECT_ID(N'FIN.FIN_Nota_Fiscal_Listar')) AS NVARCHAR(5)) + N'|'
       + ISNULL((SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'FIN_NOTAS_FISCAIS'), N'');
INSERT @r SELECT N'tela com VER, EXPORTAR, IMPRIMIR e ENVIAR', N'4',
       CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
             WHERE i.CODIGO = 'FIN_NOTAS_FISCAIS' AND a.CODIGO IN ('VER', 'EXPORTAR', 'IMPRIMIR', 'ENVIAR')) AS NVARCHAR(5));

-- 1) Orion nov/2026 igual ao Access (só no banco do ensaio, com os dados de 12/12/2026; o LOCAL tem outra carga)
INSERT @t EXEC FIN.FIN_Nota_Fiscal_Listar @IdUsuario = @Geral, @IdCentro = @Orion, @DtDe = '20261101', @DtAte = '20261130';
IF DB_NAME() = N'SISTEMACMJ' INSERT @r SELECT N'Orion nov/2026: linhas e total iguais ao Access', N'27|63134.07',
       CAST((SELECT COUNT(*) FROM @t) AS NVARCHAR(5)) + N'|' + CONVERT(NVARCHAR(20), CAST((SELECT SUM(VALOR_EXATO) FROM @t) AS DECIMAL(18,2)));
INSERT @r SELECT N'Orion nov/2026: nota da Band Gran (mov. 310340) = 424, R$ 16.380,00', N'424|16380.00',
       ISNULL((SELECT NOTA_FISCAL + N'|' + CONVERT(NVARCHAR(20), VALOR) FROM @t WHERE NUM_ACCESS = 310340), N'(não veio)');
DELETE @t;
INSERT @t EXEC FIN.FIN_Nota_Fiscal_Listar @IdUsuario = @Geral, @IdEmpresa = NULL, @IdCentro = NULL, @DtDe = '20261101', @DtAte = '20261130';
INSERT @r SELECT N'todas as obras: soma = notas migradas de nov/2026', N'S',
       CASE WHEN (SELECT SUM(VALOR_EXATO) FROM @t) = (SELECT SUM(VALOR_EXATO) FROM FIN.Nota_Fiscal_Migrada WHERE DT_MOVIMENTO BETWEEN '20261101' AND '20261130') THEN N'S' ELSE N'N' END;

-- 2) Validações
BEGIN TRY EXEC FIN.FIN_Nota_Fiscal_Listar @IdUsuario = @Geral, @IdCentro = @Orion, @DtDe = '20261130', @DtAte = '20261101'; SET @Erro = N'(aceitou)'; END TRY
BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'período invertido recusa', N'A data inicial do período é depois da final.', @Erro;

BEGIN TRAN;
-- 3) Depois do corte vale o SisCMJ (lançamentos a pagar com documento, integrados)
DECLARE @Corte DATE = TRY_CONVERT(DATE, SIS.fn_SIS_Parametro('FIN_NF_MIGRADO_ATE'), 23);
DECLARE @De DATE = DATEADD(DAY, -60, @Corte);
UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), DATEADD(DAY, -30, @Corte), 23) WHERE CHAVE = 'FIN_NF_MIGRADO_ATE';
DECLARE @Esperado INT = (SELECT COUNT(*) FROM FIN.Lancamento l JOIN FIN.Parcela pa ON pa.ID_LANCAMENTO = l.ID_LANCAMENTO JOIN CAD.Pessoa pe ON pe.ID_PESSOA = l.ID_PESSOA
                         WHERE l.TIPO = 'P' AND l.ATIVO = 1 AND l.SITUACAO = 'ATIVO' AND pa.SITUACAO <> 'CANCELADA' AND l.ID_CENTRO_CUSTO IS NOT NULL
                           AND l.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL') AND LTRIM(RTRIM(l.DOCUMENTO)) <> N'' AND ISNULL(pe.CODIGO_ACCESS, 0) <> 1
                           AND l.DT_EMISSAO > DATEADD(DAY, -30, @Corte) AND l.DT_EMISSAO <= @Corte);
INSERT @r SELECT N'corte 30 dias antes: SisCMJ depois do corte, Access só até ele', CAST(@Esperado AS NVARCHAR(10)) + N'|0',
       CAST((SELECT COUNT(*) FROM FIN.fn_FIN_Nota_Fiscal_Linhas(NULL, NULL, DATEADD(DAY, -29, @Corte), @Corte) WHERE ORIGEM = 'SISTEMA') AS NVARCHAR(10)) + N'|'
       + CAST((SELECT COUNT(*) FROM FIN.fn_FIN_Nota_Fiscal_Linhas(NULL, NULL, DATEADD(DAY, -29, @Corte), @Corte) WHERE ORIGEM = 'ACCESS') AS NVARCHAR(10));
UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), @Corte, 23) WHERE CHAVE = 'FIN_NF_MIGRADO_ATE';

-- 4) Permissão
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL)
SELECT 'hml.p44b', N'Homologação P44b', p.ID_PERFIL FROM SIS.Perfil p WHERE p.NIVEL_ADMIN = 0 ORDER BY p.ID_PERFIL OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;
SET @Comum = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'hml.p44b');
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, v.ID_ITEM_ACAO, 'R' FROM SIS.vw_SIS_Permissao_Efetiva v WHERE v.ID_USUARIO = @Comum;
BEGIN TRY EXEC FIN.FIN_Nota_Fiscal_Listar @IdUsuario = @Comum, @IdCentro = @Orion; SET @Erro = N'(aceitou)'; END TRY
BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'sem VER em FIN_NOTAS_FISCAIS recusa', N'Você não tem permissão para ver a relação das notas fiscais.', @Erro;
BEGIN TRY EXEC FIN.FIN_Custo_Alvos_Listar @IdUsuario = @Comum, @Tela = 'FIN_NOTAS_FISCAIS'; SET @Erro = N'(aceitou)'; END TRY
BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'obras da tela sem VER recusa', N'Você não tem permissão para ver esta tela.', @Erro;
ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
