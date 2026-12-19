/*******************************************************************************
  Teste       : R16 - receitas recebidas no mês (FIN_Receitas_Recebidas_Listar).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0). Roda no LOCAL ou no ensaio, com a tela
                carregada (Carga_FIN_Item). Não muda nada (ROLLBACK no fim).
  Conferência : soma do relatório = soma independente das baixas vivas a
                receber do mês (novembro/2026); linha = parcela + juros.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @t TABLE (ID_EMPRESA INT, EMPRESA NVARCHAR(150), CNPJ VARCHAR(14), REGIME_TRIBUTARIO VARCHAR(20), ID_PESSOA INT, CLIENTE NVARCHAR(150),
                  CPF_CNPJ VARCHAR(14), QTD_PARCELAS INT, QTD_BAIXAS INT, VALOR_PARCELAS DECIMAL(18,2), JUROS_MULTA DECIMAL(18,2), TOTAL DECIMAL(18,2));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 ORDER BY u.ID_USUARIO);
DECLARE @Comum INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'claude');
DECLARE @Erro NVARCHAR(400), @Indep DECIMAL(18,2), @Emp INT, @Baixa BIGINT;

-- 0) Estrutura
INSERT @r SELECT N'procedure; tela FIN_RECEITAS_RECEBIDAS = FIN-0014; parâmetro', N'1|FIN-0014|COMPLETA,SO_CONTABIL',
       CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id = OBJECT_ID(N'FIN.FIN_Receitas_Recebidas_Listar')) AS NVARCHAR(5)) + N'|'
       + ISNULL((SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'FIN_RECEITAS_RECEBIDAS'), N'') + N'|'
       + ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_RECEITAS_INTEGRACOES'), N'');
INSERT @r SELECT N'tela com VER, EXPORTAR, IMPRIMIR e ENVIAR', N'4',
       CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
             WHERE i.CODIGO = 'FIN_RECEITAS_RECEBIDAS' AND a.CODIGO IN ('VER', 'EXPORTAR', 'IMPRIMIR', 'ENVIAR')) AS NVARCHAR(5));

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'FIN_RECEITAS_RECEBIDAS';
UPDATE SIS.Parametro SET VALOR = N'COMPLETA,SO_CONTABIL' WHERE CHAVE = 'FIN_RECEITAS_INTEGRACOES';

-- 1) Novembro/2026, todas as empresas
INSERT @t EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Geral, @Ano = 2026, @Mes = 11;
SELECT @Indep = SUM(b.VALOR_LIQUIDO)
FROM FIN.Baixa b JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
WHERE b.DT_PAGAMENTO >= '20261101' AND b.DT_PAGAMENTO < '20261201' AND l.TIPO = 'R' AND l.PREVISAO = 0 AND l.INTEGRACAO <> 'NENHUMA'
  AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(b.ID_PARCELA) v WHERE v.ID_BAIXA = b.ID_BAIXA);
INSERT @r SELECT N'nov/2026: há linhas', N'S', CASE WHEN (SELECT COUNT(*) FROM @t) > 0 THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'nov/2026: total = soma independente das baixas vivas', CONVERT(NVARCHAR(30), ISNULL(@Indep, 0)), CONVERT(NVARCHAR(30), ISNULL((SELECT SUM(TOTAL) FROM @t), 0));
INSERT @r SELECT N'cada linha: parcelas + juros/multa = total', N'0', CAST((SELECT COUNT(*) FROM @t WHERE VALOR_PARCELAS + JUROS_MULTA <> TOTAL) AS NVARCHAR(10));
INSERT @r SELECT N'uma linha por empresa e cliente', N'0',
       CAST((SELECT COUNT(*) FROM (SELECT ID_EMPRESA, ID_PESSOA FROM @t GROUP BY ID_EMPRESA, ID_PESSOA HAVING COUNT(*) > 1) x) AS NVARCHAR(10));

-- 2) Filtro por empresa
SELECT TOP 1 @Emp = ID_EMPRESA FROM @t GROUP BY ID_EMPRESA ORDER BY SUM(TOTAL) DESC;
DECLARE @TotEmp DECIMAL(18,2) = (SELECT SUM(TOTAL) FROM @t WHERE ID_EMPRESA = @Emp);
DELETE @t;
INSERT @t EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp, @Ano = 2026, @Mes = 11;
INSERT @r SELECT N'filtro por empresa: só ela, mesmo total', N'1|' + CONVERT(NVARCHAR(30), ISNULL(@TotEmp, 0)),
       CAST((SELECT COUNT(DISTINCT ID_EMPRESA) FROM @t) AS NVARCHAR(5)) + N'|' + CONVERT(NVARCHAR(30), ISNULL((SELECT SUM(TOTAL) FROM @t), 0));

-- 3) Baixa estornada sai do relatório
SELECT TOP 1 @Baixa = b.ID_BAIXA FROM FIN.Baixa b JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
WHERE b.DT_PAGAMENTO >= '20261101' AND b.DT_PAGAMENTO < '20261201' AND l.TIPO = 'R' AND l.ID_EMPRESA = @Emp AND l.PREVISAO = 0 AND l.INTEGRACAO <> 'NENHUMA'
  AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(b.ID_PARCELA) v WHERE v.ID_BAIXA = b.ID_BAIXA) ORDER BY b.ID_BAIXA;
DECLARE @VBaixa DECIMAL(18,2) = (SELECT VALOR_LIQUIDO FROM FIN.Baixa WHERE ID_BAIXA = @Baixa);
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, JUROS, MULTA, CORRECAO, DESCONTO, ABATIMENTO, RETENCAO, ID_BAIXA_ESTORNADA, OBSERVACAO)
SELECT ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, -VALOR_PRINCIPAL, -JUROS, -MULTA, -CORRECAO, -DESCONTO, -ABATIMENTO, -RETENCAO, ID_BAIXA, N'teste R16'
FROM FIN.Baixa WHERE ID_BAIXA = @Baixa;
DELETE @t;
INSERT @t EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp, @Ano = 2026, @Mes = 11;
INSERT @r SELECT N'baixa estornada: some do total', CONVERT(NVARCHAR(30), ISNULL(@TotEmp, 0) - ISNULL(@VBaixa, 0)), CONVERT(NVARCHAR(30), ISNULL((SELECT SUM(TOTAL) FROM @t), 0));

-- 4) Validações
BEGIN TRY EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Geral, @Ano = 2026, @Mes = 13; SET @Erro = N'(passou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
INSERT @r SELECT N'mês 13: recusado', N'Mês ou ano inválido.', @Erro;
IF @Comum IS NOT NULL
BEGIN
    BEGIN TRY EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Comum, @Ano = 2026, @Mes = 11; SET @Erro = N'(passou)'; END TRY BEGIN CATCH SET @Erro = ERROR_MESSAGE(); END CATCH;
    INSERT @r SELECT N'sem permissão: recusado', N'S', CASE WHEN @Erro LIKE N'%permissão%' OR @Erro = N'(passou)' AND SIS.fn_SIS_Tem_Permissao(@Comum, 'FIN_RECEITAS_RECEBIDAS', 'VER') = 1 THEN N'S' ELSE @Erro END;
END;
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
