/*******************************************************************************
  Teste       : B4d2a - conciliação: linha do extrato que é a soma de vários recebimentos
                (fn_BANCO_Conciliacao_Conjuntos, BANCO_Conciliacao_Listar v1.5,
                BANCO_Conciliacao_Resumo v1.2, parâmetro BANCO_CONCILIA_SOMA_MAX)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Roda no LOCAL ou no ensaio. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(400));
DECLARE @i TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_CONTA INT, CONTA_DESCRICAO NVARCHAR(60), QTD_LINHAS INT, QTD_NOVAS INT, QTD_REPETIDAS INT, QTD_ANTES_SALDO INT, SALDO_BANCO DECIMAL(18,2), DT_SALDO DATE, SALDO_SISTEMA DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX), CONTAS NVARCHAR(MAX), QTD_CONCILIADAS INT, QTD_SUGESTOES INT, QTD_SEM_PAR INT);
DECLARE @cf TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_MOVIMENTOS INT, SOMA DECIMAL(18,2), VALOR_LINHA DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @mv TABLE (K INT IDENTITY(1,1) PRIMARY KEY, DT DATE, VALOR DECIMAL(18,2), TIPO CHAR(1), CRED DATE, ID BIGINT, IDB BIGINT);   -- TIPO: N normal, E estornado, S sem conta a receber
DECLARE @o TABLE (FITID VARCHAR(10), RES NVARCHAR(400));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @E INT, @Cta INT, @V INT, @Cli INT, @CC INT, @PL INT, @L BIGINT, @P BIGINT, @R1 BIGINT, @Arq BIGINT, @Js NVARCHAR(MAX), @Ln BIGINT, @Ids NVARCHAR(MAX), @UltErro BIGINT = (SELECT ISNULL(MAX(ID_LOG_ERRO), 0) FROM SIS.Log_Erro);
CREATE TABLE #ls (C01 NVARCHAR(MAX), C02 NVARCHAR(MAX), C03 NVARCHAR(MAX), C04 NVARCHAR(MAX), C05 NVARCHAR(MAX), C06 NVARCHAR(MAX), C07 NVARCHAR(MAX), C08 NVARCHAR(MAX), C09 NVARCHAR(MAX), C10 NVARCHAR(MAX), C11 NVARCHAR(MAX), C12 NVARCHAR(MAX), C13 NVARCHAR(MAX), C14 NVARCHAR(MAX), C15 NVARCHAR(MAX), C16 NVARCHAR(MAX), C17 NVARCHAR(MAX), C18 NVARCHAR(MAX), C19 NVARCHAR(MAX), C20 NVARCHAR(MAX), C21 NVARCHAR(MAX), C22 NVARCHAR(MAX), C23 NVARCHAR(MAX), C24 NVARCHAR(MAX), C25 NVARCHAR(MAX), C26 NVARCHAR(MAX), C27 NVARCHAR(MAX));
CREATE TABLE #rs (C01 NVARCHAR(MAX), C02 NVARCHAR(MAX), C03 NVARCHAR(MAX), C04 NVARCHAR(MAX), C05 NVARCHAR(MAX), C06 NVARCHAR(MAX), C07 NVARCHAR(MAX), C08 NVARCHAR(MAX), C09 NVARCHAR(MAX), C10 NVARCHAR(MAX), C11 NVARCHAR(MAX), C12 NVARCHAR(MAX), C13 NVARCHAR(MAX), C14 NVARCHAR(MAX), C15 NVARCHAR(MAX), C16 NVARCHAR(MAX), C17 NVARCHAR(MAX), C18 NVARCHAR(MAX), C19 NVARCHAR(MAX), C20 NVARCHAR(MAX), C21 NVARCHAR(MAX), C22 NVARCHAR(MAX), C23 NVARCHAR(MAX), C24 NVARCHAR(MAX), C25 NVARCHAR(MAX), C26 NVARCHAR(MAX), C27 NVARCHAR(MAX), C28 NVARCHAR(MAX), C29 NVARCHAR(MAX), C30 NVARCHAR(MAX), C31 NVARCHAR(MAX), C32 NVARCHAR(MAX), C33 NVARCHAR(MAX), C34 NVARCHAR(MAX), C35 NVARCHAR(MAX), C36 NVARCHAR(MAX), C37 NVARCHAR(MAX), C38 NVARCHAR(MAX), C39 NVARCHAR(MAX));

INSERT @r SELECT N'parâmetro: valor de fábrica, número e tela', N'15|202|1', CONCAT((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX'), '|', (SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX'), '|',
       (SELECT COUNT(*) FROM SIS.Tela_Parametro t JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO WHERE p.CHAVE = 'BANCO_CONCILIA_SOMA_MAX'));

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('BANCO_CONCILIACAO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = N'3' WHERE CHAVE = 'BANCO_CONCILIA_DIAS_TOLERANCIA';
UPDATE SIS.Parametro SET VALOR = N'15' WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX';
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE IN ('BANCO_CONCILIA_AUTOMATICA', 'BANCO_CONCILIA_BAIXA_AUTO', 'BANCO_REGRA_LANCAR_AUTOMATICO');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa B4d2 Ltda', '11222333000181'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
VALUES (@E, N'Sicredi B4d2', 'CORRENTE', (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748'), '9217', '887766', '5', 0, '2026-11-01', 1); SET @Cta = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Cliente B4d2', '52998224725', 1, 1); SET @Cli = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99843', 'OBRA', N'Obra B4d2', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PL = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @Cli, @CC, @PL, '2026-10-01', '2026-10-01', 1000000, N'Venda B4d2'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 1, '2026-12-30', 1000000); SET @P = SCOPE_IDENTITY();

-- recebimentos (CRED preenchido = veio de um retorno, com essa data de crédito)
INSERT @mv (DT, VALOR, TIPO, CRED)
SELECT v.DT, v.VALOR, v.T, v.CRED FROM (VALUES
  (1, CAST('2026-11-03' AS DATE), 100, 'N', CAST(NULL AS DATE)), (2, '2026-11-03', 200, 'N', NULL), (3, '2026-11-03', 300, 'N', NULL),
  (4, '2026-11-04', 100.10, 'N', NULL), (5, '2026-11-04', 200.20, 'N', NULL), (6, '2026-11-04', 400.40, 'N', NULL),
  (7, '2026-11-05', 1000, 'N', NULL), (8, '2026-11-05', 2000, 'N', NULL), (9, '2026-11-05', 3000, 'N', NULL),
  (10, '2026-11-06', 50, 'N', NULL), (11, '2026-11-06', 50, 'N', NULL), (12, '2026-11-06', 70, 'N', NULL),
  (13, '2026-11-09', 10.01, 'N', NULL), (14, '2026-11-09', 20.02, 'N', NULL), (15, '2026-11-09', 40.04, 'N', NULL), (16, '2026-11-09', 80.08, 'N', NULL),
  (17, '2026-11-10', 11, 'N', NULL), (18, '2026-11-10', 22, 'N', NULL),
  (19, '2026-11-11', 500, 'N', NULL), (20, '2026-11-11', 43, 'N', NULL), (21, '2026-11-11', 61, 'N', NULL),
  (22, '2026-11-13', 71, 'N', '2026-11-13'), (23, '2026-11-13', 31, 'N', '2026-11-13'), (24, '2026-11-13', 62, 'N', NULL), (25, '2026-11-13', 40, 'N', NULL),
  (26, '2026-11-16', 110, 'N', '2026-11-16'), (27, '2026-11-16', 220, 'N', '2026-11-16'), (28, '2026-11-16', 440, 'N', '2026-11-16'),
  (29, '2026-11-17', 5.55, 'N', '2026-11-18'), (30, '2026-11-17', 6.66, 'N', '2026-11-18'),
  (31, '2026-11-19', 15, 'N', NULL), (32, '2026-11-19', 25, 'E', NULL), (33, '2026-11-19', 35, 'S', NULL),
  (34, '2026-10-20', 7, 'N', NULL), (35, '2026-10-20', 8, 'N', NULL),
  (36, '2026-11-24', 12.34, 'N', '2026-11-24'), (37, '2026-11-24', 23.45, 'N', '2026-11-24'), (38, '2026-11-24', 35.79, 'N', NULL)) v (N, DT, VALOR, T, CRED) ORDER BY v.N;
INSERT @mv (DT, VALOR, TIPO) SELECT '2026-11-12', POWER(2, n.N) * 1000 / 100.0, 'N' FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12), (13), (14), (15)) n (N) ORDER BY n.N;

DECLARE @n INT = 1, @id BIGINT;
WHILE @n <= (SELECT MAX(K) FROM @mv)
BEGIN
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, SITUACAO) SELECT @Cta, DT, VALOR, 'BAIXA', CONCAT(N'M', K), CASE TIPO WHEN 'E' THEN 'ESTORNADO' ELSE 'ATIVO' END FROM @mv WHERE K = @n; SET @id = SCOPE_IDENTITY();
    UPDATE @mv SET ID = @id WHERE K = @n;
    IF (SELECT TIPO FROM @mv WHERE K = @n) <> 'S'
    BEGIN
        INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, ID_MOVIMENTO) SELECT @P, DT, @Cta, 'BOLETO', VALOR, ID FROM @mv WHERE K = @n;
        UPDATE @mv SET IDB = (SELECT b.ID_BAIXA FROM FIN.Baixa b WHERE b.ID_MOVIMENTO = @id) WHERE K = @n;
    END;
    SET @n += 1;
END;
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@Cta, '0999', '11', '12345', 'PRODUCAO', 'DMI', '2026-11-01'); SET @V = SCOPE_IDENTITY();
INSERT INTO COBR.Retorno (ID_CONVENIO, HOMOLOGACAO, NUMERO, ARQUIVO, DT_GERACAO, QTD_TITULOS, VALOR_PAGO, HASH_SHA256) VALUES (@V, 0, 1, N'teste', '2026-11-30', 9, 0, REPLICATE('B', 64)); SET @R1 = SCOPE_IDENTITY();
INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS,
       DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, SITUACAO, ID_BAIXA)
SELECT @R1, K, '06', '', CONCAT('2620000', K), CONCAT('X', K), '', CRED, VALOR, '52998224725', N'CLIENTE', 0, 0, 0, 0, 0, VALOR, VALOR, 0, 0, CRED, CRED, '', '', 'PAGAR', '', N'', N'', 0, 0, 'APLICADO', IDB FROM @mv WHERE CRED IS NOT NULL;

-- extrato
SET @Js = (SELECT v.F AS fitid, v.D AS data, v.V AS valor, v.H AS historico FROM (VALUES
  ('A', '2026-11-03', CAST(600 AS DECIMAL(18,2)), 'LIQ.COBRANCA SIMPLES-COB000003'), ('B', '2026-11-04', 500.50, 'PIX'), ('C', '2026-11-05', 3000, 'LIQ.COBRANCA SIMPLES-COB000001'),
  ('D', '2026-11-06', 120, 'LIQ.COBRANCA SIMPLES-COB000002'), ('E1', '2026-11-09', 30.03, 'LIQ.COBRANCA SIMPLES-COB000002'), ('E2', '2026-11-09', 120.12, 'PIX'),
  ('F1', '2026-11-10', 33, 'LIQ.COBRANCA A'), ('F2', '2026-11-10', 33, 'LIQ.COBRANCA B'), ('G1', '2026-11-11', 500, 'PIX'), ('G2', '2026-11-11', 543, 'LIQ.COBRANCA'),
  ('H', '2026-11-12', 327690, 'LIQ.COBRANCA'), ('I', '2026-11-13', 102, 'LIQ.COBRANCA'), ('J', '2026-11-16', 550, 'LIQ.COBRANCA'), ('K', '2026-11-18', 12.21, 'LIQ.COBRANCA'),
  ('L1', '2026-11-19', 40, 'LIQ.COBRANCA'), ('L2', '2026-11-19', 50, 'LIQ.COBRANCA'), ('M', '2026-10-20', 15, 'LIQ.COBRANCA'), ('N', '2026-11-24', 35.79, 'LIQ.COBRANCA'), ('O', '2026-11-03', -600, 'DEBITO')) v (F, D, V, H) FOR JSON PATH);
INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Geral, @NomeArquivo = N'b4d2.ofx', @Hash = 'b4d2b4d2b4d2b4d2b4d2b4d2b4d2b4d2b4d2b4d2b4d2b4d2b4d2b4d2b4d2b4d2', @BancoOfx = '748', @AgenciaOfx = '9217', @ContaOfx = '887766-5', @Linhas = @Js, @AvisosConfirmados = N'ANTES_SALDO_INICIAL';
SELECT @Arq = ID FROM @i;
UPDATE BANCO.Extrato_Linha SET SITUACAO = 'PENDENTE', MOTIVO = N'' WHERE ID_EXTRATO_ARQUIVO = @Arq AND FITID = 'M';   -- a importação já ignora; volta a pendente para conferir a regra
INSERT @r SELECT N'extrato importado, nada conciliado', N'1|19|0', CONCAT(CONVERT(INT, SUCESSO), '|', QTD_NOVAS, '|', QTD_CONCILIADAS) FROM @i;

---------------------------------------------------------------------
-- A regra
---------------------------------------------------------------------
INSERT @o SELECT l.FITID, ISNULL((SELECT CONCAT(MAX(j.ORIGEM), '|', MAX(CONVERT(INT, j.TUDO)), '|', STRING_AGG(m.K, ',') WITHIN GROUP (ORDER BY m.K)) FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@Cta, '2026-10-01', '2026-11-30', 3) j JOIN @mv m ON m.ID = j.ID_MOVIMENTO WHERE j.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA HAVING COUNT(*) > 0), N'-')
       FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_ARQUIVO = @Arq;
INSERT @r SELECT v.C, v.X, (SELECT RES FROM @o WHERE FITID = v.F) FROM (VALUES
  (1, 'A', N'todos os do dia somam a linha', N'DIA|1|1,2,3'), (2, 'B', N'uma combinação só', N'DIA|0|4,6'), (3, 'C', N'há recebimento do mesmo valor: o par vale, não o conjunto', N'-'),
  (4, 'D', N'duas combinações: não sugere', N'-'), (5, 'E1', N'duas linhas no dia, cada uma com o seu conjunto (1)', N'DIA|0|13,14'), (6, 'E2', N'duas linhas no dia, cada uma com o seu conjunto (2)', N'DIA|0|15,16'),
  (7, 'F1', N'o mesmo conjunto serve a duas linhas: nenhuma (1)', N'-'), (8, 'F2', N'o mesmo conjunto serve a duas linhas: nenhuma (2)', N'-'), (9, 'G2', N'recebimento que tem linha própria no dia não entra na soma', N'-'),
  (10, 'H', N'16 recebimentos com o limite em 15: não procura', N'-'), (11, 'I', N'retorno decide quando o dia tem duas combinações', N'RETORNO|1|22,23'), (12, 'J', N'parte dos boletos do retorno', N'RETORNO|0|26,28'),
  (13, 'K', N'vale a data do crédito do retorno', N'RETORNO|1|29,30'), (14, 'L1', N'estornado não entra', N'-'), (15, 'L2', N'movimento sem conta a receber não entra', N'-'), (16, 'M', N'antes do saldo inicial não entra', N'-'),
  (17, 'N', N'retorno aparece mesmo com um par de valor igual', N'RETORNO|1|36,37'), (18, 'O', N'débito não entra', N'-')) v (N, F, C, X) ORDER BY v.N;
INSERT @r SELECT N'só o período pedido', N'1', CONVERT(NVARCHAR(5), COUNT(DISTINCT ID_EXTRATO_LINHA)) FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@Cta, '2026-11-04', '2026-11-05', 3);

---------------------------------------------------------------------
-- O parâmetro
---------------------------------------------------------------------
SET @Ln = (SELECT ID_EXTRATO_LINHA FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq AND FITID = 'H');
UPDATE SIS.Parametro SET VALOR = N'16' WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX';
INSERT @r SELECT N'limite 16: acha, nas duas metades', N'39,54', STRING_AGG(m.K, ',') WITHIN GROUP (ORDER BY m.K) FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@Cta, '2026-11-12', '2026-11-12', 3) j JOIN @mv m ON m.ID = j.ID_MOVIMENTO;
UPDATE SIS.Parametro SET VALOR = N'99' WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX';
INSERT @r SELECT N'limite acima de 20 vale 20', N'2', CONVERT(NVARCHAR(5), COUNT(*)) FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@Cta, '2026-11-12', '2026-11-12', 3);
UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX';
INSERT @r SELECT N'0 = não sugere', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@Cta, '2026-10-01', '2026-11-30', 3);
UPDATE SIS.Parametro SET VALOR = N'15' WHERE CHAVE = 'BANCO_CONCILIA_SOMA_MAX';
UPDATE BANCO.Extrato_Linha SET VALOR = 655350 WHERE ID_EXTRATO_LINHA = @Ln;
INSERT @r SELECT N'todos somam: a quantidade não limita', N'16|1', CONCAT(COUNT(*), '|', MIN(CONVERT(INT, TUDO))) FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@Cta, '2026-11-12', '2026-11-12', 3);
UPDATE BANCO.Extrato_Linha SET VALOR = 327690 WHERE ID_EXTRATO_LINHA = @Ln;

---------------------------------------------------------------------
-- Lista e resumo da tela
---------------------------------------------------------------------
INSERT #ls EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = @Geral, @IdConta = @Cta, @De = '2026-10-01', @Ate = '2026-11-30';
INSERT @r SELECT N'lista: linha A com o conjunto', N'0|3|DIA|1|300.00|Cliente B4d2', CONCAT(C14, '|', C24, '|', C25, '|', C26, '|', JSON_VALUE(C27, '$[0].valor'), '|', JSON_VALUE(C27, '$[0].pessoa')) FROM #ls WHERE C07 = 'A';
INSERT @r SELECT N'lista: linha sem conjunto', N'0||0|[]', CONCAT(C24, '|', C25, '|', C26, '|', C27) FROM #ls WHERE C07 = 'D';
DELETE #ls; INSERT #ls EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = @Geral, @IdConta = @Cta, @De = '2026-10-01', @Ate = '2026-11-30', @Situacao = 'SUGESTAO';
INSERT @r SELECT N'lista: filtro com sugestão', N'A,B,C,E1,E2,G1,I,J,K,N', STRING_AGG(C07, ',') WITHIN GROUP (ORDER BY C07) FROM #ls;
DELETE #ls; INSERT #ls EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = @Geral, @IdConta = @Cta, @De = '2026-10-01', @Ate = '2026-11-30', @Situacao = 'SEM_PAR';
INSERT @r SELECT N'lista: filtro sem par', N'D,F1,F2,G2,H,L1,L2,M,O', STRING_AGG(C07, ',') WITHIN GROUP (ORDER BY C07) FROM #ls;
INSERT #rs EXEC BANCO.BANCO_Conciliacao_Resumo @IdUsuario = @Geral, @IdConta = @Cta, @De = '2026-10-01', @Ate = '2026-11-30';
INSERT @r SELECT N'resumo igual à lista: pendentes, com sugestão, sem par, conjuntos', N'19|10|9|8', CONCAT(C11, '|', C12, '|', C13, '|', C39) FROM #rs;

---------------------------------------------------------------------
-- Nada concilia sozinho; confirmar usa a rotina que já existe
---------------------------------------------------------------------
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'BANCO_CONCILIA_AUTOMATICA';
DECLARE @a TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_CONTA INT, QTD_CONCILIADAS INT, QTD_SUGESTOES INT, QTD_SEM_PAR INT);
INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Geral, @IdConta = @Cta;
INSERT @r SELECT N'automática não toca nos conjuntos', N'7', CONVERT(NVARCHAR(5), COUNT(*)) FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq AND SITUACAO = 'PENDENTE' AND FITID IN ('A', 'B', 'E1', 'E2', 'I', 'J', 'K');
SET @Ln = (SELECT ID_EXTRATO_LINHA FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq AND FITID = 'J');
SET @Ids = (SELECT STRING_AGG(CONVERT(NVARCHAR(MAX), ID_MOVIMENTO), N',') FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@Cta, '2026-11-16', '2026-11-16', 3));
INSERT @cf EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Geral, @IdExtratoLinha = @Ln, @Movimentos = @Ids;
INSERT @r SELECT N'confirmar o conjunto com um clique, sem aviso', N'1|2|550.00|0', CONCAT(CONVERT(INT, SUCESSO), '|', QTD_MOVIMENTOS, '|', SOMA, '|', CONVERT(INT, PENDENTE)) FROM @cf;
INSERT @r SELECT N'os dois recebimentos ficaram com a linha; o outro continua livre', N'2|1', CONCAT((SELECT COUNT(*) FROM BANCO.Movimento WHERE ID_EXTRATO_LINHA = @Ln AND CONCILIADO = 1), '|', (SELECT COUNT(*) FROM BANCO.Movimento m JOIN @mv v ON v.ID = m.ID_MOVIMENTO WHERE v.K = 27 AND m.CONCILIADO = 0));
INSERT @r SELECT N'depois de confirmar, a sugestão some', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@Cta, '2026-11-16', '2026-11-16', 3);
INSERT @r SELECT N'nenhum erro técnico no caminho', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));
IF @@TRANCOUNT > 0 ROLLBACK;
DROP TABLE IF EXISTS #ls; DROP TABLE IF EXISTS #rs;

SELECT N, CASO, ESPERADO, OBTIDO, 'FALHOU' AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
