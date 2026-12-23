/*******************************************************************************
  Teste       : P50b-2b - número dos parâmetros no rodapé dos e-mails internos
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 21/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(300), OBTIDO NVARCHAR(400));
DECLARE @Id BIGINT, @Corpo NVARCHAR(MAX), @Html NVARCHAR(MAX);
DECLARE @nGrupo NVARCHAR(10) = (SELECT CAST(NUMERO AS NVARCHAR(10)) FROM SIS.Parametro WHERE CHAVE = 'BANCO_SALDO_INICIAL_AVISO_GRUPO');
DECLARE @nHoras NVARCHAR(10) = (SELECT CAST(NUMERO AS NVARCHAR(10)) FROM SIS.Parametro WHERE CHAVE = 'BACKUP_HORAS_ALERTA_COMPLETO');

INSERT @r SELECT N'function: vazio, NULL e chave inexistente', N'||', CONCAT(SIS.fn_SIS_Email_Rodape_Parametros(''), N'|', SIS.fn_SIS_Email_Rodape_Parametros(NULL), N'|', SIS.fn_SIS_Email_Rodape_Parametros('NAO_EXISTE'));
INSERT @r SELECT N'function: um só, no singular', N'S', CASE WHEN SIS.fn_SIS_Email_Rodape_Parametros('BANCO_SALDO_INICIAL_AVISO_GRUPO') LIKE N'%no parâmetro nº ' + @nGrupo + N' (%' THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'function: vários, no plural', N'S', CASE WHEN SIS.fn_SIS_Email_Rodape_Parametros('LIXEIRA_AVISO_GRUPO LIXEIRA_AVISO_DIAS') LIKE N'%nos parâmetros nº %, nº %' THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'carga: toda chave dos tipos existe com número', N'0', CAST(COUNT(*) AS NVARCHAR(10))
FROM SIS.Email_Tipo_Dica d CROSS APPLY STRING_SPLIT(d.PARAMETROS, ' ') s
WHERE s.value <> '' AND NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = s.value AND p.NUMERO > 0);
INSERT @r SELECT N'carga: tipos com parâmetros; os de fora sem nenhum', N'11|0', CONCAT(SUM(CASE WHEN PARAMETROS <> '' THEN 1 ELSE 0 END), N'|', SUM(CASE WHEN TIPO IN ('COMUNICADO', 'LIVRO_CAIXA') AND PARAMETROS <> '' THEN 1 ELSE 0 END)) FROM SIS.Email_Tipo_Dica;

BEGIN TRAN;
SET @Html = SIS.fn_SIS_Email_HTML(N'T', 'INFO', N'<p>x</p>', N'r', 'G', 0);
EXEC SIS.SIS_Email_Enfileirar @Para = N'x@y.com', @Assunto = N'Teste P50b2b', @CorpoHTML = @Html, @Tipo = 'SALDO_INICIAL', @Origem = N'P50b2b', @IdEmail = @Id OUTPUT;
SET @Corpo = (SELECT CORPO_HTML FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'interno: número no rodapé, sem a marca', N'S|N', CASE WHEN @Corpo LIKE N'%Configurável no parâmetro nº ' + @nGrupo + N' (%' THEN N'S' ELSE N'N' END + N'|' + CASE WHEN @Corpo LIKE N'%<!--PARAMETROS%' THEN N'S' ELSE N'N' END;

EXEC SIS.SIS_Email_Enfileirar @Para = N'x@y.com', @Assunto = N'Teste P50b2b', @CorpoHTML = @Html, @Tipo = 'ALERTA', @Origem = N'P50b2b', @Parametros = 'EMAIL_ADMIN_ALERTA BACKUP_HORAS_ALERTA_COMPLETO', @IdEmail = @Id OUTPUT;
SET @Corpo = (SELECT CORPO_HTML FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'lista mandada por quem chama vale no lugar da do tipo', N'S', CASE WHEN @Corpo LIKE N'%nos parâmetros nº ' + @nHoras + N', nº %' THEN N'S' ELSE N'N' END;

EXEC SIS.SIS_Email_Enfileirar @Para = N'x@y.com', @Assunto = N'Teste P50b2b', @CorpoHTML = @Html, @Tipo = 'P50B_SEM_DICA', @Origem = N'P50b2b', @IdEmail = @Id OUTPUT;
SET @Corpo = (SELECT CORPO_HTML FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'tipo sem cadastro: corpo inteiro, sem a linha e sem a marca', N'S|N|N', CASE WHEN @Corpo LIKE N'%<p>x</p>%' THEN N'S' ELSE N'N' END + N'|' + CASE WHEN @Corpo LIKE N'%Configurável%' THEN N'S' ELSE N'N' END + N'|' + CASE WHEN @Corpo LIKE N'%<!--PARAMETROS%' THEN N'S' ELSE N'N' END;

SET @Html = SIS.fn_SIS_Email_HTML(N'T', 'INFO', N'<p>x</p>', N'r', NULL, 1);
EXEC SIS.SIS_Email_Enfileirar @Para = N'x@y.com', @Assunto = N'Teste P50b2b', @CorpoHTML = @Html, @Tipo = 'SALDO_INICIAL', @Origem = N'P50b2b', @IdEmail = @Id OUTPUT;
SET @Corpo = (SELECT CORPO_HTML FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'externo (cliente): nunca cita parâmetro', N'N', CASE WHEN @Corpo LIKE N'%Configurável%' THEN N'S' ELSE N'N' END;
ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
