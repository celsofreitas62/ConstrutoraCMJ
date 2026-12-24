/*******************************************************************************
  Objeto      : [FIN].[vw_FIN_Credito]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Créditos de clientes (P09) com o usado, o saldo, o cliente, a
                empresa e o recebimento de origem. SALDO = 0 no estornado.
  Changelog:
    v1.0 (24/12/2026) - Criação (P09a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [FIN].[vw_FIN_Credito]
AS
    SELECT c.ID_CREDITO, c.DT_CREDITO, c.VALOR, u.USADO, u.QTD_USOS,
           CAST(CASE c.SITUACAO WHEN 'ATIVO' THEN c.VALOR - u.USADO ELSE 0 END AS DECIMAL(18,2)) AS SALDO,
           c.SITUACAO, c.ID_LANCAMENTO, c.ID_BAIXA, c.ID_BAIXA_ORIGEM,
           l.ID_EMPRESA, l.ID_PESSOA, l.ID_CENTRO_CUSTO,
           po.ID_LANCAMENTO AS ID_LANCAMENTO_ORIGEM, po.ID_PARCELA AS ID_PARCELA_ORIGEM, po.NUMERO AS PARCELA_ORIGEM, po.QTD_PARCELAS AS QTD_PARCELAS_ORIGEM,
           bo.ID_CONTA, bo.FORMA, c.USUARIO_CRIACAO, c.DT_CRIACAO
    FROM FIN.Credito c
    INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = c.ID_LANCAMENTO
    INNER JOIN FIN.Baixa bo     ON bo.ID_BAIXA = c.ID_BAIXA_ORIGEM
    INNER JOIN FIN.Parcela po   ON po.ID_PARCELA = bo.ID_PARCELA
    CROSS APPLY (SELECT CAST(ISNULL(SUM(x.VALOR), 0) AS DECIMAL(18,2)) AS USADO, COUNT(*) AS QTD_USOS
                 FROM FIN.Credito_Uso x WHERE x.ID_CREDITO = c.ID_CREDITO AND x.SITUACAO = 'ATIVO') u;
GO
