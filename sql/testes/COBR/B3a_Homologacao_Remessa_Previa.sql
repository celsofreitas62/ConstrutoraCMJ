/*******************************************************************************
  Teste       : B3a - boleto Sicredi, remessa CNAB 240: texto no padrão do banco,
                numeração, chave PIX e prévia do que vai na próxima remessa
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(600));
DECLARE @p TABLE (SEQ INT IDENTITY(1,1), SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400), AVISO_GERAL NVARCHAR(400), HOMOLOGACAO BIT, PROXIMO_NUMERO INT, QTD_ENTRADAS INT, QTD_BAIXAS INT, QTD_FORA INT,
       VALOR_ENTRADAS DECIMAL(18,2), ID_BOLETO BIGINT, MOVIMENTO CHAR(2), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), AVISO NVARCHAR(400), NOSSO_NUMERO VARCHAR(11), CLIENTE NVARCHAR(150),
       PARCELA SMALLINT, QTD_PARCELAS SMALLINT, DT_VENCIMENTO DATE, VALOR DECIMAL(18,2));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @b TABLE (SEQ INT PRIMARY KEY, SITUACAO VARCHAR(12), HOMOLOGACAO BIT, VENC INT, HIBRIDO BIT, CANAL VARCHAR(10), JUROS DECIMAL(9,4), NOME NVARCHAR(150), ENDERECO NVARCHAR(250), ID_BOLETO BIGINT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @E INT, @K INT, @V INT, @C INT, @M1 BIGINT, @M2 BIGINT, @Erro INT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');

-- texto
INSERT @r SELECT N'acento, apóstrofo, travessão e ordinal', N'CONCEICAO D AVILA & CIA - 1 ANDAR', COBR.fn_COBR_Texto_Cnab(N'Conceição D''Ávila & Cia – 1º andar', 40);
INSERT @r SELECT N'todos os acentos', N'AAAAAEEEEIIIIOOOOOUUUUCNY', COBR.fn_COBR_Texto_Cnab(N'áàâãäéèêëíìîïóòôõöúùûüçñý', NULL);
INSERT @r SELECT N'acento solto (letra + sinal)', N'JOAO', COBR.fn_COBR_Texto_Cnab(N'Joa' + NCHAR(771) + N'o', NULL);
INSERT @r SELECT N'sinais aceitos ficam; os outros viram espaço, sem repetir', N'!*-$()[]{},.;:/\#%&@+= A B', COBR.fn_COBR_Texto_Cnab(N'!*-$()[]{},.;:/\#%&@+= a_|"<>b?  ', NULL);
INSERT @r SELECT N'corte sem espaço no fim; NULL vira vazio', N'RUA|', CONCAT(COBR.fn_COBR_Texto_Cnab(N'Rua Um', 4), '|', COBR.fn_COBR_Texto_Cnab(NULL, 10));
INSERT @r SELECT N'texto de 400 posições', N'400', CONVERT(NVARCHAR(5), LEN(COBR.fn_COBR_Texto_Cnab(REPLICATE(N'é', 400), NULL)));

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B3a Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B3a', 'CORRENTE', @Banco, '12345', ''); SET @K = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K, '0999', '11', '12345', 'DESLIGADO', 'DMI', @Hoje); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente B3a', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();

-- recusas do convênio
INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = -1, @IdConvenio = @V;
INSERT @r SELECT N'sem permissão', N'1|0|Você não tem permissão para enviar boletos ao banco.', CONCAT(COUNT(*), '|', MAX(CONVERT(INT, SUCESSO_GERAL)), '|', MAX(MENSAGEM_GERAL)) FROM @p; DELETE @p;
INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = @Geral, @IdConvenio = -1;
INSERT @r SELECT N'convênio que não existe', N'0|Convênio não encontrado.', CONCAT(SUCESSO_GERAL, '|', MENSAGEM_GERAL) FROM @p; DELETE @p;
INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'convênio desligado', N'0|S', CONCAT(SUCESSO_GERAL, '|', CASE WHEN MENSAGEM_GERAL LIKE N'O convênio está desligado%' THEN 'S' ELSE MENSAGEM_GERAL END) FROM @p; DELETE @p;
UPDATE COBR.Convenio SET SITUACAO = 'PRODUCAO', CANAL = 'API' WHERE ID_CONVENIO = @V;
INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'canal API não gera arquivo', N'0|S', CONCAT(SUCESSO_GERAL, '|', CASE WHEN MENSAGEM_GERAL LIKE N'Este convênio usa a API%' THEN 'S' ELSE MENSAGEM_GERAL END) FROM @p; DELETE @p;
UPDATE COBR.Convenio SET CANAL = 'CNAB240' WHERE ID_CONVENIO = @V;
INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'conta sem dígito', N'0|S', CONCAT(SUCESSO_GERAL, '|', CASE WHEN MENSAGEM_GERAL LIKE N'Acerte o número e o dígito%' THEN 'S' ELSE MENSAGEM_GERAL END) FROM @p; DELETE @p;
UPDATE BANCO.Conta SET NUMERO_DV = '6' WHERE ID_CONTA = @K;
INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'nada para enviar: uma linha, próxima nº 1', N'1|0|1|Não há nada para enviar ao banco neste convênio.', CONCAT(COUNT(*), '|', MAX(CONVERT(INT, SUCESSO_GERAL)), '|', MAX(PROXIMO_NUMERO), '|', MAX(MENSAGEM_GERAL)) FROM @p; DELETE @p;

-- numeração
INSERT @g EXEC COBR.COBR_Remessa_Numero_Ajustar @IdUsuario = -1, @IdConvenio = @V, @UltimoNumero = 5;
INSERT @r SELECT N'numeração sem permissão', N'0', CONCAT(SUCESSO, '') FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Remessa_Numero_Ajustar @IdUsuario = @Geral, @IdConvenio = @V, @UltimoNumero = 50;
INSERT @r SELECT N'última remessa informada', N'1|Gravado: a próxima remessa será a nº 51.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Remessa_Numero_Ajustar @IdUsuario = @Geral, @IdConvenio = @V, @UltimoNumero = 5;
INSERT @r SELECT N'digitou errado e ainda não há remessa: pode voltar', N'1|5', CONCAT(SUCESSO, '|', (SELECT ULTIMO_NUMERO FROM COBR.Remessa_Numero WHERE ID_CONVENIO = @V AND HOMOLOGACAO = 0)) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Remessa_Numero_Ajustar @IdUsuario = @Geral, @IdConvenio = @V, @UltimoNumero = -1;
INSERT @r SELECT N'número inválido', N'0', CONCAT(SUCESSO, '') FROM @g; DELETE @g;

-- chave PIX
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'PRODUCAO', @Especie = 'DMI', @DtHomologacao = @Hoje, @ChavePix = '11222333000181';
INSERT @r SELECT N'chave PIX que não é aleatória: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Chave PIX:%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'PRODUCAO', @Especie = 'DMI', @DtHomologacao = @Hoje, @ChavePix = ' 123E4567-E89B-12D3-A456-426614174000 ';
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'PRODUCAO', @Especie = 'DMI', @DtHomologacao = @Hoje;
INSERT @r SELECT N'chave aleatória grava; sem informar, não apaga', N'2|123e4567-e89b-12d3-a456-426614174000', CONCAT(SUM(CONVERT(INT, SUCESSO)), '|', (SELECT CHAVE_PIX FROM COBR.Convenio WHERE ID_CONVENIO = @V)) FROM @g; DELETE @g;

-- boletos: um de cada caso, direto na tabela (a emissão é do B1b)
INSERT @b (SEQ, SITUACAO, HOMOLOGACAO, VENC, HIBRIDO, CANAL, JUROS, NOME, ENDERECO) VALUES
 (1, 'EMITIDO',      0, 10, 1, 'CNAB240', 1,      N'Ana', N'Rua Dois, 20'),
 (2, 'EMITIDO',      0,  0, 0, 'CNAB240', 1,      N'Bruno', N'Rua Dois, 20'),
 (3, 'EMITIDO',      0, 10, 1, 'CNAB240', 1,      N'Maria Aparecida da Conceição Gonçalves de Albuquerque', N'Avenida Presidente Juscelino Kubitschek de Oliveira, 1200, Apto 101'),
 (4, 'EMITIDO',      0, -1, 1, 'CNAB240', 1,      N'Davi', N'Rua Dois, 20'),
 (5, 'EMITIDO',      1, 10, 1, 'CNAB240', 1,      N'Eva', N'Rua Dois, 20'),
 (6, 'EMITIDO',      0, 10, 1, 'CNAB240', 0.9999, N'Flavio', N'Rua Dois, 20'),
 (7, 'EMITIDO',      0, 10, 1, 'CNAB240', 1,      N'Gil', N'???'),
 (8, 'EMITIDO',      0, 10, 1, 'API',     1,      N'Hugo', N'Rua Dois, 20'),
 (9, 'BAIXA_PEDIDA', 0, 10, 1, 'CNAB240', 1,      N'Ivo', N'Rua Dois, 20'),
 (10, 'BAIXA_PEDIDA', 0, 10, 1, 'CNAB240', 1,     N'Julia', N'Rua Dois, 20'),
 (11, 'BAIXA_PEDIDA', 0, -30, 1, 'CNAB240', 1,    N'Karen', N'Rua Dois, 20'),
 (12, 'ENVIADO',     0, 10, 1, 'CNAB240', 1,      N'Lia', N'Rua Dois, 20'),
 (13, 'REGISTRADO',  0, 10, 1, 'CNAB240', 1,      N'Mel', N'Rua Dois, 20'),
 (14, 'CANCELADO',   0, 10, 1, 'CNAB240', 1,      N'Nei', N'Rua Dois, 20');
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, HIBRIDO,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF,
       CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -9000 - b.SEQ, -1, @E, @C, b.CANAL, b.HOMOLOGACAO, b.SITUACAO, n.NN, b.SEQ, 14, DATEADD(DAY, -40, @Hoje), n.D, 100 + b.SEQ, b.HIBRIDO,
       2, b.JUROS, 'DMI', '0999', '11', '12345', N'Empresa B3a Ltda', '11222333000181', N'Rua Um, 10', b.NOME, '52998224725', b.ENDERECO, '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM @b b
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 2, b.SEQ) AS NN, DATEADD(DAY, b.VENC, @Hoje) AS D) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', 100 + b.SEQ, n.D) c;
UPDATE b SET b.ID_BOLETO = x.ID_BOLETO FROM @b b JOIN COBR.Boleto x ON x.ID_CONVENIO = @V AND x.ID_PARCELA = -9000 - b.SEQ;
-- remessa 1 já enviada (entradas de 10 e 11; a baixa do 11 já foi pedida nela por outro arquivo) e remessa 2 gerada e não enviada (entrada do 9)
INSERT INTO COBR.Remessa (ID_CONVENIO, NUMERO, SITUACAO, BENEFICIARIO, DT_ARQUIVO, SEQUENCIA_DIA, ARQUIVO, QTD_ENTRADAS, DT_ENVIO, USUARIO_ENVIO) VALUES (@V, 4, 'ENVIADA', '12345', @Hoje, 1, '12345XXX.001', 2, SYSDATETIME(), N'teste'); SET @M1 = SCOPE_IDENTITY();
INSERT INTO COBR.Remessa (ID_CONVENIO, NUMERO, BENEFICIARIO, DT_ARQUIVO, SEQUENCIA_DIA, ARQUIVO, QTD_ENTRADAS) VALUES (@V, 5, '12345', @Hoje, 2, '12345XXX.002', 1); SET @M2 = SCOPE_IDENTITY();
INSERT INTO COBR.Remessa_Item (ID_REMESSA, ID_BOLETO, MOVIMENTO) SELECT CASE SEQ WHEN 9 THEN @M2 ELSE @M1 END, ID_BOLETO, '01' FROM @b WHERE SEQ IN (9, 10);
INSERT INTO COBR.Remessa_Item (ID_REMESSA, ID_BOLETO, MOVIMENTO) SELECT @M1, ID_BOLETO, '02' FROM @b WHERE SEQ = 11;

INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'totais e mensagem', N'1|3|1|5|306.00|6|0|3 boletos novos e 1 pedido de baixa. 5 de fora: veja o motivo.', CONCAT(MAX(CONVERT(INT, SUCESSO_GERAL)), '|', MAX(QTD_ENTRADAS), '|', MAX(QTD_BAIXAS), '|', MAX(QTD_FORA), '|', MAX(VALOR_ENTRADAS), '|', MAX(PROXIMO_NUMERO), '|', MAX(CONVERT(INT, HOMOLOGACAO)), '|', MAX(MENSAGEM_GERAL)) FROM @p;
INSERT @r SELECT N'quem entra e quem fica, com o motivo', N'1:01:,2:01:,3:01:,4:01:VENCIDO,5:01:OUTRO_AMBIENTE,6:01:ENCARGO_DECIMAIS,7:01:PAGADOR_INVALIDO,9:02:ENTRADA_NAO_ENVIADA,10:02:',
       (SELECT STRING_AGG(CONCAT(b.SEQ, ':', p.MOVIMENTO, ':', p.CODIGO), ',') WITHIN GROUP (ORDER BY b.SEQ) FROM @p p JOIN @b b ON b.ID_BOLETO = p.ID_BOLETO);
INSERT @r SELECT N'todo motivo tem a frase; os de fora vêm primeiro', N'0|S', CONCAT(SUM(CASE WHEN (CODIGO = '' AND MENSAGEM <> N'') OR (CODIGO <> '' AND MENSAGEM = N'') THEN 1 ELSE 0 END), '|', CASE WHEN MAX(CASE WHEN CODIGO <> '' THEN SEQ END) < MIN(CASE WHEN CODIGO = '' THEN SEQ END) THEN 'S' ELSE 'N' END) FROM @p;
INSERT @r SELECT N'aviso: vence hoje', N'Vence hoje.', RTRIM(p.AVISO) FROM @p p JOIN @b b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.SEQ = 2;
INSERT @r SELECT N'aviso: nome e endereço cortados em 40', N'Nome cortado no banco: MARIA APARECIDA DA CONCEICAO GONCALVES D. Endereço cortado no banco: AVENIDA PRESIDENTE JUSCELINO KUBITSCHEK.', RTRIM(p.AVISO) FROM @p p JOIN @b b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.SEQ = 3;
INSERT @r SELECT N'cidade de 15 letras não avisa', N'', p.AVISO FROM @p p JOIN @b b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.SEQ = 1;
INSERT @r SELECT N'remessa gerada e não enviada: aviso geral', N'Falta marcar como enviada: remessa nº 5 (12345XXX.002).', MAX(AVISO_GERAL) FROM @p; DELETE @p;

-- pedido recusado pelo banco (ATIVO = 0) pode ir de novo; entrada enviada libera a baixa
UPDATE COBR.Remessa_Item SET ATIVO = 0 WHERE ID_REMESSA = @M1 AND MOVIMENTO = '02';
UPDATE COBR.Remessa SET SITUACAO = 'ENVIADA', DT_ENVIO = SYSDATETIME(), USUARIO_ENVIO = N'teste' WHERE ID_REMESSA = @M2;
INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'baixa liberada (9), baixa de novo (11), sem aviso geral', N'9,10,11|', CONCAT((SELECT STRING_AGG(b.SEQ, ',') WITHIN GROUP (ORDER BY b.SEQ) FROM @p p JOIN @b b ON b.ID_BOLETO = p.ID_BOLETO WHERE p.MOVIMENTO = '02' AND p.CODIGO = ''), '|', (SELECT MAX(AVISO_GERAL) FROM @p)); DELETE @p;

-- sem chave PIX e homologação
UPDATE COBR.Convenio SET CHAVE_PIX = '' WHERE ID_CONVENIO = @V;
INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'sem chave PIX: só o boleto sem QR Code entra', N'2|1,3,6,7', CONCAT(MAX(CASE WHEN p.CODIGO = '' AND p.MOVIMENTO = '01' THEN b.SEQ END), '|', STRING_AGG(CASE WHEN p.CODIGO = 'SEM_CHAVE_PIX' THEN b.SEQ END, ',') WITHIN GROUP (ORDER BY b.SEQ)) FROM @p p JOIN @b b ON b.ID_BOLETO = p.ID_BOLETO; DELETE @p;
UPDATE COBR.Convenio SET CHAVE_PIX = '123e4567-e89b-12d3-a456-426614174000', SITUACAO = 'HOMOLOGACAO' WHERE ID_CONVENIO = @V;
INSERT @p EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'homologação: só o boleto de homologação, numeração própria', N'5|1|1', CONCAT(MAX(CASE WHEN p.CODIGO = '' THEN b.SEQ END), '|', SUM(CASE WHEN p.CODIGO = '' THEN 1 ELSE 0 END), '|', MAX(p.PROXIMO_NUMERO)) FROM @p p JOIN @b b ON b.ID_BOLETO = p.ID_BOLETO; DELETE @p;
UPDATE COBR.Convenio SET SITUACAO = 'PRODUCAO' WHERE ID_CONVENIO = @V;

-- com remessa gerada, a numeração só anda para a frente
INSERT @g EXEC COBR.COBR_Remessa_Numero_Ajustar @IdUsuario = @Geral, @IdConvenio = @V, @UltimoNumero = 3;
INSERT @r SELECT N'já há remessa: não volta', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'O SisCMJ já gerou a remessa nº 5:%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;

-- travas da tabela
BEGIN TRY SET @Erro = 0; INSERT INTO COBR.Remessa_Item (ID_REMESSA, ID_BOLETO, MOVIMENTO) SELECT @M2, ID_BOLETO, '01' FROM @b WHERE SEQ = 10; END TRY BEGIN CATCH SET @Erro = ERROR_NUMBER(); END CATCH;
INSERT @r SELECT N'o mesmo boleto não entra duas vezes', N'2601', CAST(@Erro AS NVARCHAR(10));
BEGIN TRY SET @Erro = 0; INSERT INTO COBR.Remessa (ID_CONVENIO, NUMERO, BENEFICIARIO, DT_ARQUIVO, SEQUENCIA_DIA, ARQUIVO, QTD_ENTRADAS) VALUES (@V, 5, '12345', @Hoje, 3, '12345XXX.003', 1); END TRY BEGIN CATCH SET @Erro = ERROR_NUMBER(); END CATCH;
INSERT @r SELECT N'número de remessa não repete', N'2601', CAST(@Erro AS NVARCHAR(10));
INSERT @r SELECT N'auditoria ligada na remessa e na numeração', N'2', CAST(COUNT(DISTINCT t.parent_id) AS NVARCHAR(5)) FROM sys.triggers t WHERE t.parent_id IN (OBJECT_ID('COBR.Remessa'), OBJECT_ID('COBR.Remessa_Numero'));
EXEC COBR.COBR_Convenio_Listar @IdUsuario = @Geral, @IdConvenio = @V;   -- olhar CHAVE_PIX e ULTIMA_REMESSA (5)
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
