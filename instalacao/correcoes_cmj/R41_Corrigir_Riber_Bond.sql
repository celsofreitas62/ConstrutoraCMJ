/* SisCMJ - tira a Riber Bond (6 parcelas de 9.784,17, canceladas pela Renata) do livro caixa e do custo da Orion. Dúvida R41.
   O pagamento real está no lançamento da Natutec, que não é tocado.
   O que faz:
     1) livro caixa: tira as 2 linhas do Access de 20/12/2026 (a despesa e o pagamento com cartão, que se anulam);
     2) custo: tira as 2 linhas do Access da Riber Bond (parcela 1/6, em 20/12/2026, e parcela 6/6, em 20/05/2026);
     3) leva cada um dos 6 estornos de 21/12 para a data da baixa que ele desfez: assim cada mês fica em zero.
   Não mexe em saldo de banco, lançamento, parcela nem na Natutec. As linhas tiradas ficam guardadas na auditoria.
   Segurança: só grava se tudo estiver como o esperado e se o resultado fechar em zero mês a mês; senão desfaz tudo.
   Rodar de novo não faz mal: ele avisa que já foi corrigido.
   Como usar: abrir no SSMS do servidor da CMJ, apertar F5 e mandar a imagem do resultado na conversa com o Claude. */
USE [SISTEMACMJ];
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;
DECLARE @Valor DECIMAL(18,2) = 9784.17, @Emp INT, @Pessoa INT, @Msg NVARCHAR(400) = N'', @N INT, @Quem NVARCHAR(100) = N'correcao R41';
DECLARE @L TABLE (ID_LANCAMENTO BIGINT PRIMARY KEY, DT_BAIXA DATE NOT NULL);
INSERT INTO @L VALUES (7705, '20261220'), (7706, '20270120'), (7707, '20270220'), (7708, '20270320'), (7709, '20270420'), (7710, '20260520');
DECLARE @Est TABLE (ID_BAIXA BIGINT PRIMARY KEY, DT_CERTA DATE NOT NULL, DT_ATUAL DATE NOT NULL);
DECLARE @Antes TABLE (ONDE VARCHAR(10), MES CHAR(7), VALOR DECIMAL(18,2), LINHAS INT);
DECLARE @Depois TABLE (ONDE VARCHAR(10), MES CHAR(7), VALOR DECIMAL(18,2), LINHAS INT);
DECLARE @Saldo1 DECIMAL(18,2), @Saldo2 DECIMAL(18,2);

