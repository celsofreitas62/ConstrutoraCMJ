/*******************************************************************************
  Teste       : B5c1 - tela Boletos (lista, quadros e linha do tempo) e avisos de
                vencimento mudado e de parcela retirada com boleto do site (regra 6)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(900));
DECLARE @gl TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);
DECLARE @tl TABLE (SEQ INT IDENTITY(1,1), ID_BOLETO BIGINT, ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), CLIENTE NVARCHAR(150), NN VARCHAR(11), DOCUMENTO NVARCHAR(40), PARCELA SMALLINT, QTD SMALLINT,
                  REFERENTE NVARCHAR(200), DT_EMISSAO DATE, DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), SITUACAO VARCHAR(12), MOTIVO NVARCHAR(400), HOMOLOGACAO BIT, CANAL VARCHAR(10), VENCIDO BIT, PAGO NVARCHAR(400), LINHAS INT, TOTAL DECIMAL(18,2), POR_PAGINA INT);
DECLARE @q TABLE (Q1 INT, V1 DECIMAL(18,2), Q2 INT, V2 DECIMAL(18,2), Q3 INT, V3 DECIMAL(18,2), Q4 INT, V4 DECIMAL(18,2), Q5 INT, V5 DECIMAL(18,2), Q6 INT, V6 DECIMAL(18,2), Q7 INT, V7 DECIMAL(18,2), EMPRESAS NVARCHAR(MAX));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @E INT, @K INT, @V INT, @C INT, @CC INT, @PV INT, @L BIGINT, @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @B BIGINT, @R1 BIGINT, @J NVARCHAR(MAX), @Aviso NVARCHAR(400), @Lista NVARCHAR(1000), @D1 DATE, @D2 DATE, @NN VARCHAR(20), @NNT VARCHAR(20), @LD VARCHAR(60);
DECLARE @Conf NVARCHAR(400) = N'DATA_CONFIRMAR,DUPLIC_VALOR,DUPLIC_DOCUMENTO,VENC_ANTES_EMISSAO,COMPETENCIA_DISTANTE,VALOR_FORA_PADRAO,TIPO_PARCEIRO,TIPO_CONTA';

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B5c Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) SELECT @E, N'Sicredi B5c', 'CORRENTE', ID_BANCO, '12345', '6' FROM BANCO.Banco WHERE CODIGO = '748'; SET @K = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO) VALUES (@K, '0999', '11', '12345'); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'João B5c', '52998224725', 1, 1); SET @C = SCOPE_IDENTITY();

INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, DOCUMENTO, PARCELA, QTD_PARCELAS, REFERENTE, DT_EMISSAO, DT_VENCIMENTO, VALOR,
       ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -7000 - s.SEQ, -7000 - s.SEQ, @E, @C, 'CNAB240', s.H, s.SIT, n.NN, N'CT ' + CONVERT(NVARCHAR(5), s.SEQ), 1, 1, N'Apto 10' + CONVERT(NVARCHAR(5), s.SEQ), DATEADD(DAY, -s.SEQ, @Hoje), v.D, s.VAL,
       'DMI', '0999', '11', '12345', N'Empresa B5c Ltda', '11222333000181', N'Rua Um, 10', CASE WHEN s.SEQ = 1 THEN N'João B5c' ELSE N'Zélia B5c' END, '52998224725', N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM (VALUES (1, 'REGISTRADO', 0, 30, 1500.50), (2, 'REGISTRADO', 0, -5, 200), (3, 'EMITIDO', 0, 40, 300), (4, 'ENVIADO', 1, 50, 400), (5, 'LIQUIDADO', 0, -9, 500), (6, 'BAIXA_PEDIDA', 0, -3, 600), (7, 'RECUSADO', 0, 10, 700), (8, 'REGISTRADO', 0, -2, 800)) s (SEQ, SIT, H, VENC, VAL)
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 2, 70 + s.SEQ) AS NN) n
CROSS APPLY (SELECT DATEADD(DAY, s.VENC, @Hoje) AS D) v
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', s.VAL, v.D) c;
SELECT @B = ID_BOLETO, @NN = NOSSO_NUMERO, @NNT = NOSSO_NUMERO_TEXTO, @LD = LINHA_DIGITAVEL FROM COBR.Boleto WHERE ID_PARCELA = -7001;
-- o 8 já foi pago no banco e espera o crédito
INSERT INTO COBR.Retorno (ID_CONVENIO, NUMERO, DT_GERACAO, HASH_SHA256) VALUES (@V, 1, @Hoje, ''); SET @R1 = SCOPE_IDENTITY();
INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, PIX_URL, PIX_TXID, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, ID_BOLETO, DT_CREDITO, SITUACAO) SELECT @R1, 1, '06', '', '', '', '', 0, '', '', 0, 0, 0, 0, 0, 0, 0, 0, 0, '', '', 'PAGAR', '', '', '', 0, 0, ID_BOLETO, DATEADD(DAY, 2, @Hoje), 'PENDENTE' FROM COBR.Boleto WHERE ID_PARCELA = -7008;

-- 1) lista
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E;
INSERT @r SELECT N'os que valem: 6, valor sem o de homologação, vencimento mais antigo primeiro', N'6|3400.50|200.00', CONCAT(COUNT(*), '|', MAX(TOTAL), '|', (SELECT TOP 1 VALOR FROM @tl ORDER BY SEQ)) FROM @tl;
INSERT @r SELECT N'vencido: só o registrado que passou; baixa pedida e pago no banco não contam', N'1|200.00', CONCAT(COUNT(*), '|', MAX(VALOR)) FROM @tl WHERE VENCIDO = 1;
INSERT @r SELECT N'pago no banco: diz a data do crédito', N'800.00|O banco já informou o pagamento. Falta baixar: crédito em ' + CONVERT(NVARCHAR(10), DATEADD(DAY, 2, @Hoje), 103) + N'.', CONCAT(MAX(VALOR), '|', MAX(PAGO)) FROM @tl WHERE PAGO <> N''; DELETE @tl;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Situacao = 'TODOS';
INSERT @r SELECT N'todos: 8', N'8|4600.50', CONCAT(COUNT(*), '|', MAX(TOTAL)) FROM @tl; DELETE @tl;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Situacao = 'ENCERRADOS';
INSERT @r SELECT N'encerrados: pago e recusado', N'LIQUIDADO,RECUSADO', STRING_AGG(SITUACAO, ',') WITHIN GROUP (ORDER BY SITUACAO) FROM @tl; DELETE @tl;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Situacao = 'PAGO_PENDENTE';
INSERT @r SELECT N'filtro pago e falta baixar', N'1|800.00', CONCAT(COUNT(*), '|', MAX(VALOR)) FROM @tl; DELETE @tl;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Ambiente = 'HOMOLOGACAO';
INSERT @r SELECT N'só homologação: 1, sem somar valor', N'1|0.00', CONCAT(COUNT(*), '|', MAX(TOTAL)) FROM @tl; DELETE @tl;
SELECT @D1 = @Hoje, @D2 = DATEADD(DAY, 35, @Hoje);
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Situacao = 'TODOS', @De = @D1, @Ate = @D2;
INSERT @r SELECT N'período pelo vencimento', N'2|2200.50', CONCAT(COUNT(*), '|', SUM(VALOR)) FROM @tl; DELETE @tl;
SELECT @D1 = DATEADD(DAY, -2, @Hoje), @D2 = @Hoje;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Situacao = 'TODOS', @CampoData = 'EMISSAO', @De = @D1, @Ate = @D2, @Ordem = 'RECENTES';
INSERT @r SELECT N'período pela emissão', N'2|1700.50', CONCAT(COUNT(*), '|', SUM(VALOR)) FROM @tl; DELETE @tl;

-- 2) busca
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Busca = N'joao';
INSERT @r SELECT N'busca pelo cliente, sem acento', CONCAT(N'1|', @B), CONCAT(COUNT(*), '|', MAX(ID_BOLETO)) FROM @tl; DELETE @tl;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Busca = @NNT;
INSERT @r SELECT N'busca pelo nosso número com pontuação', CONCAT(N'1|', @B), CONCAT(COUNT(*), '|', MAX(ID_BOLETO)) FROM @tl; DELETE @tl;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Busca = @LD;
INSERT @r SELECT N'busca pela linha digitável inteira', CONCAT(N'1|', @B), CONCAT(COUNT(*), '|', MAX(ID_BOLETO)) FROM @tl; DELETE @tl;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Busca = N'1.500,50';
INSERT @r SELECT N'busca pelo valor', CONCAT(N'1|', @B), CONCAT(COUNT(*), '|', MAX(ID_BOLETO)) FROM @tl; DELETE @tl;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Busca = N'529.982.247-25', @Situacao = 'TODOS';
INSERT @r SELECT N'busca pelo CPF', N'8', CONCAT(COUNT(*), '') FROM @tl; DELETE @tl;
INSERT @tl EXEC COBR.COBR_Boleto_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Busca = N'100%', @Situacao = 'TODOS';
INSERT @r SELECT N'busca com % não vira curinga', N'0', CONCAT(COUNT(*), '') FROM @tl; DELETE @tl;

-- 3) quadros iguais à lista
INSERT @q EXEC COBR.COBR_Boleto_Resumo @IdUsuario = @Geral, @IdEmpresa = @E;
INSERT @r SELECT N'quadros: a enviar, enviado (homologação sem valor), registrado, vencido, pago, baixa pedida, recusado', N'1/300.00 1/0.00 3/2500.50 1/200.00 1/800.00 1/600.00 1/700.00',
       CONCAT(Q1, '/', V1, ' ', Q2, '/', V2, ' ', Q3, '/', V3, ' ', Q4, '/', V4, ' ', Q5, '/', V5, ' ', Q6, '/', V6, ' ', Q7, '/', V7) FROM @q;
INSERT @r SELECT N'quadros: a empresa está no filtro', N'1', CONCAT(COUNT(*), '') FROM @q CROSS APPLY OPENJSON(EMPRESAS) WITH (id INT) j WHERE j.id = @E; DELETE @q;
INSERT @q EXEC COBR.COBR_Boleto_Resumo @IdUsuario = @Geral, @IdEmpresa = -1;
INSERT @r SELECT N'quadros sem boleto: zeros, não vazio', N'0|0.00', CONCAT(Q1, '|', V7) FROM @q; DELETE @q;

-- 4) avisos da regra 6
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99828', 'OBRA', N'Obra B5c', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PV = (SELECT ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta WHERE CODIGO = '20.1.01');
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @CC, @PV, @C, @Hoje, @Mes, 3000, N'Mensal B5c'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 3, DATEADD(DAY, 10, @Hoje), 1000); SET @P1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 2, 3, DATEADD(DAY, 40, @Hoje), 1000); SET @P2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 3, 3, DATEADD(DAY, 70, @Hoje), 1000); SET @P3 = SCOPE_IDENTITY();
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR) SELECT ID_PARCELA, @L, @E, NUMERO, DT_VENCIMENTO, VALOR FROM FIN.Parcela WHERE ID_PARCELA IN (@P1, @P2);
SET @J = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), CASE WHEN NUMERO = 2 THEN DATEADD(DAY, 5, DT_VENCIMENTO) ELSE DT_VENCIMENTO END, 23) AS vencimento, VALOR AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L  ORDER BY NUMERO FOR JSON PATH);
INSERT @gl EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal B5c', @ValorTotal = 3000, @Parcelas = @J, @AvisosConfirmados = @Conf;
SET @Aviso = (SELECT TOP 1 j.mensagem FROM @gl CROSS APPLY OPENJSON(AVISOS) WITH (codigo VARCHAR(40), mensagem NVARCHAR(400)) j WHERE j.codigo = 'BOLETO_SITE_VENCIMENTO');
INSERT @r SELECT N'vencimento mudado: avisa e espera o "Estou ciente"', N'0|1|A parcela 2 tem boleto feito no site do Sicredi, e o boleto fica com o vencimento antigo. Acerte também no site do banco.', CONCAT(SUCESSO, '|', PENDENTE, '|', @Aviso) FROM @gl; DELETE @gl;
SET @Lista = @Conf + N',BOLETO_SITE_VENCIMENTO';
SET @J = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), CASE WHEN NUMERO = 2 THEN DATEADD(DAY, 5, DT_VENCIMENTO) ELSE DT_VENCIMENTO END, 23) AS vencimento, VALOR AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L  ORDER BY NUMERO FOR JSON PATH);
INSERT @gl EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal B5c', @ValorTotal = 3000, @Parcelas = @J, @AvisosConfirmados = @Lista;
INSERT @r SELECT N'ciente: grava, e o aviso fica registrado', CONCAT(N'1|', DATEADD(DAY, 45, @Hoje), N'|1'), CONCAT((SELECT CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @gl), '|', (SELECT DT_VENCIMENTO FROM FIN.Parcela WHERE ID_PARCELA = @P2), '|', (SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'FIN.Lancamento' AND ID_REGISTRO = @L AND CODIGO_REGRA = 'BOLETO_SITE_VENCIMENTO')); DELETE @gl;
SET @J = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), CASE NUMERO WHEN 2 THEN DATEADD(DAY, 40, @Hoje) WHEN 3 THEN DATEADD(DAY, 75, @Hoje) ELSE DT_VENCIMENTO END, 23) AS vencimento, VALOR AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L  ORDER BY NUMERO FOR JSON PATH);
INSERT @gl EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal B5c', @ValorTotal = 3000, @Parcelas = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'voltar ao vencimento do boleto, ou mudar parcela sem marca: não avisa', N'1|N', (SELECT CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END, '|', CASE WHEN AVISOS LIKE N'%BOLETO_SITE%' THEN 'S' ELSE 'N' END) FROM @gl); DELETE @gl;
SET @J = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, VALOR AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO <> 3 ORDER BY NUMERO FOR JSON PATH);
INSERT @gl EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal B5c', @ValorTotal = 2000, @Parcelas = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'retirar parcela sem marca: não avisa', N'1|N', (SELECT CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END, '|', CASE WHEN AVISOS LIKE N'%BOLETO_SITE%' THEN 'S' ELSE 'N' END) FROM @gl); DELETE @gl;
SET @J = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, VALOR AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO <> 2 ORDER BY NUMERO FOR JSON PATH);
INSERT @gl EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal B5c', @ValorTotal = 1000, @Parcelas = @J, @AvisosConfirmados = @Conf;
SET @Aviso = (SELECT TOP 1 j.mensagem FROM @gl CROSS APPLY OPENJSON(AVISOS) WITH (codigo VARCHAR(40), mensagem NVARCHAR(400)) j WHERE j.codigo = 'BOLETO_SITE_RETIRADA');
INSERT @r SELECT N'retirar parcela marcada: avisa e espera', N'0|1|A parcela que vence em ' + CONVERT(NVARCHAR(10), DATEADD(DAY, 40, @Hoje), 103) + N' vai sair da ficha, mas tem boleto feito no site do Sicredi, que continua valendo. Cancele também no site do banco.', CONCAT(SUCESSO, '|', PENDENTE, '|', @Aviso) FROM @gl; DELETE @gl;
SET @Lista = @Conf + N',BOLETO_SITE_RETIRADA';
SET @J = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, VALOR AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO <> 2 ORDER BY NUMERO FOR JSON PATH);
INSERT @gl EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal B5c', @ValorTotal = 1000, @Parcelas = @J, @AvisosConfirmados = @Lista;
INSERT @r SELECT N'ciente: retira a parcela', N'1|1', CONCAT((SELECT CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @gl), '|', (SELECT COUNT(*) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L)); DELETE @gl;
INSERT @r SELECT N'transação do teste aberta e nenhum erro técnico', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));

-- 5) ficha do boleto (conferir na saída: EMPRESA, PAGO_PENDENTE, HISTORICO)
EXEC COBR.COBR_Boleto_Obter @IdUsuario = @Geral, @IdBoleto = @B;
IF @@TRANCOUNT > 0 ROLLBACK;

-- 6) recusas (a procedure com erro derruba a transação: fora dela)
BEGIN TRY EXEC COBR.COBR_Boleto_Listar @IdUsuario = -1; INSERT @r VALUES (N'sem permissão: recusa', N'S', N'listou'); END TRY
BEGIN CATCH INSERT @r VALUES (N'sem permissão: recusa', N'S', CASE WHEN ERROR_MESSAGE() LIKE N'Você não tem permissão%' THEN N'S' ELSE ERROR_MESSAGE() END); END CATCH;
BEGIN TRY EXEC COBR.COBR_Boleto_Resumo @IdUsuario = -1; INSERT @r VALUES (N'quadros sem permissão: recusa', N'S', N'listou'); END TRY
BEGIN CATCH INSERT @r VALUES (N'quadros sem permissão: recusa', N'S', CASE WHEN ERROR_MESSAGE() LIKE N'Você não tem permissão%' THEN N'S' ELSE ERROR_MESSAGE() END); END CATCH;

SELECT N, CASO, ESPERADO, OBTIDO, 'FALHOU' AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
SELECT TOP 5 ROTINA, ETAPA, NUMERO_ERRO, LINHA, MENSAGEM FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro ORDER BY ID_LOG_ERRO DESC;
