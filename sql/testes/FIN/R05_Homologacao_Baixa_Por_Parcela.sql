/*******************************************************************************
  Teste       : R05 parte 1 (M5) - baixa de várias parcelas com uma saída do
                banco por parcela (FIN_Baixa_Gravar v1.2) e estorno de uma só
                (FIN_Baixa_Estornar v1.3: a tarifa do lote sai com a última).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0). Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @b TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_MOVIMENTO BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @e TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_BAIXAS INT, VALOR DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Empresa INT, @Conta INT, @Forn INT, @LP BIGINT, @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @Lote BIGINT, @B1 BIGINT, @B2 BIGINT, @B3 BIGINT, @Itens NVARCHAR(MAX);

INSERT @r SELECT N'parâmetros criados (S / CHEQUE)', N'S|CHEQUE',
       ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_BAIXA_MOVIMENTO_POR_PARCELA'), N'-') + N'|'
       + ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS'), N'-');

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN') AND HABILITADO = 0;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER') AND HABILITADO = 0;
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_BAIXA_MOVIMENTO_POR_PARCELA';
UPDATE SIS.Parametro SET VALOR = N'CHEQUE' WHERE CHAVE = 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS';
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_BAIXA_CALCULA_PAGAR';
DELETE up FROM SIS.Usuario_Permissao up WHERE up.ID_USUARIO = @Fin;
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
SELECT u.ID_PERFIL, ia.ID_ITEM_ACAO
FROM SIS.Usuario u CROSS JOIN SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
WHERE u.ID_USUARIO = @Fin AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao pp WHERE pp.ID_PERFIL = u.ID_PERFIL AND pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO);

SET @Empresa = (SELECT TOP 1 e.ID_EMPRESA FROM CAD.Empresa e WHERE e.ATIVO = 1 ORDER BY e.ID_EMPRESA);
IF @Empresa IS NOT NULL AND @Fin IS NOT NULL
BEGIN
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO) VALUES (@Empresa, N'Caixa Teste R05', 'CAIXA');
    SET @Conta = SCOPE_IDENTITY();
    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, FORNECEDOR, ATIVO) VALUES ('J', N'Fornecedor Teste R05', 1, 1);
    SET @Forn = SCOPE_IDENTITY();
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO)
    VALUES ('P', @Empresa, @Forn, DATEADD(DAY, -20, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -20, @Hoje)), MONTH(DATEADD(DAY, -20, @Hoje)), 1), 600.00, N'Teste R05', N'NF 505');
    SET @LP = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 1, 3, @Hoje, 100.00); SET @P1 = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 2, 3, @Hoje, 200.00); SET @P2 = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 3, 3, @Hoje, 300.00); SET @P3 = SCOPE_IDENTITY();

    -- 1) lote de 3 por TED com tarifa: 3 saídas + 1 tarifa
    SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @P1) + N',"principal":100,"tarifa":1.5},{"idParcela":' + CONVERT(NVARCHAR(20), @P2)
               + N',"principal":200,"desconto":10},{"idParcela":' + CONVERT(NVARCHAR(20), @P3) + N',"principal":300}]';
    INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Fin, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'TED', @Itens = @Itens,
         @AvisosConfirmados = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO';
    SELECT @Lote = ID_LOTE FROM @b;
    INSERT @r SELECT N'lote gravado', N'1', ISNULL((SELECT CAST(SUCESSO AS NVARCHAR(1)) + MENSAGEM FROM @b WHERE SUCESSO = 0), N'1'); DELETE @b;
    INSERT @r SELECT N'uma saída por parcela (valores)', N'-100.00|-190.00|-300.00',
           ISNULL((SELECT STRING_AGG(CONVERT(NVARCHAR(20), m.VALOR), '|') WITHIN GROUP (ORDER BY m.ID_MOVIMENTO) FROM BANCO.Movimento m WHERE m.ID_LOTE = @Lote AND m.TIPO = 'BAIXA'), N'-');
    INSERT @r SELECT N'cada baixa no seu movimento', N'3', CAST((SELECT COUNT(DISTINCT b.ID_MOVIMENTO) FROM FIN.Baixa b WHERE b.ID_LOTE = @Lote) AS NVARCHAR(5));
    INSERT @r SELECT N'tarifa num movimento só', N'1/-1.50',
           (SELECT CONCAT(COUNT(*), '/', SUM(m.VALOR)) FROM BANCO.Movimento m WHERE m.ID_LOTE = @Lote AND m.TIPO = 'TARIFA');
    INSERT @r SELECT N'histórico com fornecedor e parcela', N'S',
           CASE WHEN (SELECT TOP 1 m.HISTORICO FROM BANCO.Movimento m WHERE m.ID_LOTE = @Lote AND m.TIPO = 'BAIXA' ORDER BY m.ID_MOVIMENTO) LIKE N'Pagamento - Fornecedor Teste R05 - parc. 1/3%' THEN N'S' ELSE N'N' END;

    SELECT @B1 = MAX(CASE WHEN ID_PARCELA = @P1 THEN ID_BAIXA END), @B2 = MAX(CASE WHEN ID_PARCELA = @P2 THEN ID_BAIXA END), @B3 = MAX(CASE WHEN ID_PARCELA = @P3 THEN ID_BAIXA END)
    FROM FIN.Baixa WHERE ID_LOTE = @Lote;

    -- 2) estorno de uma: só ela; tarifa fica até a última
    INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Fin, @IdBaixa = @B2, @Motivo = N'Teste R05 estorno de uma';
    INSERT @r SELECT N'estorno de uma baixa: só ela', N'1/1/190.00', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', QTD_BAIXAS, '/', VALOR) FROM @e); DELETE @e;
    INSERT @r SELECT N'as outras continuam pagas; tarifa ativa', N'0.00/PAGA|200.00/ABERTA|0.00/PAGA|ATIVO',
           (SELECT STRING_AGG(CONCAT(SALDO, '/', SITUACAO), '|') WITHIN GROUP (ORDER BY NUMERO) FROM FIN.Parcela WHERE ID_LANCAMENTO = @LP) + N'|'
           + (SELECT TOP 1 m.SITUACAO FROM BANCO.Movimento m WHERE m.ID_LOTE = @Lote AND m.TIPO = 'TARIFA');
    INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Fin, @IdBaixa = @B1, @Motivo = N'Teste R05 estorno de outra';
    DELETE @e;
    INSERT @r SELECT N'tarifa ainda ativa com uma baixa viva', N'ATIVO', (SELECT TOP 1 m.SITUACAO FROM BANCO.Movimento m WHERE m.ID_LOTE = @Lote AND m.TIPO = 'TARIFA');
    INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Fin, @IdBaixa = @B3, @Motivo = N'Teste R05 estorno da ultima';
    DELETE @e;
    INSERT @r SELECT N'última baixa: tarifa estornada; saldo da conta zero', N'ESTORNADO|0.00',
           (SELECT TOP 1 m.SITUACAO FROM BANCO.Movimento m WHERE m.ID_LOTE = @Lote AND m.TIPO = 'TARIFA') + N'|'
           + CONVERT(NVARCHAR(20), (SELECT ISNULL(SUM(m.VALOR), 0) FROM BANCO.Movimento m WHERE m.ID_CONTA = @Conta));

    -- 3) cheque: um movimento só pelo total
    SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @P1) + N',"principal":100},{"idParcela":' + CONVERT(NVARCHAR(20), @P3) + N',"principal":300}]';
    INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Fin, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'CHEQUE', @Itens = @Itens,
         @AvisosConfirmados = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO';
    SELECT @Lote = ID_LOTE FROM @b; DELETE @b;
    INSERT @r SELECT N'cheque: um movimento só pelo total', N'1/-400.00',
           (SELECT CONCAT(COUNT(*), '/', SUM(m.VALOR)) FROM BANCO.Movimento m WHERE m.ID_LOTE = @Lote AND m.TIPO = 'BAIXA');

    -- 4) parâmetro N: volta ao movimento único
    UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_BAIXA_MOVIMENTO_POR_PARCELA';
    SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @P2) + N',"principal":100},{"idParcela":' + CONVERT(NVARCHAR(20), @P2) + N',"principal":1}]';
    SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @P2) + N',"principal":200}]';
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 4, 4, @Hoje, 50.00);
    SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @P2) + N',"principal":200},{"idParcela":' + CONVERT(NVARCHAR(20), SCOPE_IDENTITY()) + N',"principal":50}]';
    INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Fin, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'PIX', @Itens = @Itens,
         @AvisosConfirmados = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO';
    SELECT @Lote = ID_LOTE FROM @b; DELETE @b;
    INSERT @r SELECT N'parâmetro N: um movimento só', N'1/-250.00',
           (SELECT CONCAT(COUNT(*), '/', SUM(m.VALOR)) FROM BANCO.Movimento m WHERE m.ID_LOTE = @Lote AND m.TIPO = 'BAIXA');
END;
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
