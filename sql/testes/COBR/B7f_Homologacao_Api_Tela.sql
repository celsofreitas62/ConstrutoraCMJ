/*******************************************************************************
  Teste       : B7f - API do Sicredi na tela Boletos: pedidos que não terminaram, Reenviar,
                situação da consulta dos pagos, Consultar agora e mensagem da emissão por canal
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem fala com o banco.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(1000), OBTIDO NVARCHAR(1000));
DECLARE @p TABLE (ORDEM INT IDENTITY(1,1), ID_API_PEDIDO BIGINT, ID_BOLETO BIGINT, TIPO VARCHAR(10), ESTADO VARCHAR(12), TEXTO NVARCHAR(400), TENTATIVAS INT, DT_PROXIMA DATETIME2(0), DT_ULTIMA DATETIME2(0), NOSSO VARCHAR(20), CLIENTE NVARCHAR(150),
                  EMPRESA NVARCHAR(200), DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), HOMOLOGACAO BIT, PODE BIT, QTD_TOTAL INT, QTD_PARADOS INT);
DECLARE @a TABLE (ID_CONVENIO INT, EMPRESA NVARCHAR(200), CONTA NVARCHAR(200), ESTADO VARCHAR(12), DT_ULTIMA_CERTA DATETIME2(0), FALHAS INT, MENSAGEM NVARCHAR(400), DT_PROXIMA DATETIME2(0), ID_REQUISICAO UNIQUEIDENTIFIER, PODE BIT);
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);
DECLARE @c TABLE (ID_CONVENIO INT, ID_REQUISICAO UNIQUEIDENTIFIER, AMBIENTE VARCHAR(10), COOPERATIVA CHAR(4), POSTO CHAR(2), BENEFICIARIO CHAR(5), DIA_FINAL DATE, DIA_INICIAL DATE, DIRETOS VARCHAR(600));
DECLARE @f TABLE (SUCESSO BIT, FALHAS INT);
DECLARE @m TABLE (ID_PARCELA BIGINT, ID_BOLETO BIGINT, SITUACAO VARCHAR(8), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), CLIENTE NVARCHAR(150), PARCELA SMALLINT, QTD SMALLINT, VENC DATE, VALOR DECIMAL(18,2), NN VARCHAR(11), LINHA VARCHAR(47), SUCESSO BIT, GERAL NVARCHAR(400));
DECLARE @Hoje DATE = SYSDATETIME(), @Dez DATETIME2(0), @D2 DATETIME2(0), @Noite DATETIME2(0), @E INT, @K INT, @V INT, @C1 INT, @L BIGINT, @P1 BIGINT, @B1 BIGINT, @Req UNIQUEIDENTIFIER, @J NVARCHAR(MAX), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
SELECT @Dez = DATEADD(HOUR, 10, CONVERT(DATETIME2(0), @Hoje)), @Noite = DATEADD(HOUR, 22, CONVERT(DATETIME2(0), @Hoje));

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE LIKE 'COBR[_]API[_]%';
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'COBR_API_LIGADA';
UPDATE COBR.Api_Pedido SET STATUS = 'CANCELADO' WHERE STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO');
UPDATE COBR.Convenio SET SITUACAO = 'DESLIGADO';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B7f Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B7f', 'CORRENTE', @Banco, '12345', '6'); SET @K = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K, '0999', '11', '12345', 'API', 'PRODUCAO', 'DMI', @Hoje); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Ana B7f', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C1 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C1, 'EMAIL', N'ana.b7f@exemplo.com.br', 1, 1);
-- 1 espera, 2 tentando, 3 sem login, 4 parado, 5 baixa aceita, 6 enviando
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO,
       BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -9700 - s.SEQ, -1, @E, @C1, 'API', CASE s.SEQ WHEN 5 THEN 'REGISTRADO' ELSE 'EMITIDO' END, n.NN, s.SEQ, 6, @Hoje, DATEADD(DAY, 30, @Hoje), 100, 'DMI', '0999', '11', '12345',
       N'Empresa B7f Ltda', '11222333000181', N'Rua Um, 10', N'Ana B7f', '52998224725', N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM (VALUES (1), (2), (3), (4), (5), (6)) s (SEQ)
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 3, 90000 + s.SEQ) AS NN) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', 100, DATEADD(DAY, 30, @Hoje)) c;
UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_CONVENIO = @V AND PARCELA = 5;
UPDATE p SET p.STATUS = CASE b.PARCELA WHEN 4 THEN 'ERRO' WHEN 6 THEN 'PROCESSANDO' ELSE 'PENDENTE' END, p.TENTATIVAS = CASE b.PARCELA WHEN 2 THEN 2 WHEN 4 THEN 10 WHEN 5 THEN 1 ELSE 0 END,
             p.MENSAGEM = CASE b.PARCELA WHEN 2 THEN N'Demorou.' WHEN 3 THEN N'Login recusado (teste).' WHEN 4 THEN N'Motivo da parada.' ELSE N'' END, p.TEVE_INCERTO = CASE b.PARCELA WHEN 4 THEN 1 ELSE 0 END,
             p.DT_ACEITE = CASE WHEN p.TIPO = 'BAIXAR' THEN SYSDATETIME() END
FROM COBR.Api_Pedido p JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V AND (b.PARCELA <> 5 OR p.TIPO = 'BAIXAR');
UPDATE p SET p.STATUS = 'CONCLUIDO' FROM COBR.Api_Pedido p JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V AND b.PARCELA = 5 AND p.TIPO = 'REGISTRAR';
INSERT INTO COBR.Api_Pedido_Log (ID_API_PEDIDO, TENTATIVA, ACAO, RESULTADO, MENSAGEM)
SELECT p.ID_API_PEDIDO, 1, p.TIPO, CASE b.PARCELA WHEN 2 THEN 'INCERTO' WHEN 3 THEN 'SEM_LOGIN' WHEN 4 THEN 'NAO_ENVIADO' ELSE 'ACEITO' END, N'x' FROM COBR.Api_Pedido p JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V AND b.PARCELA IN (2, 3, 4, 5) AND p.STATUS <> 'CONCLUIDO';
SELECT @P1 = p.ID_API_PEDIDO, @B1 = b.ID_BOLETO FROM COBR.Api_Pedido p JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V AND b.PARCELA = 4;

---------------------------------------------------------------------
-- Pedidos
---------------------------------------------------------------------
INSERT @p EXEC COBR.COBR_Api_Pedido_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'os que não terminaram, parados primeiro, cada um com o seu estado', N'4:PARADO:1,3:SEM_LOGIN:0,2:TENTANDO:0,1:ESPERANDO:0,5:CONFIRMANDO:0,6:ENVIANDO:0',
       STRING_AGG(CONCAT(b.PARCELA, ':', p.ESTADO, ':', CONVERT(INT, p.PODE)), ',') WITHIN GROUP (ORDER BY CASE WHEN p.ORDEM <= 3 THEN p.ORDEM ELSE 10 + b.PARCELA END) FROM @p p JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO;
INSERT @r SELECT N'contagem e motivo do parado', N'6|1|Motivo da parada.|Login recusado (teste).', CONCAT(MAX(QTD_TOTAL), '|', MAX(QTD_PARADOS), '|', MAX(CASE ESTADO WHEN 'PARADO' THEN TEXTO END), '|', MAX(CASE ESTADO WHEN 'SEM_LOGIN' THEN TEXTO END)) FROM @p;
DELETE @p; INSERT @p EXEC COBR.COBR_Api_Pedido_Listar @IdUsuario = @Geral, @IdBoleto = @B1;
INSERT @r SELECT N'só os de um boleto', N'1|REGISTRAR|PARADO', CONCAT(COUNT(*), '|', MAX(TIPO), '|', MAX(ESTADO)) FROM @p;
BEGIN TRY EXEC COBR.COBR_Api_Pedido_Listar @IdUsuario = 0; INSERT @r VALUES (N'pedidos sem permissão', N'recusa', N'mostrou'); END TRY
BEGIN CATCH INSERT @r SELECT N'pedidos sem permissão', N'Você não tem permissão para ver os boletos.', ERROR_MESSAGE(); END CATCH;

INSERT @s EXEC COBR.COBR_Api_Pedido_Reenviar @IdUsuario = 0, @IdPedido = @P1;
INSERT @r SELECT N'reenviar sem permissão', N'0', CONVERT(INT, SUCESSO) FROM @s; DELETE @s;
INSERT @s EXEC COBR.COBR_Api_Pedido_Reenviar @IdUsuario = @Geral, @IdPedido = @P1;
DELETE @p; INSERT @p EXEC COBR.COBR_Api_Pedido_Listar @IdUsuario = @Geral, @IdBoleto = @B1;
INSERT @r SELECT N'reenviar: volta a esperar, e consulta antes porque houve dúvida', N'1|ESPERANDO|0|1', CONCAT((SELECT CONVERT(INT, SUCESSO) FROM @s), '|', p.ESTADO, '|', p.TENTATIVAS, '|', (SELECT CONVERT(INT, CONSULTAR_ANTES) FROM COBR.Api_Pedido WHERE ID_API_PEDIDO = @P1)) FROM @p p;
DELETE @s; INSERT @s EXEC COBR.COBR_Api_Pedido_Reenviar @IdUsuario = @Geral, @IdPedido = @P1;
INSERT @r SELECT N'reenviar duas vezes: recusa', N'0', CONVERT(INT, SUCESSO) FROM @s; DELETE @s;
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'COBR_API_LIGADA';
DELETE @p; INSERT @p EXEC COBR.COBR_Api_Pedido_Listar @IdUsuario = @Geral, @IdBoleto = @B1;
INSERT @r SELECT N'comunicação desligada: diz que espera, sem hora marcada', N'DESLIGADA|S', CONCAT(ESTADO, '|', CASE WHEN DT_PROXIMA IS NULL THEN 'S' ELSE 'N' END) FROM @p;

---------------------------------------------------------------------
-- Consulta dos pagos
---------------------------------------------------------------------
INSERT @a EXEC COBR.COBR_Api_Pagos_Listar @IdUsuario = @Geral, @Agora = @Dez;
INSERT @r SELECT N'pagos com a API desligada', N'1|DESLIGADA|0', CONCAT(COUNT(*), '|', MAX(ESTADO), '|', MAX(CONVERT(INT, PODE))) FROM @a;
INSERT @s EXEC COBR.COBR_Api_Pagos_Agora @IdUsuario = @Geral, @IdConvenio = @V, @Agora = @Dez;
INSERT @r SELECT N'consultar agora com a API desligada: recusa', N'0|S', CONCAT(CONVERT(INT, SUCESSO), '|', CASE WHEN MENSAGEM LIKE N'%desligada%' THEN 'S' ELSE 'N' END) FROM @s; DELETE @s;
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'COBR_API_LIGADA';
DELETE @a; INSERT @a EXEC COBR.COBR_Api_Pagos_Listar @IdUsuario = @Geral, @Agora = @Dez;
INSERT @r SELECT N'ligada e nunca consultada', N'NUNCA|1', CONCAT(ESTADO, '|', CONVERT(INT, PODE)) FROM @a;
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Dez;
DELETE @a; INSERT @a EXEC COBR.COBR_Api_Pagos_Listar @IdUsuario = @Geral, @Agora = @Dez;
INSERT @r SELECT N'no meio da consulta', N'1|CONSULTANDO|0', CONCAT((SELECT COUNT(*) FROM @c), '|', ESTADO, '|', CONVERT(INT, PODE)) FROM @a;
SELECT @Req = ID_REQUISICAO FROM @c;
INSERT @f EXEC COBR.COBR_Api_Pagos_Concluir @IdConvenio = @V, @IdRequisicao = @Req, @Resultado = 'OK', @Agora = @Dez;
DELETE @a; INSERT @a EXEC COBR.COBR_Api_Pagos_Listar @IdUsuario = @Geral, @Agora = @Dez;
INSERT @r SELECT N'deu certo (até no mesmo segundo): última e próxima', N'CERTA|0|60|1', CONCAT(ESTADO, '|', DATEDIFF(MINUTE, @Dez, DT_ULTIMA_CERTA), '|', DATEDIFF(MINUTE, @Dez, DT_PROXIMA), '|', CONVERT(INT, PODE)) FROM @a;

SET @D2 = DATEADD(MINUTE, 5, @Dez);
DELETE @c; INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @D2;
INSERT @s EXEC COBR.COBR_Api_Pagos_Agora @IdUsuario = 0, @IdConvenio = @V, @Agora = @D2;
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @D2;
INSERT @r SELECT N'antes da hora não consulta; pedir sem permissão não muda', N'0|0', CONCAT((SELECT COUNT(*) FROM @c), '|', CONVERT(INT, SUCESSO)) FROM @s; DELETE @s;
INSERT @s EXEC COBR.COBR_Api_Pagos_Agora @IdUsuario = @Geral, @IdConvenio = @V, @Agora = @Noite;
INSERT @r SELECT N'fora do horário: recusa e diz a hora', N'0|O sistema só consulta os boletos pagos das 07:00 às 20:00. Nenhum pagamento se perde: eles entram na próxima consulta.', CONCAT(CONVERT(INT, SUCESSO), '|', MENSAGEM) FROM @s; DELETE @s;
INSERT @s EXEC COBR.COBR_Api_Pagos_Agora @IdUsuario = @Geral, @IdConvenio = @V, @Agora = @D2;
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @D2;
INSERT @r SELECT N'consultar agora: o serviço pega na hora', N'1|1', CONCAT(CONVERT(INT, SUCESSO), '|', (SELECT COUNT(*) FROM @c)) FROM @s; DELETE @s;
SELECT @Req = ID_REQUISICAO FROM @c;
INSERT @f EXEC COBR.COBR_Api_Pagos_Concluir @IdConvenio = @V, @IdRequisicao = @Req, @Resultado = 'INCERTO', @Mensagem = N'O Sicredi demorou.', @Agora = @D2;
DELETE @a; INSERT @a EXEC COBR.COBR_Api_Pagos_Listar @IdUsuario = @Geral, @Agora = @D2;
INSERT @r SELECT N'falhou: motivo, falhas e a última certa continua', N'FALHA|1|O Sicredi demorou.|10|5', CONCAT(ESTADO, '|', FALHAS, '|', MENSAGEM, '|', DATEDIFF(MINUTE, @D2, DT_PROXIMA), '|', DATEDIFF(MINUTE, DT_ULTIMA_CERTA, @D2)) FROM @a;
UPDATE COBR.Convenio SET SITUACAO = 'HOMOLOGACAO' WHERE ID_CONVENIO = @V;
DELETE @a; INSERT @a EXEC COBR.COBR_Api_Pagos_Listar @IdUsuario = @Geral, @Agora = @D2;
INSERT @r SELECT N'fora da produção, com baixa a confirmar: continua na lista', N'1', COUNT(*) FROM @a;
UPDATE COBR.Boleto SET SITUACAO = 'BAIXADO' WHERE ID_CONVENIO = @V AND PARCELA = 5;
DELETE @a; INSERT @a EXEC COBR.COBR_Api_Pagos_Listar @IdUsuario = @Geral, @Agora = @D2;
INSERT @s EXEC COBR.COBR_Api_Pagos_Agora @IdUsuario = @Geral, @IdConvenio = @V, @Agora = @D2;
INSERT @r SELECT N'fora da produção e sem boleto valendo: sai, e a consulta é recusada', N'0|0', CONCAT((SELECT COUNT(*) FROM @a), '|', CONVERT(INT, SUCESSO)) FROM @s; DELETE @s;

---------------------------------------------------------------------
-- Mensagem da emissão
---------------------------------------------------------------------
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C1, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1), 3, N'Teste B7f'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 2, '2035-01-10', 1), (@L, 2, 2, '2035-02-10', 2);
SET @J = (SELECT CONCAT('[', ID_PARCELA, ']') FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO = 1);
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J;
INSERT @r SELECT N'prévia: não fala do próximo passo', N'1 boleto(s) prontos para emitir.', GERAL FROM @m; DELETE @m;
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0, @QtdPrevia = 1, @TotalPrevia = 1;
INSERT @r SELECT N'emitido pela API', N'1 boleto(s) emitido(s). O sistema já está registrando no Sicredi, pela API: acompanhe a situação na lista. O cliente só pode pagar depois que o banco registrar.', GERAL FROM @m; DELETE @m;
UPDATE COBR.Convenio SET CANAL = 'CNAB240' WHERE ID_CONVENIO = @V;
SET @J = (SELECT CONCAT('[', ID_PARCELA, ']') FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO = 2);
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0, @QtdPrevia = 1, @TotalPrevia = 2;
INSERT @r SELECT N'emitido por arquivo', N'1 boleto(s) emitido(s). O próximo passo é a remessa. O cliente só pode pagar depois que o banco registrar.', GERAL FROM @m;

INSERT @r SELECT N'nenhum erro técnico registrado', N'0', CONVERT(VARCHAR(5), COUNT(*)) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND ROTINA LIKE N'%COBR%';
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
