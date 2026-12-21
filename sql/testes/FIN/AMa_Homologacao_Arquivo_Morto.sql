/*******************************************************************************
  Teste       : AM-a - arquivo morto (FIN_Arquivo_Morto_Listar v2.0 e
                FIN_Arquivo_Morto_Filtros_Listar).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 21/12/2026 (v1.0). Não muda nada (ROLLBACK no fim).
                v1.1 (AM-b): limite próprio do PDF e quadro de parâmetros.
  Conferência : totais e linhas contra contagens independentes na tabela.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
CREATE TABLE #Am (ID_ARQUIVO_MORTO BIGINT, DT_MOVIMENTO DATE, DT_VENCIMENTO DATE, DT_PAGAMENTO DATE, EMPRESA NVARCHAR(150), OBRA NVARCHAR(150),
                  PESSOA NVARCHAR(150), CONTA NVARCHAR(80), PLANO1 NVARCHAR(80), PLANO2 NVARCHAR(80), PLANO3 NVARCHAR(120), HISTORICO NVARCHAR(80),
                  COMPLEMENTO NVARCHAR(255), DOCUMENTO NVARCHAR(60), NOTA_FISCAL NVARCHAR(60), IMOVEL NVARCHAR(150), VALOR_DEBITO DECIMAL(18,2),
                  VALOR_CREDITO DECIMAL(18,2), CONFIRMADO BIT, ORIGEM_ACCESS VARCHAR(20), CODIGO_ACCESS INT, EFETUADO BIT, OBSERVACAO NVARCHAR(2000),
                  TOTAL_LINHAS INT, TOTAL_DEBITO DECIMAL(18,2), TOTAL_CREDITO DECIMAL(18,2), POR_PAGINA INT,
                  TIPO_LINHA VARCHAR(15), RETORNO_LANCAMENTO BIGINT, RETORNO_DATA DATETIME2(0), RETORNO_USUARIO NVARCHAR(100), RETORNO_MOTIVO NVARCHAR(400));
CREATE TABLE #Fi (TIPO VARCHAR(10), VALOR1 NVARCHAR(150), VALOR2 NVARCHAR(150), VALOR3 NVARCHAR(150), LINHAS INT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Erro NVARCHAR(400), @Esp NVARCHAR(200), @Ini DATETIME2(3), @Ms INT;

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO = 'FIN_ARQUIVO_MORTO';
UPDATE SIS.Parametro SET VALOR = N'20000' WHERE CHAVE = 'FIN_ARQ_MORTO_MAX_EXPORTAR';
UPDATE SIS.Parametro SET VALOR = N'100' WHERE CHAVE = 'FIN_LISTA_POR_PAGINA';
INSERT INTO FIN.Arquivo_Morto (ORIGEM_ACCESS, CODIGO_ACCESS, EMPRESA, OBRA, PESSOA, CONTA, PLANO1, PLANO2, PLANO3, COMPLEMENTO, DOCUMENTO, OBSERVACAO, VALOR_DEBITO, VALOR_CREDITO, DT_MOVIMENTO, DT_VENCIMENTO, DT_PAGAMENTO)
VALUES ('HML_AMA', 1, N'HML AMa', N'HML Obra A', N'HML João Pintor', N'HML Banco', N'HML G1', N'HML S1', N'HML P1', N'fachada 100%', N'1', N'', 1300, 0, '2010-05-04', '2010-06-04', '2010-06-10'),
       ('HML_AMA', 2, N'HML AMa', N'HML Obra B', N'HML Pedreiro',    N'HML Banco', N'HML G1', N'HML S1', N'HML P2', N'reboco',       N'2', N'nota da reforma', 777.70, 0, '2011-06-05', NULL, NULL),
       ('HML_AMA', 3, N'HML AMa', N'HML Obra A', N'HML Cliente',     N'HML Caixa', N'HML G2', N'HML S2', N'HML P1', N'recebimento',  N'3', N'', 0, 5000, '2012-01-10', '2012-01-10', '2012-01-10'),
       ('HML_AMA', 4, N'HML AMa', N'HML Obra A', N'HML João Pintor', N'HML Banco', N'HML G1', N'HML S1', N'HML P1', N'saldo',        N'Sd Acum', N'', 1300, 0, '2011-01-01', '2011-01-01', '2011-01-01');

INSERT @r SELECT N'tela FIN-0010 com 5 ações; parâmetro nº 189', N'FIN-0010|5|189',
       (SELECT i.CODIGO_CURTO + N'|' + CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM) AS NVARCHAR(5)) FROM SIS.Item i WHERE i.CODIGO = 'FIN_ARQUIVO_MORTO')
       + N'|' + (SELECT CAST(NUMERO AS NVARCHAR(5)) FROM SIS.Parametro WHERE CHAVE = 'FIN_ARQ_MORTO_MAX_EXPORTAR');

-- 1) Arquivo inteiro: totais independentes, uma página, tempo
SELECT @Esp = CONCAT(COUNT(*), N'|', SUM(VALOR_DEBITO), N'|', SUM(VALOR_CREDITO), N'|100') FROM FIN.Arquivo_Morto WHERE DOCUMENTO <> N'Sd Acum';
SET @Ini = SYSDATETIME();
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral;
SET @Ms = DATEDIFF(MILLISECOND, @Ini, SYSDATETIME());
INSERT @r SELECT N'sem filtro: totais sem os resumos e página de 100', @Esp, CONCAT(MAX(TOTAL_LINHAS), N'|', MAX(TOTAL_DEBITO), N'|', MAX(TOTAL_CREDITO), N'|', COUNT(*)) FROM #Am;
INSERT @r SELECT N'sem filtro: menos de 5 segundos', N'S', CASE WHEN @Ms < 5000 THEN N'S' ELSE CONCAT(@Ms, N' ms') END;
SELECT ID_ARQUIVO_MORTO INTO #P1 FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Pagina = 2;
INSERT @r SELECT N'página 2: outras 100 linhas', N'100|0', CONCAT(COUNT(*), N'|', SUM(CASE WHEN p.ID_ARQUIVO_MORTO IS NULL THEN 0 ELSE 1 END)) FROM #Am a LEFT JOIN #P1 p ON p.ID_ARQUIVO_MORTO = a.ID_ARQUIVO_MORTO;
TRUNCATE TABLE #Am;
SELECT @Esp = CAST(COUNT(*) AS NVARCHAR(20)) FROM FIN.Arquivo_Morto WHERE DOCUMENTO = N'Sd Acum';
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Resumos = 'SO';
INSERT @r SELECT N'só os resumos', @Esp, CAST(MAX(TOTAL_LINHAS) AS NVARCHAR(20)) FROM #Am;
TRUNCATE TABLE #Am;

-- 2) Filtros
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa';
INSERT @r SELECT N'empresa: 3 linhas, a mais recente primeiro', N'3|3', CONCAT(COUNT(*), N'|', (SELECT TOP 1 CODIGO_ACCESS FROM #Am ORDER BY DT_MOVIMENTO DESC)) FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @Resumos = 'COM';
INSERT @r SELECT N'empresa com os resumos', N'4', CAST(COUNT(*) AS NVARCHAR(5)) FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @Obra = N'HML Obra A', @Conta = N'HML Banco';
INSERT @r SELECT N'obra e conta', N'1', STRING_AGG(CAST(CODIGO_ACCESS AS NVARCHAR(5)), N',') FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Pessoa = N'hml joao';
INSERT @r SELECT N'parceiro sem acento', N'1', STRING_AGG(CAST(CODIGO_ACCESS AS NVARCHAR(5)), N',') FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Plano1 = N'HML G2', @Plano2 = N'HML S2', @Plano3 = N'HML P1';
INSERT @r SELECT N'plano nos três níveis (mesmo nome em outro grupo não entra)', N'3', STRING_AGG(CAST(CODIGO_ACCESS AS NVARCHAR(5)), N',') FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @ValorDe = 1000, @ValorAte = 5000;
INSERT @r SELECT N'faixa de valor, débito ou crédito', N'2|1300.00|5000.00', CONCAT(COUNT(*), N'|', SUM(VALOR_DEBITO), N'|', SUM(VALOR_CREDITO)) FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @CampoData = 'PAGAMENTO', @DtInicio = '2010-06-10', @DtFim = '2010-06-10';
INSERT @r SELECT N'período pela data do pagamento', N'1', STRING_AGG(CAST(CODIGO_ACCESS AS NVARCHAR(5)), N',') FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @Busca = N'777,70';
INSERT @r SELECT N'busca pelo valor exato', N'2', STRING_AGG(CAST(CODIGO_ACCESS AS NVARCHAR(5)), N',') FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @Busca = N'da reforma';
INSERT @r SELECT N'busca na observação', N'2', STRING_AGG(CAST(CODIGO_ACCESS AS NVARCHAR(5)), N',') FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @Busca = N'0%';
INSERT @r SELECT N'busca com % é texto, não curinga', N'1', STRING_AGG(CAST(CODIGO_ACCESS AS NVARCHAR(5)), N',') FROM #Am;
TRUNCATE TABLE #Am;

-- 3) Planilha: tudo de uma vez e o limite
SELECT @Esp = CONCAT(COUNT(*), N'|', SUM(VALOR_DEBITO)) FROM FIN.Arquivo_Morto WHERE DOCUMENTO <> N'Sd Acum' AND DT_MOVIMENTO BETWEEN '2010-01-01' AND '2010-12-31';
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @DtInicio = '2010-01-01', @DtFim = '2010-12-31', @Tudo = 1;
INSERT @r SELECT N'planilha de 2010: todas as linhas, soma igual', @Esp, CONCAT(COUNT(*), N'|', SUM(VALOR_DEBITO)) FROM #Am;
TRUNCATE TABLE #Am;

-- 3b) PDF (AM-b): limite próprio (SAIDA_PDF_MAX_LINHAS); 0 = o da planilha
UPDATE SIS.Parametro SET VALOR = N'3' WHERE CHAVE = 'SAIDA_PDF_MAX_LINHAS';
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @Tudo = 1, @Formato = 'PDF';
INSERT @r SELECT N'PDF no limite: todas as linhas', N'3|2077.70|5000.00', CONCAT(COUNT(*), N'|', SUM(VALOR_DEBITO), N'|', SUM(VALOR_CREDITO)) FROM #Am;
TRUNCATE TABLE #Am;
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @Resumos = 'COM', @Tudo = 1, @Formato = 'XLSX';
INSERT @r SELECT N'Excel não usa o limite do PDF', N'4', CAST(COUNT(*) AS NVARCHAR(5)) FROM #Am;
TRUNCATE TABLE #Am;
UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'SAIDA_PDF_MAX_LINHAS';
INSERT #Am EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Empresa = N'HML AMa', @Resumos = 'COM', @Tudo = 1, @Formato = 'PDF';
INSERT @r SELECT N'PDF com limite 0: vale o da planilha', N'4', CAST(COUNT(*) AS NVARCHAR(5)) FROM #Am;
TRUNCATE TABLE #Am;
INSERT @r SELECT N'quadro da ajuda: 6 parâmetros na FIN-0010', N'6', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Tela_Parametro WHERE CODIGO_CURTO = 'FIN-0010';

-- 4) Opções dos filtros
INSERT #Fi EXEC FIN.FIN_Arquivo_Morto_Filtros_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'filtros: empresas e contas', CONCAT((SELECT COUNT(DISTINCT EMPRESA) FROM FIN.Arquivo_Morto WHERE EMPRESA <> N''), N'|', (SELECT COUNT(DISTINCT CONTA) FROM FIN.Arquivo_Morto WHERE CONTA <> N'')),
           CONCAT(COUNT(DISTINCT CASE WHEN TIPO = 'OBRA' THEN VALOR1 END), N'|', SUM(CASE WHEN TIPO = 'CONTA' THEN 1 ELSE 0 END)) FROM #Fi;
IF @@TRANCOUNT > 0 ROLLBACK;

-- 5) Recusas (fora da transação; tela ligada no LOCAL pelo script de habilitação)
BEGIN TRY EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Tudo = 1; SET @Erro = N'(passou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'planilha acima do limite: recusada com o parâmetro', N'S', CASE WHEN @Erro LIKE N'São % linhas%FIN_ARQ_MORTO_MAX_EXPORTAR%' THEN N'S' ELSE @Erro END;
BEGIN TRY EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @Tudo = 1, @Formato = 'PDF'; SET @Erro = N'(passou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'PDF acima do limite: recusado com o parâmetro', N'S', CASE WHEN @Erro LIKE N'São % linhas%PDF%SAIDA_PDF_MAX_LINHAS%' THEN N'S' ELSE @Erro END;
BEGIN TRY EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = @Geral, @DtInicio = '2012-01-01', @DtFim = '2011-01-01'; SET @Erro = N'(passou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'período trocado: recusado', N'A data inicial do período é depois da final.', @Erro;
BEGIN TRY EXEC FIN.FIN_Arquivo_Morto_Listar @IdUsuario = -1; SET @Erro = N'(passou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'sem permissão: recusado', N'Você não tem permissão para consultar o arquivo morto.', @Erro;
BEGIN TRY EXEC FIN.FIN_Arquivo_Morto_Filtros_Listar @IdUsuario = -1; SET @Erro = N'(passou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'filtros sem permissão: recusado', N'Você não tem permissão para consultar o arquivo morto.', @Erro;
INSERT @r SELECT N'nada do teste ficou', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.Arquivo_Morto WHERE ORIGEM_ACCESS = 'HML_AMA';

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = ISNULL(OBTIDO, N'(nulo)') THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = ISNULL(OBTIDO, N'(nulo)') THEN 0 ELSE 1 END) AS FALHAS FROM @r;
