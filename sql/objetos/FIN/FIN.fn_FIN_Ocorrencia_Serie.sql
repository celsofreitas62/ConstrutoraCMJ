/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Ocorrencia_Serie]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : FONTE ÚNICA da regra de repetição das ocorrências mensais (P02):
                recebe a regra (sem ler tabela) e devolve as competências entre
                @De e @Ate (normalizadas para o dia 1º), pela frequência contada
                de @CompetenciaInicio, respeitando @CompetenciaFim e @QtdVezes:
                  NUMERO             = vez da série (1, 2, 3...);
                  DT_VENCIMENTO_BASE = @DiaVencimento no mês da competência +
                                       @MesesVencimento (mês curto = último dia);
                  DT_VENCIMENTO      = ajustada ao dia útil (@AjusteDiaUtil;
                                       PARAMETRO = FIN.fn_FIN_Vencimento_Ajustar).
                Usada por FIN.fn_FIN_Ocorrencia_Datas (ocorrências gravadas) e
                pela prévia da ficha ainda não gravada. Até 9.999 meses.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
    v1.1 (05/12/2026) - P02d: grade de meses do tamanho exato (TOP); antes gerava
                        10.000 números para cada ocorrência (lista de 135
                        levava ~9 s).

  Homologação:
    -- SELECT * FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 31, 0, 'PARAMETRO', '2026-01-01', NULL, 12, '2026-01-01', '2026-12-01');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Ocorrencia_Serie]
(
    @Tipo               CHAR(1),
    @Frequencia         VARCHAR(10),
    @DiaVencimento      TINYINT,
    @MesesVencimento    TINYINT,
    @AjusteDiaUtil      VARCHAR(9),
    @CompetenciaInicio  DATE,
    @CompetenciaFim     DATE,
    @QtdVezes           SMALLINT,
    @De                 DATE,
    @Ate                DATE
)
RETURNS TABLE
AS
RETURN
(
    WITH Regra AS (
        SELECT CASE @Frequencia WHEN 'BIMESTRAL' THEN 2 WHEN 'TRIMESTRAL' THEN 3 WHEN 'SEMESTRAL' THEN 6 WHEN 'ANUAL' THEN 12 ELSE 1 END AS PASSO,
               DATEADD(DAY, 1 - DAY(@CompetenciaInicio), @CompetenciaInicio)                                              AS INICIO,
               DATEADD(DAY, 1 - DAY(ISNULL(@De, @CompetenciaInicio)), ISNULL(@De, @CompetenciaInicio))                   AS DE,
               DATEADD(DAY, 1 - DAY(ISNULL(@Ate, @CompetenciaInicio)), ISNULL(@Ate, @CompetenciaInicio))                 AS ATE,
               CASE WHEN @DiaVencimento BETWEEN 1 AND 31 THEN @DiaVencimento ELSE 1 END                                   AS DIA,
               CASE WHEN @MesesVencimento BETWEEN 0 AND 12 THEN @MesesVencimento ELSE 0 END                               AS MESES,
               CASE WHEN @AjusteDiaUtil IN ('PROXIMO', 'ANTERIOR', 'MANTER') THEN @AjusteDiaUtil ELSE 'PARAMETRO' END     AS AJUSTE
    ),
    Faixa AS (
        SELECT r.*,
               CASE WHEN DATEDIFF(MONTH, r.INICIO, r.DE) > 0 THEN DATEDIFF(MONTH, r.INICIO, r.DE) ELSE 0 END AS K_INI,
               DATEDIFF(MONTH, r.INICIO, r.ATE) AS K_FIM
        FROM Regra r
        WHERE r.INICIO IS NOT NULL
    ),
    -- grade do tamanho exato (só os meses da faixa pedida; até 9.999)
    Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
    Num AS (
        SELECT TOP (CASE WHEN (SELECT f.K_FIM - f.K_INI + 1 FROM Faixa f) BETWEEN 1 AND 10000
                         THEN (SELECT f.K_FIM - f.K_INI + 1 FROM Faixa f) ELSE 0 END)
               CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS n
        FROM Digito a CROSS JOIN Digito b CROSS JOIN Digito c CROSS JOIN Digito d
    ),
    Serie AS (
        SELECT f.*, DATEADD(MONTH, f.K_INI + Num.n, f.INICIO) AS COMPETENCIA, CAST((f.K_INI + Num.n) / f.PASSO + 1 AS INT) AS NUMERO
        FROM Faixa f
        CROSS JOIN Num
        WHERE (f.K_INI + Num.n) % f.PASSO = 0
    )
    SELECT s.COMPETENCIA,
           s.NUMERO,
           v.DT_VENCIMENTO_BASE,
           CASE s.AJUSTE WHEN 'PARAMETRO' THEN FIN.fn_FIN_Vencimento_Ajustar(v.DT_VENCIMENTO_BASE, @Tipo)
                         ELSE SIS.fn_SIS_Dia_Util_Ajustar(v.DT_VENCIMENTO_BASE, 'BANCO', s.AJUSTE) END AS DT_VENCIMENTO
    FROM Serie s
    CROSS APPLY (SELECT DATEADD(MONTH, s.MESES, s.COMPETENCIA) AS MES_VENC) m
    CROSS APPLY (SELECT DATEFROMPARTS(YEAR(m.MES_VENC), MONTH(m.MES_VENC),
                        CASE WHEN s.DIA > DAY(EOMONTH(m.MES_VENC)) THEN DAY(EOMONTH(m.MES_VENC)) ELSE s.DIA END) AS DT_VENCIMENTO_BASE) v
    WHERE s.COMPETENCIA >= s.DE
      AND (@CompetenciaFim IS NULL OR s.COMPETENCIA <= @CompetenciaFim)
      AND (@QtdVezes IS NULL OR s.NUMERO <= @QtdVezes)
);
GO
