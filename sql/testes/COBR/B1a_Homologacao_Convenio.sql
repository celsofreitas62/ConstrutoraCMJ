/*******************************************************************************
  Teste       : B1a - boleto Sicredi: convênio, nosso número e código de barras
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. Não deixa nada gravado (ROLLBACK no fim).
  Exemplos do manual CNAB 240 v2.9: 4.5 (nosso número), 10.4 (campo livre),
  10.7 (fator de vencimento) e 10.9.3 (linha digitável; o exemplo impresso é
  do tipo 3, cobrança antiga: conferido aqui só pelos dígitos).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(120), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(600));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);

INSERT @r SELECT N'nosso número do manual', N'072000031', COBR.fn_COBR_Nosso_Numero('0165', '02', '00623', 2007, 2, 3);
INSERT @r SELECT N'campo livre do manual (tipo 1)', N'8', COBR.fn_COBR_Modulo11('110720000310165020062310', 0);
INSERT @r SELECT N'campo livre do exemplo impresso (tipo 3)', N'1', COBR.fn_COBR_Modulo11('310720000310165020062310', 0);
INSERT @r SELECT N'dígito geral do exemplo impresso (tipo 3)', N'1', COBR.fn_COBR_Modulo11('7489' + '37260000015035' + '3107200003101650200623101', 1);
INSERT @r SELECT N'linha digitável do manual: dígitos 7, 6 e 9', N'769', COBR.fn_COBR_Modulo10('748931072') + COBR.fn_COBR_Modulo10('0000310165') + COBR.fn_COBR_Modulo10('0200623101');
INSERT @r SELECT N'boleto completo (tipo 1)', N'74891372600000150351107200003101650200623108|74891107210000310165602006231084137260000015035',
       CONCAT(CODIGO_BARRAS, '|', LINHA_DIGITAVEL) FROM COBR.fn_COBR_Boleto_Codigo('072000031', '0165', '02', '00623', 150.35, '2007-12-20');
INSERT @r (CASO, ESPERADO, OBTIDO)
SELECT N'fator de vencimento em ' + CONVERT(NVARCHAR(10), v.D, 103), v.F, SUBSTRING(c.CODIGO_BARRAS, 6, 4)
FROM (VALUES (CAST('2000-07-03' AS DATE), N'1000'), ('2007-12-20', N'3726'), ('2010-11-17', N'4789'), ('2025-02-21', N'9999'), ('2025-02-22', N'1000'), ('2025-02-24', N'1002'), ('2030-12-31', N'3138')) v (D, F)
CROSS APPLY COBR.fn_COBR_Boleto_Codigo('262000013', '0217', '55', '73623', 10, v.D) c;
INSERT @r SELECT N'tamanhos 44 e 47; valor alto', N'44|47|9999999999', CONCAT(LEN(CODIGO_BARRAS), '|', LEN(LINHA_DIGITAVEL), '|', SUBSTRING(CODIGO_BARRAS, 10, 10)) FROM COBR.fn_COBR_Boleto_Codigo('262000013', '0217', '55', '73623', 99999999.99, '2027-01-10');
INSERT @r SELECT N'dado inválido: nada', N'0|', CONCAT((SELECT COUNT(*) FROM COBR.fn_COBR_Boleto_Codigo('', '0217', '55', '73623', 10, '2027-01-10')), '|', COBR.fn_COBR_Nosso_Numero('0217', '55', '73623', 2026, 2, 100000));
INSERT @r SELECT N'telas da cobrança com código', N'COB-0001,COB-0002', STRING_AGG(CODIGO_CURTO, ',') WITHIN GROUP (ORDER BY CODIGO_CURTO) FROM SIS.Item WHERE CODIGO IN ('COBR_BOLETO', 'COBR_CONVENIO');

DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @E INT, @K INT, @KC INT, @V INT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748'), @Ano SMALLINT = YEAR(SYSDATETIME());

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa B1a Ltda', '11222333000181'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B1a', 'CORRENTE', @Banco, '0999', '12345', '6'); SET @K = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO) VALUES (@E, N'Caixa B1a', 'CAIXA'); SET @KC = SCOPE_IDENTITY();

INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = -1, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345';
INSERT @r SELECT N'sem permissão: recusa', N'0|Você não tem permissão para gravar convênios de cobrança.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConta = @KC, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345';
INSERT @r SELECT N'conta que não é do Sicredi: recusa', N'0|Escolha uma conta corrente ativa do Sicredi (banco 748).', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConta = @K, @Cooperativa = '0999', @Posto = 'A1', @Beneficiario = '12345';
INSERT @r SELECT N'posto inválido: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Posto:%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345-6';
INSERT @r SELECT N'beneficiário com dígito: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Código do beneficiário:%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @ByteCnab = 3, @ByteApi = 3;
INSERT @r SELECT N'bytes iguais: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Byte do nosso%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConta = @K, @Cooperativa = '999', @Posto = '11', @Beneficiario = '12345';
SELECT @V = ID FROM @g;
INSERT @r SELECT N'inclui desligado, zeros à esquerda', N'1|0999|DESLIGADO|2|3|CNAB240', CONCAT(g.SUCESSO, '|', v.COOPERATIVA, '|', v.SITUACAO, '|', v.BYTE_CNAB, '|', v.BYTE_API, '|', v.CANAL) FROM @g g JOIN COBR.Convenio v ON v.ID_CONVENIO = g.ID; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345';
INSERT @r SELECT N'conta já usada: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Já existe um convênio%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'HOMOLOGACAO';
INSERT @r SELECT N'ligar sem espécie: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%informe a espécie%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'HOMOLOGACAO', @Especie = 'DMI';
INSERT @r SELECT N'ligar sem endereço da empresa: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%endereço, cidade e UF%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
UPDATE CAD.Empresa SET LOGRADOURO = N'Rua Um', NUMERO = N'10', CIDADE = N'Poços de Caldas', UF = 'MG', CEP = '37701000' WHERE ID_EMPRESA = @E;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'PRODUCAO', @Especie = 'DMI';
INSERT @r SELECT N'produção sem homologação: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Só passa para produção%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'HOMOLOGACAO', @Especie = 'DMI';
INSERT @r SELECT N'homologação completa: grava', N'1', CAST(SUCESSO AS NVARCHAR(1)) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Nosso_Numero_Ajustar @IdUsuario = @Geral, @IdConvenio = @V, @Ano = @Ano, @Byte = 2, @UltimoNumero = 150;
INSERT @r SELECT N'último número informado', N'1|150', CONCAT(g.SUCESSO, '|', n.ULTIMO_NUMERO) FROM @g g JOIN COBR.Nosso_Numero n ON n.ID_CONVENIO = g.ID; DELETE @g;
INSERT @g EXEC COBR.COBR_Nosso_Numero_Ajustar @IdUsuario = @Geral, @IdConvenio = @V, @Ano = @Ano, @Byte = 2, @UltimoNumero = 149;
INSERT @r SELECT N'voltar o número: recusa', N'0|150', CONCAT(g.SUCESSO, '|', n.ULTIMO_NUMERO) FROM @g g JOIN COBR.Nosso_Numero n ON n.ID_CONVENIO = g.ID; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '54321', @Situacao = 'HOMOLOGACAO', @Especie = 'DMI';
INSERT @r SELECT N'mudar beneficiário depois de numerar: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Este convênio já numerou%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @r SELECT N'auditoria ligada', N'S', CASE WHEN EXISTS (SELECT 1 FROM SIS.Auditoria WHERE TABELA = N'COBR.Convenio' AND ID_REGISTRO = CONVERT(NVARCHAR(20), @V)) THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
