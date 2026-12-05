/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Previa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : "Próximos vencimentos" da ficha (P02): as próximas @Qtd
                competências da ocorrência a partir do mês atual (ou de
                COMPETENCIA_INICIO, se for depois), com o vencimento já
                ajustado ao dia útil, marcando as já geradas e as pausadas.
                Fonte única FIN.fn_FIN_Ocorrencia_Datas. Também serve para a
                ficha ainda não gravada: com @IdOcorrencia nulo, calcula pela
                regra informada (FIN.fn_FIN_Ocorrencia_Serie), sem gravar nada.
                Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Previa_Listar]
    @IdUsuario          INT,
    @IdOcorrencia       INT          = NULL,
    @Qtd                INT          = 12,
    -- Simulação (ficha ainda não gravada ou regra sendo mudada)
    @Tipo               CHAR(1)      = NULL,
    @Frequencia         VARCHAR(10)  = NULL,
    @DiaVencimento      TINYINT      = NULL,
    @MesesVencimento    TINYINT      = NULL,
    @AjusteDiaUtil      VARCHAR(9)   = NULL,
    @CompetenciaInicio  DATE         = NULL,
    @CompetenciaFim     DATE         = NULL,
    @QtdVezes           SMALLINT     = NULL,
    @Valor              DECIMAL(18,2)= NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @MesAtual DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
    DECLARE @De DATE;
    DECLARE @r TABLE (COMPETENCIA DATE, NUMERO INT, DT_VENCIMENTO_BASE DATE, DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), PAUSADA BIT, GERADA BIT);

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver as ocorrências mensais.', 1;

    SET @Qtd = CASE WHEN @Qtd BETWEEN 1 AND 120 THEN @Qtd ELSE 12 END;

    IF @IdOcorrencia IS NOT NULL
    BEGIN
        SELECT @De = CASE WHEN o.COMPETENCIA_INICIO > @MesAtual THEN o.COMPETENCIA_INICIO ELSE @MesAtual END
        FROM FIN.Ocorrencia o WHERE o.ID_OCORRENCIA = @IdOcorrencia;
        IF @De IS NULL THROW 50001, N'Ocorrência mensal não encontrada.', 1;

        SELECT TOP (@Qtd) d.COMPETENCIA, d.NUMERO, d.DT_VENCIMENTO_BASE, d.DT_VENCIMENTO, d.VALOR, d.PAUSADA, d.GERADA
        FROM FIN.fn_FIN_Ocorrencia_Datas(@De, DATEADD(MONTH, @Qtd * 12, @De)) d
        WHERE d.ID_OCORRENCIA = @IdOcorrencia
        ORDER BY d.COMPETENCIA;
        RETURN;
    END;

    -- Simulação (ficha ainda não gravada): calcula pela regra informada, sem gravar nada
    IF @Tipo NOT IN ('P', 'R') OR @CompetenciaInicio IS NULL OR @DiaVencimento NOT BETWEEN 1 AND 31
    BEGIN
        SELECT * FROM @r;
        RETURN;
    END;
    SET @CompetenciaInicio = DATEADD(DAY, 1 - DAY(@CompetenciaInicio), @CompetenciaInicio);
    SET @CompetenciaFim    = CASE WHEN @CompetenciaFim IS NULL THEN NULL ELSE DATEADD(DAY, 1 - DAY(@CompetenciaFim), @CompetenciaFim) END;
    SET @De = CASE WHEN @CompetenciaInicio > @MesAtual THEN @CompetenciaInicio ELSE @MesAtual END;

    SELECT TOP (@Qtd) s.COMPETENCIA, s.NUMERO, s.DT_VENCIMENTO_BASE, s.DT_VENCIMENTO,
           CAST(ISNULL(@Valor, 0) AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PAUSADA, CAST(0 AS BIT) AS GERADA
    FROM FIN.fn_FIN_Ocorrencia_Serie(@Tipo, @Frequencia, @DiaVencimento, @MesesVencimento, @AjusteDiaUtil,
                                     @CompetenciaInicio, @CompetenciaFim, @QtdVezes, @De, DATEADD(MONTH, @Qtd * 12, @De)) s
    ORDER BY s.COMPETENCIA;
END;
GO
