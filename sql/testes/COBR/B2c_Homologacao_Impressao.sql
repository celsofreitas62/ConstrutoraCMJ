/*******************************************************************************
  Teste       : B2c - boleto Sicredi: o que pode imprimir, vários num PDF e
                registro de cada saída
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(600));
DECLARE @i TABLE (SEQ INT IDENTITY(1,1), SUCESSO_GERAL NVARCHAR(MAX), MENSAGEM_GERAL NVARCHAR(MAX), ID_BOLETO NVARCHAR(MAX), CODIGO NVARCHAR(MAX), MENSAGEM NVARCHAR(MAX), AVISO NVARCHAR(MAX), VIA_CONFERENCIA NVARCHAR(MAX), ID_EMPRESA NVARCHAR(MAX), ID_PESSOA NVARCHAR(MAX), HOMOLOGACAO NVARCHAR(MAX), SITUACAO NVARCHAR(MAX), NOSSO_NUMERO_TEXTO NVARCHAR(MAX), SEU_NUMERO NVARCHAR(MAX), DOCUMENTO NVARCHAR(MAX), PARCELA NVARCHAR(MAX), QTD_PARCELAS NVARCHAR(MAX), REFERENTE NVARCHAR(MAX), DT_EMISSAO NVARCHAR(MAX), DT_VENCIMENTO NVARCHAR(MAX), VALOR NVARCHAR(MAX), MULTA_PERC NVARCHAR(MAX), JUROS_MES_PERC NVARCHAR(MAX), MULTA_VALOR NVARCHAR(MAX), JUROS_DIA_VALOR NVARCHAR(MAX), ESPECIE NVARCHAR(MAX), ACEITE NVARCHAR(MAX), HIBRIDO NVARCHAR(MAX), INSTRUCAO NVARCHAR(MAX), COOPERATIVA NVARCHAR(MAX), POSTO NVARCHAR(MAX), BENEFICIARIO NVARCHAR(MAX), BENEFICIARIO_NOME NVARCHAR(MAX), BENEFICIARIO_CNPJ NVARCHAR(MAX), BENEFICIARIO_ENDERECO NVARCHAR(MAX), PAGADOR_NOME NVARCHAR(MAX), PAGADOR_CPF_CNPJ NVARCHAR(MAX), PAGADOR_ENDERECO NVARCHAR(MAX), PAGADOR_BAIRRO NVARCHAR(MAX), PAGADOR_CEP NVARCHAR(MAX), PAGADOR_CIDADE NVARCHAR(MAX), PAGADOR_UF NVARCHAR(MAX), CODIGO_BARRAS NVARCHAR(MAX), LINHA_DIGITAVEL NVARCHAR(MAX), PIX_COPIA_COLA NVARCHAR(MAX), REGISTRADO NVARCHAR(MAX), AVISO_GOLPE NVARCHAR(MAX), SEGUNDA_VIA_DATA NVARCHAR(MAX), SEGUNDA_VIA_MULTA NVARCHAR(MAX), SEGUNDA_VIA_JUROS NVARCHAR(MAX), SEGUNDA_VIA_TOTAL NVARCHAR(MAX));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD INT);
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_SAIDA BIGINT, ID_EMAIL BIGINT);
DECLARE @b TABLE (SEQ INT PRIMARY KEY, SITUACAO VARCHAR(12), HOMOLOGACAO BIT, VENC INT, ID_BOLETO BIGINT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @E INT, @K1 INT, @V INT, @C INT, @J NVARCHAR(MAX), @J2 NVARCHAR(MAX), @IdSaida BIGINT, @N BIGINT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');

INSERT @r SELECT N'parâmetro nº 200, módulo COBR, os dois administradores alteram, na ajuda da tela Boletos', N'200|COBR|1|INTEIRO|100|1',
       (SELECT CONCAT(p.NUMERO, '|', m.CODIGO, '|', p.NIVEL_MINIMO, '|', p.TIPO, '|', p.VALOR_PADRAO, '|', (SELECT COUNT(*) FROM SIS.Tela_Parametro t WHERE t.ID_PARAMETRO = p.ID_PARAMETRO AND t.CODIGO_CURTO = 'COB-0001'))
        FROM SIS.Parametro p JOIN SIS.Modulo m ON m.ID_MODULO = p.ID_MODULO WHERE p.CHAVE = 'COBR_BOLETO_PDF_MAX');

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE IN ('COBR_BOLETO_AVISO_GOLPE', 'COBR_BOLETO_PDF_MAX');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B2c Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B2c', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, INSTRUCAO) VALUES (@K1, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje, N'Não receber após 60 dias.'); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente B2c', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C, 'EMAIL', N'cliente@exemplo.com.br', 1, 1);
-- um boleto em cada situação, direto na tabela (a emissão é do B1b)
INSERT @b (SEQ, SITUACAO, HOMOLOGACAO, VENC) VALUES (1, 'REGISTRADO', 0, 10), (2, 'REGISTRADO', 0, -5), (3, 'EMITIDO', 0, 10), (4, 'ENVIADO', 0, 10), (5, 'ENVIADO', 1, 10),
       (6, 'LIQUIDADO', 0, 10), (7, 'BAIXA_PEDIDA', 0, 10), (8, 'BAIXADO', 0, 10), (9, 'CANCELADO', 0, 10), (10, 'RECUSADO', 0, 10);
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, REFERENTE, DT_EMISSAO, DT_VENCIMENTO, VALOR,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF,
       CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -9000 - b.SEQ, -1, @E, @C, 'CNAB240', b.HOMOLOGACAO, b.SITUACAO, n.NN, b.SEQ, 10, N'Apto 101', DATEADD(DAY, -20, @Hoje), v.D, 100 + b.SEQ,
       2, 1, 'DMI', '0999', '11', '12345', N'Empresa B2c Ltda', '11222333000181', N'Rua Um, 10', N'Cliente B2c', '52998224725', N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM @b b
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 2, b.SEQ) AS NN, DATEADD(DAY, b.VENC, @Hoje) AS D) n0
CROSS APPLY (SELECT n0.NN) n CROSS APPLY (SELECT n0.D) v
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', 100 + b.SEQ, v.D) c;
UPDATE b SET b.ID_BOLETO = x.ID_BOLETO FROM @b b JOIN COBR.Boleto x ON x.ID_CONVENIO = @V AND x.ID_PARCELA = -9000 - b.SEQ;
SELECT @J = N'[' + STRING_AGG(CONVERT(NVARCHAR(20), ID_BOLETO), N',') WITHIN GROUP (ORDER BY SEQ) + N',-9]' FROM @b;

-- pedido recusado: uma linha só
INSERT @i EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = -1, @Boletos = @J;
INSERT @r SELECT N'sem permissão', N'1|0|Você não tem permissão para ver os boletos.', CONCAT(COUNT(*), '|', MAX(SUCESSO_GERAL), '|', MAX(MENSAGEM_GERAL)) FROM @i; DELETE @i;
INSERT @i EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = @Geral, @Boletos = N'[]';
INSERT @r SELECT N'lista vazia', N'1|0|Escolha pelo menos um boleto.', CONCAT(COUNT(*), '|', MAX(SUCESSO_GERAL), '|', MAX(MENSAGEM_GERAL)) FROM @i; DELETE @i;
INSERT @i EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = @Geral, @Boletos = @J, @Acao = 'OUTRA';
INSERT @r SELECT N'ação que não existe', N'1|0|Saída inválida.', CONCAT(COUNT(*), '|', MAX(SUCESSO_GERAL), '|', MAX(MENSAGEM_GERAL)) FROM @i; DELETE @i;
UPDATE SIS.Parametro SET VALOR = N'3' WHERE CHAVE = 'COBR_BOLETO_PDF_MAX';
INSERT @i EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = @Geral, @Boletos = @J;
INSERT @r SELECT N'acima do limite do parâmetro', N'0|No máximo 3 boletos por PDF (você escolheu 11).', CONCAT(MAX(SUCESSO_GERAL), '|', MAX(MENSAGEM_GERAL)) FROM @i; DELETE @i;
UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'COBR_BOLETO_PDF_MAX';

-- via do cliente
INSERT @i EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = @Geral, @Boletos = @J;
INSERT @r SELECT N'limite 0 = sem limite; cliente: 2 saem', N'1|2 boletos prontos. 9 de fora: veja o motivo.|11', CONCAT(MAX(SUCESSO_GERAL), '|', MAX(MENSAGEM_GERAL), '|', COUNT(*)) FROM @i;
INSERT @r SELECT N'cliente: motivo de cada um, na ordem', N',,NAO_REGISTRADO,NAO_REGISTRADO,HOMOLOGACAO,LIQUIDADO,BAIXA_PEDIDA,BAIXADO,CANCELADO,RECUSADO,NAO_ENCONTRADO', STRING_AGG(CODIGO, ',') WITHIN GROUP (ORDER BY SEQ) FROM @i;
INSERT @r SELECT N'todo motivo tem a frase', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM @i WHERE (CODIGO <> '' AND MENSAGEM = N'') OR (CODIGO = '' AND MENSAGEM <> N'');
INSERT @r SELECT N'vencido sai, com aviso; sem o PIX também avisa', N'S|S', CONCAT(MAX(CASE WHEN SEQ = m.S AND AVISO LIKE N'Sai sem o QR Code PIX%' THEN 'S' END), '|', MAX(CASE WHEN SEQ = m.S + 1 AND AVISO LIKE N'Vencido em __/__/____. Sai sem o QR Code PIX, que só vale até o vencimento%' THEN 'S' END))
FROM @i CROSS JOIN (SELECT MIN(SEQ) AS S FROM @i) m; DELETE @i;
-- e-mail ao cliente: conferência não vai
INSERT @i EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = @Geral, @Boletos = @J, @Acao = 'ENVIAR', @Conferencia = 1;
INSERT @r SELECT N'e-mail: só o registrado, mesmo pedindo conferência', N'2|0', CONCAT(SUM(CASE WHEN CODIGO = '' THEN 1 ELSE 0 END), '|', SUM(CASE WHEN CODIGO = '' AND VIA_CONFERENCIA = '1' THEN 1 ELSE 0 END)) FROM @i; DELETE @i;
-- via de conferência
INSERT @i EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = @Geral, @Boletos = @J, @Conferencia = 1;
INSERT @r SELECT N'conferência: 5 saem, 3 com tarja', N'5|3', CONCAT(SUM(CASE WHEN CODIGO = '' THEN 1 ELSE 0 END), '|', SUM(CASE WHEN CODIGO = '' AND VIA_CONFERENCIA = '1' THEN 1 ELSE 0 END)) FROM @i; DELETE @i;
-- um só, encerrado; ordem e repetido
SELECT @N = ID_BOLETO FROM @b WHERE SEQ = 6; SET @J2 = CONCAT('[', @N, ']');
INSERT @i EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = @Geral, @Boletos = @J2, @Conferencia = 1;
INSERT @r SELECT N'pago: a frase vai na mensagem geral', N'0|Boleto já pago: não sai mais. Para o cliente, use o recibo.', CONCAT(MAX(SUCESSO_GERAL), '|', MAX(MENSAGEM_GERAL)) FROM @i; DELETE @i;
SELECT @J2 = CONCAT('[', MAX(CASE WHEN SEQ = 2 THEN ID_BOLETO END), ',', MAX(CASE WHEN SEQ = 1 THEN ID_BOLETO END), ',', MAX(CASE WHEN SEQ = 2 THEN ID_BOLETO END), ']') FROM @b;
INSERT @i EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = @Geral, @Boletos = @J2;
INSERT @r SELECT N'ordem do pedido, repetido uma vez só', N'2,1', STRING_AGG(CONVERT(VARCHAR(5), b.SEQ), ',') WITHIN GROUP (ORDER BY i.SEQ) FROM @i i JOIN @b b ON b.ID_BOLETO = i.ID_BOLETO;
INSERT @r SELECT N'dados do desenho: valor, multa, juros por dia, CNPJ, aviso', N'102.00|2.04|0.03|11.222.333/0001-81|S', CONCAT(VALOR, '|', MULTA_VALOR, '|', JUROS_DIA_VALOR, '|', BENEFICIARIO_CNPJ, '|', CASE WHEN AVISO_GOLPE LIKE N'%Empresa B2c Ltda%' THEN 'S' ELSE 'N' END)
FROM @i WHERE SEQ = (SELECT MIN(SEQ) FROM @i); DELETE @i;

-- registro
INSERT @s EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = 'cob/boletos.html', @Acao = 'IMPRIMIR', @Formato = 'PDF', @Titulo = N'Boletos (2)', @QtdLinhas = 2, @Arquivo = N'Boletos.pdf', @Tamanho = 1;
SELECT @IdSaida = ID_SAIDA FROM @s; DELETE @s;
INSERT @g EXEC COBR.COBR_Boleto_Saida_Gravar @IdUsuario = @Geral, @IdSaida = @IdSaida, @Boletos = @J2;
INSERT @r SELECT N'registra os 2 boletos da saída, sem conferência', N'1|2|2|0', CONCAT(g.SUCESSO, '|', g.QTD, '|', (SELECT COUNT(*) FROM COBR.Boleto_Saida x WHERE x.ID_SAIDA = @IdSaida), '|', (SELECT SUM(CONVERT(INT, x.CONFERENCIA)) FROM COBR.Boleto_Saida x WHERE x.ID_SAIDA = @IdSaida)) FROM @g g; DELETE @g;
INSERT @g EXEC COBR.COBR_Boleto_Saida_Gravar @IdUsuario = 0, @IdSaida = @IdSaida, @Boletos = @J2;
INSERT @r SELECT N'saída de outro usuário: recusa', N'0|Saída não encontrada.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
INSERT @s EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = 'cob/boletos.html', @Acao = 'EXPORTAR', @Formato = 'PDF', @Titulo = N'Boletos (2)', @QtdLinhas = 2, @Arquivo = N'Boletos.pdf', @Tamanho = 1;
SELECT @IdSaida = ID_SAIDA FROM @s; DELETE @s;
UPDATE x SET x.SITUACAO = 'LIQUIDADO' FROM COBR.Boleto x JOIN @b b ON b.ID_BOLETO = x.ID_BOLETO WHERE b.SEQ = 1;
INSERT @g EXEC COBR.COBR_Boleto_Saida_Gravar @IdUsuario = @Geral, @IdSaida = @IdSaida, @Boletos = @J2;
INSERT @r SELECT N'um deles foi pago enquanto o PDF era montado: recusa e não liga nenhum', N'0|0', CONCAT(SUCESSO, '|', (SELECT COUNT(*) FROM COBR.Boleto_Saida x WHERE x.ID_SAIDA = @IdSaida)) FROM @g; DELETE @g;
SELECT @J2 = CONCAT('[', ID_BOLETO, ']') FROM @b WHERE SEQ = 3;
INSERT @g EXEC COBR.COBR_Boleto_Saida_Gravar @IdUsuario = @Geral, @IdSaida = @IdSaida, @Boletos = @J2, @Conferencia = 1;
INSERT @r SELECT N'conferência fica marcada', N'1|1|EMITIDO', CONCAT(g.SUCESSO, '|', x.CONFERENCIA, '|', x.SITUACAO) FROM @g g CROSS JOIN COBR.Boleto_Saida x WHERE x.ID_SAIDA = @IdSaida; DELETE @g;
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
SELECT @N = ID_BOLETO FROM @b WHERE SEQ = 2;
EXEC COBR.COBR_Boleto_Obter @IdUsuario = @Geral, @IdBoleto = @N;   -- olhar a coluna SAIDAS (1 saída IMPRIMIR)
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
