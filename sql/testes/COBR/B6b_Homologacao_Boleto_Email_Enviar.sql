/*******************************************************************************
  Teste       : B6b - envio do boleto por e-mail (COBR_Boleto_Email_Enviar): e-mail na fila e
                registro de cada boleto na mesma transação, recusas e falha no meio
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem manda e-mail.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(1500), OBTIDO NVARCHAR(1500));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_SAIDA BIGINT, ID_EMAIL BIGINT, QTD INT);
DECLARE @b TABLE (SEQ INT PRIMARY KEY, CLIENTE INT, SITUACAO VARCHAR(12), HOMOLOGACAO BIT, VENC DATE, VALOR DECIMAL(18,2), PARCELA INT, QTD INT, REFERENTE NVARCHAR(100), PIX NVARCHAR(100), ID_BOLETO BIGINT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @E INT, @K1 INT, @V INT, @C1 INT, @C2 INT, @C3 INT, @J NVARCHAR(MAX), @N BIGINT, @IdSaida BIGINT, @IdEmail BIGINT, @Fila BIGINT, @Saidas BIGINT, @Falhou NVARCHAR(400) = N'',
        @Assunto NVARCHAR(200) = N'B6b ' + CONVERT(NVARCHAR(40), NEWID()), @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
DECLARE @Antigo DATE = DATEADD(DAY, -20, @Hoje), @Futuro DATE = DATEADD(DAY, 10, @Hoje);

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE LIKE 'COBR[_]EMAIL[_]%' OR CHAVE IN ('COBR_BOLETO_INSTRUCAO', 'COBR_BOLETO_PDF_MAX');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, NOME_FANTASIA, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B6b Ltda', N'Fantasia', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B6b', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, INSTRUCAO) VALUES (@K1, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje, N''); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Ana B6b', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C1 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Bruno B6b', '11144477735', 1, 1); SET @C2 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Carla B6b', '12345678909', 1, 1); SET @C3 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, RECEBE_COBRANCA) VALUES (@C1, 'EMAIL', N'principal@x.com', 1, 0), (@C1, 'EMAIL', N'cob1@x.com', 0, 1), (@C1, 'EMAIL', N'cob2@x.com', 0, 1), (@C2, 'EMAIL', N'bruno@x.com', 1, 0);
-- cliente 1: a vencer com PIX, vencido, a vencer sem referente; cliente 2: dois vencidos; cliente 3: sem e-mail
INSERT @b (SEQ, CLIENTE, SITUACAO, HOMOLOGACAO, VENC, VALOR, PARCELA, QTD, REFERENTE, PIX) VALUES
       (1, 1, 'REGISTRADO', 0, @Futuro, 1234.56, 3, 36, N'Apto 101', N'PIXB6B'), (2, 1, 'REGISTRADO', 0, @Antigo, 100, 1, 1, N'Sinal', N''), (3, 1, 'REGISTRADO', 0, DATEADD(DAY, 40, @Hoje), 50, 2, 9, N'', N''),
       (4, 2, 'REGISTRADO', 0, @Antigo, 10, 1, 2, N'Sala', N''), (5, 2, 'REGISTRADO', 0, DATEADD(DAY, -50, @Hoje), 20, 2, 2, N'Sala', N''),
       (6, 3, 'REGISTRADO', 0, @Futuro, 30, 1, 1, N'Loja', N''), (7, 1, 'LIQUIDADO', 0, @Futuro, 60, 1, 1, N'Pago', N''), (8, 1, 'EMITIDO', 0, @Futuro, 70, 1, 1, N'Novo', N''),
       (9, 1, 'ENVIADO', 1, @Futuro, 80, 1, 1, N'Homologação', N''), (10, 1, 'REGISTRADO', 0, '20261225', 1000, 1, 1, N'Natal', N'');
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, REFERENTE, DT_EMISSAO, DT_VENCIMENTO, VALOR,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF,
       CODIGO_BARRAS, LINHA_DIGITAVEL, PIX_COPIA_COLA)
SELECT @V, -9600 - b.SEQ, -1, @E, CASE b.CLIENTE WHEN 1 THEN @C1 WHEN 2 THEN @C2 ELSE @C3 END, 'CNAB240', b.HOMOLOGACAO, b.SITUACAO, n.NN, b.PARCELA, b.QTD, b.REFERENTE, DATEADD(DAY, -60, @Hoje), b.VENC, b.VALOR,
       2, 1, 'DMI', '0999', '11', '12345', N'Empresa B6b Ltda', '11222333000181', N'Rua Um, 10', N'Cliente', '52998224725', N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL, b.PIX
FROM @b b
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 9, b.SEQ) AS NN) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', b.VALOR, b.VENC) c;
UPDATE b SET b.ID_BOLETO = x.ID_BOLETO FROM @b b JOIN COBR.Boleto x ON x.ID_CONVENIO = @V AND x.ID_PARCELA = -9600 - b.SEQ;

SELECT @Fila = COUNT(*) FROM SIS.Email_Fila; SELECT @Saidas = COUNT(*) FROM SIS.Saida;

-- recusas: nada na fila nem no registro
SELECT @J = CONCAT('[', ID_BOLETO, ']') FROM @b WHERE SEQ = 1;
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = -1, @Boletos = @J, @Para = N'a@x.com';
INSERT @r SELECT N'sem permissão', N'0|Você não tem permissão para ver os boletos.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @s; DELETE @s;
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = N'x', @Para = N'a@x.com';
INSERT @r SELECT N'pedido vazio', N'0|Escolha pelo menos um boleto.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @s; DELETE @s;
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = N'[-5]', @Para = N'a@x.com';
INSERT @r SELECT N'boleto que não existe', N'0|Boleto não encontrado.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @s; DELETE @s;
SELECT @J = N'[' + STRING_AGG(CONVERT(NVARCHAR(20), ID_BOLETO), N',') + N']' FROM @b WHERE SEQ IN (1, 4);
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = @J, @Para = N'a@x.com', @Arquivo = N'B.pdf', @Caminho = N'C:\nao\B.pdf';
INSERT @r SELECT N'dois clientes no mesmo e-mail: recusa', N'0|Cada e-mail leva os boletos de um cliente e de uma empresa só.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @s; DELETE @s;
SELECT @J = N'[' + STRING_AGG(CONVERT(NVARCHAR(20), ID_BOLETO), N',') + N']' FROM @b WHERE SEQ IN (1, 8);
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = @J, @Para = N'a@x.com', @Arquivo = N'B.pdf', @Caminho = N'C:\nao\B.pdf';
INSERT @r SELECT N'um ainda não registrado no banco: nada sai, com o motivo', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Nada foi enviado. Boleto %: O banco ainda não confirmou%' THEN 'S' ELSE MENSAGEM END) FROM @s; DELETE @s;
SELECT @J = N'[' + STRING_AGG(CONVERT(NVARCHAR(20), ID_BOLETO), N',') + N']' FROM @b WHERE SEQ IN (1, 2);
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = @J, @Para = N'errado', @SomenteConferir = 1;
INSERT @r SELECT N'endereço errado: recusa já na conferência', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%"errado" não é um e-mail válido%' THEN 'S' ELSE MENSAGEM END) FROM @s; DELETE @s;
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = @J, @Para = N'cob1@x.com', @SomenteConferir = 1;
INSERT @r SELECT N'conferência certa: nada gravado', N'1|Conferido.|-|-|2', CONCAT(SUCESSO, '|', MENSAGEM, '|', ISNULL(CONVERT(VARCHAR(20), ID_SAIDA), '-'), '|', ISNULL(CONVERT(VARCHAR(20), ID_EMAIL), '-'), '|', QTD) FROM @s; DELETE @s;
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = @J, @Para = N'cob1@x.com';
INSERT @r SELECT N'sem o arquivo: recusa', N'0|O arquivo para anexar não foi gerado.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @s; DELETE @s;
INSERT @r SELECT N'depois das recusas: fila, saídas e boletos sem nada novo', N'0|0|0', CONCAT((SELECT COUNT(*) FROM SIS.Email_Fila) - @Fila, '|', (SELECT COUNT(*) FROM SIS.Saida) - @Saidas, '|',
       (SELECT COUNT(*) FROM COBR.Boleto_Saida x JOIN @b b ON b.ID_BOLETO = x.ID_BOLETO));

-- envio: um e-mail com os dois boletos
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = @J, @Para = N'cob1@x.com; cob2@x.com', @Assunto = @Assunto, @Mensagem = N'Olá.', @Titulo = N'2 boletos', @Filtros = N'FILTRO INTERNO',
     @Arquivo = N'Boletos_2.pdf', @Caminho = N'C:\nao\existe\Boletos_2.pdf', @Tamanho = 10, @Hash = 'ab';
SELECT @IdSaida = ID_SAIDA, @IdEmail = ID_EMAIL FROM @s;
INSERT @r SELECT N'enviado', N'1|E-mail colocado na fila de envio.|2', CONCAT(SUCESSO, '|', MENSAGEM, '|', QTD) FROM @s; DELETE @s;
INSERT @r SELECT N'fila: um e-mail, com o PDF, sem dados internos', N'1|1|Boletos_2.pdf|N', CONCAT((SELECT COUNT(*) FROM SIS.Email_Fila) - @Fila, '|', (SELECT COUNT(*) FROM SIS.Email_Fila_Anexo a WHERE a.ID_EMAIL = @IdEmail), '|',
       (SELECT MAX(a.NOME_EXIBICAO) FROM SIS.Email_Fila_Anexo a WHERE a.ID_EMAIL = @IdEmail), '|', (SELECT CASE WHEN f.CORPO_HTML LIKE N'%FILTRO INTERNO%' OR f.CORPO_HTML LIKE N'%Enviado por%' THEN 'S' ELSE 'N' END FROM SIS.Email_Fila f WHERE f.ID_EMAIL = @IdEmail));
INSERT @r SELECT N'registro: os dois boletos na mesma saída, com os destinatários', N'2|0|ENVIAR|Para: cob1@x.com; cob2@x.com', CONCAT(COUNT(*), '|', MAX(CONVERT(INT, x.CONFERENCIA)), '|', MAX(s.ACAO), '|', MAX(s.DESTINATARIOS))
FROM COBR.Boleto_Saida x JOIN SIS.Saida s ON s.ID_SAIDA = x.ID_SAIDA WHERE x.ID_SAIDA = @IdSaida;

-- o banco informou o pagamento depois da prévia: nada sai
INSERT INTO COBR.Retorno (ID_CONVENIO, NUMERO, DT_GERACAO, HASH_SHA256) VALUES (@V, 1, @Hoje, ''); SET @N = SCOPE_IDENTITY();
INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, PIX_URL, PIX_TXID, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, ID_BOLETO, DT_CREDITO, SITUACAO)
SELECT @N, 1, '06', '', '', '', '', 0, '', '', 0, 0, 0, 0, 0, 0, 0, 0, 0, '', '', 'PAGAR', '', N'', N'', 0, 0, ID_BOLETO, @Futuro, 'PENDENTE' FROM @b WHERE SEQ = 1;
SELECT @Fila = COUNT(*) FROM SIS.Email_Fila;
INSERT @s EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = @J, @Para = N'cob1@x.com', @Arquivo = N'B.pdf', @Caminho = N'C:\nao\B.pdf';
INSERT @r SELECT N'um deles já pago no banco: nada sai', N'0|S|0', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Nada foi enviado. Boleto %: Já foi pago%' THEN 'S' ELSE MENSAGEM END, '|', (SELECT COUNT(*) FROM SIS.Email_Fila) - @Fila) FROM @s; DELETE @s;
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));

-- falha técnica depois de o e-mail entrar na fila: desfaz o e-mail também (por último: desfaz o teste inteiro)
EXEC (N'CREATE TRIGGER COBR.tg_Teste_B6b ON COBR.Boleto_Saida AFTER INSERT AS THROW 50001, N''Falha provocada B6b'', 1;');
SELECT @J = CONCAT('[', ID_BOLETO, ']') FROM @b WHERE SEQ = 2;
SET @Assunto = @Assunto + N' falha';
BEGIN TRY
    EXEC COBR.COBR_Boleto_Email_Enviar @IdUsuario = @Geral, @Boletos = @J, @Para = N'cob1@x.com', @Assunto = @Assunto, @Arquivo = N'B.pdf', @Caminho = N'C:\nao\B.pdf';
END TRY BEGIN CATCH SET @Falhou = LEFT(ERROR_MESSAGE(), 400); END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r SELECT N'falha no registro do boleto: o e-mail sai da fila, e o erro fica no log', N'0|1', CONCAT((SELECT COUNT(*) FROM SIS.Email_Fila WHERE ASSUNTO LIKE N'%' + @Assunto), '|',
       (SELECT COUNT(*) FROM SIS.Log_Erro WHERE MENSAGEM = N'Falha provocada B6b' AND ETAPA = 'Registro dos boletos' AND DT_ERRO > DATEADD(MINUTE, -1, SYSDATETIME())));
DELETE FROM SIS.Log_Erro WHERE MENSAGEM = N'Falha provocada B6b';
INSERT @r SELECT N'nada do teste ficou', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM CAD.Empresa WHERE RAZAO_SOCIAL = N'Empresa B6b Ltda';

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
