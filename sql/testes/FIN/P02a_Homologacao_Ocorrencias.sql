/*******************************************************************************
  Teste       : P02a - ocorrências mensais: modelo (FIN.Ocorrencia), regra de repetição
                (fn_FIN_Ocorrencia_Serie / _Datas), gravar, listar, obter e prévia
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 05/12/2026 (v1.0; v1.1 P02b: 7 ações, com GERAR). Roda no SISTEMACMJ_LOCAL e no banco do MASTER
                (precisa de um centro de custo, um parceiro e uma conta do plano ativos).
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @pv TABLE (COMPETENCIA DATE, NUMERO INT, DT_VENCIMENTO_BASE DATE, DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), PAUSADA BIT, GERADA BIT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Centro INT = (SELECT TOP 1 ID_CENTRO_CUSTO FROM CAD.Centro_Custo WHERE ATIVO = 1 ORDER BY ID_CENTRO_CUSTO);
DECLARE @Pessoa INT = (SELECT TOP 1 ID_PESSOA FROM CAD.Pessoa WHERE ATIVO = 1 ORDER BY ID_PESSOA);
DECLARE @Plano  INT = (SELECT TOP 1 ID_PLANO_CONTA FROM CAD.Plano_Conta WHERE ATIVO = 1 ORDER BY ID_PLANO_CONTA);
DECLARE @Id INT, @Comum INT, @Erro NVARCHAR(400), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);

-- 0) Estrutura
INSERT @r SELECT N'tabela, 2 funções, 4 procedures', N'1|2|4',
       CAST((SELECT COUNT(*) FROM sys.tables WHERE object_id = OBJECT_ID(N'FIN.Ocorrencia')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.objects WHERE object_id IN (OBJECT_ID(N'FIN.fn_FIN_Ocorrencia_Serie'), OBJECT_ID(N'FIN.fn_FIN_Ocorrencia_Datas'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id IN (OBJECT_ID(N'FIN.FIN_Ocorrencia_Listar'), OBJECT_ID(N'FIN.FIN_Ocorrencia_Obter'),
                                                                     OBJECT_ID(N'FIN.FIN_Ocorrencia_Previa_Listar'), OBJECT_ID(N'FIN.FIN_Ocorrencia_Gravar'))) AS NVARCHAR(5));
INSERT @r SELECT N'tela FIN_OCORRENCIA (9 ações, com as do P39a), auditoria e histórico', N'9|1|1',
       CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'FIN_OCORRENCIA' AND ia.ATIVO = 1) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.triggers WHERE parent_id = OBJECT_ID(N'FIN.Ocorrencia')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Tabela_Config WHERE TABELA = N'FIN.Ocorrencia') AS NVARCHAR(5));

-- 1) Regra de repetição (sem tabela)
INSERT @r SELECT N'mensal dia 31, 12 vezes: quantidade', N'12',
       CAST((SELECT COUNT(*) FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 31, 0, 'PARAMETRO', '2026-01-01', NULL, 12, '2026-01-01', '2030-12-01')) AS NVARCHAR(5));
INSERT @r SELECT N'dia 31: jan sáb, fev 28 sáb, mar 31, mai 31 dom (próximo útil)', N'2026-02-02|2026-03-02|2026-03-31|2026-06-01',
       (SELECT STRING_AGG(CONVERT(NVARCHAR(10), DT_VENCIMENTO, 23), N'|') WITHIN GROUP (ORDER BY COMPETENCIA)
        FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 31, 0, 'PARAMETRO', '2026-01-01', NULL, 12, '2026-01-01', '2030-12-01')
        WHERE MONTH(COMPETENCIA) IN (1, 2, 3, 5));
INSERT @r SELECT N'fevereiro: vencimento base no último dia (28)', N'2026-02-28',
       (SELECT CONVERT(NVARCHAR(10), DT_VENCIMENTO_BASE, 23) FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 31, 0, 'PARAMETRO', '2026-01-01', NULL, NULL, '2026-02-01', '2026-02-01'));
INSERT @r SELECT N'bimestral a partir de jan: jan, mar, mai (vezes 1, 2, 3)', N'2026-01|1;2026-03|2;2026-05|3',
       (SELECT STRING_AGG(LEFT(CONVERT(NVARCHAR(10), COMPETENCIA, 23), 7) + N'|' + CAST(NUMERO AS NVARCHAR(3)), N';') WITHIN GROUP (ORDER BY COMPETENCIA)
        FROM FIN.fn_FIN_Ocorrencia_Serie('R', 'BIMESTRAL', 10, 0, 'MANTER', '2026-01-01', NULL, NULL, '2026-01-01', '2026-06-01'));
INSERT @r SELECT N'trimestral começando em fev, olhando de jun: ago é a vez 3', N'2026-08|3',
       (SELECT TOP 1 LEFT(CONVERT(NVARCHAR(10), COMPETENCIA, 23), 7) + N'|' + CAST(NUMERO AS NVARCHAR(3))
        FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'TRIMESTRAL', 10, 0, 'MANTER', '2026-02-01', NULL, NULL, '2026-06-15', '2027-06-01') ORDER BY COMPETENCIA);
INSERT @r SELECT N'vence 1 mês depois: competência nov, dia 10 → 10/12', N'2026-12-10',
       (SELECT CONVERT(NVARCHAR(10), DT_VENCIMENTO, 23) FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 10, 1, 'PARAMETRO', '2026-11-01', NULL, NULL, '2026-11-01', '2026-11-01'));
INSERT @r SELECT N'fim em mar e 3 vezes limitam a série', N'3|3',
       CAST((SELECT COUNT(*) FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 5, 0, 'MANTER', '2026-01-01', '2026-03-01', NULL, '2026-01-01', '2027-12-01')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 5, 0, 'MANTER', '2026-01-01', NULL, 3, '2026-01-01', '2027-12-01')) AS NVARCHAR(5));
INSERT @r SELECT N'Natal com ANTERIOR → 24/12; MANTER → 25/12', N'2026-12-24|2026-12-25',
       (SELECT CONVERT(NVARCHAR(10), DT_VENCIMENTO, 23) FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 25, 0, 'ANTERIOR', '2026-12-01', NULL, NULL, '2026-12-01', '2026-12-01')) + N'|'
     + (SELECT CONVERT(NVARCHAR(10), DT_VENCIMENTO, 23) FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 25, 0, 'MANTER', '2026-12-01', NULL, NULL, '2026-12-01', '2026-12-01'));

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('FIN_OCORRENCIA', 'FIN_PAGAR', 'FIN_RECEBER');
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN');
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL)
SELECT 'hml.p02a', N'Homologação P02a', p.ID_PERFIL FROM SIS.Perfil p WHERE p.NOME = N'Consulta' AND p.NIVEL_ADMIN = 0;
SET @Comum = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'hml.p02a');
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, ia.ID_ITEM_ACAO, 'R' FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'FIN_OCORRENCIA';

-- 2) Gravar
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02a energia', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 350.00, @ValorEstimado = 1, @DiaVencimento = 31, @CompetenciaInicio = '2026-01-15';
SET @Id = (SELECT ID FROM @g);
INSERT @r SELECT N'incluir: grava, início no dia 1º, empresa do centro, atualiza valor = sim', N'1|2026-01-01|S|1|ATIVA',
       (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|'
     + (SELECT CONVERT(NVARCHAR(10), o.COMPETENCIA_INICIO, 23) + N'|' + CASE WHEN o.ID_EMPRESA = c.ID_EMPRESA THEN N'S' ELSE N'N' END + N'|'
             + CAST(CAST(o.ATUALIZA_VALOR AS INT) AS NVARCHAR(1)) + N'|' + o.SITUACAO
        FROM FIN.Ocorrencia o JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = o.ID_CENTRO_CUSTO WHERE o.ID_OCORRENCIA = @Id); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'', @Tipo = 'P', @IdCentroCusto = @Centro, @IdPessoa = @Pessoa,
     @IdPlanoConta = @Plano, @Valor = 1, @DiaVencimento = 5, @CompetenciaInicio = '2026-01-01';
INSERT @r SELECT N'sem descrição: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02a x', @Tipo = 'P', @IdPessoa = @Pessoa,
     @IdPlanoConta = @Plano, @Valor = 1, @DiaVencimento = 5, @CompetenciaInicio = '2026-01-01';
INSERT @r SELECT N'sem centro de custo: recusa', N'0|Escolha o centro de custo (obra ou setor).', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02a x', @Tipo = 'P', @IdCentroCusto = @Centro, @IdPessoa = @Pessoa,
     @IdPlanoConta = @Plano, @Valor = 0, @DiaVencimento = 5, @CompetenciaInicio = '2026-01-01';
INSERT @r SELECT N'valor zero: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02a x', @Tipo = 'P', @IdCentroCusto = @Centro, @IdPessoa = @Pessoa,
     @IdPlanoConta = @Plano, @Valor = 1, @DiaVencimento = 5, @CompetenciaInicio = '2026-05-01', @CompetenciaFim = '2026-03-01';
INSERT @r SELECT N'fim antes do início: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02a x', @Tipo = 'P', @IdCentroCusto = @Centro, @IdPessoa = @Pessoa,
     @IdPlanoConta = @Plano, @Valor = 1, @DiaVencimento = 5, @CompetenciaInicio = '2026-01-01', @Situacao = 'PAUSADA', @MotivoSituacao = N'motivo de teste';
INSERT @r SELECT N'nova já pausada: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Comum, @Descricao = N'teste P02a comum', @Tipo = 'P', @IdCentroCusto = @Centro, @IdPessoa = @Pessoa,
     @IdPlanoConta = @Plano, @Valor = 1, @DiaVencimento = 5, @CompetenciaInicio = '2026-01-01';
INSERT @r SELECT N'usuário sem permissão: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;

-- 3) Pausa
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @IdOcorrencia = @Id, @Descricao = N'teste P02a energia', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 350.00, @ValorEstimado = 1, @DiaVencimento = 31, @CompetenciaInicio = '2026-01-01', @Situacao = 'PAUSADA';
INSERT @r SELECT N'pausar sem motivo: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @IdOcorrencia = @Id, @Descricao = N'teste P02a energia', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 350.00, @ValorEstimado = 1, @DiaVencimento = 31, @CompetenciaInicio = '2026-01-01',
     @Situacao = 'PAUSADA', @PausadaAte = '2026-04-20', @MotivoSituacao = N'escritório fechado na reforma';
INSERT @r SELECT N'pausar até abr (dia 1º): jan-mar pausados, abr não', N'1|2026-04-01|1|1|1|0',
       (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g) + N'|'
     + (SELECT CONVERT(NVARCHAR(10), PAUSADA_ATE, 23) FROM FIN.Ocorrencia WHERE ID_OCORRENCIA = @Id) + N'|'
     + (SELECT STRING_AGG(CAST(CAST(PAUSADA AS INT) AS NVARCHAR(1)), N'|') WITHIN GROUP (ORDER BY COMPETENCIA)
        FROM FIN.fn_FIN_Ocorrencia_Datas('2026-01-01', '2026-04-01') WHERE ID_OCORRENCIA = @Id); DELETE @g;

-- 4) Série já gerada (simula a geração da P02b)
UPDATE FIN.Ocorrencia SET SITUACAO = 'ATIVA', PAUSADA_ATE = NULL, MOTIVO_SITUACAO = N'', QTD_GERADAS = 2, ULTIMA_COMPETENCIA = '2026-02-01' WHERE ID_OCORRENCIA = @Id;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @IdOcorrencia = @Id, @Descricao = N'teste P02a energia', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 350.00, @Frequencia = 'BIMESTRAL', @DiaVencimento = 31, @CompetenciaInicio = '2026-01-01';
INSERT @r SELECT N'já gerada: mudar a frequência é recusado', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @IdOcorrencia = @Id, @Descricao = N'teste P02a energia', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 350.00, @DiaVencimento = 31, @CompetenciaInicio = '2026-01-01', @CompetenciaFim = '2026-01-01';
INSERT @r SELECT N'já gerada: fim antes do último mês gerado é recusado', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @IdOcorrencia = @Id, @Descricao = N'teste P02a energia', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 350.00, @DiaVencimento = 31, @CompetenciaInicio = '2026-01-01', @QtdVezes = 1;
INSERT @r SELECT N'já gerada: vezes abaixo das geradas é recusado', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @IdOcorrencia = @Id, @Descricao = N'teste P02a energia', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 410.50, @DiaVencimento = 31, @CompetenciaInicio = '2026-01-01';
INSERT @r SELECT N'já gerada: valor novo grava e avisa que os gerados não mudam', N'1|S|410.50|2',
       (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%não mudaram%' THEN N'S' ELSE N'N' END FROM @g) + N'|'
     + (SELECT CAST(VALOR AS NVARCHAR(20)) + N'|' + CAST(QTD_GERADAS AS NVARCHAR(5)) FROM FIN.Ocorrencia WHERE ID_OCORRENCIA = @Id); DELETE @g;

-- 5) Listar, obter, prévia
CREATE TABLE #l (ID_OCORRENCIA INT, DESCRICAO NVARCHAR(80), TIPO CHAR(1), ID_EMPRESA INT, EMPRESA NVARCHAR(200), ID_CENTRO_CUSTO INT, CENTRO_CUSTO NVARCHAR(300),
                 ID_PESSOA INT, PARCEIRO NVARCHAR(200), ID_PLANO_CONTA INT, PLANO_CONTA NVARCHAR(300), VALOR DECIMAL(18,2), VALOR_ESTIMADO BIT, FREQUENCIA VARCHAR(10),
                 DIA_VENCIMENTO TINYINT, SITUACAO VARCHAR(10), PAUSADA_ATE DATE, GERACAO_AUTOMATICA BIT, ATUALIZA_VALOR BIT, ULTIMA_COMPETENCIA DATE,
                 QTD_GERADAS SMALLINT, PROXIMA_COMPETENCIA DATE, PROXIMO_VENCIMENTO DATE);
INSERT #l EXEC FIN.FIN_Ocorrencia_Listar @IdUsuario = @Geral, @Busca = N'teste P02a';
INSERT @r SELECT N'lista: aparece, com nomes e a próxima competência do mês atual em diante', N'1|S|' + CONVERT(NVARCHAR(10), @Mes, 23),
       CAST((SELECT COUNT(*) FROM #l) AS NVARCHAR(5)) + N'|'
     + (SELECT CASE WHEN PARCEIRO <> N'' AND PLANO_CONTA <> N'' AND CENTRO_CUSTO <> N'' THEN N'S' ELSE N'N' END + N'|' + ISNULL(CONVERT(NVARCHAR(10), PROXIMA_COMPETENCIA, 23), N'-') FROM #l);
DROP TABLE #l;
SET @Erro = N'';
BEGIN TRY
    EXEC FIN.FIN_Ocorrencia_Listar @IdUsuario = @Comum;
END TRY
BEGIN CATCH
    SET @Erro = CAST(ERROR_NUMBER() AS NVARCHAR(10));
END CATCH;
INSERT @r SELECT N'lista sem permissão: 50001', N'50001', @Erro;
INSERT @pv EXEC FIN.FIN_Ocorrencia_Previa_Listar @IdUsuario = @Geral, @IdOcorrencia = @Id, @Qtd = 6;
INSERT @r SELECT N'prévia da ocorrência: 6 meses a partir do atual', N'6|' + CONVERT(NVARCHAR(10), @Mes, 23),
       CAST((SELECT COUNT(*) FROM @pv) AS NVARCHAR(5)) + N'|' + (SELECT CONVERT(NVARCHAR(10), MIN(COMPETENCIA), 23) FROM @pv); DELETE @pv;
INSERT @pv EXEC FIN.FIN_Ocorrencia_Previa_Listar @IdUsuario = @Geral, @Qtd = 4, @Tipo = 'R', @Frequencia = 'ANUAL', @DiaVencimento = 15,
     @CompetenciaInicio = '2027-03-10', @Valor = 1200;
INSERT @r SELECT N'prévia de ficha não gravada (anual, mar/2027): 4 anos, sem gravar', N'4|2027-03-01|2030-03-01|1200.00|0',
       CAST((SELECT COUNT(*) FROM @pv) AS NVARCHAR(5)) + N'|' + (SELECT CONVERT(NVARCHAR(10), MIN(COMPETENCIA), 23) + N'|' + CONVERT(NVARCHAR(10), MAX(COMPETENCIA), 23)
             + N'|' + CAST(MAX(VALOR) AS NVARCHAR(20)) FROM @pv) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE DESCRICAO = N'(simulação)') AS NVARCHAR(5)); DELETE @pv;
INSERT @r SELECT N'auditoria da ocorrência gravada', N'S',
       CASE WHEN EXISTS (SELECT 1 FROM SIS.Auditoria a WHERE a.TABELA LIKE N'%Ocorrencia%' AND a.ID_REGISTRO = @Id) THEN N'S' ELSE N'N' END;
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0', CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE DESCRICAO LIKE N'teste P02a%') AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
