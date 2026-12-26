/*******************************************************************************
  Teste       : P34a - código curto das telas (SIS.Item.CODIGO_CURTO,
                SIS.Item_Ficha, prefixo do módulo, menu e fichas do usuário)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 07/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER.
  Observação  : não muda nada (tudo desfeito com ROLLBACK). Precisa de um
                administrador geral (nível 2) ativo. O 2º resultado mostra o
                próximo número livre de cada módulo (para a tela nova).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @m TABLE (TIPO VARCHAR(10), CHAVE VARCHAR(12), CHAVE_PAI VARCHAR(12), CODIGO VARCHAR(40), NOME NVARCHAR(80), CAMINHO VARCHAR(200),
                  ICONE VARCHAR(40), NIVEL INT, ACOES VARCHAR(400), CODIGO_CURTO VARCHAR(10));
DECLARE @f TABLE (CODIGO_CURTO VARCHAR(10), NOME NVARCHAR(80), CAMINHO VARCHAR(200), CAMINHO_LISTA VARCHAR(200), CODIGO_LISTA VARCHAR(10));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Comum INT, @Erro NVARCHAR(400);

-- 0) Estrutura
INSERT @r SELECT N'colunas novas (Modulo.PREFIXO_TELA, Item.CODIGO_CURTO)', N'2',
       CAST((SELECT COUNT(*) FROM sys.columns c WHERE (c.object_id = OBJECT_ID(N'SIS.Modulo') AND c.name = 'PREFIXO_TELA')
                                                 OR (c.object_id = OBJECT_ID(N'SIS.Item') AND c.name = 'CODIGO_CURTO')) AS NVARCHAR(5));
INSERT @r SELECT N'tabela SIS.Item_Ficha e SIS_Ficha_Listar existem', N'1|1',
       CAST((SELECT COUNT(*) FROM sys.tables t WHERE t.object_id = OBJECT_ID(N'SIS.Item_Ficha')) AS NVARCHAR(5)) + N'|'
       + CAST((SELECT COUNT(*) FROM sys.procedures p WHERE p.object_id = OBJECT_ID(N'SIS.SIS_Ficha_Listar')) AS NVARCHAR(5));

-- 1) Carga
INSERT @r SELECT N'módulos com prefixo (10) e BANCO = BCO', N'10|BCO',
       CAST((SELECT COUNT(*) FROM SIS.Modulo WHERE PREFIXO_TELA <> '') AS NVARCHAR(5)) + N'|' + (SELECT PREFIXO_TELA FROM SIS.Modulo WHERE CODIGO = 'BANCO');
INSERT @r SELECT N'telas ativas sem código', N'0', CAST((SELECT COUNT(*) FROM SIS.Item WHERE TIPO = 'TELA' AND ATIVO = 1 AND CODIGO_CURTO = '') AS NVARCHAR(5));
INSERT @r SELECT N'agrupadores (MENU) sem código', N'0', CAST((SELECT COUNT(*) FROM SIS.Item WHERE TIPO = 'MENU' AND CODIGO_CURTO <> '') AS NVARCHAR(5));
INSERT @r SELECT N'fichas ativas', N'13', CAST((SELECT COUNT(*) FROM SIS.Item_Ficha WHERE ATIVO = 1) AS NVARCHAR(5));
INSERT @r SELECT N'códigos fixos (livro caixa, contas, lançamento, preferências)', N'FIN-0008|BCO-0001|FIN-0004|SIS-0022',
       (SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'FIN_LIVRO_CAIXA') + N'|' + (SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'BANCO_CONTA')
       + N'|' + (SELECT CODIGO_CURTO FROM SIS.Item_Ficha WHERE CAMINHO = 'fin/lancamento.html') + N'|' + (SELECT CODIGO_CURTO FROM SIS.Item_Ficha WHERE CAMINHO = 'sis/preferencias.html');
INSERT @r SELECT N'casos da migração = SIS-0021 (quando existe)', N'S',
       CASE WHEN NOT EXISTS (SELECT 1 FROM SIS.Item WHERE CODIGO = 'MIG_CASOS') OR EXISTS (SELECT 1 FROM SIS.Item WHERE CODIGO = 'MIG_CASOS' AND CODIGO_CURTO = 'SIS-0021') THEN N'S' ELSE N'N' END;
WITH Codigos AS (SELECT CODIGO_CURTO, ID_MODULO FROM SIS.Item WHERE CODIGO_CURTO <> '' UNION ALL SELECT CODIGO_CURTO, ID_MODULO FROM SIS.Item_Ficha)
INSERT @r SELECT N'código repetido (tela x ficha) ou fora do prefixo', N'0|0',
       CAST((SELECT COUNT(*) FROM (SELECT CODIGO_CURTO FROM Codigos GROUP BY CODIGO_CURTO HAVING COUNT(*) > 1) d) AS NVARCHAR(5)) + N'|'
       + CAST((SELECT COUNT(*) FROM Codigos c JOIN SIS.Modulo m ON m.ID_MODULO = c.ID_MODULO WHERE c.CODIGO_CURTO NOT LIKE m.PREFIXO_TELA + '-[0-9][0-9][0-9][0-9]') AS NVARCHAR(5));
INSERT @r SELECT N'ficha aponta para lista que existe', N'0',
       CAST((SELECT COUNT(*) FROM SIS.Item_Ficha f CROSS APPLY STRING_SPLIT(f.ITENS_LISTA, ',') s
             WHERE f.ITENS_LISTA <> '' AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = s.value AND i.TIPO = 'TELA')) AS NVARCHAR(5));

-- 2) Menu e fichas do administrador geral
INSERT @m EXEC SIS.SIS_Menu_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'menu: toda tela com código; módulo e grupo sem', N'0|0',
       CAST((SELECT COUNT(*) FROM @m WHERE TIPO = 'TELA' AND CODIGO_CURTO = '') AS NVARCHAR(5)) + N'|' + CAST((SELECT COUNT(*) FROM @m WHERE TIPO <> 'TELA' AND CODIGO_CURTO <> '') AS NVARCHAR(5));
INSERT @r SELECT N'menu: livro caixa com FIN-0008', N'FIN-0008', ISNULL((SELECT CODIGO_CURTO FROM @m WHERE CODIGO = 'FIN_LIVRO_CAIXA'), N'(fora do menu)');
INSERT @f EXEC SIS.SIS_Ficha_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'fichas do geral: as que têm lista visível + preferências', N'S',
       CASE WHEN (SELECT COUNT(*) FROM @f) = (SELECT COUNT(*) FROM SIS.Item_Ficha x WHERE x.ATIVO = 1 AND (x.ITENS_LISTA = '' OR EXISTS
                 (SELECT 1 FROM STRING_SPLIT(x.ITENS_LISTA, ',') s JOIN SIS.Item i ON i.CODIGO = s.value JOIN @m mm ON mm.CODIGO = i.CODIGO)))
            THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'ficha do lançamento volta para a 1ª lista visível', N'S',
       CASE WHEN NOT EXISTS (SELECT 1 FROM @f WHERE CODIGO_CURTO = 'FIN-0004')
              OR EXISTS (SELECT 1 FROM @f WHERE CODIGO_CURTO = 'FIN-0004' AND CODIGO_LISTA IN ('FIN-0002', 'FIN-0003') AND CAMINHO_LISTA LIKE 'fin/lancamentos.html?tipo=%') THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'preferências sem lista (CAMINHO_LISTA vazio)', N'1|', CAST((SELECT COUNT(*) FROM @f WHERE CODIGO_CURTO = 'SIS-0022') AS NVARCHAR(5)) + N'|' + ISNULL((SELECT CAMINHO_LISTA FROM @f WHERE CODIGO_CURTO = 'SIS-0022'), N'?');

BEGIN TRAN;
-- 3) Usuário sem nenhuma permissão: só a ficha sem lista
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL)
SELECT 'hml.p34', N'Homologação P34', p.ID_PERFIL FROM SIS.Perfil p WHERE p.NIVEL_ADMIN = 0 ORDER BY p.ID_PERFIL OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;
SET @Comum = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'hml.p34');
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, v.ID_ITEM_ACAO, 'R' FROM SIS.vw_SIS_Permissao_Efetiva v WHERE v.ID_USUARIO = @Comum;
DELETE @f;
INSERT @f EXEC SIS.SIS_Ficha_Listar @IdUsuario = @Comum;
INSERT @r SELECT N'usuário sem permissão: só Minhas preferências', N'1|SIS-0022', CAST((SELECT COUNT(*) FROM @f) AS NVARCHAR(5)) + N'|' + ISNULL((SELECT TOP 1 CODIGO_CURTO FROM @f ORDER BY CODIGO_CURTO), N'');
-- dá VER só em Contas a receber: ganha a ficha do lançamento, voltando para Receber
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, ia.ID_ITEM_ACAO, 'C' FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
WHERE i.CODIGO = 'FIN_RECEBER' AND a.CODIGO = 'VER'
  AND NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao up WHERE up.ID_USUARIO = @Comum AND up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);
UPDATE up SET up.TIPO = 'C' FROM SIS.Usuario_Permissao up JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = up.ID_ITEM_ACAO JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
WHERE up.ID_USUARIO = @Comum AND i.CODIGO = 'FIN_RECEBER' AND a.CODIGO = 'VER';
DELETE @f;
INSERT @f EXEC SIS.SIS_Ficha_Listar @IdUsuario = @Comum;
INSERT @r SELECT N'só VER em Receber: lançamento volta para Receber', N'S',
       CASE WHEN NOT EXISTS (SELECT 1 FROM SIS.vw_SIS_Permissao_Efetiva v JOIN SIS.Item i ON i.ID_ITEM = v.ID_ITEM WHERE v.ID_USUARIO = @Comum AND i.CODIGO = 'FIN_RECEBER' AND v.ACAO_CODIGO = 'VER')
              OR EXISTS (SELECT 1 FROM @f WHERE CODIGO_CURTO = 'FIN-0004' AND CODIGO_LISTA = 'FIN-0003') THEN N'S' ELSE N'N' END;

-- 4) Restrições do banco
BEGIN TRY UPDATE SIS.Item SET CODIGO_CURTO = 'FIN-0008' WHERE CODIGO = 'FIN_REAJUSTE'; SET @Erro = N'aceitou'; END TRY BEGIN CATCH SET @Erro = N'recusou'; END CATCH;
INSERT @r SELECT N'código repetido entre telas', N'recusou', @Erro;
BEGIN TRY UPDATE SIS.Item SET CODIGO_CURTO = 'FIN-36' WHERE CODIGO = 'FIN_REAJUSTE'; SET @Erro = N'aceitou'; END TRY BEGIN CATCH SET @Erro = N'recusou'; END CATCH;
INSERT @r SELECT N'código fora do formato (FIN-36)', N'recusou', @Erro;
BEGIN TRY UPDATE SIS.Item SET CODIGO_CURTO = 'SIS-0999' WHERE TIPO = 'MENU' AND CODIGO = 'SIS_SEGURANCA'; SET @Erro = N'aceitou'; END TRY BEGIN CATCH SET @Erro = N'recusou'; END CATCH;
INSERT @r SELECT N'agrupador (MENU) com código', N'recusou', @Erro;
BEGIN TRY UPDATE SIS.Modulo SET PREFIXO_TELA = 'B1' WHERE CODIGO = 'GER'; SET @Erro = N'aceitou'; END TRY BEGIN CATCH SET @Erro = N'recusou'; END CATCH;
INSERT @r SELECT N'prefixo com número (B1)', N'recusou', @Erro;
BEGIN TRY INSERT INTO SIS.Item_Ficha (ID_MODULO, CODIGO_CURTO, NOME, CAMINHO) SELECT ID_MODULO, 'FIN-0090', N'x', 'fin/x.html?a=1' FROM SIS.Modulo WHERE CODIGO = 'FIN'; SET @Erro = N'aceitou'; END TRY BEGIN CATCH SET @Erro = N'recusou'; END CATCH;
INSERT @r SELECT N'ficha com "?" no caminho', N'recusou', @Erro;
IF XACT_STATE() <> 0 ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0|FIN-0007', CAST((SELECT COUNT(*) FROM SIS.Usuario WHERE LOGIN = 'hml.p34') AS NVARCHAR(5)) + N'|' + (SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'FIN_REAJUSTE');

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;

-- Próximo número livre de cada módulo (para a próxima tela ou ficha)
WITH Codigos AS (SELECT CODIGO_CURTO, ID_MODULO FROM SIS.Item WHERE CODIGO_CURTO <> '' UNION ALL SELECT CODIGO_CURTO, ID_MODULO FROM SIS.Item_Ficha)
SELECT m.CODIGO AS MODULO, m.PREFIXO_TELA,
       m.PREFIXO_TELA + '-' + RIGHT('0000' + CONVERT(VARCHAR(4), ISNULL(MAX(CONVERT(INT, RIGHT(c.CODIGO_CURTO, 4))), 0) + 1), 4) AS PROXIMO_LIVRE
FROM SIS.Modulo m
LEFT JOIN Codigos c ON c.ID_MODULO = m.ID_MODULO
GROUP BY m.CODIGO, m.PREFIXO_TELA, m.ORDEM_MENU
ORDER BY m.ORDEM_MENU;
