/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Linha_Parcelas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Contas em aberto que podem ser baixadas por uma linha do
                extrato (R06 da Renata, M7): parcelas a pagar (linha de
                saída) ou a receber (linha de entrada) em aberto ou pagas em
                parte, de lançamento ativo, fora da lixeira e que não é
                previsão, com vencimento até @Dias dias antes ou depois da
                data da linha. VALOR_IGUAL = 1 quando o saldo é o valor da
                linha. Ordem sugerida (ORDEM): valor igual, mesma empresa da
                conta, menos dias de diferença.
                Em linha (inline).
  Changelog:
    v1.0 (19/12/2026) - Criação (R06, M7).
  Homologação (LOCAL): ver sql/testes/BANCO/R06_Homologacao_Baixar_Pela_Linha.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Linha_Parcelas] (@IdExtratoLinha BIGINT, @Dias INT)
RETURNS TABLE
AS
RETURN
    SELECT p.ID_PARCELA, p.ID_LANCAMENTO, l.TIPO, l.ID_EMPRESA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SALDO,
           l.DOCUMENTO, l.HISTORICO, l.ID_PESSOA,
           CAST(ABS(DATEDIFF(DAY, x.DT_LANCAMENTO, p.DT_VENCIMENTO)) AS INT) AS DIAS,
           CAST(CASE WHEN p.SALDO = ABS(x.VALOR) THEN 1 ELSE 0 END AS BIT) AS VALOR_IGUAL,
           CAST(CASE WHEN l.ID_EMPRESA = c.ID_EMPRESA THEN 1 ELSE 0 END AS BIT) AS MESMA_EMPRESA,
           ROW_NUMBER() OVER (ORDER BY CASE WHEN p.SALDO = ABS(x.VALOR) THEN 0 ELSE 1 END,
                                       CASE WHEN l.ID_EMPRESA = c.ID_EMPRESA THEN 0 ELSE 1 END,
                                       ABS(DATEDIFF(DAY, x.DT_LANCAMENTO, p.DT_VENCIMENTO)), p.DT_VENCIMENTO, p.ID_PARCELA) AS ORDEM
    FROM BANCO.Extrato_Linha x WITH (NOLOCK)
    INNER JOIN BANCO.Conta c WITH (NOLOCK)     ON c.ID_CONTA = x.ID_CONTA
    INNER JOIN FIN.Lancamento l WITH (NOLOCK)  ON l.TIPO = CASE WHEN x.VALOR < 0 THEN 'P' ELSE 'R' END
    INNER JOIN FIN.Parcela p WITH (NOLOCK)     ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
    WHERE x.ID_EXTRATO_LINHA = @IdExtratoLinha
      AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
      AND p.SALDO > 0
      AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0
      AND p.DT_VENCIMENTO BETWEEN DATEADD(DAY, -ISNULL(@Dias, 10), x.DT_LANCAMENTO) AND DATEADD(DAY, ISNULL(@Dias, 10), x.DT_LANCAMENTO);
GO
