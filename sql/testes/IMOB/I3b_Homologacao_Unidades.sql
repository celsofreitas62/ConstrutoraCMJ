/*******************************************************************************
  Teste       : I3b - registro da ficha da unidade (IMB-0004) e o que as telas de
                Unidades e Vagas usam para quem só tem permissão em Unidades
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 26/12/2026 (v1.0). Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(150), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(800));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @Perfil INT, @U INT, @E INT, @CC INT, @O INT, @Un INT, @V INT, @Msg NVARCHAR(400);
INSERT @r SELECT N'ficha registrada com código e lista', N'IMB-0004|IMOB_UNIDADE', ISNULL((SELECT CONCAT(CODIGO_CURTO, '|', ITENS_LISTA) FROM SIS.Item_Ficha WHERE CAMINHO = 'imob/unidade.html'), N'(falta)');
INSERT @r SELECT N'IMB-0004 é só da ficha', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Item WHERE CODIGO_CURTO = 'IMB-0004';

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'IMOB');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('IMOB_EMPREENDIMENTO', 'IMOB_UNIDADE');
INSERT INTO SIS.Perfil (NOME, DESCRICAO, NIVEL_ADMIN) VALUES (N'Teste I3b', N'Teste I3b', 0); SET @Perfil = SCOPE_IDENTITY();
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO) SELECT @Perfil, ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
WHERE i.CODIGO = 'IMOB_UNIDADE' AND a.CODIGO IN ('VER', 'INCLUIR', 'ALTERAR');
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL, SENHA_HASH, SENHA_SALT, SENHA_ITERACOES, SENHA_ALGORITMO, DT_SENHA, TROCAR_SENHA)
SELECT TOP 1 'teste.i3b', N'Teste I3b', @Perfil, SENHA_HASH, SENHA_SALT, SENHA_ITERACOES, SENHA_ALGORITMO, SYSDATETIME(), 0 FROM SIS.Usuario WHERE LOGIN = 'claude.sover'; SET @U = SCOPE_IDENTITY();
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa I3b Ltda', '11222333000181'); SET @E = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (ID_EMPRESA, CODIGO, DESCRICAO, TIPO) VALUES (@E, 'I3B-OBRA', N'Centro I3b', 'OBRA'); SET @CC = SCOPE_IDENTITY();
INSERT INTO IMOB.Empreendimento (ID_CENTRO_CUSTO, NOME) VALUES (@CC, N'Obra I3b'); SET @O = SCOPE_IDENTITY();

BEGIN TRY EXEC IMOB.IMOB_Empreendimento_Listar @IdUsuario = @U; SET @Msg = N'ok'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'só Unidades: lê as obras do filtro', N'ok', @Msg;
BEGIN TRY EXEC IMOB.IMOB_Bloco_Listar @IdUsuario = @U, @IdEmpreendimento = @O; SET @Msg = N'ok'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'só Unidades: lê os blocos', N'ok', @Msg;
INSERT @g EXEC IMOB.IMOB_Unidade_Gravar @IdUsuario = @U, @IdEmpreendimento = @O, @Tipo = 'SALA', @Numero = '101'; SELECT @Un = ID FROM @g;
INSERT @r SELECT N'só Unidades: inclui a unidade', N'1', CAST(SUCESSO AS NVARCHAR(1)) FROM @g; DELETE @g;
INSERT @g EXEC IMOB.IMOB_Vaga_Gravar @IdUsuario = @U, @IdEmpreendimento = @O, @Numero = '7', @IdUnidade = @Un; SELECT @V = ID FROM @g;
INSERT @r SELECT N'vaga nasce ligada à unidade', N'1|7', CONCAT(SUCESSO, '|', (SELECT VAGAS FROM IMOB.vw_IMOB_Unidade WHERE ID_UNIDADE = @Un)) FROM @g; DELETE @g;
INSERT @s EXEC IMOB.IMOB_Unidade_Situacao_Gravar @IdUsuario = @U, @IdUnidade = @Un, @Situacao = 'VENDIDA', @Motivo = N'Teste do I3b';
INSERT @r SELECT N'sem a ação SITUACAO: não muda a situação', N'0|DISPONIVEL', CONCAT(SUCESSO, '|', (SELECT SITUACAO FROM IMOB.Unidade WHERE ID_UNIDADE = @Un)) FROM @s; DELETE @s;
UPDATE IMOB.Unidade SET SITUACAO = 'VENDIDA' WHERE ID_UNIDADE = @Un;
INSERT @g EXEC IMOB.IMOB_Vaga_Gravar @IdUsuario = @U, @IdVaga = @V, @IdEmpreendimento = @O, @Numero = '7';
INSERT @r SELECT N'deixar livre a vaga da vendida: pede motivo', N'0|1', CONCAT(SUCESSO, '|', PENDENTE) FROM @g; DELETE @g;
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r SELECT N'nada ficou gravado', N'0', CAST((SELECT COUNT(*) FROM CAD.Empresa WHERE RAZAO_SOCIAL = N'Empresa I3b Ltda') + (SELECT COUNT(*) FROM SIS.Usuario WHERE LOGIN = 'teste.i3b') AS NVARCHAR(5));

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
