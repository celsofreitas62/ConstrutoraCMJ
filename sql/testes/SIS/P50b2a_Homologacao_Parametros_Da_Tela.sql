/*******************************************************************************
  Teste       : P50b-2a - parâmetros que cada tela usa (SIS_Tela_Parametro_Listar)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 21/12/2026. Só leitura.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(300), OBTIDO NVARCHAR(400));
DECLARE @l TABLE (NUMERO INT, CHAVE VARCHAR(60), DESCRICAO NVARCHAR(400), CAMINHO VARCHAR(200));
DECLARE @Tela VARCHAR(10) = 'FIN-0004';
DECLARE @Total NVARCHAR(10) = (SELECT CAST(COUNT(*) AS NVARCHAR(10)) FROM SIS.Tela_Parametro WHERE CODIGO_CURTO = @Tela);
DECLARE @Uso   NVARCHAR(10) = (SELECT CAST(COUNT(*) AS NVARCHAR(10)) FROM SIS.Tela_Parametro t JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO WHERE t.CODIGO_CURTO = @Tela AND p.NIVEL_MINIMO = 1);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Admin INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 1 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 AND SIS.fn_SIS_Tem_Permissao(u.ID_USUARIO, 'SIS_PARAMETRO_USO', 'VER') = 1 ORDER BY u.ID_USUARIO);

INSERT @r SELECT N'há administradores e a tela tem parâmetros dos dois níveis', N'S', CASE WHEN @Geral IS NOT NULL AND @Admin IS NOT NULL AND CAST(@Uso AS INT) > 0 AND CAST(@Total AS INT) > CAST(@Uso AS INT) THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'carga: nenhuma tela inexistente', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM SIS.Tela_Parametro t
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO_CURTO = t.CODIGO_CURTO) AND NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CODIGO_CURTO = t.CODIGO_CURTO);

INSERT @l EXEC SIS.SIS_Tela_Parametro_Listar @IdUsuario = @Geral, @CodigoTela = @Tela;
INSERT @r SELECT N'geral: todos com descrição e link para Parâmetros', @Total, CAST(COUNT(*) AS NVARCHAR(10)) FROM @l WHERE CAMINHO = 'sis/parametros.html' AND DESCRICAO <> N'';
INSERT @r SELECT N'geral: número igual ao da tabela', @Total, CAST(COUNT(*) AS NVARCHAR(10)) FROM @l l JOIN SIS.Parametro p ON p.CHAVE = l.CHAVE AND p.NUMERO = l.NUMERO;
DELETE @l;

INSERT @l EXEC SIS.SIS_Tela_Parametro_Listar @IdUsuario = @Admin, @CodigoTela = @Tela;
INSERT @r SELECT N'administrador: recebe todos os números', @Total, CAST(COUNT(*) AS NVARCHAR(10)) FROM @l;
INSERT @r SELECT N'administrador: link e descrição só nos de uso', @Uso + N'|' + @Uso, CONCAT(SUM(CASE WHEN CAMINHO = 'sis/parametros.html?uso=1' THEN 1 ELSE 0 END), N'|', SUM(CASE WHEN DESCRICAO <> N'' THEN 1 ELSE 0 END)) FROM @l;
DELETE @l;

INSERT @l EXEC SIS.SIS_Tela_Parametro_Listar @IdUsuario = -1, @CodigoTela = @Tela;
INSERT @r SELECT N'sem permissão: nenhum link, descrição só dos de uso', N'0|' + @Uso, CONCAT(SUM(CASE WHEN CAMINHO <> '' THEN 1 ELSE 0 END), N'|', SUM(CASE WHEN DESCRICAO <> N'' THEN 1 ELSE 0 END)) FROM @l;
DELETE @l;

INSERT @l EXEC SIS.SIS_Tela_Parametro_Listar @IdUsuario = @Geral, @CodigoTela = 'XXX-9999';
INSERT @l EXEC SIS.SIS_Tela_Parametro_Listar @IdUsuario = @Geral, @CodigoTela = NULL;
INSERT @r SELECT N'tela desconhecida ou vazia: lista vazia', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM @l;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
