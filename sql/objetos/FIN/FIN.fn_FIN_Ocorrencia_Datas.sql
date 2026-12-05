/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Ocorrencia_Datas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Datas das ocorrências mensais GRAVADAS (P02): para cada
                ocorrência (qualquer situação), as competências entre @De e
                @Ate pela regra dela (fonte única FIN.fn_FIN_Ocorrencia_Serie),
                com VALOR, TIPO, SITUACAO e:
                  PAUSADA = 1 se a ocorrência está pausada nessa competência;
                  GERADA  = 1 se a competência já foi gerada: geração
                            ATIVA em FIN.Ocorrencia_Geracao ou mês até
                            COMPETENCIA_ACCESS_ATE (gerado pelo Access).
                Usada pela lista e prévia (P02a), pela geração (P02b) e pela
                projeção na agenda (P02e).

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
    v1.1 (05/12/2026) - P02b: GERADA pela FIN.Ocorrencia_Geracao (um mês desfeito
                        volta a poder ser gerado) e pelo mês do Access.

  Homologação:
    -- SELECT * FROM FIN.fn_FIN_Ocorrencia_Datas('2026-12-01', '2027-12-01') ORDER BY ID_OCORRENCIA, COMPETENCIA;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Ocorrencia_Datas] (@De DATE, @Ate DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT o.ID_OCORRENCIA,
           s.COMPETENCIA,
           s.NUMERO,
           s.DT_VENCIMENTO_BASE,
           s.DT_VENCIMENTO,
           o.TIPO,
           o.VALOR,
           o.SITUACAO,
           CAST(CASE WHEN o.SITUACAO = 'PAUSADA' AND (o.PAUSADA_ATE IS NULL OR s.COMPETENCIA < o.PAUSADA_ATE) THEN 1 ELSE 0 END AS BIT) AS PAUSADA,
           CAST(CASE WHEN (o.COMPETENCIA_ACCESS_ATE IS NOT NULL AND s.COMPETENCIA <= o.COMPETENCIA_ACCESS_ATE)
                       OR EXISTS (SELECT 1 FROM FIN.Ocorrencia_Geracao g
                                  WHERE g.ID_OCORRENCIA = o.ID_OCORRENCIA AND g.COMPETENCIA = s.COMPETENCIA AND g.SITUACAO = 'ATIVA')
                     THEN 1 ELSE 0 END AS BIT)                                                                                AS GERADA
    FROM FIN.Ocorrencia o
    CROSS APPLY FIN.fn_FIN_Ocorrencia_Serie(o.TIPO, o.FREQUENCIA, o.DIA_VENCIMENTO, o.MESES_VENCIMENTO, o.AJUSTE_DIA_UTIL,
                                            o.COMPETENCIA_INICIO, o.COMPETENCIA_FIM, o.QTD_VEZES, @De, @Ate) s
);
GO
