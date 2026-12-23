/*******************************************************************************
  Teste       : B4d2b - conciliação: a linha que é a soma de vários recebimentos conta como
                sugestão na importação e na automática (BANCO_Conciliacao_Auto_Aplicar v1.1) e
                fica fora do lançamento automático pelas regras (BANCO_Conciliacao_Regras_Aplicar v1.3)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Roda no LOCAL ou no ensaio. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(400));
DECLARE @i TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_CONTA INT, CONTA_DESCRICAO NVARCHAR(60), QTD_LINHAS INT, QTD_NOVAS INT, QTD_REPETIDAS INT, QTD_ANTES_SALDO INT, SALDO_BANCO DECIMAL(18,2), DT_SALDO DATE, SALDO_SISTEMA DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX), CONTAS NVARCHAR(MAX), QTD_CONCILIADAS INT, QTD_SUGESTOES INT, QTD_SEM_PAR INT);
DECLARE @a TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_CONTA INT, QTD_CONCILIADAS INT, QTD_SUGESTOES INT, QTD_SEM_PAR INT);
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @mv TABLE (K INT IDENTITY(1,1) PRIMARY KEY, DT DATE, VALOR DECIMAL(18,2));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @E INT, @Cta INT, @Cli INT, @CC INT, @PL INT, @L BIGINT, @P BIGINT, @Js NVARCHAR(MAX), @Qtd INT, @QtdOk INT, @Ids NVARCHAR(100), @UltErro BIGINT = (SELECT ISNULL(MAX(ID_LOG_ERRO), 0) FROM SIS.Log_Erro);

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('BANCO_CONCILIACAO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = N'3' WHERE CHAVE = 'BANCO_CONCILIA_DIAS_TOLERANCIA';
UPDATE SIS.Parametro SET VALOR = N'15' WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX';
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE IN ('BANCO_CONCILIA_AUTOMATICA', 'BANCO_REGRA_LANCAR_AUTOMATICO');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa B4d2b Ltda', '11222333000181'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
VALUES (@E, N'Sicredi B4d2b', 'CORRENTE', (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748'), '9217', '887767', '5', 0, '2026-12-01', 1); SET @Cta = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Cliente B4d2b', '52998224725', 1, 1); SET @Cli = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99844', 'OBRA', N'Obra B4d2b', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PL = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.CODIGO = '20.1.01');
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @Cli, @CC, @PL, '2026-12-01', '2026-12-01', 1000000, N'Venda B4d2b'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 1, '2026-12-30', 1000000); SET @P = SCOPE_IDENTITY();

-- recebimentos: 100,01 e 200,02 somam a linha A; 80,00 é o par único da linha C
INSERT @mv (DT, VALOR) VALUES ('2026-12-03', 100.01), ('2026-12-03', 200.02), ('2026-12-04', 80);
DECLARE @n INT = 1, @id BIGINT;
WHILE @n <= 3
BEGIN
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO) SELECT @Cta, DT, VALOR, 'BAIXA', CONCAT(N'M', K) FROM @mv WHERE K = @n; SET @id = SCOPE_IDENTITY();
    INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, ID_MOVIMENTO) SELECT @P, DT, @Cta, 'PIX', VALOR, @id FROM @mv WHERE K = @n;
    SET @n += 1;
END;
INSERT @g EXEC BANCO.BANCO_Regra_Gravar @IdUsuario = @Geral, @IdConta = @Cta, @Sinal = 'C', @Condicao = 'CONTEM', @Texto = N'CREDITO LOJA', @IdPessoa = @Cli, @IdCentroCusto = @CC, @IdPlanoConta = @PL, @LancarAutomatico = 1;
INSERT @r SELECT N'regra marcada para lançar sozinha', N'1', CONCAT(CONVERT(INT, SUCESSO), CASE WHEN SUCESSO = 0 THEN N' ' + MENSAGEM END) FROM @g;

SET @Js = (SELECT v.F AS fitid, v.D AS data, v.V AS valor, v.H AS historico FROM (VALUES
  ('A', '2026-12-03', CAST(300.03 AS DECIMAL(18,2)), 'CREDITO LOJA'), ('B', '2026-12-08', 55.55, 'CREDITO LOJA'), ('C', '2026-12-04', 80, 'PIX')) v (F, D, V, H) FOR JSON PATH);
INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Geral, @NomeArquivo = N'b4d2b.ofx', @Hash = 'c4d2c4d2c4d2c4d2c4d2c4d2c4d2c4d2c4d2c4d2c4d2c4d2c4d2c4d2c4d2c4d2', @BancoOfx = '748', @AgenciaOfx = '9217', @ContaOfx = '887767-5', @Linhas = @Js;
INSERT @r SELECT N'importação: 1 conciliada, 1 sugestão (a soma), 1 sem par', N'1|3|1|1|1', CONCAT(CONVERT(INT, SUCESSO), '|', QTD_NOVAS, '|', QTD_CONCILIADAS, '|', QTD_SUGESTOES, '|', QTD_SEM_PAR) FROM @i;

INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Geral, @IdConta = @Cta, @SomenteConferir = 1;
INSERT @r SELECT N'automática, prévia: a mesma conta', N'0|1|1', CONCAT(QTD_CONCILIADAS, '|', QTD_SUGESTOES, '|', QTD_SEM_PAR) FROM @a; DELETE @a;
INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Geral, @IdConta = @Cta;
INSERT @r SELECT N'automática: mensagem', N'Nenhuma linha pôde ser conciliada sozinha. 1 têm sugestão para você conferir. 1 não têm par no sistema.', MENSAGEM FROM @a; DELETE @a;

UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX';
INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Geral, @IdConta = @Cta, @SomenteConferir = 1;
INSERT @r SELECT N'parâmetro 0: volta a contar sem par', N'0|0|2', CONCAT(QTD_CONCILIADAS, '|', QTD_SUGESTOES, '|', QTD_SEM_PAR) FROM @a; DELETE @a;
UPDATE SIS.Parametro SET VALOR = N'15' WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX';

EXEC BANCO.BANCO_Conciliacao_Regras_Aplicar @IdUsuario = @Geral, @IdConta = @Cta, @SoAutomaticas = 0, @SomenteConferir = 1, @SemResultado = 1, @QtdSaida = @Qtd OUTPUT, @QtdOkSaida = @QtdOk OUTPUT;
INSERT @r SELECT N'escolha da pessoa: as duas linhas com regra continuam possíveis', N'2', CONCAT(@Qtd, '');
EXEC BANCO.BANCO_Conciliacao_Regras_Aplicar @IdUsuario = @Geral, @IdConta = @Cta, @SoAutomaticas = 1, @SomenteConferir = 1, @SemResultado = 1, @QtdSaida = @Qtd OUTPUT, @QtdOkSaida = @QtdOk OUTPUT;
INSERT @r SELECT N'lançamento automático: só a linha sem soma', N'1', CONCAT(@Qtd, '');
EXEC BANCO.BANCO_Conciliacao_Regras_Aplicar @IdUsuario = @Geral, @IdConta = @Cta, @SoAutomaticas = 1, @SomenteConferir = 0, @SemResultado = 1, @QtdSaida = @Qtd OUTPUT, @QtdOkSaida = @QtdOk OUTPUT;
INSERT @r SELECT N'a linha da soma continua pendente, sem receita nova no valor dela', N'PENDENTE|0', CONCAT((SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_CONTA = @Cta AND FITID = 'A'), '|', (SELECT COUNT(*) FROM FIN.Lancamento WHERE ID_EMPRESA = @E AND VALOR_TOTAL = 300.03));
INSERT @r SELECT N'nenhum erro técnico no caminho', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, 'FALHOU' AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
