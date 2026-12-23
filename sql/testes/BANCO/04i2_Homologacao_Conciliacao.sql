/*******************************************************************************
  Teste       : 04i2a - conciliação automática: função dos candidatos (valor
                exato, tolerância de data, documento, estornado e fora da
                tolerância não entram, pontos e confiança); motor só com o
                par único dos dois lados (dois movimentos para uma linha e
                duas linhas para um movimento ficam como sugestão); prévia;
                parâmetro desligado; botão "Conciliar automaticamente";
                importação conciliando sozinha; permissão; conta sem banco;
                DENY da rotina interna para a API.
                v1.1 (04i2b): aceitar as sugestões de alta confiança (prévia e
                pares escolhidos), confirmar com um ou mais movimentos (soma,
                já conciliado, data distante com aviso), desfazer, ignorar,
                voltar a pendente (e a linha antiga que não volta), devolução
                em par e estorno de baixa travado com movimento conciliado.
                v1.2 (04i2c): resumo, linhas (filtros, sugestões, movimentos
                ligados, procurar), movimentos do sistema e aviso de conta sem
                conciliar na tela de saldos.
                v1.3 (04i4b): lista das linhas com 4 colunas novas (liquidação
                e regra de classificação).
                v1.4 (19/12/2026, BA-c): coluna 23 (BAIXA_AUTO) na lista.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 30/11/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER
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
DECLARE @a TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_CONTA INT, QTD_CONCILIADAS INT, QTD_SUGESTOES INT, QTD_SEM_PAR INT);
DECLARE @h TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_CONTA INT, QTD INT, PARES NVARCHAR(MAX));
DECLARE @c TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_MOVIMENTOS INT, SOMA DECIMAL(18,2), VALOR_LINHA DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD_LINHAS INT, QTD_MOVIMENTOS INT);
DECLARE @e TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_BAIXAS INT, VALOR DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @M12 BIGINT, @M13 BIGINT, @LF BIGINT, @LG BIGINT, @LJ BIGINT, @LK BIGINT, @LP BIGINT, @LQ BIGINT, @LR BIGINT, @LS BIGINT, @Baixa BIGINT, @MovBaixa BIGINT;
DECLARE @Lst NVARCHAR(200);
CREATE TABLE #rs (C01 NVARCHAR(MAX), C02 NVARCHAR(MAX), C03 NVARCHAR(MAX), C04 NVARCHAR(MAX), C05 NVARCHAR(MAX), C06 NVARCHAR(MAX), C07 NVARCHAR(MAX), C08 NVARCHAR(MAX), C09 NVARCHAR(MAX), C10 NVARCHAR(MAX), C11 NVARCHAR(MAX), C12 NVARCHAR(MAX), C13 NVARCHAR(MAX), C14 NVARCHAR(MAX), C15 NVARCHAR(MAX), C16 NVARCHAR(MAX), C17 NVARCHAR(MAX), C18 NVARCHAR(MAX), C19 NVARCHAR(MAX), C20 NVARCHAR(MAX), C21 NVARCHAR(MAX), C22 NVARCHAR(MAX), C23 NVARCHAR(MAX), C24 NVARCHAR(MAX), C25 NVARCHAR(MAX), C26 NVARCHAR(MAX), C27 NVARCHAR(MAX), C28 NVARCHAR(MAX), C29 NVARCHAR(MAX), C30 NVARCHAR(MAX), C31 NVARCHAR(MAX), C32 NVARCHAR(MAX), C33 NVARCHAR(MAX), C34 NVARCHAR(MAX), C35 NVARCHAR(MAX), C36 NVARCHAR(MAX), C37 NVARCHAR(MAX), C38 NVARCHAR(MAX), C39 NVARCHAR(MAX));
CREATE TABLE #ls (C01 NVARCHAR(MAX), C02 NVARCHAR(MAX), C03 NVARCHAR(MAX), C04 NVARCHAR(MAX), C05 NVARCHAR(MAX), C06 NVARCHAR(MAX), C07 NVARCHAR(MAX), C08 NVARCHAR(MAX), C09 NVARCHAR(MAX), C10 NVARCHAR(MAX), C11 NVARCHAR(MAX), C12 NVARCHAR(MAX), C13 NVARCHAR(MAX), C14 NVARCHAR(MAX), C15 NVARCHAR(MAX), C16 NVARCHAR(MAX), C17 NVARCHAR(MAX), C18 NVARCHAR(MAX), C19 NVARCHAR(MAX), C20 NVARCHAR(MAX), C21 NVARCHAR(MAX), C22 NVARCHAR(MAX), C23 NVARCHAR(MAX), C24 NVARCHAR(MAX), C25 NVARCHAR(MAX), C26 NVARCHAR(MAX), C27 NVARCHAR(MAX));
CREATE TABLE #ms (C01 NVARCHAR(MAX), C02 NVARCHAR(MAX), C03 NVARCHAR(MAX), C04 NVARCHAR(MAX), C05 NVARCHAR(MAX), C06 NVARCHAR(MAX), C07 NVARCHAR(MAX), C08 NVARCHAR(MAX), C09 NVARCHAR(MAX), C10 NVARCHAR(MAX), C11 NVARCHAR(MAX), C12 NVARCHAR(MAX), C13 NVARCHAR(MAX), C14 NVARCHAR(MAX), C15 NVARCHAR(MAX), C16 NVARCHAR(MAX), C17 NVARCHAR(MAX), C18 NVARCHAR(MAX));
CREATE TABLE #ss (C01 NVARCHAR(MAX), C02 NVARCHAR(MAX), C03 NVARCHAR(MAX), C04 NVARCHAR(MAX), C05 NVARCHAR(MAX), C06 NVARCHAR(MAX), C07 NVARCHAR(MAX), C08 NVARCHAR(MAX), C09 NVARCHAR(MAX), C10 NVARCHAR(MAX), C11 NVARCHAR(MAX), C12 NVARCHAR(MAX), C13 NVARCHAR(MAX), C14 NVARCHAR(MAX), C15 NVARCHAR(MAX), C16 NVARCHAR(MAX), C17 NVARCHAR(MAX), C18 NVARCHAR(MAX), C19 NVARCHAR(MAX), C20 NVARCHAR(MAX), C21 NVARCHAR(MAX), C22 NVARCHAR(MAX), C23 NVARCHAR(MAX), C24 NVARCHAR(MAX), C25 NVARCHAR(MAX), C26 NVARCHAR(MAX));
DECLARE @Atr NVARCHAR(4000) = (SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_ATRASO_DIAS');
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Empresa INT, @Sicredi INT, @Cta INT, @Cx INT, @Arq BIGINT, @L NVARCHAR(MAX);
DECLARE @M1 BIGINT, @M2 BIGINT, @M3 BIGINT, @M4 BIGINT, @M5 BIGINT, @M6 BIGINT, @M8 BIGINT, @M9 BIGINT, @M10 BIGINT, @M11 BIGINT;
DECLARE @LA BIGINT, @LB BIGINT, @LE BIGINT, @LH BIGINT;
DECLARE @Auto NVARCHAR(4000) = (SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_AUTOMATICA');
DECLARE @Tol  NVARCHAR(4000) = (SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_DIAS_TOLERANCIA');

-- estrutura
INSERT @r SELECT N'funções e procedures da conciliação', N'6', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.objects
       WHERE object_id IN (OBJECT_ID('BANCO.fn_BANCO_Conciliacao_Candidatos'), OBJECT_ID('BANCO.BANCO_Conciliacao_Auto_Aplicar'),
                           OBJECT_ID('BANCO.BANCO_Conciliacao_Automatica'), OBJECT_ID('BANCO.BANCO_Conciliacao_Confirmar'),
                           OBJECT_ID('BANCO.BANCO_Conciliacao_Situacao_Gravar'), OBJECT_ID('BANCO.BANCO_Conciliacao_Aceitar_Altas'));
INSERT @r SELECT N'função da devolução em par', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.objects WHERE object_id = OBJECT_ID('BANCO.fn_BANCO_Conciliacao_Devolucoes');
INSERT @r SELECT N'rotina interna negada para a API', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.database_permissions p
       WHERE p.major_id = OBJECT_ID('BANCO.BANCO_Conciliacao_Auto_Aplicar') AND p.state = 'D' AND p.permission_name = 'EXECUTE'
         AND p.grantee_principal_id = DATABASE_PRINCIPAL_ID('rl_sistemacmj_api');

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
    UPDATE SIS.Parametro SET VALOR = N'3' WHERE CHAVE = 'BANCO_CONCILIA_DIAS_TOLERANCIA';
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'BANCO_CONCILIA_AUTOMATICA';
    UPDATE SIS.Parametro SET VALOR = N'7' WHERE CHAVE = 'BANCO_CONCILIA_ATRASO_DIAS';

    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
    VALUES (@Empresa, N'Sicredi Teste 04i2', 'CORRENTE', @Sicredi, '9217', '993624', '6', 1000.00, DATEADD(DAY, -20, @Hoje), 1);
    SET @Cta = SCOPE_IDENTITY();
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO) VALUES (@Empresa, N'Caixa Teste 04i2', 'CAIXA');
    SET @Cx = SCOPE_IDENTITY();

    -- movimentos do sistema
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -5, @Hoje), -12.50, 'TARIFA', N'M1', N'');
    SET @M1 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -3, @Hoje), 300.00, 'BAIXA', N'M2', N'');
    SET @M2 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -3, @Hoje), 100.00, 'BAIXA', N'M3', N'');
    SET @M3 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -2, @Hoje), 100.00, 'BAIXA', N'M4', N'');
    SET @M4 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -10, @Hoje), -50.00, 'BAIXA', N'M5', N'');
    SET @M5 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, SITUACAO) VALUES (@Cta, DATEADD(DAY, -4, @Hoje), 80.00, 'BAIXA', N'M6', N'', 'ESTORNADO');
    SET @M6 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -6, @Hoje), -200.00, 'BAIXA', N'M8', N'000123');
    SET @M8 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -6, @Hoje), -200.00, 'BAIXA', N'M9', N'');
    SET @M9 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -7, @Hoje), 55.00, 'BAIXA', N'M10', N'');
    SET @M10 = SCOPE_IDENTITY();

    -- extrato: A (par de M1), B (M2 com 2 dias), E (M3 ou M4), F (M5 fora da tolerância), G (só o estornado),
    -- H (M8 com documento ou M9), J e K (as duas servem para M10)
    SET @L = N'[{"fitid":"A","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -5, @Hoje), 23) + N'","valor":-12.50,"historico":"TARIFA"},'
           + N'{"fitid":"B","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -1, @Hoje), 23) + N'","valor":300.00,"historico":"PIX"},'
           + N'{"fitid":"E","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -3, @Hoje), 23) + N'","valor":100.00,"historico":"PIX"},'
           + N'{"fitid":"F","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -2, @Hoje), 23) + N'","valor":-50.00,"historico":"PAGTO"},'
           + N'{"fitid":"G","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -4, @Hoje), 23) + N'","valor":80.00,"historico":"TED"},'
           + N'{"fitid":"H","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -6, @Hoje), 23) + N'","valor":-200.00,"documento":"ANI000123 ","historico":"CHEQUE"},'
           + N'{"fitid":"J","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -7, @Hoje), 23) + N'","valor":55.00,"historico":"DEP"},'
           + N'{"fitid":"K","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -6, @Hoje), 23) + N'","valor":55.00,"historico":"DEP"}]';

    -- importação com a automática desligada
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N't04i2.ofx', @Hash = 'e04i2e04i2e04i2e04i2e04i2e04i2e04i2e04i2e04i2e04i2e04i2e04i2e04i', @BancoOfx = '748', @AgenciaOfx = '9217',
         @ContaOfx = '993624-6', @Linhas = @L;
    SELECT @Arq = ID FROM @i;
    INSERT @r SELECT N'importa com a automática desligada: nada conciliado', N'1/8/0',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_NOVAS, '/', QTD_CONCILIADAS) FROM @i); DELETE @i;
    SELECT @LA = MAX(CASE WHEN FITID = 'A' THEN ID_EXTRATO_LINHA END), @LB = MAX(CASE WHEN FITID = 'B' THEN ID_EXTRATO_LINHA END),
           @LE = MAX(CASE WHEN FITID = 'E' THEN ID_EXTRATO_LINHA END), @LH = MAX(CASE WHEN FITID = 'H' THEN ID_EXTRATO_LINHA END)
    FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq;

    -- função dos candidatos
    INSERT @r SELECT N'candidatos: A só M1, mesma data, ALTA', CONCAT(@M1, '/0/ALTA/100'),
           (SELECT CONCAT(MIN(ID_MOVIMENTO), '/', MIN(DIAS), '/', MIN(CONFIANCA), '/', MIN(PONTOS)) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@Cta, 3) WHERE ID_EXTRATO_LINHA = @LA);
    INSERT @r SELECT N'candidatos: B com 2 dias, MEDIA', CONCAT(@M2, '/2/MEDIA/80'),
           (SELECT CONCAT(MIN(ID_MOVIMENTO), '/', MIN(DIAS), '/', MIN(CONFIANCA), '/', MIN(PONTOS)) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@Cta, 3) WHERE ID_EXTRATO_LINHA = @LB);
    INSERT @r SELECT N'candidatos: E tem M3 e M4, M3 com mais pontos', CONCAT('2/', @M3),
           (SELECT CONCAT(COUNT(*), '/', (SELECT TOP 1 ID_MOVIMENTO FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@Cta, 3) WHERE ID_EXTRATO_LINHA = @LE ORDER BY PONTOS DESC))
            FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@Cta, 3) WHERE ID_EXTRATO_LINHA = @LE);
    INSERT @r SELECT N'candidatos: documento ANI000123 = 000123 (M8, 130 pontos)', CONCAT(@M8, '/1/130'),
           (SELECT CONCAT(ID_MOVIMENTO, '/', CAST(DOC_IGUAL AS INT), '/', PONTOS) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@Cta, 3) WHERE ID_EXTRATO_LINHA = @LH AND DOC_IGUAL = 1);
    INSERT @r SELECT N'candidatos: fora da tolerância e estornado não entram', N'0',
           (SELECT CAST(COUNT(*) AS NVARCHAR(5)) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@Cta, 3) WHERE ID_MOVIMENTO IN (@M5, @M6));
    INSERT @r SELECT N'candidatos: tolerância 10 alcança F', CAST(@M5 AS NVARCHAR(20)),
           (SELECT CAST(MIN(c.ID_MOVIMENTO) AS NVARCHAR(20)) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@Cta, 10) c
            INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA WHERE l.FITID = 'F' AND l.ID_CONTA = @Cta);

    -- prévia (vale com o parâmetro desligado) e recusa ao gravar
    INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Fin, @IdConta = @Cta, @SomenteConferir = 1;
    INSERT @r SELECT N'prévia: 2 sozinhas, 4 sugestões, 2 sem par', N'1/2/4/2',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_CONCILIADAS, '/', QTD_SUGESTOES, '/', QTD_SEM_PAR) FROM @a); DELETE @a;
    INSERT @r SELECT N'prévia não grava', N'0', (SELECT CAST(COUNT(*) AS NVARCHAR(5)) FROM BANCO.Movimento WHERE ID_CONTA = @Cta AND CONCILIADO = 1);
    INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Fin, @IdConta = @Cta;
    INSERT @r SELECT N'parâmetro desligado: recusa', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%desligada%' THEN 1 ELSE 0 END) FROM @a); DELETE @a;

    -- grava
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'BANCO_CONCILIA_AUTOMATICA';
    INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Fin, @IdConta = @Cta;
    INSERT @r SELECT N'grava: 2 conciliadas', N'1/2/4/2',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_CONCILIADAS, '/', QTD_SUGESTOES, '/', QTD_SEM_PAR) FROM @a); DELETE @a;
    INSERT @r SELECT N'movimentos M1 e M2 ligados às linhas A e B', CONCAT(@LA, '/', @LB),
           (SELECT CONCAT(MAX(CASE WHEN ID_MOVIMENTO = @M1 AND CONCILIADO = 1 THEN ID_EXTRATO_LINHA END), '/', MAX(CASE WHEN ID_MOVIMENTO = @M2 AND CONCILIADO = 1 THEN ID_EXTRATO_LINHA END))
            FROM BANCO.Movimento WHERE ID_CONTA = @Cta);
    INSERT @r SELECT N'linhas A e B conciliadas com motivo e usuário', N'CONCILIADA/1/1/1',
           (SELECT CONCAT(MAX(SITUACAO), '/', MAX(CASE WHEN FITID = 'A' AND MOTIVO LIKE N'%mesma data%' THEN 1 ELSE 0 END), '/',
                   MAX(CASE WHEN FITID = 'B' AND MOTIVO LIKE N'%2 dia(s)%' THEN 1 ELSE 0 END), '/', MIN(CASE WHEN USUARIO_SITUACAO IS NOT NULL THEN 1 ELSE 0 END))
            FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA IN (@LA, @LB));
    INSERT @r SELECT N'só elas: sugestões e sem par continuam pendentes', N'6',
           (SELECT CAST(COUNT(*) AS NVARCHAR(5)) FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq AND SITUACAO = 'PENDENTE');
    INSERT @r SELECT N'M10 (duas linhas) não conciliado', N'0', (SELECT CAST(CAST(CONCILIADO AS INT) AS NVARCHAR(5)) FROM BANCO.Movimento WHERE ID_MOVIMENTO = @M10);
    INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Fin, @IdConta = @Cta;
    INSERT @r SELECT N'rodar de novo: nada a fazer', N'1/0/4',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_CONCILIADAS, '/', QTD_SUGESTOES) FROM @a); DELETE @a;
    INSERT @r SELECT N'conciliado sai dos candidatos', N'0',
           (SELECT CAST(COUNT(*) AS NVARCHAR(5)) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@Cta, 3) WHERE ID_MOVIMENTO IN (@M1, @M2));

    -------------------------------------------------------------------------
    -- 04i2c: consultas (A e B conciliadas; E, H, J, K com sugestão; F, G sem par)
    -------------------------------------------------------------------------
    INSERT #rs EXEC BANCO.BANCO_Conciliacao_Resumo @IdUsuario = @Fin, @IdConta = @Cta;
    INSERT @r SELECT N'resumo: pend/sugestão/sem par/conc/ign', N'6/4/2/2/0', (SELECT CONCAT(C11, '/', C12, '/', C13, '/', C14, '/', C15) FROM #rs);
    INSERT @r SELECT N'resumo: altas/devoluções/movimentos sem conciliar', N'2/0/6', (SELECT CONCAT(C17, '/', C18, '/', C19) FROM #rs);
    INSERT @r SELECT N'resumo: último arquivo e conta atrasada (10 dias)', N't04i2.ofx/1/1', (SELECT CONCAT(C22, '/', C31, '/', C36) FROM #rs);
    DELETE #rs;
    INSERT #ls EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = @Fin, @IdConta = @Cta;
    INSERT @r SELECT N'linhas: todas', N'8', (SELECT CAST(COUNT(*) AS NVARCHAR(5)) FROM #ls);
    INSERT @r SELECT N'linhas: E com 2 sugestões, a 1ª é M3', CONCAT('2/', @M3),
           (SELECT CONCAT(C14, '/', JSON_VALUE(C15, '$[0].idMovimento')) FROM #ls WHERE C01 = CAST(@LE AS NVARCHAR(20)));
    INSERT @r SELECT N'linhas: A conciliada mostra M1', CAST(@M1 AS NVARCHAR(20)),
           (SELECT JSON_VALUE(C16, '$[0].idMovimento') FROM #ls WHERE C01 = CAST(@LA AS NVARCHAR(20)));
    DELETE #ls;
    INSERT #ls EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = @Fin, @IdConta = @Cta, @Situacao = 'SUGESTAO';
    INSERT #ls EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = @Fin, @IdConta = @Cta, @Situacao = 'SEM_PAR';
    INSERT @r SELECT N'linhas: filtro sugestão + sem par', N'EHJK/FG',
           (SELECT CONCAT(STRING_AGG(CASE WHEN C14 <> '0' THEN C07 END, '') WITHIN GROUP (ORDER BY C07), '/',
                          STRING_AGG(CASE WHEN C14 = '0' THEN C07 END, '') WITHIN GROUP (ORDER BY C07)) FROM #ls);
    DELETE #ls;
    INSERT #ls EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = @Fin, @IdConta = @Cta, @Procurar = N'cheque';
    INSERT #ls EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = @Fin, @IdConta = @Cta, @Procurar = N'55,00';
    INSERT @r SELECT N'linhas: procurar por texto e por valor', N'HJK', (SELECT STRING_AGG(C07, '') WITHIN GROUP (ORDER BY C07) FROM #ls);
    DELETE #ls;
    INSERT #ms EXEC BANCO.BANCO_Conciliacao_Movimentos_Listar @IdUsuario = @Fin, @IdConta = @Cta;
    INSERT @r SELECT N'movimentos sem conciliar; M10 serve a 2 linhas', N'6/2',
           (SELECT CONCAT(COUNT(*), '/', MAX(CASE WHEN C01 = CAST(@M10 AS NVARCHAR(20)) THEN C17 END)) FROM #ms);
    DELETE #ms;
    INSERT #ms EXEC BANCO.BANCO_Conciliacao_Movimentos_Listar @IdUsuario = @Fin, @IdConta = @Cta, @SoNaoConciliados = 0;
    INSERT @r SELECT N'movimentos: todos (com conciliados e estornado)', N'9', (SELECT CAST(COUNT(*) AS NVARCHAR(5)) FROM #ms);
    DELETE #ms;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'BANCO_EXTRATO' AND HABILITADO = 0;
    INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
    SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO
    FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
    WHERE u.ID_USUARIO = @Fin AND i.CODIGO = 'BANCO_EXTRATO' AND a.CODIGO = 'VER'
      AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = u.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);
    INSERT #ss EXEC BANCO.BANCO_Saldo_Listar @IdUsuario = @Fin, @Todas = 1;
    INSERT @r SELECT N'saldos: extrato pendente, primeiro sem conciliar, atrasada', CONCAT('6/', CONVERT(VARCHAR(10), DATEADD(DAY, -10, @Hoje), 23), '/1'),
           (SELECT CONCAT(C24, '/', C25, '/', C26) FROM #ss WHERE C01 = CAST(@Cta AS NVARCHAR(20)));
    DELETE #ss;
    UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'BANCO_CONCILIA_ATRASO_DIAS';
    INSERT #ss EXEC BANCO.BANCO_Saldo_Listar @IdUsuario = @Fin, @Todas = 1;
    INSERT @r SELECT N'saldos: atraso 0 não avisa', N'0', (SELECT C26 FROM #ss WHERE C01 = CAST(@Cta AS NVARCHAR(20)));
    DELETE #ss;
    UPDATE SIS.Parametro SET VALOR = N'7' WHERE CHAVE = 'BANCO_CONCILIA_ATRASO_DIAS';

    -- importação já concilia sozinha (automática ligada)
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -1, @Hoje), 25.00, 'BAIXA', N'M11', N'');
    SET @M11 = SCOPE_IDENTITY();
    SET @L = N'[{"fitid":"L","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -1, @Hoje), 23) + N'","valor":25.00,"historico":"PIX"},'
           + N'{"fitid":"N","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -1, @Hoje), 23) + N'","valor":999.00,"historico":"SEM PAR"}]';
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N't04i2b.ofx', @Hash = 'f04i2f04i2f04i2f04i2f04i2f04i2f04i2f04i2f04i2f04i2f04i2f04i2f04i', @BancoOfx = '748', @AgenciaOfx = '9217',
         @ContaOfx = '993624-6', @Linhas = @L;
    INSERT @r SELECT N'importação concilia sozinha a linha nova', N'1/2/1/0/1/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_NOVAS, '/', QTD_CONCILIADAS, '/', QTD_SUGESTOES, '/', QTD_SEM_PAR, '/',
                          CASE WHEN MENSAGEM LIKE N'%conciliadas automaticamente%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;
    INSERT @r SELECT N'M11 conciliado pela importação', N'1', (SELECT CAST(CAST(CONCILIADO AS INT) AS NVARCHAR(5)) FROM BANCO.Movimento WHERE ID_MOVIMENTO = @M11);

    -------------------------------------------------------------------------
    -- 04i2b
    -------------------------------------------------------------------------
    SELECT @LF = MAX(CASE WHEN FITID = 'F' THEN ID_EXTRATO_LINHA END), @LG = MAX(CASE WHEN FITID = 'G' THEN ID_EXTRATO_LINHA END),
           @LJ = MAX(CASE WHEN FITID = 'J' THEN ID_EXTRATO_LINHA END), @LK = MAX(CASE WHEN FITID = 'K' THEN ID_EXTRATO_LINHA END)
    FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_ARQUIVO = @Arq;

    -- aceitar as de alta confiança: E-M3 (mesma data) e J-M10; H fica de fora (M8 e M9 são de alta confiança)
    INSERT @h EXEC BANCO.BANCO_Conciliacao_Aceitar_Altas @IdUsuario = @Fin, @IdConta = @Cta, @SomenteConferir = 1;
    INSERT @r SELECT N'altas: prévia com E-M3 e J-M10', N'1/2/1/1/0',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD, '/', CASE WHEN PARES LIKE CONCAT('%"idExtratoLinha":', @LE, ',"idMovimento":', @M3, '%') THEN 1 ELSE 0 END, '/',
                          CASE WHEN PARES LIKE CONCAT('%"idExtratoLinha":', @LJ, ',"idMovimento":', @M10, '%') THEN 1 ELSE 0 END, '/',
                          CASE WHEN PARES LIKE CONCAT('%"idExtratoLinha":', @LH, '%') THEN 1 ELSE 0 END) FROM @h); DELETE @h;
    SET @Lst = CONCAT(@LE, ':', @M3);
    INSERT @h EXEC BANCO.BANCO_Conciliacao_Aceitar_Altas @IdUsuario = @Fin, @IdConta = @Cta, @Pares = @Lst;
    INSERT @r SELECT N'altas: grava só o par deixado marcado', N'1/1/CONCILIADA/PENDENTE',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD, '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LE), '/',
                          (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LJ)) FROM @h); DELETE @h;
    INSERT @r SELECT N'altas: M3 ligado a E com motivo', N'1/1',
           (SELECT CONCAT(CASE WHEN ID_EXTRATO_LINHA = @LE AND CONCILIADO = 1 THEN 1 ELSE 0 END, '/',
                          (SELECT CASE WHEN MOTIVO LIKE N'Sugestão de alta confiança%' THEN 1 ELSE 0 END FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LE))
            FROM BANCO.Movimento WHERE ID_MOVIMENTO = @M3);

    -- confirmar manual
    SET @Lst = CONCAT(@M8, ',', @M9);
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @LH, @Movimentos = @Lst;
    INSERT @r SELECT N'confirmar: soma diferente bloqueia', N'0/1/-400.00',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%SOMA_DIFERENTE%' THEN 1 ELSE 0 END, '/', SOMA) FROM @c); DELETE @c;
    SET @Lst = CAST(@M9 AS NVARCHAR(20));
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @LH, @Movimentos = @Lst;
    INSERT @r SELECT N'confirmar: H com M9 (pessoa escolheu)', N'1/CONCILIADA/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LH), '/',
                          (SELECT CAST(CONCILIADO AS INT) FROM BANCO.Movimento WHERE ID_MOVIMENTO = @M9)) FROM @c); DELETE @c;
    SET @Lst = CAST(@M5 AS NVARCHAR(20));
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @LF, @Movimentos = @Lst;
    INSERT @r SELECT N'confirmar: 8 dias pede o aviso DATA_DISTANTE', N'0/1/1/PENDENTE',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CAST(PENDENTE AS INT), '/', CASE WHEN AVISOS LIKE '%DATA_DISTANTE%' THEN 1 ELSE 0 END, '/',
                          (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LF)) FROM @c); DELETE @c;
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @LF, @Movimentos = @Lst, @AvisosConfirmados = N'DATA_DISTANTE';
    INSERT @r SELECT N'confirmar: aviso confirmado grava e registra', N'1/CONCILIADA/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LF), '/',
                          (SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'BANCO.Extrato_Linha' AND ID_REGISTRO = @LF AND CODIGO_REGRA = 'DATA_DISTANTE')) FROM @c); DELETE @c;
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @LF, @Movimentos = @Lst;
    INSERT @r SELECT N'confirmar: linha já conciliada bloqueia', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%LINHA_SITUACAO%' THEN 1 ELSE 0 END) FROM @c); DELETE @c;
    SET @Lst = CAST(@M3 AS NVARCHAR(20));
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @LK, @Movimentos = @Lst;
    INSERT @r SELECT N'confirmar: movimento já conciliado bloqueia', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%JA_CONCILIADO%' THEN 1 ELSE 0 END) FROM @c); DELETE @c;
    SET @Lst = CAST(@M6 AS NVARCHAR(20));
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @LG, @Movimentos = @Lst;
    INSERT @r SELECT N'confirmar: movimento estornado bloqueia', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%"ESTORNADO"%' THEN 1 ELSE 0 END) FROM @c); DELETE @c;

    -- uma linha = dois movimentos (depósito de dois cheques)
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -2, @Hoje), 100.00, 'BAIXA', N'M12', N'');
    SET @M12 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -2, @Hoje), 50.00, 'BAIXA', N'M13', N'');
    SET @M13 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'P', DATEADD(DAY, -2, @Hoje), 150.00, N'DEP CHEQUES');
    SET @LP = SCOPE_IDENTITY();
    SET @Lst = CONCAT(@M12, ',', @M13);
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @LP, @Movimentos = @Lst;
    INSERT @r SELECT N'confirmar: uma linha com dois movimentos', N'1/2/150.00/2',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_MOVIMENTOS, '/', SOMA, '/',
                          (SELECT COUNT(*) FROM BANCO.Movimento WHERE ID_EXTRATO_LINHA = @LP AND CONCILIADO = 1)) FROM @c); DELETE @c;

    -- desfazer
    SET @Lst = CAST(@LP AS NVARCHAR(20));
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'DESFAZER', @Linhas = @Lst;
    INSERT @r SELECT N'desfazer sem motivo: recusa', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%motivo%' THEN 1 ELSE 0 END) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'DESFAZER', @Linhas = @Lst, @Motivo = N'Cheque devolvido';
    INSERT @r SELECT N'desfazer: linha pendente e movimentos livres', N'1/2/PENDENTE/0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_MOVIMENTOS, '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LP), '/',
                          (SELECT COUNT(*) FROM BANCO.Movimento WHERE ID_MOVIMENTO IN (@M12, @M13) AND (CONCILIADO = 1 OR ID_EXTRATO_LINHA IS NOT NULL)), '/',
                          (SELECT CASE WHEN MOTIVO LIKE N'%Cheque devolvido%' THEN 1 ELSE 0 END FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LP)) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'DESFAZER', @Linhas = @Lst, @Motivo = N'De novo';
    INSERT @r SELECT N'desfazer linha pendente: recusa', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(5)) FROM @s); DELETE @s;

    -- ignorar e voltar a pendente
    SET @Lst = CAST(@LG AS NVARCHAR(20));
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'IGNORAR', @Linhas = @Lst, @Motivo = N'Lançado em duplicidade pelo banco';
    INSERT @r SELECT N'ignorar: linha IGNORADA com motivo', N'1/IGNORADA/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LG), '/',
                          (SELECT CASE WHEN MOTIVO LIKE N'%duplicidade%' AND USUARIO_SITUACAO IS NOT NULL THEN 1 ELSE 0 END FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LG)) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'REABRIR', @Linhas = @Lst;
    INSERT @r SELECT N'voltar a pendente (motivo opcional)', N'1/PENDENTE',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LG)) FROM @s); DELETE @s;
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO, SITUACAO, MOTIVO)
    VALUES (@Arq, @Cta, 'Q', DATEADD(DAY, -30, @Hoje), -1.00, N'ANTIGO', 'IGNORADA', N'Anterior ao saldo inicial');
    SET @LQ = SCOPE_IDENTITY();
    SET @Lst = CONCAT(@LG, ',', @LQ);
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'IGNORAR', @Linhas = @Lst, @Motivo = N'Teste';
    INSERT @r SELECT N'tudo-ou-nada: uma linha não pode, nenhuma muda', N'0/PENDENTE',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', (SELECT SITUACAO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @LG)) FROM @s); DELETE @s;
    SET @Lst = CAST(@LQ AS NVARCHAR(20));
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'REABRIR', @Linhas = @Lst;
    INSERT @r SELECT N'linha antes do saldo inicial não volta', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%saldo inicial%' THEN 1 ELSE 0 END) FROM @s); DELETE @s;

    -- devolução do banco em par
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'R', DATEADD(DAY, -3, @Hoje), -70.00, N'DEBITO AUT');
    SET @LR = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'S', DATEADD(DAY, -2, @Hoje), 70.00, N'DEVOL DEBITO AUT');
    SET @LS = SCOPE_IDENTITY();
    INSERT @r SELECT N'devolução em par: R e S', CONCAT(@LR, '/', @LS, '/70.00/1'),
           (SELECT CONCAT(ID_EXTRATO_LINHA_SAIDA, '/', ID_EXTRATO_LINHA_VOLTA, '/', VALOR, '/', DIAS) FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@Cta, 3));
    SET @Lst = CONCAT(@LR, ',', @LS);
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'IGNORAR', @Linhas = @Lst, @Motivo = N'Débito devolvido pelo banco';
    INSERT @r SELECT N'devolução: as duas ignoradas juntas', N'1/2/0',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_LINHAS, '/', (SELECT COUNT(*) FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@Cta, 3))) FROM @s); DELETE @s;

    -- estorno de baixa travado com movimento conciliado
    SELECT TOP 1 @Baixa = b.ID_BAIXA, @MovBaixa = b.ID_MOVIMENTO
    FROM FIN.Baixa b
    INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = b.ID_MOVIMENTO AND m.SITUACAO = 'ATIVO'
    WHERE b.ID_BAIXA_ESTORNADA IS NULL AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
    ORDER BY b.ID_BAIXA DESC;
    IF @Baixa IS NOT NULL
    BEGIN
        UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER') AND HABILITADO = 0;
        INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
        SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO
        FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
        WHERE u.ID_USUARIO = @Fin AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER') AND a.CODIGO = 'ESTORNAR'
          AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = u.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);
        UPDATE BANCO.Movimento SET CONCILIADO = 1, ID_EXTRATO_LINHA = @LA WHERE ID_MOVIMENTO = @MovBaixa;
        INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Fin, @IdBaixa = @Baixa, @Motivo = N'Teste', @SomenteConferir = 1;
        INSERT @r SELECT N'estorno de baixa conciliada: bloqueado', N'0/1',
               (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%"CONCILIADO"%' THEN 1 ELSE 0 END) FROM @e); DELETE @e;
        UPDATE BANCO.Movimento SET CONCILIADO = 0, ID_EXTRATO_LINHA = NULL WHERE ID_MOVIMENTO = @MovBaixa;
        INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Fin, @IdBaixa = @Baixa, @Motivo = N'Teste', @SomenteConferir = 1;
        INSERT @r SELECT N'estorno sem conciliação: sem esse bloqueio', N'0',
               (SELECT CAST(CASE WHEN AVISOS LIKE '%"CONCILIADO"%' THEN 1 ELSE 0 END AS NVARCHAR(5)) FROM @e); DELETE @e;
    END;

    -- conta sem banco
    INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Fin, @IdConta = @Cx;
    INSERT @r SELECT N'caixa (sem banco): recusa', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%sem banco%' THEN 1 ELSE 0 END) FROM @a); DELETE @a;

    -- permissão
    DELETE pp FROM SIS.Perfil_Permissao pp
    INNER JOIN SIS.Usuario u ON u.ID_PERFIL = pp.ID_PERFIL AND u.ID_USUARIO = @Fin
    INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = pp.ID_ITEM_ACAO
    INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'BANCO_CONCILIACAO'
    INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR';
    DELETE up FROM SIS.Usuario_Permissao up WHERE up.ID_USUARIO = @Fin;
    INSERT @a EXEC BANCO.BANCO_Conciliacao_Automatica @IdUsuario = @Fin, @IdConta = @Cta;
    INSERT @r SELECT N'sem a ação ALTERAR: recusa', N'0/1',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%permissão%' THEN 1 ELSE 0 END) FROM @a); DELETE @a;
    SET @Lst = CAST(@LK AS NVARCHAR(20));
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'IGNORAR', @Linhas = @Lst, @Motivo = N'Teste';
    INSERT @r SELECT N'sem ALTERAR: ignorar recusado', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(5)) FROM @s); DELETE @s;
END;
ROLLBACK;

INSERT @r SELECT N'parâmetros voltaram ao que eram', CONCAT(@Auto, '/', @Tol, '/', @Atr),
       (SELECT CONCAT(MAX(CASE WHEN CHAVE = 'BANCO_CONCILIA_AUTOMATICA' THEN VALOR END), '/', MAX(CASE WHEN CHAVE = 'BANCO_CONCILIA_DIAS_TOLERANCIA' THEN VALOR END), '/',
                      MAX(CASE WHEN CHAVE = 'BANCO_CONCILIA_ATRASO_DIAS' THEN VALOR END))
        FROM SIS.Parametro WHERE CHAVE IN ('BANCO_CONCILIA_AUTOMATICA', 'BANCO_CONCILIA_DIAS_TOLERANCIA', 'BANCO_CONCILIA_ATRASO_DIAS'));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
DROP TABLE IF EXISTS #rs; DROP TABLE IF EXISTS #ls; DROP TABLE IF EXISTS #ms; DROP TABLE IF EXISTS #ss;
