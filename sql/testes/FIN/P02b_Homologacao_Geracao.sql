/*******************************************************************************
  Teste       : P02b - geração das ocorrências mensais (prévia, gravação tudo-ou-nada,
                lote do mês, nada em dobro, pausa, lotes, desfazer lote, gerar de novo)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 05/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER
                (precisa de um centro de custo, um parceiro e uma conta do plano ativos).
  Observação  : não muda nada (tudo desfeito com ROLLBACK). As outras ocorrências do
                banco ficam encerradas só dentro da transação.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @d TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD_DESFAZER INT, QTD_FICAM INT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Centro INT = (SELECT TOP 1 ID_CENTRO_CUSTO FROM CAD.Centro_Custo WHERE ATIVO = 1 ORDER BY ID_CENTRO_CUSTO);
DECLARE @Pessoa INT = (SELECT TOP 1 ID_PESSOA FROM CAD.Pessoa WHERE ATIVO = 1 ORDER BY ID_PESSOA);
DECLARE @Plano  INT = (SELECT TOP 1 ID_PLANO_CONTA FROM CAD.Plano_Conta WHERE ATIVO = 1 ORDER BY ID_PLANO_CONTA);
DECLARE @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
DECLARE @Mes1 DATE = DATEADD(MONTH, 1, @Mes), @Mes2 DATE = DATEADD(MONTH, 2, @Mes), @Ini DATE = DATEADD(MONTH, -1, @Mes);
DECLARE @OcP INT, @OcR INT, @Comum INT, @Lote1 BIGINT, @Ok BIT, @Msg NVARCHAR(400), @Qtd INT;

INSERT @r SELECT N'estrutura: Ocorrencia_Geracao, gerar, lotes, desfazer, ação GERAR', N'1|3|1',
       CAST((SELECT COUNT(*) FROM sys.tables WHERE object_id = OBJECT_ID(N'FIN.Ocorrencia_Geracao')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id IN (OBJECT_ID(N'FIN.FIN_Ocorrencia_Gerar'), OBJECT_ID(N'FIN.FIN_Ocorrencia_Lote_Listar'),
                                                                     OBJECT_ID(N'FIN.FIN_Ocorrencia_Lote_Desfazer'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
             WHERE i.CODIGO = 'FIN_OCORRENCIA' AND a.CODIGO = 'GERAR') AS NVARCHAR(5));

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('FIN_OCORRENCIA', 'FIN_PAGAR', 'FIN_RECEBER');
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN');
UPDATE FIN.Ocorrencia SET SITUACAO = 'ENCERRADA', PAUSADA_ATE = NULL, MOTIVO_SITUACAO = N'fora do teste P02b' WHERE SITUACAO <> 'ENCERRADA';

INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02b internet', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 129.90, @DiaVencimento = 10, @CompetenciaInicio = @Ini, @Documento = N'NF';
SET @OcP = (SELECT ID FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02b aluguel recebido', @Tipo = 'R', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 2500.00, @DiaVencimento = 15, @CompetenciaInicio = @Ini;
SET @OcR = (SELECT ID FROM @g); DELETE @g;
INSERT @r SELECT N'duas ocorrências de teste gravadas', N'S', CASE WHEN @OcP IS NOT NULL AND @OcR IS NOT NULL THEN N'S' ELSE N'N' END;

-- 1) Prévia (padrão: mês atual): nada é gravado
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @SomenteConferir = 1, @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
INSERT @r SELECT N'prévia do mês atual: 2 prontos, nada gravado', N'1|S|0',
       CAST(@Ok AS NVARCHAR(1)) + N'|' + CASE WHEN @Msg LIKE N'2 lançamento(s) prontos%' THEN N'S' ELSE @Msg END + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Lancamento WHERE ORIGEM = 'RECORRENTE' AND ID_ORIGEM IN (@OcP, @OcR)) AS NVARCHAR(5));

-- 2) Gravação de 2 meses
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @CompetenciaDe = @Mes, @CompetenciaAte = @Mes1, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @QtdGerados = @Qtd OUTPUT;
INSERT @r SELECT N'gerar mês atual e o próximo: 4 lançamentos em 2 lotes', N'1|4|2|4',
       CAST(@Ok AS NVARCHAR(1)) + N'|' + CAST(@Qtd AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(DISTINCT ID_LOTE) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA IN (@OcP, @OcR)) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Lancamento l JOIN SIS.Lote lt ON lt.ID_LOTE = l.ID_LOTE
             WHERE l.ORIGEM = 'RECORRENTE' AND l.ID_ORIGEM IN (@OcP, @OcR) AND lt.ORIGEM = 'RECORRENTE' AND lt.QTD_REGISTROS = 2) AS NVARCHAR(5));
INSERT @r SELECT N'lançamento: competência, emissão hoje, valor, vencimento da regra, documento', N'S|S|S|S|NF ' + RIGHT(CONVERT(NVARCHAR(10), @Mes, 103), 7),
       (SELECT CASE WHEN l.DT_COMPETENCIA = @Mes THEN N'S' ELSE N'N' END + N'|' + CASE WHEN l.DT_EMISSAO = CAST(SYSDATETIME() AS DATE) THEN N'S' ELSE N'N' END + N'|'
             + CASE WHEN l.VALOR_TOTAL = 129.90 AND p.VALOR = 129.90 THEN N'S' ELSE N'N' END + N'|'
             + CASE WHEN p.DT_VENCIMENTO = (SELECT s.DT_VENCIMENTO FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 10, 0, 'PARAMETRO', @Ini, NULL, NULL, @Mes, @Mes) s) THEN N'S' ELSE N'N' END
             + N'|' + l.DOCUMENTO
        FROM FIN.Ocorrencia_Geracao g JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
        WHERE g.ID_OCORRENCIA = @OcP AND g.COMPETENCIA = @Mes);
INSERT @r SELECT N'ocorrência: 2 geradas, última = próximo mês; vezes 2 e 3', N'2|' + CONVERT(NVARCHAR(10), @Mes1, 23) + N'|2,3',
       (SELECT CAST(QTD_GERADAS AS NVARCHAR(5)) + N'|' + CONVERT(NVARCHAR(10), ULTIMA_COMPETENCIA, 23) FROM FIN.Ocorrencia WHERE ID_OCORRENCIA = @OcP) + N'|'
     + (SELECT STRING_AGG(CAST(NUMERO AS NVARCHAR(5)), N',') WITHIN GROUP (ORDER BY COMPETENCIA) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA = @OcP);

-- 3) Nada em dobro
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @CompetenciaDe = @Mes, @CompetenciaAte = @Mes1, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @QtdGerados = @Qtd OUTPUT;
INSERT @r SELECT N'gerar de novo os mesmos meses: nada a gerar', N'1|0|S',
       CAST(@Ok AS NVARCHAR(1)) + N'|' + CAST(@Qtd AS NVARCHAR(5)) + N'|' + CASE WHEN @Msg LIKE N'Nada a gerar%' THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'datas: mês atual e próximo gerados, o seguinte não', N'1|1|0',
       (SELECT STRING_AGG(CAST(CAST(GERADA AS INT) AS NVARCHAR(1)), N'|') WITHIN GROUP (ORDER BY COMPETENCIA)
        FROM FIN.fn_FIN_Ocorrencia_Datas(@Mes, @Mes2) WHERE ID_OCORRENCIA = @OcP);

-- 4) Tudo-ou-nada: usuário que pode gerar e incluir a pagar, mas não a receber
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL)
SELECT 'hml.p02b', N'Homologação P02b', p.ID_PERFIL FROM SIS.Perfil p WHERE p.NOME = N'Consulta' AND p.NIVEL_ADMIN = 0;
SET @Comum = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'hml.p02b');
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, ia.ID_ITEM_ACAO, CASE WHEN i.CODIGO = 'FIN_RECEBER' AND a.CODIGO = 'INCLUIR' THEN 'R' ELSE 'C' END
FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
WHERE (i.CODIGO = 'FIN_OCORRENCIA' AND a.CODIGO IN ('VER', 'GERAR'))
   OR (i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER') AND a.CODIGO IN ('VER', 'INCLUIR'));
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Comum, @CompetenciaDe = @Mes2, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @QtdGerados = @Qtd OUTPUT;
INSERT @r SELECT N'um recusado (sem permissão a receber): nada é gerado', N'0|0|0|S',
       CAST(@Ok AS NVARCHAR(1)) + N'|' + CAST(@Qtd AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA IN (@OcP, @OcR) AND COMPETENCIA = @Mes2) AS NVARCHAR(5)) + N'|'
     + CASE WHEN @Msg LIKE N'1 lançamento(s) recusado(s)%' THEN N'S' ELSE N'N' END;

-- 5) Pausa: pausada até o mês 3 não gera o mês 2
DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @IdOcorrencia = @OcR, @Descricao = N'teste P02b aluguel recebido', @Tipo = 'R',
     @IdCentroCusto = @Centro, @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 2500.00, @DiaVencimento = 15, @CompetenciaInicio = @Ini,
     @Situacao = 'PAUSADA', @PausadaAte = @Mes2, @MotivoSituacao = N'imóvel desocupado';
INSERT @r SELECT N'pausada: gravou', N'1', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @g); DELETE @g;
UPDATE FIN.Ocorrencia SET PAUSADA_ATE = DATEADD(MONTH, 1, @Mes2) WHERE ID_OCORRENCIA = @OcR;
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @CompetenciaDe = @Mes2, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @QtdGerados = @Qtd OUTPUT;
INSERT @r SELECT N'mês 2 com a de receber pausada: só a de pagar', N'1|1|0',
       CAST(@Ok AS NVARCHAR(1)) + N'|' + CAST(@Qtd AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA = @OcR AND COMPETENCIA = @Mes2) AS NVARCHAR(5));

-- 6) Lotes e desfazer
CREATE TABLE #lt (ID_LOTE BIGINT, DESCRICAO NVARCHAR(400), COMPETENCIA DATE, DT_CRIACAO DATETIME2(0), USUARIO_CRIACAO NVARCHAR(100), SITUACAO VARCHAR(10),
                  QTD_ATIVOS INT, QTD_DESFEITOS INT, QTD_COM_BAIXA INT, VALOR_PAGAR DECIMAL(18,2), VALOR_RECEBER DECIMAL(18,2));
INSERT #lt EXEC FIN.FIN_Ocorrencia_Lote_Listar @IdUsuario = @Geral;
SET @Lote1 = (SELECT ID_LOTE FROM #lt WHERE COMPETENCIA = @Mes);
INSERT @r SELECT N'lote do mês atual: 2 valendo, a pagar 129,90, a receber 2.500,00', N'2|129.90|2500.00',
       (SELECT CAST(QTD_ATIVOS AS NVARCHAR(5)) + N'|' + CAST(VALOR_PAGAR AS NVARCHAR(20)) + N'|' + CAST(VALOR_RECEBER AS NVARCHAR(20)) FROM #lt WHERE ID_LOTE = @Lote1);
DROP TABLE #lt;
INSERT @d EXEC FIN.FIN_Ocorrencia_Lote_Desfazer @IdUsuario = @Geral, @IdLote = @Lote1, @SomenteConferir = 1;
INSERT @r SELECT N'desfazer (prévia): 2 sairiam', N'1|2|0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CAST(QTD_DESFAZER AS NVARCHAR(5)) + N'|' + CAST(QTD_FICAM AS NVARCHAR(5)) FROM @d); DELETE @d;
INSERT @d EXEC FIN.FIN_Ocorrencia_Lote_Desfazer @IdUsuario = @Geral, @IdLote = @Lote1, @SomenteConferir = 0;
INSERT @r SELECT N'desfazer sem motivo: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @d); DELETE @d;
EXEC FIN.FIN_Ocorrencia_Lote_Desfazer @IdUsuario = @Geral, @IdLote = @Lote1, @Motivo = N'teste do desfazer', @SomenteConferir = 0;
INSERT @r SELECT N'desfeito: lançamentos cancelados, lote cancelado, meses livres', N'2|CANCELADO|2|0',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao g JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO
             WHERE g.ID_LOTE = @Lote1 AND g.SITUACAO = 'DESFEITA' AND l.SITUACAO = 'CANCELADO') AS NVARCHAR(5)) + N'|'
     + (SELECT SITUACAO FROM SIS.Lote WHERE ID_LOTE = @Lote1) + N'|'
     + (SELECT CAST(QTD_GERADAS AS NVARCHAR(5)) FROM FIN.Ocorrencia WHERE ID_OCORRENCIA = @OcP) + N'|'
     + (SELECT CAST(CAST(GERADA AS INT) AS NVARCHAR(1)) FROM FIN.fn_FIN_Ocorrencia_Datas(@Mes, @Mes) WHERE ID_OCORRENCIA = @OcP);
UPDATE FIN.Ocorrencia SET SITUACAO = 'ATIVA', PAUSADA_ATE = NULL, MOTIVO_SITUACAO = N'' WHERE ID_OCORRENCIA = @OcR;
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @CompetenciaDe = @Mes, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @QtdGerados = @Qtd OUTPUT;
INSERT @r SELECT N'mês desfeito pode ser gerado de novo', N'1|2', CAST(@Ok AS NVARCHAR(1)) + N'|' + CAST(@Qtd AS NVARCHAR(5));
INSERT @r SELECT N'lançamento gerado pode ser cancelado (RECORRENTE)', N'1',
       (SELECT TOP 1 CAST(CAST(ISNULL(l.ID_LANCAMENTO * 0 + 1, 0) AS INT) AS NVARCHAR(1)) FROM FIN.Lancamento l
        WHERE l.ORIGEM = 'RECORRENTE' AND l.ID_ORIGEM = @OcP AND l.SITUACAO = 'CANCELADO');
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0|0',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE DESCRICAO LIKE N'teste P02b%') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Lote WHERE ORIGEM = 'RECORRENTE' AND DT_CRIACAO >= DATEADD(MINUTE, -10, SYSDATETIME())) AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
