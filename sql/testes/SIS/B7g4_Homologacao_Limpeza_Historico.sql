/*******************************************************************************
  Teste       : B7g4 - limpeza do histórico das execuções das rotinas (SIS_Log_Limpar_Processar v1.1)
                e parâmetro nº 219 (ROTINA_HISTORICO_DIAS)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(400));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD_EXCLUIDA INT);
DECLARE @Id INT = (SELECT ID_ROTINA FROM SIS.Rotina WHERE CODIGO = 'LOG_LIMPEZA'), @Antes INT, @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);

INSERT @r SELECT N'parâmetro nº 219, de fábrica 90, alterável pelo administrador', N'219|90|1', CONCAT(NUMERO, '|', VALOR_PADRAO, '|', EDITAVEL_ADMIN) FROM SIS.Parametro WHERE CHAVE = 'ROTINA_HISTORICO_DIAS';
INSERT @r SELECT N'a rotina diz que limpa também o histórico', N'S', CASE WHEN NOME LIKE N'%histórico%' AND DESCRICAO LIKE N'%ROTINA[_]HISTORICO[_]DIAS%' THEN 'S' ELSE 'N' END FROM SIS.Rotina WHERE ID_ROTINA = @Id;
INSERT @r SELECT N'a tela Rotinas automáticas mostra o parâmetro', N'1', CONVERT(NVARCHAR(5), COUNT(*)) FROM SIS.Tela_Parametro t JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO WHERE t.CODIGO_CURTO = 'SIS-0005' AND p.CHAVE = 'ROTINA_HISTORICO_DIAS';

BEGIN TRAN;
UPDATE SIS.Parametro SET VALOR = N'90' WHERE CHAVE IN ('ROTINA_HISTORICO_DIAS', 'LOG_PASSO_DIAS_RETENCAO');
INSERT @s EXEC SIS.SIS_Log_Limpar_Processar; DELETE @s;   -- começa sem nada antigo
SELECT @Antes = COUNT(*) FROM SIS.Rotina_Execucao;
INSERT INTO SIS.Rotina_Execucao (ID_ROTINA, ORIGEM, SERVIDOR, DT_INICIO, DT_FIM, RESULTADO, MENSAGEM) VALUES
 (@Id, 'AGENDA', N'HMLG4', DATEADD(DAY, -91, SYSDATETIME()), DATEADD(DAY, -91, SYSDATETIME()), 'OK',         N'velha'),
 (@Id, 'AGENDA', N'HMLG4', DATEADD(DAY, -91, SYSDATETIME()), DATEADD(DAY, -91, SYSDATETIME()), 'ERRO',       N'velha com erro'),
 (@Id, 'AGENDA', N'HMLG4', DATEADD(DAY, -91, SYSDATETIME()), NULL,                             'EXECUTANDO', N'rodando'),
 (@Id, 'AGENDA', N'HMLG4', DATEADD(DAY, -89, SYSDATETIME()), DATEADD(DAY, -89, SYSDATETIME()), 'OK',         N'89 dias'),
 (@Id, 'AGENDA', N'HMLG4', DATEADD(DAY, -5, SYSDATETIME()),  DATEADD(DAY, -5, SYSDATETIME()),  'OK',         N'5 dias');

INSERT @s EXEC SIS.SIS_Log_Limpar_Processar;
INSERT @r SELECT N'90 dias: saem as duas antigas; a que está rodando e as novas ficam', N'1|2|5 dias,89 dias,rodando', CONCAT((SELECT CONVERT(INT, SUCESSO) FROM @s), '|', (SELECT QTD_EXCLUIDA FROM @s), '|', STRING_AGG(MENSAGEM, ',') WITHIN GROUP (ORDER BY MENSAGEM)) FROM SIS.Rotina_Execucao WHERE SERVIDOR = N'HMLG4';
INSERT @r SELECT N'a mensagem conta os dois', N'S', CASE WHEN MENSAGEM LIKE N'Log de passos: 0 linha(s)%Histórico das rotinas: 2 execução(ões) com mais de 90 dias%' THEN 'S' ELSE MENSAGEM END FROM @s; DELETE @s;
INSERT @r SELECT N'o resto do histórico não mudou', N'0', CONVERT(NVARCHAR(10), @Antes - COUNT(*)) FROM SIS.Rotina_Execucao WHERE SERVIDOR <> N'HMLG4';

UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'ROTINA_HISTORICO_DIAS';
INSERT @s EXEC SIS.SIS_Log_Limpar_Processar;
INSERT @r SELECT N'menos de 7 vale 7: sai a de 89 dias, a de 5 fica', N'5 dias,rodando', STRING_AGG(MENSAGEM, ',') WITHIN GROUP (ORDER BY MENSAGEM) FROM SIS.Rotina_Execucao WHERE SERVIDOR = N'HMLG4';
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

INSERT @r SELECT N'nenhum erro registrado e nada ficou gravado', N'0|0', CONCAT((SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND ROTINA LIKE N'%SIS_Log_Limpar%'), '|', (SELECT COUNT(*) FROM SIS.Rotina_Execucao WHERE SERVIDOR = N'HMLG4'));
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
