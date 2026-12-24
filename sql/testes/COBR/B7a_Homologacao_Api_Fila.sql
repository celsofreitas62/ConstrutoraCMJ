/*******************************************************************************
  Teste       : B7a - API do Sicredi: fila, captura, resposta incerta, recusa, baixa, avisos e canal
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem fala com o banco.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(1000), OBTIDO NVARCHAR(1000));
DECLARE @c TABLE (ID_API_PEDIDO BIGINT, ID_REQUISICAO UNIQUEIDENTIFIER, TIPO VARCHAR(10), ACAO VARCHAR(10), TENTATIVAS INT, ID_BOLETO BIGINT, ID_CONVENIO INT, AMBIENTE VARCHAR(10), COOPERATIVA CHAR(4), POSTO CHAR(2), BENEFICIARIO CHAR(5), NOSSO_NUMERO CHAR(9), SEU_NUMERO VARCHAR(10));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), STATUS VARCHAR(12), SITUACAO VARCHAR(12));
DECLARE @j TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, SITUACAO VARCHAR(12));
DECLARE @k TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);
DECLARE @b TABLE (SEQ INT PRIMARY KEY, ID BIGINT, NN CHAR(9), LINHA CHAR(47));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @T DATETIME2(0) = SYSDATETIME(), @E INT, @K1 INT, @V INT, @C1 INT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
DECLARE @P BIGINT, @Q UNIQUEIDENTIFIER, @Q0 UNIQUEIDENTIFIER, @Bol BIGINT, @NN VARCHAR(20), @L VARCHAR(60), @I INT, @Mail INT;

INSERT @r SELECT N'parâmetros 209 a 213, API desligada de fábrica', N'209:N,210:10,211:3,212:5,213:SISTEMA_AVISO', STRING_AGG(CONCAT(NUMERO, ':', VALOR_PADRAO), ',') WITHIN GROUP (ORDER BY NUMERO) FROM SIS.Parametro WHERE CHAVE LIKE 'COBR[_]API[_]%' AND NUMERO <= 213;
INSERT @r SELECT N'fora do banco SISTEMACMJ, só o simulador (boleto de verdade também)', N'SIMULADOR|SIMULADOR', CONCAT(COBR.fn_COBR_Api_Ambiente(0), '|', COBR.fn_COBR_Api_Ambiente(1));

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO');
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE LIKE 'COBR[_]API[_]%';
UPDATE COBR.Api_Pedido SET STATUS = 'CANCELADO' WHERE STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B7a Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B7a', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K1, '0999', '11', '12345', 'API', 'PRODUCAO', 'DMI', @Hoje); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Ana B7a', '52998224725', 1, 1); SET @C1 = SCOPE_IDENTITY();
-- 1 caminho feliz; 2 incerto e existe; 3 incerto e não existe; 4 recusado; 5 cancelado antes de ir; 6 cancelado depois de incerto; 7 dados trocados; 8 recusa após incerto; 9 sem conexão até parar; 10 CNAB (fora da fila); 11 já registrado
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO,
       BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -9800 - s.SEQ, -1, @E, @C1, CASE s.SEQ WHEN 10 THEN 'CNAB240' ELSE 'API' END, CASE s.SEQ WHEN 11 THEN 'REGISTRADO' ELSE 'EMITIDO' END, n.NN, s.SEQ, 11, @Hoje, DATEADD(DAY, 30, @Hoje), 100, 'DMI', '0999', '11', '12345',
       N'Empresa B7a Ltda', '11222333000181', N'Rua Um, 10', N'Ana B7a', '52998224725', N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11)) s (SEQ)
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 3, s.SEQ) AS NN) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', 100, DATEADD(DAY, 30, @Hoje)) c;
INSERT @b SELECT PARCELA, ID_BOLETO, NOSSO_NUMERO, LINHA_DIGITAVEL FROM COBR.Boleto WHERE ID_CONVENIO = @V;
INSERT @r SELECT N'boleto novo da API entra na fila sozinho; CNAB e já registrado não', N'1,2,3,4,5,6,7,8,9', STRING_AGG(CONVERT(VARCHAR(5), b.SEQ), ',') WITHIN GROUP (ORDER BY b.SEQ) FROM COBR.Api_Pedido p JOIN @b b ON b.ID = p.ID_BOLETO WHERE p.TIPO = 'REGISTRAR' AND p.STATUS = 'PENDENTE';

-- API desligada: nada sai, mas o cancelado antes de ir ao banco se resolve
SELECT @Bol = ID FROM @b WHERE SEQ = 5;
UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA', MOTIVO_SITUACAO = N'Cliente desistiu.' WHERE ID_BOLETO = @Bol;
SET @T = DATEADD(MINUTE, 1, @T);
INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T;
INSERT @r SELECT N'API desligada: nada é capturado', N'0', CONVERT(VARCHAR(5), COUNT(*)) FROM @c;
INSERT @r SELECT N'baixa pedida sem ter ido ao banco: cancelado aqui, pedidos encerrados', N'CANCELADO|Cancelado antes de chegar ao banco. Cliente desistiu.|BAIXAR:CANCELADO,REGISTRAR:CANCELADO',
       CONCAT(SITUACAO, '|', MOTIVO_SITUACAO, '|', (SELECT STRING_AGG(CONCAT(TIPO, ':', STATUS), ',') WITHIN GROUP (ORDER BY TIPO) FROM COBR.Api_Pedido WHERE ID_BOLETO = @Bol)) FROM COBR.Boleto WHERE ID_BOLETO = @Bol;

UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'COBR_API_LIGADA';
INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Servidor = N'TESTE', @Agora = @T;
INSERT @r SELECT N'captura: os 8, para registrar, no simulador', N'8|8|8|8', CONCAT(COUNT(*), '|', SUM(CASE ACAO WHEN 'REGISTRAR' THEN 1 ELSE 0 END), '|', SUM(CASE AMBIENTE WHEN 'SIMULADOR' THEN 1 ELSE 0 END), '|', COUNT(DISTINCT ID_REQUISICAO)) FROM @c;
INSERT @r SELECT N'capturado vira ENVIADO: não dá mais para cancelar só aqui', N'8', CONVERT(VARCHAR(5), COUNT(*)) FROM COBR.Boleto WHERE ID_CONVENIO = @V AND SITUACAO = 'ENVIADO';
DECLARE @x TABLE (N INT); 
DELETE @c; INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T;
INSERT @r SELECT N'o mesmo pedido não é capturado duas vezes', N'0', CONVERT(VARCHAR(5), COUNT(*)) FROM @c;

-- 1: registrado
SELECT @P = p.ID_API_PEDIDO, @Q = p.ID_REQUISICAO, @NN = b.NN, @L = b.LINHA, @Bol = b.ID FROM COBR.Api_Pedido p JOIN @b b ON b.ID = p.ID_BOLETO WHERE b.SEQ = 1;
SET @Q0 = NEWID();
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q0, 'REGISTRADO', 201, N'', @NN, @L, N'pix', @T;
INSERT @r SELECT N'resposta de outra requisição não vale', N'0|PROCESSANDO|ENVIADO', CONCAT(SUCESSO, '|', STATUS, '|', SITUACAO) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'REGISTRADO', 201, N'', @NN, @L, N'pix-copia-cola', @T;
INSERT @r SELECT N'registrado: situação, PIX e linha do tempo', N'1|CONCLUIDO|REGISTRADO|pix-copia-cola|Registrado no Sicredi pela API.', CONCAT(g.SUCESSO, '|', g.STATUS, '|', g.SITUACAO, '|', b.PIX_COPIA_COLA, '|', b.MOTIVO_SITUACAO) FROM @g g JOIN COBR.Boleto b ON b.ID_BOLETO = @Bol; DELETE @g;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'RECUSADO', 422, N'x', @Agora = @T;
INSERT @r SELECT N'resposta repetida não muda o que já terminou', N'0|CONCLUIDO|REGISTRADO', CONCAT(SUCESSO, '|', STATUS, '|', SITUACAO) FROM @g; DELETE @g;

-- 4: recusado de primeira
SELECT @P = p.ID_API_PEDIDO, @Q = p.ID_REQUISICAO, @Bol = b.ID FROM COBR.Api_Pedido p JOIN @b b ON b.ID = p.ID_BOLETO WHERE b.SEQ = 4;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'RECUSADO', 422, N'CEP inválido', @Agora = @T;
INSERT @r SELECT N'recusado: motivo na linha do tempo e parcela livre', N'RECUSADO|RECUSADO|Sicredi: CEP inválido', CONCAT(g.STATUS, '|', g.SITUACAO, '|', b.MOTIVO_SITUACAO) FROM @g g JOIN COBR.Boleto b ON b.ID_BOLETO = @Bol; DELETE @g;

-- 7: dados que não batem
SELECT @Mail = COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'BOLETO_API';
SELECT @P = p.ID_API_PEDIDO, @Q = p.ID_REQUISICAO FROM COBR.Api_Pedido p JOIN @b b ON b.ID = p.ID_BOLETO WHERE b.SEQ = 7;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'REGISTRADO', 201, N'', '263999999', '', N'', @T;
INSERT @r SELECT N'nosso número diferente: para, não libera para o cliente e avisa', N'ERRO|ENVIADO|1', CONCAT(STATUS, '|', SITUACAO, '|', (SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'BOLETO_API') - @Mail) FROM @g; DELETE @g;

-- 2, 3, 6 e 8: sem resposta certa
DECLARE cur CURSOR LOCAL STATIC FOR SELECT p.ID_API_PEDIDO, p.ID_REQUISICAO FROM COBR.Api_Pedido p JOIN @b b ON b.ID = p.ID_BOLETO WHERE b.SEQ IN (2, 3, 6, 8);
OPEN cur; FETCH NEXT FROM cur INTO @P, @Q;
WHILE @@FETCH_STATUS = 0 BEGIN INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'INCERTO', 504, N'Tempo esgotado', @Agora = @T; FETCH NEXT FROM cur INTO @P, @Q; END; CLOSE cur; DEALLOCATE cur;
INSERT @r SELECT N'incerto: volta para a fila, consulta antes, espera 2 minutos, boleto continua ENVIADO', N'4|4|4|4', CONCAT((SELECT COUNT(*) FROM @g WHERE STATUS = 'PENDENTE' AND SITUACAO = 'ENVIADO'), '|', SUM(CONVERT(INT, p.CONSULTAR_ANTES)), '|', SUM(CONVERT(INT, p.TEVE_INCERTO)), '|', SUM(CASE WHEN p.PROXIMA_TENTATIVA = DATEADD(MINUTE, 2, @T) THEN 1 ELSE 0 END))
FROM COBR.Api_Pedido p JOIN @b b ON b.ID = p.ID_BOLETO WHERE b.SEQ IN (2, 3, 6, 8); DELETE @g;
SELECT @Bol = ID FROM @b WHERE SEQ = 6;
INSERT @j EXEC COBR.COBR_Boleto_Cancelar @IdUsuario = @Geral, @IdBoleto = @Bol, @Motivo = N'Teste do B7a';
INSERT @r SELECT N'cancelar o incerto: pede a baixa, com a mensagem da API', N'1|BAIXA_PEDIDA|S', CONCAT(SUCESSO, '|', SITUACAO, '|', CASE WHEN MENSAGEM LIKE N'%o sistema envia ao Sicredi%' THEN 'S' ELSE 'N' END) FROM @j; DELETE @j;
DELETE @c; INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T;
INSERT @r SELECT N'antes da hora só volta o do cancelamento, para consultar (e a baixa espera)', N'6:REGISTRAR:CONSULTAR', STRING_AGG(CONCAT(b.SEQ, ':', c.TIPO, ':', c.ACAO), ',') WITHIN GROUP (ORDER BY b.SEQ) FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO;
SELECT @P = ID_API_PEDIDO, @Q = ID_REQUISICAO FROM @c;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'NAO_EXISTE', 404, N'', @Agora = @T;
INSERT @r SELECT N'o banco não tem o que ia ser baixado: cancelado, nada mais na fila', N'CANCELADO|CANCELADO|0', CONCAT(STATUS, '|', SITUACAO, '|', (SELECT COUNT(*) FROM COBR.Api_Pedido WHERE ID_BOLETO = @Bol AND STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO'))) FROM @g; DELETE @g;

SET @T = DATEADD(MINUTE, 3, @T);
DELETE @c; INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T;
INSERT @r SELECT N'na hora: consulta, não manda de novo', N'2:CONSULTAR,3:CONSULTAR,8:CONSULTAR', STRING_AGG(CONCAT(b.SEQ, ':', c.ACAO), ',') WITHIN GROUP (ORDER BY b.SEQ) FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO;
SELECT @P = c.ID_API_PEDIDO, @Q = c.ID_REQUISICAO, @NN = b.NN, @L = b.LINHA FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO WHERE b.SEQ = 2;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'EM_CARTEIRA', 200, N'', @NN, @L, N'', @T;
INSERT @r SELECT N'a consulta achou: registrado, e avisa que veio sem QR Code', N'CONCLUIDO|REGISTRADO|Registrado no Sicredi pela API. Veio sem o QR Code PIX.', CONCAT(g.STATUS, '|', g.SITUACAO, '|', b.MOTIVO_SITUACAO) FROM @g g JOIN @b x ON x.SEQ = 2 JOIN COBR.Boleto b ON b.ID_BOLETO = x.ID; DELETE @g;
SELECT @P = c.ID_API_PEDIDO, @Q = c.ID_REQUISICAO FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO WHERE b.SEQ = 3;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'NAO_EXISTE', 404, N'', @Agora = @T; DELETE @g;
SELECT @P = c.ID_API_PEDIDO, @Q = c.ID_REQUISICAO FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO WHERE b.SEQ = 8;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'NAO_EXISTE', 404, N'', @Agora = @T; DELETE @g;
DELETE @c; INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T;
INSERT @r SELECT N'a consulta não achou: aí sim manda de novo', N'3:REGISTRAR,8:REGISTRAR', STRING_AGG(CONCAT(b.SEQ, ':', c.ACAO), ',') WITHIN GROUP (ORDER BY b.SEQ) FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO;
SELECT @P = c.ID_API_PEDIDO, @Q = c.ID_REQUISICAO FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO WHERE b.SEQ = 8;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'RECUSADO', 422, N'Nosso número já cadastrado', @Agora = @T;
INSERT @r SELECT N'recusa depois de uma tentativa incerta: não libera a parcela, consulta', N'PENDENTE|ENVIADO|1', CONCAT(g.STATUS, '|', g.SITUACAO, '|', p.CONSULTAR_ANTES) FROM @g g JOIN COBR.Api_Pedido p ON p.ID_API_PEDIDO = @P; DELETE @g;
SET @T = DATEADD(MINUTE, 3, @T);
DELETE @c; INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T;
SELECT @Q = ID_REQUISICAO FROM @c WHERE ID_API_PEDIDO = @P;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'NAO_EXISTE', 404, N'', @Agora = @T;
INSERT @r SELECT N'a consulta confirmou que não existe: aí é recusado mesmo', N'RECUSADO|RECUSADO|Nosso número já cadastrado', CONCAT(STATUS, '|', SITUACAO, '|', MENSAGEM) FROM @g; DELETE @g;

-- 3 ficou capturado e o serviço parou
SET @T = DATEADD(MINUTE, 20, @T);
DELETE @c; INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T;
INSERT @r SELECT N'serviço parou no meio: volta consultando (o 9 também)', N'3:CONSULTAR,9:CONSULTAR', STRING_AGG(CONCAT(b.SEQ, ':', c.ACAO), ',') WITHIN GROUP (ORDER BY b.SEQ) FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO;
SELECT @P = c.ID_API_PEDIDO, @Q = c.ID_REQUISICAO, @NN = b.NN, @Bol = b.ID FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO WHERE b.SEQ = 3;
UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_BOLETO = @Bol;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'REGISTRADO', 200, N'', @NN, '', N'', @T;
INSERT @r SELECT N'baixa pedida enquanto consultava: o registro termina e a baixa segue', N'CONCLUIDO|BAIXA_PEDIDA', CONCAT(STATUS, '|', SITUACAO) FROM @g; DELETE @g;

-- 9: sem conexão até parar
SELECT @Mail = COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'BOLETO_API'; SET @I = 0;
SELECT @P = p.ID_API_PEDIDO, @Q = p.ID_REQUISICAO FROM COBR.Api_Pedido p JOIN @b b ON b.ID = p.ID_BOLETO WHERE b.SEQ = 9;
WHILE @I < 12 AND EXISTS (SELECT 1 FROM COBR.Api_Pedido WHERE ID_API_PEDIDO = @P AND STATUS <> 'ERRO')
BEGIN
    INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'NAO_ENVIADO', 0, N'Sem conexão', @Agora = @T;
    SELECT @T = DATEADD(HOUR, 2, @T), @I += 1;
    UPDATE COBR.Api_Pedido SET STATUS = 'PROCESSANDO', TENTATIVAS += 1, ID_REQUISICAO = NEWID(), ACAO = 'CONSULTAR', DT_CAPTURA = @T WHERE ID_API_PEDIDO = @P AND STATUS = 'PENDENTE';
    SELECT @Q = ID_REQUISICAO FROM COBR.Api_Pedido WHERE ID_API_PEDIDO = @P;
END;
INSERT @r SELECT N'sem conexão: para na 10ª, com um aviso na 3ª e outro ao parar', N'ERRO|10|2', CONCAT(STATUS, '|', TENTATIVAS, '|', (SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'BOLETO_API') - @Mail) FROM COBR.Api_Pedido WHERE ID_API_PEDIDO = @P; DELETE @g;
INSERT @k EXEC COBR.COBR_Api_Pedido_Reenviar @IdUsuario = -1, @IdPedido = @P;
INSERT @k EXEC COBR.COBR_Api_Pedido_Reenviar @IdUsuario = @Geral, @IdPedido = @P;
INSERT @k EXEC COBR.COBR_Api_Pedido_Reenviar @IdUsuario = @Geral, @IdPedido = @P;
INSERT @r SELECT N'reenviar: sem permissão, com permissão e de novo', N'1|PENDENTE|0', CONCAT((SELECT SUM(CONVERT(INT, SUCESSO)) FROM @k), '|', STATUS, '|', TENTATIVAS) FROM COBR.Api_Pedido WHERE ID_API_PEDIDO = @P; DELETE @k;
UPDATE COBR.Api_Pedido SET STATUS = 'CANCELADO' WHERE ID_API_PEDIDO = @P;

-- baixa: 3 (pedida), 1 e 11 (registrados)
UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_BOLETO IN (SELECT ID FROM @b WHERE SEQ IN (1, 2, 11));
SET @T = DATEADD(MINUTE, 1, @T);
DELETE @c; INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T;
INSERT @r SELECT N'baixas na fila', N'1:BAIXAR,2:BAIXAR,3:BAIXAR,11:BAIXAR', STRING_AGG(CONCAT(b.SEQ, ':', c.ACAO), ',') WITHIN GROUP (ORDER BY b.SEQ) FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO;
SELECT @P = c.ID_API_PEDIDO, @Q = c.ID_REQUISICAO FROM @c c JOIN @b b ON b.ID = c.ID_BOLETO WHERE b.SEQ = 1;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'ACEITO', 202, N'', @Agora = @T;
INSERT @r SELECT N'baixa aceita: ainda não é baixado, falta confirmar', N'PENDENTE|BAIXA_PEDIDA', CONCAT(STATUS, '|', SITUACAO) FROM @g; DELETE @g;
SET @T = DATEADD(MINUTE, 11, @T); DELETE FROM @x;
INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T; SELECT @Q = ID_REQUISICAO FROM COBR.Api_Pedido WHERE ID_API_PEDIDO = @P;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'EM_CARTEIRA', 200, N'', @Agora = @T;
INSERT @r SELECT N'ainda em carteira: espera uma hora, sem contar tentativa', N'PENDENTE|0|60', CONCAT(p.STATUS, '|', p.TENTATIVAS, '|', DATEDIFF(MINUTE, @T, p.PROXIMA_TENTATIVA)) FROM COBR.Api_Pedido p WHERE ID_API_PEDIDO = @P; DELETE @g;
SET @T = DATEADD(MINUTE, 61, @T);
INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T; SELECT @Q = ID_REQUISICAO FROM COBR.Api_Pedido WHERE ID_API_PEDIDO = @P;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'BAIXADO', 200, N'', @Agora = @T;
INSERT @r SELECT N'baixa confirmada', N'CONCLUIDO|BAIXADO', CONCAT(STATUS, '|', SITUACAO) FROM @g; DELETE @g;
SELECT @P = p.ID_API_PEDIDO, @Q = p.ID_REQUISICAO FROM COBR.Api_Pedido p JOIN @b b ON b.ID = p.ID_BOLETO WHERE b.SEQ = 2 AND p.TIPO = 'BAIXAR';
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'LIQUIDADO', 200, N'', @Agora = @T;
INSERT @r SELECT N'pago antes da baixa: o pedido termina e o boleto espera o pagamento (B7e)', N'CONCLUIDO|BAIXA_PEDIDA', CONCAT(STATUS, '|', SITUACAO) FROM @g; DELETE @g;
SELECT @P = p.ID_API_PEDIDO, @Q = p.ID_REQUISICAO FROM COBR.Api_Pedido p JOIN @b b ON b.ID = p.ID_BOLETO WHERE b.SEQ = 11 AND p.TIPO = 'BAIXAR';
UPDATE COBR.Api_Pedido SET ACAO = 'BAIXAR', STATUS = 'PROCESSANDO' WHERE ID_API_PEDIDO = @P;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'RECUSADO', 422, N'Em protesto', @Agora = @T; DELETE @g;
UPDATE COBR.Api_Pedido SET ACAO = 'CONSULTAR', STATUS = 'PROCESSANDO' WHERE ID_API_PEDIDO = @P;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P, @Q, 'EM_CARTEIRA', 200, N'', @Agora = @T;
INSERT @r SELECT N'baixa recusada e o boleto continua valendo: para e diz o motivo', N'ERRO|BAIXA_PEDIDA|O Sicredi recusou a baixa: Em protesto', CONCAT(STATUS, '|', SITUACAO, '|', MENSAGEM) FROM @g; DELETE @g;

-- troca de canal e API desligada
DECLARE @Conta INT = @K1;
INSERT @k EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @Conta, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Canal = 'CNAB240', @Situacao = 'PRODUCAO', @ByteCnab = 2, @ByteApi = 3, @Hibrido = 1, @Especie = 'DMI', @DtHomologacao = @Hoje;
INSERT @r SELECT N'troca de canal com boleto a caminho: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'O canal não pode mudar agora%' THEN 'S' ELSE MENSAGEM END) FROM @k; DELETE @k;
UPDATE COBR.Boleto SET SITUACAO = 'CANCELADO' WHERE ID_CONVENIO = @V AND SITUACAO IN ('EMITIDO', 'ENVIADO');
INSERT @k EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @Conta, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Canal = 'CNAB240', @Situacao = 'PRODUCAO', @ByteCnab = 2, @ByteApi = 3, @Hibrido = 1, @Especie = 'DMI', @DtHomologacao = @Hoje;
INSERT @r SELECT N'só com baixa pedida pela API: pode ir para o CNAB 240', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM END) FROM @k; DELETE @k;
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'COBR_API_LIGADA';
INSERT @k EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @Conta, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Canal = 'API', @Situacao = 'PRODUCAO', @ByteCnab = 2, @ByteApi = 3, @Hibrido = 1, @Especie = 'DMI', @DtHomologacao = @Hoje;
INSERT @r SELECT N'API desligada: o convênio não liga nela, e cita o nº 209', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'A API do Sicredi está desligada%209%' THEN 'S' ELSE MENSAGEM END) FROM @k; DELETE @k;

INSERT @r SELECT N'nenhum erro técnico registrado pela fila', N'0', CONVERT(VARCHAR(5), COUNT(*)) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%COBR[_]Api%' AND DT_ERRO >= DATEADD(MINUTE, -5, SYSDATETIME());
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
