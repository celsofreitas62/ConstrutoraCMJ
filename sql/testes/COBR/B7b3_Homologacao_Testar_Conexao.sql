/*******************************************************************************
  Teste       : B7b3 - Testar conexão com o Sicredi: conta, ambiente e permissão
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem fala com o banco.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(1000), OBTIDO NVARCHAR(1000));
DECLARE @k TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, AMBIENTE VARCHAR(10), COOPERATIVA CHAR(4), POSTO CHAR(2), BENEFICIARIO CHAR(5));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0), @E INT, @K1 INT, @V INT;

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO = 'COBR_CONVENIO';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa B7b3 Ltda', '11222333000181'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) SELECT @E, N'Sicredi B7b3', 'CORRENTE', ID_BANCO, '12345', '6' FROM BANCO.Banco WHERE CODIGO = '748'; SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO) VALUES (@K1, '0999', '01', '02345'); SET @V = SCOPE_IDENTITY();

INSERT @k EXEC COBR.COBR_Convenio_Conexao_Obter @IdUsuario = @Geral, @IdConvenio = @V, @Ambiente = 'SIMULADOR';
INSERT @r SELECT N'conta com os zeros à esquerda, também com o convênio desligado', N'1|SIMULADOR|0999|01|02345', CONCAT(SUCESSO, '|', AMBIENTE, '|', COOPERATIVA, '|', POSTO, '|', BENEFICIARIO) FROM @k; DELETE @k;
INSERT @k EXEC COBR.COBR_Convenio_Conexao_Obter @IdUsuario = @Geral, @IdConvenio = @V, @Ambiente = 'PRODUCAO';
INSERT @r SELECT N'fora do banco SISTEMACMJ, produção é recusada', N'0|Este sistema não pode usar esse ambiente do Sicredi.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @k; DELETE @k;
INSERT @k EXEC COBR.COBR_Convenio_Conexao_Obter @IdUsuario = @Geral, @IdConvenio = @V, @Ambiente = 'TESTE';
INSERT @r SELECT N'fora do banco SISTEMACMJ, os testes do banco também', N'0|Este sistema não pode usar esse ambiente do Sicredi.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @k; DELETE @k;
INSERT @k EXEC COBR.COBR_Convenio_Conexao_Obter @IdUsuario = @Geral, @IdConvenio = @V, @Ambiente = NULL;
INSERT @r SELECT N'sem ambiente: recusa', N'0', CONCAT(SUCESSO, '') FROM @k; DELETE @k;
INSERT @k EXEC COBR.COBR_Convenio_Conexao_Obter @IdUsuario = @Geral, @IdConvenio = -1, @Ambiente = 'SIMULADOR';
INSERT @r SELECT N'convênio que não existe', N'0|Convênio não encontrado.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @k; DELETE @k;
INSERT @k EXEC COBR.COBR_Convenio_Conexao_Obter @IdUsuario = -1, @IdConvenio = @V, @Ambiente = 'SIMULADOR';
INSERT @r SELECT N'sem permissão: recusa e não devolve a conta', N'0|S|', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%não tem permissão%' THEN 'S' ELSE MENSAGEM END, '|', BENEFICIARIO) FROM @k; DELETE @k;

-- a lista traz os ambientes (conferido pela definição do resultado e pela regra)
INSERT @r SELECT N'a lista dos convênios traz API_AMBIENTES', N'1', CONVERT(VARCHAR(5), COUNT(*)) FROM sys.dm_exec_describe_first_result_set_for_object(OBJECT_ID('COBR.COBR_Convenio_Listar'), 0) WHERE name = 'API_AMBIENTES';
INSERT @r SELECT N'nenhum erro técnico registrado', N'0', CONVERT(VARCHAR(5), COUNT(*)) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND ROTINA LIKE N'%Conexao%';
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
