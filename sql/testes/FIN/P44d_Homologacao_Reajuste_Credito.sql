/*******************************************************************************
  Teste       : P44d / P48 - reajuste da parcela com crédito abatido (Orival e
                Vanessa, Opera): FIN_Reajuste_Aplicar v1.2 e
                FIN_Reajuste_Desfazer v1.1.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 14/12/2026 (v1.0). Roda no ensaio SISTEMACMJ (ou no LOCAL com
                a migração). Aplica e desfaz dentro de uma transação e volta
                tudo (ROLLBACK). Regra (Renata, parcela 32): o reajuste é sobre
                o valor da parcela do contrato e o crédito continua abatendo
                (saldo = valor novo - crédito).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @t TABLE (ID_PARCELA BIGINT, ID_LANCAMENTO BIGINT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), OBRA NVARCHAR(200), UNIDADE NVARCHAR(200), CLIENTE NVARCHAR(200), TIPO_PARCELA NVARCHAR(30), NUMERO SMALLINT, QTD SMALLINT, DT_VENCIMENTO DATE,
  VALOR_BASE DECIMAL(18,2), MES_BASE DATE, NUMERO_BASE DECIMAL(18,6), FATOR DECIMAL(18,8), VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2), DIFERENCA DECIMAL(18,2), SITUACAO VARCHAR(10), MENSAGEM NVARCHAR(400),
  NUMERO_INDICE DECIMAL(18,6), VENCIMENTO_DE DATE, SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400), ID_REAJUSTE INT);
DECLARE @d TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD_PARCELAS INT, QTD_MUDARAM INT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 ORDER BY u.ID_USUARIO);
DECLARE @Mes DATE = (SELECT MAX(v.MES) FROM CAD.Indice_Valor v JOIN CAD.Indice i ON i.ID_INDICE = v.ID_INDICE WHERE i.CODIGO = 'INCC-M');
-- parcela aberta com crédito abatido (baixa só de abatimento) que sofre reajuste
DECLARE @Par BIGINT = (SELECT TOP 1 p.ID_PARCELA FROM FIN.Parcela p JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = p.ID_PARCELA
                       WHERE p.SITUACAO = 'PARCIAL' AND r.SOFRE_REAJUSTE = 1
                         AND EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.ABATIMENTO > 0)
                         AND NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA
                                           AND b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0)
                       ORDER BY p.ID_PARCELA);
DECLARE @Credito DECIMAL(18,2) = (SELECT VALOR_BAIXADO FROM FIN.Parcela WHERE ID_PARCELA = @Par);
DECLARE @Ok BIT, @Msg NVARCHAR(400), @IdR INT, @Qtd INT;

INSERT @r SELECT N'há parcela com crédito abatido para testar', N'S', CASE WHEN @Par IS NOT NULL THEN N'S' ELSE N'N' END;

INSERT @t EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = @Mes, @SomenteConferir = 1;
INSERT @r SELECT N'prévia: a parcela com crédito não fica de fora', N'S',
       ISNULL((SELECT CASE WHEN SITUACAO IN ('OK', 'IGUAL') THEN N'S' ELSE N'N: ' + MENSAGEM END FROM @t WHERE ID_PARCELA = @Par), N'(não veio)');
INSERT @r SELECT N'prévia: valor novo = valor do contrato × fator', N'S',
       ISNULL((SELECT CASE WHEN VALOR_DEPOIS = ROUND(VALOR_BASE * FATOR, 2) THEN N'S' ELSE N'N' END FROM @t WHERE ID_PARCELA = @Par), N'(não veio)');

BEGIN TRAN;
-- força a parcela a mudar: base 1% maior (só dentro da transação)
UPDATE FIN.Parcela_Reajuste SET VALOR_BASE = VALOR_BASE * 1.01 WHERE ID_PARCELA = @Par;
EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = @Mes, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @IdReajuste = @IdR OUTPUT, @QtdReajustadas = @Qtd OUTPUT;
INSERT @r SELECT N'gravação: reajuste aplicado', N'1', CONVERT(NVARCHAR(5), ISNULL(@Ok, 0)) + CASE WHEN ISNULL(@Ok, 0) = 1 THEN N'' ELSE N' ' + ISNULL(@Msg, N'') END;
INSERT @r SELECT N'gravação: parcela reajustada, crédito igual, saldo = novo - crédito', N'S',
       (SELECT CASE WHEN p.VALOR = i.VALOR_DEPOIS AND p.VALOR_BAIXADO = @Credito AND p.SALDO = i.VALOR_DEPOIS - @Credito AND p.SITUACAO = 'PARCIAL' THEN N'S' ELSE N'N' END
        FROM FIN.Parcela p JOIN FIN.Reajuste_Item i ON i.ID_PARCELA = p.ID_PARCELA AND i.ID_REAJUSTE = @IdR WHERE p.ID_PARCELA = @Par);
INSERT @d EXEC FIN.FIN_Reajuste_Desfazer @IdUsuario = @Geral, @IdReajuste = @IdR, @SomenteConferir = 1;
INSERT @r SELECT N'desfazer: o crédito abatido não impede', N'1|0', (SELECT CONVERT(NVARCHAR(5), SUCESSO) + N'|' + CONVERT(NVARCHAR(5), QTD_MUDARAM) FROM @d);
ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
