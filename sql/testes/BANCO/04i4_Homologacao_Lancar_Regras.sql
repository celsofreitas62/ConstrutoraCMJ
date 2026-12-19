/*******************************************************************************
  Teste       : 04i4 - lançar pela linha do extrato e regras de classificação.
                v1.0 (04i4a): sugestão da linha (tipo, forma, liquidação de
                cobrança), ficha (parceiro padrão da conta), prévia e gravação
                do lançamento já baixado e conciliado (lançamento, parcela
                quitada, movimento ligado à linha), linha já conciliada, aviso
                de liquidação de cobrança, campo obrigatório, permissão e
                transação de quem chama preservada.
                v1.1 (04i4b): texto-chave, regra aprendida ao lançar, ficha
                preenchida pela regra, lançar só pela regra, regra corrigida
                quando a classificação muda, lançamento em lote (prévia e
                gravação), lançamento automático (parâmetro desligado e
                ligado), regras manuais (CONTEM, repetida, só números),
                excluir regra, lista das regras.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 02/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER
                (sem empresa, centro, plano ou o usuário de teste, os casos com
                dados passam direto).
  Observação  : não muda nada (tudo desfeito com ROLLBACK). Datas calculadas a
                partir de hoje. A BANCO_Conciliacao_Lancar é chamada com
                @SemResultado = 1 e saídas (ela usa INSERT ... EXEC por dentro).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @i TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_CONTA INT, CONTA_DESCRICAO NVARCHAR(60), QTD_LINHAS INT, QTD_NOVAS INT,
                  QTD_REPETIDAS INT, QTD_ANTES_SALDO INT, SALDO_BANCO DECIMAL(18,2), DT_SALDO DATE, SALDO_SISTEMA DECIMAL(18,2), PENDENTE BIT,
                  AVISOS NVARCHAR(MAX), CONTAS NVARCHAR(MAX), QTD_CONCILIADAS INT, QTD_SUGESTOES INT, QTD_SEM_PAR INT);
DECLARE @o TABLE (ID_EXTRATO_LINHA BIGINT, ID_CONTA INT, CONTA_DESCRICAO NVARCHAR(60), ID_EMPRESA INT, DT_LANCAMENTO DATE, VALOR DECIMAL(18,2),
                  VALOR_LANCAMENTO DECIMAL(18,2), TIPO_OFX VARCHAR(20), DOCUMENTO NVARCHAR(40), HISTORICO NVARCHAR(255), SITUACAO VARCHAR(10),
                  TIPO CHAR(1), FORMA VARCHAR(12), LIQUIDACAO BIT, ID_PESSOA INT, ID_CENTRO_CUSTO INT, ID_PLANO_CONTA INT, HISTORICO_REGRA NVARCHAR(200),
                  ID_REGRA INT, REGRA_TEXTO NVARCHAR(200), REGRA_CONDICAO VARCHAR(10), REGRA_AUTOMATICA BIT, TEXTO_CHAVE NVARCHAR(200),
                  ANTES_SALDO_INICIAL BIT, PODE_LANCAR BIT, ID_CONTA_TRANSFERENCIA INT);
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Empresa INT, @Sicredi INT, @Cta INT, @Arq BIGINT, @L NVARCHAR(MAX), @Centro INT, @PlanoD INT, @PlanoR INT, @Banco INT, @Cli INT;
DECLARE @LT BIGINT, @LP BIGINT, @LC BIGINT, @LQ BIGINT;
DECLARE @Suc BIT, @Pen BIT, @Msg NVARCHAR(400), @IdLanc BIGINT, @Trc INT;
DECLARE @Arq2 BIGINT, @LT2 BIGINT, @LT3 BIGINT, @LT4 BIGINT, @LI BIGINT, @Rg INT, @RgI INT, @Qtd INT, @QtdOk INT, @PlanoD2 INT;
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @o2 TABLE (ID_EXTRATO_LINHA BIGINT, ID_CONTA INT, CONTA_DESCRICAO NVARCHAR(60), ID_EMPRESA INT, DT_LANCAMENTO DATE, VALOR DECIMAL(18,2),
                   VALOR_LANCAMENTO DECIMAL(18,2), TIPO_OFX VARCHAR(20), DOCUMENTO NVARCHAR(40), HISTORICO NVARCHAR(255), SITUACAO VARCHAR(10),
                   TIPO CHAR(1), FORMA VARCHAR(12), LIQUIDACAO BIT, ID_PESSOA INT, ID_CENTRO_CUSTO INT, ID_PLANO_CONTA INT, HISTORICO_REGRA NVARCHAR(200),
                   ID_REGRA INT, REGRA_TEXTO NVARCHAR(200), REGRA_CONDICAO VARCHAR(10), REGRA_AUTOMATICA BIT, TEXTO_CHAVE NVARCHAR(200),
                   ANTES_SALDO_INICIAL BIT, PODE_LANCAR BIT, ID_CONTA_TRANSFERENCIA INT);
DECLARE @AutoReg NVARCHAR(4000) = (SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_REGRA_LANCAR_AUTOMATICO');

-- estrutura
INSERT @r SELECT N'objetos do lançamento pela linha', N'3', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.objects
       WHERE object_id IN (OBJECT_ID('BANCO.fn_BANCO_Linha_Sugestao'), OBJECT_ID('BANCO.BANCO_Conciliacao_Lancar_Obter'), OBJECT_ID('BANCO.BANCO_Conciliacao_Lancar'));
INSERT @r SELECT N'coluna do parceiro padrão da conta', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.columns
       WHERE object_id = OBJECT_ID('BANCO.Conta') AND name = 'ID_PESSOA_PADRAO';
INSERT @r SELECT N'objetos das regras', N'8', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.objects
       WHERE object_id IN (OBJECT_ID('BANCO.Regra_Classificacao'), OBJECT_ID('BANCO.fn_BANCO_Texto_Chave'), OBJECT_ID('BANCO.fn_BANCO_Regra_Escolher'),
                           OBJECT_ID('BANCO.BANCO_Conciliacao_Regras_Aplicar'), OBJECT_ID('BANCO.BANCO_Regra_Listar'), OBJECT_ID('BANCO.BANCO_Regra_Gravar'),
                           OBJECT_ID('BANCO.BANCO_Regra_Excluir'), OBJECT_ID('BANCO.tg_BANCO_Regra_Classificacao_Auditoria'));
INSERT @r SELECT N'texto-chave: tira data', N'TARIFA PACOTE', BANCO.fn_BANCO_Texto_Chave(N'TARIFA PACOTE 11/2026');
INSERT @r SELECT N'texto-chave: tira CPF, acento e hífen', N'PAGAMENTO PIX PIX_DEB JOSE MESSIAS', BANCO.fn_BANCO_Texto_Chave(N'PAGAMENTO PIX-PIX_DEB   04843666610 José Messias');
INSERT @r SELECT N'texto-chave: só números = vazio', N'', BANCO.fn_BANCO_Texto_Chave(N'12345 678/90');
INSERT @r SELECT N'parâmetros da 04i4', N'2', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Parametro
       WHERE CHAVE IN ('BANCO_LIQUIDACAO_TEXTOS', 'BANCO_REGRA_LANCAR_AUTOMATICO');

BEGIN TRAN;
SET @Centro = (SELECT TOP 1 cc.ID_CENTRO_CUSTO FROM CAD.Centro_Custo cc INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = cc.ID_EMPRESA AND e.ATIVO = 1
               WHERE cc.ATIVO = 1 AND cc.DT_EXCLUSAO IS NULL AND (cc.DT_ENCERRAMENTO IS NULL OR cc.DT_ENCERRAMENTO > @Hoje) ORDER BY cc.ID_CENTRO_CUSTO);
SET @Empresa = (SELECT ID_EMPRESA FROM CAD.Centro_Custo WHERE ID_CENTRO_CUSTO = @Centro);
SET @PlanoD = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = v.ID_PLANO_CONTA
               WHERE v.ATIVO_EFETIVO = 1 AND v.TIPO = 'DESPESA' AND pc.DT_EXCLUSAO IS NULL ORDER BY v.ORDEM_ARVORE);
SET @PlanoR = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = v.ID_PLANO_CONTA
               WHERE v.ATIVO_EFETIVO = 1 AND v.TIPO = 'RECEITA' AND pc.DT_EXCLUSAO IS NULL ORDER BY v.ORDEM_ARVORE);
SET @Sicredi = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');

IF @Empresa IS NOT NULL AND @Fin IS NOT NULL AND @Sicredi IS NOT NULL AND @PlanoD IS NOT NULL AND @PlanoR IS NOT NULL
BEGIN
    UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN') AND HABILITADO = 0;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('BANCO_CONCILIACAO', 'FIN_PAGAR', 'FIN_RECEBER') AND HABILITADO = 0;
    INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
    SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO
    FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
    WHERE u.ID_USUARIO = @Fin AND i.CODIGO IN ('BANCO_CONCILIACAO', 'FIN_PAGAR', 'FIN_RECEBER') AND a.CODIGO <> 'LANCAR_RETROATIVO'
      AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = u.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'BANCO_CONCILIA_AUTOMATICA';
    UPDATE SIS.Parametro SET VALOR = N'LIQ.COBRANCA,RECEB. COB' WHERE CHAVE = 'BANCO_LIQUIDACAO_TEXTOS';

    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, FORNECEDOR, ATIVO) VALUES ('J', N'Banco Teste 04i4', 1, 1);
    SET @Banco = SCOPE_IDENTITY();
    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CLIENTE, ATIVO) VALUES ('F', N'Cliente Teste 04i4', 1, 1);
    SET @Cli = SCOPE_IDENTITY();
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA, ID_PESSOA_PADRAO)
    VALUES (@Empresa, N'Sicredi Teste 04i4', 'CORRENTE', @Sicredi, '9218', '884411', '2', 1000.00, DATEADD(DAY, -20, @Hoje), 1, @Banco);
    SET @Cta = SCOPE_IDENTITY();

    SET @L = N'[{"fitid":"T","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -3, @Hoje), 23) + N'","valor":-12.50,"tipo":"DEBIT","historico":"TARIFA PACOTE 11/2026"},'
           + N'{"fitid":"P","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -2, @Hoje), 23) + N'","valor":350.00,"tipo":"CREDIT","historico":"RECEBIMENTO PIX-PIX_CRED 01186525673 CLIENTE TESTE"},'
           + N'{"fitid":"C","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -2, @Hoje), 23) + N'","valor":-90.00,"tipo":"CHECK","documento":"ANI000777","historico":"CHEQUE COMPE SICREDI-ANI000777"},'
           + N'{"fitid":"Q","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -1, @Hoje), 23) + N'","valor":800.00,"tipo":"CREDIT","historico":"LIQ.COBRANCA SIMPLES-COB000001"}]';
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N't04i4.ofx', @Hash = 'e04i4e04i4e04i4e04i4e04i4e04i4e04i4e04i4e04i4e04i4e04i4e04i4e04i', @BancoOfx = '748', @AgenciaOfx = '9218',
         @ContaOfx = '884411-2', @Linhas = @L;
    SELECT @Arq = ID FROM @i;
    INSERT @r SELECT N'extrato de teste importado', N'1/4', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_NOVAS) FROM @i); DELETE @i;
    SELECT @LT = MAX(CASE WHEN FITID = 'T' THEN ID_EXTRATO_LINHA END), @LP = MAX(CASE WHEN FITID = 'P' THEN ID_EXTRATO_LINHA END),
           @LC = MAX(CASE WHEN FITID = 'C' THEN ID_EXTRATO_LINHA END), @LQ = MAX(CASE WHEN FITID = 'Q' THEN ID_EXTRATO_LINHA END)
    FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq;

    -- sugestão da linha
    INSERT @r SELECT N'sugestão: tarifa = P/DEBITO/0', N'P/DEBITO/0', (SELECT CONCAT(TIPO, '/', FORMA, '/', CAST(LIQUIDACAO AS INT)) FROM BANCO.fn_BANCO_Linha_Sugestao(@LT));
    INSERT @r SELECT N'sugestão: PIX recebido = R/PIX/0', N'R/PIX/0', (SELECT CONCAT(TIPO, '/', FORMA, '/', CAST(LIQUIDACAO AS INT)) FROM BANCO.fn_BANCO_Linha_Sugestao(@LP));
    INSERT @r SELECT N'sugestão: cheque = P/CHEQUE/0', N'P/CHEQUE/0', (SELECT CONCAT(TIPO, '/', FORMA, '/', CAST(LIQUIDACAO AS INT)) FROM BANCO.fn_BANCO_Linha_Sugestao(@LC));
    INSERT @r SELECT N'sugestão: liquidação de cobrança = R/BOLETO/1', N'R/BOLETO/1', (SELECT CONCAT(TIPO, '/', FORMA, '/', CAST(LIQUIDACAO AS INT)) FROM BANCO.fn_BANCO_Linha_Sugestao(@LQ));

    -- ficha
    INSERT @o EXEC BANCO.BANCO_Conciliacao_Lancar_Obter @IdUsuario = @Fin, @IdExtratoLinha = @LT;
    INSERT @r SELECT N'ficha: parceiro padrão da conta, valor positivo, pode lançar', CONCAT(@Banco, '/12.50/1'),
           (SELECT CONCAT(ID_PESSOA, '/', VALOR_LANCAMENTO, '/', CAST(PODE_LANCAR AS INT)) FROM @o); DELETE @o;

    -- campo obrigatório
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LT, @IdPessoa = NULL, @IdCentroCusto = NULL, @IdPlanoConta = @PlanoD,
         @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'sem centro de custo: recusa (regra do lançamento)', N'0/0/1', CONCAT(CAST(@Suc AS INT), '/', CAST(@Pen AS INT), '/', CASE WHEN @Msg LIKE N'%centro de custo%' THEN 1 ELSE 0 END);

    -- prévia e gravação da tarifa
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LT, @IdPessoa = @Banco, @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoD,
         @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'tarifa: prévia sem pendência', N'1/0', CONCAT(CAST(@Suc AS INT), '/', CAST(@Pen AS INT));
    INSERT @r SELECT N'tarifa: prévia não grava', N'0', CAST((SELECT COUNT(*) FROM FIN.Lancamento WHERE ID_PESSOA = @Banco) AS NVARCHAR(5));
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LT, @IdPessoa = @Banco, @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoD,
         @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdLancamentoSaida = @IdLanc OUTPUT;
    INSERT @r SELECT N'tarifa: gravada', N'1/0', CONCAT(CAST(@Suc AS INT), '/', CAST(@Pen AS INT));
    INSERT @r SELECT N'tarifa: lançamento P de 12,50 com a data da linha', CONCAT('P/12.50/', CONVERT(VARCHAR(10), DATEADD(DAY, -3, @Hoje), 23)),
           (SELECT CONCAT(TIPO, '/', VALOR_TOTAL, '/', CONVERT(VARCHAR(10), DT_EMISSAO, 23)) FROM FIN.Lancamento WHERE ID_LANCAMENTO = @IdLanc);
    INSERT @r SELECT N'tarifa: parcela quitada', N'0.00', (SELECT CAST(SUM(SALDO) AS NVARCHAR(20)) FROM FIN.Parcela WHERE ID_LANCAMENTO = @IdLanc);
    INSERT @r SELECT N'tarifa: linha conciliada', N'CONCILIADA', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LT);
    INSERT @r SELECT N'tarifa: movimento de -12,50 ligado à linha', N'1/-12.50',
           (SELECT CONCAT(COUNT(*), '/', MAX(VALOR)) FROM BANCO.Movimento WHERE ID_EXTRATO_LINHA = @LT AND CONCILIADO = 1 AND SITUACAO = 'ATIVO');
    INSERT @r SELECT N'tarifa: baixa na conta e forma DEBITO', CONCAT(@Cta, '/DEBITO'),
           (SELECT CONCAT(MAX(b.ID_CONTA), '/', MAX(b.FORMA)) FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA WHERE p.ID_LANCAMENTO = @IdLanc);

    -- linha já conciliada
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LT, @IdPessoa = @Banco, @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoD,
         @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'linha já conciliada: recusa', N'0/1', CONCAT(CAST(@Suc AS INT), '/', CASE WHEN @Msg LIKE N'%não está pendente%' THEN 1 ELSE 0 END);

    -- PIX recebido (a receber, histórico e forma informados)
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LP, @IdPessoa = @Cli, @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoR,
         @Historico = N'Recebimento avulso', @AvisosConfirmados = N'TIPO_PARCEIRO',
         @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdLancamentoSaida = @IdLanc OUTPUT;
    INSERT @r SELECT N'PIX recebido: lançamento R com o histórico informado', N'1/R/Recebimento avulso',
           CONCAT(CAST(@Suc AS INT), '/', (SELECT CONCAT(TIPO, '/', HISTORICO) FROM FIN.Lancamento WHERE ID_LANCAMENTO = @IdLanc));
    INSERT @r SELECT N'PIX recebido: movimento de +350 conciliado', N'350.00',
           (SELECT CAST(MAX(VALOR) AS NVARCHAR(20)) FROM BANCO.Movimento WHERE ID_EXTRATO_LINHA = @LP AND CONCILIADO = 1);

    -- liquidação de cobrança: aviso
    SET @Trc = @@TRANCOUNT;
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LQ, @IdPessoa = @Cli, @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoR,
         @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'liquidação de cobrança: pede confirmação', N'0/1', CONCAT(CAST(@Suc AS INT), '/', CAST(@Pen AS INT));
    INSERT @r SELECT N'liquidação: nada gravado, transação do teste intacta', CONCAT('PENDENTE/', @Trc),
           CONCAT((SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LQ), '/', @@TRANCOUNT);
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LQ, @IdPessoa = @Cli, @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoR,
         @AvisosConfirmados = N'LIQUIDACAO_COBRANCA,TIPO_PARCEIRO',
         @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'liquidação confirmada: lançada e aviso guardado', N'1/1',
           CONCAT(CAST(@Suc AS INT), '/', (SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'BANCO.Extrato_Linha' AND ID_REGISTRO = @LQ AND CODIGO_REGRA = 'LIQUIDACAO_COBRANCA'));

    -------------------------------------------------------------------------
    -- 04i4b: regras
    -------------------------------------------------------------------------
    SET @PlanoD2 = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = v.ID_PLANO_CONTA
                    WHERE v.ATIVO_EFETIVO = 1 AND v.TIPO = 'DESPESA' AND pc.DT_EXCLUSAO IS NULL AND v.ID_PLANO_CONTA <> @PlanoD ORDER BY v.ORDEM_ARVORE);
    SELECT @Rg = ID_REGRA FROM BANCO.Regra_Classificacao WHERE ID_CONTA = @Cta AND SINAL = 'D' AND TEXTO = N'TARIFA PACOTE' AND DT_EXCLUSAO IS NULL;
    INSERT @r SELECT N'regra aprendida com a tarifa', CONCAT('IGUAL/APRENDIDA/1/', @Banco, '/', @PlanoD),
           (SELECT CONCAT(CONDICAO, '/', ORIGEM, '/', QTD_USOS, '/', ID_PESSOA, '/', ID_PLANO_CONTA) FROM BANCO.Regra_Classificacao WHERE ID_REGRA = @Rg);
    INSERT @r SELECT N'regra aprendida com o PIX recebido (crédito)', N'1',
           CAST((SELECT COUNT(*) FROM BANCO.Regra_Classificacao WHERE ID_CONTA = @Cta AND SINAL = 'C' AND TEXTO = N'RECEBIMENTO PIX PIX_CRED CLIENTE TESTE'
                 AND HISTORICO = N'Recebimento avulso') AS NVARCHAR(5));

    SET @L = N'[{"fitid":"T2","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -1, @Hoje), 23) + N'","valor":-12.50,"tipo":"DEBIT","historico":"TARIFA PACOTE 12/2026"},'
           + N'{"fitid":"T3","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -1, @Hoje), 23) + N'","valor":-13.00,"tipo":"DEBIT","historico":"TARIFA PACOTE 01/2027"},'
           + N'{"fitid":"T4","data":"' + CONVERT(VARCHAR(10), @Hoje, 23) + N'","valor":-14.00,"tipo":"DEBIT","historico":"TARIFA PACOTE 02/2027"},'
           + N'{"fitid":"I","data":"' + CONVERT(VARCHAR(10), @Hoje, 23) + N'","valor":-0.13,"tipo":"DEBIT","historico":"IOF BASICO CH PJ-Iof.BAsic"}]';
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N't04i4b.ofx', @Hash = 'f04i4f04i4f04i4f04i4f04i4f04i4f04i4f04i4f04i4f04i4f04i4f04i4f04i', @BancoOfx = '748', @AgenciaOfx = '9218',
         @ContaOfx = '884411-2', @Linhas = @L;
    SELECT @Arq2 = ID FROM @i; DELETE @i;
    SELECT @LT2 = MAX(CASE WHEN FITID = 'T2' THEN ID_EXTRATO_LINHA END), @LT3 = MAX(CASE WHEN FITID = 'T3' THEN ID_EXTRATO_LINHA END),
           @LT4 = MAX(CASE WHEN FITID = 'T4' THEN ID_EXTRATO_LINHA END), @LI = MAX(CASE WHEN FITID = 'I' THEN ID_EXTRATO_LINHA END)
    FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq2;

    INSERT @r SELECT N'regra escolhida para a tarifa do mês seguinte', CAST(@Rg AS NVARCHAR(10)), (SELECT CAST(ID_REGRA AS NVARCHAR(10)) FROM BANCO.fn_BANCO_Regra_Escolher(@LT2));
    INSERT @r SELECT N'IOF sem regra', N'0', CAST((SELECT COUNT(*) FROM BANCO.fn_BANCO_Regra_Escolher(@LI)) AS NVARCHAR(5));
    INSERT @o2 EXEC BANCO.BANCO_Conciliacao_Lancar_Obter @IdUsuario = @Fin, @IdExtratoLinha = @LT2;
    INSERT @r SELECT N'ficha preenchida pela regra', CONCAT(@Rg, '/', @Banco, '/', @Centro, '/', @PlanoD),
           (SELECT CONCAT(ID_REGRA, '/', ID_PESSOA, '/', ID_CENTRO_CUSTO, '/', ID_PLANO_CONTA) FROM @o2); DELETE @o2;

    -- lançar só pela regra (sem informar a classificação)
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LT2,
         @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdLancamentoSaida = @IdLanc OUTPUT;
    INSERT @r SELECT N'lançada só pela regra', CONCAT('1/', @Banco, '/', @PlanoD), CONCAT(CAST(@Suc AS INT), CASE WHEN @Suc = 0 THEN @Msg END, '/', (SELECT CONCAT(ID_PESSOA, '/', ID_PLANO_CONTA) FROM FIN.Lancamento WHERE ID_LANCAMENTO = @IdLanc));
    INSERT @r SELECT N'regra usada: 2 usos', N'2', (SELECT CAST(QTD_USOS AS NVARCHAR(5)) FROM BANCO.Regra_Classificacao WHERE ID_REGRA = @Rg);

    -- lote: prévia e gravação
    EXEC BANCO.BANCO_Conciliacao_Regras_Aplicar @IdUsuario = @Fin, @IdConta = @Cta, @SomenteConferir = 1, @SemResultado = 1, @QtdSaida = @Qtd OUTPUT, @QtdOkSaida = @QtdOk OUTPUT;
    INSERT @r SELECT N'lote (prévia): 2 tarifas com regra, prontas, nada gravado', N'2/2/PENDENTE',
           CONCAT(@Qtd, '/', @QtdOk, '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LT3));
    SET @L = CAST(@LT3 AS NVARCHAR(20));
    EXEC BANCO.BANCO_Conciliacao_Regras_Aplicar @IdUsuario = @Fin, @IdConta = @Cta, @Linhas = @L, @SomenteConferir = 0, @SemResultado = 1, @QtdSaida = @Qtd OUTPUT, @QtdOkSaida = @QtdOk OUTPUT;
    INSERT @r SELECT N'lote: só a linha escolhida lançada', N'1/1/CONCILIADA/PENDENTE',
           CONCAT(@Qtd, '/', @QtdOk, '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LT3), '/',
                  (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LT4));

    -- automático
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'BANCO_REGRA_LANCAR_AUTOMATICO';
    UPDATE BANCO.Regra_Classificacao SET LANCAR_AUTOMATICO = 1 WHERE ID_REGRA = @Rg;
    EXEC BANCO.BANCO_Conciliacao_Regras_Aplicar @IdUsuario = @Fin, @IdConta = @Cta, @SoAutomaticas = 1, @SomenteConferir = 0, @SemResultado = 1, @QtdSaida = @Qtd OUTPUT, @QtdOkSaida = @QtdOk OUTPUT;
    INSERT @r SELECT N'automático com o parâmetro N: nada', N'0/PENDENTE', CONCAT(@Qtd, '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LT4));
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'BANCO_REGRA_LANCAR_AUTOMATICO';
    EXEC BANCO.BANCO_Conciliacao_Regras_Aplicar @IdUsuario = @Fin, @IdConta = @Cta, @SoAutomaticas = 1, @SomenteConferir = 0, @SemResultado = 1, @QtdSaida = @Qtd OUTPUT, @QtdOkSaida = @QtdOk OUTPUT;
    INSERT @r SELECT N'automático com S: só a regra marcada', N'1/1/CONCILIADA/PENDENTE',
           CONCAT(@Qtd, '/', @QtdOk, '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LT4), '/',
                  (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LI));

    -- regras manuais
    INSERT @g EXEC BANCO.BANCO_Regra_Gravar @IdUsuario = @Fin, @Sinal = 'D', @Condicao = 'CONTEM', @Texto = N'iof', @IdPessoa = @Banco,
         @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoD2;
    SELECT @RgI = ID FROM @g;
    INSERT @r SELECT N'regra manual CONTEM IOF gravada', N'1/IOF/MANUAL',
           CONCAT((SELECT CAST(SUCESSO AS INT) FROM @g), '/', (SELECT CONCAT(TEXTO, '/', ORIGEM) FROM BANCO.Regra_Classificacao WHERE ID_REGRA = @RgI)); DELETE @g;
    INSERT @r SELECT N'IOF agora tem regra (CONTEM)', CAST(@RgI AS NVARCHAR(10)), (SELECT CAST(ID_REGRA AS NVARCHAR(10)) FROM BANCO.fn_BANCO_Regra_Escolher(@LI));
    INSERT @g EXEC BANCO.BANCO_Regra_Gravar @IdUsuario = @Fin, @Sinal = 'D', @Condicao = 'CONTEM', @Texto = N'IOF', @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoD2;
    INSERT @r SELECT N'regra repetida: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(5)) FROM @g); DELETE @g;
    INSERT @g EXEC BANCO.BANCO_Regra_Gravar @IdUsuario = @Fin, @Sinal = 'D', @Texto = N'123 456', @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoD2;
    INSERT @r SELECT N'regra só com números: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(5)) FROM @g); DELETE @g;

    -- classificação diferente corrige a regra aprendida
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LI, @IdPessoa = @Banco, @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoD,
         @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'IOF lançado com outra conta: aprende regra IGUAL da conta', CONCAT('1/', @PlanoD, '/0'),
           CONCAT(CAST(@Suc AS INT), '/', (SELECT CONCAT(ID_PLANO_CONTA, '/', QTD_USOS - 1) FROM BANCO.Regra_Classificacao
                                          WHERE ID_CONTA = @Cta AND SINAL = 'D' AND CONDICAO = 'IGUAL' AND TEXTO = N'IOF BASICO CH PJ IOF.BASIC' AND DT_EXCLUSAO IS NULL));

    -- excluir
    INSERT @g EXEC BANCO.BANCO_Regra_Excluir @IdUsuario = @Fin, @IdRegra = @RgI;
    INSERT @r SELECT N'regra excluída', N'1/0/1', CONCAT((SELECT CAST(SUCESSO AS INT) FROM @g), '/',
           (SELECT CONCAT(CAST(ATIVO AS INT), '/', CASE WHEN DT_EXCLUSAO IS NULL THEN 0 ELSE 1 END) FROM BANCO.Regra_Classificacao WHERE ID_REGRA = @RgI)); DELETE @g;

    -- lista
    CREATE TABLE #rl (ID_REGRA INT, ID_CONTA INT, CONTA_DESCRICAO NVARCHAR(60), SINAL CHAR(1), SINAL_DESCRICAO NVARCHAR(30), CONDICAO VARCHAR(10),
                      TEXTO NVARCHAR(200), ID_PESSOA INT, PESSOA NVARCHAR(200), ID_CENTRO_CUSTO INT, CENTRO NVARCHAR(200), ID_PLANO_CONTA INT,
                      PLANO NVARCHAR(200), HISTORICO NVARCHAR(200), FORMA VARCHAR(12), LANCAR_AUTOMATICO BIT, ORIGEM VARCHAR(10), QTD_USOS INT,
                      DT_ULTIMO_USO DATETIME2(0), ATIVO BIT, DT_CRIACAO DATETIME2(0), USUARIO_CRIACAO NVARCHAR(100), DT_ALTERACAO DATETIME2(0),
                      USUARIO_ALTERACAO NVARCHAR(100), ID_CONTA_TRANSFERENCIA INT, CONTA_TRANSFERENCIA NVARCHAR(60));
    INSERT #rl EXEC BANCO.BANCO_Regra_Listar @IdUsuario = @Fin, @IdConta = @Cta, @Procurar = N'TARIFA';
    INSERT @r SELECT N'lista das regras: procura TARIFA', CONCAT('1/', @Rg), (SELECT CONCAT(COUNT(*), '/', MAX(ID_REGRA)) FROM #rl);
    DROP TABLE #rl;

    -- permissão
    DELETE pp FROM SIS.Perfil_Permissao pp
    INNER JOIN SIS.Usuario u ON u.ID_PERFIL = pp.ID_PERFIL AND u.ID_USUARIO = @Fin
    INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = pp.ID_ITEM_ACAO
    INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'BANCO_CONCILIACAO'
    INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR';
    DELETE up FROM SIS.Usuario_Permissao up WHERE up.ID_USUARIO = @Fin;
    EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @Fin, @IdExtratoLinha = @LC, @IdPessoa = @Banco, @IdCentroCusto = @Centro, @IdPlanoConta = @PlanoD,
         @SemResultado = 1, @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'sem ALTERAR na conciliação: recusa', N'0/1', CONCAT(CAST(@Suc AS INT), '/', CASE WHEN @Msg LIKE N'%permissão%' THEN 1 ELSE 0 END);
END;
ROLLBACK;

INSERT @r SELECT N'parâmetro do automático voltou ao que era', ISNULL(@AutoReg, N''),
       ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_REGRA_LANCAR_AUTOMATICO'), N'');

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
