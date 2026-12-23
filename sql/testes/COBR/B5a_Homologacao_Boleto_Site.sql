/*******************************************************************************
  Teste       : B5a - boleto feito no site do Sicredi: marca, trava na emissão e histórico
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(600));
DECLARE @m TABLE (ID_PARCELA BIGINT, ID_BOLETO BIGINT, SITUACAO VARCHAR(8), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), CLIENTE NVARCHAR(150), PARCELA SMALLINT, QTD_PARCELAS SMALLINT,
                  DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), NOSSO_NUMERO VARCHAR(11), LINHA_DIGITAVEL VARCHAR(47), SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), M INT, R INT, A INT);
DECLARE @s TABLE (ID_PARCELA BIGINT, NUMERO SMALLINT, QTD SMALLINT, VENC DATE, SALDO DECIMAL(18,2), SITUACAO VARCHAR(20), MOTIVO NVARCHAR(200), MARCADA BIT, NOSSO_NUMERO VARCHAR(9), USUARIO NVARCHAR(100), DT DATETIME2(0));
DECLARE @h TABLE (ID BIGINT, ID_PARCELA BIGINT, PARCELA SMALLINT, VENC DATE, VALOR DECIMAL(18,2), NOSSO_NUMERO VARCHAR(9), ATIVO BIT, U1 NVARCHAR(100), D1 DATETIME2(0), U2 NVARCHAR(100), D2 DATETIME2(0));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
DECLARE @E INT, @E2 INT, @K1 INT, @V INT, @C INT, @C2 INT, @L BIGINT, @L2 BIGINT, @LP BIGINT, @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @P4 BIGINT, @P5 BIGINT, @PP BIGINT,
        @J NVARCHAR(MAX), @Soma DECIMAL(18,2), @B1 BIGINT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748'), @Login NVARCHAR(100) = SIS.fn_SIS_Usuario_Login((SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO));

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER', 'FIN_PAGAR');
UPDATE SIS.Parametro SET VALOR = CASE CHAVE WHEN 'FIN_BAIXA_MULTA_PERC' THEN N'2.00' WHEN 'FIN_BAIXA_JUROS_MES_PERC' THEN N'1.00' WHEN 'FIN_REAJUSTE_MESES_APOS_INDICE' THEN N'1' ELSE N'S' END
WHERE CHAVE IN ('FIN_BAIXA_MULTA_PERC', 'FIN_BAIXA_JUROS_MES_PERC', 'FIN_REAJUSTE_MESES_APOS_INDICE', 'COBRANCA_APTO_EXIGE_DOCUMENTO', 'COBRANCA_APTO_EXIGE_ENDERECO', 'COBRANCA_APTO_EXIGE_EMAIL');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B5a Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa sem convênio', '45723174000110'); SET @E2 = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B5a', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, INSTRUCAO) VALUES (@K1, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje, N'Não receber após 60 dias.'); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente B5a', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C, 'EMAIL', N'cliente@exemplo.com.br', 1, 1);
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CLIENTE, ATIVO) VALUES ('F', N'Cliente irregular', 1, 1); SET @C2 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO) VALUES ('R', @E, @C, @Hoje, @Mes, 3650.35, N'Apto 101', N'CT 1'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 4, DATEADD(DAY, 10, @Hoje), 1500.35); SET @P1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 2, 4, DATEADD(DAY, 40, @Hoje), 1000); SET @P2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 3, 4, DATEADD(DAY, -1, @Hoje), 150); SET @P3 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 4, 4, DATEADD(MONTH, 6, @Hoje), 1000); SET @P4 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL) VALUES ('R', @E, @C, @Hoje, @Mes, 50); SET @L2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L2, 1, 1, DATEADD(DAY, 10, @Hoje), 50); SET @P5 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL) VALUES ('P', @E, @C, @Hoje, @Mes, 5); SET @LP = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 1, 1, DATEADD(DAY, 10, @Hoje), 5); SET @PP = SCOPE_IDENTITY();
SET @Soma = (SELECT SUM(SALDO + VALOR) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L);

-- recusas
SET @J = CONCAT(N'[{"id":', @P1, N',"marcado":true}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = -1, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'sem permissão: recusa', N'0|S', CONCAT(SUCESSO, '|', IIF(MENSAGEM LIKE N'Você não tem permissão%', 'S', MENSAGEM)) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = N'[]';
INSERT @r SELECT N'lista vazia: recusa', N'0|Nada foi mudado.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
SET @J = CONCAT(N'[{"id":', @P1, N',"marcado":true},{"id":', @P1, N',"marcado":false}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'parcela repetida no pedido: recusa', N'0', CONCAT(SUCESSO, '') FROM @g; DELETE @g;
SET @J = CONCAT(N'[{"id":', @P5, N',"marcado":true}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'parcela de outro lançamento: recusa', N'0|Uma das parcelas não existe mais neste lançamento. Abra a ficha de novo.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
SET @J = CONCAT(N'[{"id":', @PP, N',"marcado":true}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @LP, @Itens = @J;
INSERT @r SELECT N'conta a pagar: recusa', N'0|Parcela 1: Boleto é só para contas a receber.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
SET @J = CONCAT(N'[{"id":', @P1, N',"marcado":true},{"id":', @P2, N',"marcado":true,"nossoNumero":"26/12"}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'nosso número curto: recusa tudo', N'0|S|0', CONCAT(SUCESSO, '|', IIF(MENSAGEM LIKE N'Parcela 2: o nosso número tem 9 números%', 'S', MENSAGEM), '|', (SELECT COUNT(*) FROM COBR.Boleto_Site WHERE ID_LANCAMENTO = @L)) FROM @g; DELETE @g;
SET @J = CONCAT(N'[{"id":', @P1, N',"marcado":true,"nossoNumero":"261000012"},{"id":', @P2, N',"marcado":true,"nossoNumero":"26/100001-2"}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'mesmo nosso número em duas parcelas do pedido: recusa', N'0|S', CONCAT(SUCESSO, '|', IIF(MENSAGEM LIKE N'Parcela 2: o nosso número 261000012 já está na parcela 1 %', 'S', MENSAGEM)) FROM @g; DELETE @g;

-- marcar (inclusive a vencida)
SET @J = CONCAT(N'[{"id":', @P1, N',"marcado":true,"nossoNumero":"26/100001-2"},{"id":', @P3, N',"marcado":true,"nossoNumero":""}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'marca duas, uma vencida', N'1|2 parcela(s) marcada(s) com boleto do site.|2|0|0', CONCAT(SUCESSO, '|', MENSAGEM, '|', M, '|', R, '|', A) FROM @g; DELETE @g;
INSERT @r SELECT N'dados do dia da marca', CONCAT(N'261000012|1|1500.35|1|', @Login), CONCAT(NOSSO_NUMERO, '|', PARCELA, '|', VALOR, '|', ATIVO, '|', USUARIO_CRIACAO) FROM COBR.Boleto_Site WHERE ID_PARCELA = @P1;
INSERT @r SELECT N'valor e saldo das parcelas não mudam', CONVERT(NVARCHAR(30), @Soma), CONVERT(NVARCHAR(30), SUM(SALDO + VALOR)) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L;
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'marcar de novo igual: nada muda', N'0|Nada foi mudado.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
SET @J = CONCAT(N'[{"id":', @P5, N',"marcado":true,"nossoNumero":"261000012"}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L2, @Itens = @J;
INSERT @r SELECT N'nosso número já usado noutra conta: recusa', CONCAT(N'0|Parcela 1: o nosso número 261000012 já está na parcela 1 da conta a receber nº ', @L, N'.'), CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;

-- trava na emissão
SET @J = CONCAT(N'[', @P1, N',', @P2, N',', @P3, N']');
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J;
INSERT @r SELECT N'prévia: marcadas ficam de fora, a outra sai', N'BOLETO_NO_SITE|OK|BOLETO_NO_SITE', CONCAT(MAX(CASE WHEN ID_PARCELA = @P1 THEN CODIGO END), '|', MAX(CASE WHEN ID_PARCELA = @P2 THEN SITUACAO END), '|', MAX(CASE WHEN ID_PARCELA = @P3 THEN CODIGO END)) FROM @m;
INSERT @r SELECT N'motivo traz o nosso número só quando há', N'S|S', CONCAT(MAX(CASE WHEN ID_PARCELA = @P1 AND MENSAGEM LIKE N'%site do Sicredi (261000012). Para%' THEN 'S' END), '|', MAX(CASE WHEN ID_PARCELA = @P3 AND MENSAGEM LIKE N'%site do Sicredi. Para%' THEN 'S' END)) FROM @m; DELETE @m;
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0;
SELECT @B1 = ID_BOLETO FROM @m WHERE ID_PARCELA = @P2; DELETE @m;
INSERT @r SELECT N'emissão: só a parcela sem marca ganha boleto', CONCAT(N'1|', @P2), CONCAT(COUNT(*), '|', MAX(ID_PARCELA)) FROM COBR.Boleto WHERE ID_LANCAMENTO = @L;
SET @J = CONCAT(N'[{"id":', @P2, N',"marcado":true}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'marcar parcela com boleto do SisCMJ: recusa', N'0|S', CONCAT(SUCESSO, '|', IIF(MENSAGEM LIKE N'Parcela 2: A parcela já tem o boleto %, emitido pelo SisCMJ.', 'S', MENSAGEM)) FROM @g; DELETE @g;

-- lista, ficha e nosso número
INSERT @s EXEC COBR.COBR_Boleto_Site_Listar @IdUsuario = @Geral, @IdLancamento = @L;
INSERT @r SELECT N'lista: 4 parcelas, 2 marcadas, 1 com motivo', N'4|2|1', CONCAT(COUNT(*), '|', SUM(CONVERT(INT, MARCADA)), '|', SUM(CASE WHEN MOTIVO <> N'' THEN 1 ELSE 0 END)) FROM @s;
SET @J = CONCAT(N'[{"id":', @P1, N',"marcado":true,"nossoNumero":"261000020"}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'acertar o nosso número', N'1|1 nosso(s) número(s) acertado(s).|261000020', CONCAT(SUCESSO, '|', MENSAGEM, '|', (SELECT NOSSO_NUMERO FROM COBR.Boleto_Site WHERE ID_PARCELA = @P1 AND ATIVO = 1)) FROM @g; DELETE @g;

-- tirar a marca
SET @J = CONCAT(N'[{"id":', @P1, N',"marcado":false},{"id":', @P4, N',"marcado":true}]');
INSERT @g EXEC COBR.COBR_Boleto_Site_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Itens = @J;
INSERT @r SELECT N'tirar uma e marcar outra juntas', N'1|1 parcela(s) marcada(s) com boleto do site. 1 marca(s) retirada(s).', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
SET @J = CONCAT(N'[', @P1, N']');
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0;
INSERT @r SELECT N'sem a marca, a parcela volta a emitir', N'1|EMITIDO', CONCAT(SUCESSO_GERAL, '|', SITUACAO) FROM @m; DELETE @m;
INSERT @h EXEC COBR.COBR_Boleto_Site_Listar @IdUsuario = @Geral, @IdLancamento = @L, @Historico = 1;
INSERT @r SELECT N'histórico: 3 marcas, a retirada com quem e quando', CONCAT(N'3|1|', @Login, N'|S'), CONCAT(COUNT(*), '|', SUM(1 - CONVERT(INT, ATIVO)), '|', MAX(CASE WHEN ATIVO = 0 THEN U2 END), '|', MAX(CASE WHEN ATIVO = 0 AND D2 IS NOT NULL THEN 'S' END)) FROM @h;
INSERT @r SELECT N'auditoria registra', N'S', CASE WHEN COUNT(*) > 0 THEN N'S' ELSE N'N' END FROM sys.triggers WHERE parent_id = OBJECT_ID(N'COBR.Boleto_Site') AND is_disabled = 0;
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
EXEC FIN.FIN_Lancamento_Obter @IdUsuario = @Geral, @IdLancamento = @L;
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
