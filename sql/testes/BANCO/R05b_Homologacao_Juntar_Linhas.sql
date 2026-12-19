/*******************************************************************************
  Teste       : R05 parte 2 (M6) - várias linhas do extrato conciliadas com um
                movimento só (BANCO_Conciliacao_Confirmar v1.2, @LinhasExtras;
                Situacao_Gravar v1.2: desfazer leva o grupo; Listar v1.2).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0). Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @c TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_MOVIMENTOS INT, SOMA DECIMAL(18,2), VALOR_LINHA DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD_LINHAS INT, QTD_MOVIMENTOS INT);
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Empresa INT, @Sicredi INT, @Cta INT, @Arq BIGINT, @L1 BIGINT, @L2 BIGINT, @L3 BIGINT, @L4 BIGINT, @M BIGINT, @Extras NVARCHAR(100);

INSERT @r SELECT N'coluna ID_LINHA_PRINCIPAL', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.columns WHERE object_id = OBJECT_ID('BANCO.Extrato_Linha') AND name = 'ID_LINHA_PRINCIPAL';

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

    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, NUMERO_DV, SALDO_INICIAL, DT_SALDO_INICIAL, CONCILIA)
    VALUES (@Empresa, N'Sicredi Teste R05b', 'CORRENTE', @Sicredi, '9318', '775533', '1', 1000.00, DATEADD(DAY, -20, @Hoje), 1);
    SET @Cta = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256) VALUES (@Cta, N'r05b.ofx', REPLICATE('f', 64));
    SET @Arq = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'R05B-1', DATEADD(DAY, -2, @Hoje), -100.00, N'PAGTO SALARIO A'); SET @L1 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'R05B-2', DATEADD(DAY, -2, @Hoje), -190.00, N'PAGTO SALARIO B'); SET @L2 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO) VALUES (@Arq, @Cta, 'R05B-3', DATEADD(DAY, -2, @Hoje), -300.00, N'PAGTO BOLETO C'); SET @L3 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, HISTORICO, SITUACAO) VALUES (@Arq, @Cta, 'R05B-4', DATEADD(DAY, -2, @Hoje), -50.00, N'IGNORADA', 'IGNORADA'); SET @L4 = SCOPE_IDENTITY();
    -- lote antigo: uma saída só pelo total
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -2, @Hoje), -590.00, 'BAIXA', N'Pagamento de 3 parcelas', N'');
    SET @M = SCOPE_IDENTITY();

    -- sem juntar: soma diferente
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Movimentos = @M, @SomenteConferir = 1;
    INSERT @r SELECT N'uma linha só: soma diferente', N'0/1', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%SOMA_DIFERENTE%' THEN 1 ELSE 0 END) FROM @c); DELETE @c;

    -- juntar linha ignorada: bloqueio
    SET @Extras = CONCAT(@L2, ',', @L4);
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Movimentos = @M, @LinhasExtras = @Extras, @SomenteConferir = 1;
    INSERT @r SELECT N'juntar linha ignorada: LINHA_EXTRA', N'0/1', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN AVISOS LIKE '%LINHA_EXTRA%' THEN 1 ELSE 0 END) FROM @c); DELETE @c;

    -- juntar só uma (falta): soma diferente
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Movimentos = @M, @LinhasExtras = @L2, @SomenteConferir = 1;
    INSERT @r SELECT N'2 de 3 linhas: soma diferente', N'0/-290.00', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', VALOR_LINHA) FROM @c); DELETE @c;

    -- as três: concilia
    SET @Extras = CONCAT(@L2, ',', @L3);
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Movimentos = @M, @LinhasExtras = @Extras;
    INSERT @r SELECT N'3 linhas = 1 movimento: conciliado', N'1/-590.00/3 linhas conciliadas juntas.', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', VALOR_LINHA, '/', MENSAGEM) FROM @c); DELETE @c;
    INSERT @r SELECT N'linhas conciliadas e agrupadas', N'CONCILIADA:-|CONCILIADA:P|CONCILIADA:P',
           (SELECT STRING_AGG(CONCAT(SITUACAO, ':', CASE WHEN ID_LINHA_PRINCIPAL = @L1 THEN 'P' WHEN ID_LINHA_PRINCIPAL IS NULL THEN '-' ELSE '?' END), '|') WITHIN GROUP (ORDER BY ID_EXTRATO_LINHA)
            FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA IN (@L1, @L2, @L3));
    INSERT @r SELECT N'movimento ligado à principal', CONCAT('1/', @L1), (SELECT CONCAT(CAST(CONCILIADO AS INT), '/', ID_EXTRATO_LINHA) FROM BANCO.Movimento WHERE ID_MOVIMENTO = @M);

    -- desfazer pela linha juntada: desfaz o grupo
    INSERT @s EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @Fin, @Acao = 'DESFAZER', @Linhas = @L3, @Motivo = N'Teste R05b';
    INSERT @r SELECT N'desfazer uma: grupo inteiro (3 linhas, 1 movimento)', N'1/3/1', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_LINHAS, '/', QTD_MOVIMENTOS) FROM @s); DELETE @s;
    INSERT @r SELECT N'linhas pendentes e fora do grupo; movimento livre', N'3/0/0',
           CONCAT((SELECT COUNT(*) FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA IN (@L1, @L2, @L3) AND SITUACAO = 'PENDENTE'), '/',
                  (SELECT COUNT(*) FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA IN (@L1, @L2, @L3) AND ID_LINHA_PRINCIPAL IS NOT NULL), '/',
                  (SELECT CAST(CONCILIADO AS INT) FROM BANCO.Movimento WHERE ID_MOVIMENTO = @M));

    -- conciliação comum continua igual
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@Cta, DATEADD(DAY, -2, @Hoje), -100.00, 'BAIXA', N'Salario A', N'');
    DECLARE @M2 BIGINT = SCOPE_IDENTITY();
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Fin, @IdExtratoLinha = @L1, @Movimentos = @M2;
    INSERT @r SELECT N'linha única continua funcionando', N'1/Linha conciliada.', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', MENSAGEM) FROM @c); DELETE @c;
END;
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
