/*******************************************************************************
  Teste       : P09c - pagamento a maior pela linha do extrato e pelo boleto do
                retorno, com os encargos primeiro; regra CREDITO_CLIENTE da
                conferência diária
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0). Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(150), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(900));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @SoVe INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'claude.sover');
DECLARE @Hoje DATE = SYSDATETIME(), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @E INT, @K INT, @C INT, @CC INT, @PL INT, @L BIGINT, @V INT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748'), @Imp BIGINT, @X1 BIGINT, @X2 BIGINT, @X3 BIGINT, @X4 BIGINT, @Rt BIGINT, @I1 BIGINT, @I2 BIGINT, @I3 BIGINT, @I4 BIGINT;
DECLARE @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @P4 BIGINT, @P5 BIGINT, @P6 BIGINT, @Ok BIT, @Pe BIT, @Msg NVARCHAR(400), @Mv BIGINT, @Bx BIGINT, @Enc DECIMAL(18,2), @Lista NVARCHAR(100), @Lib DECIMAL(18,2);
DECLARE @it TABLE (ID_RETORNO_ITEM BIGINT, PODE BIT);
DECLARE @t TABLE (ORDEM INT IDENTITY(1,1), ID_RETORNO_ITEM BIGINT, ID_RETORNO BIGINT, RETORNO INT, EMPRESA NVARCHAR(200), HOMOLOGACAO BIT, ACAO VARCHAR(15), CODIGO VARCHAR(40), SITUACAO VARCHAR(12), TIPO VARCHAR(10), PAGO BIT, MENSAGEM NVARCHAR(400), ID_BOLETO BIGINT,
       NOSSO_NUMERO VARCHAR(20), CLIENTE NVARCHAR(150), PARCELA INT, QTD_PARCELAS INT, DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), VALOR_PAGO DECIMAL(18,2), DT_OCORRENCIA DATE, DT_CREDITO DATE, ID_LANCAMENTO BIGINT, SALDO_PARCELA DECIMAL(18,2),
       MOTIVO_RESOLVIDO NVARCHAR(400), DT_RESOLVIDO DATETIME2(0), USUARIO_RESOLVIDO NVARCHAR(100), PODE_ESCOLHER BIT, PODE_BAIXAR BIT, PODE_RESOLVER BIT, PODE_REABRIR BIT, RETORNO_NOME NVARCHAR(40), PODE_A_MAIOR BIT);

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('FIN_RECEBER', 'BANCO_CONCILIACAO', 'COBR_CONVENIO', 'COBR_BOLETO', 'FIN_CREDITO');
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_CREDITO_CLIENTE';
UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'FIN_BAIXA_CARENCIA_DIAS';
UPDATE SIS.Parametro SET VALOR = N'2.00' WHERE CHAVE = 'FIN_BAIXA_MULTA_PERC';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa P09c Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi P09c', 'CORRENTE', @Banco, '12345', '6'); SET @K = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente P09c', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C, 'EMAIL', N'cliente@exemplo.com.br', 1, 1);
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99807', 'OBRA', N'Obra P09c', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PL = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL) VALUES ('R', @E, @CC, @C, @PL, DATEADD(DAY, -90, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -90, @Hoje)), MONTH(DATEADD(DAY, -90, @Hoje)), 1), N'Mensal P09c', 6000); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) SELECT @L, v.N, 6, DATEADD(DAY, v.D, @Hoje), 1000 FROM (VALUES (1, 5), (2, -40), (3, 10), (4, 20), (5, 30), (6, 60)) v (N, D);
SELECT @P1 = MAX(CASE NUMERO WHEN 1 THEN ID_PARCELA END), @P2 = MAX(CASE NUMERO WHEN 2 THEN ID_PARCELA END), @P3 = MAX(CASE NUMERO WHEN 3 THEN ID_PARCELA END), @P4 = MAX(CASE NUMERO WHEN 4 THEN ID_PARCELA END), @P5 = MAX(CASE NUMERO WHEN 5 THEN ID_PARCELA END), @P6 = MAX(CASE NUMERO WHEN 6 THEN ID_PARCELA END) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L;

-- 1) Linha do extrato
INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256) VALUES (@K, N'p09c.ofx', REPLICATE('9', 64)); SET @Imp = SCOPE_IDENTITY();
INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Imp, @K, 'P09-1', @Hoje, 1300, N'PIX RECEBIDO'), (@Imp, @K, 'P09-2', @Hoje, 1500, N'PIX RECEBIDO'), (@Imp, @K, 'P09-3', @Hoje, 2200, N'PIX RECEBIDO'), (@Imp, @K, 'P09-4', @Hoje, 900, N'PIX RECEBIDO');
SELECT @X1 = MAX(CASE FITID WHEN 'P09-1' THEN ID_EXTRATO_LINHA END), @X2 = MAX(CASE FITID WHEN 'P09-2' THEN ID_EXTRATO_LINHA END), @X3 = MAX(CASE FITID WHEN 'P09-3' THEN ID_EXTRATO_LINHA END), @X4 = MAX(CASE FITID WHEN 'P09-4' THEN ID_EXTRATO_LINHA END) FROM BANCO.Extrato_Linha WHERE ID_CONTA = @K;
SET @Lista = CONVERT(NVARCHAR(20), @P1);
EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Geral, @IdExtratoLinha = @X1, @Parcelas = @Lista, @Forma = 'PIX', @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pe OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'extrato 1.300,00 para parcela de 1.000,00: prévia pede a confirmação', N'1|1', CONCAT(@Ok, '|', @Pe, CASE WHEN @Ok = 0 THEN @Msg END);
EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Geral, @IdExtratoLinha = @X1, @Parcelas = @Lista, @Forma = 'PIX', @AvisosConfirmados = N'CREDITO_GERAR', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdMovimentoSaida = @Mv OUTPUT;
INSERT @r SELECT N'baixa e concilia pelo valor da linha; crédito de 300,00', N'1|Conta baixada e linha conciliada. Crédito do cliente: 300,00.|1300.00|1|PAGA|300.00', CONCAT(@Ok, '|', @Msg, '|', m.VALOR, '|', m.CONCILIADO, '|', (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @P1), '|', (SELECT SUM(SALDO) FROM FIN.vw_FIN_Credito WHERE ID_PARCELA_ORIGEM = @P1)) FROM (SELECT 1 AS U) u LEFT JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = @Mv;
SELECT @Enc = s.MULTA + s.JUROS FROM FIN.fn_FIN_Baixa_Sugerir(@P2, @Hoje, NULL) s;
SET @Lista = CONVERT(NVARCHAR(20), @P2);
EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Geral, @IdExtratoLinha = @X2, @Parcelas = @Lista, @Forma = 'PIX', @AvisosConfirmados = N'CREDITO_GERAR', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdMovimentoSaida = @Mv OUTPUT;
INSERT @r SELECT N'parcela atrasada: multa e juros primeiro, o resto é crédito', CONCAT(N'1|', @Enc, N'|', 500 - @Enc), CONCAT(@Ok, CASE WHEN @Ok = 0 THEN @Msg END, '|', b.JUROS + b.MULTA, '|', v.VALOR) FROM (SELECT 1 AS U) u LEFT JOIN FIN.Baixa b ON b.ID_PARCELA = @P2 LEFT JOIN FIN.vw_FIN_Credito v ON v.ID_PARCELA_ORIGEM = @P2;
SET @Lista = CONCAT(@P3, ',', @P4);
EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Geral, @IdExtratoLinha = @X3, @Parcelas = @Lista, @Forma = 'PIX', @AvisosConfirmados = N'CREDITO_GERAR', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'duas contas com sobra: continua recusando', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'O saldo das contas escolhidas%' THEN 'S' ELSE @Msg END);
SET @Lista = CONVERT(NVARCHAR(20), @P3);
EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Geral, @IdExtratoLinha = @X4, @Parcelas = @Lista, @Forma = 'PIX', @AvisosConfirmados = N'CREDITO_GERAR', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'linha menor que a parcela: continua recusando', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'O saldo das contas escolhidas%' THEN 'S' ELSE @Msg END);
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_CREDITO_CLIENTE';
EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Geral, @IdExtratoLinha = @X3, @Parcelas = @Lista, @Forma = 'PIX', @AvisosConfirmados = N'CREDITO_GERAR', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'parâmetro desligado: recusa como antes', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'O saldo das contas escolhidas%' THEN 'S' ELSE @Msg END);
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_CREDITO_CLIENTE';

-- 2) Boleto pago a maior
DECLARE @m TABLE (ID_PARCELA BIGINT, ID_BOLETO BIGINT, SITUACAO VARCHAR(8), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), CLIENTE NVARCHAR(150), PARCELA SMALLINT, QTD_PARCELAS SMALLINT,
                  DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), NOSSO_NUMERO VARCHAR(11), LINHA_DIGITAVEL VARCHAR(47), SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400));
SET @Lista = CONCAT(N'[', @P4, N',', @P5, N',', @P6, N']');
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @Lista, @SomenteConferir = 0;
UPDATE COBR.Boleto SET SITUACAO = 'REGISTRADO' WHERE ID_PARCELA IN (@P4, @P5, @P6);
INSERT @r SELECT N'preparo: 3 boletos', N'3', CONCAT(COUNT(ID_BOLETO), MAX(CASE WHEN ID_BOLETO IS NULL THEN MENSAGEM END)) FROM @m;
INSERT INTO COBR.Retorno (ID_CONVENIO, HOMOLOGACAO, NUMERO, ARQUIVO, DT_GERACAO, QTD_TITULOS, VALOR_PAGO, HASH_SHA256) VALUES (@V, 0, 7, N'teste', '2026-12-22', 9, 0, REPLICATE('9', 64)); SET @Rt = SCOPE_IDENTITY();
-- 1: 1.150 por 1.000; 2: 1.100 com 30 de juros do banco; 3: pago a menos; 4: a mais, mas o crédito só cai amanhã
INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS,
       DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID, ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, SITUACAO)
SELECT @Rt, v.N, '06', '', b.NOSSO_NUMERO, 'P09', '', b.DT_VENCIMENTO, 1000, '52998224725', N'CLIENTE P09C', 0, v.ACR, 0, 0, 0, v.PAGO, v.PAGO, 0, 0, @Hoje, DATEADD(DAY, v.D, @Hoje), '', '', b.ID_BOLETO, 'CONFERIR', 'VALOR_NAO_FECHA', N'O valor pago não fecha.', N'', 0, v.ACR, 'PENDENTE'
FROM (VALUES (1, 1150, 0, 0), (2, 1100, 30, 0), (3, 900, 0, 0), (4, 1200, 0, 1)) v (N, PAGO, ACR, D) INNER JOIN COBR.Boleto b ON b.ID_PARCELA = CASE v.N WHEN 1 THEN @P4 WHEN 2 THEN @P5 ELSE @P6 END;
SELECT @I1 = MAX(CASE LINHA WHEN 1 THEN ID_RETORNO_ITEM END), @I2 = MAX(CASE LINHA WHEN 2 THEN ID_RETORNO_ITEM END), @I3 = MAX(CASE LINHA WHEN 3 THEN ID_RETORNO_ITEM END), @I4 = MAX(CASE LINHA WHEN 4 THEN ID_RETORNO_ITEM END) FROM COBR.Retorno_Item WHERE ID_RETORNO = @Rt;
INSERT @t EXEC COBR.COBR_Retorno_Item_Listar @IdUsuario = @Geral, @IdRetorno = @Rt;
INSERT @r SELECT N'quais podem: pago a mais e com o crédito na conta', N'1,2', ISNULL(STRING_AGG(CASE ID_RETORNO_ITEM WHEN @I1 THEN '1' WHEN @I2 THEN '2' WHEN @I3 THEN '3' ELSE '4' END, ',') WITHIN GROUP (ORDER BY ID_RETORNO_ITEM), '-') FROM @t WHERE PODE_A_MAIOR = 1;
EXEC COBR.COBR_Retorno_A_Maior_Baixar @IdUsuario = @Geral, @IdRetornoItem = @I1, @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'prévia: explica os valores e não grava', N'1|Pago R$ 1.150,00: R$ 1.000,00 da parcela e R$ 150,00 de crédito para Cliente P09c.|PENDENTE|CONFERIR|REGISTRADO', CONCAT(@Ok, '|', @Msg, '|', i.SITUACAO, '|', i.ACAO, '|', b.SITUACAO) FROM COBR.Retorno_Item i JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE i.ID_RETORNO_ITEM = @I1;
EXEC COBR.COBR_Retorno_A_Maior_Baixar @IdUsuario = @Geral, @IdRetornoItem = @I1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'baixa pelo valor do banco, boleto liquidado, crédito gerado', N'1|APLICADO|LIQUIDADO|1150.00|150.00', CONCAT(@Ok, CASE WHEN @Ok = 0 THEN @Msg END, '|', i.SITUACAO, '|', b.SITUACAO, '|', (SELECT m.VALOR FROM BANCO.Movimento m JOIN FIN.Baixa x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO WHERE x.ID_BAIXA = i.ID_BAIXA), '|', (SELECT SALDO FROM FIN.vw_FIN_Credito WHERE ID_BAIXA_ORIGEM = i.ID_BAIXA))
FROM COBR.Retorno_Item i JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE i.ID_RETORNO_ITEM = @I1;
EXEC COBR.COBR_Retorno_A_Maior_Baixar @IdUsuario = @Geral, @IdRetornoItem = @I1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'de novo: recusa', N'0|Este título não é um pagamento a maior esperando a baixa.', CONCAT(@Ok, '|', @Msg);
EXEC COBR.COBR_Retorno_A_Maior_Baixar @IdUsuario = @Geral, @IdRetornoItem = @I2, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'com juros e multa do banco: ficam na parcela, o resto é crédito', N'1|30.00|70.00', CONCAT(@Ok, CASE WHEN @Ok = 0 THEN @Msg END, '|', b.JUROS + b.MULTA, '|', v.VALOR) FROM COBR.Retorno_Item i LEFT JOIN FIN.Baixa b ON b.ID_BAIXA = i.ID_BAIXA LEFT JOIN FIN.vw_FIN_Credito v ON v.ID_BAIXA_ORIGEM = i.ID_BAIXA WHERE i.ID_RETORNO_ITEM = @I2;
EXEC COBR.COBR_Retorno_A_Maior_Baixar @IdUsuario = @Geral, @IdRetornoItem = @I3, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'pago a menos: recusa', N'0', CONCAT(@Ok, '');
IF @SoVe IS NOT NULL
BEGIN
    EXEC COBR.COBR_Retorno_A_Maior_Baixar @IdUsuario = @SoVe, @IdRetornoItem = @I3, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'quem só vê: não baixa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'Você não tem permissão%' THEN 'S' ELSE @Msg END);
END;

-- 3) Conferência diária
INSERT @r SELECT N'conferência: tudo certo, nada a dizer dos créditos', N'0', CONCAT(COUNT(*), MAX(f.DESCRICAO)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) f WHERE f.REGRA = 'CREDITO_CLIENTE' OPTION (RECOMPILE);
UPDATE FIN.Credito SET VALOR = VALOR + 1 WHERE ID_BAIXA_ORIGEM = @Bx;
INSERT @r SELECT N'conferência: crédito com valor diferente da baixa', N'1|S', CONCAT(COUNT(*), '|', MAX(CASE WHEN f.LINK LIKE 'fin/lancamento.html?tipo=R&id=%' THEN 'S' END)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) f WHERE f.REGRA = 'CREDITO_CLIENTE' OPTION (RECOMPILE);
IF @@TRANCOUNT > 0 ROLLBACK;

INSERT @r SELECT N'nenhum erro registrado', N'0', CONCAT(COUNT(*), MAX(ROTINA + N': ' + MENSAGEM)) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND (ROTINA LIKE N'%A_Maior%' OR ROTINA LIKE N'%FIN_Baixa%' OR ROTINA LIKE N'%Conciliacao_Baixar%');
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT COUNT(*) AS TESTES, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
GO
