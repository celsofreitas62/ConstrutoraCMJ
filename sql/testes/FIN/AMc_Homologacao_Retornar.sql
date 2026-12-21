/*******************************************************************************
  Teste       : AM-c1 - "Retornar ao movimento" (FIN_Arquivo_Morto_Retornar e
                FIN_Arquivo_Morto_Retorno_Desfazer).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 21/12/2026 (v1.0). Não muda nada (ROLLBACK no fim).
  Conferência : saldo de todas as contas, custo e livro caixa iguais antes e
                depois; prévia não grava; tudo-ou-nada; desfazer.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(120), ESPERADO NVARCHAR(300), OBTIDO NVARCHAR(400));
CREATE TABLE #S (SUCESSO BIT, MENSAGEM NVARCHAR(400), PENDENTE BIT, ID_LOTE BIGINT, ID_ARQUIVO_MORTO BIGINT, SITUACAO VARCHAR(10), CAMPOS VARCHAR(100), AVISO NVARCHAR(400),
                 TIPO CHAR(1), PAGO BIT, VALOR DECIMAL(18,2), DT_EMISSAO DATE, DT_VENCIMENTO DATE, DT_PAGAMENTO DATE, ID_EMPRESA INT, EMPRESA NVARCHAR(200),
                 ID_CENTRO_CUSTO INT, CENTRO_CUSTO NVARCHAR(100), ID_PESSOA INT, PESSOA NVARCHAR(200), ID_PLANO_CONTA INT, ID_CONTA INT, CONTA NVARCHAR(100),
                 PESSOA_ACCESS NVARCHAR(150), OBRA_ACCESS NVARCHAR(150), PLANO_ACCESS NVARCHAR(120), CONTA_ACCESS NVARCHAR(80), DOCUMENTO NVARCHAR(40), HISTORICO NVARCHAR(200), ID_LANCAMENTO BIGINT);
CREATE TABLE #D (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Comum INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 0 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Centro INT, @Empresa INT, @Pessoa INT, @Plano INT, @Conta INT, @J NVARCHAR(MAX), @L BIGINT, @Lote BIGINT;
DECLARE @Pago BIGINT, @SemData BIGINT, @Aberta BIGINT, @Falta BIGINT, @Contra BIGINT, @Resumo BIGINT, @LoteTot BIGINT, @Duplo BIGINT, @Tarde BIGINT, @Receb BIGINT;
DECLARE @Saldo0 NVARCHAR(100), @Custo0 NVARCHAR(100), @Lanc0 INT, @Mov0 INT;

SELECT TOP 1 @Centro = c.ID_CENTRO_CUSTO, @Empresa = c.ID_EMPRESA, @Conta = k.ID_CONTA
FROM CAD.Centro_Custo c JOIN BANCO.Conta k ON k.ID_EMPRESA = c.ID_EMPRESA AND k.ATIVO = 1 AND k.TIPO = 'CORRENTE'
WHERE c.ATIVO = 1 ORDER BY c.ID_CENTRO_CUSTO;
SELECT TOP 1 @Pessoa = ID_PESSOA FROM CAD.Pessoa WHERE ATIVO = 1 ORDER BY ID_PESSOA;
SELECT TOP 1 @Plano = ID_PLANO_CONTA FROM CAD.Plano_Conta WHERE ATIVO = 1 ORDER BY ID_PLANO_CONTA;

-- 0) De-para dos dados reais
INSERT @r SELECT N'de-para: nenhuma linha sem tipo', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM FIN.Arquivo_Morto WHERE TIPO_LINHA = '';
INSERT @r SELECT N'de-para: "Creditos" e "Debitos" são contrapartida', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM FIN.Arquivo_Morto WHERE CONTA IN (N'Creditos', N'Debitos') AND TIPO_LINHA NOT IN ('CONTRAPARTIDA', 'RESUMO');
INSERT @r SELECT N'de-para: movimento entre contas não é título', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM FIN.Arquivo_Morto WHERE PLANO1 = N'Movimento Contas' AND TIPO_LINHA = 'TITULO';
INSERT @r SELECT N'ação RETORNAR: nenhum perfil comum recebeu', N'0', CAST(COUNT(*) AS NVARCHAR(10))
FROM SIS.Perfil_Permissao pp JOIN SIS.Perfil p ON p.ID_PERFIL = pp.ID_PERFIL AND p.NIVEL_ADMIN = 0 JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = pp.ID_ITEM_ACAO JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO WHERE a.CODIGO = 'RETORNAR';

BEGIN TRAN;
UPDATE CAD.Plano_Conta SET CONTABIL = 1 WHERE ID_PLANO_CONTA = @Plano;   -- para a regra do mês fechado
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO = 'FIN_ARQUIVO_MORTO';
UPDATE SIS.Parametro SET VALOR = N'50' WHERE CHAVE = 'FIN_ARQ_MORTO_MAX_RETORNAR';
UPDATE SIS.Parametro SET VALOR = N'2026-12-10' WHERE CHAVE IN ('FIN_LIVRO_MIGRADO_ATE', 'FIN_CUSTO_MIGRADO_ATE', 'FIN_NF_MIGRADO_ATE');
DELETE FROM FIN.Mes_Fechado WHERE ID_EMPRESA = @Empresa AND MES IN ('2019-05-01', '2019-06-01');
INSERT INTO FIN.Arquivo_Morto (ORIGEM_ACCESS, CODIGO_ACCESS, EMPRESA, PESSOA, CONTA, COMPLEMENTO, DOCUMENTO, NOTA_FISCAL, VALOR_DEBITO, VALOR_CREDITO, DT_MOVIMENTO, DT_VENCIMENTO, DT_PAGAMENTO,
                               CONFIRMADO, TIPO_LINHA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_CONTA, INTEGRACAO)
VALUES ('HML_AMC', 1, N'HML', N'HML', N'HML', N'paga',      N'D1', N'NF9', 1000.10, 0, '2019-05-04', '2019-06-04', '2019-06-10', 1, 'TITULO', @Centro, @Pessoa, @Plano, @Conta, 'COMPLETA'),
       ('HML_AMC', 2, N'HML', N'HML', N'HML', N'sem data',  N'D2', N'',    200,     0, '2019-05-04', '2019-06-04', NULL,         1, 'TITULO', @Centro, @Pessoa, @Plano, @Conta, 'COMPLETA'),
       ('HML_AMC', 3, N'HML', N'HML', N'HML', N'em aberto', N'D3', N'',    300,     0, '2019-05-04', '2019-06-04', NULL,         0, 'TITULO', @Centro, @Pessoa, @Plano, NULL,   'COMPLETA'),
       ('HML_AMC', 4, N'HML', N'HML', N'HML', N'falta',     N'D4', N'',    400,     0, '2019-05-04', '2019-06-04', '2019-06-10', 1, 'TITULO', NULL, NULL, NULL, NULL, ''),
       ('HML_AMC', 5, N'HML', N'HML', N'HML', N'contra',    N'D5', N'',    0,     500, '2019-05-04', '2019-06-04', '2019-06-10', 1, 'CONTRAPARTIDA', @Centro, @Pessoa, @Plano, NULL, ''),
       ('HML_AMC', 6, N'HML', N'HML', N'HML', N'resumo', N'Sd Acum', N'',  600,     0, '2019-05-04', '2019-06-04', '2019-06-10', 1, 'RESUMO', @Centro, @Pessoa, @Plano, NULL, ''),
       ('HML_AMC', 7, N'HML', N'HML', N'HML', N'lote',      N'D7', N'',    700,     0, '2019-05-04', '2019-06-04', '2019-06-10', 1, 'PAGTO_LOTE', @Centro, @Pessoa, @Plano, @Conta, ''),
       ('HML_AMC', 8, N'HML', N'HML', N'HML', N'duplo',     N'D8', N'',    800,   100, '2019-05-04', '2019-06-04', '2019-06-10', 1, 'TITULO', @Centro, @Pessoa, @Plano, @Conta, ''),
       ('HML_AMC', 9, N'HML', N'HML', N'HML', N'tarde',     N'D9', N'',    900,     0, '2026-12-01', '2026-12-15', NULL,         1, 'TITULO', @Centro, @Pessoa, @Plano, @Conta, ''),
       ('HML_AMC', 10, N'HML', N'HML', N'HML', N'recebida', N'D10', N'',   0,    1500, '2019-05-04', '2019-06-04', '2019-06-10', 1, 'TITULO', @Centro, @Pessoa, @Plano, @Conta, 'NENHUMA'),
       ('HML_AMC', 11, N'HML', N'HML', N'HML', N'transf',  N'D11', N'',   110,     0, '2019-05-04', '2019-06-04', '2019-06-10', 1, 'TRANSFERENCIA', @Centro, @Pessoa, @Plano, @Conta, '');
SELECT @Pago = MAX(CASE CODIGO_ACCESS WHEN 1 THEN ID_ARQUIVO_MORTO END), @SemData = MAX(CASE CODIGO_ACCESS WHEN 2 THEN ID_ARQUIVO_MORTO END), @Aberta = MAX(CASE CODIGO_ACCESS WHEN 3 THEN ID_ARQUIVO_MORTO END),
       @Falta = MAX(CASE CODIGO_ACCESS WHEN 4 THEN ID_ARQUIVO_MORTO END), @Contra = MAX(CASE CODIGO_ACCESS WHEN 5 THEN ID_ARQUIVO_MORTO END), @Resumo = MAX(CASE CODIGO_ACCESS WHEN 6 THEN ID_ARQUIVO_MORTO END),
       @LoteTot = MAX(CASE CODIGO_ACCESS WHEN 7 THEN ID_ARQUIVO_MORTO END), @Duplo = MAX(CASE CODIGO_ACCESS WHEN 8 THEN ID_ARQUIVO_MORTO END), @Tarde = MAX(CASE CODIGO_ACCESS WHEN 9 THEN ID_ARQUIVO_MORTO END),
       @Receb = MAX(CASE CODIGO_ACCESS WHEN 10 THEN ID_ARQUIVO_MORTO END)
FROM FIN.Arquivo_Morto WHERE ORIGEM_ACCESS = 'HML_AMC';

SELECT @Saldo0 = CONCAT(SUM(SALDO), N'|', SUM(TOTAL_MOVIMENTOS)) FROM BANCO.fn_BANCO_Conta_Saldo(NULL, '2026-12-21');
SELECT @Custo0 = CONCAT(COUNT(*), N'|', SUM(VALOR_EXATO)) FROM FIN.fn_FIN_Custo_Linhas(NULL, NULL, '2026-12-21');
SELECT @Lanc0 = COUNT(*) FROM FIN.Lancamento;
SELECT @Mov0 = COUNT(*) FROM BANCO.Movimento;

-- 1) Prévia
SET @J = CONCAT(N'[{"id":', @Pago, N'},{"id":', @SemData, N'},{"id":', @Aberta, N'},{"id":', @Falta, N'},{"id":', @Contra, N'},{"id":', @Resumo, N'},{"id":', @LoteTot, N'},{"id":', @Duplo, N'},{"id":', @Tarde, N'},{"id":', @Receb, N'},{"id":-5}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @SomenteConferir = 1;
INSERT @r SELECT N'prévia: 11 linhas, com pendência', N'11|1|1', CONCAT(COUNT(*), N'|', MIN(CAST(SUCESSO AS INT)), N'|', MAX(CAST(PENDENTE AS INT))) FROM #S;
INSERT @r SELECT N'prévia: paga volta paga na data original', N'PRONTA|P|1|1000.10|2019-06-10', CONCAT(SITUACAO, N'|', TIPO, N'|', PAGO, N'|', VALOR, N'|', CONVERT(CHAR(10), DT_PAGAMENTO, 23)) FROM #S WHERE ID_ARQUIVO_MORTO = @Pago;
INSERT @r SELECT N'prévia: paga sem data usa o vencimento e avisa', N'PRONTA|2019-06-04|S', CONCAT(SITUACAO, N'|', CONVERT(CHAR(10), DT_PAGAMENTO, 23), N'|', CASE WHEN AVISO LIKE N'%usa o vencimento%' THEN N'S' END) FROM #S WHERE ID_ARQUIVO_MORTO = @SemData;
INSERT @r SELECT N'prévia: não paga volta em aberto', N'PRONTA|0|', CONCAT(SITUACAO, N'|', PAGO, N'|', DT_PAGAMENTO) FROM #S WHERE ID_ARQUIVO_MORTO = @Aberta;
INSERT @r SELECT N'prévia: crédito vira conta a receber', N'PRONTA|R', CONCAT(SITUACAO, N'|', TIPO) FROM #S WHERE ID_ARQUIVO_MORTO = @Receb;
INSERT @r SELECT N'prévia: sem de-para pede para escolher', N'ESCOLHER|CENTRO,PESSOA,PLANO,CONTA', CONCAT(SITUACAO, N'|', CAMPOS) FROM #S WHERE ID_ARQUIVO_MORTO = @Falta;
INSERT @r SELECT N'prévia: não voltam (contra, resumo, lote, duplo, tarde, inexistente)', N'6', CAST(COUNT(*) AS NVARCHAR(5)) FROM #S WHERE SITUACAO = 'NAO_VOLTA' AND AVISO <> N'';
INSERT @r SELECT N'prévia não grava nada', CAST(@Lanc0 AS NVARCHAR(12)), CAST(COUNT(*) AS NVARCHAR(12)) FROM FIN.Lancamento;
TRUNCATE TABLE #S;

SET @J = CONCAT(N'[{"id":', (SELECT ID_ARQUIVO_MORTO FROM FIN.Arquivo_Morto WHERE ORIGEM_ACCESS = 'HML_AMC' AND CODIGO_ACCESS = 11), N'}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @SomenteConferir = 1;
INSERT @r SELECT N'movimento entre contas não volta', N'NAO_VOLTA', SITUACAO FROM #S; TRUNCATE TABLE #S;

-- 2) Recusas
SET @J = CONCAT(N'[{"id":', @Pago, N'}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Comum, @Linhas = @J, @SomenteConferir = 1;
INSERT @r SELECT N'usuário comum: recusado', N'0|Só os administradores podem retornar linhas do arquivo morto ao movimento.', CONCAT(SUCESSO, N'|', MENSAGEM) FROM #S; TRUNCATE TABLE #S;
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_ARQUIVO_MORTO' JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'RETORNAR' WHERE u.ID_USUARIO = @Comum;
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Comum, @Linhas = @J, @SomenteConferir = 1;
INSERT @r SELECT N'usuário comum com a ação marcada: recusado', N'0', CAST(SUCESSO AS NVARCHAR(1)) FROM #S; TRUNCATE TABLE #S;
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @SenhaConferida = 1;
INSERT @r SELECT N'sem motivo: recusado', N'0|S', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'Informe o motivo%' THEN N'S' END) FROM #S; TRUNCATE TABLE #S;
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @Motivo = N'teste de retorno', @SenhaConferida = 0;
INSERT @r SELECT N'senha errada: recusado', N'0|S', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'Senha não confere%' THEN N'S' END) FROM #S; TRUNCATE TABLE #S;
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = N'[]', @SomenteConferir = 1;
INSERT @r SELECT N'nenhuma linha: recusado', N'0|Marque pelo menos uma linha.', CONCAT(SUCESSO, N'|', MENSAGEM) FROM #S; TRUNCATE TABLE #S;
SET @J = CONCAT(N'[{"id":', @Pago, N'},{"id":', @Pago, N'}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @SomenteConferir = 1;
INSERT @r SELECT N'linha repetida: recusado', N'0', CAST(MAX(CAST(SUCESSO AS INT)) AS NVARCHAR(1)) FROM #S; TRUNCATE TABLE #S;
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_ARQ_MORTO_MAX_RETORNAR';
SET @J = CONCAT(N'[{"id":', @Pago, N'},{"id":', @Aberta, N'}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @SomenteConferir = 1;
INSERT @r SELECT N'acima do limite: recusado com o parâmetro', N'S', MAX(CASE WHEN SUCESSO = 0 AND MENSAGEM LIKE N'%FIN_ARQ_MORTO_MAX_RETORNAR%' THEN N'S' END) FROM #S; TRUNCATE TABLE #S;
UPDATE SIS.Parametro SET VALOR = N'50' WHERE CHAVE = 'FIN_ARQ_MORTO_MAX_RETORNAR';
SET @J = CONCAT(N'[{"id":', @Pago, N'},{"id":', @Contra, N'}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @Motivo = N'teste de retorno', @SenhaConferida = 1;
INSERT @r SELECT N'tudo-ou-nada: uma linha ruim barra todas', CONCAT(N'0|', @Lanc0), CONCAT(MAX(CAST(SUCESSO AS INT)), N'|', (SELECT COUNT(*) FROM FIN.Lancamento)) FROM #S; TRUNCATE TABLE #S;
INSERT INTO FIN.Mes_Fechado (ID_EMPRESA, MES, FECHADO) VALUES (@Empresa, '2019-06-01', 1);
SET @J = CONCAT(N'[{"id":', @Pago, N'}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @SomenteConferir = 1;
INSERT @r SELECT N'mês do pagamento fechado: não volta', N'NAO_VOLTA', SITUACAO FROM #S; TRUNCATE TABLE #S;
DELETE FROM FIN.Mes_Fechado WHERE ID_EMPRESA = @Empresa AND MES = '2019-06-01';

-- 3) Gravação
SET @J = CONCAT(N'[{"id":', @Pago, N'},{"id":', @SemData, N'},{"id":', @Aberta, N'},{"id":', @Receb, N'},{"id":', @Falta, N',"idCentroCusto":', @Centro, N',"idPessoa":', @Pessoa, N',"idPlanoConta":', @Plano, N',"idConta":', @Conta, N'}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @Motivo = N'teste de retorno', @SenhaConferida = 1;
INSERT @r SELECT N'gravou 5 linhas', N'5|1|5 linhas retornadas ao movimento.', CONCAT(COUNT(ID_LANCAMENTO), N'|', MIN(CAST(SUCESSO AS INT)), N'|', MAX(MENSAGEM)) FROM #S;
SELECT @Lote = MAX(ID_LOTE), @L = MAX(CASE WHEN ID_ARQUIVO_MORTO = @Pago THEN ID_LANCAMENTO END) FROM #S;
INSERT @r SELECT N'paga: lançamento, parcela PAGA e baixa sem movimento', N'P|MIGRACAO|1000.10|PAGA|0.00|2019-06-10|(sem)', CONCAT(l.TIPO, N'|', l.ORIGEM, N'|', l.VALOR_TOTAL, N'|', p.SITUACAO, N'|', p.SALDO, N'|', CONVERT(CHAR(10), b.DT_PAGAMENTO, 23), N'|', ISNULL(CAST(b.ID_MOVIMENTO AS NVARCHAR(20)), N'(sem)'))
FROM FIN.Lancamento l JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO JOIN FIN.Baixa b ON b.ID_PARCELA = p.ID_PARCELA WHERE l.ID_LANCAMENTO = @L;
INSERT @r SELECT N'não paga: parcela ABERTA, sem baixa', N'ABERTA|300.00|0', CONCAT(p.SITUACAO, N'|', p.SALDO, N'|', (SELECT COUNT(*) FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA)) FROM #S s JOIN FIN.Parcela p ON p.ID_LANCAMENTO = s.ID_LANCAMENTO WHERE s.ID_ARQUIVO_MORTO = @Aberta;
INSERT @r SELECT N'nenhum movimento no banco', CAST(@Mov0 AS NVARCHAR(12)), CAST(COUNT(*) AS NVARCHAR(12)) FROM BANCO.Movimento;
INSERT @r SELECT N'saldo de todas as contas igual', @Saldo0, CONCAT(SUM(SALDO), N'|', SUM(TOTAL_MOVIMENTOS)) FROM BANCO.fn_BANCO_Conta_Saldo(NULL, '2026-12-21');
INSERT @r SELECT N'custo das obras igual', @Custo0, CONCAT(COUNT(*), N'|', SUM(VALOR_EXATO)) FROM FIN.fn_FIN_Custo_Linhas(NULL, NULL, '2026-12-21');
INSERT @r SELECT N'livro caixa: nenhuma linha do lote', N'0', CAST(COUNT(*) AS NVARCHAR(12)) FROM FIN.fn_FIN_Livro_Linhas(NULL, '2026-12-21', 'INTEGRADOS', N'Caixa contábil', 1, 1) x WHERE x.ID_LOTE = @Lote;
INSERT @r SELECT N'lote com 5 registros, motivo guardado', N'5|ATIVO|5', CONCAT(x.QTD_REGISTROS, N'|', x.SITUACAO, N'|', (SELECT COUNT(*) FROM SIS.Aviso_Confirmado v JOIN #S s ON s.ID_LANCAMENTO = v.ID_REGISTRO WHERE v.CODIGO_REGRA = 'ARQ_MORTO_RETORNO' AND v.MOTIVO = N'teste de retorno')) FROM SIS.Lote x WHERE x.ID_LOTE = @Lote;
TRUNCATE TABLE #S;
SET @J = CONCAT(N'[{"id":', @Pago, N'}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @Motivo = N'segunda vez', @SenhaConferida = 1;
INSERT @r SELECT N'não volta duas vezes', N'0|Esta linha já foi retornada ao movimento.', CONCAT(SUCESSO, N'|', AVISO) FROM #S; TRUNCATE TABLE #S;

-- 4) Desfazer
INSERT #D EXEC FIN.FIN_Arquivo_Morto_Retorno_Desfazer @IdUsuario = @Comum, @IdArquivoMorto = @Pago, @Motivo = N'engano de teste';
INSERT @r SELECT N'desfazer: usuário comum recusado', N'0', CAST(SUCESSO AS NVARCHAR(1)) FROM #D; DELETE FROM #D;
INSERT #D EXEC FIN.FIN_Arquivo_Morto_Retorno_Desfazer @IdUsuario = @Geral, @IdArquivoMorto = @Pago, @Motivo = N'';
INSERT @r SELECT N'desfazer: sem motivo recusado', N'0', CAST(SUCESSO AS NVARCHAR(1)) FROM #D; DELETE FROM #D;
INSERT #D EXEC FIN.FIN_Arquivo_Morto_Retorno_Desfazer @IdUsuario = @Geral, @IdArquivoMorto = @Pago, @Motivo = N'engano de teste';
INSERT @r SELECT N'desfazer: apaga lançamento, parcela e baixa', N'1|0|0', CONCAT(SUCESSO, N'|', (SELECT COUNT(*) FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L), N'|', (SELECT COUNT(*) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L)) FROM #D; DELETE FROM #D;
INSERT @r SELECT N'desfazer: registro fica, com quem e motivo', N'1|engano de teste|S', CONCAT(DESFEITO, N'|', MOTIVO_DESFEITO, N'|', CASE WHEN USUARIO_DESFEITO <> N'' THEN N'S' END) FROM FIN.Arquivo_Morto_Retorno WHERE ID_LANCAMENTO = @L;
UPDATE l SET l.DT_ALTERACAO = SYSDATETIME() FROM FIN.Lancamento l JOIN FIN.Arquivo_Morto_Retorno t ON t.ID_LANCAMENTO = l.ID_LANCAMENTO WHERE t.ORIGEM_ACCESS = 'HML_AMC' AND t.CODIGO_ACCESS = 3;
INSERT #D EXEC FIN.FIN_Arquivo_Morto_Retorno_Desfazer @IdUsuario = @Geral, @IdArquivoMorto = @Aberta, @Motivo = N'engano de teste';
INSERT @r SELECT N'desfazer: lançamento já alterado recusado', N'0|S', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'O lançamento nº % já foi alterado%' THEN N'S' ELSE MENSAGEM END) FROM #D; DELETE FROM #D;
SET @J = CONCAT(N'[{"id":', @Pago, N'}]');
INSERT #S EXEC FIN.FIN_Arquivo_Morto_Retornar @IdUsuario = @Geral, @Linhas = @J, @Motivo = N'voltou de novo', @SenhaConferida = 1;
INSERT @r SELECT N'depois de desfeita, a linha pode voltar', N'1', CAST(SUCESSO AS NVARCHAR(1)) FROM #S; TRUNCATE TABLE #S;
INSERT @r SELECT N'nenhum erro registrado pelas rotinas', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%Arquivo_Morto_Ret%' AND DT_ERRO > DATEADD(MINUTE, -2, SYSDATETIME());
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r SELECT N'nada do teste ficou', N'0|0', CONCAT((SELECT COUNT(*) FROM FIN.Arquivo_Morto WHERE ORIGEM_ACCESS = 'HML_AMC'), N'|', (SELECT COUNT(*) FROM FIN.Lancamento WHERE ORIGEM_ACCESS = 'HML_AMC'));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = ISNULL(OBTIDO, N'(nulo)') THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r ORDER BY N;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = ISNULL(OBTIDO, N'(nulo)') THEN 0 ELSE 1 END) AS FALHAS FROM @r;
SELECT TIPO_LINHA, COUNT(*) AS LINHAS, SUM(CASE WHEN ID_CENTRO_CUSTO IS NOT NULL AND ID_PESSOA IS NOT NULL AND ID_PLANO_CONTA IS NOT NULL THEN 1 ELSE 0 END) AS PRONTAS,
       SUM(CASE WHEN CONFIRMADO = 0 AND NOT (EFETUADO = 1 AND DT_PAGAMENTO IS NOT NULL) THEN 1 ELSE 0 END) AS EM_ABERTO FROM FIN.Arquivo_Morto GROUP BY TIPO_LINHA;
