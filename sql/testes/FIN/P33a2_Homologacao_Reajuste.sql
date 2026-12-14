/*******************************************************************************
  Teste       : P33a2 - reajuste das parcelas de venda (prévia, gravação no lote,
                valor = original × número-índice do mês ÷ número-índice da base,
                parcelas de fora, repetir e mês mais antigo recusados, vencidas
                pelo parâmetro, planilha do mês, desfazer e suas recusas)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 06/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL depois da migração
                P33a1 (FIN.Parcela_Reajuste preenchida); sem parcelas, passa direto.
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
  v1.1 (14/12/2026, P44d / P48): parcela só com crédito abatido entra no
                reajuste; a tela tem 6 ações desde o P39.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(150), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @d TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD_PARCELAS INT, QTD_MUDARAM INT);
DECLARE @pl TABLE (EMPRESA NVARCHAR(200), OBRA NVARCHAR(200), UNIDADE NVARCHAR(200), DT_VENCIMENTO DATE, TIPO_PARCELA NVARCHAR(30), NUMERO_PARCELA NVARCHAR(12),
                   CLIENTE NVARCHAR(200), VALOR DECIMAL(18,2), SALDO DECIMAL(18,2), SOFRE_REAJUSTE BIT, ULTIMO_MES_INDICE DATE, ULTIMO_FATOR DECIMAL(18,8),
                   ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, ID_EMPRESA INT, MES_VENCIMENTO DATE);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Ok BIT, @Msg NVARCHAR(400), @Id INT, @Id2 INT, @Qtd INT, @Esperado INT, @Vencidas INT, @Antes DECIMAL(18,2), @P BIGINT;
DECLARE @Num DECIMAL(18,6) = CAD.fn_CAD_Indice_Numero('INCC-M', '2026-11-01');

INSERT @r SELECT N'estrutura: 2 tabelas, 4 procedures, função do tipo, tela FIN_REAJUSTE com 6 ações (P39: IMPRIMIR e ENVIAR), 4 parâmetros', N'2|4|1|6|4',
       CAST((SELECT COUNT(*) FROM sys.tables WHERE object_id IN (OBJECT_ID(N'FIN.Reajuste'), OBJECT_ID(N'FIN.Reajuste_Item'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id IN (OBJECT_ID(N'FIN.FIN_Reajuste_Aplicar'), OBJECT_ID(N'FIN.FIN_Reajuste_Desfazer'),
                                                                     OBJECT_ID(N'FIN.FIN_Reajuste_Listar'), OBJECT_ID(N'FIN.FIN_Reajuste_Planilha_Listar'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.objects WHERE object_id = OBJECT_ID(N'FIN.fn_FIN_Tipo_Parcela_Nome')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'FIN_REAJUSTE') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE LIKE 'FIN[_]REAJUSTE[_]%') AS NVARCHAR(5));
INSERT @r SELECT N'tipo de parcela arrumado: Semestral4, Aual, Mensais, CHAVES', N'Semestral 4|Anual|Mensal|Chaves',
       FIN.fn_FIN_Tipo_Parcela_Nome(N'Semestral4', 'ARRUMADO') + N'|' + FIN.fn_FIN_Tipo_Parcela_Nome(N'Aual', 'ARRUMADO') + N'|'
     + FIN.fn_FIN_Tipo_Parcela_Nome(N'Mensais', 'ARRUMADO') + N'|' + FIN.fn_FIN_Tipo_Parcela_Nome(N'CHAVES', 'ARRUMADO');

IF EXISTS (SELECT 1 FROM FIN.Parcela_Reajuste) AND @Num IS NOT NULL
BEGIN
    BEGIN TRAN;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('FIN_REAJUSTE', 'CAD_INDICE');
    UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN');
    UPDATE SIS.Parametro SET VALOR = N'2' WHERE CHAVE = 'FIN_REAJUSTE_MESES_APOS_INDICE';
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_REAJUSTE_VENCIDAS';
    UPDATE SIS.Parametro SET VALOR = N'8' WHERE CHAVE = 'FIN_REAJUSTE_CASAS_FATOR';
    UPDATE FIN.Reajuste SET SITUACAO = 'DESFEITO' WHERE SITUACAO = 'APLICADO';
    SET @Esperado = (SELECT COUNT(*) FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela p ON p.ID_PARCELA = r.ID_PARCELA JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                     WHERE r.SOFRE_REAJUSTE = 1 AND (p.SITUACAO = 'ABERTA' OR (p.SITUACAO = 'PARCIAL' AND NOT EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) v JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0) AND ROUND(r.VALOR_BASE * ROUND(@Num / r.NUMERO_INDICE_BASE, 8), 2) > p.VALOR_BAIXADO)) AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND p.DT_VENCIMENTO >= '2027-01-01'
                       AND ROUND(r.VALOR_BASE * ROUND(@Num / r.NUMERO_INDICE_BASE, 8), 2) <> p.VALOR AND r.MES_BASE IS NULL OR (r.SOFRE_REAJUSTE = 1 AND (p.SITUACAO = 'ABERTA' OR (p.SITUACAO = 'PARCIAL' AND NOT EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) v JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0) AND ROUND(r.VALOR_BASE * ROUND(@Num / r.NUMERO_INDICE_BASE, 8), 2) > p.VALOR_BAIXADO)) AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND p.DT_VENCIMENTO >= '2027-01-01'
                       AND ROUND(r.VALOR_BASE * ROUND(@Num / r.NUMERO_INDICE_BASE, 8), 2) <> p.VALOR AND r.MES_BASE <= '2026-11-01'));

    -- 1) Prévia do INCC-M de nov/26: vencimentos a partir de jan/27; nada gravado
    SET @Antes = (SELECT SUM(VALOR) FROM FIN.Parcela WHERE ID_PARCELA IN (SELECT ID_PARCELA FROM FIN.Parcela_Reajuste));
    EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = '2026-11-01', @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
    INSERT @r SELECT N'prévia nov/26: parcelas prontas = as que mudam a partir de jan/27; nada gravado', N'1|S|S',
           CAST(@Ok AS NVARCHAR(1)) + N'|' + CASE WHEN @Msg LIKE CAST(@Esperado AS NVARCHAR(10)) + N' parcela(s) prontas%' THEN N'S' ELSE @Msg + N' esp ' + CAST(@Esperado AS NVARCHAR(10)) END + N'|'
         + CASE WHEN (SELECT SUM(VALOR) FROM FIN.Parcela WHERE ID_PARCELA IN (SELECT ID_PARCELA FROM FIN.Parcela_Reajuste)) = @Antes THEN N'S' ELSE N'N' END;

    -- 2) Gravação
    EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = '2026-11-01', @SomenteConferir = 0, @SemResultado = 1,
         @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @IdReajuste = @Id OUTPUT, @QtdReajustadas = @Qtd OUTPUT;
    INSERT @r SELECT N'grava: todas as prontas, num lote REAJUSTE, histórico com os itens', N'1|S|S|S',
           CAST(@Ok AS NVARCHAR(1)) + N'|' + CASE WHEN @Qtd = @Esperado THEN N'S' ELSE CAST(@Qtd AS NVARCHAR(10)) END + N'|'
         + CASE WHEN EXISTS (SELECT 1 FROM FIN.Reajuste r JOIN SIS.Lote l ON l.ID_LOTE = r.ID_LOTE WHERE r.ID_REAJUSTE = @Id AND l.ORIGEM = 'REAJUSTE' AND l.QTD_REGISTROS = @Qtd) THEN N'S' ELSE N'N' END + N'|'
         + CASE WHEN (SELECT COUNT(*) FROM FIN.Reajuste_Item WHERE ID_REAJUSTE = @Id) = @Qtd THEN N'S' ELSE N'N' END;
    INSERT @r SELECT N'valor novo = original × arredonda(4.531,86 ÷ base, 8) em 2 casas, na parcela e no lançamento', N'0|0',
           CAST((SELECT COUNT(*) FROM FIN.Reajuste_Item i JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = i.ID_PARCELA JOIN FIN.Parcela p ON p.ID_PARCELA = i.ID_PARCELA
                 WHERE i.ID_REAJUSTE = @Id AND (p.VALOR <> ROUND(r.VALOR_BASE * ROUND(@Num / r.NUMERO_INDICE_BASE, 8), 2) OR i.FATOR <> ROUND(@Num / r.NUMERO_INDICE_BASE, 8))) AS NVARCHAR(10)) + N'|'
         + CAST((SELECT COUNT(*) FROM FIN.Reajuste_Item i JOIN FIN.Parcela p ON p.ID_PARCELA = i.ID_PARCELA JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                 WHERE i.ID_REAJUSTE = @Id AND l.VALOR_TOTAL <> p.VALOR) AS NVARCHAR(10));
    INSERT @r SELECT N'vencimentos de dezembro não mudam; último mês da parcela = nov/26', N'0|0',
           CAST((SELECT COUNT(*) FROM FIN.Reajuste_Item i JOIN FIN.Parcela p ON p.ID_PARCELA = i.ID_PARCELA WHERE i.ID_REAJUSTE = @Id AND p.DT_VENCIMENTO < '2027-01-01') AS NVARCHAR(10)) + N'|'
         + CAST((SELECT COUNT(*) FROM FIN.Reajuste_Item i JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = i.ID_PARCELA WHERE i.ID_REAJUSTE = @Id AND ISNULL(r.ULTIMO_MES_INDICE, '19000101') <> '2026-11-01') AS NVARCHAR(10));

    -- 3) Recusas: o mesmo mês de novo; um mês mais antigo
    EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = '2026-11-01', @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
    INSERT @r SELECT N'o mesmo mês de novo: recusa (desfaça antes)', N'0|S', CAST(@Ok AS NVARCHAR(1)) + N'|' + CASE WHEN @Msg LIKE N'%já foi aplicado%' THEN N'S' ELSE @Msg END;
    EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = '2026-10-01', @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
    INSERT @r SELECT N'mês mais antigo por cima: recusa', N'0|S', CAST(@Ok AS NVARCHAR(1)) + N'|' + CASE WHEN @Msg LIKE N'%mês mais novo%' THEN N'S' ELSE @Msg END;
    EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = '2099-01-01', @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
    INSERT @r SELECT N'índice do mês não cadastrado: recusa', N'0|S', CAST(@Ok AS NVARCHAR(1)) + N'|' + CASE WHEN @Msg LIKE N'%ainda não foi cadastrado%' THEN N'S' ELSE @Msg END;
    EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = -1, @MesIndice = '2026-11-01', @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
    INSERT @r SELECT N'sem permissão: recusa', N'0|S', CAST(@Ok AS NVARCHAR(1)) + N'|' + CASE WHEN @Msg LIKE N'Você não tem permissão%' THEN N'S' ELSE @Msg END;

    -- 4) Planilha de janeiro/2027: só parcelas de venda em aberto de janeiro, com os valores novos
    INSERT @pl EXEC FIN.FIN_Reajuste_Planilha_Listar @IdUsuario = @Geral, @MesVencimento = '2027-01-01';
    INSERT @r SELECT N'planilha jan/27: todas as parcelas de venda abertas de janeiro, valor = o da parcela', N'S|0|0',
           CASE WHEN (SELECT COUNT(*) FROM @pl) = (SELECT COUNT(*) FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela p ON p.ID_PARCELA = r.ID_PARCELA JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                                                    WHERE p.DT_VENCIMENTO BETWEEN '2027-01-01' AND '2027-01-31' AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL)
                     AND (SELECT COUNT(*) FROM @pl) > 0 THEN N'S' ELSE N'N' END + N'|'
         + CAST((SELECT COUNT(*) FROM @pl x JOIN FIN.Parcela p ON p.ID_PARCELA = x.ID_PARCELA WHERE x.VALOR <> p.VALOR) AS NVARCHAR(5)) + N'|'
         + CAST((SELECT COUNT(*) FROM @pl WHERE CLIENTE = N'' OR TIPO_PARCELA = N'' OR NUMERO_PARCELA NOT LIKE N'%/%') AS NVARCHAR(5));
    UPDATE SIS.Parametro SET VALOR = N'ARRUMADO' WHERE CHAVE = 'FIN_REAJUSTE_TIPO_PARCELA';
    DELETE @pl; INSERT @pl EXEC FIN.FIN_Reajuste_Planilha_Listar @IdUsuario = @Geral, @MesVencimento = '2027-01-01';
    INSERT @r SELECT N'planilha com tipo arrumado: nenhum "Mensais", "Aual" ou "Semestral4"', N'0',
           CAST((SELECT COUNT(*) FROM @pl WHERE TIPO_PARCELA IN (N'Mensais', N'Aual', N'Semestral4')) AS NVARCHAR(5));
    UPDATE SIS.Parametro SET VALOR = N'ACCESS' WHERE CHAVE = 'FIN_REAJUSTE_TIPO_PARCELA';

    -- 5) Desfazer: sem motivo recusa; com motivo volta tudo; depois pode aplicar de novo
    INSERT @d EXEC FIN.FIN_Reajuste_Desfazer @IdUsuario = @Geral, @IdReajuste = @Id;
    INSERT @r SELECT N'desfazer sem motivo: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @d); DELETE @d;
    INSERT @d EXEC FIN.FIN_Reajuste_Desfazer @IdUsuario = @Geral, @IdReajuste = @Id, @Motivo = N'teste P33a2';
    INSERT @r SELECT N'desfazer: valores voltam (soma igual à de antes), reajuste DESFEITO, último mês volta', N'1|S|DESFEITO|0',
           (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @d) + N'|'
         + CASE WHEN (SELECT SUM(VALOR) FROM FIN.Parcela WHERE ID_PARCELA IN (SELECT ID_PARCELA FROM FIN.Parcela_Reajuste)) = @Antes THEN N'S' ELSE N'N' END + N'|'
         + (SELECT SITUACAO FROM FIN.Reajuste WHERE ID_REAJUSTE = @Id) + N'|'
         + CAST((SELECT COUNT(*) FROM FIN.Reajuste_Item i JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = i.ID_PARCELA WHERE i.ID_REAJUSTE = @Id AND r.ULTIMO_MES_INDICE = '2026-11-01') AS NVARCHAR(5)); DELETE @d;
    EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = '2026-11-01', @SomenteConferir = 0, @SemResultado = 1,
         @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @IdReajuste = @Id2 OUTPUT, @QtdReajustadas = @Qtd OUTPUT;
    INSERT @r SELECT N'depois de desfeito, o mesmo mês pode ser aplicado de novo', N'1', CAST(@Ok AS NVARCHAR(1));

    -- 6) Uma parcela mudou depois: desfazer recusa e diz quantas
    SET @P = (SELECT TOP 1 ID_PARCELA FROM FIN.Reajuste_Item WHERE ID_REAJUSTE = @Id2 ORDER BY ID_PARCELA);
    UPDATE FIN.Parcela SET VALOR = VALOR + 1 WHERE ID_PARCELA = @P;
    INSERT @d EXEC FIN.FIN_Reajuste_Desfazer @IdUsuario = @Geral, @IdReajuste = @Id2, @Motivo = N'teste';
    INSERT @r SELECT N'parcela mudou depois do reajuste: desfazer recusa (1 mudou)', N'0|1', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) + N'|' + CAST(QTD_MUDARAM AS NVARCHAR(5)) FROM @d); DELETE @d;
    UPDATE FIN.Parcela SET VALOR = VALOR - 1 WHERE ID_PARCELA = @P;

    -- 7) Vencidas pelo parâmetro (S): a prévia de dez/26 inclui as vencidas não pagas
    INSERT @d EXEC FIN.FIN_Reajuste_Desfazer @IdUsuario = @Geral, @IdReajuste = @Id2, @Motivo = N'teste'; DELETE @d;
    EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = '2026-11-01', @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
    SET @Vencidas = TRY_CONVERT(INT, LEFT(@Msg, CHARINDEX(N' ', @Msg) - 1));
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_REAJUSTE_VENCIDAS';
    EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = '2026-11-01', @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
    INSERT @r SELECT N'FIN_REAJUSTE_VENCIDAS = S: entram mais parcelas (as vencidas e as de dezembro)', N'S',
           CASE WHEN TRY_CONVERT(INT, LEFT(@Msg, CHARINDEX(N' ', @Msg) - 1)) > @Vencidas THEN N'S' ELSE @Msg END;
    ROLLBACK;
END
ELSE
    INSERT @r VALUES (N'sem parcelas de venda migradas: o resto passa direto', N'S', N'S');

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0', CAST((SELECT COUNT(*) FROM FIN.Reajuste) AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
