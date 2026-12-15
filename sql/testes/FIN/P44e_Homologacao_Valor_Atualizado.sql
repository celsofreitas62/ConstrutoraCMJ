/*******************************************************************************
  Teste       : P44e - valor atualizado das parcelas a receber (P41, simulação):
                FIN_Valor_Atualizado_Listar.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 13/12/2026 (v1.0). Roda no banco de ensaio SISTEMACMJ (Access
                de 12/12; chaves do apto. 26 do Maui, a parcela em processo
                judicial: a receber, vencimento 28/02/2025, R$ 161.089,21). Não
                muda nada (só leitura e ROLLBACK no fim).
  Changelog:
    v1.1 (15/12/2026) - P44 V2: a parcela do Maui é achada pelo vencimento e
                        pelo valor (o número do lançamento muda a cada
                        migração do zero; era fixo 32007).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @t TABLE (ID_PARCELA BIGINT, NUMERO SMALLINT, QTD_PARCELAS SMALLINT, TIPO_PARCELA NVARCHAR(30), DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), VALOR_BAIXADO DECIMAL(18,2),
                  SALDO DECIMAL(18,2), SOFRE_REAJUSTE BIT, INDICE VARCHAR(20), MES_PARTIDA DATE, PARTIDA_POR NVARCHAR(20), MES_DESTINO DATE, FATOR DECIMAL(18,8),
                  SALDO_CORRIGIDO DECIMAL(18,2), CORRECAO DECIMAL(18,2), DIAS_ATRASO INT, MULTA DECIMAL(18,2), JUROS DECIMAL(18,2), TOTAL DECIMAL(18,2), OBS NVARCHAR(120),
                  DT_CALCULO DATE, MULTA_PERC DECIMAL(9,4), JUROS_MES_PERC DECIMAL(9,4), CLIENTE NVARCHAR(150), HISTORICO NVARCHAR(200), CENTRO NVARCHAR(100), EMPRESA NVARCHAR(150));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 ORDER BY u.ID_USUARIO);
DECLARE @Maui BIGINT = (SELECT TOP 1 p.ID_LANCAMENTO FROM FIN.Parcela p JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                        WHERE l.TIPO = 'R' AND p.DT_VENCIMENTO = '20250228' AND p.VALOR = 161089.21 ORDER BY p.ID_LANCAMENTO), @Erro NVARCHAR(400), @Comum INT;
DECLARE @Idx1 DECIMAL(18,6) = CAD.fn_CAD_Indice_Numero('INCC-M', '20251201'), @Idx2 DECIMAL(18,6) = CAD.fn_CAD_Indice_Numero('INCC-M', '20261101');

-- 1) Maui sem índice do mês de partida: sem correção, só multa e juros
INSERT @t EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = @Geral, @IdLancamento = @Maui, @DtCalculo = '20261213';
INSERT @r SELECT N'Maui: parcela vencida, sem índice de 01/2025 = fator 1 com aviso', N'1|1.00000000|S',
       (SELECT CONVERT(NVARCHAR(5), COUNT(*)) + N'|' + CONVERT(NVARCHAR(20), MAX(FATOR)) + N'|' + CASE WHEN MAX(OBS) <> N'' THEN N'S' ELSE N'N' END FROM @t);
INSERT @r SELECT N'Maui: multa 2% e juros 1% a.m. pro rata (653 dias) sobre o saldo', N'S',
       (SELECT CASE WHEN MULTA = ROUND(SALDO * 0.02, 2) AND JUROS = ROUND(SALDO * 0.01 / 30 * 653, 2) AND DIAS_ATRASO = 653
                     AND TOTAL = SALDO_CORRIGIDO + MULTA + JUROS THEN N'S' ELSE N'N' END FROM @t);
DELETE @t;
-- 2) Corrigir a partir de 12/2025: fator = INCC-M 11/2026 ÷ 12/2025
INSERT @t EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = @Geral, @IdLancamento = @Maui, @DtCalculo = '20261213', @MesPartida = '20251201';
INSERT @r SELECT N'corrigir a partir de 12/2025: fator e saldo corrigido', CONVERT(NVARCHAR(20), CAST(ROUND(@Idx2 / @Idx1, 8) AS DECIMAL(18,8))) + N'|S',
       (SELECT CONVERT(NVARCHAR(20), FATOR) + N'|' + CASE WHEN SALDO_CORRIGIDO = ROUND(SALDO * FATOR, 2) AND PARTIDA_POR = N'informado' AND MES_DESTINO = '20261101' THEN N'S' ELSE N'N' END FROM @t);
DELETE @t;
-- 3) Multa e juros informados
INSERT @t EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = @Geral, @IdLancamento = @Maui, @DtCalculo = '20261213', @MultaPerc = 10, @JurosMesPerc = 0;
INSERT @r SELECT N'multa 10% e juros 0 informados', N'S',
       (SELECT CASE WHEN MULTA = ROUND(SALDO_CORRIGIDO * 0.10, 2) AND JUROS = 0 AND MULTA_PERC = 10 THEN N'S' ELSE N'N' END FROM @t);
DELETE @t;
-- 4) Antes do vencimento: nada vencido; com "todas", sem encargos
INSERT @t EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = @Geral, @IdLancamento = @Maui, @DtCalculo = '20250101';
INSERT @r SELECT N'antes do vencimento, só vencidas: nenhuma parcela', N'0', CONVERT(NVARCHAR(5), (SELECT COUNT(*) FROM @t));
INSERT @t EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = @Geral, @IdLancamento = @Maui, @DtCalculo = '20250101', @SoVencidas = 0;
INSERT @r SELECT N'antes do vencimento, todas: sem multa e sem juros', N'1|0|0', (SELECT CONVERT(NVARCHAR(5), COUNT(*)) + N'|' + CONVERT(NVARCHAR(20), CAST(SUM(MULTA) AS INT)) + N'|' + CONVERT(NVARCHAR(20), CAST(SUM(JUROS) AS INT)) FROM @t);
-- 5) Não muda nada
INSERT @r SELECT N'a parcela continua igual (só simulação)', N'161089.21|ABERTA',
       (SELECT CONVERT(NVARCHAR(20), VALOR) + N'|' + SITUACAO FROM FIN.Parcela WHERE ID_LANCAMENTO = @Maui);

-- 6) Validações
DECLARE @Pagar BIGINT = (SELECT TOP 1 ID_LANCAMENTO FROM FIN.Lancamento WHERE TIPO = 'P' ORDER BY 1);
BEGIN TRY EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = @Geral, @IdLancamento = @Pagar; SET @Erro = N'(aceitou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'lançamento a pagar recusa', N'Lançamento a receber não encontrado.', @Erro;
BEGIN TRY EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = @Geral, @IdLancamento = @Maui, @MultaPerc = 150; SET @Erro = N'(aceitou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'multa acima de 100% recusa', N'Percentual de multa ou de juros inválido (0 a 100).', @Erro;
BEGIN TRAN;
INSERT INTO SIS.Usuario (LOGIN, NOME, ID_PERFIL)
SELECT 'hml.p44e', N'Homologação P44e', p.ID_PERFIL FROM SIS.Perfil p WHERE p.NIVEL_ADMIN = 0 ORDER BY p.ID_PERFIL OFFSET 0 ROWS FETCH NEXT 1 ROWS ONLY;
SET @Comum = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'hml.p44e');
INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
SELECT @Comum, v.ID_ITEM_ACAO, 'R' FROM SIS.vw_SIS_Permissao_Efetiva v WHERE v.ID_USUARIO = @Comum;
BEGIN TRY EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = @Comum, @IdLancamento = @Maui; SET @Erro = N'(aceitou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'sem VER em Contas a receber recusa', N'Você não tem permissão para ver as contas a receber.', @Erro;
ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
