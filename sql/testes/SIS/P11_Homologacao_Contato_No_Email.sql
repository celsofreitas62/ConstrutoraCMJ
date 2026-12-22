/*******************************************************************************
  Teste       : P11 - contatos da empresa no fim dos e-mails a clientes e
                terceiros
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(600));
DECLARE @Id BIGINT, @Corpo NVARCHAR(MAX), @Html NVARCHAR(MAX), @Principal INT, @Outra INT, @H NVARCHAR(MAX), @N NVARCHAR(200);
SELECT @Principal = e.ID_EMPRESA FROM SIS.Licenca l JOIN SIS.Licenca_Empresa le ON le.ID_LICENCA = l.ID_LICENCA AND le.PRINCIPAL = 1 JOIN CAD.Empresa e ON e.CNPJ = le.CNPJ WHERE l.ATIVA = 1;

BEGIN TRAN;
IF @Principal IS NULL
BEGIN
    SET @Principal = (SELECT TOP 1 ID_EMPRESA FROM CAD.Empresa ORDER BY ID_EMPRESA);
    UPDATE le SET le.CNPJ = (SELECT CNPJ FROM CAD.Empresa WHERE ID_EMPRESA = @Principal) FROM SIS.Licenca_Empresa le JOIN SIS.Licenca l ON l.ID_LICENCA = le.ID_LICENCA AND l.ATIVA = 1 WHERE le.PRINCIPAL = 1;
END;
SELECT TOP 1 @Outra = ID_EMPRESA, @N = SIS.fn_SIS_Texto_HTML(RAZAO_SOCIAL) FROM CAD.Empresa WHERE ID_EMPRESA <> @Principal ORDER BY ID_EMPRESA;
UPDATE CAD.Empresa SET RODAPE_EMAIL = N'';
INSERT @r SELECT N'nenhuma empresa com o texto: vazio', N'|', CONCAT(SIS.fn_SIS_Email_Rodape_Contato(NULL), N'|', SIS.fn_SIS_Email_Rodape_Contato(@Outra));

SET @Html = SIS.fn_SIS_Email_HTML(N'T', 'INFO', N'<p>x</p>', N'r', NULL, 1);
EXEC SIS.SIS_Email_Enfileirar @Para = N'x@y.com', @Assunto = N'Teste P11', @CorpoHTML = @Html, @Tipo = 'P11', @Origem = N'P11', @IdEmail = @Id OUTPUT;
SET @Corpo = (SELECT CORPO_HTML FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'sem contatos: e-mail como antes, sem marcas', N'S|N', CONCAT(CASE WHEN @Corpo LIKE N'%automaticamente. Por favor, não responda.</div>%' THEN N'S' ELSE N'N' END, N'|', CASE WHEN @Corpo LIKE N'%<!--%' THEN N'S' ELSE N'N' END);

UPDATE CAD.Empresa SET RODAPE_EMAIL = N'Financeiro: fin@cmj.com.br, vendas@cmj.com.br.' + NCHAR(13) + NCHAR(10) + N'Site: www.cmj.com.br e https://x.com/a?b=1&c=2' + NCHAR(10) + N'<script>"A&B"</script> (35) 3700-0000' WHERE ID_EMPRESA = @Principal;
SET @H = SIS.fn_SIS_Email_Rodape_Contato(NULL);
INSERT @r SELECT N'e-mails viram link, pontuação fora', N'S', CASE WHEN @H LIKE N'%<a href="mailto:fin@cmj.com.br" style="color:#555555;">fin@cmj.com.br</a>, <a href="mailto:vendas@cmj.com.br" style="color:#555555;">vendas@cmj.com.br</a>.<br>Site: %' THEN N'S' ELSE @H END;
INSERT @r SELECT N'sites viram link (https no www)', N'S', CASE WHEN @H LIKE N'%<a href="https://www.cmj.com.br" style="color:#555555;">www.cmj.com.br</a> e <a href="https://x.com/a?b=1&amp;c=2"%' THEN N'S' ELSE @H END;
INSERT @r SELECT N'texto escapado e na ordem', N'S', CASE WHEN @H LIKE N'%<br>&lt;script&gt;&quot;A&amp;B&quot;&lt;/script&gt; (35) 3700-0000</div>' THEN N'S' ELSE @H END;
INSERT @r SELECT N'empresa principal: sem repetir o nome', N'N', CASE WHEN @H LIKE N'%<b>%' THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'outra empresa sem o texto: usa os da principal', N'S', CASE WHEN SIS.fn_SIS_Email_Rodape_Contato(@Outra) = @H THEN N'S' ELSE N'N' END;

UPDATE CAD.Empresa SET RODAPE_EMAIL = N'Fale com a obra: (35) 1111-2222' WHERE ID_EMPRESA = @Outra;
SET @H = SIS.fn_SIS_Email_Rodape_Contato(@Outra);
INSERT @r SELECT N'outra empresa com o texto: o dela, com o nome', N'S|N', CONCAT(CASE WHEN CHARINDEX(N'<b>' + @N + N'</b><br>Fale com a obra: (35) 1111-2222</div>', @H) > 0 THEN N'S' ELSE @H END, N'|', CASE WHEN @H LIKE N'%fin@cmj%' THEN N'S' ELSE N'N' END);

EXEC SIS.SIS_Email_Enfileirar @Para = N'x@y.com', @Assunto = N'Teste P11', @CorpoHTML = @Html, @Tipo = 'P11', @Origem = N'P11', @IdEmpresa = @Outra, @IdEmail = @Id OUTPUT;
SET @Corpo = (SELECT CORPO_HTML FROM SIS.Email_Fila WHERE ID_EMAIL = @Id);
INSERT @r SELECT N'fila: contatos depois do conteúdo, aviso trocado, sem marcas', N'S|S|N|N', CONCAT(CASE WHEN @Corpo LIKE N'%<p>x</p></div><div%Fale com a obra%Para falar com a empresa, use os contatos acima.%' THEN N'S' ELSE N'N' END, N'|',
       CASE WHEN CHARINDEX(N'Fale com a obra', @Corpo) < CHARINDEX(N'enviado automaticamente', @Corpo) THEN N'S' ELSE N'N' END, N'|', CASE WHEN @Corpo LIKE N'%não responda%' THEN N'S' ELSE N'N' END, N'|', CASE WHEN @Corpo LIKE N'%<!--%' THEN N'S' ELSE N'N' END);

SET @Html = SIS.fn_SIS_Email_HTML(N'T', 'INFO', N'<p>x</p>', N'r', 'G', 0);
EXEC SIS.SIS_Email_Enfileirar @Para = N'x@y.com', @Assunto = N'Teste P11', @CorpoHTML = @Html, @Tipo = 'P11', @Origem = N'P11', @IdEmpresa = @Outra, @IdEmail = @Id OUTPUT;
INSERT @r SELECT N'e-mail interno: sem contatos', N'N', CASE WHEN CORPO_HTML LIKE N'%Fale com a obra%' OR CORPO_HTML LIKE N'%fin@cmj%' THEN N'S' ELSE N'N' END FROM SIS.Email_Fila WHERE ID_EMAIL = @Id;

DECLARE @U INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO = 'FIN_CUSTO';
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_SAIDA BIGINT, ID_EMAIL BIGINT);
INSERT @s EXEC SIS.SIS_Saida_Gravar @IdUsuario = @U, @Tela = 'fin/custo.html', @Acao = 'ENVIAR', @Formato = 'PDF', @Titulo = N'P11', @Arquivo = N'a.pdf', @Para = N'x@y.com', @Caminho = N'C:\x\a.pdf', @IdEmpresa = @Outra;
INSERT @r SELECT N'menu Saídas: contatos da empresa do filtro', N'1|S', CONCAT(s.SUCESSO, N'|', CASE WHEN f.CORPO_HTML LIKE N'%Fale com a obra%' THEN N'S' ELSE s.MENSAGEM END) FROM @s s LEFT JOIN SIS.Email_Fila f ON f.ID_EMAIL = s.ID_EMAIL;
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
