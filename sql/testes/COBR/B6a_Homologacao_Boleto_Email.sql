/*******************************************************************************
  Teste       : B6a - boleto por e-mail: textos, um e-mail por cliente e empresa,
                quem recebe, conta da segunda via e instrução do parâmetro
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem manda e-mail.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(1500), OBTIDO NVARCHAR(1500));
DECLARE @m TABLE (SEQ INT IDENTITY(1,1), SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400), ID_EMPRESA INT, EMPRESA NVARCHAR(150), ID_PESSOA INT, CLIENTE NVARCHAR(150), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400),
                  QTD INT, QTD_FORA INT, QTD_VENCIDOS INT, TOTAL DECIMAL(18,2), BOLETOS NVARCHAR(MAX), FORA NVARCHAR(MAX), EMAIL_PARA NVARCHAR(2000), EMAIL_ASSUNTO NVARCHAR(400), EMAIL_TEXTO NVARCHAR(MAX));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_SAIDA BIGINT, ID_EMAIL BIGINT);
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD INT);
DECLARE @b TABLE (SEQ INT PRIMARY KEY, CLIENTE INT, SITUACAO VARCHAR(12), HOMOLOGACAO BIT, VENC DATE, VALOR DECIMAL(18,2), PARCELA INT, QTD INT, REFERENTE NVARCHAR(100), PIX NVARCHAR(100), ID_BOLETO BIGINT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @LF NCHAR(1) = NCHAR(10), @E INT, @K1 INT, @V INT, @C1 INT, @C2 INT, @C3 INT, @J NVARCHAR(MAX), @N BIGINT, @L BIGINT, @P BIGINT, @P2 BIGINT, @IdSaida BIGINT, @Grande NVARCHAR(MAX),
        @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
DECLARE @Antigo DATE = DATEADD(DAY, -20, @Hoje), @Futuro DATE = DATEADD(DAY, 10, @Hoje);

INSERT @r SELECT N'parâmetros nº 204 a 208, módulo COBR, os dois administradores alteram, na ajuda da tela Boletos', N'204,205,206,207,208|COBR|1|5',
       CONCAT(STRING_AGG(CONVERT(VARCHAR(5), x.NUMERO), ',') WITHIN GROUP (ORDER BY x.NUMERO), '|', MAX(x.CODIGO), '|', MAX(x.NIVEL_MINIMO), '|', SUM(x.NA_TELA))
FROM (SELECT p.NUMERO, m.CODIGO, p.NIVEL_MINIMO, (SELECT COUNT(*) FROM SIS.Tela_Parametro t WHERE t.ID_PARAMETRO = p.ID_PARAMETRO AND t.CODIGO_CURTO = 'COB-0001') AS NA_TELA
      FROM SIS.Parametro p JOIN SIS.Modulo m ON m.ID_MODULO = p.ID_MODULO WHERE p.CHAVE LIKE 'COBR[_]EMAIL[_]%' OR p.CHAVE = 'COBR_BOLETO_INSTRUCAO') x;

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE LIKE 'COBR[_]EMAIL[_]%' OR CHAVE IN ('COBR_BOLETO_INSTRUCAO', 'COBR_BOLETO_PDF_MAX');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, NOME_FANTASIA, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B6a Ltda', N'Fantasia', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B6a', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, INSTRUCAO) VALUES (@K1, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje, N''); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Ana B6a', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C1 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Bruno B6a', '11144477735', 1, 1); SET @C2 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Carla B6a', '12345678909', 1, 1); SET @C3 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, RECEBE_COBRANCA) VALUES (@C1, 'EMAIL', N'principal@x.com', 1, 0), (@C1, 'EMAIL', N'cob1@x.com', 0, 1), (@C1, 'EMAIL', N'cob2@x.com', 0, 1), (@C2, 'EMAIL', N'bruno@x.com', 1, 0);
-- cliente 1: a vencer com PIX, vencido, a vencer sem referente; cliente 2: dois vencidos; cliente 3: sem e-mail
INSERT @b (SEQ, CLIENTE, SITUACAO, HOMOLOGACAO, VENC, VALOR, PARCELA, QTD, REFERENTE, PIX) VALUES
       (1, 1, 'REGISTRADO', 0, @Futuro, 1234.56, 3, 36, N'Apto 101', N'PIXB6A'), (2, 1, 'REGISTRADO', 0, @Antigo, 100, 1, 1, N'Sinal', N''), (3, 1, 'REGISTRADO', 0, DATEADD(DAY, 40, @Hoje), 50, 2, 9, N'', N''),
       (4, 2, 'REGISTRADO', 0, @Antigo, 10, 1, 2, N'Sala', N''), (5, 2, 'REGISTRADO', 0, DATEADD(DAY, -50, @Hoje), 20, 2, 2, N'Sala', N''),
       (6, 3, 'REGISTRADO', 0, @Futuro, 30, 1, 1, N'Loja', N''), (7, 1, 'LIQUIDADO', 0, @Futuro, 60, 1, 1, N'Pago', N''), (8, 1, 'EMITIDO', 0, @Futuro, 70, 1, 1, N'Novo', N''),
       (9, 1, 'ENVIADO', 1, @Futuro, 80, 1, 1, N'Homologação', N''), (10, 1, 'REGISTRADO', 0, '20261225', 1000, 1, 1, N'Natal', N'');
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, REFERENTE, DT_EMISSAO, DT_VENCIMENTO, VALOR,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF,
       CODIGO_BARRAS, LINHA_DIGITAVEL, PIX_COPIA_COLA)
SELECT @V, -9600 - b.SEQ, -1, @E, CASE b.CLIENTE WHEN 1 THEN @C1 WHEN 2 THEN @C2 ELSE @C3 END, 'CNAB240', b.HOMOLOGACAO, b.SITUACAO, n.NN, b.PARCELA, b.QTD, b.REFERENTE, DATEADD(DAY, -60, @Hoje), b.VENC, b.VALOR,
       2, 1, 'DMI', '0999', '11', '12345', N'Empresa B6a Ltda', '11222333000181', N'Rua Um, 10', N'Cliente', '52998224725', N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL, b.PIX
FROM @b b
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 9, b.SEQ) AS NN) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', b.VALOR, b.VENC) c;
UPDATE b SET b.ID_BOLETO = x.ID_BOLETO FROM @b b JOIN COBR.Boleto x ON x.ID_CONVENIO = @V AND x.ID_PARCELA = -9600 - b.SEQ;

-- recusas
INSERT @m EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = -1, @Boletos = N'[1]';
INSERT @r SELECT N'sem permissão: uma linha só', N'1|0|Você não tem permissão para ver os boletos.', CONCAT(COUNT(*), '|', MAX(CONVERT(INT, SUCESSO_GERAL)), '|', MAX(MENSAGEM_GERAL)) FROM @m; DELETE @m;
INSERT @m EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = @Geral, @Boletos = N'x';
INSERT @r SELECT N'pedido vazio', N'1|0|Escolha pelo menos um boleto.', CONCAT(COUNT(*), '|', MAX(CONVERT(INT, SUCESSO_GERAL)), '|', MAX(MENSAGEM_GERAL)) FROM @m; DELETE @m;
INSERT @m EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = @Geral, @Boletos = N'[-5]';
INSERT @r SELECT N'boleto que não existe', N'0|Boleto não encontrado.|NENHUM', CONCAT(CONVERT(INT, SUCESSO_GERAL), '|', MENSAGEM_GERAL, '|', CODIGO) FROM @m; DELETE @m;

-- um boleto a vencer: o e-mail inteiro
SELECT @J = CONCAT('[', ID_BOLETO, ']') FROM @b WHERE SEQ = 1;
INSERT @m EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = @Geral, @Boletos = @J;
INSERT @r SELECT N'a vencer: quem recebe cobrança e o assunto', N'1|1 e-mail pronto.|cob1@x.com; cob2@x.com|Boleto Empresa B6a Ltda - vencimento ' + CONVERT(NVARCHAR(10), @Futuro, 103), CONCAT(CONVERT(INT, SUCESSO_GERAL), '|', MENSAGEM_GERAL, '|', EMAIL_PARA, '|', EMAIL_ASSUNTO) FROM @m;
INSERT @r SELECT N'a vencer: a mensagem inteira', N'Olá, Ana B6a.' + @LF + @LF + N'Segue o seu boleto, também em PDF no anexo:' + @LF + @LF + N'Referente: Apto 101 - parcela 3/36' + @LF + N'Valor: R$ 1.234,56' + @LF
       + N'Vencimento: ' + CONVERT(NVARCHAR(10), @Futuro, 103) + @LF + N'Linha digitável: ' + (SELECT d.LINHA_DIGITAVEL_TEXTO FROM COBR.vw_COBR_Boleto_Documento d JOIN @b b ON b.ID_BOLETO = d.ID_BOLETO WHERE b.SEQ = 1) + @LF + N'PIX copia e cola: PIXB6A' + @LF + @LF
       + N'Antes de pagar, confira se o beneficiário é Empresa B6a Ltda.' + @LF + N'Se já pagou, desconsidere este e-mail.', EMAIL_TEXTO FROM @m; DELETE @m;

-- vários clientes de uma vez
SELECT @J = N'[' + STRING_AGG(CONVERT(NVARCHAR(20), ID_BOLETO), N',') + N']' FROM @b WHERE SEQ <= 9;
INSERT @m EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = @Geral, @Boletos = @J;
INSERT @r SELECT N'três clientes: um e-mail por cliente; sem e-mail fica de fora e vem primeiro', N'2 e-mails prontos. 1 cliente de fora: veja o motivo.|Carla B6a:SEM_EMAIL,Ana B6a:,Bruno B6a:', CONCAT(MAX(MENSAGEM_GERAL), '|', STRING_AGG(CLIENTE + ':' + CODIGO, ',') WITHIN GROUP (ORDER BY SEQ)) FROM @m;
INSERT @r SELECT N'misturado: 3 vão, 3 ficam (pago, não registrado, homologação), texto normal, soma', N'3|3|1|1384.56|HOMOLOGACAO,LIQUIDADO,NAO_REGISTRADO|S',
       CONCAT(QTD, '|', QTD_FORA, '|', QTD_VENCIDOS, '|', TOTAL, '|', (SELECT STRING_AGG(j.codigo, ',') WITHIN GROUP (ORDER BY j.codigo) FROM OPENJSON(FORA) WITH (codigo VARCHAR(40)) j), '|', CASE WHEN EMAIL_TEXTO LIKE N'%Segue o seu boleto%' THEN 'S' ELSE 'N' END) FROM @m WHERE ID_PESSOA = @C1;
INSERT @r SELECT N'misturado: assunto com três datas (X a Y), boletos na ordem do vencimento', N'Boleto Empresa B6a Ltda - vencimento ' + CONVERT(NVARCHAR(10), @Antigo, 103) + N' a ' + CONVERT(NVARCHAR(10), DATEADD(DAY, 40, @Hoje), 103) + N'|2,1,3',
       CONCAT(EMAIL_ASSUNTO, '|', (SELECT STRING_AGG(CONVERT(VARCHAR(5), b.SEQ), ',') WITHIN GROUP (ORDER BY CONVERT(INT, j.[key])) FROM OPENJSON(BOLETOS) j JOIN @b b ON b.ID_BOLETO = JSON_VALUE(j.[value], '$.id'))) FROM @m WHERE ID_PESSOA = @C1;
INSERT @r SELECT N'misturado: o vencido sai marcado; parcela única sem 1/1; sem referente mostra a parcela', N'S|S|S', CONCAT(CASE WHEN EMAIL_TEXTO LIKE N'%' + CONVERT(NVARCHAR(10), @Antigo, 103) + N' (vencido)%' THEN 'S' ELSE 'N' END, '|',
       CASE WHEN EMAIL_TEXTO LIKE N'%Referente: Sinal' + @LF + N'%' THEN 'S' ELSE 'N' END, '|', CASE WHEN EMAIL_TEXTO LIKE N'%Referente: parcela 2/9' + @LF + N'%' THEN 'S' ELSE 'N' END) FROM @m WHERE ID_PESSOA = @C1;
INSERT @r SELECT N'todos vencidos: texto e assunto do vencido, com as duas datas; vai para o principal', N'bruno@x.com|Boleto vencido em ' + CONVERT(NVARCHAR(10), DATEADD(DAY, -50, @Hoje), 103) + N' e ' + CONVERT(NVARCHAR(10), @Antigo, 103) + N' - Empresa B6a Ltda|S',
       CONCAT(EMAIL_PARA, '|', EMAIL_ASSUNTO, '|', CASE WHEN EMAIL_TEXTO LIKE N'%Ainda não identificamos este pagamento%continua valendo%' THEN 'S' ELSE 'N' END) FROM @m WHERE ID_PESSOA = @C2;
INSERT @r SELECT N'sem e-mail: motivo, e o texto vem pronto', N'Cliente sem e-mail válido no cadastro.||S', CONCAT(MENSAGEM, '|', EMAIL_PARA, '|', CASE WHEN EMAIL_TEXTO LIKE N'Olá, Carla B6a.%' THEN 'S' ELSE 'N' END) FROM @m WHERE ID_PESSOA = @C3;
INSERT @r SELECT N'nenhum texto sobrou sem trocar', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM @m WHERE EMAIL_TEXTO LIKE N'%{%}%' OR EMAIL_ASSUNTO LIKE N'%{%}%'; DELETE @m;
UPDATE SIS.Parametro SET VALOR = N'2' WHERE CHAVE = 'COBR_BOLETO_PDF_MAX';
UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE IN ('COBR_EMAIL_ASSUNTO', 'COBR_EMAIL_VENCIDO_ASSUNTO', 'COBR_EMAIL_VENCIDO_TEXTO');
INSERT @m EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = @Geral, @Boletos = @J;
INSERT @r SELECT N'acima do limite por e-mail', N'ACIMA_DO_LIMITE|No máximo 2 boletos por e-mail (este cliente tem 3).', CONCAT(CODIGO, '|', MENSAGEM) FROM @m WHERE ID_PESSOA = @C1;
INSERT @r SELECT N'parâmetros vazios: assunto padrão e o texto do que vai vencer', N'Boleto - Empresa B6a Ltda|S', CONCAT(EMAIL_ASSUNTO, '|', CASE WHEN EMAIL_TEXTO LIKE N'%Segue o seu boleto%' THEN 'S' ELSE 'N' END) FROM @m WHERE ID_PESSOA = @C2; DELETE @m;
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE LIKE 'COBR[_]EMAIL[_]%' OR CHAVE = 'COBR_BOLETO_PDF_MAX';

-- conta da segunda via (Natal de 2026 é sexta: vale até segunda, 28)
SELECT @N = ID_BOLETO FROM @b WHERE SEQ = 10;
INSERT @r SELECT N'vencimento no feriado, pago no próximo dia útil: sem encargos', N'2026-12-28|0|0|0.00|0.00|1000.00', CONCAT(DT_LIMITE, '|', CONVERT(INT, VENCIDO), '|', DIAS_ATRASO, '|', MULTA, '|', JUROS, '|', TOTAL) FROM COBR.fn_COBR_Boleto_Encargos(@N, '20261228');
INSERT @r SELECT N'um dia depois: multa e juros desde o vencimento', N'1|4|20.00|1.33|1021.33', CONCAT(CONVERT(INT, VENCIDO), '|', DIAS_ATRASO, '|', MULTA, '|', JUROS, '|', TOTAL) FROM COBR.fn_COBR_Boleto_Encargos(@N, '20261229');
INSERT @r SELECT N'60 dias: multa uma vez só', N'60|20.00|20.00|1040.00', CONCAT(DIAS_ATRASO, '|', MULTA, '|', JUROS, '|', TOTAL) FROM COBR.fn_COBR_Boleto_Encargos(@N, DATEADD(DAY, 60, '20261225'));
INSERT @r SELECT N'sem data = hoje', CONVERT(NVARCHAR(10), @Hoje, 23), CONVERT(NVARCHAR(10), DT_PAGAMENTO, 23) FROM COBR.fn_COBR_Boleto_Encargos(@N, NULL);

-- e-mail comprido e mudança de linha
SET @Grande = N'Linha 1' + @LF + N'Linha 2 ' + REPLICATE(CONVERT(NVARCHAR(MAX), N'x'), 9000) + N'FIM';
INSERT @s EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = 'cob/boletos.html', @Acao = 'ENVIAR', @Formato = 'PDF', @Titulo = N'Boleto', @QtdLinhas = 1, @Arquivo = N'Boleto.pdf', @Caminho = N'C:\nao\existe\Boleto.pdf',
     @Para = N'cob1@x.com', @Assunto = N'Boleto', @Mensagem = @Grande, @IdEmpresa = @E, @AoCliente = 1;
INSERT @r SELECT N'mensagem com mais de 4000 letras vai inteira, com <br>', N'1|S|S', CONCAT(s.SUCESSO, '|', CASE WHEN f.CORPO_HTML LIKE N'%xFIM</p>%' THEN 'S' ELSE 'N' END, '|', CASE WHEN f.CORPO_HTML LIKE N'%Linha 1<br>Linha 2%' THEN 'S' ELSE 'N' END)
FROM @s s LEFT JOIN SIS.Email_Fila f ON f.ID_EMAIL = s.ID_EMAIL;
SELECT @IdSaida = ID_SAIDA FROM @s; DELETE @s;
SELECT @J = CONCAT('[', ID_BOLETO, ']') FROM @b WHERE SEQ = 1;
INSERT @g EXEC COBR.COBR_Boleto_Saida_Gravar @IdUsuario = @Geral, @IdSaida = @IdSaida, @Boletos = @J;
INSERT @r SELECT N'registro da saída por e-mail', N'1|1', CONCAT(SUCESSO, '|', QTD) FROM @g; DELETE @g;

-- o banco já informou o pagamento: não vai ao cliente, nem é registrado
INSERT INTO COBR.Retorno (ID_CONVENIO, NUMERO, DT_GERACAO, HASH_SHA256) VALUES (@V, 1, @Hoje, ''); SET @N = SCOPE_IDENTITY();
INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, PIX_URL, PIX_TXID, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, ID_BOLETO, DT_CREDITO, SITUACAO)
SELECT @N, 1, '06', '', '', '', '', 0, '', '', 0, 0, 0, 0, 0, 0, 0, 0, 0, '', '', 'PAGAR', '', N'', N'', 0, 0, ID_BOLETO, @Futuro, 'PENDENTE' FROM @b WHERE SEQ = 1;
INSERT @m EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = @Geral, @Boletos = @J;
INSERT @r SELECT N'pago no banco e ainda não baixado: não vai, com o motivo', N'0|PAGO_NO_BANCO|S', CONCAT(CONVERT(INT, SUCESSO_GERAL), '|', JSON_VALUE(FORA, '$[0].codigo'), '|', CASE WHEN MENSAGEM_GERAL LIKE N'Já foi pago: não vai ao cliente.%' THEN 'S' ELSE MENSAGEM_GERAL END) FROM @m; DELETE @m;
INSERT @g EXEC COBR.COBR_Boleto_Saida_Gravar @IdUsuario = @Geral, @IdSaida = @IdSaida, @Boletos = @J;
INSERT @r SELECT N'pago enquanto o e-mail era montado: recusa', N'0|A situação de um dos boletos mudou agora mesmo: confira de novo antes de enviar.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;

-- instrução: a do convênio vale; sem ela, a do parâmetro
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C1, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1), 200, N'Apto 202'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 2, @Futuro, 100); SET @P = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 2, 2, @Futuro, 100); SET @P2 = SCOPE_IDENTITY();
SET @J = CONCAT('[', @P, ']');
EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0;
UPDATE COBR.Convenio SET INSTRUCAO = N'Só do convênio.' WHERE ID_CONVENIO = @V;
SET @J = CONCAT('[', @P2, ']');
EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0;
INSERT @r SELECT N'convênio sem instrução usa a do parâmetro nº 208', (SELECT CONVERT(NVARCHAR(400), VALOR_PADRAO) FROM SIS.Parametro WHERE CHAVE = 'COBR_BOLETO_INSTRUCAO'), (SELECT INSTRUCAO FROM COBR.Boleto WHERE ID_PARCELA = @P);
INSERT @r SELECT N'convênio com instrução usa a dele', N'Só do convênio.', (SELECT INSTRUCAO FROM COBR.Boleto WHERE ID_PARCELA = @P2);

INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
