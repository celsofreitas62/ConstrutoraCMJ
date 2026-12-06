/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Livro_Assinatura]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : "Impressão digital" do livro caixa contábil de um período
                (P33b2): SHA-256 do saldo anterior e de cada linha do período
                (origem, registro, conta, data, valor, plano, parceiro,
                documento e histórico), mais os totais (QTD_LINHAS, ENTRADAS,
                SAIDAS, SALDO_FINAL). Mesmas linhas do livro
                (FIN.fn_FIN_Livro_Linhas + aberturas). Usada para gravar a
                entrega e para saber se ela ficou desatualizada: qualquer
                mudança que altere o que foi entregue (inclusive o saldo
                anterior) muda a assinatura.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Livro_Assinatura]
(
    @IdEmpresa         INT,
    @DtDe              DATE,
    @DtAte             DATE,
    @Modo              VARCHAR(10),
    @CaixaContabil     NVARCHAR(60),
    @SoCentroContabil  BIT,
    @IncluiSoContabil  BIT
)
RETURNS TABLE
AS
RETURN
    WITH L AS
    (
        SELECT f.ID_EMPRESA, f.ID_CONTA, f.DATA, f.ORIGEM, f.ID_ORDEM, f.VALOR, f.CONTA_SALDO, f.ID_PLANO_CONTA, f.ID_PESSOA, f.DOCUMENTO, f.HISTORICO
        FROM FIN.fn_FIN_Livro_Linhas(@IdEmpresa, @DtAte, @Modo, @CaixaContabil, @SoCentroContabil, @IncluiSoContabil) f
        UNION ALL
        SELECT a.ID_EMPRESA, a.ID_CONTA, a.DATA, 'ABERTURA', 0, a.VALOR, CAST(1 AS BIT), NULL, NULL, N'', a.HISTORICO
        FROM FIN.fn_FIN_Livro_Aberturas(@IdEmpresa, @DtAte, @Modo) a
    ),
    T AS
    (
        SELECT CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA < @DtDe THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS SALDO_ANTERIOR,
               SUM(CASE WHEN l.DATA >= @DtDe AND l.ORIGEM <> 'ABERTURA' THEN 1 ELSE 0 END) AS QTD_LINHAS,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA >= @DtDe AND l.ORIGEM <> 'ABERTURA' AND l.VALOR > 0 THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS ENTRADAS,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA >= @DtDe AND l.ORIGEM <> 'ABERTURA' AND l.VALOR < 0 THEN -l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS SAIDAS,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS SALDO_FINAL,
               STRING_AGG(CASE WHEN l.DATA >= @DtDe
                               THEN CAST(CONCAT(l.ORIGEM, N'|', l.ID_ORDEM, N'|', l.ID_EMPRESA, N'|', l.ID_CONTA, N'|', CONVERT(CHAR(8), l.DATA, 112), N'|',
                                                l.VALOR, N'|', l.CONTA_SALDO, N'|', l.ID_PLANO_CONTA, N'|', l.ID_PESSOA, N'|', l.DOCUMENTO, N'|', l.HISTORICO) AS NVARCHAR(MAX))
                          END, NCHAR(10)) WITHIN GROUP (ORDER BY l.DATA, l.ORIGEM, l.ID_ORDEM, l.ID_EMPRESA, l.ID_CONTA) AS TEXTO
        FROM L l
    )
    SELECT CAST(HASHBYTES('SHA2_256', CONCAT(CAST(N'' AS NVARCHAR(MAX)), N'SA|', ISNULL(t.SALDO_ANTERIOR, 0), NCHAR(10), ISNULL(t.TEXTO, N''))) AS VARBINARY(32)) AS ASSINATURA,
           ISNULL(t.QTD_LINHAS, 0) AS QTD_LINHAS,
           ISNULL(t.ENTRADAS, 0)   AS ENTRADAS,
           ISNULL(t.SAIDAS, 0)     AS SAIDAS,
           ISNULL(t.SALDO_FINAL, 0) AS SALDO_FINAL
    FROM T t;
GO
