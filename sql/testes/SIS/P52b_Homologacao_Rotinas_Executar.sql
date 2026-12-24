/*******************************************************************************
  Teste       : P52b - Executar agora e histórico das execuções na tela Rotinas automáticas (SIS-0005):
                SIS_Rotina_Executar_Agora, SIS_Rotina_Gravar v1.1, SIS_Rotina_Execucao_Listar v1.1
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem roda rotina: a execução de
                verdade (SIS_Rotina_Processar) está no teste 02d.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(1000), OBTIDO NVARCHAR(1000));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @e TABLE (ID_EXECUCAO BIGINT, CODIGO VARCHAR(40), NOME NVARCHAR(80), ORIGEM VARCHAR(10), SOLICITANTE NVARCHAR(100), SERVIDOR NVARCHAR(128), DT_INICIO DATETIME2(0),
                  DT_FIM DATETIME2(0), DURACAO_SEGUNDOS INT, RESULTADO VARCHAR(10), MENSAGEM NVARCHAR(1000));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Admin INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 1 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Login NVARCHAR(100) = SIS.fn_SIS_Usuario_Login(@Geral);
DECLARE @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0), @UltExec BIGINT = ISNULL((SELECT MAX(ID_EXECUCAO) FROM SIS.Rotina_Execucao), 0);
DECLARE @Id INT, @IdPresos INT;

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO = 'FIN';
UPDATE SIS.Rotina SET EM_EXECUCAO = 0, SOLICITADA_POR = N'', ATIVA = 1, FREQUENCIA = 'DIARIA', HORARIO = '03:10', PROXIMA_EXECUCAO = DATEADD(DAY, 1, SYSDATETIME()) WHERE CODIGO = 'LOG_LIMPEZA';
SELECT @Id = ID_ROTINA FROM SIS.Rotina WHERE CODIGO = 'LOG_LIMPEZA';
SELECT @IdPresos = ID_ROTINA FROM SIS.Rotina WHERE CODIGO = 'EMAIL_PRESOS';

-- pedido
INSERT @s EXEC SIS.SIS_Rotina_Executar_Agora @IdUsuario = @Geral, @Codigo = 'log_limpeza';
INSERT @r SELECT N'pedido: vence já, com quem pediu', N'1|S|' + @Login, CONCAT((SELECT SUCESSO FROM @s), '|', CASE WHEN PROXIMA_EXECUCAO <= SYSDATETIME() THEN 'S' ELSE 'N' END, '|', SOLICITADA_POR) FROM SIS.Rotina WHERE ID_ROTINA = @Id;
DELETE @s;

-- mudar a agenda com o pedido esperando: o pedido continua valendo
INSERT @s EXEC SIS.SIS_Rotina_Gravar @IdUsuario = @Geral, @Codigo = 'LOG_LIMPEZA', @Ativa = 1, @Frequencia = 'DIARIA', @Horario = '04:00';
INSERT @r SELECT N'mudar a agenda não perde o pedido', N'1|S|' + @Login + N'|04:00', CONCAT((SELECT SUCESSO FROM @s), '|', CASE WHEN PROXIMA_EXECUCAO <= SYSDATETIME() THEN 'S' ELSE 'N' END, '|', SOLICITADA_POR, '|', CONVERT(VARCHAR(5), HORARIO, 108)) FROM SIS.Rotina WHERE ID_ROTINA = @Id;
DELETE @s;

-- desligar cancela o pedido
INSERT @s EXEC SIS.SIS_Rotina_Gravar @IdUsuario = @Geral, @Codigo = 'LOG_LIMPEZA', @Ativa = 0, @Frequencia = 'DIARIA', @Horario = '04:00';
INSERT @r SELECT N'desligar cancela o pedido', N'1|SEM|', CONCAT((SELECT SUCESSO FROM @s), '|', CASE WHEN PROXIMA_EXECUCAO IS NULL THEN 'SEM' ELSE 'COM' END, '|', SOLICITADA_POR) FROM SIS.Rotina WHERE ID_ROTINA = @Id;
DELETE @s;

-- desligada também roda, uma vez
INSERT @s EXEC SIS.SIS_Rotina_Executar_Agora @IdUsuario = @Geral, @Codigo = 'LOG_LIMPEZA';
INSERT @r SELECT N'rotina desligada: pedido aceito e ela continua desligada', N'1|0|S', CONCAT((SELECT SUCESSO FROM @s), '|', ATIVA, '|', CASE WHEN PROXIMA_EXECUCAO <= SYSDATETIME() THEN 'S' ELSE 'N' END) FROM SIS.Rotina WHERE ID_ROTINA = @Id;
DELETE @s;

-- rodando agora: desligar não mexe em quem pediu (o processador fecha)
UPDATE SIS.Rotina SET EM_EXECUCAO = 1, ATIVA = 1 WHERE ID_ROTINA = @Id;
INSERT @s EXEC SIS.SIS_Rotina_Executar_Agora @IdUsuario = @Geral, @Codigo = 'LOG_LIMPEZA';
INSERT @r SELECT N'já rodando: recusa', N'0|já está em execução', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%já está em execução%' THEN N'já está em execução' ELSE MENSAGEM END) FROM @s;
DELETE @s;
INSERT @s EXEC SIS.SIS_Rotina_Gravar @IdUsuario = @Geral, @Codigo = 'LOG_LIMPEZA', @Ativa = 0, @Frequencia = 'DIARIA', @Horario = '04:00';
INSERT @r SELECT N'desligar com a rotina rodando não apaga quem pediu', N'0|1|' + @Login, CONCAT(ATIVA, '|', EM_EXECUCAO, '|', SOLICITADA_POR) FROM SIS.Rotina WHERE ID_ROTINA = @Id;
DELETE @s;
UPDATE SIS.Rotina SET EM_EXECUCAO = 0, SOLICITADA_POR = N'' WHERE ID_ROTINA = @Id;

-- recusas
UPDATE SIS.Modulo SET HABILITADO = 0 WHERE CODIGO = 'FIN';
INSERT @s EXEC SIS.SIS_Rotina_Executar_Agora @IdUsuario = @Geral, @Codigo = 'OCORRENCIA_GERAR';
INSERT @r SELECT N'módulo fora de uso: recusa', N'0', CAST(SUCESSO AS NVARCHAR(1)) FROM @s; DELETE @s;
INSERT @s EXEC SIS.SIS_Rotina_Executar_Agora @IdUsuario = @Geral, @Codigo = 'NAO_EXISTE';
INSERT @r SELECT N'rotina que não existe: recusa', N'0|Rotina não encontrada.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @s; DELETE @s;
INSERT @s EXEC SIS.SIS_Rotina_Executar_Agora @IdUsuario = @Admin, @Codigo = 'LOG_LIMPEZA';
INSERT @r SELECT N'administrador (nível 1): recusa e nada pedido', N'0|', CONCAT(SUCESSO, '|', (SELECT SOLICITADA_POR FROM SIS.Rotina WHERE ID_ROTINA = @Id)) FROM @s; DELETE @s;

-- histórico
INSERT INTO SIS.Rotina_Execucao (ID_ROTINA, ORIGEM, SOLICITANTE, SERVIDOR, DT_INICIO, DT_FIM, RESULTADO, MENSAGEM) VALUES
 (@Id, 'AGENDA', N'', N'HML', DATEADD(MINUTE, -30, SYSDATETIME()), DATEADD(SECOND, 95, DATEADD(MINUTE, -30, SYSDATETIME())), 'ERRO', N'Erro inventado'),
 (@Id, 'MANUAL', @Login, N'HML', DATEADD(MINUTE, -20, SYSDATETIME()), DATEADD(MINUTE, -20, SYSDATETIME()), 'OK', N''),
 (@IdPresos, 'AGENDA', N'', N'HML', DATEADD(MINUTE, -10, SYSDATETIME()), DATEADD(MINUTE, -10, SYSDATETIME()), 'OK', N'');
INSERT @e EXEC SIS.SIS_Rotina_Execucao_Listar @IdUsuario = @Geral, @Codigo = 'LOG_LIMPEZA', @MaxLinhas = 2;
INSERT @r SELECT N'de uma rotina, a mais nova primeiro', N'MANUAL OK; AGENDA ERRO', STRING_AGG(CONCAT(ORIGEM, ' ', RESULTADO), '; ') WITHIN GROUP (ORDER BY ID_EXECUCAO DESC) FROM @e;
INSERT @r SELECT N'duração e motivo do erro', N'95|Erro inventado', CONCAT(DURACAO_SEGUNDOS, '|', MENSAGEM) FROM @e WHERE RESULTADO = 'ERRO';
DELETE @e;
INSERT @e EXEC SIS.SIS_Rotina_Execucao_Listar @IdUsuario = @Geral, @MaxLinhas = 3;
INSERT @r SELECT N'todas as rotinas', N'3|2', CONCAT(COUNT(*), '|', COUNT(DISTINCT CODIGO)) FROM @e WHERE ID_EXECUCAO > @UltExec;
DELETE @e;
INSERT @e EXEC SIS.SIS_Rotina_Execucao_Listar @IdUsuario = @Geral, @MaxLinhas = 1, @SoErro = 1;
INSERT @r SELECT N'só erro: o limite conta só as que deram erro', N'LOG_LIMPEZA|ERRO|Erro inventado', CONCAT(MAX(CODIGO), '|', MAX(RESULTADO), '|', MAX(MENSAGEM)) FROM @e;
DELETE @e;
BEGIN TRY INSERT @e EXEC SIS.SIS_Rotina_Execucao_Listar @IdUsuario = @Admin; INSERT @r VALUES (N'administrador (nível 1) não vê o histórico', N'recusa', N'mostrou'); END TRY
BEGIN CATCH INSERT @r VALUES (N'administrador (nível 1) não vê o histórico', N'recusa', CASE WHEN ERROR_MESSAGE() LIKE N'%não tem permissão%' THEN N'recusa' ELSE ERROR_MESSAGE() END); END CATCH;
IF XACT_STATE() <> 0 ROLLBACK;

INSERT @r SELECT N'nenhum erro registrado', N'0', CAST((SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND ROTINA LIKE N'%SIS_Rotina%') AS NVARCHAR(5));
INSERT @r SELECT N'nada ficou gravado', N'0', CAST((SELECT COUNT(*) FROM SIS.Rotina_Execucao WHERE SERVIDOR = N'HML') AS NVARCHAR(5));
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
