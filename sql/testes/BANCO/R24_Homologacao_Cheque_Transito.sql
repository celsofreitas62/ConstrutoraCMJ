/*******************************************************************************
  Teste       : R24 - cheque em trânsito (BANCO_Movimento_Transito_Gravar, saldo,
                extrato, conciliação, estorno, correção do saldo inicial).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(140), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, VALOR DECIMAL(18,2), HOJE_ANTES DECIMAL(18,2), HOJE_DEPOIS DECIMAL(18,2), AVISO NVARCHAR(400));
DECLARE @p TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, SALDO_ANTES DECIMAL(18,2), DATA_ANTES VARCHAR(10), SALDO_DEPOIS DECIMAL(18,2), DATA_DEPOIS VARCHAR(10),
                  HOJE_ANTES DECIMAL(18,2), HOJE_DEPOIS DECIMAL(18,2), QTD_ENTRAM INT, QTD_SAEM INT);
DECLARE @c TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_MOVIMENTOS INT, SOMA DECIMAL(18,2), VALOR_LINHA DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @e TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_BAIXAS INT, VALOR DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @x TABLE (N INT IDENTITY(1,1), DT_MOVIMENTO DATE, ID_MOVIMENTO BIGINT, TIPO VARCHAR(15), HISTORICO NVARCHAR(200), DOCUMENTO NVARCHAR(40), VALOR DECIMAL(18,2),
                  ENTRADA DECIMAL(18,2), SAIDA DECIMAL(18,2), SALDO_ACUMULADO DECIMAL(18,2), CONTA_SALDO BIT, SITUACAO VARCHAR(10), CONCILIADO BIT,
                  ID_TRANSFERENCIA BIGINT, ID_LOTE BIGINT, USUARIO_CRIACAO NVARCHAR(100), ID_LANCAMENTO BIGINT, LANCAMENTO_TIPO CHAR(1), PESSOA NVARCHAR(150),
                  QTD_BAIXAS INT, OUTRA_CONTA NVARCHAR(60), SALDO_ANTERIOR DECIMAL(18,2), TOTAL_ENTRADAS DECIMAL(18,2), TOTAL_SAIDAS DECIMAL(18,2), SALDO_FINAL DECIMAL(18,2),
                  EM_TRANSITO BIT, PODE_TRANSITO BIT);
DECLARE @Adm INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u INNER JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                    WHERE p.NIVEL_ADMIN >= 1 AND p.ATIVO = 1 AND u.ATIVO = 1 AND u.BLOQUEADO = 0 AND u.INTERNO = 0 ORDER BY p.NIVEL_ADMIN DESC, u.ID_USUARIO);
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @Ini DATE = DATEADD(DAY, -20, @Hoje), @Chq DATE = DATEADD(DAY, -22, @Hoje), @Ant DATE = DATEADD(DAY, -23, @Hoje), @D25 DATE = DATEADD(DAY, -25, @Hoje),
        @D19 DATE = DATEADD(DAY, -19, @Hoje), @D21 DATE = DATEADD(DAY, -21, @Hoje), @Desc DATE = DATEADD(DAY, -2, @Hoje), @Mes DATE = DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1);
DECLARE @E1 INT, @B INT, @C1 INT, @Cx INT, @Forn INT, @L BIGINT, @P1 BIGINT, @M BIGINT, @M2 BIGINT, @MN BIGINT, @MX BIGINT, @Bx BIGINT, @Arq BIGINT, @Lin BIGINT, @Erros INT, @Movs NVARCHAR(50);

SET @Erros = (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%Transito%');
BEGIN TRAN;
SET @E1 = (SELECT TOP 1 ID_EMPRESA FROM CAD.Empresa WHERE ATIVO = 1 ORDER BY ID_EMPRESA);
SET @B  = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
IF @E1 IS NULL OR @B IS NULL OR @Adm IS NULL OR @Fin IS NULL
    INSERT @r SELECT N'pré-requisitos (empresa, Sicredi, administrador, usuário de teste)', N'OK', N'faltando';
ELSE
BEGIN
    UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('BANCO', 'FIN', 'CAD') AND HABILITADO = 0;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('BANCO_CONTA', 'BANCO_EXTRATO', 'BANCO_CONCILIACAO', 'FIN_PAGAR') AND HABILITADO = 0;
    UPDATE FIN.Mes_Fechado SET FECHADO = 0 WHERE ID_EMPRESA = @E1 AND FECHADO = 1;
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, AGENCIA, NUMERO, CONCILIA, SALDO_INICIAL, DT_SALDO_INICIAL)
    VALUES (@E1, N'Sicredi R24', 'CORRENTE', @B, '9999', '240024', 1, 1000, @Ini); SET @C1 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, SALDO_INICIAL, DT_SALDO_INICIAL) VALUES (@E1, N'Caixa R24', 'CAIXA', 0, @Ini); SET @Cx = SCOPE_IDENTITY();
    INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, FORNECEDOR, ATIVO) VALUES ('F', N'Funcionário R24', 1, 1); SET @Forn = SCOPE_IDENTITY();
    INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL) VALUES ('P', @E1, @Forn, @Chq, DATEFROMPARTS(YEAR(@Chq), MONTH(@Chq), 1), 300); SET @L = SCOPE_IDENTITY();
    INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 1, @Chq, 300); SET @P1 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO) VALUES (@C1, @Chq, -300, 'BAIXA', N'Cheque R24', N'Cheque 469'); SET @M = SCOPE_IDENTITY();
    INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, ID_MOVIMENTO, COMPENSADO) VALUES (@P1, @Chq, @C1, 'CHEQUE', 300, @M, 0); SET @Bx = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO) VALUES (@C1, @Ant, -50, 'BAIXA', N'Outra saída antiga'); SET @M2 = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO) VALUES (@C1, @D19, -10, 'BAIXA', N'Depois do saldo'); SET @MN = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO) VALUES (@Cx, @Chq, -5, 'BAIXA', N'Caixa'); SET @MX = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256) VALUES (@C1, N'r24.ofx', REPLICATE('r', 64)); SET @Arq = SCOPE_IDENTITY();
    INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, DT_LANCAMENTO, VALOR, HISTORICO, DOCUMENTO, SITUACAO, FITID)
    VALUES (@Arq, @C1, @Desc, -300, N'Saque em dinheiro cheque', N'ANI000469', 'PENDENTE', N'R24-1'); SET @Lin = SCOPE_IDENTITY();
    SET @Movs = CONVERT(NVARCHAR(50), @M);

    -- antes de marcar
    INSERT @r SELECT N'antes: o cheque é só histórico', N'990.00', CONVERT(NVARCHAR(20), SALDO) FROM BANCO.fn_BANCO_Conta_Saldo(@C1, @Hoje);
    INSERT @r SELECT N'antes: sem par na conciliação', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@C1, 3);

    -- recusas
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Fin, @M, 1, N'Teste R24', 0;
    INSERT @r SELECT N'usuário comum: recusa', N'0/Você não tem permissão para marcar cheque em trânsito.', CONCAT(CAST(SUCESSO AS INT), '/', MENSAGEM) FROM @s; DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @MN, 1, N'Teste R24', 0;
    INSERT @r SELECT N'movimento que já conta no saldo: recusa', N'0/S', CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%já conta no saldo%' THEN N'S' ELSE MENSAGEM END) FROM @s; DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @MX, 1, N'Teste R24', 0;
    INSERT @r SELECT N'conta caixa: recusa', N'0/S', CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%não tem banco%' THEN N'S' ELSE MENSAGEM END) FROM @s; DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @M, 1, N'abc', 0;
    INSERT @r SELECT N'sem motivo: recusa', N'0/S', CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'Informe o motivo%' THEN N'S' ELSE MENSAGEM END) FROM @s; DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @M, 0, N'Teste R24', 0;
    INSERT @r SELECT N'tirar o que não está em trânsito: recusa', N'0', CONVERT(NVARCHAR(1), CAST(SUCESSO AS INT)) FROM @s; DELETE @s;
    UPDATE FIN.Mes_Fechado SET FECHADO = 1 WHERE ID_EMPRESA = @E1 AND MES = @Mes;
    IF @@ROWCOUNT = 0 INSERT INTO FIN.Mes_Fechado (ID_EMPRESA, MES) VALUES (@E1, @Mes);
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @M, 1, NULL, 1;
    INSERT @r SELECT N'mês fechado depois do saldo inicial: recusa já na prévia', N'0/S', CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'O mês % está fechado%' THEN N'S' ELSE MENSAGEM END) FROM @s; DELETE @s;
    UPDATE FIN.Mes_Fechado SET FECHADO = 0 WHERE ID_EMPRESA = @E1 AND MES = @Mes;

    -- prévia
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @M, 1, NULL, 1;
    INSERT @r SELECT N'prévia: saldo antes e depois, sem aviso, nada gravado', N'1/990.00/690.00//0',
           CONCAT(CAST(SUCESSO AS INT), '/', HOJE_ANTES, '/', HOJE_DEPOIS, '/', AVISO, '/', (SELECT CAST(EM_TRANSITO AS INT) FROM BANCO.Movimento WHERE ID_MOVIMENTO = @M)) FROM @s; DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @M2, 1, NULL, 1;
    INSERT @r SELECT N'prévia de pagamento sem a forma cheque: avisa', N'S', CASE WHEN AVISO <> N'' THEN N'S' ELSE N'N' END FROM @s; DELETE @s;

    -- gravação
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @M, 1, N'Cheque 469 não descontado', 0;
    INSERT @r SELECT N'marcar: saldo igual ao da prévia; data não muda', CONCAT(N'1/690.00/690.00/', @Chq),
           CONCAT(CAST(s.SUCESSO AS INT), '/', s.HOJE_DEPOIS, '/', f.SALDO, '/', m.DT_MOVIMENTO) FROM @s s CROSS JOIN BANCO.fn_BANCO_Conta_Saldo(@C1, @Hoje) f INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = @M; DELETE @s;
    INSERT @r SELECT N'motivo e auditoria registrados', N'1/1', CONCAT((SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'BANCO.Movimento' AND ID_REGISTRO = @M AND CODIGO_REGRA = 'CHEQUE_TRANSITO'), '/',
           (SELECT COUNT(*) FROM SIS.Auditoria WHERE TABELA = N'BANCO.Movimento' AND ID_REGISTRO = @M AND CAMPO = N'EM_TRANSITO' AND OPERACAO = 'A'));
    INSERT @r SELECT N'no dia do saldo inicial já conta', N'700.00', CONVERT(NVARCHAR(20), SALDO) FROM BANCO.fn_BANCO_Conta_Saldo(@C1, @Ini);

    -- extrato
    INSERT @x EXEC BANCO.BANCO_Extrato_Listar @IdUsuario = @Adm, @IdConta = @C1, @DtDe = @D25, @DtAte = @Hoje;
    INSERT @r SELECT N'extrato: depois do saldo inicial, 700,00; final 690,00; pode tirar', N'S/700.00/690.00/1/1',
           CONCAT(CASE WHEN x.N = i.N + 1 THEN 'S' ELSE 'N' END, '/', x.SALDO_ACUMULADO, '/', x.SALDO_FINAL, '/', CAST(x.EM_TRANSITO AS INT), '/', CAST(x.PODE_TRANSITO AS INT))
           FROM @x x INNER JOIN @x i ON i.TIPO = 'SALDO_INICIAL' WHERE x.ID_MOVIMENTO = @M;
    INSERT @r SELECT N'extrato: a outra saída antiga continua histórico', N'0/0/1', CONCAT(CAST(CONTA_SALDO AS INT), '/', CAST(EM_TRANSITO AS INT), '/', CAST(PODE_TRANSITO AS INT)) FROM @x WHERE ID_MOVIMENTO = @M2; DELETE @x;
    INSERT @x EXEC BANCO.BANCO_Extrato_Listar @IdUsuario = @Adm, @IdConta = @C1, @DtDe = @Ini, @DtAte = @Hoje;
    INSERT @r SELECT N'extrato a partir do saldo inicial: o cheque aparece', N'1/690.00', CONCAT(COUNT(CASE WHEN ID_MOVIMENTO = @M THEN 1 END), '/', MAX(SALDO_FINAL)) FROM @x; DELETE @x;
    INSERT @x EXEC BANCO.BANCO_Extrato_Listar @IdUsuario = @Adm, @IdConta = @C1, @DtDe = @D19, @DtAte = @Hoje;
    INSERT @r SELECT N'extrato depois do saldo inicial: só no saldo anterior', N'0/700.00/690.00', CONCAT(COUNT(CASE WHEN ID_MOVIMENTO = @M THEN 1 END), '/', MAX(SALDO_ANTERIOR), '/', MAX(SALDO_FINAL)) FROM @x; DELETE @x;
    INSERT @x EXEC BANCO.BANCO_Extrato_Listar @IdUsuario = @Adm, @IdConta = @C1, @DtDe = @D25, @DtAte = @D21;
    INSERT @r SELECT N'extrato só de antes do saldo inicial: sem saldo', N'1/0.00', CONCAT(COUNT(CASE WHEN ID_MOVIMENTO = @M AND CONTA_SALDO = 0 THEN 1 END), '/', MAX(SALDO_FINAL)) FROM @x; DELETE @x;

    -- correção do saldo inicial conta o cheque
    INSERT @p EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C1, 1100, @Ini, NULL, 1;
    INSERT @r SELECT N'prévia do saldo inicial conta o cheque', N'690.00/790.00/0/0', CONCAT(HOJE_ANTES, '/', HOJE_DEPOIS, '/', QTD_ENTRAM, '/', QTD_SAEM) FROM @p; DELETE @p;

    -- conciliação: 20 dias depois, pelo número do cheque
    INSERT @r SELECT N'conciliação: par pelo número do cheque, confiança alta', N'1/ALTA', CONCAT(COUNT(*), '/', MAX(CONFIANCA)) FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@C1, 3) WHERE ID_MOVIMENTO = @M AND ID_EXTRATO_LINHA = @Lin;
    INSERT @c EXEC BANCO.BANCO_Conciliacao_Confirmar @IdUsuario = @Adm, @IdExtratoLinha = @Lin, @Movimentos = @Movs, @SomenteConferir = 0;
    INSERT @r SELECT N'conciliar sem aviso de data', N'1/[]', CONCAT(CAST(SUCESSO AS INT), '/', AVISOS) FROM @c; DELETE @c;
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @M, 0, N'Teste R24', 0;
    INSERT @r SELECT N'conciliado não sai do trânsito', N'0/S', CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%já foi conciliado%' THEN N'S' ELSE MENSAGEM END) FROM @s; DELETE @s;
    UPDATE BANCO.Movimento SET CONCILIADO = 0, ID_EXTRATO_LINHA = NULL WHERE ID_MOVIMENTO = @M;
    UPDATE BANCO.Extrato_Linha SET SITUACAO = 'PENDENTE' WHERE ID_EXTRATO_LINHA = @Lin;

    -- tirar e marcar de novo
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @M, 0, N'Marcado por engano', 0;
    INSERT @r SELECT N'tirar do trânsito: volta ao saldo de antes', N'1/990.00', CONCAT(CAST(s.SUCESSO AS INT), '/', f.SALDO) FROM @s s CROSS JOIN BANCO.fn_BANCO_Conta_Saldo(@C1, @Hoje) f; DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Movimento_Transito_Gravar @Adm, @M, 1, N'Cheque 469 não descontado', 0; DELETE @s;

    -- estorno do cheque em trânsito: some do saldo
    INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Adm, @IdBaixa = @Bx, @Motivo = N'Cheque devolvido R24';
    INSERT @r SELECT N'estorno do cheque em trânsito: o saldo volta', N'1/990.00', CONCAT(CAST(e.SUCESSO AS INT), '/', f.SALDO) FROM @e e CROSS JOIN BANCO.fn_BANCO_Conta_Saldo(@C1, @Hoje) f;

    INSERT @r SELECT N'sem erro registrado', N'0', CONVERT(NVARCHAR(5), (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%Transito%') - @Erros);
END;
IF @@TRANCOUNT > 0 ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
