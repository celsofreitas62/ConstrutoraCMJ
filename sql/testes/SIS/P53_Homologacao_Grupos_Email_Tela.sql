/*******************************************************************************
  Teste       : P53 - tela Grupos de e-mail (SIS-0012): SIS_Grupo_Email_Listar v1.1, SIS_Grupo_Email_Gravar v1.1
                e o histórico com os endereços
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem manda e-mail.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(1000), OBTIDO NVARCHAR(1000));
DECLARE @l TABLE (ID_GRUPO_EMAIL INT, CODIGO VARCHAR(30), NOME NVARCHAR(80), DESCRICAO NVARCHAR(400), ATIVO BIT, QTD_DESTINATARIOS INT, DESTINATARIOS NVARCHAR(MAX),
                  DT_ALTERACAO DATETIME2(0), USUARIO_ALTERACAO NVARCHAR(100), USADO_EM NVARCHAR(4000), USO_PARAMETROS VARCHAR(2000));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @h TABLE (ID_AUDITORIA BIGINT, DT_OPERACAO DATETIME2(3), TABELA NVARCHAR(256), ID_REGISTRO BIGINT, PRINCIPAL BIT, OPERACAO CHAR(1), OPERACAO_NOME NVARCHAR(20), CAMPO NVARCHAR(256),
                  VALOR_ANTES NVARCHAR(4000), VALOR_DEPOIS NVARCHAR(4000), USUARIO NVARCHAR(256), ESTACAO NVARCHAR(256), ORIGEM NVARCHAR(400), ID_LOTE BIGINT, TRANSACAO BIGINT, DESCRICAO NVARCHAR(200));
DECLARE @Admin INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 1 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @G INT, @Longo NVARCHAR(400) = REPLICATE(N'a', 300) + N'@exemplo.com.br', @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);

INSERT @r SELECT N'há administrador (nível 1)', N'S', CASE WHEN @Admin IS NULL THEN N'N' ELSE N'S' END;
INSERT @r SELECT N'todo parâmetro *_GRUPO tem um e-mail que o cita (a tela mostra o nome)', N'',
       ISNULL((SELECT STRING_AGG(p.CHAVE, ',') FROM SIS.Parametro p WHERE p.CHAVE LIKE '%[_]GRUPO'
               AND NOT EXISTS (SELECT 1 FROM SIS.Email_Tipo_Dica t WHERE t.TIPO <> '*' AND (CHARINDEX(p.CHAVE, t.PARAMETROS) > 0 OR CHARINDEX(p.CHAVE, t.DICAS) > 0))), N'');
INSERT @r SELECT N'todo parâmetro *_GRUPO está no quadro da ajuda (SIS-0012)', N'',
       ISNULL((SELECT STRING_AGG(p.CHAVE, ',') FROM SIS.Parametro p WHERE p.CHAVE LIKE '%[_]GRUPO'
               AND NOT EXISTS (SELECT 1 FROM SIS.Tela_Parametro t WHERE t.CODIGO_CURTO = 'SIS-0012' AND t.ID_PARAMETRO = p.ID_PARAMETRO)), N'');

BEGIN TRAN;
INSERT @s EXEC SIS.SIS_Grupo_Email_Gravar @IdUsuario = @Admin, @Codigo = 'HML_P53', @Nome = N'Teste P53', @Ativo = 1, @Destinatarios = N'B@exemplo.com.br;a@exemplo.com.br';
SELECT @G = ID FROM @s;
INSERT @r SELECT N'o administrador (nível 1) inclui', N'1', CAST(SUCESSO AS NVARCHAR(1)) FROM @s; DELETE @s;
UPDATE SIS.Parametro SET VALOR = N'HML_P53' WHERE CHAVE IN ('SAUDE_DIARIA_GRUPO', 'FIN_LIVRO_ENTREGA_GRUPO');
UPDATE SIS.Comunicado SET ATIVO = 0;
UPDATE TOP (1) SIS.Comunicado SET ATIVO = 1, ID_GRUPO_EMAIL_APROVACAO = @G, TITULO = N'Comunicado P53';
INSERT @l EXEC SIS.SIS_Grupo_Email_Listar @IdUsuario = @Admin;
INSERT @r SELECT N'uma linha por grupo', CAST((SELECT COUNT(*) FROM SIS.Grupo_Email) AS NVARCHAR(5)), CAST((SELECT COUNT(*) FROM @l) AS NVARCHAR(5));
INSERT @r SELECT N'endereços e parâmetros', N'2|a@exemplo.com.br; b@exemplo.com.br|FIN_LIVRO_ENTREGA_GRUPO SAUDE_DIARIA_GRUPO', CONCAT(QTD_DESTINATARIOS, '|', DESTINATARIOS, '|', USO_PARAMETROS) FROM @l WHERE CODIGO = 'HML_P53';
INSERT @r SELECT N'usado em: os dois e-mails e o comunicado, um por linha', N'S3',
       CASE WHEN USADO_EM LIKE N'%Comunicado P53 (prévia para aprovar)%' AND CHARINDEX((SELECT NOME FROM SIS.Email_Tipo_Dica WHERE TIPO = 'SAUDE_DIARIA'), USADO_EM) > 0 THEN N'S' ELSE N'N' END
       + CAST(LEN(USADO_EM) - LEN(REPLACE(USADO_EM, NCHAR(10), N'')) + 1 AS NVARCHAR(5)) FROM @l WHERE CODIGO = 'HML_P53';

INSERT @s EXEC SIS.SIS_Grupo_Email_Gravar @IdUsuario = @Admin, @IdGrupoEmail = @G, @Codigo = 'HML_P53', @Nome = N'Teste P53', @Ativo = 1, @Destinatarios = N' ; ';
INSERT @r SELECT N'grupo ativo não fica sem endereço', N'0|S|2', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%ao menos um endereço%' THEN 'S' ELSE MENSAGEM END, '|', (SELECT COUNT(*) FROM SIS.Grupo_Email_Destinatario WHERE ID_GRUPO_EMAIL = @G)) FROM @s; DELETE @s;
INSERT @s EXEC SIS.SIS_Grupo_Email_Gravar @IdUsuario = @Admin, @IdGrupoEmail = @G, @Codigo = 'HML_P53', @Nome = N'Teste P53', @Ativo = 1, @Destinatarios = @Longo;
INSERT @r SELECT N'endereço comprido demais: recusa, sem erro técnico', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%comprido demais%' THEN 'S' ELSE MENSAGEM END) FROM @s; DELETE @s;
INSERT @s EXEC SIS.SIS_Grupo_Email_Gravar @IdUsuario = @Admin, @IdGrupoEmail = @G, @Codigo = 'HML_P53', @Nome = N'Teste P53', @Ativo = 1, @Destinatarios = N'a@exemplo.com.br;c@exemplo.com.br';
INSERT @r SELECT N'trocar um endereço', N'1|a@exemplo.com.br; c@exemplo.com.br', CONCAT(SUCESSO, '|', SIS.fn_SIS_Emails_Do_Grupo('HML_P53')) FROM @s; DELETE @s;
INSERT @s EXEC SIS.SIS_Grupo_Email_Gravar @IdUsuario = @Admin, @IdGrupoEmail = @G, @Codigo = 'HML_P53', @Nome = N'Teste P53', @Ativo = 0, @Destinatarios = N'a@exemplo.com.br;c@exemplo.com.br';
INSERT @r SELECT N'desativado: ninguém recebe, endereços guardados', N'1||2', CONCAT(SUCESSO, '|', SIS.fn_SIS_Emails_Do_Grupo('HML_P53'), '|', (SELECT COUNT(*) FROM SIS.Grupo_Email_Destinatario WHERE ID_GRUPO_EMAIL = @G)) FROM @s; DELETE @s;

INSERT @h EXEC SIS.SIS_Historico_Listar @IdUsuario = @Admin, @Item = 'SIS_GRUPO_EMAIL', @Tabela = N'SIS.Grupo_Email', @IdRegistro = @G;
INSERT @r SELECT N'histórico: endereço que saiu, que entrou e a situação', N'111',
       CONCAT((SELECT COUNT(*) FROM @h WHERE OPERACAO = 'E' AND VALOR_ANTES LIKE N'%b@exemplo.com.br%'), (SELECT COUNT(*) FROM @h WHERE OPERACAO = 'I' AND VALOR_DEPOIS LIKE N'%c@exemplo.com.br%'),
              (SELECT COUNT(*) FROM @h WHERE OPERACAO = 'A' AND CAMPO = N'ATIVO' AND PRINCIPAL = 1));
IF XACT_STATE() <> 0 ROLLBACK;

INSERT @r SELECT N'nenhum erro registrado', N'0', CAST((SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND (ROTINA LIKE N'%Grupo_Email%' OR ROTINA LIKE N'%SIS_Historico%')) AS NVARCHAR(5));
INSERT @r SELECT N'nada ficou gravado', N'0', CAST((SELECT COUNT(*) FROM SIS.Grupo_Email WHERE CODIGO = 'HML_P53') AS NVARCHAR(5));
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
