/*******************************************************************************
  Teste       : PF2 - uso real: ficha alterada por outra pessoa no meio, baixa e
                transferência repetidas, datas antes do saldo inicial e cancelar
                lançamento com baixa.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL.
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @c TABLE (CONFLITO BIT, MENSAGEM NVARCHAR(400));
DECLARE @b TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_MOVIMENTO BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @t TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @x TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);
DECLARE @Adm INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'celso');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME()), @Par BIGINT, @Lanc BIGINT, @Conta INT, @Conta2 INT, @Itens NVARCHAR(MAX), @Reg VARCHAR(20), @Id BIGINT, @Dt DATETIME2(0), @Antes DATETIME2(0), @Conf NVARCHAR(200);

BEGIN TRAN;
UPDATE FIN.Mes_Fechado SET FECHADO = 0 WHERE FECHADO = 1;

-- 1. conflito: cada ficha, com a data certa e com uma data antiga
DECLARE c1 CURSOR LOCAL FAST_FORWARD FOR
    SELECT * FROM (SELECT TOP 1 'LANCAMENTO' AS R, ID_LANCAMENTO AS I, ISNULL(DT_ALTERACAO, DT_CRIACAO) AS D FROM FIN.Lancamento ORDER BY ID_LANCAMENTO) a
    UNION ALL SELECT * FROM (SELECT TOP 1 'OCORRENCIA' AS R, ID_OCORRENCIA AS I, ISNULL(DT_ALTERACAO, DT_CRIACAO) AS D FROM FIN.Ocorrencia ORDER BY ID_OCORRENCIA) a
    UNION ALL SELECT * FROM (SELECT TOP 1 'PARCEIRO' AS R, ID_PESSOA AS I, ISNULL(DT_ALTERACAO, DT_CRIACAO) AS D FROM CAD.Pessoa ORDER BY ID_PESSOA) a
    UNION ALL SELECT * FROM (SELECT TOP 1 'EMPRESA' AS R, ID_EMPRESA AS I, ISNULL(DT_ALTERACAO, DT_CRIACAO) AS D FROM CAD.Empresa ORDER BY ID_EMPRESA) a
    UNION ALL SELECT * FROM (SELECT TOP 1 'CENTRO' AS R, ID_CENTRO_CUSTO AS I, ISNULL(DT_ALTERACAO, DT_CRIACAO) AS D FROM CAD.Centro_Custo ORDER BY ID_CENTRO_CUSTO) a
    UNION ALL SELECT * FROM (SELECT TOP 1 'CONTA' AS R, ID_CONTA AS I, ISNULL(DT_ALTERACAO, DT_CRIACAO) AS D FROM BANCO.Conta ORDER BY ID_CONTA) a
    UNION ALL SELECT * FROM (SELECT TOP 1 'PLANO_1' AS R, ID_PLANO_GRUPO AS I, ISNULL(DT_ALTERACAO, DT_CRIACAO) AS D FROM CAD.Plano_Grupo ORDER BY ID_PLANO_GRUPO) a
    UNION ALL SELECT * FROM (SELECT TOP 1 'PLANO_2' AS R, ID_PLANO_SUBGRUPO AS I, ISNULL(DT_ALTERACAO, DT_CRIACAO) AS D FROM CAD.Plano_Subgrupo ORDER BY ID_PLANO_SUBGRUPO) a
    UNION ALL SELECT * FROM (SELECT TOP 1 'PLANO_3' AS R, ID_PLANO_CONTA AS I, ISNULL(DT_ALTERACAO, DT_CRIACAO) AS D FROM CAD.Plano_Conta ORDER BY ID_PLANO_CONTA) a;
OPEN c1; FETCH NEXT FROM c1 INTO @Reg, @Id, @Dt;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @Antes = DATEADD(MINUTE, -1, @Dt); DELETE @c;
    INSERT @c EXEC SIS.SIS_Registro_Conflito_Obter @Reg, @Id, @Dt;
    INSERT @r SELECT N'conflito ' + @Reg + N': mesma data = não', N'0|', CONCAT(CONFLITO, N'|', MENSAGEM) FROM @c; DELETE @c;
    INSERT @c EXEC SIS.SIS_Registro_Conflito_Obter @Reg, @Id, @Antes;
    INSERT @r SELECT N'conflito ' + @Reg + N': mudou depois = sim, com quem e quando', N'1', CASE WHEN CONFLITO = 1 AND MENSAGEM LIKE N'%alterada por %' + FORMAT(@Dt, 'dd/MM/yyyy') + N'%' THEN N'1' ELSE MENSAGEM END FROM @c;
    FETCH NEXT FROM c1 INTO @Reg, @Id, @Dt;
END;
CLOSE c1; DEALLOCATE c1;
DELETE @c;
INSERT @c EXEC SIS.SIS_Registro_Conflito_Obter 'OUTRO', 1, '2000-01-01';
INSERT @r SELECT N'conflito: nome desconhecido não atrapalha', N'0', CONCAT(CONFLITO, N'') FROM @c;

-- 2. baixa parcial repetida e baixa antes do saldo inicial
SELECT TOP 1 @Par = p.ID_PARCELA, @Lanc = l.ID_LANCAMENTO, @Conta = k.ID_CONTA
FROM FIN.Parcela p INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
INNER JOIN BANCO.Conta k ON k.ID_EMPRESA = l.ID_EMPRESA AND k.TIPO = 'CORRENTE' AND k.ATIVO = 1 AND k.DT_EXCLUSAO IS NULL
WHERE l.TIPO = 'P' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0 AND p.SITUACAO = 'ABERTA' AND p.SALDO > 100 AND l.DT_EMISSAO <= @Hoje AND l.ORIGEM = 'MIGRACAO'
ORDER BY p.ID_PARCELA DESC;
IF @Par IS NOT NULL
BEGIN
    UPDATE BANCO.Conta SET SALDO_INICIAL = 0, DT_SALDO_INICIAL = @Hoje WHERE ID_CONTA = @Conta;
    UPDATE FIN.Lancamento_Pendencia SET SITUACAO = 'RESOLVIDA' WHERE ID_LANCAMENTO = @Lanc AND SITUACAO = 'ABERTA';
    SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @Par) + N',"principal":10}]';
    INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Adm, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'PIX', @Itens = @Itens, @SomenteConferir = 1;
    INSERT @r SELECT N'baixa: a primeira não avisa', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM @b WHERE AVISOS LIKE N'%BAIXA_REPETIDA%' OR AVISOS LIKE N'%BAIXA_ANTES_SALDO%'; DELETE @b;
    INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Adm, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'PIX', @Itens = @Itens, @Motivo = N'Teste PF2';
    INSERT @r SELECT N'baixa: a primeira grava', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @b; DELETE @b;
    INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Adm, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'PIX', @Itens = @Itens, @Motivo = N'Teste PF2';
    INSERT @r SELECT N'baixa: a repetida para e pergunta', N'0|1|1', CONCAT(SUCESSO, N'|', PENDENTE, N'|', CASE WHEN AVISOS LIKE N'%BAIXA_REPETIDA%' THEN 1 ELSE 0 END) FROM @b; DELETE @b;
    INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Adm, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'PIX', @Itens = @Itens, @Motivo = N'Teste PF2', @AvisosConfirmados = N'BAIXA_REPETIDA';
    INSERT @r SELECT N'baixa: confirmada, grava a segunda', N'1', CONCAT(SUCESSO, N'') FROM @b; DELETE @b;
    UPDATE BANCO.Conta SET DT_SALDO_INICIAL = DATEADD(DAY, 1, @Hoje) WHERE ID_CONTA = @Conta;
    INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Adm, @DtPagamento = @Hoje, @IdConta = @Conta, @Forma = 'PIX', @Itens = @Itens, @SomenteConferir = 1;
    INSERT @r SELECT N'baixa: antes do saldo inicial avisa', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM @b WHERE AVISOS LIKE N'%BAIXA_ANTES_SALDO%'; DELETE @b;
    INSERT @x EXEC FIN.FIN_Lancamento_Cancelar @IdUsuario = @Adm, @IdLancamento = @Lanc, @Motivo = N'Teste PF2';
    INSERT @r SELECT N'cancelar com baixa: recusa', N'0', CONCAT(SUCESSO, N'') FROM @x; DELETE @x;
END;

-- 3. transferência repetida e antes do saldo inicial
SELECT TOP 1 @Conta = a.ID_CONTA, @Conta2 = d.ID_CONTA FROM BANCO.Conta a INNER JOIN BANCO.Conta d ON d.ID_EMPRESA = a.ID_EMPRESA AND d.ID_CONTA <> a.ID_CONTA AND d.TIPO = 'CAIXA' AND d.ATIVO = 1 AND d.DT_EXCLUSAO IS NULL
WHERE a.TIPO = 'CORRENTE' AND a.ATIVO = 1 AND a.DT_EXCLUSAO IS NULL
  AND BANCO.fn_BANCO_Caixa_Recusa(a.ID_CONTA, @Hoje) = N'' AND BANCO.fn_BANCO_Caixa_Recusa(d.ID_CONTA, @Hoje) = N'' ORDER BY a.ID_CONTA;
IF @Conta2 IS NOT NULL
BEGIN
    UPDATE BANCO.Conta SET SALDO_INICIAL = 1000, DT_SALDO_INICIAL = @Hoje WHERE ID_CONTA IN (@Conta, @Conta2);
    INSERT @t EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @Adm, @DtTransferencia = @Hoje, @IdContaOrigem = @Conta, @IdContaDestino = @Conta2, @Valor = 7.77;
    INSERT @r SELECT N'transferência: a primeira grava', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @t; DELETE @t;
    INSERT @t EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @Adm, @DtTransferencia = @Hoje, @IdContaOrigem = @Conta, @IdContaDestino = @Conta2, @Valor = 7.77;
    INSERT @r SELECT N'transferência: a repetida para e pergunta', N'0|1|1', CONCAT(SUCESSO, N'|', PENDENTE, N'|', CASE WHEN AVISOS LIKE N'%TRANSF_REPETIDA%' THEN 1 ELSE 0 END) FROM @t; DELETE @t;
    UPDATE BANCO.Conta SET DT_SALDO_INICIAL = DATEADD(DAY, 1, @Hoje) WHERE ID_CONTA = @Conta2;
    INSERT @t EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @Adm, @DtTransferencia = @Hoje, @IdContaOrigem = @Conta, @IdContaDestino = @Conta2, @Valor = 8.88, @SomenteConferir = 1;
    INSERT @r SELECT N'transferência: antes do saldo inicial de uma conta avisa', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM @t WHERE AVISOS LIKE N'%TRANSF_ANTES_SALDO%'; DELETE @t;
END;
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TESTES, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
GO
