/*******************************************************************************
  Teste       : R27c - vendas sem os dados de reajuste (regra única, aviso na
                ficha, lista, parâmetro nº 203) e aviso ao mudar à mão o valor
                de parcela já reajustada (FIN_Lancamento_Gravar v1.7)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(150), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(900));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @s TABLE (ID_LANCAMENTO BIGINT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), OBRA NVARCHAR(200), CLIENTE NVARCHAR(200), HISTORICO NVARCHAR(200), QTD INT, DE DATE, ATE DATE, TOTAL DECIMAL(18,2));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @M3 DATE = DATEADD(MONTH, -3, @Mes), @M1 DATE = DATEADD(MONTH, -1, @Mes);
DECLARE @E INT, @C INT, @CC INT, @PV INT, @PO INT, @L BIGINT, @L2 BIGINT, @J NVARCHAR(MAX), @Base NVARCHAR(MAX), @Ix INT = (SELECT ID_INDICE FROM CAD.Indice WHERE CODIGO = 'INCC-M'),
        @Rj INT, @Ok BIT, @Msg NVARCHAR(400), @Q INT, @Lista NVARCHAR(400), @Aviso NVARCHAR(400), @Ini DATETIME2, @Ms INT;
DECLARE @Conf NVARCHAR(400) = N'DATA_CONFIRMAR,DUPLIC_VALOR,DUPLIC_DOCUMENTO,VENC_ANTES_EMISSAO,COMPETENCIA_DISTANTE,VALOR_FORA_PADRAO,TIPO_PARCEIRO,TIPO_CONTA';

INSERT @r SELECT N'parâmetro nº 203, de fábrica 20.1.01, dos dois administradores', N'203|20.1.01|1', (SELECT CONCAT(NUMERO, '|', VALOR_PADRAO, '|', NIVEL_MINIMO) FROM SIS.Parametro WHERE CHAVE = 'FIN_REAJUSTE_CONTAS_VENDA');
INSERT @r SELECT N'FIN.Reajuste_Dados nas tabelas da tela do reajuste', N'S', (SELECT CASE WHEN ',' + TABELAS_DA_TELA + ',' LIKE '%,FIN.Reajuste_Dados,%' THEN 'S' ELSE TABELAS_DA_TELA END FROM SIS.Item WHERE CODIGO = 'FIN_REAJUSTE');
SET @Ini = SYSDATETIME();
INSERT @s EXEC FIN.FIN_Reajuste_Sem_Dados_Listar @IdUsuario = @Geral;
SET @Ms = DATEDIFF(MILLISECOND, @Ini, SYSDATETIME()); DELETE @s;
INSERT @r SELECT N'lista com os dados reais em menos de 2 segundos', N'S', CASE WHEN @Ms < 2000 THEN 'S' ELSE CONCAT(@Ms, ' ms') END;

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('FIN_RECEBER', 'FIN_REAJUSTE');
UPDATE SIS.Parametro SET VALOR = N'20.1.01' WHERE CHAVE = 'FIN_REAJUSTE_CONTAS_VENDA';
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_REAJUSTE_MESES_APOS_INDICE';
UPDATE SIS.Parametro SET VALOR = N'8' WHERE CHAVE = 'FIN_REAJUSTE_CASAS_FATOR';
UPDATE FIN.Reajuste SET SITUACAO = 'DESFEITO' WHERE SITUACAO = 'APLICADO';
DELETE v FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @Ix AND v.MES IN (@M3, @M1);
INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, NUMERO_INDICE, ORIGEM) VALUES (@Ix, @M3, 1000, 'OFICIAL'), (@Ix, @M1, 1010, 'OFICIAL');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa R27c Ltda', '11222333000181'); SET @E = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Cliente R27c', '52998224725', 1, 1); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99828', 'OBRA', N'Obra R27c', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PV = (SELECT ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta WHERE CODIGO = '20.1.01');
SET @PO = (SELECT ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta WHERE CODIGO = '20.3.01');
SET @J = (SELECT CONVERT(VARCHAR(10), DATEADD(DAY, 10 + 30 * n.N, @Hoje), 23) AS vencimento, CAST(1000 AS DECIMAL(18,2)) AS valor FROM (VALUES (0), (1), (2)) n (N) ORDER BY n.N FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @Tipo = 'R', @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 25', @ValorTotal = 3000, @Parcelas = @J, @AvisosConfirmados = @Conf;
SET @L = (SELECT ID FROM @g WHERE SUCESSO = 1);
INSERT @r SELECT N'venda nova: grava sem aviso de reajuste', N'1|N', (SELECT CONCAT(SUCESSO, '|', CASE WHEN AVISOS LIKE N'%PARCELA_REAJUSTADA%' THEN 'S' ELSE 'N' END, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @Tipo = 'R', @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PO, @DtEmissao = @Hoje, @Historico = N'Aluguel', @ValorTotal = 3000, @Parcelas = @J, @AvisosConfirmados = @Conf;
SET @L2 = (SELECT ID FROM @g WHERE SUCESSO = 1); DELETE @g;

-- 1) Quem aparece
INSERT @s EXEC FIN.FIN_Reajuste_Sem_Dados_Listar @IdUsuario = @Geral, @IdEmpresa = @E;
INSERT @r SELECT N'lista: só a venda, com 3 parcelas, vencimentos e total', N'1|S|3|S|3000.00|Cliente R27c|99828 - Obra R27c',
       CONCAT(COUNT(*), '|', MAX(CASE WHEN ID_LANCAMENTO = @L THEN 'S' END), '|', MAX(QTD), '|', MAX(CASE WHEN DE = DATEADD(DAY, 10, @Hoje) AND ATE = DATEADD(DAY, 70, @Hoje) THEN 'S' END), '|', MAX(TOTAL), '|', MAX(CLIENTE), '|', MAX(OBRA)) FROM @s; DELETE @s;
UPDATE SIS.Parametro SET VALOR = N'20.3; 20.1.01' WHERE CHAVE = 'FIN_REAJUSTE_CONTAS_VENDA';
INSERT @r SELECT N'parâmetro com subgrupo e duas contas: as duas aparecem', N'3|3', CONCAT((SELECT COUNT(*) FROM FIN.fn_FIN_Reajuste_Sem_Dados(@L)), '|', (SELECT COUNT(*) FROM FIN.fn_FIN_Reajuste_Sem_Dados(@L2)));
UPDATE SIS.Parametro SET VALOR = N'20.1.0' WHERE CHAVE = 'FIN_REAJUSTE_CONTAS_VENDA';
INSERT @r SELECT N'pedaço de código não vale como conta', N'0', (SELECT COUNT(*) FROM FIN.fn_FIN_Reajuste_Sem_Dados(@L));
UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'FIN_REAJUSTE_CONTAS_VENDA';
INSERT @r SELECT N'parâmetro vazio: ninguém', N'0', (SELECT COUNT(*) FROM FIN.fn_FIN_Reajuste_Sem_Dados(@L));
UPDATE SIS.Parametro SET VALOR = N'20.1.01' WHERE CHAVE = 'FIN_REAJUSTE_CONTAS_VENDA';
UPDATE FIN.Lancamento SET INTEGRACAO = 'SO_CONTABIL' WHERE ID_LANCAMENTO = @L;
INSERT @r SELECT N'só contábil fica de fora', N'0', (SELECT COUNT(*) FROM FIN.fn_FIN_Reajuste_Sem_Dados(@L));
UPDATE FIN.Lancamento SET INTEGRACAO = 'COMPLETA' WHERE ID_LANCAMENTO = @L;
UPDATE FIN.Lancamento SET DT_EXCLUSAO = SYSDATETIME() WHERE ID_LANCAMENTO = @L;
INSERT @r SELECT N'na lixeira fica de fora', N'0', (SELECT COUNT(*) FROM FIN.fn_FIN_Reajuste_Sem_Dados(@L));
UPDATE FIN.Lancamento SET DT_EXCLUSAO = NULL WHERE ID_LANCAMENTO = @L;
BEGIN TRY
    DECLARE @x TABLE (N INT);
    SET XACT_ABORT OFF;
    EXEC FIN.FIN_Reajuste_Sem_Dados_Listar @IdUsuario = -1;
    SET @Msg = N'(passou)';
END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'sem permissão: recusa', N'Você não tem permissão para ver os reajustes.', @Msg;

-- 2) A ficha conta o mesmo e o aviso some com os dados
DECLARE @Col NVARCHAR(MAX) = (SELECT STRING_AGG(CAST(QUOTENAME(name) + N' ' + system_type_name AS NVARCHAR(MAX)), N', ') WITHIN GROUP (ORDER BY column_ordinal) FROM sys.dm_exec_describe_first_result_set(N'EXEC FIN.FIN_Lancamento_Obter @IdUsuario = 1, @IdLancamento = 1', NULL, 0));
DECLARE @Sql NVARCHAR(MAX) = N'CREATE TABLE #O (' + @Col + N'); INSERT #O EXEC FIN.FIN_Lancamento_Obter @IdUsuario = @u, @IdLancamento = @i; SELECT @q = QTD_SEM_REAJUSTE FROM #O;';
EXEC sys.sp_executesql @Sql, N'@u INT, @i BIGINT, @q INT OUTPUT', @u = @Geral, @i = @L, @q = @Q OUTPUT;
INSERT @r SELECT N'ficha da venda: 3 parcelas sem os dados', N'3', @Q;
EXEC sys.sp_executesql @Sql, N'@u INT, @i BIGINT, @q INT OUTPUT', @u = @Geral, @i = @L2, @q = @Q OUTPUT;
INSERT @r SELECT N'ficha do aluguel: sem aviso', N'0', @Q;
INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, VALOR_BASE, TIPO_PARCELA) SELECT ID_PARCELA, 0, VALOR, N'Entrada' FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO = 1;
INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS) SELECT ID_PARCELA, 1, @Ix, @M3, 1000, VALOR, N'Mensal', NUMERO, QTD_PARCELAS FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO = 2;
EXEC sys.sp_executesql @Sql, N'@u INT, @i BIGINT, @q INT OUTPUT', @u = @Geral, @i = @L, @q = @Q OUTPUT;
INSERT @r SELECT N'com os dados em duas (uma de valor fixo): falta uma', N'1', @Q;
INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS) SELECT ID_PARCELA, 1, @Ix, @M3, 1000, VALOR, N'Mensal', NUMERO, QTD_PARCELAS FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO = 3;
INSERT @s EXEC FIN.FIN_Reajuste_Sem_Dados_Listar @IdUsuario = @Geral, @IdEmpresa = @E;
INSERT @r SELECT N'todas com os dados: a venda sai da lista', N'0', (SELECT COUNT(*) FROM @s); DELETE @s;

-- 3) Valor mudado à mão
SET @Base = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, CASE WHEN NUMERO = 2 THEN 1100 ELSE VALOR END AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L ORDER BY NUMERO FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 25', @ValorTotal = 3100, @Parcelas = @Base, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'antes do primeiro reajuste: grava sem o aviso, o contrato acompanha', N'1|N|1100.00', CONCAT((SELECT CONCAT(SUCESSO, '|', CASE WHEN AVISOS LIKE N'%PARCELA_REAJUSTADA%' THEN 'S' ELSE 'N' END) FROM @g), '|', (SELECT r.VALOR_BASE FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela p ON p.ID_PARCELA = r.ID_PARCELA WHERE p.ID_LANCAMENTO = @L AND p.NUMERO = 2)); DELETE @g;
EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = @M1, @IdEmpresa = @E, @SomenteConferir = 0, @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @IdReajuste = @Rj OUTPUT, @QtdReajustadas = @Q OUTPUT;
INSERT @r SELECT N'preparo: reajuste aplicado em duas parcelas', N'1|2|3121.00', CONCAT(@Ok, '|', @Q, '|', (SELECT VALOR_TOTAL FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L));
SET @Base = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, CASE WHEN NUMERO = 3 THEN 1200 ELSE VALOR END AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L ORDER BY NUMERO FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 25', @ValorTotal = 3311, @Parcelas = @Base, @AvisosConfirmados = @Conf;
SET @Aviso = (SELECT TOP 1 j.mensagem FROM @g CROSS APPLY OPENJSON(AVISOS) WITH (codigo VARCHAR(40), mensagem NVARCHAR(400)) j WHERE j.codigo = 'PARCELA_REAJUSTADA');
INSERT @r SELECT N'parcela já reajustada: não grava sem confirmar', N'0|1|S|1010.00', CONCAT((SELECT CONCAT(SUCESSO, '|', PENDENTE) FROM @g), '|', CASE WHEN @Aviso LIKE N'A parcela 3 já foi reajustada.%Dados de reajuste%valor do contrato.' THEN 'S' ELSE @Aviso END, '|', (SELECT VALOR FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO = 3)); DELETE @g;
SET @Lista = @Conf + N',PARCELA_REAJUSTADA';
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 25', @ValorTotal = 3311, @Parcelas = @Base, @AvisosConfirmados = @Lista;
INSERT @r SELECT N'confirmado: grava, o contrato não muda e o aviso fica registrado', N'1|1200.00|1000.00|1', CONCAT((SELECT CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM END) FROM @g), '|', (SELECT CONCAT(p.VALOR, '|', r.VALOR_BASE) FROM FIN.Parcela p JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = p.ID_PARCELA WHERE p.ID_LANCAMENTO = @L AND p.NUMERO = 3), '|',
       (SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'FIN.Lancamento' AND ID_REGISTRO = @L AND CODIGO_REGRA = 'PARCELA_REAJUSTADA')); DELETE @g;
SET @Base = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DATEADD(DAY, 1, DT_VENCIMENTO), 23) AS vencimento, CASE WHEN NUMERO = 1 THEN 900 ELSE VALOR END AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L ORDER BY NUMERO FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 25', @ValorTotal = 3211, @Parcelas = @Base, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'só o vencimento, ou o valor da parcela de valor fixo: sem o aviso', N'1|N', (SELECT CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END, '|', CASE WHEN AVISOS LIKE N'%PARCELA_REAJUSTADA%' THEN 'S' ELSE 'N' END) FROM @g); DELETE @g;
SET @Base = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, CASE WHEN NUMERO = 1 THEN VALOR ELSE 1300 END AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L ORDER BY NUMERO FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PV, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 25', @ValorTotal = 3500, @Parcelas = @Base, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'duas parcelas reajustadas: um aviso só, com a quantidade', N'1|S', (SELECT CONCAT(COUNT(*), '|', MAX(CASE WHEN j.mensagem LIKE N'2 parcelas já foram reajustadas.%' THEN 'S' ELSE j.mensagem END)) FROM @g CROSS APPLY OPENJSON(AVISOS) WITH (codigo VARCHAR(40), mensagem NVARCHAR(400)) j WHERE j.codigo = 'PARCELA_REAJUSTADA'); DELETE @g;
INSERT @r SELECT N'transação do teste aberta e nenhum erro técnico', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, 'FALHOU' AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
SELECT TOP 5 ROTINA, ETAPA, NUMERO_ERRO, LINHA, MENSAGEM FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro ORDER BY ID_LOG_ERRO DESC;
