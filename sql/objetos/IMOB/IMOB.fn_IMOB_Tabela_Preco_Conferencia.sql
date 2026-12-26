/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Tabela_Preco_Conferencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : O que conferir num rascunho antes de pôr em vigor. Uma linha por achado; nenhuma linha
                = tudo certo (ou a tabela não é rascunho). NIVEL: BLOQUEIO, AVISO ou INFORMA.
                Parâmetros: IMOB_TABELA_SEM_PRECO, IMOB_PRECO_VARIACAO_MAX e IMOB_REAJUSTE_RESERVADA.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.fn_IMOB_Tabela_Preco_Conferencia(1) ORDER BY ORDEM;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Tabela_Preco_Conferencia] (@IdTabela INT)
RETURNS TABLE
AS
RETURN
WITH T AS
(
    SELECT t.ID_TABELA_PRECO, t.ID_EMPREENDIMENTO, t.MES_BASE, v.ID_TABELA_PRECO AS ID_VIGENTE, v.MES_BASE AS MES_VIGENTE
    FROM IMOB.Tabela_Preco t
    LEFT JOIN IMOB.Tabela_Preco v ON v.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO AND v.SITUACAO = 'VIGENTE'
    WHERE t.ID_TABELA_PRECO = @IdTabela AND t.SITUACAO = 'RASCUNHO'
),
U AS
(
    SELECT u.ID_UNIDADE, u.SITUACAO, u.ATIVO, IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) AS NOME, i.PRECO, a.PRECO AS PRECO_VIGENTE
    FROM T t
    INNER JOIN IMOB.Unidade u ON u.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO AND u.DT_EXCLUSAO IS NULL
    LEFT  JOIN IMOB.Tabela_Preco_Item i ON i.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND i.ID_UNIDADE = u.ID_UNIDADE
    LEFT  JOIN IMOB.Tabela_Preco_Item a ON a.ID_TABELA_PRECO = t.ID_VIGENTE AND a.ID_UNIDADE = u.ID_UNIDADE
),
P AS
(
    SELECT SIS.fn_SIS_Parametro('IMOB_TABELA_SEM_PRECO') AS SEM_PRECO, SIS.fn_SIS_Parametro_Decimal('IMOB_PRECO_VARIACAO_MAX') AS VARIACAO, SIS.fn_SIS_Parametro('IMOB_REAJUSTE_RESERVADA') AS RESERVADA
)
SELECT CAST(x.CODIGO AS VARCHAR(20)) AS CODIGO, CAST(x.NIVEL AS VARCHAR(10)) AS NIVEL, CAST(x.MENSAGEM AS NVARCHAR(400)) AS MENSAGEM, x.QTD, x.ORDEM
FROM (
    SELECT 'SEM_ITEM' AS CODIGO, 'BLOQUEIO' AS NIVEL, N'A tabela não tem preço de nenhuma unidade à venda.' AS MENSAGEM, 1 AS QTD, 10 AS ORDEM
    FROM T t WHERE NOT EXISTS (SELECT 1 FROM U u WHERE u.PRECO IS NOT NULL AND u.ATIVO = 1 AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA'))
    UNION ALL
    SELECT 'CONDICAO_SOMA', 'BLOQUEIO', N'Há condição de pagamento que não soma 100% do preço.', COUNT(*), 20
    FROM T t INNER JOIN IMOB.Condicao c ON c.ID_TABELA_PRECO = t.ID_TABELA_PRECO
    OUTER APPLY (SELECT SUM(i.PERCENTUAL) AS SOMA FROM IMOB.Condicao_Item i WHERE i.ID_CONDICAO = c.ID_CONDICAO) s
    WHERE ISNULL(s.SOMA, 0) <> 100
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'SEM_CONDICAO', 'AVISO', N'A tabela está sem a condição de pagamento da obra.', 1, 30
    FROM T t WHERE NOT EXISTS (SELECT 1 FROM IMOB.Condicao c WHERE c.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND c.ID_UNIDADE IS NULL)
    UNION ALL
    SELECT 'SEM_PRECO', CASE WHEN MAX(p.SEM_PRECO) = N'BLOQUEIO' THEN 'BLOQUEIO' ELSE 'AVISO' END,
           LEFT(N'Unidades à venda sem preço: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), u.NOME), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 40
    FROM U u CROSS JOIN P p WHERE u.PRECO IS NULL AND u.ATIVO = 1 AND u.SITUACAO IN ('DISPONIVEL', 'RESERVADA') AND p.SEM_PRECO <> N'NAO'
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'VARIACAO', 'AVISO', LEFT(N'Preço com variação acima de ' + REPLACE(CONVERT(NVARCHAR(20), CAST(MAX(p.VARIACAO) AS DECIMAL(9,2))), N'.', N',') + N'% sobre a tabela em vigor: '
           + STRING_AGG(CONVERT(NVARCHAR(MAX), u.NOME), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 50
    FROM U u CROSS JOIN P p WHERE u.PRECO_VIGENTE > 0 AND p.VARIACAO > 0 AND ABS(u.PRECO - u.PRECO_VIGENTE) * 100 > p.VARIACAO * u.PRECO_VIGENTE AND u.ATIVO = 1 AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA')
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'RESERVADA_MUDOU', 'AVISO', LEFT(N'Unidade reservada com preço diferente do que está em vigor: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), u.NOME), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 60
    FROM U u CROSS JOIN P p WHERE u.SITUACAO = 'RESERVADA' AND u.PRECO <> u.PRECO_VIGENTE AND p.RESERVADA <> N'S'
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'MES_ANTERIOR', 'AVISO', N'O mês-base (' + RIGHT(CONVERT(NVARCHAR(10), t.MES_BASE, 103), 7) + N') é antes do da tabela em vigor (' + RIGHT(CONVERT(NVARCHAR(10), t.MES_VIGENTE, 103), 7) + N').', 1, 70
    FROM T t WHERE t.MES_BASE < t.MES_VIGENTE
    UNION ALL
    SELECT 'VENDIDA_DEPOIS', 'INFORMA', LEFT(N'Saem da tabela ao entrar em vigor, porque não estão mais à venda: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), u.NOME), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 80
    FROM U u WHERE u.PRECO IS NOT NULL AND (u.SITUACAO IN ('VENDIDA', 'PERMUTADA') OR u.ATIVO = 0)
    HAVING COUNT(*) > 0
) x;
GO
