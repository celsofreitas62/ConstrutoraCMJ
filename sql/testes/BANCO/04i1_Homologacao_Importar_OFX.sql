/*******************************************************************************
  Teste       : 04i1 - importação do extrato OFX: estrutura e cargas;
                identificação da conta pelo arquivo (com e sem agência,
                agência + conta juntas no ACCTID, não achada, mais de uma);
                prévia, avisos (linhas antes do saldo inicial, linhas já
                importadas, conta diferente), gravação (FITID repetido no
                arquivo ganha #2, linha antiga entra IGNORADA com motivo,
                avisos confirmados registrados, saldo do sistema na data),
                arquivo repetido, nada novo, conta sem banco, JSON inválido,
                linha sem data e permissão.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 30/11/2026 (v1.0; v1.1 em 30/11/2026: 3 colunas novas da importação, 04i2a; v1.2: formato de conta do Sicredi; v1.3 em 19/12/2026: 8 ações da tela, com IMPRIMIR e ENVIAR do P39a). Roda no SISTEMACMJ_LOCAL e no banco do MASTER
                (sem empresa ou sem o usuário de teste, os casos com dados
                passam direto).
  Observação  : não muda nada (tudo desfeito com ROLLBACK). Datas calculadas a
                partir de hoje.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @i TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_CONTA INT, CONTA_DESCRICAO NVARCHAR(60), QTD_LINHAS INT, QTD_NOVAS INT,
                  QTD_REPETIDAS INT, QTD_ANTES_SALDO INT, SALDO_BANCO DECIMAL(18,2), DT_SALDO DATE, SALDO_SISTEMA DECIMAL(18,2), PENDENTE BIT,
                  AVISOS NVARCHAR(MAX), CONTAS NVARCHAR(MAX), QTD_CONCILIADAS INT, QTD_SUGESTOES INT, QTD_SEM_PAR INT);
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @D1 VARCHAR(10) = CONVERT(VARCHAR(10), DATEADD(DAY, -5, CONVERT(DATE, SYSDATETIME())), 23);
DECLARE @D2 VARCHAR(10) = CONVERT(VARCHAR(10), DATEADD(DAY, -3, CONVERT(DATE, SYSDATETIME())), 23);
DECLARE @DVelha VARCHAR(10) = CONVERT(VARCHAR(10), DATEADD(DAY, -40, CONVERT(DATE, SYSDATETIME())), 23);
DECLARE @Empresa INT, @Sicredi INT, @Cta INT, @Cta2 INT, @Cx INT, @Arq BIGINT;
DECLARE @L1 NVARCHAR(MAX), @L2 NVARCHAR(MAX), @L3 NVARCHAR(MAX);
DECLARE @H1 VARCHAR(64) = REPLICATE('a', 64), @H2 VARCHAR(64) = REPLICATE('b', 64), @H3 VARCHAR(64) = REPLICATE('c', 64), @H4 VARCHAR(64) = REPLICATE('d', 64);

-- estrutura e cargas
INSERT @r SELECT N'colunas novas de BANCO.Extrato_Arquivo', N'6', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.columns
       WHERE object_id = OBJECT_ID('BANCO.Extrato_Arquivo') AND name IN ('BANCO_OFX', 'AGENCIA_OFX', 'CONTA_OFX', 'DT_SALDO_FINAL', 'SALDO_SISTEMA', 'ORIGEM');
INSERT @r SELECT N'colunas novas de BANCO.Extrato_Linha', N'3', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.columns
       WHERE object_id = OBJECT_ID('BANCO.Extrato_Linha') AND name IN ('MOTIVO', 'DT_SITUACAO', 'USUARIO_SITUACAO');
INSERT @r SELECT N'função e procedure da importação', N'2', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.objects
       WHERE object_id IN (OBJECT_ID('BANCO.fn_BANCO_Conta_Identificar'), OBJECT_ID('BANCO.BANCO_Extrato_Importar'));
INSERT @r SELECT N'tela BANCO_CONCILIACAO no módulo Bancos', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Item i INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO AND m.CODIGO = 'BANCO'
       WHERE i.CODIGO = 'BANCO_CONCILIACAO' AND i.CAMINHO = 'banco/conciliacao.html';
INSERT @r SELECT N'ações da tela', N'8', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'BANCO_CONCILIACAO';
INSERT @r SELECT N'parâmetros da conciliação', N'4', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Parametro
       WHERE CHAVE IN ('BANCO_OFX_TAMANHO_MAX_KB', 'BANCO_CONCILIA_DIAS_TOLERANCIA', 'BANCO_CONCILIA_AUTOMATICA', 'BANCO_CONCILIA_ATRASO_DIAS');

BEGIN TRAN;
SET @Empresa = (SELECT TOP 1 e.ID_EMPRESA FROM CAD.Empresa e WHERE e.ATIVO = 1 ORDER BY e.ID_EMPRESA);
SET @Sicredi = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');

IF @Empresa IS NOT NULL AND @Fin IS NOT NULL AND @Sicredi IS NOT NULL
BEGIN
    UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO = 'BANCO' AND HABILITADO = 0;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'BANCO_CONCILIACAO' AND HABILITADO = 0;
    INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
    SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO
    FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
    WHERE u.ID_USUARIO = @Fin AND i.CODIGO = 'BANCO_CONCILIACAO'
      AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = u.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);

    -- contas de teste com números que não existem no LOCAL
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
    VALUES (@Empresa, N'Sicredi Teste 04i1', 'CORRENTE', @Sicredi, '9217', '993623', '5', 1000.00, DATEADD(DAY, -20, @Hoje), 1);
    SET @Cta = SCOPE_IDENTITY();
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO) VALUES (@Empresa, N'Caixa Teste 04i1', 'CAIXA');
    SET @Cx = SCOPE_IDENTITY();

    -- identificação
    INSERT @r SELECT N'identifica: banco 0748, agência 9217, conta 993623-5', CONCAT(@Cta, '/1'),
           (SELECT CONCAT(MIN(ID_CONTA), '/', MIN(PRIORIDADE)) FROM BANCO.fn_BANCO_Conta_Identificar('0748', '9217', '993623-5'));
    INSERT @r SELECT N'identifica: agência + conta juntas, sem agência', CAST(@Cta AS NVARCHAR(10)),
           (SELECT CAST(MIN(ID_CONTA) AS NVARCHAR(10)) FROM BANCO.fn_BANCO_Conta_Identificar('748', '', '0009217993623-5'));
    INSERT @r SELECT N'identifica: conta sem dígito, prioridade 2', CONCAT(@Cta, '/2'),
           (SELECT CONCAT(MIN(ID_CONTA), '/', MIN(PRIORIDADE)) FROM BANCO.fn_BANCO_Conta_Identificar('748', '9217', '993623'));
    INSERT @r SELECT N'identifica: formato Sicredi (agência + zeros + conta)', CONCAT(@Cta, '/1'),
           (SELECT CONCAT(MIN(ID_CONTA), '/', MIN(PRIORIDADE)) FROM BANCO.fn_BANCO_Conta_Identificar('748', '', '92170000009936235'));
    INSERT @r SELECT N'identifica: formato Sicredi com outra agência não acha', N'0',
           (SELECT CAST(COUNT(*) AS NVARCHAR(5)) FROM BANCO.fn_BANCO_Conta_Identificar('748', '', '92180000009936235'));
    INSERT @r SELECT N'identifica: outro banco não acha', N'0',
           (SELECT CAST(COUNT(*) AS NVARCHAR(5)) FROM BANCO.fn_BANCO_Conta_Identificar('001', '9217', '993623-5'));

    -- arquivo 1: A, A repetido no arquivo, B, C (antes do saldo inicial)
    SET @L1 = N'[{"fitid":"A","data":"' + @D1 + N'","valor":-12.50,"tipo":"DEBIT","documento":"1","historico":"TARIFA PACOTE"},'
            + N'{"fitid":"A","data":"' + @D1 + N'","valor":-12.50,"tipo":"DEBIT","documento":"1","historico":"TARIFA PACOTE"},'
            + N'{"fitid":"B","data":"' + @D2 + N'","valor":300.00,"tipo":"CREDIT","documento":"","historico":"PIX RECEBIDO"},'
            + N'{"fitid":"C","data":"' + @DVelha + N'","valor":-50.00,"tipo":"DEBIT","documento":"","historico":"ANTIGO"}]';

    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'teste1.ofx', @Hash = @H1, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @SaldoFinal = 1287.50, @DtSaldoFinal = @Hoje, @Linhas = @L1, @SomenteConferir = 1;
    INSERT @r SELECT N'prévia: conta achada, pendente pelo aviso de saldo inicial', CONCAT('1/1/', @Cta, '/1'),
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CAST(PENDENTE AS INT), '/', ID_CONTA, '/', CASE WHEN AVISOS LIKE '%ANTES_SALDO_INICIAL%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;

    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'teste1.ofx', @Hash = @H1, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @SaldoFinal = 1287.50, @DtSaldoFinal = @Hoje, @Linhas = @L1;
    INSERT @r SELECT N'sem confirmar o aviso: não grava', N'0/1/0',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CAST(PENDENTE AS INT), '/', (SELECT COUNT(*) FROM BANCO.Extrato_Arquivo WHERE HASH_SHA256 = @H1)) FROM @i); DELETE @i;

    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'teste1.ofx', @Hash = @H1, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @SaldoFinal = 1287.50, @DtSaldoFinal = @Hoje, @Linhas = @L1, @AvisosConfirmados = N'ANTES_SALDO_INICIAL';
    SELECT @Arq = ID FROM @i;
    INSERT @r SELECT N'grava: 4 linhas novas, 1 antes do saldo, saldos', N'1/4/1/1287.50/1000.00',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_NOVAS, '/', QTD_ANTES_SALDO, '/', SALDO_BANCO, '/', SALDO_SISTEMA) FROM @i); DELETE @i;
    INSERT @r SELECT N'FITID repetido no arquivo ganha #2', N'A,A#2,B,C',
           (SELECT STRING_AGG(FITID, ',') WITHIN GROUP (ORDER BY FITID) FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq);
    INSERT @r SELECT N'linha antiga IGNORADA com motivo; demais PENDENTE', N'IGNORADA/1/3',
           (SELECT CONCAT(MAX(CASE WHEN FITID = 'C' THEN SITUACAO END), '/', MAX(CASE WHEN FITID = 'C' AND MOTIVO LIKE N'%saldo inicial%' THEN 1 ELSE 0 END), '/',
                   SUM(CASE WHEN SITUACAO = 'PENDENTE' THEN 1 ELSE 0 END)) FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq);
    INSERT @r SELECT N'arquivo: dados do OFX, quantidade e origem', N'0748/9217/993623-5/4/ENVIO',
           (SELECT CONCAT(BANCO_OFX, '/', AGENCIA_OFX, '/', CONTA_OFX, '/', QTD_LINHAS, '/', ORIGEM) FROM BANCO.Extrato_Arquivo WHERE ID_EXTRATO_ARQUIVO = @Arq);
    INSERT @r SELECT N'aviso confirmado registrado', N'1',
           (SELECT CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Aviso_Confirmado WHERE TABELA = N'BANCO.Extrato_Arquivo' AND ID_REGISTRO = @Arq AND CODIGO_REGRA = 'ANTES_SALDO_INICIAL');

    -- mesmo arquivo de novo
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'copia.ofx', @Hash = @H1, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @Linhas = @L1, @AvisosConfirmados = N'ANTES_SALDO_INICIAL';
    INSERT @r SELECT N'mesmo arquivo de novo: bloqueado', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%ARQUIVO_REPETIDO%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;

    -- arquivo 2 cruzando o período: A, A, B já importadas + D nova
    SET @L2 = N'[{"fitid":"A","data":"' + @D1 + N'","valor":-12.50,"historico":"TARIFA PACOTE"},{"fitid":"A","data":"' + @D1 + N'","valor":-12.50,"historico":"TARIFA PACOTE"},'
            + N'{"fitid":"B","data":"' + @D2 + N'","valor":300.00,"historico":"PIX RECEBIDO"},{"fitid":"D","data":"' + @D2 + N'","valor":-7.90,"historico":"IOF"}]';
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'teste2.ofx', @Hash = @H2, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @Linhas = @L2;
    INSERT @r SELECT N'arquivo cruzando: aviso de linhas repetidas', N'0/1/3/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CAST(PENDENTE AS INT), '/', QTD_REPETIDAS, '/', CASE WHEN AVISOS LIKE '%LINHAS_REPETIDAS%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'teste2.ofx', @Hash = @H2, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @Linhas = @L2, @AvisosConfirmados = N'LINHAS_REPETIDAS';
    INSERT @r SELECT N'arquivo cruzando: só a linha nova entra', N'1/1/5',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_NOVAS, '/', (SELECT COUNT(*) FROM BANCO.Extrato_Linha WHERE ID_CONTA = @Cta)) FROM @i); DELETE @i;

    -- arquivo 3: só linhas já importadas
    SET @L3 = N'[{"fitid":"B","data":"' + @D2 + N'","valor":300.00,"historico":"PIX RECEBIDO"}]';
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'teste3.ofx', @Hash = @H3, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @Linhas = @L3;
    INSERT @r SELECT N'nada novo: bloqueado', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%NADA_NOVO%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;

    -- conta marcada para não conciliar
    SET @L3 = N'[{"fitid":"Z","data":"' + @D2 + N'","valor":10.00,"historico":"X"}]';
    UPDATE BANCO.Conta SET CONCILIA = 0 WHERE ID_CONTA = @Cta;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'nc.ofx', @Hash = @H4, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @Linhas = @L3, @SomenteConferir = 1;
    INSERT @r SELECT N'conta que não concilia: aviso', N'1/1/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CAST(PENDENTE AS INT), '/', CASE WHEN AVISOS LIKE '%CONTA_NAO_CONCILIA%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;
    UPDATE BANCO.Conta SET CONCILIA = 1 WHERE ID_CONTA = @Cta;

    -- conta não encontrada e escolha manual
    SET @L3 = N'[{"fitid":"Z","data":"' + @D2 + N'","valor":10.00,"historico":"X"}]';
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'outra.ofx', @Hash = @H4, @BancoOfx = '0748', @AgenciaOfx = '1',
         @ContaOfx = '111', @Linhas = @L3, @SomenteConferir = 1;
    INSERT @r SELECT N'conta não encontrada: bloqueado', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%CONTA_NAO_ENCONTRADA%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'outra.ofx', @Hash = @H4, @BancoOfx = '0748', @AgenciaOfx = '1',
         @ContaOfx = '111', @Linhas = @L3, @IdConta = @Cta, @SomenteConferir = 1;
    INSERT @r SELECT N'conta escolhida pelo usuário: prévia ok', CONCAT('1/', @Cta),
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', ID_CONTA) FROM @i); DELETE @i;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'outra.ofx', @Hash = @H4, @BancoOfx = '0748', @AgenciaOfx = '1',
         @ContaOfx = '111', @Linhas = @L3, @IdConta = @Cx, @SomenteConferir = 1;
    INSERT @r SELECT N'caixa escolhido: bloqueado (sem banco)', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%CONTA_SEM_BANCO%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;

    -- mais de uma conta confere
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, CONCILIA) VALUES (@Empresa, N'Sicredi Teste 04i1 B', 'CORRENTE', @Sicredi, '9217', '993623', '5', 1);
    SET @Cta2 = SCOPE_IDENTITY();
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'outra.ofx', @Hash = @H4, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @Linhas = @L3, @SomenteConferir = 1;
    INSERT @r SELECT N'duas contas conferem: bloqueado com as 2 candidatas', N'0/1/2',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%CONTA_AMBIGUA%' THEN 1 ELSE 0 END, '/', (SELECT COUNT(*) FROM OPENJSON(CONTAS))) FROM @i); DELETE @i;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'outra.ofx', @Hash = @H4, @BancoOfx = '0748', @AgenciaOfx = '1',
         @ContaOfx = '111', @Linhas = @L3, @IdConta = @Cta2, @SomenteConferir = 1;
    INSERT @r SELECT N'escolhida sem candidatas: sem aviso de conta diferente', N'1/0',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%CONTA_DIFERENTE%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;
    UPDATE BANCO.Conta SET NUMERO = '993624' WHERE ID_CONTA = @Cta2;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'outra.ofx', @Hash = @H4, @BancoOfx = '0748', @AgenciaOfx = '9217',
         @ContaOfx = '993623-5', @Linhas = @L3, @IdConta = @Cta2, @SomenteConferir = 1;
    INSERT @r SELECT N'escolhida diferente da do arquivo: aviso', N'1/1/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CAST(PENDENTE AS INT), '/', CASE WHEN AVISOS LIKE '%CONTA_DIFERENTE%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;

    -- entradas inválidas
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'x.ofx', @Hash = @H4, @Linhas = N'isto não é json';
    INSERT @r SELECT N'JSON inválido: recusado', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(5)) FROM @i); DELETE @i;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'x.ofx', @Hash = @H4, @Linhas = N'[{"fitid":"Y","valor":1}]';
    INSERT @r SELECT N'linha sem data: recusado', N'0/1', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%sem data%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'x.ofx', @Hash = 'curto', @Linhas = @L3;
    INSERT @r SELECT N'hash inválido: recusado', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(5)) FROM @i); DELETE @i;

    -- permissão
    DELETE pp FROM SIS.Perfil_Permissao pp
    INNER JOIN SIS.Usuario u ON u.ID_PERFIL = pp.ID_PERFIL AND u.ID_USUARIO = @Fin
    INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = pp.ID_ITEM_ACAO
    INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'BANCO_CONCILIACAO'
    INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'IMPORTAR';
    DELETE up FROM SIS.Usuario_Permissao up WHERE up.ID_USUARIO = @Fin;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'outra.ofx', @Hash = @H4, @Linhas = @L3, @IdConta = @Cta;
    INSERT @r SELECT N'sem a ação IMPORTAR: recusado', N'0/1', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%permissão%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;
END;
ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
