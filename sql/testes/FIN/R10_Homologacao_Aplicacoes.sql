/*******************************************************************************
  Teste       : R10 (M9) - aplicações financeiras: resgate numa só gravação
                (FIN_Aplicacao_Resgate_Gravar), contas (FIN_Aplicacao_Contas_
                Listar) e demonstrativo do trimestre (FIN_Aplicacao_
                Rendimentos_Listar).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0); 23/12/2026 (v1.1, R31: valor creditado). Roda no LOCAL ou no ensaio, depois do
                sql/local/R10_Plano_IRRF.sql. Não muda nada (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Empresa INT, @Sicredi INT, @Corr INT, @Apl INT, @Centro INT, @Banco INT, @Arq BIGINT, @L1 BIGINT;
DECLARE @Ok BIT, @Pend BIT, @Msg NVARCHAR(400), @Tr BIGINT, @Tri TINYINT = (MONTH(CONVERT(DATE, SYSDATETIME())) + 2) / 3;
DECLARE @Conf NVARCHAR(400) = N'SALDO_INSUFICIENTE,ENTRE_EMPRESAS,CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO,DUPLIC_VALOR,TIPO_PARCEIRO,DATA_FUTURA,COMPETENCIA_DIFERENTE';
DECLARE @t TABLE (ID_EMPRESA INT, EMPRESA NVARCHAR(150), CNPJ VARCHAR(14), REGIME_TRIBUTARIO VARCHAR(20), ANO SMALLINT, MES TINYINT,
                  RENDIMENTO DECIMAL(18,2), IR_RETIDO DECIMAL(18,2), LIQUIDO DECIMAL(18,2), QTD_RESGATES INT);
DECLARE @c TABLE (ID_CONTA INT, DESCRICAO NVARCHAR(60), ID_EMPRESA INT, EMPRESA NVARCHAR(150), ID_CONTA_CORRENTE INT, CONTA_CORRENTE NVARCHAR(60),
                  ID_CENTRO_CUSTO INT, CENTRO NVARCHAR(100), ID_PESSOA INT, PESSOA NVARCHAR(150), SALDO DECIMAL(18,2));

INSERT @r SELECT N'objetos, tela FIN-0015 e parâmetros', N'3|FIN-0015|20.4.01|S|NENHUMA',
       CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id IN (OBJECT_ID('FIN.FIN_Aplicacao_Contas_Listar'), OBJECT_ID('FIN.FIN_Aplicacao_Resgate_Gravar'), OBJECT_ID('FIN.FIN_Aplicacao_Rendimentos_Listar'))) AS NVARCHAR(5))
       + N'|' + ISNULL((SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'FIN_APLICACOES'), N'')
       + N'|' + ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_APLIC_PLANO_RENDIMENTO'), N'')
       + N'|' + CASE WHEN EXISTS (SELECT 1 FROM CAD.vw_CAD_Plano_Conta v JOIN SIS.Parametro p ON p.CHAVE = 'FIN_APLIC_PLANO_IRRF' AND p.VALOR = v.CODIGO) THEN N'S' ELSE N'N' END
       + N'|' + ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_APLIC_INTEGRACAO'), N'');

BEGIN TRAN;
SET @Empresa = (SELECT TOP 1 e.ID_EMPRESA FROM CAD.Empresa e WHERE e.ATIVO = 1 ORDER BY e.ID_EMPRESA);
SET @Sicredi = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
IF @Empresa IS NOT NULL AND @Geral IS NOT NULL AND @Sicredi IS NOT NULL
BEGIN
    UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('BANCO', 'FIN', 'CAD') AND HABILITADO = 0;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('FIN_APLICACOES', 'FIN_PAGAR', 'FIN_RECEBER', 'BANCO_TRANSFERENCIA', 'BANCO_CONCILIACAO') AND HABILITADO = 0;
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_TRAVA_DATAS_ATIVA';
    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, FORNECEDOR, CLIENTE, ATIVO) VALUES ('J', N'Banco Teste R10', 1, 1, 1);
    SET @Banco = SCOPE_IDENTITY();
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA, ID_PESSOA_PADRAO)
    VALUES (@Empresa, N'Corrente Teste R10', 'CORRENTE', @Sicredi, '9621', '442200', '5', 1000.00, DATEADD(DAY, -30, @Hoje), 1, @Banco);
    SET @Corr = SCOPE_IDENTITY();
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
    VALUES (@Empresa, N'Aplicação Teste R10', 'APLICACAO', @Sicredi, '9621', '442200', '5', 50000.00, DATEADD(DAY, -30, @Hoje), 0);
    SET @Apl = SCOPE_IDENTITY();
    INSERT INTO CAD.Centro_Custo (ID_EMPRESA, CODIGO, DESCRICAO, TIPO, ATIVO, ID_CONTA_BANCARIA_PADRAO)
    VALUES (@Empresa, 'R10-APLIC', N'Teste R10 – aplicações financeiras', 'ADMINISTRATIVO', 1, @Apl);
    SET @Centro = SCOPE_IDENTITY();

    -- 1) contas: corrente, centro e parceiro sugeridos
    INSERT @c EXEC FIN.FIN_Aplicacao_Contas_Listar @IdUsuario = @Geral;
    INSERT @r SELECT N'conta da aplicação com corrente, centro e parceiro sugeridos', CONCAT(@Corr, '|', @Centro, '|', @Banco, '|50000.00'),
           ISNULL((SELECT CONCAT(ID_CONTA_CORRENTE, '|', ID_CENTRO_CUSTO, '|', ID_PESSOA, '|', SALDO) FROM @c WHERE ID_CONTA = @Apl), N'-');

    -- 2) bloqueios
    EXEC FIN.FIN_Aplicacao_Resgate_Gravar @IdUsuario = @Geral, @IdContaAplicacao = @Apl, @IdContaCorrente = @Corr, @DtResgate = @Hoje,
         @Principal = 1000, @Rendimento = 20, @IrRetido = 30, @IdCentroCusto = @Centro, @IdPessoa = @Banco, @SomenteConferir = 1,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'IR maior que o rendimento: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'%IR retido não pode%' THEN 'S' ELSE @Msg END);
    EXEC FIN.FIN_Aplicacao_Resgate_Gravar @IdUsuario = @Geral, @IdContaAplicacao = @Corr, @IdContaCorrente = @Apl, @DtResgate = @Hoje,
         @Principal = 1000, @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'contas trocadas: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'%conta da aplicação%' THEN 'S' ELSE @Msg END);

    -- 3) prévia e gravação com linha do extrato
    INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256) VALUES (@Corr, N'r10.ofx', REPLICATE('c', 64));
    SET @Arq = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Corr, 'R10-1', @Hoje, 10160.00, N'RESGATE APLIC'); SET @L1 = SCOPE_IDENTITY();
    EXEC FIN.FIN_Aplicacao_Resgate_Gravar @IdUsuario = @Geral, @IdContaAplicacao = @Apl, @IdContaCorrente = @Corr, @DtResgate = @Hoje,
         @Principal = 10000, @Rendimento = 200, @IrRetido = 40, @IdCentroCusto = @Centro, @IdPessoa = @Banco, @IdExtratoLinha = @L1,
         @AvisosConfirmados = @Conf, @SomenteConferir = 1,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'prévia ok', N'1/0', CONCAT(CAST(@Ok AS INT), '/', CAST(@Pend AS INT), CASE WHEN @Ok = 0 OR @Pend = 1 THEN N' ' + @Msg ELSE N'' END);
    EXEC FIN.FIN_Aplicacao_Resgate_Gravar @IdUsuario = @Geral, @IdContaAplicacao = @Apl, @IdContaCorrente = @Corr, @DtResgate = @Hoje,
         @Principal = 10000, @Rendimento = 200, @IrRetido = 40, @IdCentroCusto = @Centro, @IdPessoa = @Banco, @IdExtratoLinha = @L1,
         @AvisosConfirmados = @Conf,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdTransferenciaSaida = @Tr OUTPUT;
    INSERT @r SELECT N'resgate gravado', N'1', CAST(@Ok AS NVARCHAR(1)) + CASE WHEN @Ok = 0 THEN N' ' + @Msg ELSE N'' END;
    INSERT @r SELECT N'transferência do líquido e linha conciliada', N'10160.00|CONCILIADA',
           ISNULL((SELECT CONCAT(t.VALOR, '|', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @L1)) FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @Tr), N'-');
    INSERT @r SELECT N'rendimento e IR pagos na aplicação, sem integração', N'R:200.00:PAGA:NENHUMA|P:40.00:PAGA:NENHUMA',
           (SELECT STRING_AGG(CONCAT(l.TIPO, ':', l.VALOR_TOTAL, ':', p.SITUACAO, ':', l.INTEGRACAO), '|') WITHIN GROUP (ORDER BY l.TIPO DESC)
            FROM FIN.Lancamento l JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO WHERE l.ID_CENTRO_CUSTO = @Centro);
    INSERT @r SELECT N'saldo da aplicação = principal que sobrou', N'40000.00', CAST((SELECT SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@Apl, @Hoje)) AS NVARCHAR(30));

    -- 3b) R31: pelo valor creditado (caso da Renata, R30)
    EXEC FIN.FIN_Aplicacao_Resgate_Gravar @IdUsuario = @Geral, @IdContaAplicacao = @Apl, @IdContaCorrente = @Corr, @DtResgate = @Hoje,
         @Creditado = 100, @Rendimento = 200, @IrRetido = 40, @IdCentroCusto = @Centro, @IdPessoa = @Banco, @SomenteConferir = 1,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'creditado menor que o rendimento sem o IR: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'O valor creditado é menor%' THEN 'S' ELSE @Msg END);
    EXEC FIN.FIN_Aplicacao_Resgate_Gravar @IdUsuario = @Geral, @IdContaAplicacao = @Apl, @IdContaCorrente = @Corr, @DtResgate = @Hoje,
         @Creditado = 3200, @Principal = 3200, @Rendimento = 273.61, @IrRetido = 54.72, @IdCentroCusto = @Centro, @IdPessoa = @Banco, @SomenteConferir = 1,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'creditado e principal que não fecham: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'Os valores não fecham%' THEN 'S' ELSE @Msg END);
    EXEC FIN.FIN_Aplicacao_Resgate_Gravar @IdUsuario = @Geral, @IdContaAplicacao = @Apl, @IdContaCorrente = @Corr, @DtResgate = @Hoje,
         @Creditado = 0, @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'creditado zero: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'O valor creditado na conta corrente%' THEN 'S' ELSE @Msg END);
    SET @Tr = NULL;
    EXEC FIN.FIN_Aplicacao_Resgate_Gravar @IdUsuario = @Geral, @IdContaAplicacao = @Apl, @IdContaCorrente = @Corr, @DtResgate = @Hoje,
         @Creditado = 3200, @Rendimento = 273.61, @IrRetido = 54.72, @IdCentroCusto = @Centro, @IdPessoa = @Banco, @AvisosConfirmados = @Conf,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdTransferenciaSaida = @Tr OUTPUT;
    INSERT @r SELECT N'caso da R30: transfere 3.200,00', N'1|3200.00', CONCAT(CAST(@Ok AS INT), '|', ISNULL((SELECT CONVERT(NVARCHAR(30), t.VALOR) FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @Tr), @Msg));
    INSERT @r SELECT N'caso da R30: a aplicação baixa só o principal (2.981,11)', N'37018.89', CAST((SELECT SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@Apl, @Hoje)) AS NVARCHAR(30));

    -- 4) demonstrativo do trimestre
    INSERT @t EXEC FIN.FIN_Aplicacao_Rendimentos_Listar @IdUsuario = @Geral, @IdEmpresa = @Empresa, @Ano = NULL, @Trimestre = NULL;
    DELETE @t;
    DECLARE @AnoH SMALLINT = YEAR(@Hoje);
    INSERT @t EXEC FIN.FIN_Aplicacao_Rendimentos_Listar @IdUsuario = @Geral, @IdEmpresa = @Empresa, @Ano = @AnoH, @Trimestre = @Tri;
    INSERT @r SELECT N'demonstrativo: 3 meses da empresa', N'3', CAST((SELECT COUNT(*) FROM @t) AS NVARCHAR(5));
    INSERT @r SELECT N'demonstrativo do mês: inclui o resgate (200 / 40 / 160)', N'S',
           CASE WHEN (SELECT RENDIMENTO FROM @t WHERE MES = MONTH(@Hoje)) >= 200 AND (SELECT IR_RETIDO FROM @t WHERE MES = MONTH(@Hoje)) >= 40
                     AND (SELECT SUM(CASE WHEN RENDIMENTO - IR_RETIDO = LIQUIDO THEN 0 ELSE 1 END) FROM @t) = 0 THEN N'S' ELSE N'N' END;
    BEGIN TRY EXEC FIN.FIN_Aplicacao_Rendimentos_Listar @IdUsuario = @Geral, @Ano = 2026, @Trimestre = 5; SET @Msg = N'(passou)'; END TRY BEGIN CATCH SET @Msg = ERROR_MESSAGE(); END CATCH;
    INSERT @r SELECT N'trimestre 5: recusado', N'Trimestre ou ano inválido.', @Msg;
END;
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
