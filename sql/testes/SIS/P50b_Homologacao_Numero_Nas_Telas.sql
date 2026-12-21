/*******************************************************************************
  Teste       : P50b-1 - número do parâmetro nas telas (SIS_Parametro_Numero_Listar)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 21/12/2026. Só leitura.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(300), OBTIDO NVARCHAR(400));
DECLARE @l TABLE (CHAVE VARCHAR(60), NUMERO INT, DESCRICAO NVARCHAR(400), CAMINHO VARCHAR(200));
DECLARE @Total NVARCHAR(10) = (SELECT CAST(COUNT(*) AS NVARCHAR(10)) FROM SIS.Parametro);
DECLARE @Uso   NVARCHAR(10) = (SELECT CAST(COUNT(*) AS NVARCHAR(10)) FROM SIS.Parametro WHERE NIVEL_MINIMO = 1);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Admin INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 1 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 AND SIS.fn_SIS_Tem_Permissao(u.ID_USUARIO, 'SIS_PARAMETRO_USO', 'VER') = 1 ORDER BY u.ID_USUARIO);

INSERT @r SELECT N'há administrador geral e administrador para o teste', N'S', CASE WHEN @Geral IS NOT NULL AND @Admin IS NOT NULL THEN N'S' ELSE N'N' END;

INSERT @l EXEC SIS.SIS_Parametro_Numero_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'geral: todos com link para Parâmetros', @Total, CAST(COUNT(*) AS NVARCHAR(10)) FROM @l WHERE CAMINHO = 'sis/parametros.html';
INSERT @r SELECT N'geral: número igual ao da tabela', @Total, CAST(COUNT(*) AS NVARCHAR(10)) FROM @l l JOIN SIS.Parametro p ON p.CHAVE = l.CHAVE AND p.NUMERO = l.NUMERO;
DELETE @l;

INSERT @l EXEC SIS.SIS_Parametro_Numero_Listar @IdUsuario = @Admin;
INSERT @r SELECT N'administrador: recebe todos os números', @Total, CAST(COUNT(*) AS NVARCHAR(10)) FROM @l;
INSERT @r SELECT N'administrador: link só nos de uso', @Uso, CAST(COUNT(*) AS NVARCHAR(10)) FROM @l WHERE CAMINHO = 'sis/parametros.html?uso=1';
INSERT @r SELECT N'administrador: nenhum link para os do geral', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM @l l JOIN SIS.Parametro p ON p.CHAVE = l.CHAVE WHERE p.NIVEL_MINIMO = 2 AND (l.CAMINHO <> '' OR l.DESCRICAO <> N'');
DELETE @l;

INSERT @l EXEC SIS.SIS_Parametro_Numero_Listar @IdUsuario = -1;
INSERT @r SELECT N'sem permissão: só o número', @Total + N'|0', CONCAT(COUNT(*), N'|', ISNULL(SUM(CASE WHEN CAMINHO <> '' OR DESCRICAO <> N'' THEN 1 ELSE 0 END), 0)) FROM @l;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