BEGIN TRY
    SELECT @Emp = MAX(l.ID_EMPRESA), @Pessoa = MAX(l.ID_PESSOA) FROM FIN.Lancamento l WHERE l.ID_LANCAMENTO = 7705;
    IF NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @Pessoa AND p.NOME LIKE N'Riber Bond%')
        SET @Msg = N'O lançamento 7705 não é da Riber Bond.';

    BEGIN TRANSACTION;

    -- As baixas e os estornos dos 6 lançamentos
    INSERT INTO @Est (ID_BAIXA, DT_CERTA, DT_ATUAL)
    SELECT e.ID_BAIXA, o.DT_PAGAMENTO, e.DT_PAGAMENTO
    FROM @L x
    INNER JOIN FIN.Parcela pa ON pa.ID_LANCAMENTO = x.ID_LANCAMENTO
    INNER JOIN FIN.Baixa o WITH (UPDLOCK, HOLDLOCK) ON o.ID_PARCELA = pa.ID_PARCELA AND o.ID_BAIXA_ESTORNADA IS NULL AND o.DT_PAGAMENTO = x.DT_BAIXA AND o.VALOR_LIQUIDO = @Valor
    INNER JOIN FIN.Baixa e WITH (UPDLOCK, HOLDLOCK) ON e.ID_BAIXA_ESTORNADA = o.ID_BAIXA AND e.VALOR_LIQUIDO = -@Valor;

    IF @Msg = N'' AND (SELECT COUNT(*) FROM @Est) = 6 AND NOT EXISTS (SELECT 1 FROM @Est WHERE DT_ATUAL <> DT_CERTA)
       AND NOT EXISTS (SELECT 1 FROM FIN.Livro_Linha_Migrada WHERE NUM_ACCESS IN (310303, 310310)) AND NOT EXISTS (SELECT 1 FROM FIN.Custo_Linha_Migrada WHERE NUM_ACCESS IN (310303, 310308))
        SET @Msg = N'JA';

    -- Tudo precisa estar como o esperado
    IF @Msg = N''
    BEGIN
        IF (SELECT COUNT(*) FROM @L x INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = x.ID_LANCAMENTO WHERE l.ID_PESSOA = @Pessoa AND l.SITUACAO = 'CANCELADO' AND l.VALOR_TOTAL = @Valor) <> 6
            SET @Msg = N'Os 6 lançamentos da Riber Bond (7705 a 7710) não estão todos cancelados: a Renata precisa cancelar o que falta. ';
        IF (SELECT COUNT(*) FROM @Est) <> 6 OR EXISTS (SELECT 1 FROM @Est WHERE DT_ATUAL NOT IN ('20261221', DT_CERTA))
            SET @Msg += N'Os 6 estornos não estão como o esperado. ';
        IF (SELECT COUNT(*) FROM FIN.Livro_Linha_Migrada g WITH (UPDLOCK, HOLDLOCK) WHERE g.ID_EMPRESA = @Emp AND g.ID_PESSOA = @Pessoa AND g.DATA = '20261220'
              AND ((g.NUM_ACCESS = 310303 AND g.VALOR = -@Valor) OR (g.NUM_ACCESS = 310310 AND g.VALOR = @Valor))) <> 2
            SET @Msg += N'As 2 linhas do livro caixa não estão como o esperado. ';
        IF (SELECT COUNT(*) FROM FIN.Custo_Linha_Migrada g WITH (UPDLOCK, HOLDLOCK) WHERE g.ID_PESSOA = @Pessoa AND g.VALOR = @Valor AND g.NATUREZA = 'D'
              AND ((g.NUM_ACCESS = 310303 AND g.DT_PAGAMENTO = '20261220') OR (g.NUM_ACCESS = 310308 AND g.DT_PAGAMENTO = '20260520'))) <> 2
            SET @Msg += N'As 2 linhas do custo não estão como o esperado. ';
        IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento l INNER JOIN CAD.Pessoa p ON p.ID_PESSOA = l.ID_PESSOA INNER JOIN FIN.Parcela pa ON pa.ID_LANCAMENTO = l.ID_LANCAMENTO INNER JOIN FIN.Baixa b ON b.ID_PARCELA = pa.ID_PARCELA
                       WHERE l.ID_EMPRESA = @Emp AND l.SITUACAO = 'ATIVO' AND p.NOME LIKE N'%Natutec%' AND b.ID_BAIXA_ESTORNADA IS NULL AND b.DT_PAGAMENTO > '20261220'
                         AND NOT EXISTS (SELECT 1 FROM FIN.Baixa e WHERE e.ID_BAIXA_ESTORNADA = b.ID_BAIXA))
            SET @Msg += N'Não achei a parcela paga da Natutec na Orion depois de 20/12: sem ela, a despesa sumiria do livro. ';
        IF EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = @Emp AND m.FECHADO = 1 AND m.MES IN ('20260501', '20261201', '20270101', '20270201', '20270301', '20270401'))
            SET @Msg += N'Há mês já fechado na contabilidade. ';
        IF EXISTS (SELECT 1 FROM FIN.Livro_Entrega v WHERE ISNULL(v.ID_EMPRESA, @Emp) = @Emp AND v.SITUACAO = 'ENTREGUE' AND v.DT_ATE >= '20261220')
            SET @Msg += N'O livro caixa de dezembro da Orion já foi entregue ao contador. ';
    END;

    IF @Msg = N''
    BEGIN
        INSERT INTO @Antes SELECT 'LIVRO', CONVERT(CHAR(7), f.DATA, 126), SUM(f.VALOR), COUNT(*) FROM FIN.fn_FIN_Livro_Linhas(@Emp, '20271231', 'INTEGRADOS', N'', 0, 1) f WHERE f.ID_PESSOA = @Pessoa GROUP BY CONVERT(CHAR(7), f.DATA, 126);
        INSERT INTO @Antes SELECT 'CUSTO', CONVERT(CHAR(7), f.DT_PAGAMENTO, 126), SUM(f.VALOR), COUNT(*) FROM FIN.fn_FIN_Custo_Linhas(@Emp, NULL, '20271231') f WHERE f.ID_PESSOA = @Pessoa AND f.DT_PAGAMENTO >= '20260101' GROUP BY CONVERT(CHAR(7), f.DT_PAGAMENTO, 126);
        SELECT @Saldo1 = SUM(f.VALOR) FROM FIN.fn_FIN_Livro_Linhas(@Emp, '20261231', 'INTEGRADOS', N'', 0, 1) f;

        -- Guarda na auditoria o que sai (dá para voltar atrás)
        INSERT INTO SIS.Auditoria (TABELA, ID_REGISTRO, OPERACAO, CAMPO, VALOR_ANTES, USUARIO, ORIGEM)
        SELECT N'FIN.Livro_Linha_Migrada', g.ID_LINHA, 'E', N'(linha)', (SELECT x.* FROM FIN.Livro_Linha_Migrada x WHERE x.ID_LINHA = g.ID_LINHA FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER), @Quem, N'R41 Riber Bond'
        FROM FIN.Livro_Linha_Migrada g WHERE g.NUM_ACCESS IN (310303, 310310) AND g.ID_PESSOA = @Pessoa
        UNION ALL
        SELECT N'FIN.Custo_Linha_Migrada', g.ID_LINHA, 'E', N'(linha)', (SELECT x.* FROM FIN.Custo_Linha_Migrada x WHERE x.ID_LINHA = g.ID_LINHA FOR JSON PATH, INCLUDE_NULL_VALUES, WITHOUT_ARRAY_WRAPPER), @Quem, N'R41 Riber Bond'
        FROM FIN.Custo_Linha_Migrada g WHERE g.NUM_ACCESS IN (310303, 310308) AND g.ID_PESSOA = @Pessoa;
        SET @N = @@ROWCOUNT;
        IF @N <> 4 SET @Msg = N'As linhas do Access não são exatamente 4.';

        DELETE FROM FIN.Livro_Linha_Migrada WHERE NUM_ACCESS IN (310303, 310310) AND ID_PESSOA = @Pessoa;
        DELETE FROM FIN.Custo_Linha_Migrada WHERE NUM_ACCESS IN (310303, 310308) AND ID_PESSOA = @Pessoa;
        UPDATE b SET b.DT_PAGAMENTO = e.DT_CERTA, b.DT_ALTERACAO = SYSDATETIME(), b.USUARIO_ALTERACAO = @Quem
        FROM FIN.Baixa b INNER JOIN @Est e ON e.ID_BAIXA = b.ID_BAIXA WHERE b.DT_PAGAMENTO <> e.DT_CERTA;

        INSERT INTO @Depois SELECT 'LIVRO', CONVERT(CHAR(7), f.DATA, 126), SUM(f.VALOR), COUNT(*) FROM FIN.fn_FIN_Livro_Linhas(@Emp, '20271231', 'INTEGRADOS', N'', 0, 1) f WHERE f.ID_PESSOA = @Pessoa GROUP BY CONVERT(CHAR(7), f.DATA, 126);
        INSERT INTO @Depois SELECT 'CUSTO', CONVERT(CHAR(7), f.DT_PAGAMENTO, 126), SUM(f.VALOR), COUNT(*) FROM FIN.fn_FIN_Custo_Linhas(@Emp, NULL, '20271231') f WHERE f.ID_PESSOA = @Pessoa AND f.DT_PAGAMENTO >= '20260101' GROUP BY CONVERT(CHAR(7), f.DT_PAGAMENTO, 126);
        SELECT @Saldo2 = SUM(f.VALOR) FROM FIN.fn_FIN_Livro_Linhas(@Emp, '20261231', 'INTEGRADOS', N'', 0, 1) f;

        IF EXISTS (SELECT 1 FROM @Depois WHERE VALOR <> 0) SET @Msg += N'O resultado não fechou em zero em todos os meses. ';
        IF EXISTS (SELECT 1 FROM @Depois WHERE MES IN ('2026-05', '2026-12')) SET @Msg += N'A Riber Bond ainda aparece em 2026. ';
        IF ISNULL(@Saldo2, 0) - ISNULL(@Saldo1, 0) <> -ISNULL((SELECT SUM(VALOR) FROM @Antes WHERE ONDE = 'LIVRO' AND MES <= '2026-12'), 0) SET @Msg += N'O saldo do livro mudou num valor inesperado. ';
        IF EXISTS (SELECT 1 FROM @L x INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = x.ID_LANCAMENTO INNER JOIN FIN.Parcela pa ON pa.ID_LANCAMENTO = l.ID_LANCAMENTO WHERE l.SITUACAO <> 'CANCELADO' OR pa.SITUACAO <> 'CANCELADA' OR pa.VALOR_BAIXADO <> 0)
            SET @Msg += N'Uma parcela cancelada mudou de situação. ';
    END;

    IF @Msg = N'' COMMIT TRANSACTION; ELSE ROLLBACK TRANSACTION;

    SELECT CASE @Msg WHEN N'' THEN N'CORRIGIDO: a Riber Bond saiu do livro caixa e do custo.' WHEN N'JA' THEN N'JÁ ESTAVA CORRIGIDO: nada foi mudado agora.' ELSE N'NADA FOI MUDADO. ' + @Msg END AS RESULTADO;
    IF @Msg = N''
    BEGIN
        SELECT a.ONDE, a.MES, a.VALOR AS RIBER_BOND_ANTES, ISNULL(d.VALOR, 0) AS RIBER_BOND_AGORA, a.LINHAS AS LINHAS_ANTES, ISNULL(d.LINHAS, 0) AS LINHAS_AGORA FROM @Antes a LEFT JOIN @Depois d ON d.ONDE = a.ONDE AND d.MES = a.MES ORDER BY a.ONDE DESC, a.MES;
        SELECT @Saldo2 - @Saldo1 AS MUDANCA_NO_SALDO_DO_LIVRO_EM_31_12;
    END;
    -- Para conferir: a Natutec na Orion (não foi tocada)
    SELECT l.ID_LANCAMENTO, LEFT(p.NOME, 30) AS PARCEIRO, b.DT_PAGAMENTO, b.VALOR_LIQUIDO
    FROM FIN.Lancamento l INNER JOIN CAD.Pessoa p ON p.ID_PESSOA = l.ID_PESSOA INNER JOIN FIN.Parcela pa ON pa.ID_LANCAMENTO = l.ID_LANCAMENTO INNER JOIN FIN.Baixa b ON b.ID_PARCELA = pa.ID_PARCELA
    WHERE l.ID_EMPRESA = @Emp AND p.NOME LIKE N'%Natutec%' ORDER BY b.DT_PAGAMENTO;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    SELECT N'NADA FOI MUDADO. Erro: ' + ERROR_MESSAGE() AS RESULTADO;
END CATCH;
GO
