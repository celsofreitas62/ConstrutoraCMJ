/*******************************************************************************
  Teste       : I4b - registro da ficha da tabela de preços (IMB-0006), o que a tela usa
                para quem só tem permissão na tabela, o plano de todas as unidades e
                o preço em vigor na ficha da unidade
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 26/12/2026 (v1.0). Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(150), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(800));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @v TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @j TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, QTD INT, FATOR DECIMAL(18,8), TOTAL_ANTES DECIMAL(18,2), TOTAL_DEPOIS DECIMAL(18,2), ITENS NVARCHAR(MAX));
DECLARE @l TABLE (ORDEM INT, TIPO VARCHAR(15), TIPO_NOME NVARCHAR(20), QTD INT, PERCENTUAL DECIMAL(9,4), PRIMEIRO_MES INT, VALOR_PARCELA DECIMAL(18,2), VALOR_ULTIMA DECIMAL(18,2), VALOR_TOTAL DECIMAL(18,2), PRECO DECIMAL(18,2), CONDICAO_PROPRIA BIT, ID_UNIDADE INT);
DECLARE @Perfil INT, @U INT, @E INT, @CC INT, @O INT, @U1 INT, @U2 INT, @T INT, @Msg NVARCHAR(400), @Json NVARCHAR(MAX);
INSERT @r SELECT N'ficha registrada com código e lista', N'IMB-0006|IMOB_TABELA_PRECO', ISNULL((SELECT CONCAT(CODIGO_CURTO, '|', ITENS_LISTA) FROM SIS.Item_Ficha WHERE CAMINHO = 'imob/tabela-preco.html'), N'(falta)');
INSERT @r SELECT N'IMB-0006 é só da ficha', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Item WHERE CODIGO_CURTO = 'IMB-0006';

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'IMOB');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('IMOB_EMPREENDIMENTO', 'IMOB_UNIDADE', 'IMOB_TABELA_PRECO');
INSERT INTO SIS.Perfil (NOME, DESCRICAO, NIVEL_ADMIN) VALUES (N'Teste I4b', N'Teste I4b', 0); SET @Perfil = SCOPE_IDENTITY();
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO) SELECT @Perfil, ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
WHERE i.CODIGO = 'IMOB_TABELA_PRECO' AND a.CODIGO IN ('VER', 'INCLUIR', 'ALTERAR', 'APROVAR');
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL, SENHA_HASH, SENHA_SALT, SENHA_ITERACOES, SENHA_ALGORITMO, DT_SENHA, TROCAR_SENHA)
SELECT TOP 1 'teste.i4b', N'Teste I4b', @Perfil, SENHA_HASH, SENHA_SALT, SENHA_ITERACOES, SENHA_ALGORITMO, SYSDATETIME(), 0 FROM SIS.Usuario WHERE LOGIN = 'claude.sover'; SET @U = SCOPE_IDENTITY();
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa I4b Ltda', '11222333000181'); SET @E = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (ID_EMPRESA, CODIGO, DESCRICAO, TIPO) VALUES (@E, 'I4B-OBRA', N'Centro I4b', 'OBRA'); SET @CC = SCOPE_IDENTITY();
INSERT INTO IMOB.Empreendimento (ID_CENTRO_CUSTO, NOME) VALUES (@CC, N'Obra I4b'); SET @O = SCOPE_IDENTITY();
INSERT INTO IMOB.Unidade (ID_EMPREENDIMENTO, TIPO, NUMERO) VALUES (@O, 'SALA', '101'); SET @U1 = SCOPE_IDENTITY();
INSERT INTO IMOB.Unidade (ID_EMPREENDIMENTO, TIPO, NUMERO) VALUES (@O, 'SALA', '102'); SET @U2 = SCOPE_IDENTITY();

BEGIN TRY EXEC IMOB.IMOB_Empreendimento_Listar @IdUsuario = @U; SET @Msg = N'ok'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'só a tabela de preços: lê as obras do filtro', N'ok', @Msg;
BEGIN TRY EXEC CAD.CAD_Indice_Listar @IdUsuario = @U; SET @Msg = N'ok'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'só a tabela de preços: lê os índices', N'ok', @Msg;
BEGIN TRY EXEC CAD.CAD_Seletor_Listar @IdUsuario = @U, @Tipo = 'CENTRO'; SET @Msg = N'ok'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'só a tabela de preços: usa as escolhas', N'ok', @Msg;

INSERT @s EXEC IMOB.IMOB_Tabela_Preco_Gravar @IdUsuario = @U, @IdEmpreendimento = @O, @MesBase = '2026-11-01'; SELECT @T = ID FROM @s; DELETE @s;
SET @Json = CONCAT(N'[{"idUnidade":', @U1, N',"preco":100000.01},{"idUnidade":', @U2, N',"preco":200000}]');
INSERT @s EXEC IMOB.IMOB_Tabela_Preco_Item_Gravar @IdUsuario = @U, @IdTabela = @T, @Precos = @Json; DELETE @s;
INSERT @l EXEC IMOB.IMOB_Preco_Plano_Listar @IdUsuario = @U, @IdTabela = @T;
INSERT @r SELECT N'plano de todas, sem condição: vazio e sem erro', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM @l; DELETE @l;
INSERT @s EXEC IMOB.IMOB_Condicao_Gravar @IdUsuario = @U, @IdTabela = @T, @Itens = N'[{"tipo":"ENTRADA","qtd":1,"percentual":30,"primeiroMes":0},{"tipo":"MENSAL","qtd":3,"percentual":70,"primeiroMes":1}]'; DELETE @s;
INSERT @s EXEC IMOB.IMOB_Condicao_Gravar @IdUsuario = @U, @IdTabela = @T, @IdUnidade = @U2, @Itens = N'[{"tipo":"AVISTA","qtd":1,"percentual":100,"primeiroMes":0}]'; DELETE @s;
INSERT @l EXEC IMOB.IMOB_Preco_Plano_Listar @IdUsuario = @U, @IdTabela = @T;
INSERT @r SELECT N'plano de todas: a da obra numa, a própria na outra', N'2|0|100000.01 e 1|1|200000.00',
    CONCAT((SELECT CONCAT(COUNT(*), '|', MAX(CAST(CONDICAO_PROPRIA AS INT)), '|', SUM(VALOR_TOTAL)) FROM @l WHERE ID_UNIDADE = @U1), N' e ', (SELECT CONCAT(COUNT(*), '|', MAX(CAST(CONDICAO_PROPRIA AS INT)), '|', SUM(VALOR_TOTAL)) FROM @l WHERE ID_UNIDADE = @U2)); DELETE @l;
INSERT @l EXEC IMOB.IMOB_Preco_Plano_Listar @IdUsuario = @U, @IdTabela = @T, @IdUnidade = @U1;
INSERT @r SELECT N'plano de uma: só as partes dela', N'2|1', CONCAT(COUNT(*), '|', COUNT(DISTINCT ID_UNIDADE)) FROM @l; DELETE @l;

INSERT @r SELECT N'rascunho não vira preço em vigor', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM IMOB.vw_IMOB_Preco_Vigente WHERE ID_UNIDADE = @U1;
INSERT @v EXEC IMOB.IMOB_Tabela_Preco_Vigorar @IdUsuario = @U, @IdTabela = @T;
INSERT @r SELECT N'põe em vigor', N'1', CAST(SUCESSO AS NVARCHAR(1)) FROM @v; DELETE @v;
INSERT @j EXEC IMOB.IMOB_Tabela_Preco_Reajustar @IdUsuario = @U, @IdEmpreendimento = @O, @MesBase = '2026-12-01', @Tipo = 'DIGITADO';
INSERT @r SELECT N'copiar: mesmos preços, tudo mantido', N'1|2|300000.01|300000.01|2', CONCAT(SUCESSO, '|', QTD, '|', TOTAL_ANTES, '|', TOTAL_DEPOIS, '|', (SELECT COUNT(*) FROM OPENJSON(ITENS) x WHERE JSON_VALUE(x.value, '$.origem') = 'MANTIDO')) FROM @j; DELETE @j;
UPDATE IMOB.Unidade SET SITUACAO = 'VENDIDA' WHERE ID_EMPREENDIMENTO = @O;
INSERT @j EXEC IMOB.IMOB_Tabela_Preco_Reajustar @IdUsuario = @U, @IdEmpreendimento = @O, @MesBase = '2026-12-01', @Tipo = 'PERCENTUAL', @Percentual = 1;
INSERT @r SELECT N'tudo vendido: reajuste recusado', N'0|Nenhuma unidade da tabela em vigor continua à venda.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @j; DELETE @j;
INSERT @j EXEC IMOB.IMOB_Tabela_Preco_Reajustar @IdUsuario = @U, @IdEmpreendimento = @O, @MesBase = '2026-12-01', @Tipo = 'DIGITADO', @SomenteConferir = 0;
INSERT @r SELECT N'tudo vendido: a cópia nasce sem preços, para as unidades novas', N'1|0|RASCUNHO', CONCAT(SUCESSO, '|', QTD, '|', (SELECT SITUACAO FROM IMOB.Tabela_Preco WHERE ID_TABELA_PRECO = ID)) FROM @j; DELETE @j;

-- A ficha da unidade devolve as colunas da view e mais as do preço: confere pela mesma regra, sem depender da ordem das colunas
INSERT @r SELECT N'ficha da unidade traz o preço em vigor', N'3', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.dm_exec_describe_first_result_set(N'EXEC IMOB.IMOB_Unidade_Obter @IdUsuario = 1, @IdUnidade = 1', NULL, 0) WHERE name IN ('PRECO', 'PRECO_MES_BASE', 'ID_TABELA_PRECO');
-- As recusas ficam por último: o THROW condena a transação do teste
BEGIN TRY EXEC IMOB.IMOB_Preco_Plano_Listar @IdUsuario = @U, @IdTabela = @T, @IdUnidade = -1; SET @Msg = N'aceitou'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'unidade sem preço na tabela', N'A unidade não tem preço nesta tabela.', @Msg;
BEGIN TRY EXEC IMOB.IMOB_Unidade_Obter @IdUsuario = @U, @IdUnidade = @U1; SET @Msg = N'aceitou'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'quem só vê preços não abre a ficha da unidade', N'Você não tem permissão para ver as unidades.', @Msg;
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r SELECT N'nada ficou gravado', N'0', CAST((SELECT COUNT(*) FROM CAD.Empresa WHERE RAZAO_SOCIAL = N'Empresa I4b Ltda') + (SELECT COUNT(*) FROM SIS.Usuario WHERE LOGIN = 'teste.i4b') AS NVARCHAR(5));

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
