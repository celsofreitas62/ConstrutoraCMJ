/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Conciliacao_Candidatos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Pares possíveis entre as linhas PENDENTES do extrato de uma
                conta e os movimentos do sistema ainda não conciliados (etapa
                04i2a, desenho aprovado em 30/11/2026). Fonte única: a
                conciliação automática, as sugestões da tela e o "aceitar
                todas as de alta confiança" usam esta função.
                Regras do par:
                  - mesma conta, VALOR exato e com o mesmo sinal;
                  - data do movimento dentro de ± @Tolerancia dias da data
                    do extrato (parâmetro BANCO_CONCILIA_DIAS_TOLERANCIA);
                  - movimento ATIVO (estornado não entra), não conciliado,
                    que não seja SALDO_INICIAL e não anterior ao saldo
                    inicial da conta (movimento anterior é só histórico,
                    decisão de 19/11/2026).
                DOC_IGUAL: documento do extrato = documento do movimento,
                comparando só os números, sem zeros à esquerda (sem número
                nunca é igual).
                PONTOS = 100 - 10 por dia de diferença + 30 se o documento
                bate (ordena as sugestões).
                CONFIANCA: ALTA = mesma data ou mesmo documento; MEDIA = o
                resto. A conciliação sozinha não olha a confiança: só o par
                único dos dois lados (BANCO_Conciliacao_Auto_Aplicar).
                Function em linha (entra no plano de quem chama).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2a).
    v1.1 (30/11/2026) - Achado nos OFX reais do Sicredi: o número do cheque
                        vem com letras (CHECKNUM "ANI000469"); o documento é
                        comparado só pelos números, sem zeros à esquerda
                        ("ANI000469" = "469" = "Cheque 469").

    v1.2 (22/12/2026) - R24: cheque em trânsito também é par; com o mesmo número
                        do cheque vale em qualquer data a partir da emissão
                        (o banco pode descontar semanas depois).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- SELECT * FROM BANCO.fn_BANCO_Conciliacao_Candidatos(1, 3);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Conciliacao_Candidatos] (@IdConta INT, @Tolerancia INT)
RETURNS TABLE
AS
RETURN
    WITH Lin AS
    (
        SELECT l.ID_EXTRATO_LINHA, l.DT_LANCAMENTO, l.VALOR,
               DOC = SUBSTRING(d.D, PATINDEX('%[^0]%', d.D + 'x'), 40)
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        CROSS APPLY (SELECT D = REPLACE(TRANSLATE(UPPER(l.DOCUMENTO), N'ABCDEFGHIJKLMNOPQRSTUVWXYZÇÃÕÁÉÍÓÚÂÊÔ-./#_:,;()', N'                                               '), N' ', N'')) d
        WHERE l.ID_CONTA = @IdConta
          AND l.SITUACAO = 'PENDENTE'
    ),
    Mov AS
    (
        SELECT m.ID_MOVIMENTO, m.DT_MOVIMENTO, m.VALOR, m.EM_TRANSITO,
               DOC = SUBSTRING(d.D, PATINDEX('%[^0]%', d.D + 'x'), 40)
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = m.ID_CONTA
        CROSS APPLY (SELECT D = REPLACE(TRANSLATE(UPPER(m.DOCUMENTO), N'ABCDEFGHIJKLMNOPQRSTUVWXYZÇÃÕÁÉÍÓÚÂÊÔ-./#_:,;()', N'                                               '), N' ', N'')) d
        WHERE m.ID_CONTA = @IdConta
          AND m.SITUACAO = 'ATIVO'
          AND m.CONCILIADO = 0
          AND m.TIPO <> 'SALDO_INICIAL'
          AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL OR m.EM_TRANSITO = 1)
    )
    SELECT x.ID_EXTRATO_LINHA, x.ID_MOVIMENTO, x.DIAS, x.DOC_IGUAL,
           CAST(100 - 10 * x.DIAS + 30 * x.DOC_IGUAL AS INT) AS PONTOS,
           CAST(CASE WHEN x.DIAS = 0 OR x.DOC_IGUAL = 1 THEN 'ALTA' ELSE 'MEDIA' END AS VARCHAR(5)) AS CONFIANCA
    FROM
    (
        SELECT l.ID_EXTRATO_LINHA, m.ID_MOVIMENTO,
               DIAS = ABS(DATEDIFF(DAY, l.DT_LANCAMENTO, m.DT_MOVIMENTO)),
               DOC_IGUAL = CAST(CASE WHEN l.DOC <> N'' AND l.DOC = m.DOC THEN 1 ELSE 0 END AS BIT)
        FROM Lin l
        INNER JOIN Mov m
                ON m.VALOR = l.VALOR
               AND (   m.DT_MOVIMENTO BETWEEN DATEADD(DAY, -ISNULL(@Tolerancia, 0), l.DT_LANCAMENTO)
                                          AND DATEADD(DAY,  ISNULL(@Tolerancia, 0), l.DT_LANCAMENTO)
                    OR (m.EM_TRANSITO = 1 AND l.DOC <> N'' AND l.DOC = m.DOC AND l.DT_LANCAMENTO >= m.DT_MOVIMENTO))
    ) x;
GO
