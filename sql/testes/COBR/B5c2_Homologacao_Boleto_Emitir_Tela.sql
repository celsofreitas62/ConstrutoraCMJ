/*******************************************************************************
  Teste       : B5c2 - tela Boletos: parcelas a emitir, trava da prévia, cancelar e imprimir
                boleto já pago, e aviso ao cancelar ou excluir lançamento com boleto do site
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(900));
DECLARE @a TABLE (ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, EMPRESA NVARCHAR(200), PRODUCAO BIT, NUMERO SMALLINT, QTD SMALLINT, DT_VENCIMENTO DATE, SALDO DECIMAL(18,2), HISTORICO NVARCHAR(400), DOCUMENTO NVARCHAR(40), CLIENTE NVARCHAR(150), LINHAS INT, EMPRESAS NVARCHAR(MAX));
DECLARE @m TABLE (ID_PARCELA BIGINT, ID_BOLETO BIGINT, SITUACAO VARCHAR(8), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), CLIENTE NVARCHAR(150), PARCELA SMALLINT, QTD_PARCELAS SMALLINT,
                  DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), NOSSO_NUMERO VARCHAR(11), LINHA_DIGITAVEL VARCHAR(47), SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400));
DECLARE @k TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, SITUACAO VARCHAR(12));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);
DECLARE @x TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_LIXEIRA BIGINT, DT_APAGAR DATE);
DECLARE @o TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD_DESFAZER INT, QTD_FICAM INT);
DECLARE @Lote BIGINT, @L5 BIGINT;
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @E INT, @K1 INT, @V INT, @C INT, @L BIGINT, @L2 BIGINT, @L3 BIGINT, @L4 BIGINT, @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @P4 BIGINT, @P5 BIGINT, @B1 BIGINT, @B2 BIGINT, @R1 BIGINT, @J NVARCHAR(MAX), @Ate DATE;

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER', 'FIN_OCORRENCIA');
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'LIXEIRA_ATIVA';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B5c2 Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) SELECT @E, N'Sicredi B5c2', 'CORRENTE', ID_BANCO, '12345', '6' FROM BANCO.Banco WHERE CODIGO = '748'; SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K1, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'João B5c2', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C, 'EMAIL', N'cliente@exemplo.com.br', 1, 1);
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO) VALUES ('R', @E, @C, @Hoje, @Mes, 1500, N'Apto 100% teste', N'CT 9'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 5, @Hoje, 100); SET @P1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 2, 5, DATEADD(DAY, 40, @Hoje), 200); SET @P2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 3, 5, DATEADD(DAY, 70, @Hoje), 300); SET @P3 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 4, 5, DATEADD(DAY, -1, @Hoje), 400); SET @P4 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 5, 5, DATEADD(DAY, 90, @Hoje), 500); SET @P5 = SCOPE_IDENTITY();
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR) VALUES (@P5, @L, @E, 5, DATEADD(DAY, 90, @Hoje), 500);

-- 1) parcelas a emitir
INSERT @a EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = @Geral, @IdEmpresa = @E;
INSERT @r SELECT N'a emitir: sem a vencida e sem a do site; a de hoje entra', N'3|600.00|1|3|' + CONVERT(NVARCHAR(20), @P1), CONCAT(COUNT(*), '|', SUM(SALDO), '|', MAX(CONVERT(INT, PRODUCAO)), '|', MAX(LINHAS), '|', (SELECT TOP 1 ID_PARCELA FROM @a ORDER BY DT_VENCIMENTO)) FROM @a;
INSERT @r SELECT N'a emitir: a empresa ligada vem na lista de empresas', N'1|true', (SELECT CONCAT(COUNT(*), '|', MAX(j.producao)) FROM OPENJSON((SELECT TOP 1 EMPRESAS FROM @a)) WITH (id INT, producao NVARCHAR(5)) j WHERE j.id = @E); DELETE @a;
SET @Ate = DATEADD(DAY, 50, @Hoje);
INSERT @a EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Ate = @Ate;
INSERT @r SELECT N'a emitir: até um dia', N'2', CONCAT(COUNT(*), '') FROM @a; DELETE @a;
INSERT @a EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Busca = N'joao';
INSERT @r SELECT N'a emitir: busca sem acento', N'3', CONCAT(COUNT(*), '') FROM @a; DELETE @a;
INSERT @a EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Busca = N'200,00';
INSERT @r SELECT N'a emitir: busca pelo valor', N'1|' + CONVERT(NVARCHAR(20), @P2), CONCAT(COUNT(*), '|', MAX(ID_PARCELA)) FROM @a; DELETE @a;
INSERT @a EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Busca = N'1_0%';
INSERT @r SELECT N'a emitir: curinga não vale; sem resultado volta uma linha vazia com as empresas', N'1|0|0|S', CONCAT(COUNT(*), '|', COUNT(ID_PARCELA), '|', MAX(LINHAS), '|', CASE WHEN MAX(EMPRESAS) LIKE N'%Empresa B5c2 Ltda%' THEN 'S' ELSE 'N' END) FROM @a; DELETE @a;
UPDATE COBR.Convenio SET SITUACAO = 'DESLIGADO' WHERE ID_CONVENIO = @V;
INSERT @a EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = @Geral, @IdEmpresa = @E;
INSERT @r SELECT N'a emitir: convênio desligado não aparece', N'0|N', CONCAT(COUNT(ID_PARCELA), '|', CASE WHEN MAX(EMPRESAS) LIKE N'%Empresa B5c2 Ltda%' THEN 'S' ELSE 'N' END) FROM @a; DELETE @a;
UPDATE COBR.Convenio SET SITUACAO = 'PRODUCAO' WHERE ID_CONVENIO = @V;

-- 2) trava da prévia
SET @J = CONCAT('[', @P1, ',', @P2, ',', @P4, ']');
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0, @QtdPrevia = 2, @TotalPrevia = 299.99;
INSERT @r SELECT N'total diferente da prévia: recusa tudo', N'0|As parcelas mudaram depois da conferência. Nada foi emitido: confira de novo.|0', CONCAT(MAX(CONVERT(INT, SUCESSO_GERAL)), '|', MAX(MENSAGEM_GERAL), '|', (SELECT COUNT(*) FROM COBR.Boleto WHERE ID_EMPRESA = @E)) FROM @m; DELETE @m;
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0, @QtdPrevia = 3, @TotalPrevia = 300;
INSERT @r SELECT N'quantidade diferente da prévia: recusa tudo', N'0|0|0', CONCAT(MAX(CONVERT(INT, SUCESSO_GERAL)), '|', (SELECT COUNT(*) FROM COBR.Boleto WHERE ID_EMPRESA = @E), '|', (SELECT COUNT(*) FROM COBR.Nosso_Numero WHERE ID_CONVENIO = @V)) FROM @m; DELETE @m;
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0, @QtdPrevia = 2, @TotalPrevia = 300;
SELECT @B1 = MAX(CASE WHEN ID_PARCELA = @P1 THEN ID_BOLETO END), @B2 = MAX(CASE WHEN ID_PARCELA = @P2 THEN ID_BOLETO END) FROM @m;
INSERT @r SELECT N'igual à prévia: emite as 2, a vencida fica de fora', N'1|2|2', CONCAT(MAX(CONVERT(INT, SUCESSO_GERAL)), '|', COUNT(ID_BOLETO), '|', (SELECT COUNT(*) FROM COBR.Boleto WHERE ID_EMPRESA = @E)) FROM @m; DELETE @m;
INSERT @a EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = @Geral, @IdEmpresa = @E;
INSERT @r SELECT N'depois de emitir, saem da lista', N'1|' + CONVERT(NVARCHAR(20), @P3), CONCAT(COUNT(*), '|', MAX(ID_PARCELA)) FROM @a; DELETE @a;

-- 3) boleto pago no banco e ainda não baixado
UPDATE COBR.Boleto SET SITUACAO = 'REGISTRADO' WHERE ID_BOLETO = @B1;
INSERT INTO COBR.Retorno (ID_CONVENIO, NUMERO, DT_GERACAO, HASH_SHA256) VALUES (@V, 1, @Hoje, ''); SET @R1 = SCOPE_IDENTITY();
INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, PIX_URL, PIX_TXID, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, ID_BOLETO, DT_CREDITO, SITUACAO) VALUES (@R1, 1, '06', '', '', '', '', 0, '', '', 0, 0, 0, 0, 0, 0, 0, 0, 0, '', '', 'PAGAR', '', '', '', 0, 0, @B1, DATEADD(DAY, 1, @Hoje), 'PENDENTE');
INSERT @k EXEC COBR.COBR_Boleto_Cancelar @IdUsuario = @Geral, @IdBoleto = @B1, @Motivo = N'Teste B5c2';
INSERT @r SELECT N'cancelar boleto já pago: recusa e diz por quê', N'0|REGISTRADO|S', CONCAT(SUCESSO, '|', SITUACAO, '|', CASE WHEN MENSAGEM LIKE N'Este boleto já foi pago e não pode ser cancelado. O banco já informou%' THEN 'S' ELSE MENSAGEM END) FROM @k; DELETE @k;
INSERT @k EXEC COBR.COBR_Boleto_Cancelar @IdUsuario = @Geral, @IdBoleto = @B2, @Motivo = N'Teste B5c2';
INSERT @r SELECT N'cancelar o que não foi ao banco: continua igual', N'1|CANCELADO', CONCAT(SUCESSO, '|', SITUACAO) FROM @k; DELETE @k;

-- 4) aviso ao cancelar ou excluir o lançamento (regra 7)
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @Hoje, @Mes, 20, N'Cancelar B5c2'); SET @L2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L2, 1, 2, @Hoje, 10), (@L2, 2, 2, @Hoje, 10);
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR) SELECT ID_PARCELA, @L2, @E, NUMERO, DT_VENCIMENTO, VALOR FROM FIN.Parcela WHERE ID_LANCAMENTO = @L2 AND NUMERO = 2;
INSERT @g EXEC FIN.FIN_Lancamento_Cancelar @IdUsuario = @Geral, @IdLancamento = @L2, @Motivo = N'Teste B5c2';
INSERT @r SELECT N'cancelar com boleto do site: cancela, avisa e registra', N'1|Lançamento cancelado. Atenção: A parcela 2 tem boleto feito no site do Sicredi, que continua valendo. Cancele também no site do banco.|1|CANCELADO',
       CONCAT(SUCESSO, '|', MENSAGEM, '|', (SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'FIN.Lancamento' AND ID_REGISTRO = @L2 AND CODIGO_REGRA = 'BOLETO_SITE_CANCELADO' AND MOTIVO = N'Teste B5c2'), '|', (SELECT SITUACAO FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L2)) FROM @g; DELETE @g;
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @Hoje, @Mes, 20, N'Excluir B5c2'); SET @L3 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L3, 1, 2, @Hoje, 10), (@L3, 2, 2, @Hoje, 10);
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR) SELECT ID_PARCELA, @L3, @E, NUMERO, DT_VENCIMENTO, VALOR FROM FIN.Parcela WHERE ID_LANCAMENTO = @L3;
INSERT @x EXEC SIS.SIS_Lixeira_Excluir @IdUsuario = @Geral, @Item = 'FIN_RECEBER', @Tabela = N'FIN.Lancamento', @IdRegistro = @L3, @Motivo = N'Teste B5c2';
INSERT @r SELECT N'excluir com 2 boletos do site: exclui, avisa e registra', N'1|S|1', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%(Sistema › Lixeira). Atenção: 2 parcelas têm boleto feito no site do Sicredi, e eles continuam valendo. Cancele também no site do banco.' THEN 'S' ELSE MENSAGEM END, '|',
       (SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'FIN.Lancamento' AND ID_REGISTRO = @L3 AND CODIGO_REGRA = 'BOLETO_SITE_EXCLUIDO')) FROM @x; DELETE @x;
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @Hoje, @Mes, 10, N'Sem marca B5c2'); SET @L4 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L4, 1, 1, @Hoje, 10);
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR, ATIVO, DT_RETIRADA) SELECT ID_PARCELA, @L4, @E, 1, DT_VENCIMENTO, VALOR, 0, SYSDATETIME() FROM FIN.Parcela WHERE ID_LANCAMENTO = @L4;
INSERT @g EXEC FIN.FIN_Lancamento_Cancelar @IdUsuario = @Geral, @IdLancamento = @L4, @Motivo = N'Teste B5c2';
INSERT @r SELECT N'marca já retirada: mensagem de sempre, nada registrado', N'1|Lançamento cancelado.|0', CONCAT(SUCESSO, '|', MENSAGEM, '|', (SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'FIN.Lancamento' AND ID_REGISTRO = @L4)) FROM @g; DELETE @g;
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, ORIGEM) VALUES ('R', @E, @C, @Hoje, @Mes, 10, N'Ocorrência B5c2', 'RECORRENTE'); SET @L5 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L5, 1, 1, @Hoje, 10);
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR) SELECT ID_PARCELA, @L5, @E, 1, DT_VENCIMENTO, VALOR FROM FIN.Parcela WHERE ID_LANCAMENTO = @L5;
INSERT INTO SIS.Lote (ORIGEM) VALUES ('RECORRENTE'); SET @Lote = SCOPE_IDENTITY();
INSERT INTO FIN.Ocorrencia_Geracao (ID_OCORRENCIA, COMPETENCIA, NUMERO, ID_LANCAMENTO, ID_LOTE, VALOR_GERADO, DT_VENCIMENTO_GERADO) SELECT MIN(ID_OCORRENCIA), '20990101', 999, @L5, @Lote, 10, @Hoje FROM FIN.Ocorrencia;
INSERT @o EXEC FIN.FIN_Ocorrencia_Lote_Desfazer @IdUsuario = @Geral, @IdLote = @Lote, @SomenteConferir = 1;
INSERT @r SELECT N'desfazer lote das ocorrências: a prévia avisa', N'1|1 lançamento(s) serão cancelados. Atenção: 1 com boleto feito no site do Sicredi, que continua valendo. Cancele também no site do banco.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @o; DELETE @o;
INSERT @r SELECT N'transação do teste aberta e nenhum erro técnico', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));

-- 5) impressão do boleto já pago (conferir na saída: AVISO começa com "Já foi pago")
SET @J = CONCAT('[', @B1, ']');
EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = @Geral, @Boletos = @J;
IF @@TRANCOUNT > 0 ROLLBACK;

-- 6) recusa (a procedure com erro derruba a transação: fora dela)
BEGIN TRY EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = -1; INSERT @r VALUES (N'a emitir sem permissão: recusa', N'S', N'listou'); END TRY
BEGIN CATCH INSERT @r VALUES (N'a emitir sem permissão: recusa', N'S', CASE WHEN ERROR_MESSAGE() LIKE N'Você não tem permissão%' THEN N'S' ELSE ERROR_MESSAGE() END); END CATCH;

SELECT N, CASO, ESPERADO, OBTIDO, 'FALHOU' AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
SELECT TOP 5 ROTINA, ETAPA, NUMERO_ERRO, LINHA, MENSAGEM FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro ORDER BY ID_LOG_ERRO DESC;
