/*******************************************************************************
  Teste       : R18 - contrapartida do livro caixa só pela conta padrão da
                empresa do lançamento (fn_FIN_Livro_Linhas v1.4).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0). Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(100), OBTIDO NVARCHAR(100));
BEGIN TRAN;
-- liga as linhas automáticas desde 2020 para haver contrapartidas a conferir
UPDATE SIS.Parametro SET VALOR = N'2020-01-01' WHERE CHAVE = 'FIN_LIVRO_AUTO_DESDE';
UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'FIN_LIVRO_MIGRADO_ATE';
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO';
DECLARE @SoPadrao INT, @ForaPadrao INT, @Todas INT;
SELECT @SoPadrao = COUNT(*),
       @ForaPadrao = SUM(CASE WHEN x.ID_CONTA <> ISNULL(e.ID_CONTA_BANCARIA_PADRAO, -1) THEN 1 ELSE 0 END)
FROM FIN.fn_FIN_Livro_Linhas(NULL, '20991231', 'INTEGRADOS', N'Caixa contábil', 0, 1) x
INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = x.ID_LANCAMENTO
INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = l.ID_EMPRESA
WHERE x.ORIGEM = 'CONTRAPARTIDA';
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO';
SELECT @Todas = COUNT(*) FROM FIN.fn_FIN_Livro_Linhas(NULL, '20991231', 'INTEGRADOS', N'Caixa contábil', 0, 1) x WHERE x.ORIGEM = 'CONTRAPARTIDA';
INSERT @r SELECT N'parâmetro S: nenhuma contrapartida por conta que não é a padrão', N'0', CONVERT(NVARCHAR(10), ISNULL(@ForaPadrao, 0));
INSERT @r SELECT N'parâmetro S: há contrapartidas pela conta padrão', N'S', CASE WHEN @SoPadrao > 0 THEN N'S' ELSE N'N (' + CONVERT(NVARCHAR(10), @SoPadrao) + N')' END;
INSERT @r SELECT N'parâmetro N: volta a regra antiga (mais ou igual)', N'S', CASE WHEN @Todas >= @SoPadrao THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'parâmetro criado com S na carga', N'S', (SELECT TOP 1 N'S' FROM SIS.Parametro WHERE CHAVE = 'FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO');
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
PRINT N'Contrapartidas: só padrão ' + CONVERT(NVARCHAR(10), @SoPadrao) + N' / todas ' + CONVERT(NVARCHAR(10), @Todas);
