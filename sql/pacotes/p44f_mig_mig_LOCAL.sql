/*******************************************************************************
  Pacote      : P44f - conferencia do saldo devedor por contrato de venda, Access x SisCMJ (fase 8, item 1); so migracao
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 13/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: migracao rodada (MIG.Linha_Destino e FIN.Lancamento_Venda_Access).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : EXEC MIG.MIG_Saldo_Contrato_Conferencia_Listar @SoDiferencas = 1; teste sql/testes/MIG/P44_Homologacao_Migracao_Virada.sql.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/MIG.MIG_Saldo_Contrato_Conferencia_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Saldo_Contrato_Conferencia_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Conferência do SALDO DEVEDOR por cliente/contrato de venda,
                Access × SisCMJ (fase 8, item 1, aprovado pelo Celso em
                23/11/2026: a Renata confere antes da virada; pega os "créditos"
                manuais e os abatimentos, como os nº 308074 e 308076). Contrato
                = imóvel + cliente do Access (FIN.Lancamento_Venda_Access).
                  Access : títulos da venda (MIG.Linha_Destino, papel TITULO)
                           ainda sem data de pagamento no Access;
                  SisCMJ : saldo das parcelas abertas ou parciais dos
                           lançamentos desses títulos;
                  ABATIDO: abatimentos lançados na migração (baixa só de
                           abatimento, sem dinheiro) nessas parcelas, que
                           explicam a diferença.
                @SoDiferencas = 1: só os contratos com diferença.
                Devolve uma linha por contrato e, por último, a linha TOTAL.
                Só leitura. Schema MIG: só migração, NÃO entra no MASTER.
  Changelog:
    v1.0 (13/12/2026) - Criação (P44, fase 8).

  Homologação (ensaio SISTEMACMJ):
    -- EXEC MIG.MIG_Saldo_Contrato_Conferencia_Listar @SoDiferencas = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Saldo_Contrato_Conferencia_Listar]
    @SoDiferencas  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DROP TABLE IF EXISTS #T;
    SELECT d.ID_LANCAMENTO,
           SUM(CASE WHEN m.DT_PAGTO IS NULL THEN m.VALOR_DEBITO + m.VALOR_CREDITO ELSE 0 END) AS ABERTO_ACCESS,
           SUM(CASE WHEN m.DT_PAGTO IS NULL THEN 1 ELSE 0 END)                                AS QTD_ACCESS
    INTO #T
    FROM MIG.Linha_Destino d
    INNER JOIN MIG.Movimento m ON m.ORIGEM = d.ORIGEM AND m.NUM = d.NUM
    WHERE d.PAPEL = 'TITULO'
      AND d.ID_LANCAMENTO IN (SELECT v.ID_LANCAMENTO FROM FIN.Lancamento_Venda_Access v)
    GROUP BY d.ID_LANCAMENTO;

    DROP TABLE IF EXISTS #C;
    SELECT v.CONTRATO,
           MAX(v.OBRA)    AS OBRA,
           MAX(v.IMOVEL)  AS IMOVEL,
           MAX(v.CLIENTE) AS CLIENTE,
           CAST(SUM(ISNULL(t.ABERTO_ACCESS, 0)) AS DECIMAL(18,2)) AS SALDO_ACCESS,
           SUM(ISNULL(t.QTD_ACCESS, 0))                             AS PARCELAS_ACCESS,
           CAST(SUM(ISNULL(s.SALDO, 0)) AS DECIMAL(18,2))           AS SALDO_SISCMJ,
           SUM(ISNULL(s.QTD, 0))                                    AS PARCELAS_SISCMJ,
           CAST(SUM(ISNULL(s.ABATIDO, 0)) AS DECIMAL(18,2))         AS ABATIDO
    INTO #C
    FROM FIN.Lancamento_Venda_Access v WITH (NOLOCK)
    LEFT JOIN #T t ON t.ID_LANCAMENTO = v.ID_LANCAMENTO
    OUTER APPLY (SELECT SUM(p.VALOR - p.VALOR_BAIXADO) AS SALDO, COUNT(*) AS QTD,
                        (SELECT SUM(b.ABATIMENTO) FROM FIN.Baixa b WITH (NOLOCK) INNER JOIN FIN.Parcela q WITH (NOLOCK) ON q.ID_PARCELA = b.ID_PARCELA
                         WHERE q.ID_LANCAMENTO = v.ID_LANCAMENTO) AS ABATIDO
                 FROM FIN.Parcela p WITH (NOLOCK)
                 WHERE p.ID_LANCAMENTO = v.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL')) s
    GROUP BY v.CONTRATO;

    SELECT CAST(c.CONTRATO AS VARCHAR(40)) AS CONTRATO, CAST(c.OBRA AS NVARCHAR(200)) AS OBRA, CAST(c.IMOVEL AS NVARCHAR(200)) AS IMOVEL,
           CAST(c.CLIENTE AS NVARCHAR(200)) AS CLIENTE, c.PARCELAS_ACCESS, c.SALDO_ACCESS, c.PARCELAS_SISCMJ, c.SALDO_SISCMJ,
           CAST(c.SALDO_SISCMJ - c.SALDO_ACCESS AS DECIMAL(18,2)) AS DIFERENCA, c.ABATIDO,
           CAST(CASE WHEN c.SALDO_SISCMJ = c.SALDO_ACCESS THEN N'igual'
                     WHEN c.SALDO_SISCMJ + c.ABATIDO = c.SALDO_ACCESS THEN N'explicada pelo abatimento (crédito)'
                     WHEN c.ABATIDO <> 0 THEN N'diferença com abatimento: conferir'
                     ELSE N'diferença: conferir' END AS NVARCHAR(40)) AS SITUACAO,
           0 AS ORDEM
    FROM #C c
    WHERE @SoDiferencas = 0 OR c.SALDO_SISCMJ <> c.SALDO_ACCESS
    UNION ALL
    SELECT 'TOTAL', N'', N'', CAST(CONVERT(NVARCHAR(10), COUNT(*)) + N' contratos, ' + CONVERT(NVARCHAR(10), SUM(CASE WHEN SALDO_SISCMJ <> SALDO_ACCESS THEN 1 ELSE 0 END)) + N' com diferença' AS NVARCHAR(200)),
           SUM(PARCELAS_ACCESS), SUM(SALDO_ACCESS), SUM(PARCELAS_SISCMJ), SUM(SALDO_SISCMJ), SUM(SALDO_SISCMJ) - SUM(SALDO_ACCESS), SUM(ABATIDO), N'', 1
    FROM #C
    ORDER BY ORDEM, OBRA, IMOVEL, CLIENTE;

    DROP TABLE IF EXISTS #T;
    DROP TABLE IF EXISTS #C;
END;
GO

PRINT N'Pacote p44f_mig concluído sem erro.';
GO

SET NOEXEC OFF;
GO
