/*******************************************************************************
  Teste       : R1 - corrigir o parceiro de lançamento com baixa
                (FIN_Lancamento_Parceiro_Corrigir e FIN_Lancamento_Obter v1.4).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 21/12/2026 (v1.0). Não muda nada (ROLLBACK no fim).
  Conferência : muda só o parceiro e o nome dele no histórico do banco; baixa,
                valores, saldo da conta e situação iguais; nenhum estorno.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(120), ESPERADO NVARCHAR(300), OBTIDO NVARCHAR(400));
CREATE TABLE #C (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @b TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_MOVIMENTO BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @e TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_BAIXAS INT, VALOR DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Comum INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 0 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
DECLARE @Empresa INT, @Conta INT, @Plano INT, @Errado INT, @Certo INT, @SemTipo INT, @Inativo INT, @L BIGINT, @L2 BIGINT, @L3 BIGINT, @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @P4 BIGINT;
DECLARE @Itens NVARCHAR(MAX), @Foto0 NVARCHAR(400), @Baixa BIGINT, @Lote BIGINT, @Lote2 BIGINT;

INSERT @r SELECT N'ação nas duas telas', N'2', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER') AND a.CODIGO = 'CORRIGIR_PARCEIRO';
INSERT @r SELECT N'nenhum perfil comum recebeu a ação', N'0', CAST(COUNT(*) AS NVARCHAR(5))
FROM SIS.Perfil_Permissao pp JOIN SIS.Perfil p ON p.ID_PERFIL = pp.ID_PERFIL AND p.NIVEL_ADMIN = 0 JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = pp.ID_ITEM_ACAO JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO WHERE a.CODIGO = 'CORRIGIR_PARCEIRO';

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = N'AVISO' WHERE CHAVE IN ('FIN_REGRA_DUPLIC_DOCUMENTO', 'FIN_REGRA_TIPO_PARCEIRO');
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_BAIXA_MOVIMENTO_POR_PARCELA';
UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), DATEADD(DAY, -30, @Hoje), 23) WHERE CHAVE IN ('FIN_LIVRO_MIGRADO_ATE', 'FIN_CUSTO_MIGRADO_ATE', 'FIN_NF_MIGRADO_ATE');
SET @Empresa = (SELECT TOP 1 ID_EMPRESA FROM CAD.Empresa WHERE ATIVO = 1 ORDER BY ID_EMPRESA);
SET @Plano = (SELECT TOP 1 ID_PLANO_CONTA FROM CAD.Plano_Conta WHERE ATIVO = 1 ORDER BY ID_PLANO_CONTA);
UPDATE CAD.Plano_Conta SET CONTABIL = 1 WHERE ID_PLANO_CONTA = @Plano;
DELETE FROM FIN.Mes_Fechado WHERE ID_EMPRESA = @Empresa AND MES = @Mes;
UPDATE FIN.Livro_Entrega SET SITUACAO = 'CANCELADA' WHERE SITUACAO = 'ENTREGUE';
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO) VALUES (@Empresa, N'Caixa Teste R1', 'CAIXA'); SET @Conta = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, FORNECEDOR, ATIVO) VALUES ('J', N'R1 Fornecedor Errado', 1, 1); SET @Errado = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, FORNECEDOR, ATIVO) VALUES ('J', N'R1 Certo - Ltda', 1, 1); SET @Certo = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, FORNECEDOR, ATIVO) VALUES ('J', N'R1 Sem Tipo', 0, 1); SET @SemTipo = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, FORNECEDOR, ATIVO) VALUES ('J', N'R1 Inativo', 1, 0); SET @Inativo = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO) VALUES ('P', @Empresa, @Errado, @Plano, @Hoje, @Mes, 300, N'R1', N'NF 9001'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 2, @Hoje, 100); SET @P1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 2, 2, @Hoje, 200); SET @P2 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO) VALUES ('P', @Empresa, @Errado, @Plano, @Hoje, @Mes, 50, N'R1 outro', N'NF 9002'); SET @L2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L2, 1, 1, @Hoje, 50); SET @P3 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO) VALUES ('P', @Empresa, @Certo, @Plano, @Hoje, @Mes, 70, N'R1 aberto', N'NF 9001'); SET @L3 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L3, 1, 1, @Hoje, 70); SET @P4 = SCOPE_IDENTITY();

-- baixa 1: parcela 1 sozinha, com tarifa; baixa 2: parcela 2 junto com o outro lançamento (um movimento por parcela)
SET @Itens = CONCAT(N'[{"idParcela":', @P1, N',"principal":100,"tarifa":3}]');
INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'PIX', @Itens = @Itens;
INSERT @r SELECT N'preparo: baixa 1', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @b; SELECT @Lote = ID_LOTE FROM @b; DELETE @b;
SET @Itens = CONCAT(N'[{"idParcela":', @P2, N',"principal":200},{"idParcela":', @P3, N',"principal":50}]');
INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'PIX', @Itens = @Itens;
INSERT @r SELECT N'preparo: baixa 2', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @b; SELECT @Lote2 = ID_LOTE FROM @b; DELETE @b;

SELECT @Foto0 = CONCAT((SELECT CONCAT(COUNT(*), N'/', SUM(VALOR), N'/', SUM(CASE SITUACAO WHEN 'ATIVO' THEN 1 ELSE 0 END)) FROM BANCO.Movimento WHERE ID_CONTA = @Conta), N'|',
       (SELECT CONCAT(COUNT(*), N'/', SUM(b.VALOR_LIQUIDO)) FROM FIN.Baixa b JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA WHERE p.ID_LANCAMENTO = @L), N'|',
       (SELECT CONCAT(SUM(SALDO), N'/', MIN(SITUACAO)) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L));

-- recusas
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Comum, @IdLancamento = @L, @IdPessoa = @Certo, @Motivo = N'teste R1';
INSERT @r SELECT N'usuário comum recusado', N'0|S', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'Só os administradores%' THEN N'S' ELSE MENSAGEM END) FROM #C; TRUNCATE TABLE #C;
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR' JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'CORRIGIR_PARCEIRO' WHERE u.ID_USUARIO = @Comum;
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Comum, @IdLancamento = @L, @IdPessoa = @Certo, @Motivo = N'teste R1';
INSERT @r SELECT N'usuário comum com a ação: ainda recusado', N'0', CAST(SUCESSO AS NVARCHAR(1)) FROM #C; TRUNCATE TABLE #C;
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @Certo, @Motivo = N' ';
INSERT @r SELECT N'sem motivo recusado', N'0|Informe o motivo da correção (pelo menos 5 letras).', CONCAT(SUCESSO, N'|', MENSAGEM) FROM #C; TRUNCATE TABLE #C;
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @Errado, @Motivo = N'teste R1';
INSERT @r SELECT N'mesmo parceiro recusado', N'0|O parceiro escolhido já é o do lançamento.', CONCAT(SUCESSO, N'|', MENSAGEM) FROM #C; TRUNCATE TABLE #C;
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @Inativo, @Motivo = N'teste R1';
INSERT @r SELECT N'parceiro inativo recusado', N'0', CAST(SUCESSO AS NVARCHAR(1)) FROM #C; TRUNCATE TABLE #C;
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L3, @IdPessoa = @Errado, @Motivo = N'teste R1';
INSERT @r SELECT N'sem baixa: manda trocar na ficha', N'0|S', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'%própria ficha%' THEN N'S' ELSE MENSAGEM END) FROM #C; TRUNCATE TABLE #C;
INSERT INTO FIN.Mes_Fechado (ID_EMPRESA, MES, FECHADO) VALUES (@Empresa, @Mes, 1);
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @Certo, @Motivo = N'teste R1';
INSERT @r SELECT N'mês fechado recusado', N'0|S', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'%está fechado%' THEN N'S' ELSE MENSAGEM END) FROM #C; TRUNCATE TABLE #C;
DELETE FROM FIN.Mes_Fechado WHERE ID_EMPRESA = @Empresa AND MES = @Mes;
UPDATE SIS.Parametro SET VALOR = N'BLOQUEIO' WHERE CHAVE = 'FIN_REGRA_DUPLIC_DOCUMENTO';
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @Certo, @Motivo = N'teste R1';
INSERT @r SELECT N'documento repetido com a regra em BLOQUEIO: recusado', N'0|S', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'O documento NF 9001 já foi lançado%' THEN N'S' ELSE MENSAGEM END) FROM #C; TRUNCATE TABLE #C;
UPDATE SIS.Parametro SET VALOR = N'AVISO' WHERE CHAVE = 'FIN_REGRA_DUPLIC_DOCUMENTO';

-- prévia
INSERT INTO FIN.Livro_Entrega (ID_EMPRESA, DT_DE, DT_ATE, MODO, ASSINATURA, FORMA, DT_HORA_ENTREGA, ENVIADO_POR) VALUES (@Empresa, @Mes, EOMONTH(@Mes), 'INTEGRADOS', 0x00, 'MANUAL', SYSDATETIME(), N'teste R1');
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @Certo, @SomenteConferir = 1;
INSERT @r SELECT N'prévia: documento repetido e livro entregue', N'1|DUPLIC_DOCUMENTO,LIVRO_ENTREGUE', CONCAT(SUCESSO, N'|', (SELECT STRING_AGG(j.codigo, N',') FROM OPENJSON(AVISOS) WITH (codigo NVARCHAR(40)) j)) FROM #C; TRUNCATE TABLE #C;
UPDATE FIN.Lancamento SET ORIGEM = 'RECORRENTE' WHERE ID_LANCAMENTO = @L;
UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), @Hoje, 23) WHERE CHAVE = 'FIN_CUSTO_MIGRADO_ATE';
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @SemTipo, @SomenteConferir = 1;
INSERT @r SELECT N'prévia: tipo, livro, período do Access e ocorrência', N'1|TIPO_PARCEIRO,LIVRO_ENTREGUE,PERIODO_ACCESS,OCORRENCIA', CONCAT(SUCESSO, N'|', (SELECT STRING_AGG(j.codigo, N',') FROM OPENJSON(AVISOS) WITH (codigo NVARCHAR(40)) j)) FROM #C; TRUNCATE TABLE #C;
UPDATE FIN.Lancamento SET ORIGEM = 'MANUAL' WHERE ID_LANCAMENTO = @L;
INSERT @r SELECT N'prévia não grava', CAST(@Errado AS NVARCHAR(12)), CAST(ID_PESSOA AS NVARCHAR(12)) FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L;

-- gravação
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @Certo, @Motivo = N'teste R1 motivo';
INSERT @r SELECT N'corrigido', N'1|S', CONCAT(SUCESSO, N'|', (SELECT CASE WHEN ID_PESSOA = @Certo AND USUARIO_ALTERACAO <> N'' THEN N'S' END FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L), CASE WHEN SUCESSO = 0 THEN MENSAGEM END) FROM #C; TRUNCATE TABLE #C;
INSERT @r SELECT N'baixas, valores, movimentos e saldo iguais', @Foto0, CONCAT((SELECT CONCAT(COUNT(*), N'/', SUM(VALOR), N'/', SUM(CASE SITUACAO WHEN 'ATIVO' THEN 1 ELSE 0 END)) FROM BANCO.Movimento WHERE ID_CONTA = @Conta), N'|',
       (SELECT CONCAT(COUNT(*), N'/', SUM(b.VALOR_LIQUIDO)) FROM FIN.Baixa b JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA WHERE p.ID_LANCAMENTO = @L), N'|',
       (SELECT CONCAT(SUM(SALDO), N'/', MIN(SITUACAO)) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L));
INSERT @r SELECT N'nenhum estorno criado', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.Baixa b JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA WHERE p.ID_LANCAMENTO = @L AND b.ID_BAIXA_ESTORNADA IS NOT NULL;
INSERT @r SELECT N'histórico do banco: 3 com o nome novo, 1 do outro lançamento igual', N'3|1', CONCAT(SUM(CASE WHEN HISTORICO LIKE N'%R1 Certo - Ltda - parc.%' THEN 1 ELSE 0 END), N'|', SUM(CASE WHEN HISTORICO LIKE N'%R1 Fornecedor Errado%' THEN 1 ELSE 0 END)) FROM BANCO.Movimento WHERE ID_CONTA = @Conta;
INSERT @r SELECT N'histórico completo do movimento', N'Pagamento - R1 Certo - Ltda - parc. 1/2 - doc. NF 9001', MAX(HISTORICO) FROM BANCO.Movimento WHERE ID_CONTA = @Conta AND ID_LOTE = @Lote AND TIPO = 'BAIXA';
INSERT @r SELECT N'histórico da tarifa', N'Tarifa - Pagamento - R1 Certo - Ltda - parc. 1/2 - doc. NF 9001', MAX(HISTORICO) FROM BANCO.Movimento WHERE ID_CONTA = @Conta AND ID_LOTE = @Lote AND TIPO = 'TARIFA';
INSERT @r SELECT N'lote com o nome novo', N'Pagamento - R1 Certo - Ltda - parc. 1/2 - doc. NF 9001', DESCRICAO FROM SIS.Lote WHERE ID_LOTE = @Lote;
INSERT @r SELECT N'motivo guardado, com de/para', N'Parceiro corrigido: de R1 Fornecedor Errado para R1 Certo - Ltda.|teste R1 motivo|S', CONCAT(MENSAGEM, N'|', MOTIVO, N'|', CASE WHEN ID_REFERENCIA = @Errado AND ID_USUARIO = @Geral THEN N'S' END) FROM SIS.Aviso_Confirmado WHERE TABELA = N'FIN.Lancamento' AND ID_REGISTRO = @L AND CODIGO_REGRA = 'CORRIGIR_PARCEIRO';
INSERT @r SELECT N'auditoria guardou a troca', N'S', CASE WHEN EXISTS (SELECT 1 FROM SIS.Auditoria WHERE TABELA = N'FIN.Lancamento' AND ID_REGISTRO = @L AND OPERACAO = 'A' AND CAMPO = N'ID_PESSOA' AND VALOR_DEPOIS = CONVERT(NVARCHAR(20), @Certo)) THEN N'S' ELSE N'N' END;

-- estorno depois da correção sai com o nome certo; volta ao antigo também troca o estorno
SELECT @Baixa = ID_BAIXA FROM FIN.Baixa WHERE ID_PARCELA = @P1;
INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Geral, @IdBaixa = @Baixa, @Motivo = N'teste R1', @DtEstorno = @Hoje;
INSERT @r SELECT N'estornar continua funcionando', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM END) FROM @e;
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @SemTipo, @Motivo = N'teste R1 de novo';
INSERT @r SELECT N'corrige de novo, inclusive as linhas do estorno', N'1|5|0', CONCAT(SUCESSO, N'|', (SELECT COUNT(*) FROM BANCO.Movimento WHERE ID_CONTA = @Conta AND HISTORICO LIKE N'%R1 Sem Tipo%'), N'|', (SELECT COUNT(*) FROM BANCO.Movimento WHERE ID_CONTA = @Conta AND HISTORICO LIKE N'%R1 Certo%')) FROM #C; TRUNCATE TABLE #C;
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO) VALUES ('P', @Empresa, @Errado, @Plano, @Hoje, @Mes, 10, N'R1 repetido', N'NF 9001');
UPDATE SIS.Parametro SET VALOR = N'BLOQUEIO' WHERE CHAVE = 'FIN_REGRA_DUPLIC_DOCUMENTO';
INSERT #C EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @Errado, @Motivo = N'teste R1 volta';
INSERT @r SELECT N'voltar ao parceiro de antes: documento repetido só avisa', N'1|S', CONCAT(SUCESSO, N'|', CASE WHEN AVISOS LIKE N'%DUPLIC_DOCUMENTO%"AVISO"%' THEN N'S' ELSE AVISOS END) FROM #C; TRUNCATE TABLE #C;
-- ficha do lançamento de ocorrência mensal (Obter v1.5)
DECLARE @Col NVARCHAR(MAX) = (SELECT STRING_AGG(CAST(QUOTENAME(name) + N' NVARCHAR(MAX)' AS NVARCHAR(MAX)), N',') WITHIN GROUP (ORDER BY column_ordinal)
                              FROM sys.dm_exec_describe_first_result_set(N'EXEC FIN.FIN_Lancamento_Obter @IdUsuario = 1, @IdLancamento = 1', NULL, 0));
CREATE TABLE #F (PODE_ALTERAR NVARCHAR(9), PODE_CANCELAR NVARCHAR(9), PODE_EXCLUIR NVARCHAR(9));
DECLARE @Sql NVARCHAR(MAX) = N'CREATE TABLE #O (' + @Col + N'); INSERT #O EXEC FIN.FIN_Lancamento_Obter @IdUsuario = @u, @IdLancamento = @i; INSERT #F SELECT PODE_ALTERAR, PODE_CANCELAR, PODE_EXCLUIR FROM #O;';
UPDATE FIN.Lancamento SET ORIGEM = 'RECORRENTE' WHERE ID_LANCAMENTO = @L3;
EXEC sp_executesql @Sql, N'@u INT, @i BIGINT', @u = @Geral, @i = @L3;
INSERT @r SELECT N'ocorrência mensal: altera e cancela na ficha, não exclui', N'1|1|0', CONCAT(PODE_ALTERAR, N'|', PODE_CANCELAR, N'|', PODE_EXCLUIR) FROM #F; TRUNCATE TABLE #F;
UPDATE FIN.Lancamento SET ORIGEM = 'VENDA' WHERE ID_LANCAMENTO = @L3;
EXEC sp_executesql @Sql, N'@u INT, @i BIGINT', @u = @Geral, @i = @L3;
INSERT @r SELECT N'outra rotina (venda): continua só consulta', N'0|0|0', CONCAT(PODE_ALTERAR, N'|', PODE_CANCELAR, N'|', PODE_EXCLUIR) FROM #F;
INSERT @r SELECT N'nenhum erro registrado pela rotina', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%Parceiro_Corrigir%' AND DT_ERRO > DATEADD(MINUTE, -2, SYSDATETIME());
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r SELECT N'nada do teste ficou', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM CAD.Pessoa WHERE NOME LIKE N'R1 %' AND NOME IN (N'R1 Fornecedor Errado', N'R1 Certo - Ltda', N'R1 Sem Tipo', N'R1 Inativo');

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = ISNULL(OBTIDO, N'(nulo)') THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r ORDER BY N;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = ISNULL(OBTIDO, N'(nulo)') THEN 0 ELSE 1 END) AS FALHAS FROM @r;
DROP TABLE IF EXISTS #C;
DROP TABLE IF EXISTS #F;
