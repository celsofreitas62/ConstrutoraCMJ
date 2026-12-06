/*******************************************************************************
  Teste       : P02e2 - projeção das ocorrências mensais na agenda (lista,
                resumo e calendário): meses não gerados entram calculados na
                hora, travados (sem lançamento), sem atraso; pausada, encerrada,
                mês do Access e mês já gerado não entram; liga/desliga e
                preferência; filtros de tipo e texto; totais batendo.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 06/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER
                (precisa de um centro de custo, um parceiro e uma conta do plano ativos).
  Observação  : não muda nada (tudo desfeito com ROLLBACK). As outras ocorrências do
                banco ficam encerradas só dentro da transação.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(150), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @res TABLE (DE DATE, ATE DATE, HOJE DATE, PERIODO_MAX_DIAS INT, ATUALIZAR_MINUTOS INT, VER_PAGAR BIT, VER_RECEBER BIT, VER_TOTAIS BIT, PODE_EXPORTAR BIT, PODE_INCLUIR_PAGAR BIT,
                    PODE_INCLUIR_RECEBER BIT, PODE_EXTRATO BIT, PODE_CAIXA BIT, PODE_TRANSFERIR BIT, INCLUI_REALIZADO BIT, SALDO_ACUMULADO BIT, INCLUI_PROJECAO BIT,
                    QTD_PAGAR INT, QTD_RECEBER INT, QTD_PREVISAO INT, QTD_PROJECAO INT, PROJECAO_D DECIMAL(18,2), PROJECAO_C DECIMAL(18,2),
                    TOTAL_D DECIMAL(18,2), TOTAL_C DECIMAL(18,2), SALDO DECIMAL(18,2),
                    REALIZADO_D DECIMAL(18,2), REALIZADO_C DECIMAL(18,2), ATRASO_QTD_PAGAR INT, ATRASO_QTD_RECEBER INT, ATRASO_D DECIMAL(18,2),
                    ATRASO_C DECIMAL(18,2), SALDO_CONTAS_HOJE DECIMAL(18,2), SALDO_PREVISTO_FIM DECIMAL(18,2));
DECLARE @per TABLE (ORDEM INT, INICIO DATE, FIM DATE, TEM_HOJE BIT, QTD_PAGAR INT, QTD_RECEBER INT, QTD_VENCIDAS INT, QTD_PREVISAO INT, QTD_PROJECAO INT,
                    TOTAL_D DECIMAL(18,2), TOTAL_C DECIMAL(18,2), SALDO DECIMAL(18,2), SALDO_PREVISTO DECIMAL(18,2));
DECLARE @lis TABLE (ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, TIPO CHAR(1), DT_VENCIMENTO DATE, NUMERO SMALLINT, QTD_PARCELAS SMALLINT, SITUACAO VARCHAR(10),
                    PREVISAO BIT, PROJECAO BIT, ID_OCORRENCIA INT, COMPETENCIA DATE, VENCIDA BIT, DIAS_ATRASO INT, VALOR DECIMAL(18,2), SALDO_ABERTO DECIMAL(18,2), VALOR_REALIZADO DECIMAL(18,2),
                    VALOR_AGENDA DECIMAL(18,2), ID_EMPRESA INT, EMPRESA_NOME NVARCHAR(200), ID_PESSOA INT, PESSOA_NOME NVARCHAR(200), HISTORICO NVARCHAR(200),
                    DOCUMENTO NVARCHAR(40), CENTRO_CODIGO NVARCHAR(20), CENTRO_DESCRICAO NVARCHAR(200), TOTAL_LINHAS INT, PAGINA INT, POR_PAGINA INT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Centro INT = (SELECT TOP 1 ID_CENTRO_CUSTO FROM CAD.Centro_Custo WHERE ATIVO = 1 AND DT_EXCLUSAO IS NULL ORDER BY ID_CENTRO_CUSTO);
DECLARE @Pessoa INT = (SELECT TOP 1 ID_PESSOA FROM CAD.Pessoa WHERE ATIVO = 1 AND DT_EXCLUSAO IS NULL ORDER BY ID_PESSOA);
DECLARE @Plano  INT = (SELECT TOP 1 ID_PLANO_CONTA FROM CAD.Plano_Conta WHERE ATIVO = 1 AND DT_EXCLUSAO IS NULL ORDER BY ID_PLANO_CONTA);
DECLARE @Hoje DATE = CAST(SYSDATETIME() AS DATE);
DECLARE @Mes DATE = DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1);
DECLARE @Mes1 DATE = DATEADD(MONTH, 1, @Mes), @Mes2 DATE = DATEADD(MONTH, 2, @Mes), @Mes3 DATE = DATEADD(MONTH, 3, @Mes), @Ini DATE = DATEADD(MONTH, -2, @Mes);
DECLARE @Ate DATE = EOMONTH(@Mes3), @FimMes1 DATE = EOMONTH(@Mes1);
DECLARE @A INT, @B INT, @C INT, @D INT, @E INT, @Ok BIT, @Msg NVARCHAR(400), @Qtd INT, @Esperado INT;

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('FIN_OCORRENCIA', 'FIN_PAGAR', 'FIN_RECEBER', 'FIN_AGENDA');
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN');
UPDATE FIN.Ocorrencia SET SITUACAO = 'ENCERRADA', PAUSADA_ATE = NULL, MOTIVO_SITUACAO = N'fora do teste P02e2' WHERE SITUACAO <> 'ENCERRADA';
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'INICIO_INCLUI_PROJECAO_PADRAO';
DELETE up FROM SIS.Usuario_Preferencia up JOIN SIS.Preferencia p ON p.ID_PREFERENCIA = up.ID_PREFERENCIA WHERE p.CODIGO = 'INICIO_INCLUI_PROJECAO' AND up.ID_USUARIO = @Geral;

-- A: a pagar todo dia 10; B: a receber todo dia 20; C: pausada até o mês +2; D: veio do Access até o mês +1; E: encerrada
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02e2 energia', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 100.00, @DiaVencimento = 10, @CompetenciaInicio = @Ini, @Documento = N'UC9';
SET @A = (SELECT ID FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02e2 aluguel', @Tipo = 'R', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 2000.00, @DiaVencimento = 20, @CompetenciaInicio = @Ini;
SET @B = (SELECT ID FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02e2 pausada', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 30.00, @DiaVencimento = 25, @CompetenciaInicio = @Ini;
SET @C = (SELECT ID FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02e2 access', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 40.00, @DiaVencimento = 25, @CompetenciaInicio = @Ini;
SET @D = (SELECT ID FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02e2 encerrada', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 50.00, @DiaVencimento = 25, @CompetenciaInicio = @Ini;
SET @E = (SELECT ID FROM @g); DELETE @g;
UPDATE FIN.Ocorrencia SET SITUACAO = 'PAUSADA', PAUSADA_ATE = @Mes2, MOTIVO_SITUACAO = N'teste' WHERE ID_OCORRENCIA = @C;
UPDATE FIN.Ocorrencia SET COMPETENCIA_ACCESS_ATE = @Mes1 WHERE ID_OCORRENCIA = @D;
UPDATE FIN.Ocorrencia SET SITUACAO = 'ENCERRADA', MOTIVO_SITUACAO = N'teste' WHERE ID_OCORRENCIA = @E;
INSERT @r SELECT N'cinco ocorrências de teste gravadas', N'S', CASE WHEN @A IS NOT NULL AND @B IS NOT NULL AND @C IS NOT NULL AND @D IS NOT NULL AND @E IS NOT NULL THEN N'S' ELSE N'N' END;

-- 1) Lista com a projeção (preferência padrão S): uma linha por mês ainda não gerado, vencimento de hoje em diante
INSERT @lis EXEC FIN.FIN_Agenda_Listar @IdUsuario = @Geral, @De = @Ini, @Ate = @Ate, @PorPagina = 1000;
SET @Esperado = (SELECT COUNT(*) FROM FIN.fn_FIN_Ocorrencia_Datas(@Mes, @Mes3) d WHERE d.ID_OCORRENCIA = @A AND d.DT_VENCIMENTO >= @Hoje);
INSERT @r SELECT N'A: um mês projetado por competência, de hoje em diante (nada antes de hoje)', CAST(@Esperado AS NVARCHAR(5)) + N'|0',
       CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @A) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1 AND (DT_VENCIMENTO < @Hoje OR COMPETENCIA < @Mes)) AS NVARCHAR(5));
INSERT @r SELECT N'linha projetada: sem lançamento, PROJECAO, não vencida, valor e histórico do mês', N'0|PROJECAO|0|100.00|S|UC9',
       N''
     + (SELECT TOP 1 N'0|' + SITUACAO + N'|' + CAST(CAST(VENCIDA AS INT) AS NVARCHAR(1)) + N'|' + CAST(VALOR_AGENDA AS NVARCHAR(20)) + N'|'
             + CASE WHEN HISTORICO = N'teste P02e2 energia ' + RIGHT(CONVERT(NVARCHAR(10), COMPETENCIA, 103), 7) THEN N'S' ELSE HISTORICO END + N'|' + DOCUMENTO
        FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @A AND ID_LANCAMENTO IS NULL AND ID_PARCELA IS NULL ORDER BY DT_VENCIMENTO);
INSERT @r SELECT N'B a receber projetada; pausada só depois da pausa; Access só depois do último mês; encerrada nunca',
       N'S|0|0|0',
       CASE WHEN EXISTS (SELECT 1 FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @B AND TIPO = 'R') THEN N'S' ELSE N'N' END + N'|'
     + CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @C AND COMPETENCIA < @Mes2) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @D AND COMPETENCIA <= @Mes1) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @E) AS NVARCHAR(5));
INSERT @r SELECT N'pausada volta no mês da pausa; Access volta depois do último mês', N'2|2',
       CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @C) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @D) AS NVARCHAR(5));

-- 2) Resumo e calendário batem com a lista
INSERT @res EXEC FIN.FIN_Agenda_Resumo @IdUsuario = @Geral, @De = @Ini, @Ate = @Ate;
INSERT @per EXEC FIN.FIN_Agenda_Periodos @IdUsuario = @Geral, @De = @Ini, @Ate = @Ate, @Agrupamento = 'MES';
INSERT @r SELECT N'resumo: preferência ligada, quantidade e totais da projeção iguais à lista', N'1|S|S|S',
       (SELECT CAST(CAST(INCLUI_PROJECAO AS INT) AS NVARCHAR(1)) + N'|'
             + CASE WHEN QTD_PROJECAO = (SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1) THEN N'S' ELSE CAST(QTD_PROJECAO AS NVARCHAR(5)) END + N'|'
             + CASE WHEN PROJECAO_D = (SELECT ISNULL(SUM(VALOR_AGENDA), 0) FROM @lis WHERE PROJECAO = 1 AND TIPO = 'P') THEN N'S' ELSE CAST(PROJECAO_D AS NVARCHAR(20)) END + N'|'
             + CASE WHEN PROJECAO_C = (SELECT ISNULL(SUM(VALOR_AGENDA), 0) FROM @lis WHERE PROJECAO = 1 AND TIPO = 'R') THEN N'S' ELSE CAST(PROJECAO_C AS NVARCHAR(20)) END
        FROM @res);
INSERT @r SELECT N'resumo: total D/C inclui a projeção (bate com a lista inteira); atraso sem projeção', N'S|S|S',
       (SELECT CASE WHEN TOTAL_D = (SELECT ISNULL(SUM(VALOR_AGENDA), 0) FROM @lis WHERE TIPO = 'P') THEN N'S' ELSE N'N' END + N'|'
             + CASE WHEN TOTAL_C = (SELECT ISNULL(SUM(VALOR_AGENDA), 0) FROM @lis WHERE TIPO = 'R') THEN N'S' ELSE N'N' END + N'|'
             + CASE WHEN NOT EXISTS (SELECT 1 FROM FIN.fn_FIN_Agenda_Base('19000101', DATEADD(DAY, -1, @Hoje), 1, 1, 0, NULL, 1) b WHERE b.PROJECAO = 1) THEN N'S' ELSE N'N' END
        FROM @res);
INSERT @r SELECT N'calendário por mês: projeção somada igual à lista', N'S',
       CASE WHEN (SELECT SUM(QTD_PROJECAO) FROM @per) = (SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1) THEN N'S' ELSE N'N' END;

-- 3) Desligada (parâmetro @IncluiProjecao = 0 e preferência N)
DELETE @lis; DELETE @res;
INSERT @lis EXEC FIN.FIN_Agenda_Listar @IdUsuario = @Geral, @De = @Ini, @Ate = @Ate, @IncluiProjecao = 0, @PorPagina = 1000;
INSERT @r SELECT N'@IncluiProjecao = 0: nenhuma linha projetada', N'0', CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1) AS NVARCHAR(5));
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'INICIO_INCLUI_PROJECAO_PADRAO';
INSERT @res EXEC FIN.FIN_Agenda_Resumo @IdUsuario = @Geral, @De = @Ini, @Ate = @Ate;
INSERT @r SELECT N'padrão da preferência N: resumo sem projeção', N'0|0',
       (SELECT CAST(CAST(INCLUI_PROJECAO AS INT) AS NVARCHAR(1)) + N'|' + CAST(QTD_PROJECAO AS NVARCHAR(5)) FROM @res);
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'INICIO_INCLUI_PROJECAO_PADRAO';

-- 4) Filtros: só a receber; texto da ocorrência; "Em atraso" sem projeção
DELETE @lis;
INSERT @lis EXEC FIN.FIN_Agenda_Listar @IdUsuario = @Geral, @De = @Ini, @Ate = @Ate, @Tipo = 'R', @PorPagina = 1000;
INSERT @r SELECT N'filtro a receber: só B entre as projetadas', N'0|S',
       CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA <> @B) AS NVARCHAR(5)) + N'|'
     + CASE WHEN EXISTS (SELECT 1 FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @B) THEN N'S' ELSE N'N' END;
DELETE @lis;
INSERT @lis EXEC FIN.FIN_Agenda_Listar @IdUsuario = @Geral, @De = @Ini, @Ate = @Ate, @Texto = N'P02e2 aluguel', @PorPagina = 1000;
INSERT @r SELECT N'busca pelo nome da ocorrência acha a projeção', N'S|0',
       CASE WHEN EXISTS (SELECT 1 FROM @lis WHERE ID_OCORRENCIA = @B) THEN N'S' ELSE N'N' END + N'|'
     + CAST((SELECT COUNT(*) FROM @lis WHERE ID_OCORRENCIA = @A) AS NVARCHAR(5));
DELETE @lis;
INSERT @lis EXEC FIN.FIN_Agenda_Listar @IdUsuario = @Geral, @De = NULL, @Ate = NULL, @SoAtraso = 1, @IncluiProjecao = 1, @PorPagina = 1000;
INSERT @r SELECT N'"Em atraso" nunca traz projeção', N'0', CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1) AS NVARCHAR(5));

-- 5) Mês gerado sai da projeção e entra pela parcela
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @CompetenciaDe = @Mes1, @CompetenciaAte = @Mes1, @IdOcorrencia = @A, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @QtdGerados = @Qtd OUTPUT;
DELETE @lis;
INSERT @lis EXEC FIN.FIN_Agenda_Listar @IdUsuario = @Geral, @De = @Mes1, @Ate = @FimMes1, @PorPagina = 1000;
INSERT @r SELECT N'A gerada no mês +1: sai da projeção e aparece o lançamento', N'1|0|1',
       CAST(@Qtd AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM @lis WHERE PROJECAO = 1 AND ID_OCORRENCIA = @A) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM @lis l JOIN FIN.Ocorrencia_Geracao g ON g.ID_LANCAMENTO = l.ID_LANCAMENTO
             WHERE l.PROJECAO = 0 AND g.ID_OCORRENCIA = @A AND g.COMPETENCIA = @Mes1) AS NVARCHAR(5));
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0', CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE DESCRICAO LIKE N'teste P02e2%') AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
