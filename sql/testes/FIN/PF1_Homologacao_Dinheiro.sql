/*******************************************************************************
  Teste       : PF1 - pente fino do dinheiro: estorno de baixa e de transferência
                antes e depois do saldo inicial da conta, data do estorno, data
                sugerida, livro REAL com a mesma soma do banco, e multa e juros
                quando o vencimento cai em dia sem banco.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL (precisa de baixas e
                transferências migradas; no banco vazio só confere a estrutura).
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @e TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_BAIXAS INT, VALOR DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @t TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, VALOR DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @Adm INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'celso');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Ini DATE = DATEADD(DAY, -2, @Hoje);
DECLARE @Ontem DATE = DATEADD(DAY, -1, @Hoje);
DECLARE @Baixa BIGINT, @Mov BIGINT, @Conta INT, @Emp INT, @Par BIGINT, @Dt DATE, @Transf BIGINT, @CO INT, @CD INT, @S0 DECIMAL(18,2), @S1 DECIMAL(18,2), @D0 DECIMAL(18,2), @D1 DECIMAL(18,2);

BEGIN TRAN;
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_TRAVA_DATAS_ATIVA';
UPDATE FIN.Mes_Fechado SET FECHADO = 0 WHERE FECHADO = 1;

-- 1. baixa anterior ao saldo inicial
SELECT TOP 1 @Baixa = b.ID_BAIXA, @Mov = b.ID_MOVIMENTO, @Conta = b.ID_CONTA, @Emp = k.ID_EMPRESA, @Dt = b.DT_PAGAMENTO
FROM FIN.Baixa b
INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = b.ID_MOVIMENTO AND m.SITUACAO = 'ATIVO' AND m.CONCILIADO = 0 AND m.EM_TRANSITO = 0 AND m.DT_MOVIMENTO = b.DT_PAGAMENTO
INNER JOIN BANCO.Conta k ON k.ID_CONTA = b.ID_CONTA AND k.TIPO = 'CORRENTE'
INNER JOIN CAD.Empresa em ON em.ID_EMPRESA = k.ID_EMPRESA AND em.LIVRO_CONTABIL = 1
WHERE b.DT_PAGAMENTO < @Ini AND b.ID_BAIXA_ESTORNADA IS NULL AND b.VALOR_LIQUIDO > 100
  AND (SELECT COUNT(*) FROM FIN.Baixa x WHERE x.ID_MOVIMENTO = b.ID_MOVIMENTO) = 1
ORDER BY b.DT_PAGAMENTO DESC, b.ID_BAIXA DESC;

IF @Baixa IS NOT NULL AND @Adm IS NOT NULL
BEGIN
    UPDATE BANCO.Conta SET SALDO_INICIAL = 100000, DT_SALDO_INICIAL = @Ini WHERE ID_CONTA = @Conta;
    SELECT @S0 = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@Conta, @Hoje) s;
    INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Adm, @IdBaixa = @Baixa, @Motivo = N'Teste PF1', @SomenteConferir = 1;
    INSERT @r SELECT N'baixa antiga: prévia avisa que não muda o saldo', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM @e WHERE SUCESSO = 1 AND AVISOS LIKE N'%ANTERIOR_SALDO%';
    INSERT @r SELECT N'baixa antiga: sem sugestão de data', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM @e WHERE AVISOS LIKE N'%DATA_ORIGINAL%';
    DELETE @e;
    INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Adm, @IdBaixa = @Baixa, @Motivo = N'Teste PF1';
    INSERT @r SELECT N'baixa antiga: estornou', N'Baixa estornada.', MENSAGEM FROM @e; DELETE @e;
    SELECT @S1 = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@Conta, @Hoje) s;
    INSERT @r SELECT N'baixa antiga: saldo não muda', CONVERT(NVARCHAR(30), @S0), CONVERT(NVARCHAR(30), @S1);
    INSERT @r SELECT N'baixa antiga: inverso na data do original', CONVERT(NVARCHAR(10), @Dt, 23), CONVERT(NVARCHAR(10), m.DT_MOVIMENTO, 23)
    FROM FIN.Baixa b INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = b.ID_MOVIMENTO WHERE b.ID_BAIXA_ESTORNADA = @Baixa;
    INSERT @r SELECT N'baixa antiga: a baixa de estorno fica na data do estorno', CONVERT(NVARCHAR(10), @Hoje, 23), CONVERT(NVARCHAR(10), b.DT_PAGAMENTO, 23) FROM FIN.Baixa b WHERE b.ID_BAIXA_ESTORNADA = @Baixa;
    INSERT @r SELECT N'baixa antiga: original e inverso somam zero', N'0.00', CONVERT(NVARCHAR(30), SUM(m.VALOR)) FROM BANCO.Movimento m
    WHERE m.ID_MOVIMENTO = @Mov OR m.ID_MOVIMENTO IN (SELECT b.ID_MOVIMENTO FROM FIN.Baixa b WHERE b.ID_BAIXA_ESTORNADA = @Baixa);
    INSERT @r SELECT N'livro REAL soma igual ao banco', CONVERT(NVARCHAR(30), (SELECT CAST(ISNULL(SUM(m.VALOR), 0) AS DECIMAL(18,2)) FROM BANCO.Movimento m WHERE m.ID_CONTA = @Conta AND m.DT_MOVIMENTO BETWEEN @Ini AND @Hoje)),
           CONVERT(NVARCHAR(30), CAST(ISNULL(SUM(l.VALOR), 0) AS DECIMAL(18,2)))
    FROM FIN.fn_FIN_Livro_Linhas(@Emp, @Hoje, 'REAL', N'Caixa contábil', 1, 1) l WHERE l.ID_CONTA = @Conta AND l.CONTA_SALDO = 1;
END;

-- 2. baixa depois do saldo inicial
SELECT @Baixa = NULL, @Mov = NULL;
SELECT TOP 1 @Baixa = b.ID_BAIXA, @Conta = b.ID_CONTA, @Dt = b.DT_PAGAMENTO
FROM FIN.Baixa b
INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = b.ID_MOVIMENTO AND m.SITUACAO = 'ATIVO' AND m.CONCILIADO = 0 AND m.EM_TRANSITO = 0
INNER JOIN BANCO.Conta k ON k.ID_CONTA = b.ID_CONTA AND k.TIPO = 'CORRENTE'
WHERE b.DT_PAGAMENTO < @Ini AND b.ID_BAIXA_ESTORNADA IS NULL AND b.VALOR_LIQUIDO > 100
  AND (SELECT COUNT(*) FROM FIN.Baixa x WHERE x.ID_MOVIMENTO = b.ID_MOVIMENTO) = 1
ORDER BY b.DT_PAGAMENTO DESC, b.ID_BAIXA DESC;
IF @Baixa IS NOT NULL AND @Adm IS NOT NULL
BEGIN
    UPDATE BANCO.Conta SET SALDO_INICIAL = 100000, DT_SALDO_INICIAL = @Dt WHERE ID_CONTA = @Conta;
    SELECT @S0 = s.SALDO - m.VALOR FROM BANCO.fn_BANCO_Conta_Saldo(@Conta, @Hoje) s CROSS JOIN BANCO.Movimento m WHERE m.ID_MOVIMENTO = (SELECT ID_MOVIMENTO FROM FIN.Baixa WHERE ID_BAIXA = @Baixa);
    DECLARE @Antes DATE = DATEADD(DAY, -1, @Dt);
    INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Adm, @IdBaixa = @Baixa, @Motivo = N'Teste PF1', @DtEstorno = @Antes, @SomenteConferir = 1;
    INSERT @r SELECT N'baixa nova: data antes da baixa é recusada', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM @e WHERE SUCESSO = 0 AND AVISOS LIKE N'%ESTORNO_ANTES%'; DELETE @e;
    INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Adm, @IdBaixa = @Baixa, @Motivo = N'Teste PF1', @DtEstorno = @Hoje, @SomenteConferir = 1;
    INSERT @r SELECT N'baixa nova: sugere a data da baixa', CONVERT(NVARCHAR(10), @Dt, 23), (SELECT MAX(j.d) FROM @e x CROSS APPLY OPENJSON(x.AVISOS) WITH (d NVARCHAR(10) '$.dataSugerida') j); DELETE @e;
    INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Adm, @IdBaixa = @Baixa, @Motivo = N'Teste PF1', @DtEstorno = @Dt;
    INSERT @r SELECT N'baixa nova: estornou na mesma data', N'Baixa estornada.', MENSAGEM FROM @e; DELETE @e;
    SELECT @S1 = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@Conta, @Hoje) s;
    INSERT @r SELECT N'baixa nova: saldo volta ao que era sem ela', CONVERT(NVARCHAR(30), @S0), CONVERT(NVARCHAR(30), @S1);
    SELECT @S1 = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@Conta, @Dt) s;
    INSERT @r SELECT N'baixa nova: no próprio dia também', CONVERT(NVARCHAR(30), (SELECT CAST(100000 + ISNULL(SUM(m.VALOR), 0) AS DECIMAL(18,2)) FROM BANCO.Movimento m WHERE m.ID_CONTA = @Conta AND m.DT_MOVIMENTO = @Dt)), CONVERT(NVARCHAR(30), @S1);
END;

-- 3. transferência: antiga na origem, contada no destino
SELECT TOP 1 @Transf = t.ID_TRANSFERENCIA, @CO = t.ID_CONTA_ORIGEM, @CD = t.ID_CONTA_DESTINO, @Dt = o.DT_MOVIMENTO
FROM FIN.Transferencia t
INNER JOIN BANCO.Movimento o ON o.ID_TRANSFERENCIA = t.ID_TRANSFERENCIA AND o.ID_CONTA = t.ID_CONTA_ORIGEM  AND o.SITUACAO = 'ATIVO' AND o.CONCILIADO = 0 AND o.EM_TRANSITO = 0
INNER JOIN BANCO.Movimento d ON d.ID_TRANSFERENCIA = t.ID_TRANSFERENCIA AND d.ID_CONTA = t.ID_CONTA_DESTINO AND d.SITUACAO = 'ATIVO' AND d.CONCILIADO = 0 AND d.DT_MOVIMENTO = o.DT_MOVIMENTO
WHERE t.SITUACAO = 'ATIVA' AND o.DT_MOVIMENTO < @Ini AND t.ID_CONTA_ORIGEM <> t.ID_CONTA_DESTINO
ORDER BY o.DT_MOVIMENTO DESC, t.ID_TRANSFERENCIA DESC;
IF @Transf IS NOT NULL AND @Adm IS NOT NULL
BEGIN
    UPDATE BANCO.Conta SET SALDO_INICIAL = 1000, DT_SALDO_INICIAL = @Ini WHERE ID_CONTA = @CO;
    UPDATE BANCO.Conta SET SALDO_INICIAL = 1000, DT_SALDO_INICIAL = @Dt  WHERE ID_CONTA = @CD;
    SELECT @S0 = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@CO, @Hoje) s;
    SELECT @D0 = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@CD, @Hoje) s;
    SET @Antes = DATEADD(DAY, -1, @Dt);
    INSERT @t EXEC FIN.FIN_Transferencia_Estornar @IdUsuario = @Adm, @IdTransferencia = @Transf, @Motivo = N'Teste PF1', @DtEstorno = @Antes, @SomenteConferir = 1;
    INSERT @r SELECT N'transferência: data antes dela é recusada', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM @t WHERE SUCESSO = 0 AND AVISOS LIKE N'%ESTORNO_ANTES%'; DELETE @t;
    INSERT @t EXEC FIN.FIN_Transferencia_Estornar @IdUsuario = @Adm, @IdTransferencia = @Transf, @Motivo = N'Teste PF1', @SomenteConferir = 1;
    INSERT @r SELECT N'transferência: avisa a conta fora do saldo e sugere a data', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM @t WHERE SUCESSO = 1 AND AVISOS LIKE N'%ANTERIOR_SALDO%' AND AVISOS LIKE N'%DATA_ORIGINAL%'; DELETE @t;
    INSERT @t EXEC FIN.FIN_Transferencia_Estornar @IdUsuario = @Adm, @IdTransferencia = @Transf, @Motivo = N'Teste PF1';
    INSERT @r SELECT N'transferência: estornou', N'Transferência estornada.', MENSAGEM FROM @t; DELETE @t;
    SELECT @S1 = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@CO, @Hoje) s;
    SELECT @D1 = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@CD, @Hoje) s;
    INSERT @r SELECT N'transferência: origem (antiga) não muda', CONVERT(NVARCHAR(30), @S0), CONVERT(NVARCHAR(30), @S1);
    INSERT @r SELECT N'transferência: destino devolve o valor', CONVERT(NVARCHAR(30), (SELECT t.VALOR FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @Transf)), CONVERT(NVARCHAR(30), @D0 - @D1);
END;

-- 4. vencimento em dia sem banco: 25/12/2026 (sexta, Natal); próximo dia útil 28/12
UPDATE p SET p.VALOR = v.VALOR FROM SIS.Parametro p
INNER JOIN (VALUES ('FIN_BAIXA_MULTA_PERC', N'2.00'), ('FIN_BAIXA_JUROS_MES_PERC', N'1.00'), ('FIN_BAIXA_CARENCIA_DIAS', N'0')) v (CHAVE, VALOR) ON v.CHAVE = p.CHAVE;
SELECT TOP 1 @Par = p.ID_PARCELA FROM FIN.Parcela p INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
WHERE l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND p.SITUACAO = 'ABERTA' AND p.SALDO > 0 AND NOT EXISTS (SELECT 1 FROM COBR.Boleto bo WHERE bo.ID_PARCELA = p.ID_PARCELA) ORDER BY p.ID_PARCELA DESC;
IF @Par IS NOT NULL
BEGIN
    UPDATE FIN.Parcela SET DT_VENCIMENTO = '20261225' WHERE ID_PARCELA = @Par;
    INSERT @r SELECT N'venceu no feriado, pago no próximo dia útil: sem encargos', N'0|0.00|0.00', CONCAT(s.DIAS_ATRASO, N'|', s.MULTA, N'|', s.JUROS) FROM FIN.fn_FIN_Baixa_Sugerir(@Par, '20261228', 3000) s;
    INSERT @r SELECT N'um dia depois: encargos desde o vencimento', N'4|60.00|4.00', CONCAT(s.DIAS_ATRASO, N'|', s.MULTA, N'|', s.JUROS) FROM FIN.fn_FIN_Baixa_Sugerir(@Par, '20261229', 3000) s;
    UPDATE FIN.Parcela SET DT_VENCIMENTO = '20261222' WHERE ID_PARCELA = @Par;
    INSERT @r SELECT N'venceu em dia útil: um dia de atraso', N'1|60.00|1.00', CONCAT(s.DIAS_ATRASO, N'|', s.MULTA, N'|', s.JUROS) FROM FIN.fn_FIN_Baixa_Sugerir(@Par, '20261223', 3000) s;
END;
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TESTES, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
GO
