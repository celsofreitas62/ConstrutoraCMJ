/*******************************************************************************
  Teste       : P01b - tela Cadastros › Feriados (listar por ano, gravar, situação
                e refazer do calendário, rotina mensal com aviso, parâmetro CALENDARIO_*)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 05/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER.
  Observação  : não muda nada (tudo desfeito com ROLLBACK). Precisa de um
                administrador geral (nível 2) ativo; cria, dentro da transação, um
                usuário comum do perfil Consulta.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @f TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD INT);
DECLARE @p TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_PARAMETRO INT);
DECLARE @l TABLE (ID_FERIADO INT, CODIGO VARCHAR(30), DESCRICAO NVARCHAR(80), TIPO VARCHAR(6), DIA TINYINT, MES TINYINT, DIAS_PASCOA SMALLINT,
                  DT_FERIADO DATE, REGRA NVARCHAR(120), DT_NO_ANO DATE, VALE_NO_ANO BIT, DIA_SEMANA NVARCHAR(15), ABRANGENCIA VARCHAR(10),
                  UF CHAR(2), MUNICIPIO NVARCHAR(60), BANCO_FECHA BIT, EMPRESA_FECHA BIT, ANO_INICIO SMALLINT, ANO_FIM SMALLINT,
                  OBSERVACAO NVARCHAR(400), SISTEMA BIT, ATIVO BIT, ULTIMO_USUARIO NVARCHAR(100), DT_ULTIMA_ALTERACAO DATETIME2(0));
DECLARE @s TABLE (DT_INICIO DATE, DT_FIM DATE, ANOS_FRENTE INT, ANOS_MINIMO INT, AVISO BIT, MENSAGEM_AVISO NVARCHAR(400), DT_GERACAO DATETIME2(0),
                  PODE_REFAZER BIT, ROTINA_ATIVA BIT, ROTINA_PROXIMA DATETIME2(0), ROTINA_ULTIMA DATETIME2(0), ROTINA_RESULTADO VARCHAR(10));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Comum INT, @Id INT, @Erro NVARCHAR(400), @Natal INT = (SELECT ID_FERIADO FROM SIS.Feriado WHERE CODIGO = 'NATAL');

-- 0) Estrutura e carga
INSERT @r SELECT N'procedures novas', N'6',
       CAST((SELECT COUNT(*) FROM sys.procedures p WHERE p.object_id IN (OBJECT_ID(N'SIS.SIS_Feriado_Listar'), OBJECT_ID(N'SIS.SIS_Feriado_Gravar'),
             OBJECT_ID(N'SIS.SIS_Calendario_Situacao_Obter'), OBJECT_ID(N'SIS.SIS_Calendario_Refazer'), OBJECT_ID(N'SIS.SIS_Calendario_Processar'),
             OBJECT_ID(N'SIS.SIS_Calendario_Gerar'))) AS NVARCHAR(5));
INSERT @r SELECT N'tela CAD_FERIADO com 8 ações (saídas da P39)', N'8',
       CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'CAD_FERIADO' AND ia.ATIVO = 1) AS NVARCHAR(5));
INSERT @r SELECT N'rotina mensal CALENDARIO_ESTENDER dia 1, ativa, próxima marcada', N'MENSAL|1|1|S',
       (SELECT FREQUENCIA + N'|' + CAST(DIA_MES AS NVARCHAR(2)) + N'|' + CAST(CAST(ATIVA AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN PROXIMA_EXECUCAO IS NOT NULL THEN N'S' ELSE N'N' END
        FROM SIS.Rotina WHERE CODIGO = 'CALENDARIO_ESTENDER');
INSERT @r SELECT N'grupo SISTEMA_AVISO com 2 destinatários', N'2',
       CAST((SELECT COUNT(*) FROM SIS.Grupo_Email_Destinatario d JOIN SIS.Grupo_Email g ON g.ID_GRUPO_EMAIL = d.ID_GRUPO_EMAIL WHERE g.CODIGO = 'SISTEMA_AVISO') AS NVARCHAR(5));
INSERT @r SELECT N'parâmetros CALENDARIO_AVISO_*, dica do e-mail, histórico da tabela', N'2|1|1',
       CAST((SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE IN ('CALENDARIO_AVISO_ANOS', 'CALENDARIO_AVISO_GRUPO')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Email_Tipo_Dica WHERE TIPO = 'CALENDARIO_AVISO') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Tabela_Config WHERE TABELA = N'SIS.Feriado' AND PERMITE_DESFAZER = 1) AS NVARCHAR(5));

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'CAD_FERIADO';
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO = 'CAD';
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL)
SELECT 'hml.p01b', N'Homologação P01b', p.ID_PERFIL FROM SIS.Perfil p WHERE p.NOME = N'Consulta' AND p.NIVEL_ADMIN = 0;
SET @Comum = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'hml.p01b');
-- Sem nenhuma ação na tela, seja qual for o perfil Consulta deste banco (restrição individual)
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, ia.ID_ITEM_ACAO, 'R' FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'CAD_FERIADO';

-- 1) Listar
INSERT @l EXEC SIS.SIS_Feriado_Listar @IdUsuario = @Geral, @Ano = 2026;
INSERT @r SELECT N'2026: 16 feriados, o 1º é 01/01 quinta-feira', N'16|2026-01-01|quinta-feira',
       CAST((SELECT COUNT(*) FROM @l) AS NVARCHAR(5)) + N'|' + (SELECT TOP 1 CONVERT(NVARCHAR(10), DT_NO_ANO, 23) + N'|' + DIA_SEMANA FROM @l ORDER BY DT_NO_ANO);
INSERT @r SELECT N'regras em texto (Natal, Carnaval, Corpus Christi)', N'Todo ano em 25/12|48 dias antes da Páscoa|60 dias depois da Páscoa',
       (SELECT REGRA FROM @l WHERE CODIGO = 'NATAL') + N'|' + (SELECT REGRA FROM @l WHERE CODIGO = 'CARNAVAL_SEGUNDA') + N'|' + (SELECT REGRA FROM @l WHERE CODIGO = 'CORPUS_CHRISTI');
DELETE @l;
INSERT @l EXEC SIS.SIS_Feriado_Listar @IdUsuario = @Geral, @Ano = 2023;
INSERT @r SELECT N'2023: 20/11 não vale (desde 2024)', N'0|Todo ano em 20/11 (desde 2024)',
       (SELECT CAST(CAST(VALE_NO_ANO AS INT) AS NVARCHAR(1)) + N'|' + REGRA FROM @l WHERE CODIGO = 'CONSCIENCIA_NEGRA');
DELETE @l;
SET @Erro = N'';
BEGIN TRY
    INSERT @l EXEC SIS.SIS_Feriado_Listar @IdUsuario = @Comum, @Ano = 2026;
END TRY
BEGIN CATCH
    SET @Erro = CAST(ERROR_NUMBER() AS NVARCHAR(10));
END CATCH;
INSERT @r SELECT N'usuário sem permissão: lista recusada', N'50001', @Erro;

-- 2) Gravar
INSERT @g EXEC SIS.SIS_Feriado_Gravar @IdUsuario = @Geral, @Descricao = N'teste P01b recesso', @Tipo = 'DATA', @DtFeriado = '2026-12-24',
     @Abrangencia = 'EMPRESA', @BancoFecha = 0, @EmpresaFecha = 1;
SET @Id = (SELECT ID FROM @g);
INSERT @r SELECT N'incluir recesso: grava e refaz o calendário', N'1|1|0',
       (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|'
     + (SELECT CAST(CAST(UTIL_BANCO AS INT) AS NVARCHAR(1)) + N'|' + CAST(CAST(UTIL_EMPRESA AS INT) AS NVARCHAR(1)) FROM SIS.Calendario WHERE DT = '2026-12-24'); DELETE @g;
INSERT @g EXEC SIS.SIS_Feriado_Gravar @IdUsuario = @Geral, @Descricao = N'teste P01b de novo', @Tipo = 'DATA', @DtFeriado = '2026-12-24', @Abrangencia = 'EMPRESA';
INSERT @r SELECT N'mesma data de outro feriado ativo: recusa', N'0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%teste P01b recesso%' THEN N'S' ELSE N'N' END FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Feriado_Gravar @IdUsuario = @Geral, @Descricao = N'teste P01b bissexto', @Tipo = 'FIXO', @Dia = 29, @Mes = 2;
INSERT @r SELECT N'29/02 todo ano: recusa', N'0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%Data única%' THEN N'S' ELSE N'N' END FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Feriado_Gravar @IdUsuario = @Geral, @Descricao = N'teste P01b municipal', @Tipo = 'FIXO', @Dia = 3, @Mes = 3, @Abrangencia = 'MUNICIPAL', @Uf = 'MG';
INSERT @r SELECT N'municipal sem município: recusa', N'0|Informe o município.', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Feriado_Gravar @IdUsuario = @Geral, @Descricao = N'teste P01b sem marca', @Tipo = 'FIXO', @Dia = 3, @Mes = 3, @BancoFecha = 0, @EmpresaFecha = 0;
INSERT @r SELECT N'sem banco fecha nem empresa fecha: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Feriado_Gravar @IdUsuario = @Geral, @IdFeriado = @Natal, @Descricao = N'Natal', @Tipo = 'FIXO', @Dia = 26, @Mes = 12;
INSERT @r SELECT N'feriado do sistema: mudar a data é recusado', N'0|S', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'Feriado do sistema%' THEN N'S' ELSE N'N' END FROM @g); DELETE @g;
INSERT @g EXEC SIS.SIS_Feriado_Gravar @IdUsuario = @Geral, @IdFeriado = @Natal, @Descricao = N'Natal (teste P01b)', @Tipo = 'FIXO', @Dia = 25, @Mes = 12,
     @BancoFecha = 1, @EmpresaFecha = 0, @Ativo = 1;
INSERT @r SELECT N'feriado do sistema: troca descrição e "empresa fecha"', N'1|1|0',
       (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2026-12-25', 'EMPRESA') AS NVARCHAR(1)) + N'|'
     + CAST(SIS.fn_SIS_Dia_Util('2026-12-25', 'BANCO') AS NVARCHAR(1)); DELETE @g;
INSERT @g EXEC SIS.SIS_Feriado_Gravar @IdUsuario = @Geral, @IdFeriado = @Natal, @Descricao = N'Natal', @Tipo = 'FIXO', @Dia = 25, @Mes = 12, @Ativo = 0;
INSERT @r SELECT N'feriado do sistema: desativar', N'1|1', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2026-12-25', 'BANCO') AS NVARCHAR(1)); DELETE @g;
INSERT @g EXEC SIS.SIS_Feriado_Gravar @IdUsuario = @Comum, @Descricao = N'teste P01b comum', @Tipo = 'FIXO', @Dia = 3, @Mes = 3;
INSERT @r SELECT N'usuário sem permissão: gravar recusado', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @r SELECT N'auditoria do feriado gravada', N'S',
       CASE WHEN EXISTS (SELECT 1 FROM SIS.Auditoria a WHERE a.TABELA LIKE N'%Feriado%' AND a.ID_REGISTRO = @Id) THEN N'S' ELSE N'N' END;

-- 3) Situação e refazer
INSERT @s EXEC SIS.SIS_Calendario_Situacao_Obter @IdUsuario = @Geral;
INSERT @r SELECT N'situação: 15 anos à frente, sem aviso, admin pode refazer', N'15|0|1|1',
       (SELECT CAST(ANOS_FRENTE AS NVARCHAR(5)) + N'|' + CAST(CAST(AVISO AS INT) AS NVARCHAR(1)) + N'|' + CAST(CAST(PODE_REFAZER AS INT) AS NVARCHAR(1))
             + N'|' + CAST(CAST(ROTINA_ATIVA AS INT) AS NVARCHAR(1)) FROM @s); DELETE @s;
UPDATE SIS.Parametro SET VALOR = N'20' WHERE CHAVE = 'CALENDARIO_AVISO_ANOS';
INSERT @s EXEC SIS.SIS_Calendario_Situacao_Obter @IdUsuario = @Geral;
INSERT @r SELECT N'situação: mínimo 20 anos liga o aviso', N'1|S', (SELECT CAST(CAST(AVISO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM_AVISO LIKE N'%Refazer calendário%' THEN N'S' ELSE N'N' END FROM @s); DELETE @s;
INSERT @f EXEC SIS.SIS_Calendario_Refazer @IdUsuario = @Geral;
INSERT @r SELECT N'refazer pelo administrador', N'1', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @f); DELETE @f;
DELETE up FROM SIS.Usuario_Permissao up JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = up.ID_ITEM_ACAO JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO WHERE up.ID_USUARIO = @Comum AND i.CODIGO = 'CAD_FERIADO' AND a.CODIGO = 'VER';
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, ia.ID_ITEM_ACAO, 'C' FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
WHERE i.CODIGO = 'CAD_FERIADO' AND a.CODIGO = 'VER';
INSERT @f EXEC SIS.SIS_Calendario_Refazer @IdUsuario = @Comum;
INSERT @r SELECT N'refazer por usuário comum (só VER): recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @f); DELETE @f;

-- 4) Rotina mensal com aviso (calendário "curto" pelo mínimo de 20 anos)
EXEC SIS.SIS_Calendario_Processar @bRunLocal = 1;
INSERT @r SELECT N'rotina: e-mail de aviso na fila', N'S',
       CASE WHEN EXISTS (SELECT 1 FROM SIS.Email_Fila e WHERE e.TIPO = 'CALENDARIO_AVISO' AND e.DT_CRIACAO >= DATEADD(MINUTE, -5, SYSDATETIME())) THEN N'S' ELSE N'N' END;

-- 5) Parâmetro CALENDARIO_* refaz o calendário
INSERT @p EXEC SIS.SIS_Parametro_Gravar @IdUsuario = @Geral, @Chave = 'CALENDARIO_SABADO_EMPRESA', @Valor = N'S';
INSERT @r SELECT N'parâmetro do sábado refaz o calendário', N'1|S|1',
       (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%calendário%' THEN N'S' ELSE N'N' END FROM @p) + N'|'
     + (SELECT CAST(CAST(UTIL_EMPRESA AS INT) AS NVARCHAR(1)) FROM SIS.Calendario WHERE DT = '2026-12-05'); DELETE @p;
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0|1|N|5',
       CAST((SELECT COUNT(*) FROM SIS.Feriado WHERE DESCRICAO LIKE N'%teste P01b%') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Feriado WHERE CODIGO = 'NATAL' AND ATIVO = 1 AND EMPRESA_FECHA = 1) AS NVARCHAR(5)) + N'|'
     + (SELECT CAST(VALOR AS NVARCHAR(5)) FROM SIS.Parametro WHERE CHAVE = 'CALENDARIO_SABADO_EMPRESA') + N'|'
     + (SELECT CAST(VALOR AS NVARCHAR(5)) FROM SIS.Parametro WHERE CHAVE = 'CALENDARIO_AVISO_ANOS');

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
