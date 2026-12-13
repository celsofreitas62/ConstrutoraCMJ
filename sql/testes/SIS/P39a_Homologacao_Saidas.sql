/*******************************************************************************
  Teste       : P39a - menu Saídas (P42): ações IMPRIMIR/ENVIAR nas telas com
                EXPORTAR, preparar (SIS_Saida_Obter), registrar e enviar
                (SIS_Saida_Gravar) e destinatários.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 13/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER.
  Observação  : não muda nada (tudo desfeito com ROLLBACK). Precisa de um
                administrador geral (nível 2) ativo com e-mail.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @o TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ITEM VARCHAR(40), TELA_NOME NVARCHAR(80), CODIGO_CURTO VARCHAR(10), USUARIO_NOME NVARCHAR(100),
                  USUARIO_EMAIL NVARCHAR(200), RAZAO_SOCIAL NVARCHAR(200), CNPJ VARCHAR(20), SISTEMA_NOME NVARCHAR(100), COR_PRINCIPAL VARCHAR(10),
                  LOGO_ARQUIVO NVARCHAR(200), IDENTIDADE_PASTA NVARCHAR(400), AMBIENTE_TESTE BIT, PDF_MAX_LINHAS INT, EMAIL_MAX_DESTINATARIOS INT,
                  PASTA_ANEXOS NVARCHAR(400));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_SAIDA BIGINT, ID_EMAIL BIGINT);
DECLARE @d TABLE (TIPO VARCHAR(10), NOME NVARCHAR(120), EMAIL NVARCHAR(2000), DETALHE NVARCHAR(200));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Comum INT, @IdEmail BIGINT;

-- 0) Estrutura e carga
INSERT @r SELECT N'tabela SIS.Saida e 3 procedures', N'1|3',
       CAST((SELECT COUNT(*) FROM sys.tables WHERE object_id = OBJECT_ID(N'SIS.Saida')) AS NVARCHAR(5)) + N'|'
       + CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id IN (OBJECT_ID(N'SIS.SIS_Saida_Obter'), OBJECT_ID(N'SIS.SIS_Saida_Gravar'), OBJECT_ID(N'SIS.SIS_Saida_Destinatarios_Listar'))) AS NVARCHAR(5));
INSERT @r SELECT N'ação IMPRIMIR e nome novo do EXPORTAR', N'1|Exportar (Excel ou PDF)',
       CAST((SELECT COUNT(*) FROM SIS.Acao WHERE CODIGO = 'IMPRIMIR') AS NVARCHAR(5)) + N'|' + (SELECT NOME FROM SIS.Acao WHERE CODIGO = 'EXPORTAR');
INSERT @r SELECT N'telas com EXPORTAR sem IMPRIMIR ou sem ENVIAR', N'0',
       CAST((SELECT COUNT(*) FROM SIS.Item_Acao ie JOIN SIS.Acao e ON e.ID_ACAO = ie.ID_ACAO AND e.CODIGO = 'EXPORTAR'
             WHERE ie.ATIVO = 1 AND (NOT EXISTS (SELECT 1 FROM SIS.Item_Acao x JOIN SIS.Acao a ON a.ID_ACAO = x.ID_ACAO WHERE x.ID_ITEM = ie.ID_ITEM AND a.CODIGO = 'IMPRIMIR')
                                  OR NOT EXISTS (SELECT 1 FROM SIS.Item_Acao x JOIN SIS.Acao a ON a.ID_ACAO = x.ID_ACAO WHERE x.ID_ITEM = ie.ID_ITEM AND a.CODIGO = 'ENVIAR'))) AS NVARCHAR(5));
INSERT @r SELECT N'perfil com EXPORTAR sem IMPRIMIR na mesma tela', N'0',
       CAST((SELECT COUNT(*) FROM SIS.Perfil_Permissao pp JOIN SIS.Item_Acao ie ON ie.ID_ITEM_ACAO = pp.ID_ITEM_ACAO JOIN SIS.Acao e ON e.ID_ACAO = ie.ID_ACAO AND e.CODIGO = 'EXPORTAR'
             WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = x.ID_ITEM_ACAO JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
                               WHERE x.ID_PERFIL = pp.ID_PERFIL AND ia.ID_ITEM = ie.ID_ITEM AND a.CODIGO = 'IMPRIMIR')) AS NVARCHAR(5));
INSERT @r SELECT N'parâmetros SAIDA_*', N'3', CAST((SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE LIKE 'SAIDA[_]%') AS NVARCHAR(5));

-- 1) Preparar
INSERT @o EXEC SIS.SIS_Saida_Obter @IdUsuario = @Geral, @Tela = 'fin/livro-caixa.html', @Acao = 'EXPORTAR';
INSERT @r SELECT N'geral: livro caixa EXPORTAR = ok, item e código', N'1|FIN_LIVRO_CAIXA|FIN-0008',
       (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + ITEM + N'|' + CODIGO_CURTO FROM @o);
INSERT @r SELECT N'preparar traz razão social, limite do PDF e pasta', N'S|3000',
       (SELECT CASE WHEN RAZAO_SOCIAL <> N'' AND PASTA_ANEXOS <> N'' THEN N'S' ELSE N'N' END + N'|' + CAST(PDF_MAX_LINHAS AS NVARCHAR(10)) FROM @o);
DELETE @o;
INSERT @o EXEC SIS.SIS_Saida_Obter @IdUsuario = @Geral, @Tela = 'nao/existe.html', @Acao = 'EXPORTAR';
INSERT @r SELECT N'tela fora do menu recusa', N'0', (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @o);
DELETE @o;
INSERT @o EXEC SIS.SIS_Saida_Obter @IdUsuario = @Geral, @Tela = 'fin/livro-caixa.html', @Acao = 'APAGAR';
INSERT @r SELECT N'ação inválida recusa', N'0|Saída inválida.', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @o);

BEGIN TRAN;
-- 2) Registrar (EXPORTAR) e enviar
INSERT @g EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = 'fin/livro-caixa.html', @Acao = 'EXPORTAR', @Formato = 'XLSX',
     @Titulo = N'Homologação P39a', @Filtros = N'Período: teste', @QtdLinhas = 3, @Arquivo = N'Teste.xlsx', @Tamanho = 10, @Hash = 'AB';
INSERT @r SELECT N'registrar EXPORTAR grava SIS.Saida', N'1|1',
       (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @g) + N'|' + CAST((SELECT COUNT(*) FROM SIS.Saida s JOIN @g g ON g.ID_SAIDA = s.ID_SAIDA WHERE s.ACAO = 'EXPORTAR' AND s.QTD_LINHAS = 3) AS NVARCHAR(5));
DELETE @g;
INSERT @g EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = 'fin/livro-caixa.html', @Acao = 'ENVIAR', @Formato = 'PDF',
     @Titulo = N'Homologação P39a', @Arquivo = N'Teste.pdf', @Caminho = N'C:\nao\existe\Teste.pdf', @Para = N'';
INSERT @r SELECT N'enviar sem "Para" recusa', N'0', (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @g);
DELETE @g;
INSERT @g EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = 'fin/livro-caixa.html', @Acao = 'ENVIAR', @Formato = 'PDF',
     @Titulo = N'Homologação P39a', @Arquivo = N'Teste.pdf', @Caminho = N'C:\nao\existe\Teste.pdf', @Para = N'a@b.com; isso-nao';
INSERT @r SELECT N'enviar com endereço inválido recusa e diz qual', N'0|S',
       (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%isso-nao%' THEN N'S' ELSE N'N' END FROM @g);
DELETE @g;
INSERT @g EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = 'fin/livro-caixa.html', @Acao = 'ENVIAR', @Formato = 'PDF',
     @Titulo = N'Homologação P39a', @Arquivo = N'Teste.pdf', @Caminho = N'C:\nao\existe\Teste.pdf',
     @Para = N'1@x.com;2@x.com;3@x.com;4@x.com;5@x.com;6@x.com;7@x.com;8@x.com;9@x.com;10@x.com;11@x.com';
INSERT @r SELECT N'enviar acima do limite recusa', N'0', (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @g);
DELETE @g;
INSERT @g EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = 'fin/livro-caixa.html', @Acao = 'ENVIAR', @Formato = 'PDF',
     @Titulo = N'Homologação P39a', @Arquivo = N'Teste.pdf', @Caminho = N'C:\nao\existe\Teste.pdf',
     @Para = N'celsofreitas62@gmail.com, celsofreitas62@gmail.com', @Mensagem = N'Teste <b>sem</b> HTML', @QtdLinhas = 2;
SET @IdEmail = (SELECT ID_EMAIL FROM @g);
INSERT @r SELECT N'enviar põe na fila com anexo e registra', N'1|1|1',
       (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @g) + N'|'
       + CAST((SELECT COUNT(*) FROM SIS.Email_Fila_Anexo a WHERE a.ID_EMAIL = @IdEmail) AS NVARCHAR(5)) + N'|'
       + CAST((SELECT COUNT(*) FROM SIS.Saida s WHERE s.ID_EMAIL = @IdEmail AND s.ACAO = 'ENVIAR') AS NVARCHAR(5));
INSERT @r SELECT N'endereço repetido entra uma vez; texto digitado escapado', N'1|S',
       CAST((SELECT LEN(s.DESTINATARIOS) - LEN(REPLACE(s.DESTINATARIOS, N'@', N'')) FROM SIS.Saida s WHERE s.ID_EMAIL = @IdEmail) AS NVARCHAR(5)) + N'|'
       + CASE WHEN EXISTS (SELECT 1 FROM SIS.Email_Fila f WHERE f.ID_EMAIL = @IdEmail AND f.CORPO_HTML LIKE N'%&lt;b&gt;sem%') THEN N'S' ELSE N'N' END;

-- 3) Destinatários
INSERT @d EXEC SIS.SIS_Saida_Destinatarios_Listar @IdUsuario = @Geral, @Tela = 'fin/livro-caixa.html', @IdPessoa = NULL;
INSERT @r SELECT N'destinatários do geral: usuários com e-mail, grupos, sem contato', N'S|S|0',
       CASE WHEN (SELECT COUNT(*) FROM @d WHERE TIPO = 'USUARIO')
                 = (SELECT COUNT(*) FROM SIS.Usuario u WHERE u.ATIVO = 1 AND u.INTERNO = 0 AND SIS.fn_SIS_Email_Valido(u.EMAIL) = 1) THEN N'S' ELSE N'N' END + N'|'
       + CASE WHEN EXISTS (SELECT 1 FROM @d WHERE TIPO = 'GRUPO') THEN N'S' ELSE N'N' END + N'|'
       + CAST((SELECT COUNT(*) FROM @d WHERE TIPO = 'CONTATO') AS NVARCHAR(5));

-- 4) Usuário sem ENVIAR
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL)
SELECT 'hml.p39a', N'Homologação P39a', p.ID_PERFIL FROM SIS.Perfil p WHERE p.NIVEL_ADMIN = 0 ORDER BY p.ID_PERFIL OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;
SET @Comum = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'hml.p39a');
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, v.ID_ITEM_ACAO, 'R' FROM SIS.vw_SIS_Permissao_Efetiva v WHERE v.ID_USUARIO = @Comum;
DELETE @o;
INSERT @o EXEC SIS.SIS_Saida_Obter @IdUsuario = @Comum, @Tela = 'fin/livro-caixa.html', @Acao = 'ENVIAR';
INSERT @r SELECT N'usuário sem permissão: preparar recusa', N'0', (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @o);
DELETE @d;
INSERT @d EXEC SIS.SIS_Saida_Destinatarios_Listar @IdUsuario = @Comum, @Tela = 'fin/livro-caixa.html', @IdPessoa = NULL;
INSERT @r SELECT N'usuário sem ENVIAR: lista de destinatários vazia', N'0', CAST((SELECT COUNT(*) FROM @d) AS NVARCHAR(5));
ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
