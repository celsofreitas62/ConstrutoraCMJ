/*******************************************************************************
  Teste       : BA-a - baixa automática na conciliação
                (fn_BANCO_Baixa_Auto_Candidatas, BANCO_Conciliacao_Baixa_Auto,
                Extrato_Linha v1.3 BAIXA_AUTO, parâmetros BANCO_CONCILIA_BAIXA_AUTO*).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0; v1.1: estorno da baixa automática,
                BANCO_Conciliacao_Baixa_Auto_Estornar, e lista BAIXA_AUTO). Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Dt DATE = DATEADD(DAY, -1, @Hoje);
DECLARE @Empresa INT, @Outra INT, @Sicredi INT, @Cta INT, @Cli INT, @Arq BIGINT, @LR BIGINT, @LO BIGINT, @LP BIGINT;
DECLARE @L1 BIGINT, @L2 BIGINT, @L3 BIGINT, @L4 BIGINT, @L5 BIGINT, @L6 BIGINT, @L7 BIGINT, @L8 BIGINT, @L9 BIGINT;
DECLARE @A1 BIGINT, @G1 BIGINT;
DECLARE @Ok BIT, @Msg NVARCHAR(400), @Aptas INT, @Baixadas INT, @Itens NVARCHAR(MAX), @Lista NVARCHAR(100);

INSERT @r SELECT N'objetos, coluna e parâmetros', N'2|1|S|5|R',
       CAST((SELECT COUNT(*) FROM sys.objects WHERE object_id IN (OBJECT_ID('BANCO.fn_BANCO_Baixa_Auto_Candidatas'), OBJECT_ID('BANCO.BANCO_Conciliacao_Baixa_Auto'))) AS NVARCHAR(5))
       + N'|' + CAST(CASE WHEN COL_LENGTH(N'BANCO.Extrato_Linha', N'BAIXA_AUTO') IS NULL THEN 0 ELSE 1 END AS NVARCHAR(1))
       + N'|' + ISNULL((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_AUTO'), N'-')
       + N'|' + ISNULL((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_AUTO_DIAS'), N'-')
       + N'|' + ISNULL((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_AUTO_TIPOS'), N'-');

BEGIN TRAN;
SET @Empresa = (SELECT TOP 1 e.ID_EMPRESA FROM CAD.Empresa e WHERE e.ATIVO = 1 ORDER BY e.ID_EMPRESA);
SET @Outra = (SELECT TOP 1 e.ID_EMPRESA FROM CAD.Empresa e WHERE e.ATIVO = 1 AND e.ID_EMPRESA <> @Empresa ORDER BY e.ID_EMPRESA);
SET @Sicredi = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
IF @Empresa IS NOT NULL AND @Outra IS NOT NULL AND @Fin IS NOT NULL AND @Sicredi IS NOT NULL
BEGIN
    UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('BANCO', 'FIN', 'CAD') AND HABILITADO = 0;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('BANCO_CONCILIACAO', 'FIN_PAGAR', 'FIN_RECEBER') AND HABILITADO = 0;
    DELETE up FROM SIS.Usuario_Permissao up WHERE up.ID_USUARIO = @Fin;
    INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
    SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO
    FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
    WHERE u.ID_USUARIO = @Fin AND i.CODIGO IN ('BANCO_CONCILIACAO', 'FIN_PAGAR', 'FIN_RECEBER')
      AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = u.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);
    UPDATE SIS.Parametro SET VALOR = N'S'   WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_AUTO';
    UPDATE SIS.Parametro SET VALOR = N'5'   WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_AUTO_DIAS';
    UPDATE SIS.Parametro SET VALOR = N'R'   WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_AUTO_TIPOS';
    UPDATE SIS.Parametro SET VALOR = N'3'   WHERE CHAVE = 'BANCO_CONCILIA_DIAS_TOLERANCIA';
    UPDATE SIS.Parametro SET VALOR = N'0'   WHERE CHAVE = 'FIN_BAIXA_CARENCIA_DIAS';
    UPDATE SIS.Parametro SET VALOR = N'1.00' WHERE CHAVE = 'FIN_BAIXA_JUROS_MES_PERC';
    UPDATE SIS.Parametro SET VALOR = N'2.00' WHERE CHAVE = 'FIN_BAIXA_MULTA_PERC';
    UPDATE SIS.Parametro SET VALOR = N'N'   WHERE CHAVE = 'FIN_BAIXA_CALCULA_PAGAR';

    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
    VALUES (@Empresa, N'Sicredi Teste BA', 'CORRENTE', @Sicredi, '9419', '774433', '1', 1000.00, DATEADD(DAY, -30, @Hoje), 1);
    SET @Cta = SCOPE_IDENTITY();
    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CLIENTE, FORNECEDOR, ATIVO) VALUES ('F', N'Cliente Teste BA', 1, 1, 1);
    SET @Cli = SCOPE_IDENTITY();

    -- a receber da mesma empresa (centavos incomuns, para não casar com dados reais do LOCAL): A1 5011,37 (no dia), B1 e B2 7022,41 (duas),
    -- D1 9044,67 (20 dias), E1 3055,71 (já tem movimento), F1 2566,83 (duas linhas), G1 4077,91 (4 dias de atraso)
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO)
    VALUES ('R', @Empresa, @Cli, DATEADD(DAY, -40, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -40, @Hoje)), MONTH(DATEADD(DAY, -40, @Hoje)), 1), 44000.00, N'Teste BA', N'BA 1');
    SET @LR = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LR, 1, 8, @Dt, 5011.37); SET @A1 = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LR, 2, 8, @Dt, 7022.41);
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LR, 3, 8, DATEADD(DAY, 1, @Dt), 7022.41);
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LR, 4, 8, DATEADD(DAY, 20, @Dt), 9044.67);
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LR, 5, 8, @Dt, 3055.71);
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LR, 6, 8, @Dt, 2566.83);
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LR, 7, 8, DATEADD(DAY, -4, @Dt), 4077.91); SET @G1 = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LR, 8, 8, DATEADD(DAY, 90, @Dt), 7022.41);
    -- a receber de outra empresa: C1 8033,53
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO)
    VALUES ('R', @Outra, @Cli, DATEADD(DAY, -40, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -40, @Hoje)), MONTH(DATEADD(DAY, -40, @Hoje)), 1), 8033.53, N'Teste BA outra', N'BA 2');
    SET @LO = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LO, 1, 1, @Dt, 8033.53);
    -- a pagar da mesma empresa: 6088,19
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO)
    VALUES ('P', @Empresa, @Cli, DATEADD(DAY, -40, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -40, @Hoje)), MONTH(DATEADD(DAY, -40, @Hoje)), 1), 6088.19, N'Teste BA pagar', N'BA 3');
    SET @LP = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 1, 1, @Dt, 6088.19);
    -- movimento já no sistema para a linha de 3055,71
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, @Dt, 3055.71, 'BAIXA', N'BA mov', N'');

    INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256) VALUES (@Cta, N'ba.ofx', REPLICATE('b', 64));
    SET @Arq = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'BA-1', @Dt, 5011.37, N'RECEB PIX CLIENTE'); SET @L1 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'BA-2', @Dt, 7022.41, N'RECEB'); SET @L2 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'BA-3', @Dt, 8033.53, N'RECEB'); SET @L3 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'BA-4', @Dt, 9044.67, N'RECEB'); SET @L4 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'BA-5', @Dt, 3055.71, N'RECEB'); SET @L5 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'BA-6', @Dt, 2566.83, N'RECEB'); SET @L6 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'BA-7', @Dt, 2566.83, N'RECEB'); SET @L7 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'BA-8', @Dt, 4077.91, N'RECEB ATRASO'); SET @L8 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'BA-9', @Dt, -6088.19, N'PAGTO'); SET @L9 = SCOPE_IDENTITY();

    -- 1) candidatas: só a de 5011,37 (no dia) e a de 4077,91 (atraso)
    SET @Lista = (SELECT STRING_AGG(CONVERT(NVARCHAR(20), ID_EXTRATO_LINHA), N',') WITHIN GROUP (ORDER BY ID_EXTRATO_LINHA)
                  FROM BANCO.fn_BANCO_Baixa_Auto_Candidatas(@Cta, NULL, 5, 'R', 3));
    INSERT @r SELECT N'candidatas: par único, mesma empresa, valor igual, sem movimento', CONCAT(@L1, ',', @L8), ISNULL(@Lista, N'-');
    INSERT @r SELECT N'candidatas: a de 5011,37 aponta a parcela certa', CAST(@A1 AS NVARCHAR(20)),
           ISNULL((SELECT CONVERT(NVARCHAR(20), ID_PARCELA) FROM BANCO.fn_BANCO_Baixa_Auto_Candidatas(@Cta, @Arq, 5, 'R', 3) WHERE ID_EXTRATO_LINHA = @L1), N'-');
    INSERT @r SELECT N'tipos R,P: entra a de pagar', N'3', CAST((SELECT COUNT(*) FROM BANCO.fn_BANCO_Baixa_Auto_Candidatas(@Cta, NULL, 5, 'R,P', 3)) AS NVARCHAR(5));
    INSERT @r SELECT N'dias 30: a de 20 dias entra', N'1', CAST((SELECT COUNT(*) FROM BANCO.fn_BANCO_Baixa_Auto_Candidatas(@Cta, NULL, 30, 'R', 3) WHERE ID_EXTRATO_LINHA = @L4) AS NVARCHAR(5));

    -- 2) prévia: 500 apta, 400 fora (juros do atraso)
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto @IdUsuario = @Fin, @IdConta = @Cta, @IdExtratoArquivo = @Arq, @SomenteConferir = 1, @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @QtdAptasSaida = @Aptas OUTPUT, @QtdBaixadasSaida = @Baixadas OUTPUT, @ItensSaida = @Itens OUTPUT;
    INSERT @r SELECT N'prévia: 1 apta e 1 para baixar pela linha', N'1/1/0/1 linha pronta para baixa automática; 1 para baixar pela linha.',
           CONCAT(CAST(@Ok AS INT), '/', @Aptas, '/', @Baixadas, '/', @Msg);
    INSERT @r SELECT N'prévia: motivo da de atraso', N'S',
           (SELECT CASE WHEN j.motivo LIKE N'Baixe pela linha:%' AND j.apta = 0 THEN 'S' ELSE ISNULL(j.motivo, N'-') END
            FROM OPENJSON(@Itens) WITH (idExtratoLinha BIGINT, apta BIT, motivo NVARCHAR(400)) j WHERE j.idExtratoLinha = @L8);
    INSERT @r SELECT N'prévia não grava nada', N'PENDENTE|ABERTA',
           (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @L1) + N'|' + (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @A1);

    -- 3) gravar só uma linha não escolhida: nada
    SET @Lista = CONVERT(NVARCHAR(20), @L2);
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto @IdUsuario = @Fin, @IdConta = @Cta, @Linhas = @Lista, @SomenteConferir = 0, @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @QtdAptasSaida = @Aptas OUTPUT, @QtdBaixadasSaida = @Baixadas OUTPUT, @ItensSaida = @Itens OUTPUT;
    INSERT @r SELECT N'gravar linha que não é apta: nada', N'1/0/Nenhuma conta foi baixada.', CONCAT(CAST(@Ok AS INT), '/', @Baixadas, '/', @Msg);

    -- 4) gravar as confirmadas
    SET @Lista = CONCAT(@L1, ',', @L8);
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto @IdUsuario = @Fin, @IdConta = @Cta, @Linhas = @Lista, @SomenteConferir = 0, @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @QtdAptasSaida = @Aptas OUTPUT, @QtdBaixadasSaida = @Baixadas OUTPUT, @ItensSaida = @Itens OUTPUT;
    INSERT @r SELECT N'gravar: só a apta é baixada', N'1/1/1 conta baixada e conciliada pela baixa automática.', CONCAT(CAST(@Ok AS INT), '/', @Baixadas, '/', @Msg);
    INSERT @r SELECT N'linha conciliada, marcada e parcela paga', N'CONCILIADA|1|PAGA|5011.37|1',
           (SELECT CONCAT(l.SITUACAO, '|', CAST(l.BAIXA_AUTO AS INT)) FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @L1)
           + N'|' + (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @A1)
           + N'|' + ISNULL((SELECT CONCAT(m.VALOR, '|', CAST(m.CONCILIADO AS INT)) FROM BANCO.Movimento m WHERE m.ID_EXTRATO_LINHA = @L1), N'-');
    INSERT @r SELECT N'a de atraso fica pendente', N'PENDENTE|0|ABERTA',
           (SELECT CONCAT(l.SITUACAO, '|', CAST(l.BAIXA_AUTO AS INT)) FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @L8)
           + N'|' + (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @G1);

    -- 4b) estorno da baixa automática
    INSERT @r SELECT N'lista das baixas automáticas: só a baixada', CAST(@L1 AS NVARCHAR(20)),
           ISNULL((SELECT STRING_AGG(CONVERT(NVARCHAR(20), ID_EXTRATO_LINHA), N',') FROM BANCO.Extrato_Linha WHERE ID_CONTA = @Cta AND SITUACAO = 'CONCILIADA' AND BAIXA_AUTO = 1), N'-');
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto_Estornar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Motivo = N'', @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'estorno sem motivo: recusa', N'0/Informe o motivo do estorno.', CONCAT(CAST(@Ok AS INT), '/', @Msg);
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto_Estornar @IdUsuario = @Fin, @IdExtratoLinha = @L8, @Motivo = N'Teste', @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'estorno de linha que não é baixa automática: recusa', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'%não é uma baixa automática%' THEN 'S' ELSE @Msg END);
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto_Estornar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Motivo = N'Conta errada no teste', @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'estorno gravado', N'1', CAST(@Ok AS NVARCHAR(1)) + CASE WHEN @Ok = 1 THEN N'' ELSE N' ' + ISNULL(@Msg, N'') END;
    INSERT @r SELECT N'depois do estorno: linha pendente, sem marca; conta em aberto; movimentos zerados', N'PENDENTE|0|ABERTA|0.00|0',
           (SELECT CONCAT(l.SITUACAO, '|', CAST(l.BAIXA_AUTO AS INT)) FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @L1)
           + N'|' + (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @A1)
           + N'|' + CONVERT(NVARCHAR(20), (SELECT ISNULL(SUM(m.VALOR), 0) FROM BANCO.Movimento m WHERE m.ID_CONTA = @Cta AND m.TIPO = 'BAIXA' AND m.HISTORICO <> N'BA mov'))
           + N'|' + CONVERT(NVARCHAR(5), (SELECT COUNT(*) FROM BANCO.Movimento m WHERE m.ID_CONTA = @Cta AND m.CONCILIADO = 1));
    INSERT @r SELECT N'motivo do estorno na linha', N'S',
           (SELECT CASE WHEN l.MOTIVO LIKE N'Baixa automática estornada:%' THEN 'S' ELSE l.MOTIVO END FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @L1);
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto @IdUsuario = @Fin, @IdConta = @Cta, @SomenteConferir = 1, @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @QtdAptasSaida = @Aptas OUTPUT, @QtdBaixadasSaida = @Baixadas OUTPUT, @ItensSaida = @Itens OUTPUT;
    INSERT @r SELECT N'estornada volta a ser apta', N'1/1', CONCAT(CAST(@Ok AS INT), '/', @Aptas);
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto @IdUsuario = @Fin, @IdConta = @Cta, @Linhas = @Lista, @SomenteConferir = 0, @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @QtdAptasSaida = @Aptas OUTPUT, @QtdBaixadasSaida = @Baixadas OUTPUT, @ItensSaida = @Itens OUTPUT;
    INSERT @r SELECT N'baixar de novo depois do estorno', N'1/1', CONCAT(CAST(@Ok AS INT), '/', @Baixadas);

    -- 5) de novo: nada a baixar
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto @IdUsuario = @Fin, @IdConta = @Cta, @SomenteConferir = 1, @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @QtdAptasSaida = @Aptas OUTPUT, @QtdBaixadasSaida = @Baixadas OUTPUT, @ItensSaida = @Itens OUTPUT;
    INSERT @r SELECT N'depois da gravação: nenhuma apta', N'1/0', CONCAT(CAST(@Ok AS INT), '/', @Aptas);

    -- 6) desligada
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'BANCO_CONCILIA_BAIXA_AUTO';
    EXEC BANCO.BANCO_Conciliacao_Baixa_Auto @IdUsuario = @Fin, @IdConta = @Cta, @SomenteConferir = 1, @SemResultado = 1,
         @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @QtdAptasSaida = @Aptas OUTPUT, @QtdBaixadasSaida = @Baixadas OUTPUT, @ItensSaida = @Itens OUTPUT;
    INSERT @r SELECT N'parâmetro desligado: recusa', N'0/S', CONCAT(CAST(@Ok AS INT), '/', CASE WHEN @Msg LIKE N'%desligada%' THEN 'S' ELSE @Msg END);

    INSERT @r SELECT N'sem erro registrado', N'0',
           CAST((SELECT COUNT(*) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%Conciliacao_Baix%' AND DT_ERRO >= DATEADD(MINUTE, -5, SYSDATETIME())) AS NVARCHAR(5));
END
ELSE
    INSERT @r SELECT N'pré-requisitos (empresas, usuário de teste, Sicredi)', N'OK', N'faltando';
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
