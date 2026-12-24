/*******************************************************************************
  Teste       : B7d - convênio que passou do CNAB 240 para a API do Sicredi: a baixa do boleto antigo,
                registrado por arquivo, ainda vai por remessa, só com baixas
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem fala com o banco.
                A baixa pela API, com o simulador: sql/local/B7c2_Fila_Do_Comeco_Ao_Fim_LOCAL.sql.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(900));
DECLARE @cv TABLE (ID_CONVENIO INT, EMPRESA NVARCHAR(200), CONTA NVARCHAR(200), HOMOLOGACAO BIT, QTD_ENTRADAS INT, QTD_BAIXAS INT, QTD_FORA INT, VALOR_ENTRADAS DECIMAL(18,2), RECUSA NVARCHAR(400));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, NUMERO INT, ARQUIVO VARCHAR(12), QTD_ENTRADAS INT, QTD_BAIXAS INT, VALOR_ENTRADAS DECIMAL(18,2), HOMOLOGACAO BIT);
DECLARE @k TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @x TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, SITUACAO VARCHAR(12));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @E INT, @K1 INT, @V INT, @C INT, @B1 BIGINT, @B2 BIGINT, @B3 BIGINT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'COBR_API_LIGADA';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, NOME_FANTASIA, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B7d Construções Ltda', N'B7d', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B7d', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente B7d', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, CHAVE_PIX) VALUES (@K1, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje, '123e4567-e89b-12d3-a456-426614174000'); SET @V = SCOPE_IDENTITY();
-- 1 e 2 (vencido): registrados por arquivo; 3: novo, ainda não enviado
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -9500 - s.SEQ, -1, @E, @C, 'CNAB240', s.H, s.SITUACAO, n.NN, s.SEQ, 5, @Hoje, n.D, 100 + s.SEQ, 2, 1, 'DMI', '0999', '11', '12345', N'Empresa B7d', '11222333000181', N'Rua Um, 10', N'Cliente B7d', '52998224725', N'Rua Dois, 20',
       '37701004', N'Andradas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM (VALUES (1, 'REGISTRADO', 0, 30), (2, 'REGISTRADO', 0, -5), (3, 'EMITIDO', 0, 30)) s (SEQ, SITUACAO, H, DIAS)
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 2, s.SEQ) AS NN, DATEADD(DAY, s.DIAS, @Hoje) AS D) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', 100 + s.SEQ, n.D) c;

SELECT @B1 = MAX(CASE PARCELA WHEN 1 THEN ID_BOLETO END), @B2 = MAX(CASE PARCELA WHEN 2 THEN ID_BOLETO END), @B3 = MAX(CASE PARCELA WHEN 3 THEN ID_BOLETO END) FROM COBR.Boleto WHERE ID_CONVENIO = @V;

-- troca de canal
INSERT @k EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K1, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Canal = 'API', @Situacao = 'PRODUCAO', @Especie = 'DMI', @DtHomologacao = @Hoje;
INSERT @r SELECT N'com boleto novo por arquivo, o canal não muda', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'O canal não pode mudar agora%' THEN 'S' ELSE MENSAGEM END) FROM @k; DELETE @k;
UPDATE COBR.Boleto SET SITUACAO = 'CANCELADO' WHERE ID_BOLETO = @B3;
INSERT @k EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K1, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Canal = 'API', @Situacao = 'PRODUCAO', @Especie = 'DMI', @DtHomologacao = @Hoje;
INSERT @r SELECT N'só com registrados: passa para a API', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM END) FROM @k; DELETE @k;
INSERT @cv EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'sem baixa a pedir, o convênio da API não aparece na remessa', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM @cv WHERE ID_CONVENIO = @V; DELETE @cv;
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'e não gera arquivo', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Este convênio usa a API%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;

-- baixa dos dois boletos antigos
INSERT @x EXEC COBR.COBR_Boleto_Cancelar @IdUsuario = @Geral, @IdBoleto = @B1, @Motivo = N'Cliente desistiu';
INSERT @x EXEC COBR.COBR_Boleto_Cancelar @IdUsuario = @Geral, @IdBoleto = @B2, @Motivo = N'Cliente desistiu';
INSERT @r SELECT N'baixa pedida: vai na próxima remessa, e nada entra na fila da API', N'2|2|0', CONCAT(SUM(CASE WHEN SITUACAO = 'BAIXA_PEDIDA' THEN 1 ELSE 0 END), '|', SUM(CASE WHEN MENSAGEM LIKE N'%próxima remessa%' THEN 1 ELSE 0 END), '|',
       (SELECT COUNT(*) FROM COBR.Api_Pedido WHERE ID_BOLETO IN (@B1, @B2))) FROM @x;
UPDATE COBR.Boleto SET SITUACAO = 'EMITIDO' WHERE ID_BOLETO = @B3;   -- não deveria existir: se existir, não vai
INSERT @cv EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'o convênio aparece, só com as baixas', N'0|2|1|0.00|', CONCAT(QTD_ENTRADAS, '|', QTD_BAIXAS, '|', QTD_FORA, '|', VALOR_ENTRADAS, '|', RECUSA) FROM @cv WHERE ID_CONVENIO = @V; DELETE @cv;
INSERT @r SELECT N'boleto novo por arquivo fica de fora, com o motivo', N'OUTRO_CANAL|S', CONCAT(CODIGO, '|', CASE WHEN MENSAGEM LIKE N'Este convênio agora usa a API%' THEN 'S' ELSE MENSAGEM END) FROM COBR.fn_COBR_Remessa_Boletos(@V, 0, @Hoje) WHERE ID_BOLETO = @B3;
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V, @QtdEntradas = 0, @QtdBaixas = 2, @ValorEntradas = 0;
INSERT @r SELECT N'remessa só de baixas gerada e conferida', N'1|0|2', CONCAT(SUCESSO, '|', QTD_ENTRADAS, '|', QTD_BAIXAS, CASE WHEN SUCESSO = 0 THEN MENSAGEM END) FROM @g;
INSERT @r SELECT N'os três boletos ficam como estavam', N'BAIXA_PEDIDA,BAIXA_PEDIDA,EMITIDO', STRING_AGG(SITUACAO, ',') WITHIN GROUP (ORDER BY PARCELA) FROM COBR.Boleto WHERE ID_CONVENIO = @V; DELETE @g;
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'baixas já no arquivo: não gera outra', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Este convênio usa a API%' THEN 'S' ELSE MENSAGEM END) FROM @g;

INSERT @r SELECT N'nenhum erro técnico registrado', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND ROTINA LIKE N'%COBR%';
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
