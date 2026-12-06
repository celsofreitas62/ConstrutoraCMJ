/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Agenda_Base]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Fonte única do que entra na agenda da tela inicial (P03,
                etapa 04h1): as parcelas de contas a pagar (D) e a receber (C)
                com vencimento entre @De e @Ate, de lançamentos ativos e fora
                da lixeira, só dos tipos que o usuário vê (@VerPagar /
                @VerReceber, conferidos por quem chama).
                  - em aberto (ABERTA/PARCIAL): entra o saldo da parcela;
                  - @Realizado = 1: entra também o já pago/recebido
                    (VALOR_BAIXADO, inclusive das parcelas PAGA).
                Lançamento de previsão entra e vem marcado (PREVISAO).
                Parcela cancelada nunca entra. Em linha (inline), para entrar
                no plano de quem chama (lição da 04f2c).
                VALOR_D / VALOR_C: o valor da agenda no lado certo (o outro
                fica 0). ABERTO_D / ABERTO_C: só o que está em aberto (base do
                saldo previsto acumulado).
                PROJEÇÃO (P02e2, @Projecao = 1): os meses das ocorrências
                mensais ainda não gerados entram como linhas PROJECAO = 1
                (ID_PARCELA e ID_LANCAMENTO nulos, ID_OCORRENCIA e COMPETENCIA
                preenchidos, SITUACAO 'PROJECAO'), calculadas na hora pela
                fonte única FIN.fn_FIN_Ocorrencia_Datas (nada é gravado):
                só ocorrências não encerradas, mês não pausado, não gerado e
                não lançado no Access, competência a partir do mês atual e
                vencimento a partir de hoje (projeção nunca fica "em atraso").
                O valor projetado conta como em aberto (entra no saldo
                previsto). O mês gerado sai da projeção e entra pela parcela.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04h1).
    v1.1 (06/12/2026) - P02e2: @Projecao e as linhas projetadas das ocorrências
                        mensais (colunas PROJECAO, ID_OCORRENCIA, COMPETENCIA).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Agenda_Base]
(
    @De         DATE,
    @Ate        DATE,
    @VerPagar   BIT,
    @VerReceber BIT,
    @Realizado  BIT,
    @IdEmpresa  INT,
    @Projecao   BIT
)
RETURNS TABLE
AS
RETURN
    SELECT x.ID_PARCELA, x.ID_LANCAMENTO, x.TIPO, x.DT_VENCIMENTO, x.SITUACAO, x.PREVISAO, x.ID_EMPRESA,
           x.VALOR, x.ABERTO, x.REALIZADO,
           CAST(x.ABERTO + x.REALIZADO AS DECIMAL(18,2))                                     AS VALOR_AGENDA,
           CAST(CASE WHEN x.TIPO = 'P' THEN x.ABERTO + x.REALIZADO ELSE 0 END AS DECIMAL(18,2)) AS VALOR_D,
           CAST(CASE WHEN x.TIPO = 'R' THEN x.ABERTO + x.REALIZADO ELSE 0 END AS DECIMAL(18,2)) AS VALOR_C,
           CAST(CASE WHEN x.TIPO = 'P' THEN x.ABERTO ELSE 0 END AS DECIMAL(18,2))            AS ABERTO_D,
           CAST(CASE WHEN x.TIPO = 'R' THEN x.ABERTO ELSE 0 END AS DECIMAL(18,2))            AS ABERTO_C,
           x.PROJECAO, x.ID_OCORRENCIA, x.COMPETENCIA
    FROM (SELECT p.ID_PARCELA, p.ID_LANCAMENTO, l.TIPO, p.DT_VENCIMENTO, p.SITUACAO, l.PREVISAO, l.ID_EMPRESA, p.VALOR,
                 CAST(CASE WHEN p.SITUACAO IN ('ABERTA', 'PARCIAL') THEN ISNULL(p.SALDO, 0) ELSE 0 END AS DECIMAL(18,2)) AS ABERTO,
                 CAST(CASE WHEN ISNULL(@Realizado, 0) = 1 THEN ISNULL(p.VALOR_BAIXADO, 0) ELSE 0 END AS DECIMAL(18,2)) AS REALIZADO,
                 CAST(0 AS BIT) AS PROJECAO, CAST(NULL AS INT) AS ID_OCORRENCIA, CAST(NULL AS DATE) AS COMPETENCIA
          FROM FIN.Parcela p WITH (NOLOCK)
          INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
          WHERE p.DT_VENCIMENTO >= @De
            AND p.DT_VENCIMENTO <= @Ate
            AND (p.SITUACAO IN ('ABERTA', 'PARCIAL') OR (ISNULL(@Realizado, 0) = 1 AND p.SITUACAO = 'PAGA'))
            AND l.DT_EXCLUSAO IS NULL
            AND l.SITUACAO = 'ATIVO'
            AND ((l.TIPO = 'P' AND ISNULL(@VerPagar, 0) = 1) OR (l.TIPO = 'R' AND ISNULL(@VerReceber, 0) = 1))
            AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)

          UNION ALL

          -- Projeção das ocorrências mensais (P02e2): calculada na hora, nada gravado
          SELECT CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), d.TIPO, d.DT_VENCIMENTO, CAST('PROJECAO' AS VARCHAR(10)), CAST(0 AS BIT), o.ID_EMPRESA,
                 CAST(d.VALOR AS DECIMAL(18,2)), CAST(d.VALOR AS DECIMAL(18,2)), CAST(0 AS DECIMAL(18,2)),
                 CAST(1 AS BIT), d.ID_OCORRENCIA, d.COMPETENCIA
          FROM (SELECT CAST(SYSDATETIME() AS DATE) AS HOJE,
                       DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1) AS MES_ATUAL) h
          CROSS APPLY FIN.fn_FIN_Ocorrencia_Datas(
                          -- o vencimento pode cair até 12 meses depois da competência (MESES_VENCIMENTO)
                          CASE WHEN DATEADD(MONTH, -13, @De) > h.MES_ATUAL THEN DATEADD(MONTH, -13, @De) ELSE h.MES_ATUAL END,
                          @Ate) d
          INNER JOIN FIN.Ocorrencia o WITH (NOLOCK) ON o.ID_OCORRENCIA = d.ID_OCORRENCIA
          WHERE ISNULL(@Projecao, 0) = 1
            AND @Ate >= h.HOJE
            AND d.GERADA = 0
            AND d.PAUSADA = 0
            AND o.SITUACAO <> 'ENCERRADA'
            AND d.COMPETENCIA >= h.MES_ATUAL
            AND d.DT_VENCIMENTO >= @De
            AND d.DT_VENCIMENTO <= @Ate
            AND d.DT_VENCIMENTO >= h.HOJE
            AND ((d.TIPO = 'P' AND ISNULL(@VerPagar, 0) = 1) OR (d.TIPO = 'R' AND ISNULL(@VerReceber, 0) = 1))
            AND (@IdEmpresa IS NULL OR o.ID_EMPRESA = @IdEmpresa)) x
    WHERE x.ABERTO + x.REALIZADO <> 0;
GO
