/*******************************************************************************
  Teste       : B5e - janela Retorno da tela Boletos: pendentes, histórico, dar por resolvido, reabrir,
                busca de outra parcela e a marca do site na sugestão
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(600));
DECLARE @Ls TABLE (ID_RETORNO_ITEM BIGINT, ID_RETORNO BIGINT, RETORNO INT, EMPRESA NVARCHAR(200), NOSSO_NUMERO VARCHAR(20), CLIENTE NVARCHAR(40), CPF_CNPJ VARCHAR(14), DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), MULTA DECIMAL(18,2), JUROS DECIMAL(18,2), VALOR_PAGO DECIMAL(18,2),
       DT_OCORRENCIA DATE, DT_CREDITO DATE, CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), ID_PARCELA_SUGERIDA BIGINT, PARCELAS NVARCHAR(MAX));
DECLARE @p TABLE (SEQ INT PRIMARY KEY, ID BIGINT); DECLARE @i TABLE (K CHAR(1) PRIMARY KEY, ID BIGINT);
DECLARE @s TABLE (S BIT, M NVARCHAR(400), ID BIGINT);
DECLARE @t TABLE (ORDEM INT IDENTITY(1,1), ID_RETORNO_ITEM BIGINT, ID_RETORNO BIGINT, RETORNO INT, EMPRESA NVARCHAR(200), HOMOLOGACAO BIT, ACAO VARCHAR(15), CODIGO VARCHAR(40), SITUACAO VARCHAR(12), TIPO VARCHAR(10), PAGO BIT, MENSAGEM NVARCHAR(400), ID_BOLETO BIGINT,
       NOSSO_NUMERO VARCHAR(20), CLIENTE NVARCHAR(150), PARCELA INT, QTD_PARCELAS INT, DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), VALOR_PAGO DECIMAL(18,2), DT_OCORRENCIA DATE, DT_CREDITO DATE, ID_LANCAMENTO BIGINT, SALDO_PARCELA DECIMAL(18,2),
       MOTIVO_RESOLVIDO NVARCHAR(400), DT_RESOLVIDO DATETIME2(0), USUARIO_RESOLVIDO NVARCHAR(100), PODE_ESCOLHER BIT, PODE_BAIXAR BIT, PODE_RESOLVER BIT, PODE_REABRIR BIT, RETORNO_NOME NVARCHAR(40), PODE_A_MAIOR BIT);
DECLARE @h TABLE (ORDEM INT IDENTITY(1,1), ID_RETORNO BIGINT, ID_CONVENIO INT, EMPRESA NVARCHAR(200), HOMOLOGACAO BIT, NUMERO INT, ARQUIVO NVARCHAR(260), DT_GERACAO DATETIME2(0), DT_CRIACAO DATETIME2(0), USUARIO_CRIACAO NVARCHAR(100), QTD_TITULOS INT, VALOR_PAGO DECIMAL(18,2),
       QTD_REGISTRADOS INT, QTD_RECUSADOS INT, QTD_BAIXADOS INT, QTD_PAGOS INT, QTD_PENDENTES INT, QTD_TOTAL INT, ORIGEM VARCHAR(5), NOME NVARCHAR(40));
DECLARE @b TABLE (ORDEM INT IDENTITY(1,1), ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, NUMERO INT, QTD_PARCELAS INT, DT_VENCIMENTO DATE, SALDO DECIMAL(18,2), CLIENTE NVARCHAR(150), HISTORICO NVARCHAR(500), MESMO_CLIENTE BIT, DO_SITE BIT, JA_RECEBIDA BIT, PODE BIT, MOTIVO NVARCHAR(400));
DECLARE @Bo BIGINT;
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @E INT, @E2 INT, @K INT, @V INT, @C INT, @C2 INT, @CC INT, @CC2 INT, @PL INT, @L BIGINT, @L2 BIGINT, @L3 BIGINT, @R1 BIGINT, @It BIGINT, @Pa BIGINT, @P3 BIGINT, @Bx BIGINT, @B0 BIGINT, @Ok BIT, @M NVARCHAR(400), @A NVARCHAR(400), @Pe BIT, @Fin INT;
DECLARE @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748'), @UltErro BIGINT = (SELECT ISNULL(MAX(ID_LOG_ERRO), 0) FROM SIS.Log_Erro);

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_TRAVA_DATAS_ATIVA';   -- as datas do arquivo são fixas
UPDATE SIS.Parametro SET VALOR = N'3' WHERE CHAVE = 'BANCO_CONCILIA_DIAS_TOLERANCIA';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B4a Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B4a', 'CORRENTE', @Banco, '12.345', '6'); SET @K = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente B4a', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99841', 'OBRA', N'Obra B4a', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PL = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, CHAVE_PIX) VALUES (@K, '0999', '11', '12345', 'PRODUCAO', 'DMI', '2026-12-01', '123e4567-e89b-12d3-a456-426614174000'); SET @V = SCOPE_IDENTITY();
UPDATE COBR.Convenio SET MULTA_PERC = 2 WHERE ID_CONVENIO = @V;
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Cliente sem CPF', '', 1, 1); SET @C2 = SCOPE_IDENTITY();
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Outra Empresa B4d Ltda', '11444777000161'); SET @E2 = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99842', 'OBRA', N'Obra B4d', @E2, 1); SET @CC2 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @CC, @PL, '2026-12-01', '2026-12-01', 1332, N'Apto 101'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C2, @CC, @PL, '2026-12-01', '2026-12-01', 300, N'Sala 2'); SET @L2 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E2, @C, @CC2, @PL, '2026-12-01', '2026-12-01', 116, N'Outra empresa'); SET @L3 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 6, '2026-12-22', 116), (@L, 2, 6, '2027-01-22', 116), (@L, 3, 6, '2026-12-21', 200), (@L, 5, 6, '2026-12-10', 400), (@L, 6, 6, '2026-12-05', 500), (@L2, 1, 1, '2026-12-20', 300), (@L3, 1, 1, '2026-12-22', 116);
INSERT @p SELECT CASE ID_LANCAMENTO WHEN @L THEN NUMERO WHEN @L2 THEN 4 ELSE 7 END, ID_PARCELA FROM FIN.Parcela WHERE ID_LANCAMENTO IN (@L, @L2, @L3);
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL) SELECT ID, '2026-12-22', @K, 'PIX', 200 FROM @p WHERE SEQ = 3; SET @B0 = SCOPE_IDENTITY();
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL) SELECT ID, '2026-12-15', @K, 'PIX', 50 FROM @p WHERE SEQ = 6;
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ,
       BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, q.ID, @L, @E, @C, 'CNAB240', 'REGISTRADO', n.NN, 5, 6, '2026-12-01', '2026-12-10', 400, 'DMI', '0999', '11', '12345', N'Empresa B4a', '11222333000181', N'Rua Um, 10', N'Cliente B4a', '52998224725', N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM @p q CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', 2026, 2, 5) AS NN) n CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', 400, '2026-12-10') c WHERE q.SEQ = 5;

INSERT INTO COBR.Retorno (ID_CONVENIO, HOMOLOGACAO, NUMERO, ARQUIVO, DT_GERACAO, QTD_TITULOS, VALOR_PAGO, HASH_SHA256) VALUES (@V, 0, 7, N'teste', '2026-12-22', 9, 0, REPLICATE('A', 64)); SET @R1 = SCOPE_IDENTITY();
INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS,
       DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, SITUACAO)
SELECT @R1, v.N, '06', '', v.NN, CHAR(64 + v.N), '', v.VENC, v.VALOR, v.DOC, N'CLIENTE DO BANCO', 0, v.ACR, v.DESCO, 0, 0, v.VALOR + v.ACR, v.VALOR + v.ACR, 0, 0, '2026-12-22', v.CRED, '', '', 'DE_FORA', '', N'Boleto emitido fora do SisCMJ. Pago.', N'', 0, 0, 'PENDENTE'
FROM (VALUES (1, '261000167', CAST('2026-12-22' AS DATE), 116, '52998224725', 0, 0, CAST('2026-12-22' AS DATE)), (2, '261000175', '2026-12-21', 200, '52998224725', 0, 0, '2026-12-22'), (3, '261000183', '2026-12-20', 300, '11144477735', 0, 0, '2026-12-22'),
             (4, '261000191', '2026-12-10', 400, '52998224725', 12, 0, '2026-12-22'), (5, '261000205', '2026-12-05', 500, '52998224725', 0, 0, '2026-12-22'), (6, '261000167', '2026-12-22', 116, '52998224725', 0, 0, '2026-12-22'),
             (7, '261000213', '2026-12-22', 116, '52998224725', 0, 0, '2099-12-24'), (8, '261000221', '2026-12-22', 116, '52998224725', 0, 5, '2026-12-22'), (9, '261000230', '2026-12-22', 116, '52998224725', 0, 0, '2026-12-22')) v (N, NN, VENC, VALOR, DOC, ACR, DESCO, CRED);
INSERT @i SELECT SEU_NUMERO, ID_RETORNO_ITEM FROM COBR.Retorno_Item WHERE ID_RETORNO = @R1;

-- títulos de um boleto do SisCMJ (parcela 5, R$ 400,00): J saldo diferente, K valor não fecha, L crédito futuro, M só falta baixar, N ativo no banco (sem pagamento), O dados não batem, P registro já aplicado
SET @Bo = (SELECT ID_BOLETO FROM COBR.Boleto WHERE ID_CONVENIO = @V);
INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS,
       DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID, ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, SITUACAO)
SELECT @R1, v.N, v.MOV, '', '262000051', v.K, '', '2026-12-10', 400, '52998224725', N'CLIENTE DO BANCO', 0, 0, 0, 0, 0, v.PAGO, v.PAGO, 0, 0, '2026-12-22', CAST(v.CRED AS DATE), '', '', @Bo, v.ACAO, v.COD, v.MSG, N'', 0, 0, v.SIT
FROM (VALUES (20, 'J', '06', 400, '2026-12-22', 'PAGAR', 'SALDO_DIFERENTE', N'Pago no banco. O saldo mudou.', 'PENDENTE'), (21, 'K', '06', 390, '2026-12-22', 'CONFERIR', 'VALOR_NAO_FECHA', N'Pago. O valor pago não fecha.', 'PENDENTE'),
             (22, 'L', '06', 400, '2099-12-24', 'PAGAR', '', N'Pago.', 'PENDENTE'), (23, 'M', '06', 400, '2026-12-22', 'PAGAR', '', N'Pago.', 'PENDENTE'), (24, 'N', '02', 0, NULL, 'CONFERIR', 'ATIVO_NO_BANCO', N'Registrado no banco.', 'PENDENTE'),
             (25, 'O', '06', 400, '2026-12-22', 'CONFERIR', 'DADOS_NAO_BATEM', N'Pago. Dados diferentes.', 'PENDENTE'), (26, 'P', '02', 0, NULL, 'REGISTRAR', '', N'Registrado no banco.', 'APLICADO')) v (N, K, MOV, PAGO, CRED, ACAO, COD, MSG, SIT);
INSERT @i SELECT SEU_NUMERO, ID_RETORNO_ITEM FROM COBR.Retorno_Item WHERE ID_RETORNO = @R1 AND LINHA >= 20;

-- 1) pendentes e histórico
INSERT @t EXEC COBR.COBR_Retorno_Item_Listar @IdUsuario = @Geral; DELETE FROM @t WHERE ID_RETORNO <> @R1;
INSERT @r SELECT N'pendentes: o tipo de cada um', N'A:DE_FORA,B:DE_FORA,C:DE_FORA,D:DE_FORA,E:DE_FORA,F:DE_FORA,G:DE_FORA,H:DE_FORA,I:DE_FORA,J:BAIXAR,K:CONFERIR,L:ESPERA,M:BAIXAR,N:CONFERIR,O:CONFERIR', STRING_AGG(CONCAT(i.K, ':', t.TIPO), ',') WITHIN GROUP (ORDER BY i.K) FROM @t t JOIN @i i ON i.ID = t.ID_RETORNO_ITEM;
INSERT @r SELECT N'quem pode escolher a parcela, baixar e dar por resolvido', N'ABCDEFI|JM|ABCDEFGHIJKNO', CONCAT(STRING_AGG(CASE WHEN t.PODE_ESCOLHER = 1 THEN i.K END, '') WITHIN GROUP (ORDER BY i.K), '|', STRING_AGG(CASE WHEN t.PODE_BAIXAR = 1 THEN i.K END, '') WITHIN GROUP (ORDER BY i.K), '|', STRING_AGG(CASE WHEN t.PODE_RESOLVER = 1 THEN i.K END, '') WITHIN GROUP (ORDER BY i.K)) FROM @t t JOIN @i i ON i.ID = t.ID_RETORNO_ITEM;
INSERT @r SELECT N'a que espera o crédito vem por último e diz a data', N'S|O crédito só cai em 24/12/2099: a baixa é feita sozinha a partir desse dia.', CONCAT(CASE WHEN t.ORDEM = (SELECT MAX(ORDEM) FROM @t) THEN 'S' ELSE 'N' END, '|', t.MENSAGEM) FROM @t t JOIN @i i ON i.ID = t.ID_RETORNO_ITEM WHERE i.K = 'L';
INSERT @r SELECT N'boleto do SisCMJ: saldo da parcela, cliente do cadastro e conta', N'400.00|Cliente B4a|S', CONCAT(t.SALDO_PARCELA, '|', t.CLIENTE, '|', CASE WHEN t.ID_LANCAMENTO = @L THEN 'S' ELSE 'N' END) FROM @t t JOIN @i i ON i.ID = t.ID_RETORNO_ITEM WHERE i.K = 'J'; DELETE @t;
INSERT @t EXEC COBR.COBR_Retorno_Item_Listar @IdUsuario = @Geral, @IdRetorno = @R1;
INSERT @r SELECT N'um retorno: tudo o que ele trouxe, também o já aplicado', N'16|1', CONCAT(COUNT(*), '|', SUM(CASE WHEN TIPO = '' THEN 1 ELSE 0 END)) FROM @t; DELETE @t;
INSERT @h EXEC COBR.COBR_Retorno_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'histórico: contagens do retorno', N'1|7|1|0|0|14|15', CONCAT(COUNT(*), '|', MAX(NUMERO), '|', MAX(QTD_REGISTRADOS), '|', MAX(QTD_RECUSADOS), '|', MAX(QTD_BAIXADOS), '|', MAX(QTD_PAGOS), '|', MAX(QTD_PENDENTES)) FROM @h;

-- 2) o boleto com pagamento a conferir conta como pago no banco
UPDATE COBR.Retorno_Item SET SITUACAO = 'APLICADO' WHERE ID_RETORNO = @R1 AND SEU_NUMERO IN ('J', 'L', 'M', 'O');
INSERT @r SELECT N'pagamento a conferir: o boleto já aparece como pago no banco', N'O banco já informou o pagamento. Pago. O valor pago não fecha.', (SELECT TEXTO FROM COBR.fn_COBR_Boleto_Pago_Pendente(@Bo));
UPDATE COBR.Retorno_Item SET CODIGO = 'PAGO_DUAS_VEZES' WHERE ID_RETORNO = @R1 AND SEU_NUMERO = 'K';
INSERT @r SELECT N'pago em dobro não conta como falta baixar', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM COBR.fn_COBR_Boleto_Pago_Pendente(@Bo);
UPDATE COBR.Retorno_Item SET CODIGO = 'VALOR_NAO_FECHA', SITUACAO = 'APLICADO' WHERE ID_RETORNO = @R1 AND SEU_NUMERO = 'K';
INSERT @r SELECT N'registro a conferir não é pagamento', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM COBR.fn_COBR_Boleto_Pago_Pendente(@Bo);
UPDATE COBR.Retorno_Item SET SITUACAO = 'PENDENTE' WHERE ID_RETORNO = @R1 AND SEU_NUMERO IN ('J', 'K', 'L', 'M', 'O');

-- 3) dar por resolvido
SELECT @It = (SELECT ID FROM @i WHERE K = 'J'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = -1, @IdRetornoItem = @It, @Motivo = N'Teste B5e';
INSERT @r SELECT N'sem permissão', N'0|Você não tem permissão para importar o retorno do banco.', CONCAT(S, '|', M) FROM @s;
SELECT @It = (SELECT ID FROM @i WHERE K = 'J'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N' ab ';
INSERT @r SELECT N'sem motivo', N'0|Escreva o motivo, com pelo menos 5 letras.', CONCAT(S, '|', M) FROM @s;
SELECT @It = (SELECT ID FROM @i WHERE K = 'L'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'Teste B5e';
INSERT @r SELECT N'crédito futuro: não precisa', N'0|Este pagamento ainda vai ser baixado no contas a receber: não precisa dar por resolvido.', CONCAT(S, '|', M) FROM @s;
SELECT @It = (SELECT ID FROM @i WHERE K = 'M'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'Teste B5e';
INSERT @r SELECT N'só falta baixar: não precisa', N'0|Este pagamento ainda vai ser baixado no contas a receber: não precisa dar por resolvido.', CONCAT(S, '|', M) FROM @s;
SELECT @It = (SELECT ID FROM @i WHERE K = 'P'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'Teste B5e';
INSERT @r SELECT N'já aplicado', N'0|Este título não está pendente.', CONCAT(S, '|', M) FROM @s;
SELECT @It = (SELECT ID FROM @i WHERE K = 'J'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'Teste B5e', @Reabrir = 1;
INSERT @r SELECT N'reabrir o que não foi resolvido', N'0|Este título não foi dado por resolvido: não há o que reabrir.', CONCAT(S, '|', M) FROM @s;
INSERT @r SELECT N'até aqui nada mudou', N'15|REGISTRADO', CONCAT((SELECT COUNT(*) FROM COBR.Retorno_Item WHERE ID_RETORNO = @R1 AND SITUACAO = 'PENDENTE'), '|', (SELECT SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = @Bo));
SELECT @It = (SELECT ID FROM @i WHERE K = 'N'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'Teste B5e';
INSERT @r SELECT N'sem pagamento: resolve e o boleto não muda', N'1|Dado por resolvido.|REGISTRADO', CONCAT(S, '|', M, '|', (SELECT SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = @Bo)) FROM @s;
SELECT @It = (SELECT ID FROM @i WHERE K = 'O'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'Teste B5e';
INSERT @r SELECT N'dados que não batem: resolve e o boleto não muda', N'1|REGISTRADO', CONCAT(S, '|', (SELECT SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = @Bo)) FROM @s;
SELECT @It = (SELECT ID FROM @i WHERE K = 'J'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'Teste B5e';
INSERT @r SELECT N'pago: avisa que a parcela continua em aberto, e o boleto encerra', N'1|S|LIQUIDADO|Retorno nº 7: pago em 22/12/2026, R$ 400,00. Dado por resolvido: Teste B5e', CONCAT(S, '|', CASE WHEN M = N'Dado por resolvido. Atenção: a parcela continua em aberto (R$ 400,00) na conta a receber nº ' + CONVERT(NVARCHAR(20), @L) + N'.' THEN 'S' ELSE M END, '|', (SELECT SITUACAO + '|' + MOTIVO_SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = @Bo)) FROM @s;
INSERT @r SELECT N'J: motivo, quem e quando, e nenhuma baixa', N'INFORMATIVO|Teste B5e|S|SALDO_DIFERENTE|0', CONCAT(i.SITUACAO, '|', i.MOTIVO_RESOLVIDO, '|', CASE WHEN i.DT_RESOLVIDO IS NOT NULL AND i.USUARIO_RESOLVIDO <> N'' THEN 'S' ELSE 'N' END, '|', i.CODIGO, '|', (SELECT COUNT(*) FROM FIN.Baixa b JOIN @p p ON p.ID = b.ID_PARCELA WHERE p.SEQ = 5)) FROM COBR.Retorno_Item i JOIN @i k ON k.ID = i.ID_RETORNO_ITEM WHERE k.K = 'J';
SELECT @It = (SELECT ID FROM @i WHERE K = 'J'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'Teste B5e';
INSERT @r SELECT N'resolver duas vezes', N'0|Este título não está pendente.', CONCAT(S, '|', M) FROM @s;
SELECT @It = (SELECT ID FROM @i WHERE K = 'J'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'', @Reabrir = 1;
INSERT @r SELECT N'reabrir: volta para os pendentes, o boleto continua pago', N'1|O título voltou para os pendentes.|PENDENTE||LIQUIDADO', CONCAT(S, '|', M, '|', (SELECT SITUACAO + '|' + MOTIVO_RESOLVIDO FROM COBR.Retorno_Item WHERE ID_RETORNO_ITEM = @It), '|', (SELECT SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = @Bo)) FROM @s;
SELECT @It = (SELECT ID FROM @i WHERE K = 'H'); DELETE @s; INSERT @s EXEC COBR.COBR_Retorno_Item_Resolver @IdUsuario = @Geral, @IdRetornoItem = @It, @Motivo = N'Teste B5e';
INSERT @r SELECT N'boleto de fora que não tem parcela: resolve', N'1|Dado por resolvido.', CONCAT(S, '|', M) FROM @s;
INSERT @Ls EXEC COBR.COBR_Retorno_De_Fora_Listar @IdUsuario = @Geral, @IdRetorno = @R1;
INSERT @r SELECT N'e sai da lista dos boletos de fora', N'8|0', CONCAT(COUNT(*), '|', SUM(CASE WHEN ID_RETORNO_ITEM = @It THEN 1 ELSE 0 END)) FROM @Ls; DELETE @Ls;
INSERT @t EXEC COBR.COBR_Retorno_Item_Listar @IdUsuario = @Geral, @IdRetorno = @R1;
INSERT @r SELECT N'no histórico: o resolvido pode ser reaberto', N'HNO', STRING_AGG(i.K, '') WITHIN GROUP (ORDER BY i.K) FROM @t t JOIN @i i ON i.ID = t.ID_RETORNO_ITEM WHERE t.PODE_REABRIR = 1; DELETE @t;

-- 4) a marca do site escolhe a parcela; e a busca de outra
SELECT @It = (SELECT ID FROM @i WHERE K = 'A'), @Pa = (SELECT ID FROM @p WHERE SEQ = 2);
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR, NOSSO_NUMERO) VALUES (@Pa, @L, @E, 2, '2027-01-22', 116, '261000167');
INSERT @Ls EXEC COBR.COBR_Retorno_De_Fora_Listar @IdUsuario = @Geral, @IdRetorno = @R1;
INSERT @r SELECT N'marcada com este nosso número: é a sugerida', N'S|true', CONCAT(CASE WHEN ID_PARCELA_SUGERIDA = @Pa THEN 'S' ELSE 'N' END, '|', JSON_VALUE(PARCELAS, '$[0].doSite')) FROM @Ls WHERE ID_RETORNO_ITEM = @It; DELETE @Ls;
INSERT @b EXEC COBR.COBR_Retorno_De_Fora_Buscar @IdUsuario = @Geral, @IdRetornoItem = @It, @Busca = N'apto 101';
INSERT @r SELECT N'busca pelo histórico: 5 parcelas, primeiro as que podem', N'5|2:1,1:1', CONCAT(COUNT(*), '|', (SELECT STRING_AGG(CONCAT(p.SEQ, ':', x.PODE), ',') WITHIN GROUP (ORDER BY x.ORDEM) FROM @b x JOIN @p p ON p.ID = x.ID_PARCELA WHERE x.ORDEM <= 2)) FROM @b; DELETE @b;
INSERT @b EXEC COBR.COBR_Retorno_De_Fora_Buscar @IdUsuario = @Geral, @IdRetornoItem = @It, @Busca = N'300,00';
INSERT @r SELECT N'busca pelo valor: acha a de outro cliente e diz por que não serve', N'1|0|O saldo da parcela (R$ 300,00) é diferente do valor do boleto.', CONCAT(COUNT(*), '|', MAX(CONVERT(INT, PODE)), '|', MAX(MOTIVO)) FROM @b; DELETE @b;
INSERT @b EXEC COBR.COBR_Retorno_De_Fora_Buscar @IdUsuario = @Geral, @IdRetornoItem = @It, @Busca = N'Outra empresa';
INSERT @r SELECT N'busca: parcela de outra empresa não aparece', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM @b;
INSERT @r SELECT N'transação do teste aberta e nenhum erro técnico', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));
IF @@TRANCOUNT > 0 ROLLBACK;

-- 5) recusas (fora da transação: o erro a derruba)
BEGIN TRY EXEC COBR.COBR_Retorno_Listar @IdUsuario = -1; INSERT @r VALUES (N'histórico sem permissão', N'S', N'listou'); END TRY
BEGIN CATCH INSERT @r VALUES (N'histórico sem permissão', N'S', CASE WHEN ERROR_MESSAGE() LIKE N'Você não tem permissão%' THEN N'S' ELSE ERROR_MESSAGE() END); END CATCH;
BEGIN TRY EXEC COBR.COBR_Retorno_Item_Listar @IdUsuario = -1; INSERT @r VALUES (N'pendentes sem permissão', N'S', N'listou'); END TRY
BEGIN CATCH INSERT @r VALUES (N'pendentes sem permissão', N'S', CASE WHEN ERROR_MESSAGE() LIKE N'Você não tem permissão%' THEN N'S' ELSE ERROR_MESSAGE() END); END CATCH;
BEGIN TRY EXEC COBR.COBR_Retorno_De_Fora_Buscar @IdUsuario = -1, @IdRetornoItem = 1, @Busca = N'xx'; INSERT @r VALUES (N'busca sem permissão', N'S', N'listou'); END TRY
BEGIN CATCH INSERT @r VALUES (N'busca sem permissão', N'S', CASE WHEN ERROR_MESSAGE() LIKE N'Você não tem permissão%' THEN N'S' ELSE ERROR_MESSAGE() END); END CATCH;

SELECT N, CASO, ESPERADO, OBTIDO, 'FALHOU' AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
SELECT TOP 5 ROTINA, ETAPA, NUMERO_ERRO, LINHA, MENSAGEM FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro ORDER BY ID_LOG_ERRO DESC;
