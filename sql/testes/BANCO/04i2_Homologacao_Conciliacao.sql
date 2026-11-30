/*******************************************************************************
  Teste       : 04i2a - conciliação automática: função dos candidatos (valor
                exato, tolerância de data, documento, estornado e fora da
                tolerância não entram, pontos e confiança); motor só com o
                par único dos dois lados (dois movimentos para uma linha e
                duas linhas para um movimento ficam como sugestão); prévia;
                parâmetro desligado; botão "Conciliar automaticamente";
                importação conciliando sozinha; permissão; conta sem banco;
                DENY da rotina interna para a API.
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
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Empresa INT, @Sicredi INT, @Cta INT, @Cx INT, @Arq BIGINT, @L NVARCHAR(MAX);
DECLARE @M1 BIGINT, @M2 BIGINT, @M3 BIGINT, @M4 BIGINT, @M5 BIGINT, @M6 BIGINT, @M8 BIGINT, @M9 BIGINT, @M10 BIGINT, @M11 BIGINT;
DECLARE @LA BIGINT, @LB BIGINT, @LE BIGINT, @LH BIGINT;
DECLARE @Auto NVARCHAR(4000) = (SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_AUTOMATICA');
DECLARE @Tol  NVARCHAR(4000) = (SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_CONCILIA_DIAS_TOLERANCIA');

-- estrutura
INSERT @r SELECT N'função e procedures da conciliação automática', N'3', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.objects
       WHERE object_id IN (OBJECT_ID('BANCO.fn_BANCO_Conciliacao_Candidatos'), OBJECT_ID('BANCO.BANCO_Conciliacao_Auto_Aplicar'),
                           OBJECT_ID('BANCO.BANCO_Conciliacao_Automatica'));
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
           + N'{"fitid":"H","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -6, @Hoje), 23) + N'","valor":-200.00,"documento":"123","historico":"CHEQUE"},'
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
    INSERT @r SELECT N'candidatos: documento 123 = 000123 (M8, 130 pontos)', CONCAT(@M8, '/1/130'),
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
END;
ROLLBACK;

INSERT @r SELECT N'parâmetros voltaram ao que eram', CONCAT(@Auto, '/', @Tol),
       (SELECT CONCAT(MAX(CASE WHEN CHAVE = 'BANCO_CONCILIA_AUTOMATICA' THEN VALOR END), '/', MAX(CASE WHEN CHAVE = 'BANCO_CONCILIA_DIAS_TOLERANCIA' THEN VALOR END))
        FROM SIS.Parametro WHERE CHAVE IN ('BANCO_CONCILIA_AUTOMATICA', 'BANCO_CONCILIA_DIAS_TOLERANCIA'));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
