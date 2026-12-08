/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Livro_Aberturas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Saldos de abertura do livro caixa contábil (P33b) até @DtAte,
                no mesmo formato de conta/data/valor das linhas
                (FIN.fn_FIN_Livro_Linhas): INTEGRADOS = FIN.Livro_Abertura
                (ID_CONTA vazio = abertura da empresa); REAL = saldo inicial de
                cada conta da empresa (BANCO.Conta, com data). Não é entrada nem
                saída: só compõe o saldo.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).
    v1.1 (08/12/2026) - P02f3e: só empresas com CAD.Empresa.LIVRO_CONTABIL = 1.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Livro_Aberturas]
(
    @IdEmpresa  INT,
    @DtAte      DATE,
    @Modo       VARCHAR(10)
)
RETURNS TABLE
AS
RETURN
    SELECT a.ID_EMPRESA, a.ID_CONTA, a.DT_ABERTURA AS DATA, a.VALOR,
           CAST(CASE WHEN a.ORIGEM = 'MIGRACAO' THEN N'Saldo de abertura (migração)' ELSE N'Saldo de abertura' END
                + CASE WHEN a.OBSERVACAO <> N'' THEN N' - ' + a.OBSERVACAO ELSE N'' END AS NVARCHAR(400)) AS HISTORICO
    FROM FIN.Livro_Abertura a WITH (NOLOCK)
    INNER JOIN CAD.Empresa le WITH (NOLOCK) ON le.ID_EMPRESA = a.ID_EMPRESA AND le.LIVRO_CONTABIL = 1
    WHERE @Modo <> 'REAL'
      AND a.DT_ABERTURA <= @DtAte
      AND (@IdEmpresa IS NULL OR a.ID_EMPRESA = @IdEmpresa)
    UNION ALL
    SELECT k.ID_EMPRESA, k.ID_CONTA, k.DT_SALDO_INICIAL, k.SALDO_INICIAL, CAST(N'Saldo inicial da conta' AS NVARCHAR(400))
    FROM BANCO.Conta k WITH (NOLOCK)
    INNER JOIN CAD.Empresa le WITH (NOLOCK) ON le.ID_EMPRESA = k.ID_EMPRESA AND le.LIVRO_CONTABIL = 1
    WHERE @Modo = 'REAL'
      AND k.DT_SALDO_INICIAL IS NOT NULL
      AND k.DT_SALDO_INICIAL <= @DtAte
      AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa);
GO
