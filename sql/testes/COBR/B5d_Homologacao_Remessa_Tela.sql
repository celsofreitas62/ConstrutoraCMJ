/*******************************************************************************
  Teste       : B5d - janela Remessa da tela Boletos: convênios e o que há para enviar; e a trava
                que impede desfazer a inclusão de um lançamento (não existe caminho sem lembrete)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(900));
DECLARE @cv TABLE (ORDEM INT IDENTITY(1,1), ID_CONVENIO INT, EMPRESA NVARCHAR(200), CONTA NVARCHAR(200), HOMOLOGACAO BIT, QTD_ENTRADAS INT, QTD_BAIXAS INT, QTD_FORA INT, VALOR_ENTRADAS DECIMAL(18,2), RECUSA NVARCHAR(400));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, NUMERO INT, ARQUIVO VARCHAR(12), QTD_ENTRADAS INT, QTD_BAIXAS INT, VALOR_ENTRADAS DECIMAL(18,2), HOMOLOGACAO BIT);
DECLARE @lm TABLE (ORDEM INT IDENTITY(1,1), ID_REMESSA BIGINT, ID_CONVENIO INT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), HOMOLOGACAO BIT, NUMERO INT, ARQUIVO VARCHAR(12), SITUACAO VARCHAR(12), MOTIVO_SITUACAO NVARCHAR(400),
       QTD_ENTRADAS INT, QTD_BAIXAS INT, VALOR_ENTRADAS DECIMAL(18,2), DT_CRIACAO DATETIME2(0), USUARIO_CRIACAO NVARCHAR(100), DT_ENVIO DATETIME2(0), USUARIO_ENVIO NVARCHAR(100), QTD_DOWNLOADS INT, DT_ULTIMO_DOWNLOAD DATETIME2(0),
       LEMBRETE NVARCHAR(400), ATRASADA BIT, PODE_BAIXAR_ARQUIVO BIT, PODE_MARCAR BIT, MOTIVO_MARCAR NVARCHAR(400), PODE_DESFAZER BIT, MOTIVO_DESFAZER NVARCHAR(400), QTD_TOTAL INT);
DECLARE @d TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_DESFAZER BIGINT, QTD_REGISTROS INT, QTD_CAMPOS INT, QTD_LIXEIRA INT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @E INT, @K INT, @K2 INT, @V INT, @V2 INT, @C INT, @L BIGINT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'LIXEIRA_ATIVA';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, NOME_FANTASIA, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B5d Construções Ltda', N'B5d', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B5d', 'CORRENTE', @Banco, '12345', '6'); SET @K = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B5d dois', 'CORRENTE', @Banco, '12346', '7'); SET @K2 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente B5d', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, CHAVE_PIX) VALUES (@K, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje, '123e4567-e89b-12d3-a456-426614174000'); SET @V = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K2, '0999', '11', '12346', 'PRODUCAO', 'DMI', @Hoje); SET @V2 = SCOPE_IDENTITY();
-- 1 e 2: novos; 3: baixa pedida; 4: novo já vencido (fica de fora); 5: homologação no convênio de produção (fica de fora)
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -9500 - s.SEQ, -1, @E, @C, 'CNAB240', s.H, s.SITUACAO, n.NN, s.SEQ, 5, @Hoje, n.D, 100 + s.SEQ, 2, 1, 'DMI', '0999', '11', '12345', N'Empresa B5d', '11222333000181', N'Rua Um, 10', N'Cliente B5d', '52998224725', N'Rua Dois, 20',
       '37701004', N'Andradas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM (VALUES (1, 'EMITIDO', 0, 30), (2, 'EMITIDO', 0, 30), (3, 'BAIXA_PEDIDA', 0, 30), (4, 'EMITIDO', 0, -1), (5, 'EMITIDO', 1, 30)) s (SEQ, SITUACAO, H, DIAS)
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 2, s.SEQ) AS NN, DATEADD(DAY, s.DIAS, @Hoje) AS D) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', 100 + s.SEQ, n.D) c;

-- 1) convênios
INSERT @cv EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'2 novos, 1 baixa, 2 de fora, só o valor dos novos, nome fantasia', N'B5d|0|2|1|2|203.00|', CONCAT(EMPRESA, '|', HOMOLOGACAO, '|', QTD_ENTRADAS, '|', QTD_BAIXAS, '|', QTD_FORA, '|', VALOR_ENTRADAS, '|', RECUSA) FROM @cv WHERE ID_CONVENIO = @V;
INSERT @r SELECT N'convênio ligado e vazio aparece, depois do que tem o que enviar', N'0|0|0|S', CONCAT(b.QTD_ENTRADAS, '|', b.QTD_BAIXAS, '|', b.QTD_FORA, '|', CASE WHEN a.ORDEM < b.ORDEM THEN 'S' ELSE 'N' END) FROM @cv a CROSS JOIN @cv b WHERE a.ID_CONVENIO = @V AND b.ID_CONVENIO = @V2; DELETE @cv;
UPDATE COBR.Convenio SET SITUACAO = 'DESLIGADO' WHERE ID_CONVENIO IN (@V, @V2);
INSERT @cv EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'desligado: só aparece com boleto esperando, e diz por quê', N'1|S', CONCAT(COUNT(*), '|', MAX(CASE WHEN RECUSA LIKE N'O convênio está desligado%' THEN 'S' ELSE RECUSA END)) FROM @cv WHERE ID_CONVENIO IN (@V, @V2); DELETE @cv;
UPDATE COBR.Convenio SET SITUACAO = 'HOMOLOGACAO' WHERE ID_CONVENIO = @V;
INSERT @cv EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'em homologação: só o boleto de homologação vai', N'1|1|0|4', CONCAT(HOMOLOGACAO, '|', QTD_ENTRADAS, '|', QTD_BAIXAS, '|', QTD_FORA) FROM @cv WHERE ID_CONVENIO = @V; DELETE @cv;
UPDATE COBR.Convenio SET SITUACAO = 'PRODUCAO', CANAL = 'API' WHERE ID_CONVENIO = @V;
INSERT @cv EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'canal API com boleto de arquivo esperando: aparece com o motivo', N'S', CASE WHEN MAX(RECUSA) LIKE N'Este convênio usa a API%' THEN 'S' ELSE MAX(RECUSA) END FROM @cv WHERE ID_CONVENIO = @V; DELETE @cv;
UPDATE COBR.Convenio SET CANAL = 'CNAB240' WHERE ID_CONVENIO = @V;

-- 2) os totais da lista são os que a geração aceita; depois, a lista esvazia e a remessa traz o nome fantasia
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V, @QtdEntradas = 2, @QtdBaixas = 1, @ValorEntradas = 203;
INSERT @r SELECT N'gerar com os totais da lista', N'1|2|1|203.00', CONCAT(SUCESSO, '|', QTD_ENTRADAS, '|', QTD_BAIXAS, '|', VALOR_ENTRADAS) FROM @g;
INSERT @cv EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'depois de gerar: nada mais para enviar, os de fora continuam', N'0|0|2', CONCAT(QTD_ENTRADAS, '|', QTD_BAIXAS, '|', QTD_FORA) FROM @cv WHERE ID_CONVENIO = @V; DELETE @cv;
INSERT @lm EXEC COBR.COBR_Remessa_Listar @IdUsuario = @Geral, @IdConvenio = @V, @SoPendentes = 1;
INSERT @r SELECT N'lembrete: uma remessa, com o nome fantasia', N'1|B5d|S', CONCAT(COUNT(*), '|', MAX(EMPRESA), '|', CASE WHEN MAX(LEMBRETE) LIKE N'Ainda não marcada como enviada.%' THEN 'S' ELSE MAX(LEMBRETE) END) FROM @lm;

-- 3) desfazer a inclusão de um lançamento pelo Histórico: o sistema recusa (as parcelas travam). Por isso não há lembrete ali.
--    Se este caso falhar, alguém mudou a SIS.Tabela_Config: incluir o lembrete da fn_COBR_Lancamento_Boletos_Site no desfazer.
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1), 10, N'Desfazer B5d'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 1, @Hoje, 10);
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR) SELECT ID_PARCELA, @L, @E, 1, DT_VENCIMENTO, VALOR FROM FIN.Parcela WHERE ID_LANCAMENTO = @L;
INSERT @d EXEC SIS.SIS_Historico_Desfazer @IdUsuario = @Geral, @Item = 'FIN_RECEBER', @Modo = 'REGISTRO', @Tabela = N'FIN.Lancamento', @IdRegistro = @L, @DataHora = '2000-01-01', @Motivo = N'Teste B5d';
INSERT @r SELECT N'desfazer a inclusão do lançamento: recusado, e ele continua ativo', N'0|S|1|0', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Nada foi desfeito: 1 ponto(s) impedem. O registro foi incluído nesta operação e este tipo de inclusão não é desfeito.%' THEN 'S' ELSE MENSAGEM END, '|',
       (SELECT ATIVO FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L), '|', (SELECT COUNT(*) FROM SIS.Lixeira WHERE TABELA = N'FIN.Lancamento' AND ID_REGISTRO = @L)) FROM @d;
INSERT @r SELECT N'transação do teste aberta e nenhum erro técnico', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));
IF @@TRANCOUNT > 0 ROLLBACK;

-- 4) recusa (fora da transação: o erro a derruba)
BEGIN TRY EXEC COBR.COBR_Remessa_Convenio_Listar @IdUsuario = -1; INSERT @r VALUES (N'convênios sem permissão: recusa', N'S', N'listou'); END TRY
BEGIN CATCH INSERT @r VALUES (N'convênios sem permissão: recusa', N'S', CASE WHEN ERROR_MESSAGE() LIKE N'Você não tem permissão%' THEN N'S' ELSE ERROR_MESSAGE() END); END CATCH;

SELECT N, CASO, ESPERADO, OBTIDO, 'FALHOU' AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
SELECT TOP 5 ROTINA, ETAPA, NUMERO_ERRO, LINHA, MENSAGEM FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro ORDER BY ID_LOG_ERRO DESC;
