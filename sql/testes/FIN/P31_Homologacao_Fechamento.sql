/*******************************************************************************
  Teste       : P31 - fechamento contábil do mês: conferência, fechar com e sem
                pendência, trava dos lançamentos contábeis no mês fechado,
                reabrir, documentos e extrato do pacote, permissões.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL.
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(400));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, PENDENTE BIT, QTD_PENDENCIAS INT, AVISO NVARCHAR(400));
DECLARE @l TABLE (ID_EMPRESA INT, EMPRESA NVARCHAR(150), MES DATE, FECHADO BIT, DT_FECHAMENTO DATETIME2(0), USUARIO_FECHAMENTO NVARCHAR(100), OBSERVACAO NVARCHAR(400), DT_REABERTURA DATETIME2(0),
                  USUARIO_REABERTURA NVARCHAR(100), MOTIVO_REABERTURA NVARCHAR(400), MES_TERMINADO BIT, QTD_PENDENCIAS INT, CONFERENCIA NVARCHAR(MAX), DT_HORA_ENTREGA DATETIME2(0), DESTINATARIO NVARCHAR(200),
                  FORMA_ENTREGA VARCHAR(20), QTD_ARQUIVOS INT, PODE_FECHAR BIT, PODE_REABRIR BIT, PODE_BAIXAR BIT);
DECLARE @c TABLE (ITEM VARCHAR(20), NIVEL VARCHAR(10), ID_REGISTRO BIGINT, DATA DATE, DESCRICAO NVARCHAR(400), VALOR DECIMAL(18,2), LINK VARCHAR(200), QTD_TOTAL INT);
DECLARE @d TABLE (ID_BAIXA BIGINT, DT_PAGAMENTO DATE, TIPO CHAR(1), ID_LANCAMENTO BIGINT, INTEGRACAO VARCHAR(20), PARCEIRO NVARCHAR(150), DOCUMENTO NVARCHAR(60), PARCELA NVARCHAR(12), PLANO NVARCHAR(200),
                  CENTRO NVARCHAR(200), CONTA NVARCHAR(100), VALOR DECIMAL(18,2), DISPENSA_NF BIT, ID_ANEXO BIGINT, TIPO_ANEXO NVARCHAR(100), NOME_ORIGINAL NVARCHAR(260), EXTENSAO VARCHAR(20), TAMANHO_BYTES BIGINT, HASH_SHA256 VARBINARY(32), CAMINHO NVARCHAR(4000));
DECLARE @x TABLE (ID_CONTA INT, CONTA NVARCHAR(100), BANCO NVARCHAR(100), DT DATE, HISTORICO NVARCHAR(400), DOCUMENTO NVARCHAR(100), VALOR DECIMAL(18,2), SITUACAO VARCHAR(12), MOTIVO NVARCHAR(400));
DECLARE @Adm INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'celso'), @Ver INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'claude.sover');
DECLARE @Emp INT, @EmpFora INT, @Mes DATE = '20261101', @Lanc BIGINT, @Msg NVARCHAR(400), @Q INT, @V DECIMAL(18,2);

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO = 'FIN_FECHAMENTO';
UPDATE FIN.Mes_Fechado SET FECHADO = 0 WHERE FECHADO = 1;
INSERT @r SELECT N'tela FIN-0016 com VER, INCLUIR, REABRIR, EXPORTAR, IMPRIMIR, ENVIAR', N'FIN-0016|6',
       (SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'FIN_FECHAMENTO') + N'|' + CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'FIN_FECHAMENTO') AS NVARCHAR(5));

-- empresa com mais pagamentos em novembro
SELECT TOP 1 @Emp = l.ID_EMPRESA FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = l.ID_EMPRESA AND e.LIVRO_CONTABIL = 1 AND e.ATIVO = 1
WHERE b.DT_PAGAMENTO BETWEEN '20261101' AND '20261130' AND l.TIPO = 'P' AND l.INTEGRACAO = 'COMPLETA' GROUP BY l.ID_EMPRESA ORDER BY COUNT(*) DESC, l.ID_EMPRESA;
SELECT TOP 1 @EmpFora = e.ID_EMPRESA FROM CAD.Empresa e WHERE e.LIVRO_CONTABIL = 0 ORDER BY e.ID_EMPRESA;

IF @Emp IS NOT NULL AND @Adm IS NOT NULL
BEGIN
    INSERT @l EXEC FIN.FIN_Fechamento_Listar @IdUsuario = @Adm, @Mes = @Mes;
    INSERT @r SELECT N'lista: só e todas as empresas do livro', CAST((SELECT COUNT(*) FROM CAD.Empresa WHERE LIVRO_CONTABIL = 1 AND ATIVO = 1 AND DT_EXCLUSAO IS NULL) AS NVARCHAR(5)), CAST(COUNT(*) AS NVARCHAR(5)) FROM @l;
    SELECT @Q = COUNT(*) FROM FIN.fn_FIN_Fechamento_Conferencia(@Emp, '20261115') WHERE NIVEL = 'PENDENCIA';
    INSERT @r SELECT N'lista: pendências iguais às da conferência (qualquer dia do mês)', CAST(@Q AS NVARCHAR(10)), CAST(QTD_PENDENCIAS AS NVARCHAR(10)) FROM @l WHERE ID_EMPRESA = @Emp;
    INSERT @c EXEC FIN.FIN_Fechamento_Conferencia_Listar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes;
    INSERT @r SELECT N'casos: mesma quantidade de pendências', CAST(@Q AS NVARCHAR(10)), CAST(COUNT(*) AS NVARCHAR(10)) FROM @c WHERE NIVEL = 'PENDENCIA';
    INSERT @r SELECT N'casos: todos com link e descrição', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM @c WHERE ISNULL(LINK, '') = '' OR ISNULL(DESCRICAO, N'') = N'';
    INSERT @r SELECT N'casos: livro sem entrega aparece', N'1', CAST(COUNT(*) AS NVARCHAR(10)) FROM @c WHERE ITEM = 'LIVRO_SEM_ENTREGA';

    INSERT @r SELECT N'casos: caixa do livro, caixa e permuta fora do extrato e do fechamento de caixa', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM @c c INNER JOIN BANCO.Conta k ON k.ID_CONTA = c.ID_REGISTRO
    WHERE (c.ITEM = 'CAIXA_ABERTO' AND k.DESCRICAO = SIS.fn_SIS_Parametro('FIN_LIVRO_CAIXA_CONTABIL')) OR (c.ITEM = 'SEM_EXTRATO' AND k.TIPO IN ('CAIXA', 'PERMUTA'));

    -- despesa paga sem número e sem nota: entra em SEM_NOTA; com número, vira SEM_ARQUIVO; conta que dispensa NF sai
    SELECT TOP 1 @Lanc = c.ID_REGISTRO FROM @c c WHERE c.ITEM = 'SEM_ARQUIVO' ORDER BY c.ID_REGISTRO DESC;
    IF @Lanc IS NOT NULL
    BEGIN
        UPDATE FIN.Lancamento SET DOCUMENTO = N'' WHERE ID_LANCAMENTO = @Lanc;
        INSERT @r SELECT N'pago sem número e sem nota: pendência', N'SEM_NOTA', MAX(ITEM) FROM FIN.fn_FIN_Fechamento_Conferencia(@Emp, @Mes) WHERE ID_REGISTRO = @Lanc AND ITEM IN ('SEM_NOTA', 'SEM_ARQUIVO');
        UPDATE pc SET pc.DISPENSA_NF = 1 FROM CAD.Plano_Conta pc INNER JOIN FIN.Lancamento l ON l.ID_PLANO_CONTA = pc.ID_PLANO_CONTA WHERE l.ID_LANCAMENTO = @Lanc;
        INSERT @r SELECT N'conta que dispensa nota: sai', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.fn_FIN_Fechamento_Conferencia(@Emp, @Mes) WHERE ID_REGISTRO = @Lanc AND ITEM IN ('SEM_NOTA', 'SEM_ARQUIVO');
        UPDATE pc SET pc.DISPENSA_NF = 0 FROM CAD.Plano_Conta pc INNER JOIN FIN.Lancamento l ON l.ID_PLANO_CONTA = pc.ID_PLANO_CONTA WHERE l.ID_LANCAMENTO = @Lanc;
    END;

    -- documentos: soma igual à das baixas integradas
    INSERT @d EXEC FIN.FIN_Fechamento_Documento_Listar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes;
    SELECT @V = SUM(b.VALOR_LIQUIDO) FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
    INNER JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
    WHERE l.ID_EMPRESA = @Emp AND l.TIPO = 'P' AND l.INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL') AND cc.CONTABIL = 1 AND b.DT_PAGAMENTO BETWEEN '20261101' AND '20261130'
      AND b.ID_BAIXA_ESTORNADA IS NULL AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA);
    INSERT @r SELECT N'documentos: soma dos pagamentos', CONVERT(NVARCHAR(30), @V), CONVERT(NVARCHAR(30), (SELECT SUM(z.VALOR) FROM (SELECT DISTINCT ID_BAIXA, VALOR FROM @d WHERE TIPO = 'P') z));
    INSERT @x EXEC FIN.FIN_Fechamento_Extrato_Listar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes;
    INSERT @r SELECT N'extrato: todas as linhas do mês', CAST((SELECT COUNT(*) FROM BANCO.Extrato_Linha e INNER JOIN BANCO.Conta k ON k.ID_CONTA = e.ID_CONTA WHERE k.ID_EMPRESA = @Emp AND e.DT_LANCAMENTO BETWEEN '20261101' AND '20261130') AS NVARCHAR(10)), CAST(COUNT(*) AS NVARCHAR(10)) FROM @x;

    -- fechar
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes, @Acao = 'FECHAR';
    INSERT @r SELECT N'com pendência: pede confirmação e não fecha', N'0|1|0', CONCAT(SUCESSO, N'|', PENDENTE, N'|', (SELECT COUNT(*) FROM FIN.Mes_Fechado WHERE FECHADO = 1)) FROM @g; DELETE @g;
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes, @Acao = 'FECHAR', @Confirmado = 1;
    INSERT @r SELECT N'confirmado sem motivo: não fecha', N'0|1', CONCAT(SUCESSO, N'|', PENDENTE) FROM @g; DELETE @g;
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes, @Acao = 'FECHAR', @Confirmado = 1, @Motivo = N'Teste P31', @SomenteConferir = 1;
    INSERT @r SELECT N'prévia: não grava', N'1|0', CONCAT(SUCESSO, N'|', (SELECT COUNT(*) FROM FIN.Mes_Fechado WHERE FECHADO = 1)) FROM @g; DELETE @g;
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = '20261120', @Acao = 'FECHAR', @Confirmado = 1, @Motivo = N'Teste P31';
    INSERT @r SELECT N'com motivo: fecha', N'1|1', CONCAT(SUCESSO, N'|', (SELECT COUNT(*) FROM FIN.Mes_Fechado WHERE FECHADO = 1 AND ID_EMPRESA = @Emp AND MES = @Mes AND OBSERVACAO LIKE N'Teste P31 (faltava:%' AND USUARIO_FECHAMENTO = 'celso')) FROM @g; DELETE @g;
    INSERT @r SELECT N'motivo guardado no histórico de avisos', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Aviso_Confirmado a INNER JOIN FIN.Mes_Fechado m ON m.ID_MES_FECHADO = a.ID_REGISTRO WHERE a.TABELA = N'FIN.Mes_Fechado' AND a.CODIGO_REGRA = 'MES_FECHAR' AND m.ID_EMPRESA = @Emp AND m.MES = @Mes AND a.MOTIVO LIKE N'Teste P31%';
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes, @Acao = 'FECHAR', @Confirmado = 1, @Motivo = N'Teste P31';
    INSERT @r SELECT N'já fechado: recusa', N'0|1', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'%já está fechado%' THEN 1 ELSE 0 END) FROM @g; DELETE @g;

    -- a trava passa a valer
    SET @Lanc = NULL;
    SELECT TOP 1 @Lanc = l.ID_LANCAMENTO FROM FIN.Lancamento l INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
    WHERE l.ID_EMPRESA = @Emp AND l.DT_COMPETENCIA = @Mes AND l.SITUACAO = 'ATIVO' ORDER BY l.ID_LANCAMENTO DESC;
    IF @Lanc IS NOT NULL
    BEGIN
        EXEC FIN.FIN_Lancamento_Trava_Conferir @Tabela = N'FIN.Lancamento', @IdRegistro = @Lanc, @Operacao = 'LIXEIRA', @Mensagem = @Msg OUTPUT;
        INSERT @r SELECT N'lançamento do mês fechado: travado', N'O mês do lançamento está fechado (conta contábil).', @Msg;
    END;

    -- reabrir
    INSERT FIN.Mes_Fechado (ID_EMPRESA, MES, FECHADO) SELECT @Emp, '20261201', 1 WHERE NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado WHERE ID_EMPRESA = @Emp AND MES = '20261201');
    UPDATE FIN.Mes_Fechado SET FECHADO = 1 WHERE ID_EMPRESA = @Emp AND MES = '20261201';
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes, @Acao = 'REABRIR', @Motivo = N'Teste P31 reabrir';
    INSERT @r SELECT N'reabrir com mês seguinte fechado: recusa', N'0|1', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'Reabra antes o mês 12/2026%' THEN 1 ELSE 0 END) FROM @g; DELETE @g;
    UPDATE FIN.Mes_Fechado SET FECHADO = 0 WHERE ID_EMPRESA = @Emp AND MES = '20261201';
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes, @Acao = 'REABRIR';
    INSERT @r SELECT N'reabrir sem motivo: recusa', N'0|1', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'Informe o motivo%' THEN 1 ELSE 0 END) FROM @g; DELETE @g;
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes, @Acao = 'REABRIR', @Motivo = N'Teste P31 reabrir';
    INSERT @r SELECT N'reabrir com motivo', N'1|1', CONCAT(SUCESSO, N'|', (SELECT COUNT(*) FROM FIN.Mes_Fechado WHERE FECHADO = 0 AND ID_EMPRESA = @Emp AND MES = @Mes AND MOTIVO_REABERTURA = N'Teste P31 reabrir' AND USUARIO_REABERTURA = 'celso')) FROM @g; DELETE @g;
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Mes, @Acao = 'FECHAR', @Confirmado = 1, @Motivo = N'Teste P31 de novo';
    INSERT @r SELECT N'fechar de novo usa o mesmo registro', N'1|1', CONCAT(SUCESSO, N'|', (SELECT COUNT(*) FROM FIN.Mes_Fechado WHERE ID_EMPRESA = @Emp AND MES = @Mes AND FECHADO = 1)) FROM @g; DELETE @g;

    -- recusas
    DECLARE @Atual DATE = CONVERT(DATE, SYSDATETIME());
    INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @Emp, @Mes = @Atual, @Acao = 'FECHAR', @Confirmado = 1, @Motivo = N'Teste P31';
    INSERT @r SELECT N'mês que não terminou: recusa', N'0|1', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'%ainda não terminou%' THEN 1 ELSE 0 END) FROM @g; DELETE @g;
    IF @EmpFora IS NOT NULL
    BEGIN
        INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Adm, @IdEmpresa = @EmpFora, @Mes = @Mes, @Acao = 'FECHAR', @Confirmado = 1, @Motivo = N'Teste P31';
        INSERT @r SELECT N'empresa fora do livro: recusa', N'0|0', CONCAT(SUCESSO, N'|', PENDENTE) FROM @g; DELETE @g;
    END;
    IF @Ver IS NOT NULL
    BEGIN
        INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Ver, @IdEmpresa = @Emp, @Mes = '20261001', @Acao = 'FECHAR', @Confirmado = 1, @Motivo = N'Teste P31';
        INSERT @r SELECT N'quem não pode fechar: recusa', N'Você não tem permissão para fechar o mês.', MENSAGEM FROM @g; DELETE @g;
        INSERT @g EXEC FIN.FIN_Fechamento_Gravar @IdUsuario = @Ver, @IdEmpresa = @Emp, @Mes = @Mes, @Acao = 'REABRIR', @Motivo = N'Teste P31';
        INSERT @r SELECT N'quem não pode reabrir: recusa', N'Você não tem permissão para reabrir o mês.', MENSAGEM FROM @g; DELETE @g;
    END;
END;
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TESTES, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
GO
