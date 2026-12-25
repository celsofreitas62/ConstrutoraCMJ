/*******************************************************************************
  Teste       : I3a - escolhas usadas pela ficha do empreendimento (centro do tipo
                obra, índices, CEP) e registro da ficha IMB-0002
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 25/12/2026 (v1.0). Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(150), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(800));
DECLARE @s TABLE (ID INT, CODIGO VARCHAR(20), DESCRICAO NVARCHAR(200), COMPLEMENTO NVARCHAR(400), ATIVO BIT);
DECLARE @Perfil INT, @U INT, @CO INT, @CA INT, @E INT, @Msg NVARCHAR(400);
INSERT @r SELECT N'ficha registrada com código e lista', N'IMB-0002|IMOB_EMPREENDIMENTO', ISNULL((SELECT CONCAT(CODIGO_CURTO, '|', ITENS_LISTA) FROM SIS.Item_Ficha WHERE CAMINHO = 'imob/empreendimento.html'), N'(falta)');
INSERT @r SELECT N'IMB-0002 é só da ficha', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Item WHERE CODIGO_CURTO = 'IMB-0002';

BEGIN TRY EXEC CAD.CAD_Seletor_Listar @IdUsuario = -1, @Tipo = 'CENTRO'; SET @Msg = N'aceitou'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'sem permissão nenhuma: recusa a escolha', N'Você não tem permissão para ver estas escolhas.', @Msg;
BEGIN TRY EXEC CAD.CAD_Indice_Listar @IdUsuario = -1; SET @Msg = N'aceitou'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'sem permissão nenhuma: recusa os índices', N'Você não tem permissão para ver os índices.', @Msg;

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'IMOB');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO = 'IMOB_EMPREENDIMENTO';
INSERT INTO SIS.Perfil (NOME, DESCRICAO, NIVEL_ADMIN) VALUES (N'Teste I3a', N'Teste I3a', 0); SET @Perfil = SCOPE_IDENTITY();
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO) SELECT @Perfil, ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO WHERE i.CODIGO = 'IMOB_EMPREENDIMENTO' AND a.CODIGO = 'VER';
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL, SENHA_HASH, SENHA_SALT, SENHA_ITERACOES, SENHA_ALGORITMO, DT_SENHA, TROCAR_SENHA)
SELECT TOP 1 'teste.i3a', N'Teste I3a', @Perfil, SENHA_HASH, SENHA_SALT, SENHA_ITERACOES, SENHA_ALGORITMO, SYSDATETIME(), 0 FROM SIS.Usuario WHERE LOGIN = 'claude.sover'; SET @U = SCOPE_IDENTITY();
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa I3a Ltda', '11222333000181'); SET @E = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (ID_EMPRESA, CODIGO, DESCRICAO, TIPO) VALUES (@E, 'I3A-OBRA', N'Centro I3a obra', 'OBRA'); SET @CO = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (ID_EMPRESA, CODIGO, DESCRICAO, TIPO) VALUES (@E, 'I3A-ESC', N'Centro I3a escritório', 'ADMINISTRATIVO'); SET @CA = SCOPE_IDENTITY();

DELETE @s; INSERT @s EXEC CAD.CAD_Seletor_Listar @IdUsuario = @U, @Tipo = 'CENTRO', @Busca = N'I3A-';
INSERT @r SELECT N'só Imóveis: usa a escolha; sem filtro, os dois centros', N'2', CAST(COUNT(*) AS NVARCHAR(5)) FROM @s;
DELETE @s; INSERT @s EXEC CAD.CAD_Seletor_Listar @IdUsuario = @U, @Tipo = 'CENTRO', @Busca = N'I3A-', @Filtro = 'OBRA';
INSERT @r SELECT N'filtro OBRA: só o centro da obra', N'I3A-OBRA', ISNULL(STRING_AGG(CODIGO, ','), N'') FROM @s;
DELETE @s; INSERT @s EXEC CAD.CAD_Seletor_Listar @IdUsuario = @U, @Tipo = 'CENTRO', @Busca = N'I3A-', @Filtro = 'OBRA', @IdAtual = @CA;
INSERT @r SELECT N'o valor atual volta mesmo fora do filtro', N'2', CAST(COUNT(*) AS NVARCHAR(5)) FROM @s;
BEGIN TRY EXEC CAD.CAD_Indice_Listar @IdUsuario = @U; SET @Msg = N'ok'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'só Imóveis: lê os índices', N'ok', @Msg;
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r SELECT N'nada ficou gravado', N'0', CAST((SELECT COUNT(*) FROM CAD.Empresa WHERE RAZAO_SOCIAL = N'Empresa I3a Ltda') + (SELECT COUNT(*) FROM SIS.Usuario WHERE LOGIN = 'teste.i3a') AS NVARCHAR(5));

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
