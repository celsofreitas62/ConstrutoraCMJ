/*******************************************************************************
  Teste       : R09 (M8) - transferência pela linha do extrato
                (BANCO_Conciliacao_Transferir) e regra de classificação do
                tipo transferência.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0). Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Empresa INT, @Sicredi INT, @Corr INT, @Apl INT, @Arq BIGINT, @L1 BIGINT, @L2 BIGINT, @L3 BIGINT;
DECLARE @Ok BIT, @Pend BIT, @Msg NVARCHAR(400), @Tr BIGINT;
DECLARE @Conf NVARCHAR(200) = N'SALDO_INSUFICIENTE,ENTRE_EMPRESAS';

INSERT @r SELECT N'procedure da transferência pela linha', N'1', CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id = OBJECT_ID('BANCO.BANCO_Conciliacao_Transferir')) AS NVARCHAR(5));

BEGIN TRAN;
SET @Empresa = (SELECT TOP 1 e.ID_EMPRESA FROM CAD.Empresa e WHERE e.ATIVO = 1 ORDER BY e.ID_EMPRESA);
SET @Sicredi = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
IF @Empresa IS NOT NULL AND @Fin IS NOT NULL AND @Sicredi IS NOT NULL
BEGIN
    UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('BANCO', 'FIN', 'CAD') AND HABILITADO = 0;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('BANCO_CONCILIACAO', 'BANCO_TRANSFERENCIA') AND HABILITADO = 0;
    DELETE up FROM SIS.Usuario_Permissao up WHERE up.ID_USUARIO = @Fin;
    INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
    SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO
    FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
    WHERE u.ID_USUARIO = @Fin AND i.CODIGO IN ('BANCO_CONCILIACAO', 'BANCO_TRANSFERENCIA')
      AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = u.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);

    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
    VALUES (@Empresa, N'Corrente Teste R09', 'CORRENTE', @Sicredi, '9520', '553311', '4', 1000.00, DATEADD(DAY, -30, @Hoje), 1);
    SET @Corr = SCOPE_IDENTITY();
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
    VALUES (@Empresa, N'Aplicação Teste R09', 'APLICACAO', @Sicredi, '9520', '553311', '4', 50000.00, DATEADD(DAY, -30, @Hoje), 0);
    SET @Apl = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256) VALUES (@Corr, N'r09.ofx', REPLICATE('d', 64));
    SET @Arq = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Corr, 'R09-1', DATEADD(DAY, -1, @Hoje), 2500.00, N'RESGATE APLIC FINANC'); SET @L1 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Corr, 'R09-2', DATEADD(DAY, -1, @Hoje), -800.00, N'APLICACAO FINANC'); SET @L2 = SCOPE_IDENTITY();

    -- sem a outra conta: bloqueia
    EXEC BANCO.BANCO_Conciliacao_Transferir @IdUsuario = @Fin, @IdExtratoLinha = @L1, @SomenteConferir = 1,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'sem a outra conta: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'%outra conta%' THEN 'S' ELSE @Msg END);

    -- resgate: crédito na corrente vindo da aplicação
    EXEC BANCO.BANCO_Conciliacao_Transferir @IdUsuario = @Fin, @IdExtratoLinha = @L1, @IdOutraConta = @Apl, @AvisosConfirmados = @Conf,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdTransferenciaSaida = @Tr;
    SET @Tr = (SELECT MAX(ID_TRANSFERENCIA) FROM FIN.Transferencia WHERE ID_CONTA_ORIGEM = @Apl AND ID_CONTA_DESTINO = @Corr);
    INSERT @r SELECT N'resgate gravado', N'1/Transferência lançada e linha conciliada.', CONCAT(CAST(@Ok AS INT), '/', @Msg);
    INSERT @r SELECT N'resgate: aplicação → corrente, 2.500,00', N'2500.00|-2500.00|2500.00',
           (SELECT CONCAT(t.VALOR, '|', (SELECT VALOR FROM BANCO.Movimento WHERE ID_TRANSFERENCIA = @Tr AND ID_CONTA = @Apl), '|',
                                   (SELECT VALOR FROM BANCO.Movimento WHERE ID_TRANSFERENCIA = @Tr AND ID_CONTA = @Corr)) FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @Tr);
    INSERT @r SELECT N'linha conciliada com o movimento da corrente', N'CONCILIADA|1',
           (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @L1) + N'|'
           + (SELECT CAST(CONCILIADO AS NVARCHAR(1)) FROM BANCO.Movimento WHERE ID_TRANSFERENCIA = @Tr AND ID_CONTA = @Corr AND ID_EXTRATO_LINHA = @L1);

    -- aplicação: saída da corrente para a aplicação
    EXEC BANCO.BANCO_Conciliacao_Transferir @IdUsuario = @Fin, @IdExtratoLinha = @L2, @IdOutraConta = @Apl, @AvisosConfirmados = @Conf,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'aplicação: corrente → aplicação', N'1|1',
           CONCAT(CAST(@Ok AS INT), '|', (SELECT COUNT(*) FROM FIN.Transferencia WHERE ID_CONTA_ORIGEM = @Corr AND ID_CONTA_DESTINO = @Apl AND VALOR = 800.00));

    -- M8b: lembrar a regra e lançar a próxima pelas regras
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Corr, 'R09-3', @Hoje, 1500.00, N'RESGATE APLIC FINANC'); SET @L3 = SCOPE_IDENTITY();
    DECLARE @L4 BIGINT, @Rg INT, @Qtd INT, @QtdOk INT;
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Corr, 'R09-4', @Hoje, 1700.00, N'RESGATE APLIC FINANC 2'); SET @L4 = SCOPE_IDENTITY();
    EXEC BANCO.BANCO_Conciliacao_Transferir @IdUsuario = @Fin, @IdExtratoLinha = @L3, @IdOutraConta = @Apl, @AvisosConfirmados = @Conf, @LembrarRegra = 1,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    SELECT @Rg = ID_REGRA FROM BANCO.Regra_Classificacao WHERE ID_CONTA = @Corr AND SINAL = 'C' AND DT_EXCLUSAO IS NULL AND ID_CONTA_TRANSFERENCIA = @Apl;
    INSERT @r SELECT N'regra de transferência aprendida', N'1|S', CONCAT(CAST(@Ok AS INT), '|', CASE WHEN @Rg IS NOT NULL THEN 'S' ELSE 'N' END);
    INSERT @r SELECT N'regra escolhida para a próxima linha igual', CAST(@Rg AS NVARCHAR(10)) + N'|' + CAST(@Apl AS NVARCHAR(10)),
           ISNULL((SELECT CONCAT(ID_REGRA, '|', ID_CONTA_TRANSFERENCIA) FROM BANCO.fn_BANCO_Regra_Escolher(@L4)), N'-');
    EXEC BANCO.BANCO_Conciliacao_Regras_Aplicar @IdUsuario = @Fin, @IdConta = @Corr, @Linhas = @L4, @SomenteConferir = 0, @SemResultado = 1,
         @QtdSaida = @Qtd OUTPUT, @QtdOkSaida = @QtdOk OUTPUT;
    INSERT @r SELECT N'lançar pelas regras: vira transferência', N'1/1|CONCILIADA|1',
           CONCAT(@Qtd, '/', ISNULL(@QtdOk, 0), '|', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @L4), '|',
                  (SELECT COUNT(*) FROM FIN.Transferencia WHERE ID_CONTA_ORIGEM = @Apl AND ID_CONTA_DESTINO = @Corr AND VALOR = 1700.00));
    -- regra manual de transferência pela gravação
    DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
    INSERT @g EXEC BANCO.BANCO_Regra_Gravar @IdUsuario = @Fin, @IdConta = @Corr, @Sinal = 'D', @Condicao = 'CONTEM', @Texto = N'APLICACAO', @IdContaTransferencia = @Apl;
    INSERT @r SELECT N'gravar regra de transferência sem centro e plano', N'1', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + CASE WHEN SUCESSO = 0 THEN MENSAGEM ELSE N'' END FROM @g); DELETE @g;
    INSERT @g EXEC BANCO.BANCO_Regra_Gravar @IdUsuario = @Fin, @IdConta = @Corr, @Sinal = 'D', @Condicao = 'CONTEM', @Texto = N'OUTRA', @IdContaTransferencia = @Corr;
    INSERT @r SELECT N'regra de transferência para a própria conta: recusa', N'0', (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @g); DELETE @g;

    -- linha já conciliada
    EXEC BANCO.BANCO_Conciliacao_Transferir @IdUsuario = @Fin, @IdExtratoLinha = @L1, @IdOutraConta = @Apl, @SomenteConferir = 1,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'linha já conciliada: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'%não está pendente%' THEN 'S' ELSE @Msg END);
END;
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
