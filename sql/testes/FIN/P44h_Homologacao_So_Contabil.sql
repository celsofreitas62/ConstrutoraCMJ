/*******************************************************************************
  Teste       : P44h - achado 01 da Renata (14/12/2026): lançamentos "só
                contábil" fora das listas de contas a pagar/receber e da
                movimentação do parceiro (FIN_Lancamento_Listar v1.4,
                FIN_Parceiro_Movimento_Resumo v1.1, FIN_LISTA_OCULTA_SO_CONTABIL).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 14/12/2026 (v1.0). Roda no LOCAL ou no ensaio (precisa de
                lançamentos só contábil da migração). Não muda nada (ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DROP TABLE IF EXISTS #lst;
CREATE TABLE #lst (C01 NVARCHAR(MAX), C02 NVARCHAR(MAX), C03 NVARCHAR(MAX), C04 NVARCHAR(MAX), C05 NVARCHAR(MAX), C06 NVARCHAR(MAX), C07 NVARCHAR(MAX),
                   C08 NVARCHAR(MAX), C09 NVARCHAR(MAX), SITUACAO NVARCHAR(MAX), C11 NVARCHAR(MAX), C12 NVARCHAR(MAX), C13 NVARCHAR(MAX), C14 NVARCHAR(MAX),
                   C15 NVARCHAR(MAX), C16 NVARCHAR(MAX), C17 NVARCHAR(MAX), C18 NVARCHAR(MAX), C19 NVARCHAR(MAX), C20 NVARCHAR(MAX), C21 NVARCHAR(MAX),
                   C22 NVARCHAR(MAX), C23 NVARCHAR(MAX), C24 NVARCHAR(MAX), C25 NVARCHAR(MAX), C26 NVARCHAR(MAX), C27 NVARCHAR(MAX), C28 NVARCHAR(MAX),
                   C29 NVARCHAR(MAX), C30 NVARCHAR(MAX), TOTAL_LINHAS NVARCHAR(MAX), C32 NVARCHAR(MAX), C33 NVARCHAR(MAX), C34 NVARCHAR(MAX),
                   QTD_PENDENCIAS NVARCHAR(MAX), PENDENCIAS NVARCHAR(MAX), PENDENCIA_BLOQUEIA NVARCHAR(MAX), PENDENCIA_ATRASADA NVARCHAR(MAX), INTEGRACAO NVARCHAR(MAX), BOLETO NVARCHAR(MAX));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 ORDER BY u.ID_USUARIO);
-- um cliente com recebimento só contábil e também recebimento normal
DECLARE @Cli INT = (SELECT TOP 1 l.ID_PESSOA FROM FIN.Lancamento l
                    WHERE l.TIPO = 'R' AND l.INTEGRACAO = 'SO_CONTABIL' AND l.DT_EXCLUSAO IS NULL AND l.ID_PESSOA IS NOT NULL
                      AND EXISTS (SELECT 1 FROM FIN.Lancamento x WHERE x.ID_PESSOA = l.ID_PESSOA AND x.TIPO = 'R' AND x.INTEGRACAO <> 'SO_CONTABIL' AND x.DT_EXCLUSAO IS NULL)
                    ORDER BY l.ID_LANCAMENTO DESC);
DECLARE @So INT = (SELECT COUNT(*) FROM FIN.Lancamento l JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
                   WHERE l.ID_PESSOA = @Cli AND l.TIPO = 'R' AND l.INTEGRACAO = 'SO_CONTABIL' AND l.DT_EXCLUSAO IS NULL AND p.SITUACAO <> 'CANCELADA');
DECLARE @Todas INT, @Padrao INT, @Erro NVARCHAR(400);

INSERT @r SELECT N'parâmetro FIN_LISTA_OCULTA_SO_CONTABIL = S', N'S', ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_LISTA_OCULTA_SO_CONTABIL'), N'-');
INSERT @r SELECT N'há um cliente com recebimento só contábil para testar', N'S', CASE WHEN @Cli IS NOT NULL AND @So > 0 THEN N'S' ELSE N'N' END;

INSERT #lst EXEC FIN.FIN_Lancamento_Listar @IdUsuario = @Geral, @Tipo = 'R', @IdPessoa = @Cli, @Integracao = 'TODAS', @PorPagina = 1000;
SET @Todas = (SELECT COUNT(*) FROM #lst); DELETE #lst;
INSERT #lst EXEC FIN.FIN_Lancamento_Listar @IdUsuario = @Geral, @Tipo = 'R', @IdPessoa = @Cli, @PorPagina = 1000;
SET @Padrao = (SELECT COUNT(*) FROM #lst);
INSERT @r SELECT N'padrão: sem os só contábil (todas - só contábil)', CONVERT(NVARCHAR(10), @Todas - @So) + N'|0',
       CONVERT(NVARCHAR(10), @Padrao) + N'|' + CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM #lst WHERE INTEGRACAO = N'SO_CONTABIL'));
DELETE #lst;
INSERT #lst EXEC FIN.FIN_Lancamento_Listar @IdUsuario = @Geral, @Tipo = 'R', @IdPessoa = @Cli, @Integracao = 'SO_CONTABIL', @PorPagina = 1000;
INSERT @r SELECT N'filtro Só contábil: só eles', CONVERT(NVARCHAR(10), @So) + N'|0',
       CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM #lst)) + N'|' + CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM #lst WHERE INTEGRACAO <> N'SO_CONTABIL'));
DELETE #lst;
BEGIN TRY EXEC FIN.FIN_Lancamento_Listar @IdUsuario = @Geral, @Tipo = 'R', @Integracao = 'XYZ'; SET @Erro = N'(aceitou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'filtro inválido recusa', N'Filtro de integração contábil inválido.', @Erro;

-- movimentação do parceiro: o pago em 12 meses não conta o só contábil
DECLARE @m TABLE (TIPO CHAR(1), QTD_EM_ABERTO INT, VALOR_EM_ABERTO DECIMAL(18,2), QTD_VENCIDAS INT, VALOR_VENCIDAS DECIMAL(18,2), QTD_PAGO_12M INT,
                  VALOR_PAGO_12M DECIMAL(18,2), MEDIA_MENSAL_12M DECIMAL(18,2), DT_ULTIMO_PAGAMENTO DATE, DT_DESDE DATE);
DECLARE @SemSo DECIMAL(18,2), @ComSo DECIMAL(18,2);
INSERT @m EXEC FIN.FIN_Parceiro_Movimento_Resumo @IdUsuario = @Geral, @IdPessoa = @Cli;
SET @SemSo = (SELECT VALOR_PAGO_12M FROM @m WHERE TIPO = 'R'); DELETE @m;
BEGIN TRAN;
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_LISTA_OCULTA_SO_CONTABIL';
INSERT @m EXEC FIN.FIN_Parceiro_Movimento_Resumo @IdUsuario = @Geral, @IdPessoa = @Cli;
SET @ComSo = (SELECT VALOR_PAGO_12M FROM @m WHERE TIPO = 'R');
INSERT #lst EXEC FIN.FIN_Lancamento_Listar @IdUsuario = @Geral, @Tipo = 'R', @IdPessoa = @Cli, @PorPagina = 1000;
INSERT @r SELECT N'parâmetro N: a lista padrão mostra tudo', CONVERT(NVARCHAR(10), @Todas), CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM #lst));
ROLLBACK;
DECLARE @So12 DECIMAL(18,2) = (SELECT ISNULL(SUM(b.VALOR_LIQUIDO), 0) FROM FIN.Baixa b JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                               WHERE l.ID_PESSOA = @Cli AND l.TIPO = 'R' AND l.INTEGRACAO = 'SO_CONTABIL' AND l.DT_EXCLUSAO IS NULL
                                 AND b.DT_PAGAMENTO BETWEEN DATEADD(DAY, 1, DATEADD(MONTH, -12, CAST(SYSDATETIME() AS DATE))) AND CAST(SYSDATETIME() AS DATE));
INSERT @r SELECT N'movimentação: pago 12 meses sem o só contábil', CONVERT(NVARCHAR(20), ISNULL(@ComSo, 0) - @So12), CONVERT(NVARCHAR(20), ISNULL(@SemSo, 0));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
DROP TABLE IF EXISTS #lst;
