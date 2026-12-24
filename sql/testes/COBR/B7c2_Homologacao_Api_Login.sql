/*******************************************************************************
  Teste       : B7c2 - API do Sicredi: login recusado (SEM_LOGIN) e fila sem as baixas
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem fala com o banco.
                O serviço de verdade, com o simulador: sql/local/B7c2_Fila_Do_Comeco_Ao_Fim_LOCAL.sql.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(1000), OBTIDO NVARCHAR(1000));
DECLARE @c TABLE (ID_API_PEDIDO BIGINT, ID_REQUISICAO UNIQUEIDENTIFIER, TIPO VARCHAR(10), ACAO VARCHAR(10), TENTATIVAS INT, ID_BOLETO BIGINT, ID_CONVENIO INT, AMBIENTE VARCHAR(10), COOPERATIVA CHAR(4), POSTO CHAR(2), BENEFICIARIO CHAR(5), NOSSO_NUMERO CHAR(9), SEU_NUMERO VARCHAR(10));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), STATUS VARCHAR(12), SITUACAO VARCHAR(12));
DECLARE @Hoje DATE = SYSDATETIME(), @T DATETIME2(0) = DATEADD(MINUTE, 1, SYSDATETIME()), @E INT, @K1 INT, @V INT, @C1 INT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
DECLARE @P1 BIGINT, @P2 BIGINT, @Q UNIQUEIDENTIFIER, @Mail INT, @IdMail BIGINT, @I INT = 0;

BEGIN TRAN;
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE LIKE 'COBR[_]API[_]%';
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'COBR_API_LIGADA';
UPDATE COBR.Api_Pedido SET STATUS = 'CANCELADO' WHERE STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B7c2 Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B7c2', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K1, '0999', '11', '12345', 'API', 'PRODUCAO', 'DMI', @Hoje); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Ana B7c2', '52998224725', 1, 1); SET @C1 = SCOPE_IDENTITY();
-- 1 e 2 novos; 3 registrado, com a baixa pedida
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO,
       BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -9600 - s.SEQ, -1, @E, @C1, 'API', CASE s.SEQ WHEN 3 THEN 'REGISTRADO' ELSE 'EMITIDO' END, n.NN, s.SEQ, 3, @Hoje, DATEADD(DAY, 30, @Hoje), 100, 'DMI', '0999', '11', '12345',
       N'Empresa B7c2 Ltda', '11222333000181', N'Rua Um, 10', N'Ana B7c2', '52998224725', N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM (VALUES (1), (2), (3)) s (SEQ)
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 3, s.SEQ) AS NN) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', 100, DATEADD(DAY, 30, @Hoje)) c;
UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_CONVENIO = @V AND PARCELA = 3;
SELECT @P1 = MAX(CASE b.PARCELA WHEN 1 THEN p.ID_API_PEDIDO END), @P2 = MAX(CASE b.PARCELA WHEN 2 THEN p.ID_API_PEDIDO END) FROM COBR.Api_Pedido p JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V;
SELECT @Mail = COUNT(*), @IdMail = ISNULL(MAX(ID_EMAIL), 0) FROM SIS.Email_Fila WHERE TIPO = 'BOLETO_API';

INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Quantidade = 1, @Agora = @T, @ComBaixa = 0;
INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Quantidade = 1, @Agora = @T, @ComBaixa = 0;
INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Quantidade = 1, @Agora = @T, @ComBaixa = 0;
INSERT @r SELECT N'um por vez, na ordem, e a baixa fica na fila', N'1:REGISTRAR,2:REGISTRAR|PENDENTE:0',
       CONCAT((SELECT STRING_AGG(CONCAT(b.PARCELA, ':', c.ACAO), ',') WITHIN GROUP (ORDER BY b.PARCELA) FROM @c c JOIN COBR.Boleto b ON b.ID_BOLETO = c.ID_BOLETO), '|',
              (SELECT CONCAT(p.STATUS, ':', p.TENTATIVAS) FROM COBR.Api_Pedido p JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V AND p.TIPO = 'BAIXAR'));

SELECT @Q = ID_REQUISICAO FROM @c WHERE ID_API_PEDIDO = @P1;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P1, @Q, 'SEM_LOGIN', 401, N'Login recusado (teste).', @Agora = @T;
SELECT @Q = ID_REQUISICAO FROM @c WHERE ID_API_PEDIDO = @P2;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P2, @Q, 'SEM_LOGIN', 401, N'Login recusado (teste).', @Agora = @T;
INSERT @r SELECT N'login recusado: espera 10 minutos, sem gastar tentativa e sem marcar dúvida', N'2|0|10|10|0', CONCAT(SUM(CASE STATUS WHEN 'PENDENTE' THEN 1 ELSE 0 END), '|', SUM(TENTATIVAS), '|', MIN(DATEDIFF(MINUTE, @T, PROXIMA_TENTATIVA)), '|', MAX(DATEDIFF(MINUTE, @T, PROXIMA_TENTATIVA)), '|',
       SUM(CONVERT(INT, TEVE_INCERTO) + CONVERT(INT, CONSULTAR_ANTES))) FROM COBR.Api_Pedido WHERE ID_API_PEDIDO IN (@P1, @P2);
INSERT @r SELECT N'um e-mail só para a empresa, com a conta, quantos esperam e o motivo', N'1|S|S|S|S', CONCAT(COUNT(*), '|', MAX(CASE WHEN ASSUNTO LIKE N'%Login no Sicredi não funciona: Empresa B7c2 Ltda' THEN 'S' ELSE 'N' END), '|',
       MAX(CASE WHEN CORPO_HTML LIKE N'%Cooperativa 0999, beneficiário 12345%' THEN 'S' ELSE 'N' END), '|', MAX(CASE WHEN CORPO_HTML LIKE N'%Boletos esperando: 3%' THEN 'S' ELSE 'N' END), '|', MAX(CASE WHEN CORPO_HTML LIKE N'%Login recusado (teste).%' THEN 'S' ELSE 'N' END))
FROM SIS.Email_Fila WHERE TIPO = 'BOLETO_API' AND ID_EMAIL > @IdMail;

-- quinze vezes seguidas (mais que o limite de tentativas)
WHILE @I < 15
BEGIN
    SELECT @T = DATEADD(MINUTE, 11, @T), @I += 1; DELETE @c;
    INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T, @ComBaixa = 0;
    SELECT @Q = ID_REQUISICAO FROM @c WHERE ID_API_PEDIDO = @P1;
    INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P1, @Q, 'SEM_LOGIN', 0, N'Login recusado (teste).', @Agora = @T;
END;
INSERT @r SELECT N'quinze vezes: não para, uma linha só no log e nenhum e-mail a mais no dia', N'PENDENTE|0|1|1', CONCAT(STATUS, '|', TENTATIVAS, '|', (SELECT COUNT(*) FROM COBR.Api_Pedido_Log WHERE ID_API_PEDIDO = @P1), '|', (SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'BOLETO_API') - @Mail) FROM COBR.Api_Pedido WHERE ID_API_PEDIDO = @P1;

-- o login voltou
SET @T = DATEADD(MINUTE, 11, @T); DELETE @c; DELETE @g;
INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T, @ComBaixa = 0;
SELECT @Q = ID_REQUISICAO FROM @c WHERE ID_API_PEDIDO = @P1;
INSERT @r SELECT N'depois do acerto: manda, sem precisar consultar', N'REGISTRAR|1', CONCAT(ACAO, '|', TENTATIVAS) FROM @c WHERE ID_API_PEDIDO = @P1;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P1, @Q, 'INCERTO', 504, N'Demorou', @Agora = @T;
SET @T = DATEADD(MINUTE, 11, @T); DELETE @c; DELETE @g;
INSERT @c EXEC COBR.COBR_Api_Pedido_Capturar @Agora = @T, @ComBaixa = 0;
SELECT @Q = ID_REQUISICAO FROM @c WHERE ID_API_PEDIDO = @P1;
INSERT @g EXEC COBR.COBR_Api_Pedido_Resultado_Gravar @P1, @Q, 'SEM_LOGIN', 0, N'', @Agora = @T;
INSERT @r SELECT N'login recusado na consulta: continua tendo de consultar antes', N'PENDENTE|1|1|1|O sistema não conseguiu entrar no Sicredi.', CONCAT(STATUS, '|', TENTATIVAS, '|', CONSULTAR_ANTES, '|', TEVE_INCERTO, '|', MENSAGEM) FROM COBR.Api_Pedido WHERE ID_API_PEDIDO = @P1;

INSERT @r SELECT N'nenhum erro técnico registrado pela fila', N'0', CONVERT(VARCHAR(5), COUNT(*)) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%COBR[_]Api%' AND DT_ERRO >= DATEADD(MINUTE, -5, SYSDATETIME());
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
