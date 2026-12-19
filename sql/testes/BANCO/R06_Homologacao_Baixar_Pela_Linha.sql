/*******************************************************************************
  Teste       : R06 (M7) - baixar pela linha do extrato a conta em aberto
                (fn_BANCO_Linha_Parcelas, BANCO_Conciliacao_Parcelas_Listar,
                BANCO_Conciliacao_Baixar).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0). Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Empresa INT, @Sicredi INT, @Cta INT, @Forn INT, @Arq BIGINT, @L1 BIGINT, @L2 BIGINT, @L3 BIGINT, @LP BIGINT, @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @PX BIGINT;
DECLARE @Ok BIT, @Pend BIT, @Msg NVARCHAR(400), @Mov BIGINT, @Lista NVARCHAR(100);
DECLARE @t TABLE (ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, TIPO CHAR(1), EMPRESA NVARCHAR(150), PARCEIRO NVARCHAR(150), PARCELA NVARCHAR(12), DT_VENCIMENTO VARCHAR(10),
                  SALDO DECIMAL(18,2), DOCUMENTO NVARCHAR(40), HISTORICO NVARCHAR(200), DIAS INT, VALOR_IGUAL BIT, MESMA_EMPRESA BIT);

INSERT @r SELECT N'objetos e parâmetros', N'3|10|N',
       CAST((SELECT COUNT(*) FROM sys.objects WHERE object_id IN (OBJECT_ID('BANCO.fn_BANCO_Linha_Parcelas'), OBJECT_ID('BANCO.BANCO_Conciliacao_Parcelas_Listar'), OBJECT_ID('BANCO.BANCO_Conciliacao_Baixar'))) AS NVARCHAR(5))
       + N'|' + ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_DIAS'), N'-')
       + N'|' + ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL'), N'-');

BEGIN TRAN;
SET @Empresa = (SELECT TOP 1 e.ID_EMPRESA FROM CAD.Empresa e WHERE e.ATIVO = 1 ORDER BY e.ID_EMPRESA);
SET @Sicredi = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
IF @Empresa IS NOT NULL AND @Fin IS NOT NULL AND @Sicredi IS NOT NULL
BEGIN
    UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('BANCO', 'FIN', 'CAD') AND HABILITADO = 0;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('BANCO_CONCILIACAO', 'FIN_PAGAR', 'FIN_RECEBER') AND HABILITADO = 0;
    DELETE up FROM SIS.Usuario_Permissao up WHERE up.ID_USUARIO = @Fin;
    INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
    SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO
    FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
    WHERE u.ID_USUARIO = @Fin AND i.CODIGO IN ('BANCO_CONCILIACAO', 'FIN_PAGAR', 'FIN_RECEBER')
      AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = u.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);
    UPDATE SIS.Parametro SET VALOR = N'10' WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_DIAS';
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL';
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_BAIXA_CALCULA_PAGAR';

    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
    VALUES (@Empresa, N'Sicredi Teste R06', 'CORRENTE', @Sicredi, '9419', '664422', '3', 1000.00, DATEADD(DAY, -30, @Hoje), 1);
    SET @Cta = SCOPE_IDENTITY();
    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, FORNECEDOR, ATIVO) VALUES ('J', N'Fornecedor Teste R06', 1, 1);
    SET @Forn = SCOPE_IDENTITY();
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO)
    VALUES ('P', @Empresa, @Forn, DATEADD(DAY, -20, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -20, @Hoje)), MONTH(DATEADD(DAY, -20, @Hoje)), 1), 9876.54, N'Teste R06', N'NF 606');
    SET @LP = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 1, 4, DATEADD(DAY, -3, @Hoje), 4321.09); SET @P1 = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 2, 4, DATEADD(DAY, -2, @Hoje), 1234.56); SET @P2 = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 3, 4, DATEADD(DAY, -2, @Hoje), 2000.00); SET @P3 = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 4, 4, DATEADD(DAY, 60, @Hoje), 2320.89); SET @PX = SCOPE_IDENTITY();

    INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256) VALUES (@Cta, N'r06.ofx', REPLICATE('e', 64));
    SET @Arq = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO, DOCUMENTO) VALUES (@Arq, @Cta, 'R06-1', DATEADD(DAY, -1, @Hoje), -4321.09, N'PAGTO PIX FORNECEDOR', N'X1'); SET @L1 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'R06-2', DATEADD(DAY, -1, @Hoje), -3234.56, N'PAGTO BOLETO'); SET @L2 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'R06-3', DATEADD(DAY, -1, @Hoje), 50.00, N'CREDITO'); SET @L3 = SCOPE_IDENTITY();

    -- 1) lista: valor igual primeiro; a de 60 dias fica fora
    INSERT @t EXEC BANCO.BANCO_Conciliacao_Parcelas_Listar @IdUsuario = @Fin, @IdExtratoLinha = @L1;
    INSERT @r SELECT N'lista: a de valor igual vem primeiro', CAST(@P1 AS NVARCHAR(20)) + N'/1', (SELECT TOP 1 CONCAT(ID_PARCELA, '/', CAST(VALOR_IGUAL AS INT)) FROM @t ORDER BY (SELECT NULL));
    INSERT @r SELECT N'lista: vencimento fora da janela não entra', N'0', CAST((SELECT COUNT(*) FROM @t WHERE ID_PARCELA = @PX) AS NVARCHAR(5));
    INSERT @r SELECT N'lista: linha de entrada não traz conta a pagar', N'0',
           CAST((SELECT COUNT(*) FROM BANCO.fn_BANCO_Linha_Parcelas(@L3, 10) WHERE ID_LANCAMENTO = @LP) AS NVARCHAR(5));
    DELETE @t;
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL';
    INSERT @t EXEC BANCO.BANCO_Conciliacao_Parcelas_Listar @IdUsuario = @Fin, @IdExtratoLinha = @L1;
    INSERT @r SELECT N'só valor igual (parâmetro S)', N'1', CAST((SELECT COUNT(*) FROM @t WHERE ID_LANCAMENTO = @LP) AS NVARCHAR(5));
    DELETE @t;

    -- 2) soma diferente bloqueia
    EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Parcelas = @P2, @SomenteConferir = 1,
         @AvisosConfirmados = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO',
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'saldo diferente da linha: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'%diferente do valor da linha%' THEN 'S' ELSE @Msg END);

    -- 3) prévia e gravação: uma conta
    EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Parcelas = @P1, @SomenteConferir = 1,
         @AvisosConfirmados = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO',
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'prévia ok', N'1/0', CONCAT(CAST(@Ok AS INT), '/', CAST(@Pend AS INT));
    EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Parcelas = @P1,
         @AvisosConfirmados = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO',
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdMovimentoSaida = @Mov OUTPUT;
    INSERT @r SELECT N'baixa gravada', N'1/Conta baixada e linha conciliada.', CONCAT(CAST(@Ok AS INT), '/', @Msg);
    INSERT @r SELECT N'parcela paga; linha conciliada com o movimento', N'PAGA|CONCILIADA|1|-4321.09|PIX',
           (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @P1) + N'|' + (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @L1)
           + N'|' + (SELECT CONCAT(CAST(m.CONCILIADO AS INT), '|', m.VALOR) FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @Mov AND m.ID_EXTRATO_LINHA = @L1)
           + N'|' + (SELECT TOP 1 b.FORMA FROM FIN.Baixa b WHERE b.ID_PARCELA = @P1);

    -- 4) duas contas para uma linha: um movimento só pelo total
    SET @Lista = CONCAT(@P2, ',', @P3);
    EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Fin, @IdExtratoLinha = @L2, @Parcelas = @Lista,
         @AvisosConfirmados = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO',
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdMovimentoSaida = @Mov OUTPUT;
    INSERT @r SELECT N'duas contas: um movimento pelo total', N'1/-3234.56/2',
           CONCAT(CAST(@Ok AS INT), '/', (SELECT VALOR FROM BANCO.Movimento WHERE ID_MOVIMENTO = @Mov), '/', (SELECT COUNT(*) FROM FIN.Baixa WHERE ID_MOVIMENTO = @Mov));

    -- 5) linha já conciliada bloqueia
    EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Parcelas = @PX, @SomenteConferir = 1,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'linha já conciliada: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'%não está pendente%' THEN 'S' ELSE @Msg END);

    -- 6) conta paga não pode de novo
    EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @Fin, @IdExtratoLinha = @L3, @Parcelas = @P1, @SomenteConferir = 1,
         @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'conta paga ou de outro tipo: bloqueia', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'%não pode ser baixada%' THEN 'S' ELSE @Msg END);
END;
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
