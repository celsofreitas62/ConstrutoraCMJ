/*******************************************************************************
  Teste       : P30 - Sistema > Módulos e telas (habilitação com motivo, dependências,
                licença, só para teste, usuários de teste, telas novas, histórico)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 05/12/2026 (v1.0; v1.1 cria, dentro da transação, um usuário
                comum de teste com o perfil Financeiro quando o banco não tem
                nenhum, como no ensaio do MASTER). Roda no SISTEMACMJ_LOCAL e no
                banco do MASTER.
  v1.2 (07/12/2026): coluna CODIGO_CURTO da SIS_Modulo_Listar (P34b).
  Observação  : não muda nada (tudo desfeito com ROLLBACK). Precisa de um
                administrador geral (nível 2) ativo.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), PRECISA_CONFIRMAR BIT, QTD_USUARIOS INT, AFETADOS NVARCHAR(MAX));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400));
DECLARE @l TABLE (TIPO VARCHAR(10), CHAVE VARCHAR(12), CHAVE_PAI VARCHAR(12), NIVEL INT, CODIGO VARCHAR(40), NOME NVARCHAR(80), CAMINHO NVARCHAR(400),
                  MODULO_CODIGO VARCHAR(10), EXCLUSIVO_GERAL BIT, PODE_HABILITAR BIT, NA_LICENCA BIT, HABILITADO BIT, EM_USO BIT, PROTEGIDO BIT,
                  SO_TESTE BIT, MOTIVO_HABILITACAO NVARCHAR(400), DT_HABILITACAO DATETIME2(0), USUARIO_HABILITACAO NVARCHAR(100), PENDENTE BIT,
                  QTD_USUARIOS INT, PRECISA_DE NVARCHAR(400), USADO_POR NVARCHAR(400), ARQUIVO VARCHAR(200), CODIGO_CURTO VARCHAR(10));
DECLARE @h TABLE (DT_OPERACAO DATETIME2(0), USUARIO NVARCHAR(100), TIPO NVARCHAR(30), CODIGO VARCHAR(40), NOME NVARCHAR(100), ACAO NVARCHAR(60), ACAO_CODIGO VARCHAR(20), MOTIVO NVARCHAR(400), JUNTO_COM NVARCHAR(80));
DECLARE @p TABLE (CODIGO VARCHAR(40), NOME NVARCHAR(80), MODULO_NOME NVARCHAR(60), CAMINHO VARCHAR(200), DT_CRIACAO DATETIME2(0));
DECLARE @t TABLE (ID_USUARIO INT, LOGIN VARCHAR(40), NOME NVARCHAR(100), PERFIL NVARCHAR(60), NIVEL_ADMIN TINYINT, TESTADOR BIT, PODE_MARCAR BIT, BLOQUEADO BIT);

DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Comum INT, @Tela VARCHAR(40), @QtdPermissoes INT;

-- 0) Estrutura
INSERT @r SELECT N'colunas novas (Modulo 3, Item 4, Usuario 1)', N'8',
       CAST((SELECT COUNT(*) FROM sys.columns c WHERE (c.object_id = OBJECT_ID(N'SIS.Modulo') AND c.name IN ('MOTIVO_HABILITACAO', 'DT_HABILITACAO', 'USUARIO_HABILITACAO'))
                                                 OR (c.object_id = OBJECT_ID(N'SIS.Item') AND c.name IN ('SO_TESTE', 'MOTIVO_HABILITACAO', 'DT_HABILITACAO', 'USUARIO_HABILITACAO'))
                                                 OR (c.object_id = OBJECT_ID(N'SIS.Usuario') AND c.name = 'TESTADOR')) AS NVARCHAR(5));
INSERT @r SELECT N'procedures e tabelas novas existem', N'5|2',
       CAST((SELECT COUNT(*) FROM sys.procedures p WHERE SCHEMA_NAME(p.schema_id) = 'SIS'
             AND p.name IN ('SIS_Habilitacao_Historico_Listar', 'SIS_Testador_Listar', 'SIS_Testador_Gravar', 'SIS_Habilitacao_Pendentes_Listar', 'SIS_Habilitacao_Gravar')) AS NVARCHAR(5))
       + N'|' + CAST((SELECT COUNT(*) FROM sys.tables t WHERE t.object_id IN (OBJECT_ID(N'SIS.Modulo_Dependencia'), OBJECT_ID(N'SIS.Habilitacao_Historico'))) AS NVARCHAR(5));
INSERT @r SELECT N'parâmetros MODULOS_* (só o nível 2 muda)', N'2|0',
       (SELECT CAST(COUNT(*) AS NVARCHAR(5)) + N'|' + CAST(SUM(CAST(EDITAVEL_ADMIN AS INT)) AS NVARCHAR(5)) FROM SIS.Parametro WHERE CHAVE IN ('MODULOS_MOTIVO_OBRIGATORIO', 'MODULOS_AVISO_TELAS_NOVAS'));
INSERT @r SELECT N'dependências carregadas', N'10', CAST((SELECT COUNT(*) FROM SIS.Modulo_Dependencia WHERE ATIVO = 1) AS NVARCHAR(5));
INSERT @r SELECT N'auditoria na Modulo_Dependencia', N'1', CAST((SELECT COUNT(*) FROM sys.triggers t WHERE t.parent_id = OBJECT_ID(N'SIS.Modulo_Dependencia')) AS NVARCHAR(5));
INSERT @r SELECT N'telas ligadas sem decisão registrada', N'0', CAST((SELECT COUNT(*) FROM SIS.Item WHERE TIPO = 'TELA' AND HABILITADO = 1 AND DT_HABILITACAO IS NULL AND ISNULL(USUARIO_ALTERACAO, N'') NOT LIKE N'carga%') AS NVARCHAR(5));
BEGIN TRAN;
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE IN ('MODULOS_MOTIVO_OBRIGATORIO', 'MODULOS_AVISO_TELAS_NOVAS');
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN', 'BANCO');
UPDATE SIS.Modulo SET HABILITADO = 0 WHERE CODIGO = 'COBR';
-- Usuário comum (nível 0) que vê uma tela de Bancos; sem nenhum, cria um (perfil de fábrica Financeiro) com
-- a concessão individual de VER numa tela ligada de Bancos (tudo desfeito no ROLLBACK).
IF NOT EXISTS (SELECT 1 FROM SIS.vw_SIS_Permissao_Efetiva v JOIN SIS.Usuario u ON u.ID_USUARIO = v.ID_USUARIO JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
               WHERE p.NIVEL_ADMIN = 0 AND v.ACAO_CODIGO = 'VER' AND v.MODULO_CODIGO = 'BANCO')
BEGIN
    INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL)
    SELECT 'hml.p30', N'Homologação P30', p.ID_PERFIL FROM SIS.Perfil p WHERE p.NOME = N'Financeiro' AND p.NIVEL_ADMIN = 0;
    INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
    SELECT TOP 1 u.ID_USUARIO, ia.ID_ITEM_ACAO, 'C'
    FROM SIS.Usuario u
    CROSS JOIN SIS.Item_Acao ia
    JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
    JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
    JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
    WHERE u.LOGIN = 'hml.p30' AND a.CODIGO = 'VER' AND m.CODIGO = 'BANCO' AND i.TIPO = 'TELA' AND i.HABILITADO = 1 AND i.ATIVO = 1 AND ia.ATIVO = 1
      AND i.EXCLUSIVO_GERAL = 0
    ORDER BY i.CODIGO;
END;
SELECT TOP 1 @Comum = v.ID_USUARIO, @Tela = v.ITEM_CODIGO
FROM SIS.vw_SIS_Permissao_Efetiva v
JOIN SIS.Usuario u ON u.ID_USUARIO = v.ID_USUARIO
JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
WHERE p.NIVEL_ADMIN = 0 AND v.ACAO_CODIGO = 'VER' AND v.MODULO_CODIGO = 'BANCO'
ORDER BY v.ID_USUARIO, v.ITEM_CODIGO;
SET @QtdPermissoes = (SELECT COUNT(*) FROM SIS.Perfil_Permissao);
INSERT @r SELECT N'achou administrador geral e usuário comum com tela de Bancos', N'S', CASE WHEN @Geral IS NOT NULL AND @Comum IS NOT NULL THEN N'S' ELSE N'N' END;

-- 1) Permissão, protegidos e motivo
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Comum, @Tipo = 'MODULO', @Codigo = 'FIN', @Habilitado = 0, @Motivo = N'x';
INSERT @r SELECT N'usuário comum não liga/desliga', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'MODULO', @Codigo = 'SIS', @Habilitado = 0, @Motivo = N'x';
INSERT @r SELECT N'módulo SIS protegido', N'0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%protegido%' THEN N'S' ELSE N'N' END FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'TELA', @Codigo = 'SIS_MODULO', @Habilitado = 1, @SoTeste = 1, @Motivo = N'x';
INSERT @r SELECT N'tela Módulos e telas não fica só para teste', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'TELA', @Codigo = @Tela, @Habilitado = 0, @Motivo = N'';
INSERT @r SELECT N'motivo obrigatório', N'0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%motivo%' THEN N'S' ELSE N'N' END FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'TELA', @Codigo = 'NAO_EXISTE', @Habilitado = 1, @Motivo = N'x';
INSERT @r SELECT N'tela inexistente', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;

-- 2) Prévia e cascata no desligar (BANCO precisa do FIN)
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'MODULO', @Codigo = 'FIN', @Habilitado = 0, @Conferir = 1;
INSERT @r SELECT N'prévia: desligar FIN leva o BANCO junto', N'1|1|S|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CAST(CAST(PRECISA_CONFIRMAR AS INT) AS NVARCHAR(1)) + N'|'
       + CASE WHEN AFETADOS LIKE N'%"CODIGO":"BANCO"%' THEN N'S' ELSE N'N' END + N'|' + CASE WHEN QTD_USUARIOS > 0 THEN N'S' ELSE N'N' END FROM @g); DELETE @g;
INSERT @r SELECT N'prévia não grava', N'1', (SELECT CAST(CAST(HABILITADO AS INT) AS NVARCHAR(1)) FROM SIS.Modulo WHERE CODIGO = 'FIN');
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'MODULO', @Codigo = 'FIN', @Habilitado = 0, @Motivo = N'teste P30';
INSERT @r SELECT N'sem confirmar a cascata: recusa', N'0|1|1', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CAST(CAST(PRECISA_CONFIRMAR AS INT) AS NVARCHAR(1)) + N'|' + (SELECT CAST(CAST(HABILITADO AS INT) AS NVARCHAR(1)) FROM SIS.Modulo WHERE CODIGO = 'FIN') FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'MODULO', @Codigo = 'FIN', @Habilitado = 0, @Motivo = N'teste P30', @Cascata = 1;
INSERT @r SELECT N'com cascata: FIN e BANCO desligados', N'1|0|0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|'
       + (SELECT CAST(CAST(HABILITADO AS INT) AS NVARCHAR(1)) FROM SIS.Modulo WHERE CODIGO = 'FIN') + N'|' + (SELECT CAST(CAST(HABILITADO AS INT) AS NVARCHAR(1)) FROM SIS.Modulo WHERE CODIGO = 'BANCO'); DELETE @g;
INSERT @r SELECT N'motivo gravado (e "Junto com" no outro)', N'teste P30|Junto com Financeiro: teste P30',
       (SELECT MOTIVO_HABILITACAO FROM SIS.Modulo WHERE CODIGO = 'FIN') + N'|' + (SELECT MOTIVO_HABILITACAO FROM SIS.Modulo WHERE CODIGO = 'BANCO');
INSERT @r SELECT N'usuário comum perde a tela de Bancos (cascata)', N'0', CAST(SIS.fn_SIS_Tem_Permissao(@Comum, @Tela, 'VER') AS NVARCHAR(1));
INSERT @r SELECT N'desligar não apaga nada (permissões dos perfis continuam)', N'S', CASE WHEN (SELECT COUNT(*) FROM SIS.Perfil_Permissao) = @QtdPermissoes THEN N'S' ELSE N'N' END;

-- 3) Ligar exige os módulos necessários
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'MODULO', @Codigo = 'BANCO', @Habilitado = 1, @Motivo = N'teste P30';
INSERT @r SELECT N'ligar BANCO sem o FIN: pede para ligar junto', N'0|S|0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%Financeiro%' THEN N'S' ELSE N'N' END FROM @g) + N'|'
       + (SELECT CAST(CAST(HABILITADO AS INT) AS NVARCHAR(1)) FROM SIS.Modulo WHERE CODIGO = 'BANCO'); DELETE @g;
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'MODULO', @Codigo = 'BANCO', @Habilitado = 1, @Motivo = N'teste P30', @Cascata = 1;
INSERT @r SELECT N'com cascata: BANCO e FIN ligados', N'1|1|1', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|'
       + (SELECT CAST(CAST(HABILITADO AS INT) AS NVARCHAR(1)) FROM SIS.Modulo WHERE CODIGO = 'FIN') + N'|' + (SELECT CAST(CAST(HABILITADO AS INT) AS NVARCHAR(1)) FROM SIS.Modulo WHERE CODIGO = 'BANCO'); DELETE @g;
INSERT @r SELECT N'usuário comum volta a ver a tela', N'1', CAST(SIS.fn_SIS_Tem_Permissao(@Comum, @Tela, 'VER') AS NVARCHAR(1));

-- 4) Licença manda
UPDATE SIS.Modulo SET LIBERADO_LICENCA = 0, HABILITADO = 0 WHERE CODIGO = 'COMP';
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'MODULO', @Codigo = 'COMP', @Habilitado = 1, @Motivo = N'teste P30', @Cascata = 1;
INSERT @r SELECT N'módulo fora da licença não liga', N'0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%licença%' THEN N'S' ELSE N'N' END FROM @g); DELETE @g;
UPDATE SIS.Modulo SET LIBERADO_LICENCA = 0, HABILITADO = 0 WHERE CODIGO = 'BANCO';
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'MODULO', @Codigo = 'COBR', @Habilitado = 1, @Motivo = N'teste P30', @Cascata = 1;
INSERT @r SELECT N'precisa de módulo fora da licença: recusa', N'0|S|0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%fora da licença%' THEN N'S' ELSE N'N' END FROM @g)
       + N'|' + (SELECT CAST(CAST(HABILITADO AS INT) AS NVARCHAR(1)) FROM SIS.Modulo WHERE CODIGO = 'COBR'); DELETE @g;
UPDATE SIS.Modulo SET LIBERADO_LICENCA = 1, HABILITADO = 1 WHERE CODIGO = 'BANCO';

-- 5) Só para teste e usuários de teste
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'TELA', @Codigo = @Tela, @Habilitado = 1, @SoTeste = 1, @Conferir = 1;
INSERT @r SELECT N'prévia do só teste conta quem perde acesso', N'S', (SELECT CASE WHEN QTD_USUARIOS >= 1 THEN N'S' ELSE N'N' END FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'TELA', @Codigo = @Tela, @Habilitado = 1, @SoTeste = 1, @Motivo = N'teste P30';
INSERT @r SELECT N'tela fica só para teste', N'1|1', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|' + (SELECT CAST(CAST(SO_TESTE AS INT) AS NVARCHAR(1)) FROM SIS.Item WHERE CODIGO = @Tela); DELETE @g;
INSERT @r SELECT N'só teste: comum não vê; nível 2 vê', N'0|1', CAST(SIS.fn_SIS_Tem_Permissao(@Comum, @Tela, 'VER') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Tem_Permissao(@Geral, @Tela, 'VER') AS NVARCHAR(1));
INSERT @s EXEC SIS.SIS_Testador_Gravar @IdUsuario = @Geral, @IdUsuarioAlvo = @Comum, @Testador = 1;
INSERT @r SELECT N'marcado como usuário de teste: passa a ver', N'1|1', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @s) + N'|' + CAST(SIS.fn_SIS_Tem_Permissao(@Comum, @Tela, 'VER') AS NVARCHAR(1)); DELETE @s;
INSERT @s EXEC SIS.SIS_Testador_Gravar @IdUsuario = @Geral, @IdUsuarioAlvo = @Geral, @Testador = 1;
INSERT @r SELECT N'nível 2 não precisa ser usuário de teste', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @s); DELETE @s;
INSERT @s EXEC SIS.SIS_Testador_Gravar @IdUsuario = @Comum, @IdUsuarioAlvo = @Comum, @Testador = 0;
INSERT @r SELECT N'usuário comum não marca usuário de teste', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @s); DELETE @s;
INSERT @t EXEC SIS.SIS_Testador_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'lista de usuários de teste mostra a marca', N'1', (SELECT CAST(CAST(TESTADOR AS INT) AS NVARCHAR(1)) FROM @t WHERE ID_USUARIO = @Comum);
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'TELA', @Codigo = @Tela, @Habilitado = 1, @SoTeste = 0, @Motivo = N'teste P30: para todos';
INSERT @r SELECT N'liberada para todos', N'1|0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|' + (SELECT CAST(CAST(SO_TESTE AS INT) AS NVARCHAR(1)) FROM SIS.Item WHERE CODIGO = @Tela); DELETE @g;
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'MODULO', @Codigo = 'FIN', @Habilitado = 1, @Motivo = N'de novo';
INSERT @r SELECT N'sem mudança: Nenhuma alteração', N'1|Nenhuma alteração.', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @g); DELETE @g;

-- 6) Telas novas esperando liberação
UPDATE SIS.Item SET HABILITADO = 0, SO_TESTE = 0, DT_HABILITACAO = NULL, MOTIVO_HABILITACAO = N'' WHERE CODIGO = @Tela;
INSERT @p EXEC SIS.SIS_Habilitacao_Pendentes_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'tela nova aparece no aviso do nível 2', N'1', CAST((SELECT COUNT(*) FROM @p WHERE CODIGO = @Tela) AS NVARCHAR(5)); DELETE @p;
INSERT @p EXEC SIS.SIS_Habilitacao_Pendentes_Listar @IdUsuario = @Comum;
INSERT @r SELECT N'usuário comum não recebe o aviso', N'0', CAST((SELECT COUNT(*) FROM @p) AS NVARCHAR(5)); DELETE @p;
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'MODULOS_AVISO_TELAS_NOVAS';
INSERT @p EXEC SIS.SIS_Habilitacao_Pendentes_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'MODULOS_AVISO_TELAS_NOVAS = N: sem aviso', N'0', CAST((SELECT COUNT(*) FROM @p) AS NVARCHAR(5)); DELETE @p;
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'MODULOS_AVISO_TELAS_NOVAS';
INSERT @l EXEC SIS.SIS_Modulo_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'lista marca a tela como pendente', N'1', (SELECT CAST(CAST(PENDENTE AS INT) AS NVARCHAR(1)) FROM @l WHERE CODIGO = @Tela AND TIPO = 'TELA');
INSERT @r SELECT N'lista: BANCO precisa do FIN; FIN usado por BANCO', N'Financeiro|S', (SELECT PRECISA_DE FROM @l WHERE TIPO = 'MODULO' AND CODIGO = 'BANCO') + N'|' + (SELECT CASE WHEN USADO_POR LIKE N'%Bancos%' THEN N'S' ELSE N'N' END FROM @l WHERE TIPO = 'MODULO' AND CODIGO = 'FIN');
INSERT @r SELECT N'lista: usuários que veem o FIN', N'S', (SELECT CASE WHEN QTD_USUARIOS >= 1 THEN N'S' ELSE N'N' END FROM @l WHERE TIPO = 'MODULO' AND CODIGO = 'FIN');
DELETE @l;
INSERT @g EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = @Geral, @Tipo = 'TELA', @Codigo = @Tela, @Habilitado = 0, @Motivo = N'teste P30: ainda não';
INSERT @r SELECT N'manter desligada: sai do aviso e continua desligada', N'1|0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|'
       + (SELECT CAST(CAST(HABILITADO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN DT_HABILITACAO IS NOT NULL THEN N'S' ELSE N'N' END FROM SIS.Item WHERE CODIGO = @Tela); DELETE @g;
INSERT @p EXEC SIS.SIS_Habilitacao_Pendentes_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'revisada não volta ao aviso', N'0', CAST((SELECT COUNT(*) FROM @p WHERE CODIGO = @Tela) AS NVARCHAR(5)); DELETE @p;

-- 7) Histórico
INSERT @h EXEC SIS.SIS_Habilitacao_Historico_Listar @IdUsuario = @Geral, @Dias = 1, @Busca = N'';
INSERT @r SELECT N'histórico: desligou FIN com motivo', N'S', CASE WHEN EXISTS (SELECT 1 FROM @h WHERE TIPO = N'Módulo' AND CODIGO = 'FIN' AND ACAO = N'Desligou' AND MOTIVO = N'teste P30') THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'histórico: passou a ser só para teste e liberou', N'S|S', CASE WHEN EXISTS (SELECT 1 FROM @h WHERE TIPO = N'Tela' AND CODIGO = @Tela AND ACAO_CODIGO = 'SO_TESTE') THEN N'S' ELSE N'N' END
       + N'|' + CASE WHEN EXISTS (SELECT 1 FROM @h WHERE CODIGO = @Tela AND ACAO_CODIGO = 'LIBEROU_TODOS' AND MOTIVO = N'teste P30: para todos') THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'histórico: usuário de teste marcado', N'S', CASE WHEN EXISTS (SELECT 1 FROM @h WHERE TIPO = N'Usuário de teste' AND ACAO = N'Marcado como usuário de teste') THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'histórico: revisão sem mudar', N'S', CASE WHEN EXISTS (SELECT 1 FROM @h WHERE TIPO = N'Tela' AND CODIGO = @Tela AND ACAO_CODIGO = 'REVISOU' AND MOTIVO = N'teste P30: ainda não') THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'histórico: BANCO desligado junto com o Financeiro', N'S', CASE WHEN EXISTS (SELECT 1 FROM @h WHERE CODIGO = 'BANCO' AND ACAO_CODIGO = 'DESLIGOU' AND JUNTO_COM = N'Financeiro') THEN N'S' ELSE N'N' END;
DELETE @h;
INSERT @h EXEC SIS.SIS_Habilitacao_Historico_Listar @IdUsuario = @Geral, @Dias = 1, @Busca = N'ainda não';
INSERT @r SELECT N'histórico: busca pelo motivo', N'S', CASE WHEN EXISTS (SELECT 1 FROM @h) AND NOT EXISTS (SELECT 1 FROM @h WHERE MOTIVO NOT LIKE N'%ainda não%') THEN N'S' ELSE N'N' END;
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0|0|0', CAST((SELECT COUNT(*) FROM SIS.Modulo WHERE MOTIVO_HABILITACAO LIKE N'%teste P30%') AS NVARCHAR(5)) + N'|' + CAST((SELECT COUNT(*) FROM SIS.Usuario WHERE ID_USUARIO = @Comum AND TESTADOR = 1) AS NVARCHAR(5))
       + N'|' + CAST((SELECT COUNT(*) FROM SIS.Habilitacao_Historico WHERE MOTIVO LIKE N'%teste P30%') AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
