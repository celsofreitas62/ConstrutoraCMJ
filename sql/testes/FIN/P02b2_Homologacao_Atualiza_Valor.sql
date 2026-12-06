/*******************************************************************************
  Teste       : P02b2 - lançamento gerado pela ocorrência mensal alterado na ficha
                (marca ALTERADO_MANUAL) e "Atualiza valor" na baixa do mês mais recente
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 05/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER
                (precisa de centro de custo, parceiro, conta do plano e conta bancária ativos).
  Observação  : não muda nada (tudo desfeito com ROLLBACK). As baixas são gravadas
                direto na FIN.Baixa (a trigger vale para qualquer caminho de baixa).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @lg TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Centro INT = (SELECT TOP 1 ID_CENTRO_CUSTO FROM CAD.Centro_Custo WHERE ATIVO = 1 ORDER BY ID_CENTRO_CUSTO);
DECLARE @Pessoa INT = (SELECT TOP 1 ID_PESSOA FROM CAD.Pessoa WHERE ATIVO = 1 ORDER BY ID_PESSOA);
DECLARE @Plano  INT = (SELECT TOP 1 ID_PLANO_CONTA FROM CAD.Plano_Conta WHERE ATIVO = 1 ORDER BY ID_PLANO_CONTA);
DECLARE @Conta  INT = (SELECT TOP 1 ID_CONTA FROM BANCO.Conta WHERE ATIVO = 1 ORDER BY ID_CONTA);
-- v1.1 (06/12/2026): a série começa no mês atual ("@Ini") e vai até +3: o mês anterior cai
-- na trava de datas depois do dia FIN_DIAS_TOLERANCIA_MES_ANTERIOR e o teste falhava conforme o dia.
DECLARE @Mes DATE = DATEADD(MONTH, 1, DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1));
DECLARE @Ini DATE = DATEADD(MONTH, -1, @Mes), @Mes1 DATE = DATEADD(MONTH, 1, @Mes), @Mes2 DATE = DATEADD(MONTH, 2, @Mes);
DECLARE @Oc INT, @Ok BIT, @Msg NVARCHAR(400), @Qtd INT, @L BIGINT, @P BIGINT, @Parc NVARCHAR(400), @Doc NVARCHAR(40), @Hist NVARCHAR(200), @Emi DATE, @Venc DATE;
DECLARE @Todos NVARCHAR(400) = N'COMPETENCIA_DISTANTE,DATA_CONFIRMAR,DUPLIC_DOCUMENTO,DUPLIC_VALOR,TIPO_CONTA,TIPO_PARCEIRO,VALOR_FORA_PADRAO,VENC_ANTES_EMISSAO,CENTRO_ENCERRADO';

INSERT @r SELECT N'trigger tg_FIN_Baixa_Ocorrencia existe', N'1',
       CAST((SELECT COUNT(*) FROM sys.triggers WHERE name = N'tg_FIN_Baixa_Ocorrencia' AND parent_id = OBJECT_ID(N'FIN.Baixa')) AS NVARCHAR(5));

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('FIN_OCORRENCIA', 'FIN_PAGAR', 'FIN_RECEBER');
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN', 'BANCO');
UPDATE FIN.Ocorrencia SET SITUACAO = 'ENCERRADA', PAUSADA_ATE = NULL, MOTIVO_SITUACAO = N'fora do teste P02b2' WHERE SITUACAO <> 'ENCERRADA';
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02b2 energia', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 100.00, @ValorEstimado = 1, @DiaVencimento = 10, @CompetenciaInicio = @Ini;
SET @Oc = (SELECT ID FROM @g); DELETE @g;
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @CompetenciaDe = @Ini, @CompetenciaAte = @Mes2, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @QtdGerados = @Qtd OUTPUT;
INSERT @r SELECT N'4 meses gerados (anterior, atual e 2 seguintes)', N'1|4', CAST(@Ok AS NVARCHAR(1)) + N'|' + CAST(@Qtd AS NVARCHAR(5));

-- 1) Alterar na ficha o mês +2 (valor 150): grava e marca "alterado à mão"
SELECT @L = l.ID_LANCAMENTO, @P = p.ID_PARCELA, @Doc = l.DOCUMENTO, @Hist = l.HISTORICO, @Emi = l.DT_EMISSAO, @Venc = p.DT_VENCIMENTO
FROM FIN.Ocorrencia_Geracao g JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA = @Mes2;
SET @Parc = N'[{"id":' + CAST(@P AS NVARCHAR(20)) + N',"vencimento":"' + CONVERT(NVARCHAR(10), @Venc, 23) + N'","valor":150.00}]';
INSERT @lg EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @Tipo = 'P', @IdCentroCusto = @Centro, @IdPessoa = @Pessoa,
     @IdPlanoConta = @Plano, @Documento = @Doc, @DtEmissao = @Emi, @DtCompetencia = @Mes2, @Historico = @Hist, @ValorTotal = 150.00,
     @Parcelas = @Parc, @AvisosConfirmados = @Todos;
INSERT @r SELECT N'lançamento gerado alterado na ficha: grava e marca o mês', N'1|1|150.00',
       (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @lg) + N'|'
     + (SELECT CAST(CAST(g.ALTERADO_MANUAL AS INT) AS NVARCHAR(1)) + N'|' + CAST(l.VALOR_TOTAL AS NVARCHAR(20))
        FROM FIN.Ocorrencia_Geracao g JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA = @Mes2); DELETE @lg;

-- 2) A conta do mês +1 chegou com 130 e foi paga: atualiza a ocorrência; o mês +2 (à mão) fica
SELECT @L = g.ID_LANCAMENTO, @P = p.ID_PARCELA FROM FIN.Ocorrencia_Geracao g JOIN FIN.Parcela p ON p.ID_LANCAMENTO = g.ID_LANCAMENTO
WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA = @Mes1;
UPDATE FIN.Lancamento SET VALOR_TOTAL = 130.00 WHERE ID_LANCAMENTO = @L;
UPDATE FIN.Parcela SET VALOR = 130.00 WHERE ID_PARCELA = @P;
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, VALOR_PRINCIPAL, JUROS) VALUES (@P, CAST(SYSDATETIME() AS DATE), @Conta, 130.00, 2.35);
INSERT @r SELECT N'baixa do mês +1 (130 + juros): ocorrência passa a 130, sem os juros', N'130.00',
       (SELECT CAST(VALOR AS NVARCHAR(20)) FROM FIN.Ocorrencia WHERE ID_OCORRENCIA = @Oc);
INSERT @r SELECT N'mês +2 alterado à mão continua 150', N'150.00',
       (SELECT CAST(l.VALOR_TOTAL AS NVARCHAR(20)) FROM FIN.Ocorrencia_Geracao g JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO
        WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA = @Mes2);
INSERT @r SELECT N'meses anteriores ao confirmado não mudam (atual continua 100)', N'100.00',
       (SELECT CAST(l.VALOR_TOTAL AS NVARCHAR(20)) FROM FIN.Ocorrencia_Geracao g JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO
        WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA = @Mes);

-- 3) Um mês MAIS ANTIGO pago depois (80) não mexe: o mês +1 já tem baixa
SELECT @L = g.ID_LANCAMENTO, @P = p.ID_PARCELA FROM FIN.Ocorrencia_Geracao g JOIN FIN.Parcela p ON p.ID_LANCAMENTO = g.ID_LANCAMENTO
WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA = @Ini;
UPDATE FIN.Lancamento SET VALOR_TOTAL = 80.00 WHERE ID_LANCAMENTO = @L;
UPDATE FIN.Parcela SET VALOR = 80.00 WHERE ID_PARCELA = @P;
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, VALOR_PRINCIPAL) VALUES (@P, CAST(SYSDATETIME() AS DATE), @Conta, 80.00);
INSERT @r SELECT N'baixa de mês mais antigo depois: ocorrência continua 130', N'130.00',
       (SELECT CAST(VALOR AS NVARCHAR(20)) FROM FIN.Ocorrencia WHERE ID_OCORRENCIA = @Oc);

-- 4) "Atualiza valor" desligado: a baixa do mês +2 (150) não mexe
UPDATE FIN.Ocorrencia SET ATUALIZA_VALOR = 0 WHERE ID_OCORRENCIA = @Oc;
SELECT @P = p.ID_PARCELA FROM FIN.Ocorrencia_Geracao g JOIN FIN.Parcela p ON p.ID_LANCAMENTO = g.ID_LANCAMENTO
WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA = @Mes2;
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, VALOR_PRINCIPAL) VALUES (@P, CAST(SYSDATETIME() AS DATE), @Conta, 150.00);
INSERT @r SELECT N'"Atualiza valor" desligado: ocorrência continua 130', N'130.00',
       (SELECT CAST(VALOR AS NVARCHAR(20)) FROM FIN.Ocorrencia WHERE ID_OCORRENCIA = @Oc);

-- 5) Atualiza os seguintes em aberto: nova ocorrência, 3 meses, paga o atual com 95
UPDATE FIN.Ocorrencia SET SITUACAO = 'ENCERRADA', MOTIVO_SITUACAO = N'fim do caso anterior' WHERE ID_OCORRENCIA = @Oc;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02b2 água', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @Pessoa, @IdPlanoConta = @Plano, @Valor = 70.00, @DiaVencimento = 20, @CompetenciaInicio = @Mes;
SET @Oc = (SELECT ID FROM @g); DELETE @g;
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @CompetenciaDe = @Mes, @CompetenciaAte = @Mes2, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @QtdGerados = @Qtd OUTPUT;
SELECT @L = g.ID_LANCAMENTO, @P = p.ID_PARCELA FROM FIN.Ocorrencia_Geracao g JOIN FIN.Parcela p ON p.ID_LANCAMENTO = g.ID_LANCAMENTO
WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA = @Mes;
UPDATE FIN.Lancamento SET VALOR_TOTAL = 95.00 WHERE ID_LANCAMENTO = @L;
UPDATE FIN.Parcela SET VALOR = 95.00 WHERE ID_PARCELA = @P;
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, VALOR_PRINCIPAL) VALUES (@P, CAST(SYSDATETIME() AS DATE), @Conta, 95.00);
INSERT @r SELECT N'paga o atual com 95: ocorrência e os 2 seguintes em aberto vão a 95', N'3|95.00|95.00,95.00|95.00,95.00',
       CAST(@Qtd AS NVARCHAR(5)) + N'|' + (SELECT CAST(VALOR AS NVARCHAR(20)) FROM FIN.Ocorrencia WHERE ID_OCORRENCIA = @Oc) + N'|'
     + (SELECT STRING_AGG(CAST(p.VALOR AS NVARCHAR(20)), N',') WITHIN GROUP (ORDER BY g.COMPETENCIA)
        FROM FIN.Ocorrencia_Geracao g JOIN FIN.Parcela p ON p.ID_LANCAMENTO = g.ID_LANCAMENTO WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA > @Mes) + N'|'
     + (SELECT STRING_AGG(CAST(g.VALOR_GERADO AS NVARCHAR(20)), N',') WITHIN GROUP (ORDER BY g.COMPETENCIA)
        FROM FIN.Ocorrencia_Geracao g WHERE g.ID_OCORRENCIA = @Oc AND g.COMPETENCIA > @Mes);
INSERT @r SELECT N'atualização automática não marca "alterado à mão"', N'0',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA = @Oc AND COMPETENCIA > @Mes AND ALTERADO_MANUAL = 1) AS NVARCHAR(5));
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0', CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE DESCRICAO LIKE N'teste P02b2%') AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
