/*******************************************************************************
  Teste       : R11 - importação do OFX com a conta de aplicação de mesmo
                número da corrente (BANCO_Extrato_Importar v1.3,
                BANCO_OFX_PREFERE_CORRENTE).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0). Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(100), OBTIDO NVARCHAR(100));
DECLARE @i TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_CONTA INT, CONTA_DESCRICAO NVARCHAR(60), QTD_LINHAS INT, QTD_NOVAS INT,
                  QTD_REPETIDAS INT, QTD_ANTES_SALDO INT, SALDO_BANCO DECIMAL(18,2), DT_SALDO DATE, SALDO_SISTEMA DECIMAL(18,2), PENDENTE BIT,
                  AVISOS NVARCHAR(MAX), CONTAS NVARCHAR(MAX), QTD_CONCILIADAS INT, QTD_SUGESTOES INT, QTD_SEM_PAR INT);
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @L NVARCHAR(MAX) = N'[{"fitid":"R11","data":"' + CONVERT(VARCHAR(10), DATEADD(DAY, -2, @Hoje), 23) + N'","valor":10.00,"historico":"X"}]';
DECLARE @H VARCHAR(64) = REPLICATE('e', 64);
DECLARE @Empresa INT, @Sicredi INT, @Corr INT, @Apl INT;

INSERT @r SELECT N'parâmetro BANCO_OFX_PREFERE_CORRENTE criado com S', N'S', ISNULL((SELECT TOP 1 VALOR FROM SIS.Parametro WHERE CHAVE = 'BANCO_OFX_PREFERE_CORRENTE'), N'(falta)');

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
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'BANCO_OFX_PREFERE_CORRENTE';

    -- aplicação cadastrada primeiro, com o mesmo número da corrente (caso da Renata)
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, CONCILIA)
    VALUES (@Empresa, N'Aplicação Teste R11', 'APLICACAO', @Sicredi, '9311', '884411', '2', 0);
    SET @Apl = SCOPE_IDENTITY();
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, CONCILIA)
    VALUES (@Empresa, N'Corrente Teste R11', 'CORRENTE', @Sicredi, '9311', '884411', '2', 1);
    SET @Corr = SCOPE_IDENTITY();

    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'r11.ofx', @Hash = @H, @BancoOfx = '0748', @AgenciaOfx = '9311',
         @ContaOfx = '884411-2', @Linhas = @L, @SomenteConferir = 1;
    INSERT @r SELECT N'sem escolher: fica com a corrente, sem bloqueio', CONCAT('1/', @Corr, '/0'),
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', ID_CONTA, '/', CASE WHEN AVISOS LIKE '%CONTA_AMBIGUA%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;

    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'r11.ofx', @Hash = @H, @BancoOfx = '0748', @AgenciaOfx = '9311',
         @ContaOfx = '884411-2', @Linhas = @L, @IdConta = @Apl, @SomenteConferir = 1;
    INSERT @r SELECT N'aplicação escolhida: aviso CONTA_PREFERIDA', CONCAT(@Apl, '/1'),
           (SELECT CONCAT(ID_CONTA, '/', CASE WHEN AVISOS LIKE '%CONTA_PREFERIDA%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;

    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'r11.ofx', @Hash = @H, @BancoOfx = '0748', @AgenciaOfx = '9311',
         @ContaOfx = '884411-2', @Linhas = @L, @IdConta = @Corr, @SomenteConferir = 1;
    INSERT @r SELECT N'corrente escolhida: sem aviso', N'1/0',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%CONTA_PREFERIDA%' THEN 1 ELSE 0 END) FROM @i); DELETE @i;

    -- as duas conciliam: corrente vence a aplicação
    UPDATE BANCO.Conta SET CONCILIA = 1 WHERE ID_CONTA = @Apl;
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'r11.ofx', @Hash = @H, @BancoOfx = '0748', @AgenciaOfx = '9311',
         @ContaOfx = '884411-2', @Linhas = @L, @SomenteConferir = 1;
    INSERT @r SELECT N'as duas conciliam: fica com a corrente', CAST(@Corr AS NVARCHAR(10)), (SELECT CAST(ID_CONTA AS NVARCHAR(10)) FROM @i); DELETE @i;

    -- parâmetro N: volta a pedir a conta
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'BANCO_OFX_PREFERE_CORRENTE';
    INSERT @i EXEC BANCO.BANCO_Extrato_Importar @IdUsuario = @Fin, @NomeArquivo = N'r11.ofx', @Hash = @H, @BancoOfx = '0748', @AgenciaOfx = '9311',
         @ContaOfx = '884411-2', @Linhas = @L, @SomenteConferir = 1;
    INSERT @r SELECT N'parâmetro N: bloqueia e pede a conta (2 candidatas)', N'0/1/2',
           (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%CONTA_AMBIGUA%' THEN 1 ELSE 0 END, '/', (SELECT COUNT(*) FROM OPENJSON(CONTAS))) FROM @i); DELETE @i;
END;
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
