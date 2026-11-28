/*******************************************************************************
  Teste       : P28b - ambiente de teste (parâmetros AMBIENTE*, e-mails desviados com aviso)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 28/11/2026 (v1.0; v1.1 com as dicas de configuração, P28b2). Roda no SISTEMACMJ_LOCAL e no banco do MASTER.
  Observação  : não muda nada (tudo desfeito com ROLLBACK). Endereços fictícios.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @Id BIGINT, @Local BIT = CASE WHEN DB_NAME() LIKE N'%[_]LOCAL' THEN 1 ELSE 0 END;
DECLARE @Corpo NVARCHAR(MAX) = N'<html><body style="margin:0"><p>oi</p></body></html>';

INSERT @r SELECT N'parâmetros do ambiente existem', N'3', CAST((SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE IN ('AMBIENTE', 'AMBIENTE_TESTE_EMAILS', 'AMBIENTE_TESTE_DICAS')) AS NVARCHAR(5));
INSERT @r SELECT N'AMBIENTE e AMBIENTE_TESTE_EMAILS só o instalador muda', N'0|0',
       (SELECT CAST(MAX(CASE WHEN CHAVE = 'AMBIENTE' THEN CAST(EDITAVEL_ADMIN AS INT) END) AS NVARCHAR(2)) + N'|' + CAST(MAX(CASE WHEN CHAVE = 'AMBIENTE_TESTE_EMAILS' THEN CAST(EDITAVEL_ADMIN AS INT) END) AS NVARCHAR(2)) FROM SIS.Parametro);
INSERT @r SELECT N'padrão de fábrica do AMBIENTE', N'PRODUCAO', (SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'AMBIENTE');

BEGIN TRAN;
UPDATE SIS.Parametro SET VALOR = N'ensaio@exemplo.com.br' WHERE CHAVE = 'EMAIL_TESTE';
UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'EMAIL_LOCAL_LIBERADOS';

-- 1) TESTE com lista: só os válidos, sem repetir, na ordem
UPDATE SIS.Parametro SET VALOR = N'TESTE' WHERE CHAVE = 'AMBIENTE';
UPDATE SIS.Parametro SET VALOR = N't1@exemplo.com.br; invalido; t2@exemplo.com.br, t1@exemplo.com.br' WHERE CHAVE = 'AMBIENTE_TESTE_EMAILS';
EXEC SIS.SIS_Email_Enfileirar @Para = N'cliente@exemplo.com.br', @Cc = N'outro@exemplo.com.br', @Assunto = N'Aviso', @CorpoHTML = @Corpo,
     @Tipo = 'COMUNICADO', @Origem = N'teste P28b', @Grupo = 'VERSAO_AVISO', @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'TESTE: vai só para a lista de teste', N't1@exemplo.com.br; t2@exemplo.com.br|||1', (SELECT PARA + N'|' + CC + N'|' + CCO + N'|' + CAST(CAST(MODO_TESTE AS INT) AS NVARCHAR(1)) FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'TESTE: assunto com [TESTE]', N'[TESTE] Aviso', (SELECT ASSUNTO FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'TESTE: para quem iria guardado', N'cliente@exemplo.com.br | cc: outro@exemplo.com.br', (SELECT PARA_ORIGINAL FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'aviso logo depois do <body>', N'S', (SELECT CASE WHEN CORPO_HTML LIKE N'<html><body style="margin:0"><div%E-MAIL DE TESTE%cliente@exemplo.com.br%</div><p>oi</p></body></html>' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'aviso fala do ambiente de teste e do grupo', N'S', (SELECT CASE WHEN CORPO_HTML LIKE N'%ambiente de teste%grupo de e-mail: VERSAO_AVISO%' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);

-- 1b) Dicas de configuração (P28b2)
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'AMBIENTE_TESTE_DICAS';
EXEC SIS.SIS_Email_Enfileirar @Para = N'cliente@exemplo.com.br', @Assunto = N'Lixeira', @CorpoHTML = N'<p>x</p>', @Tipo = 'LIXEIRA_AVISO', @Origem = N'teste P28b', @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'dicas do tipo e as de todos, nessa ordem', N'S', (SELECT CASE WHEN CORPO_HTML LIKE N'%Dicas: o que pode ser configurado%LIXEIRA[_]AVISO[_]GRUPO%LIXEIRA[_]AVISO[_]DIAS%SISTEMA[_]NOME%E-mails enviados%' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'dicas de outro tipo não entram', N'N', (SELECT CASE WHEN CORPO_HTML LIKE N'%VERSAO[_]AVISO[_]GRUPO%' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
EXEC SIS.SIS_Email_Enfileirar @Para = N'cliente@exemplo.com.br', @Assunto = N'Sem tipo cadastrado', @CorpoHTML = N'<p>x</p>', @Tipo = 'HML_SEM_DICA', @Origem = N'teste P28b', @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'tipo sem dica própria: só as de todos', N'S', (SELECT CASE WHEN CORPO_HTML LIKE N'%Dicas:%SISTEMA[_]NOME%' AND CORPO_HTML NOT LIKE N'%LIXEIRA[_]AVISO[_]GRUPO%' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'AMBIENTE_TESTE_DICAS';
EXEC SIS.SIS_Email_Enfileirar @Para = N'cliente@exemplo.com.br', @Assunto = N'Sem dicas', @CorpoHTML = N'<p>x</p>', @Tipo = 'LIXEIRA_AVISO', @Origem = N'teste P28b', @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'AMBIENTE_TESTE_DICAS = N: só o aviso, sem dicas', N'S|N', (SELECT CASE WHEN CORPO_HTML LIKE N'%E-MAIL DE TESTE%' THEN N'S' ELSE N'N' END + N'|' + CASE WHEN CORPO_HTML LIKE N'%Dicas:%' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'AMBIENTE_TESTE_DICAS';
INSERT @r SELECT N'dicas cadastradas (todos + 6 tipos)', N'7', CAST((SELECT COUNT(*) FROM SIS.Email_Tipo_Dica WHERE TIPO IN ('*', 'ALERTA', 'ALERTA_EMAIL', 'NOTA_VERSAO', 'LIXEIRA_AVISO', 'COMUNICADO', 'COMUNICADO_PREVIA')) AS NVARCHAR(5));

-- 2) TESTE ignora EMAIL_LOCAL_LIBERADOS
UPDATE SIS.Parametro SET VALOR = N'COMUNICADO' WHERE CHAVE = 'EMAIL_LOCAL_LIBERADOS';
EXEC SIS.SIS_Email_Enfileirar @Para = N'cliente@exemplo.com.br', @Assunto = N'Liberado?', @CorpoHTML = N'<p>x</p>', @Tipo = 'COMUNICADO', @Origem = N'teste P28b', @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'TESTE: tipo liberado continua desviado', N'1|t1@exemplo.com.br; t2@exemplo.com.br', (SELECT CAST(CAST(MODO_TESTE AS INT) AS NVARCHAR(1)) + N'|' + PARA FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'corpo sem <body>: aviso no começo', N'S', (SELECT CASE WHEN CORPO_HTML LIKE N'<div%</div><p>x</p>' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);

-- 3) TESTE com lista vazia: vale o EMAIL_TESTE
UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'AMBIENTE_TESTE_EMAILS';
EXEC SIS.SIS_Email_Enfileirar @Para = N'cliente@exemplo.com.br', @Assunto = N'Vazia', @CorpoHTML = N'<p>x</p>', @Tipo = 'TESTE', @Origem = N'teste P28b', @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'TESTE com lista vazia usa EMAIL_TESTE', N'ensaio@exemplo.com.br', (SELECT PARA FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);

-- 4) TESTE com lista só de inválidos: não enfileira
UPDATE SIS.Parametro SET VALOR = N'invalido; outro invalido' WHERE CHAVE = 'AMBIENTE_TESTE_EMAILS';
EXEC SIS.SIS_Email_Enfileirar @Para = N'cliente@exemplo.com.br', @Assunto = N'Inválida', @CorpoHTML = N'<p>x</p>', @Tipo = 'TESTE', @Origem = N'teste P28b', @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'TESTE com lista inválida não enfileira', N'NULL', ISNULL(CAST(@Id AS NVARCHAR(20)), N'NULL');

-- 5) PRODUCAO: no _LOCAL continua o desvio antigo (com o tipo liberado saindo de verdade); no banco normal sai de verdade
UPDATE SIS.Parametro SET VALOR = N'PRODUCAO' WHERE CHAVE = 'AMBIENTE';
EXEC SIS.SIS_Email_Enfileirar @Para = N'cliente@exemplo.com.br', @Assunto = N'Produção', @CorpoHTML = N'<p>x</p>', @Tipo = 'COMUNICADO', @Origem = N'teste P28b', @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'PRODUCAO + tipo liberado: sai de verdade, sem aviso', N'0|cliente@exemplo.com.br|<p>x</p>', (SELECT CAST(CAST(MODO_TESTE AS INT) AS NVARCHAR(1)) + N'|' + PARA + N'|' + CORPO_HTML FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
EXEC SIS.SIS_Email_Enfileirar @Para = N'cliente@exemplo.com.br', @Assunto = N'Produção 2', @CorpoHTML = N'<p>x</p>', @Tipo = 'TESTE', @Origem = N'teste P28b', @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'PRODUCAO: sem dicas no aviso', N'N', (SELECT CASE WHEN CORPO_HTML LIKE N'%Dicas:%' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'PRODUCAO: _LOCAL desvia para EMAIL_TESTE com aviso; banco normal não', CASE WHEN @Local = 1 THEN N'1|ensaio@exemplo.com.br|S' ELSE N'0|cliente@exemplo.com.br|N' END,
       (SELECT CAST(CAST(MODO_TESTE AS INT) AS NVARCHAR(1)) + N'|' + PARA + N'|' + CASE WHEN CORPO_HTML LIKE N'%E-MAIL DE TESTE%banco de desenvolvimento%' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0', CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE ORIGEM = N'teste P28b') AS NVARCHAR(5));
INSERT @r SELECT N'AMBIENTE continua como estava', N'S', CASE WHEN (SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'AMBIENTE') IN (N'PRODUCAO', N'TESTE') THEN N'S' ELSE N'N' END;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
