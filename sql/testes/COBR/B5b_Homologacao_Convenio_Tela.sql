/*******************************************************************************
  Teste       : B5b - tela Convênios de cobrança: conferência das parcelas sem boleto
                antes de ligar (regra 4), marca do site em lote e aviso de valor mudado
                em parcela com boleto do site (regra 5)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(900));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @gl TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @s TABLE (ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, NUMERO SMALLINT, QTD SMALLINT, VENC DATE, SALDO DECIMAL(18,2), HISTORICO NVARCHAR(200), DOCUMENTO NVARCHAR(40), CLIENTE NVARCHAR(150), VENCIDA BIT);
DECLARE @k TABLE (ID_CONTA INT, CONTA NVARCHAR(60), AGENCIA VARCHAR(20), NUMERO VARCHAR(20), DV VARCHAR(5), ID_EMPRESA INT, EMPRESA NVARCHAR(200));
DECLARE @t TABLE (ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), OBRA NVARCHAR(200), UNIDADE NVARCHAR(200), CLIENTE NVARCHAR(200), TIPO_PARCELA NVARCHAR(30), NUMERO SMALLINT, QTD SMALLINT, DT_VENCIMENTO DATE,
                  VALOR_BASE DECIMAL(18,2), MES_BASE DATE, NUMERO_BASE DECIMAL(18,6), FATOR DECIMAL(18,8), VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2), DIFERENCA DECIMAL(18,2), SITUACAO VARCHAR(6), MENSAGEM NVARCHAR(400),
                  NUMERO_INDICE DECIMAL(18,6), VENCIMENTO_DE DATE, SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400), ID_REAJUSTE INT, SEQ INT IDENTITY(1,1));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @M3 DATE = DATEADD(MONTH, -3, @Mes), @M1 DATE = DATEADD(MONTH, -1, @Mes), @Ix INT = (SELECT ID_INDICE FROM CAD.Indice WHERE CODIGO = 'INCC-M'), @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
DECLARE @E INT, @E2 INT, @K1 INT, @K2 INT, @V INT, @C INT, @CC INT, @PV INT, @L BIGINT, @L2 BIGINT, @L3 BIGINT, @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @P4 BIGINT, @PX BIGINT, @J NVARCHAR(MAX), @Aviso NVARCHAR(400), @Lista NVARCHAR(1000), @Msg NVARCHAR(400), @Ini DATETIME2, @Ms INT;
DECLARE @Conf NVARCHAR(400) = N'DATA_CONFIRMAR,DUPLIC_VALOR,DUPLIC_DOCUMENTO,VENC_ANTES_EMISSAO,COMPETENCIA_DISTANTE,VALOR_FORA_PADRAO,TIPO_PARCEIRO,TIPO_CONTA';

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER', 'FIN_REAJUSTE');
SET @Ini = SYSDATETIME();
EXEC COBR.COBR_Convenio_Listar @IdUsuario = @Geral;
SET @Ms = DATEDIFF(MILLISECOND, @Ini, SYSDATETIME());
INSERT @r SELECT N'lista dos convênios com os dados reais em menos de 2 segundos', N'S', CASE WHEN @Ms < 2000 THEN 'S' ELSE CONCAT(@Ms, ' ms') END;

INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B5b Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Outra empresa B5b', '45723174000110'); SET @E2 = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B5b', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Aplicação B5b', 'APLICACAO', @Banco, '12345', '6'); SET @K2 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Cliente B5b', '52998224725', 1, 1); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99829', 'OBRA', N'Obra B5b', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PV = (SELECT ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta WHERE CODIGO = '20.1.01');
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @CC, @PV, @C, @Hoje, @Mes, 3000, N'Mensal - Apto. 1'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 3, DATEADD(DAY, -5, @Hoje), 1000); SET @P1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 2, 3, DATEADD(DAY, 40, @Hoje), 1000); SET @P2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 3, 3, DATEADD(DAY, 70, @Hoje), 1000); SET @P3 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @Hoje, @Mes, 50, N'Aluguel'); SET @L2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L2, 1, 1, DATEADD(DAY, 10, @Hoje), 50); SET @P4 = SCOPE_IDENTITY();
-- estes nunca entram: previsão, só contábil, a pagar, outra empresa
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, PREVISAO, INTEGRACAO) VALUES ('R', @E, @Hoje, @Mes, 1, 1, 'COMPLETA'), ('R', @E, @Hoje, @Mes, 1, 0, 'SO_CONTABIL'), ('P', @E, @Hoje, @Mes, 1, 0, 'COMPLETA'), ('R', @E2, @Hoje, @Mes, 1, 0, 'COMPLETA');
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) SELECT ID_LANCAMENTO, 1, 1, @Hoje, 1 FROM FIN.Lancamento WHERE ID_EMPRESA IN (@E, @E2) AND VALOR_TOTAL = 1;
SET @PX = (SELECT p.ID_PARCELA FROM FIN.Parcela p JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO WHERE l.ID_EMPRESA = @E2);

-- 1) contas e parcelas para conferir
INSERT @k EXEC COBR.COBR_Convenio_Conta_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'contas: a corrente sem convênio entra, a aplicação não', N'S|N', CONCAT(CASE WHEN EXISTS (SELECT 1 FROM @k WHERE ID_CONTA = @K1) THEN 'S' ELSE 'N' END, '|', CASE WHEN EXISTS (SELECT 1 FROM @k WHERE ID_CONTA = @K2) THEN 'S' ELSE 'N' END); DELETE @k;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConta = @K1, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345';
SET @V = (SELECT ID FROM @g); 
INSERT @r SELECT N'incluir desligado não pede a conferência', N'1', CONCAT(SUCESSO, '') FROM @g; DELETE @g;
INSERT @k EXEC COBR.COBR_Convenio_Conta_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'conta com convênio sai da escolha', N'0', CONCAT(COUNT(*), '') FROM @k WHERE ID_CONTA = @K1; DELETE @k;
INSERT @s EXEC COBR.COBR_Convenio_Sem_Boleto_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'lista: as 4 em aberto da empresa, 1 vencida, a mais antiga primeiro', N'4|1|3050.00|S', CONCAT(COUNT(*), '|', SUM(CONVERT(INT, VENCIDA)), '|', SUM(SALDO), '|', (SELECT TOP 1 CASE WHEN ID_PARCELA = @P1 THEN 'S' ELSE 'N' END FROM @s ORDER BY VENC)) FROM @s; DELETE @s;

-- 2) trava ao ligar
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K1, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'HOMOLOGACAO', @Especie = 'DMI';
INSERT @r SELECT N'ligar sem conferir: recusa com a quantidade', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Antes de ligar, confira com o site do Sicredi as 4 parcela(s)%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K1, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'HOMOLOGACAO', @Especie = 'DMI', @QtdSemBoleto = 3;
INSERT @r SELECT N'quantidade diferente da conferida: recusa', N'0|S|DESLIGADO', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'A lista de parcelas sem boleto mudou (agora são 4)%' THEN 'S' ELSE MENSAGEM END, '|', (SELECT SITUACAO FROM COBR.Convenio WHERE ID_CONVENIO = @V)) FROM @g; DELETE @g;

-- 3) marcar em lote
SET @J = CONCAT(N'[', @P1, N']');
INSERT @g EXEC COBR.COBR_Convenio_Boleto_Site_Marcar @IdUsuario = -1, @IdConvenio = @V, @Parcelas = @J;
INSERT @r SELECT N'marcar sem permissão: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Você não tem permissão%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Boleto_Site_Marcar @IdUsuario = @Geral, @IdConvenio = @V, @Parcelas = N'[]';
INSERT @r SELECT N'nenhuma parcela: recusa', N'0|Marque pelo menos uma parcela.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
SET @J = CONCAT(N'[', @P1, N',', @PX, N']');
INSERT @g EXEC COBR.COBR_Convenio_Boleto_Site_Marcar @IdUsuario = @Geral, @IdConvenio = @V, @Parcelas = @J;
INSERT @r SELECT N'parcela de outra empresa: recusa todas', N'0|0', CONCAT(SUCESSO, '|', (SELECT COUNT(*) FROM COBR.Boleto_Site WHERE ID_EMPRESA = @E)) FROM @g; DELETE @g;
SET @J = CONCAT(N'[', @P1, N',', @P2, N',', @P2, N',', @P4, N']');
INSERT @g EXEC COBR.COBR_Convenio_Boleto_Site_Marcar @IdUsuario = @Geral, @IdConvenio = @V, @Parcelas = @J;
INSERT @r SELECT N'marca 3 parcelas de 2 lançamentos (uma vencida, uma repetida no pedido)', N'1|3 parcela(s) marcada(s) com boleto do site.|3', CONCAT(SUCESSO, '|', MENSAGEM, '|', (SELECT COUNT(*) FROM COBR.Boleto_Site WHERE ID_EMPRESA = @E AND ATIVO = 1)) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Boleto_Site_Marcar @IdUsuario = @Geral, @IdConvenio = @V, @Parcelas = @J;
INSERT @r SELECT N'marcar de novo: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%já foi marcada%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @s EXEC COBR.COBR_Convenio_Sem_Boleto_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'só a parcela sem marca continua na lista', CONCAT(N'1|', @P3), CONCAT(COUNT(*), '|', MAX(ID_PARCELA)) FROM @s; DELETE @s;

-- 4) ligar conferido
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K1, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'HOMOLOGACAO', @Especie = 'DMI', @QtdSemBoleto = 1;
INSERT @r SELECT N'conferido: liga em homologação', N'1|HOMOLOGACAO', CONCAT(SUCESSO, '|', (SELECT SITUACAO FROM COBR.Convenio WHERE ID_CONVENIO = @V)) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K1, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'HOMOLOGACAO', @Especie = 'DSI';
INSERT @r SELECT N'outra mudança com o convênio já ligado: não pede de novo', N'1', CONCAT(SUCESSO, '') FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K1, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'PRODUCAO', @Especie = 'DSI', @DtHomologacao = @Hoje;
INSERT @r SELECT N'homologação para produção: pede de novo', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Antes de ligar%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Convenio_Gravar @IdUsuario = @Geral, @IdConvenio = @V, @IdConta = @K1, @Cooperativa = '0999', @Posto = '11', @Beneficiario = '12345', @Situacao = 'PRODUCAO', @Especie = 'DSI', @DtHomologacao = @Hoje, @QtdSemBoleto = 1;
INSERT @r SELECT N'produção conferida: liga', N'1|PRODUCAO', CONCAT(SUCESSO, '|', (SELECT SITUACAO FROM COBR.Convenio WHERE ID_CONVENIO = @V)) FROM @g; DELETE @g;

-- 5) valor mudado na ficha (regra 5)
SET @J = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, CASE WHEN NUMERO = 2 THEN 1100 ELSE VALOR END AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L ORDER BY NUMERO FOR JSON PATH);
INSERT @gl EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 1', @ValorTotal = 3100, @Parcelas = @J, @AvisosConfirmados = @Conf;
SET @Aviso = (SELECT TOP 1 j.mensagem FROM @gl CROSS APPLY OPENJSON(AVISOS) WITH (codigo VARCHAR(40), mensagem NVARCHAR(400)) j WHERE j.codigo = 'BOLETO_SITE_VALOR');
INSERT @r SELECT N'ficha: avisa e espera o "Estou ciente"', N'0|1|A parcela 2 tem boleto feito no site do Sicredi, e o boleto fica com o valor antigo. Acerte também no site do banco.', CONCAT(SUCESSO, '|', PENDENTE, '|', @Aviso) FROM @gl; DELETE @gl;
SET @Lista = @Conf + N',BOLETO_SITE_VALOR';
INSERT @gl EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 1', @ValorTotal = 3100, @Parcelas = @J, @AvisosConfirmados = @Lista;
INSERT @r SELECT N'ficha: ciente, grava; a marca continua e o aviso fica registrado', N'1|1100.00|1|1', CONCAT((SELECT CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @gl), '|', (SELECT VALOR FROM FIN.Parcela WHERE ID_PARCELA = @P2), '|', (SELECT COUNT(*) FROM COBR.Boleto_Site WHERE ID_PARCELA = @P2 AND ATIVO = 1), '|',
       (SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'FIN.Lancamento' AND ID_REGISTRO = @L AND CODIGO_REGRA = 'BOLETO_SITE_VALOR')); DELETE @gl;
SET @J = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DATEADD(DAY, CASE NUMERO WHEN 3 THEN 1 ELSE 0 END, DT_VENCIMENTO), 23) AS vencimento, CASE NUMERO WHEN 2 THEN 1000 WHEN 3 THEN 900 ELSE VALOR END AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L ORDER BY NUMERO FOR JSON PATH);
INSERT @gl EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 1', @ValorTotal = 2900, @Parcelas = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'ficha: voltar ao valor do boleto, ou mudar parcela sem marca, não avisa', N'1|N', (SELECT CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END, '|', CASE WHEN AVISOS LIKE N'%BOLETO_SITE_VALOR%' THEN 'S' ELSE 'N' END) FROM @gl); DELETE @gl;

-- 6) reajuste do mês (regra 5)
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_REAJUSTE_MESES_APOS_INDICE';
UPDATE SIS.Parametro SET VALOR = N'8' WHERE CHAVE = 'FIN_REAJUSTE_CASAS_FATOR';
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_REAJUSTE_VENCIDAS';
UPDATE FIN.Reajuste SET SITUACAO = 'DESFEITO' WHERE SITUACAO = 'APLICADO';
DELETE v FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @Ix AND v.MES IN (@M3, @M1);
INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, NUMERO_INDICE, ORIGEM) VALUES (@Ix, @M3, 1000, 'OFICIAL'), (@Ix, @M1, 1010, 'OFICIAL');
INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS) SELECT ID_PARCELA, 1, @Ix, @M3, 1000, 1000, N'Mensal', NUMERO, QTD_PARCELAS FROM FIN.Parcela WHERE ID_PARCELA IN (@P2, @P3);
INSERT @t EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = @M1, @IdEmpresa = @E, @SomenteConferir = 1;
INSERT @r SELECT N'prévia: as duas reajustam, só a marcada tem o aviso e vem primeiro', CONCAT(N'2|1|', @P2, N'|S'), CONCAT(SUM(CASE WHEN SITUACAO = 'OK' THEN 1 ELSE 0 END), '|', SUM(CASE WHEN MENSAGEM LIKE N'Tem boleto feito no site%' THEN 1 ELSE 0 END), '|', (SELECT ID_PARCELA FROM @t WHERE SEQ = (SELECT MIN(SEQ) FROM @t)), '|', MAX(CASE WHEN MENSAGEM_GERAL LIKE N'% Atenção: 1 com boleto feito no site%' THEN 'S' ELSE MENSAGEM_GERAL END)) FROM @t; DELETE @t;
INSERT @t EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = @M1, @IdEmpresa = @E, @SomenteConferir = 0;
INSERT @r SELECT N'aplica sem bloquear, com o aviso no fim', N'1|1010.00|S', CONCAT(MAX(CONVERT(INT, SUCESSO_GERAL)), '|', (SELECT VALOR FROM FIN.Parcela WHERE ID_PARCELA = @P2), '|', MAX(CASE WHEN MENSAGEM_GERAL LIKE N'2 parcela(s) reajustada(s)% Atenção: 1 com boleto feito no site%' THEN 'S' ELSE MENSAGEM_GERAL END)) FROM @t; DELETE @t;
INSERT @r SELECT N'transação do teste aberta e nenhum erro técnico', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));

-- 7) dados de reajuste na ficha, atualizando pelo último índice (regra 5)
DELETE FROM FIN.Parcela_Reajuste WHERE ID_PARCELA = @P4;
UPDATE FIN.Parcela SET DT_VENCIMENTO = DATEADD(DAY, 60, @Hoje) WHERE ID_PARCELA = @P4;
EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L2, @MesBase = @M3, @AplicarUltimo = 1, @SomenteConferir = 1;
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, 'FALHOU' AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
SELECT TOP 5 ROTINA, ETAPA, NUMERO_ERRO, LINHA, MENSAGEM FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro ORDER BY ID_LOG_ERRO DESC;
