/*******************************************************************************
  Teste       : B4d1 - boleto Sicredi, retorno CNAB 240: pagamento de boleto emitido fora do SisCMJ
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim; o último caso provoca uma falha de
                propósito, que desfaz tudo, e apaga o próprio registro do log).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(600));
DECLARE @Ls TABLE (ID_RETORNO_ITEM BIGINT, ID_RETORNO BIGINT, RETORNO INT, EMPRESA NVARCHAR(200), NOSSO_NUMERO VARCHAR(20), CLIENTE NVARCHAR(40), CPF_CNPJ VARCHAR(14), DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), MULTA DECIMAL(18,2), JUROS DECIMAL(18,2), VALOR_PAGO DECIMAL(18,2),
       DT_OCORRENCIA DATE, DT_CREDITO DATE, CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), ID_PARCELA_SUGERIDA BIGINT, PARCELAS NVARCHAR(MAX));
DECLARE @p TABLE (SEQ INT PRIMARY KEY, ID BIGINT); DECLARE @i TABLE (K CHAR(1) PRIMARY KEY, ID BIGINT);
DECLARE @x TABLE (S BIT, M NVARCHAR(400), ID BIGINT, C4 NVARCHAR(400), C5 NVARCHAR(400));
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

---------------------------------------------------------------------
-- Lista com a sugestão
---------------------------------------------------------------------
INSERT @Ls EXEC COBR.COBR_Retorno_De_Fora_Listar @IdUsuario = -1, @IdRetorno = @R1;
INSERT @r SELECT N'lista sem permissão: vazia', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM @Ls;
INSERT @Ls EXEC COBR.COBR_Retorno_De_Fora_Listar @IdUsuario = @Geral, @IdRetorno = @R1;
INSERT @r SELECT N'sugestão de cada um', N'A:1,B:3,C:4,D:5,E:-,F:1,G:1,H:1,I:1', STRING_AGG(CONCAT(i.K, ':', ISNULL(CONVERT(VARCHAR(5), p.SEQ), '-')), ',') WITHIN GROUP (ORDER BY i.K) FROM @Ls l JOIN @i i ON i.ID = l.ID_RETORNO_ITEM LEFT JOIN @p p ON p.ID = l.ID_PARCELA_SUGERIDA;
INSERT @r SELECT N'os que não podem ainda', N'G:CREDITO_FUTURO,H:VALOR_NAO_FECHA', STRING_AGG(CONCAT(i.K, ':', l.CODIGO), ',') WITHIN GROUP (ORDER BY i.K) FROM @Ls l JOIN @i i ON i.ID = l.ID_RETORNO_ITEM WHERE l.CODIGO <> '';
INSERT @r SELECT N'parcelas do A: a do mês e a do mês seguinte; a de outra empresa não', N'1:1,2:1', (SELECT STRING_AGG(CONCAT(p.SEQ, ':', CASE JSON_VALUE(j.value, '$.pode') WHEN 'true' THEN 1 ELSE 0 END), ',') WITHIN GROUP (ORDER BY CONVERT(INT, j.[key])) FROM OPENJSON(l.PARCELAS) j JOIN @p p ON p.ID = CONVERT(BIGINT, JSON_VALUE(j.value, '$.idParcela')))
       FROM @Ls l JOIN @i i ON i.ID = l.ID_RETORNO_ITEM WHERE i.K = 'A';
INSERT @r SELECT N'parcela do E aparece, mas não pode: saldo diferente', N'false|O saldo da parcela (R$ 450,00) é diferente do valor do boleto.', CONCAT(JSON_VALUE(l.PARCELAS, '$[0].pode'), '|', JSON_VALUE(l.PARCELAS, '$[0].motivo')) FROM @Ls l JOIN @i i ON i.ID = l.ID_RETORNO_ITEM WHERE i.K = 'E';
INSERT @r SELECT N'multa e juros do D; nosso número', N'8.00|4.00|26/100019-1', CONCAT(l.MULTA, '|', l.JUROS, '|', l.NOSSO_NUMERO) FROM @Ls l JOIN @i i ON i.ID = l.ID_RETORNO_ITEM WHERE i.K = 'D';
SET @Fin = (SELECT COUNT(*) FROM FIN.Baixa);

---------------------------------------------------------------------
-- Baixar
---------------------------------------------------------------------
SELECT @It = (SELECT ID FROM @i WHERE K = 'A'), @Pa = (SELECT ID FROM @p WHERE SEQ = 1);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = -1, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'sem permissão', N'0|0|Você não tem permissão para importar o retorno do banco.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'A'), @Pa = (SELECT ID FROM @p WHERE SEQ = 7);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'parcela de outra empresa', N'0|0|Escolha uma parcela a receber, em ordem, da mesma empresa do boleto.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'E'), @Pa = (SELECT ID FROM @p WHERE SEQ = 6);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'saldo diferente: não baixa', N'0|0|O saldo da parcela (R$ 450,00) é diferente do valor do boleto.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'H'), @Pa = (SELECT ID FROM @p WHERE SEQ = 1);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'valor não fecha: não baixa', N'0|0|O valor pago não fecha com o valor do boleto mais juros e multa.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'G'), @Pa = (SELECT ID FROM @p WHERE SEQ = 1);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'crédito futuro: espera a data', N'0|0|O crédito só cai em 24/12/2099: escolha a parcela a partir dessa data.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'A'), @Pa = (SELECT ID FROM @p WHERE SEQ = 1);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'só conferir', N'1|0|Pronto para baixar.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
INSERT @r SELECT N'até aqui nada mudou', N'0|9', CONCAT((SELECT COUNT(*) FROM FIN.Baixa) - @Fin, '|', (SELECT COUNT(*) FROM COBR.Retorno_Item WHERE ID_RETORNO = @R1 AND SITUACAO = 'PENDENTE' AND ID_PARCELA IS NULL));
SELECT @It = (SELECT ID FROM @i WHERE K = 'A'), @Pa = (SELECT ID FROM @p WHERE SEQ = 1);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'baixa do A', N'1|0|Baixado em 22/12/2026: Cliente B4a, parcela 1/6, R$ 116,00.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
INSERT @r SELECT N'A: baixa, movimento com o nosso número e item', N'2026-12-22|S|BOLETO|116.00|26/100016-7|APLICADO|0.00', CONCAT(b.DT_PAGAMENTO, '|', CASE WHEN b.ID_CONTA = @K THEN 'S' ELSE 'N' END, '|', b.FORMA, '|', b.VALOR_LIQUIDO, '|', m.DOCUMENTO, '|', i.SITUACAO, '|', p.SALDO)
       FROM COBR.Retorno_Item i JOIN FIN.Baixa b ON b.ID_BAIXA = i.ID_BAIXA AND b.ID_PARCELA = i.ID_PARCELA JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = b.ID_MOVIMENTO JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA WHERE i.ID_RETORNO_ITEM = @It;
SELECT @It = (SELECT ID FROM @i WHERE K = 'A'), @Pa = (SELECT ID FROM @p WHERE SEQ = 2);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'A de novo: não baixa duas vezes', N'0|0|Este pagamento não está esperando a escolha da parcela.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'F'), @Pa = (SELECT ID FROM @p WHERE SEQ = 2);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'mesmo número pago outra vez', N'0|0|O banco já tinha informado um pagamento deste boleto: o cliente pode ter pago duas vezes.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'I'), @Pa = (SELECT ID FROM @p WHERE SEQ = 1);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'outro boleto na parcela já paga por boleto de fora', N'0|0|A parcela já tinha sido recebida por outro boleto: o cliente pode ter pago duas vezes.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'I'), @Pa = (SELECT ID FROM @p WHERE SEQ = 2);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'vencimento diferente: pede confirmação', N'0|1|Confira o aviso antes de confirmar.|O vencimento do boleto (22/12/2026) é diferente do da parcela (22/01/2027).', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'B'), @Pa = (SELECT ID FROM @p WHERE SEQ = 3);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'já entrou pelo extrato: só liga', N'1|0|Já estava baixado. O pagamento foi ligado a Cliente B4a, parcela 3/6.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
INSERT @r SELECT N'B: item ligado à baixa que existia, nenhuma nova', N'INFORMATIVO|S|1', CONCAT(SITUACAO, '|', CASE WHEN ID_BAIXA = @B0 THEN 'S' ELSE 'N' END, '|', (SELECT COUNT(*) FROM FIN.Baixa) - @Fin) FROM COBR.Retorno_Item WHERE ID_RETORNO_ITEM = @It;
SELECT @It = (SELECT ID FROM @i WHERE K = 'C'), @Pa = (SELECT ID FROM @p WHERE SEQ = 4);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'cliente sem CPF: pede confirmação', N'0|1|Confira o aviso antes de confirmar.|O cliente da parcela está sem CPF/CNPJ no cadastro: confira se é CLIENTE DO BANCO.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'C'), @Pa = (SELECT ID FROM @p WHERE SEQ = 4);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @Confirmado = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'C confirmado: baixa', N'1|APLICADO|0.00', CONCAT(CONVERT(INT, @Ok), '|', i.SITUACAO, '|', p.SALDO) FROM COBR.Retorno_Item i JOIN FIN.Parcela p ON p.ID_PARCELA = i.ID_PARCELA WHERE i.ID_RETORNO_ITEM = @It;
SELECT @It = (SELECT ID FROM @i WHERE K = 'D'), @Pa = (SELECT ID FROM @p WHERE SEQ = 5);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'parcela com boleto do SisCMJ: pede confirmação', N'0|1|Confira o aviso antes de confirmar.|A parcela tem um boleto do SisCMJ valendo: ele será cancelado ou irá para o pedido de baixa.', CONCAT(CONVERT(INT, @Ok), '|', CONVERT(INT, @Pe), '|', @M, CASE WHEN @A <> N'' THEN N'|' + @A ELSE N'' END);
SELECT @It = (SELECT ID FROM @i WHERE K = 'D'), @Pa = (SELECT ID FROM @p WHERE SEQ = 5);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @Confirmado = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'D confirmado: multa e juros do banco', N'1|400.00|8.00|4.00|412.00', CONCAT(CONVERT(INT, @Ok), '|', VALOR_PRINCIPAL, '|', MULTA, '|', JUROS, '|', VALOR_LIQUIDO) FROM FIN.Baixa WHERE ID_BAIXA = @Bx;
INSERT @r SELECT N'o boleto do SisCMJ vai para o pedido de baixa, não para LIQUIDADO', N'BAIXA_PEDIDA|Parcela paga por outro boleto.', CONCAT(SITUACAO, '|', MOTIVO_SITUACAO) FROM COBR.Boleto WHERE ID_CONVENIO = @V;
INSERT @r SELECT N'e, se o cliente pagar também o do SisCMJ, avisa que pagou duas vezes', N'PAGO_DUAS_VEZES', CODIGO FROM COBR.fn_COBR_Retorno_Parcela(@Pa, @K, 400, 400, '2026-12-22', 3);

---------------------------------------------------------------------
-- Escolheu a parcela errada: estornar devolve o pagamento para a lista
---------------------------------------------------------------------
SELECT @It = (SELECT ID FROM @i WHERE K = 'A'); SELECT @Bx = ID_BAIXA FROM COBR.Retorno_Item WHERE ID_RETORNO_ITEM = @It;
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, ID_BAIXA_ESTORNADA) SELECT ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, -VALOR_PRINCIPAL, ID_BAIXA FROM FIN.Baixa WHERE ID_BAIXA = @Bx;
INSERT @r SELECT N'estorno do A: volta para a lista, sem parcela', N'PENDENTE|S|Boleto emitido fora do SisCMJ. A baixa foi estornada: escolha a parcela de novo.', CONCAT(SITUACAO, '|', CASE WHEN ID_PARCELA IS NULL AND ID_BAIXA IS NULL THEN 'S' ELSE 'N' END, '|', MENSAGEM) FROM COBR.Retorno_Item WHERE ID_RETORNO_ITEM = @It;
INSERT @r SELECT N'os outros não mudaram', N'3', CONVERT(NVARCHAR(5), COUNT(*)) FROM COBR.Retorno_Item WHERE ID_RETORNO = @R1 AND ID_BAIXA IS NOT NULL;
SELECT @It = (SELECT ID FROM @i WHERE K = 'A'), @Pa = (SELECT ID FROM @p WHERE SEQ = 2);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @Confirmado = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
INSERT @r SELECT N'A de novo, na parcela certa', N'1|0.00|116.00', CONCAT(CONVERT(INT, @Ok), '|', (SELECT SALDO FROM FIN.Parcela WHERE ID_PARCELA = @Pa), '|', (SELECT p.SALDO FROM FIN.Parcela p JOIN @p q ON q.ID = p.ID_PARCELA WHERE q.SEQ = 1));
INSERT @r SELECT N'nenhum erro técnico no caminho', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));

---------------------------------------------------------------------
-- Falha técnica: desfaz tudo
---------------------------------------------------------------------
ALTER TABLE BANCO.Movimento WITH NOCHECK ADD CONSTRAINT CK_Hml_B4d CHECK (VALOR <> 116);
BEGIN TRY
SELECT @It = (SELECT ID FROM @i WHERE K = 'I'), @Pa = (SELECT ID FROM @p WHERE SEQ = 1);
EXEC COBR.COBR_Retorno_De_Fora_Baixar @IdUsuario = @Geral, @IdRetornoItem = @It, @IdParcela = @Pa, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @M OUTPUT, @AvisoSaida = @A OUTPUT, @PendenteSaida = @Pe OUTPUT, @IdBaixaSaida = @Bx OUTPUT;
END TRY
BEGIN CATCH
    IF ERROR_NUMBER() <> 266 THROW;   -- esperado: a falha desfez também a transação do teste
END CATCH;
INSERT @r SELECT N'falha provocada: nada gravado, erro no log', N'0|Não foi possível baixar o boleto. Nada mudou; o erro foi registrado para análise.|0|S', CONCAT(CONVERT(INT, @Ok), '|', @M, '|', @@TRANCOUNT, '|', CASE WHEN EXISTS (SELECT 1 FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND ROTINA = N'[COBR].[COBR_Retorno_De_Fora_Baixar]') THEN 'S' ELSE 'N' END);
IF @@TRANCOUNT > 0 ROLLBACK;
DELETE FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND ROTINA = N'[COBR].[COBR_Retorno_De_Fora_Baixar]';

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
