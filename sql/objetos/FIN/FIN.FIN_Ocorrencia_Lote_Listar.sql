/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Lote_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : "Lotes do mês" da tela de Ocorrências mensais (P02b): cada
                geração (um lote por mês gerado), com quantos lançamentos ainda
                valem, quantos já foram desfeitos, quantos já têm pagamento ou
                recebimento e os totais a pagar e a receber. Os lançamentos do
                lote abrem na lista de Contas a pagar/receber pelo número do
                lote. @Meses: lotes criados nos últimos N meses (padrão 12).
                Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Lote_Listar]
    @IdUsuario  INT,
    @Meses      INT = 12
AS
BEGIN
    SET NOCOUNT ON;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver as ocorrências mensais.', 1;

    SET @Meses = CASE WHEN @Meses BETWEEN 1 AND 120 THEN @Meses ELSE 12 END;

    SELECT lt.ID_LOTE,
           lt.DESCRICAO,
           MIN(g.COMPETENCIA)                                                                   AS COMPETENCIA,
           lt.DT_CRIACAO,
           lt.USUARIO_CRIACAO,
           lt.SITUACAO,
           SUM(CASE WHEN g.SITUACAO = 'ATIVA' THEN 1 ELSE 0 END)                                AS QTD_ATIVOS,
           SUM(CASE WHEN g.SITUACAO = 'DESFEITA' THEN 1 ELSE 0 END)                             AS QTD_DESFEITOS,
           SUM(CASE WHEN g.SITUACAO = 'ATIVA' AND p.VALOR_BAIXADO > 0 THEN 1 ELSE 0 END)        AS QTD_COM_BAIXA,
           CAST(SUM(CASE WHEN g.SITUACAO = 'ATIVA' AND l.SITUACAO = 'ATIVO' AND l.TIPO = 'P' THEN l.VALOR_TOTAL ELSE 0 END) AS DECIMAL(18,2)) AS VALOR_PAGAR,
           CAST(SUM(CASE WHEN g.SITUACAO = 'ATIVA' AND l.SITUACAO = 'ATIVO' AND l.TIPO = 'R' THEN l.VALOR_TOTAL ELSE 0 END) AS DECIMAL(18,2)) AS VALOR_RECEBER
    FROM SIS.Lote lt WITH (NOLOCK)
    INNER JOIN FIN.Ocorrencia_Geracao g WITH (NOLOCK) ON g.ID_LOTE = lt.ID_LOTE
    INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = g.ID_LANCAMENTO
    OUTER APPLY (SELECT SUM(x.VALOR_BAIXADO) AS VALOR_BAIXADO FROM FIN.Parcela x WITH (NOLOCK) WHERE x.ID_LANCAMENTO = l.ID_LANCAMENTO) p
    WHERE lt.ORIGEM = 'RECORRENTE'
      AND lt.DT_CRIACAO >= DATEADD(MONTH, -@Meses, SYSDATETIME())
    GROUP BY lt.ID_LOTE, lt.DESCRICAO, lt.DT_CRIACAO, lt.USUARIO_CRIACAO, lt.SITUACAO
    ORDER BY lt.ID_LOTE DESC;
END;
GO
