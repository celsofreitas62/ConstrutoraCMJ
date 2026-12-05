/*******************************************************************************
  Objeto      : [SIS].[SIS_Calendario_Situacao_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Quadro "Calendário de dias úteis" da tela de Feriados (P01b):
                faixa guardada pronta (DT_INICIO..DT_FIM), quantos anos à
                frente do atual, aviso quando estiver abaixo de
                CALENDARIO_AVISO_ANOS (a rotina mensal deveria ter estendido),
                última geração e a rotina CALENDARIO_ESTENDER (ativa e próxima
                execução). PODE_REFAZER: administradores (nível 1 ou 2).
                Padrão "Listar": THROW 50001 sem permissão.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01b; aviso aprovado pelo Celso).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Calendario_Situacao_Obter]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Inicio   DATE, @Fim DATE, @Geracao DATETIME2(0);
    DECLARE @AnoAtual INT = YEAR(SYSDATETIME());
    DECLARE @Minimo   INT = SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_AVISO_ANOS');

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_FERIADO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os feriados.', 1;

    SELECT @Inicio = MIN(c.DT), @Fim = MAX(c.DT), @Geracao = MAX(c.DT_GERACAO)
    FROM SIS.Calendario c WITH (NOLOCK);

    SELECT @Inicio                                                                         AS DT_INICIO,
           @Fim                                                                            AS DT_FIM,
           CAST(ISNULL(YEAR(@Fim) - @AnoAtual, 0) AS INT)                                  AS ANOS_FRENTE,
           @Minimo                                                                         AS ANOS_MINIMO,
           CAST(CASE WHEN @Fim IS NULL OR (@Minimo > 0 AND YEAR(@Fim) - @AnoAtual < @Minimo) THEN 1 ELSE 0 END AS BIT) AS AVISO,
           CAST(CASE WHEN @Fim IS NULL THEN N'O calendário de dias úteis está vazio. As datas são calculadas na hora (mais devagar): clique em "Refazer calendário".'
                     WHEN @Minimo > 0 AND YEAR(@Fim) - @AnoAtual < @Minimo
                          THEN N'O calendário pronto vai só até ' + CONVERT(NVARCHAR(10), @Fim, 103) + N' (menos de ' + CAST(@Minimo AS NVARCHAR(5))
                             + N' anos à frente). Confira a rotina "Calendário: estender" e clique em "Refazer calendário". As datas depois disso continuam certas, só calculadas na hora.'
                     ELSE N'' END AS NVARCHAR(400))                                        AS MENSAGEM_AVISO,
           @Geracao                                                                        AS DT_GERACAO,
           CAST(CASE WHEN SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) >= 1 THEN 1 ELSE 0 END AS BIT) AS PODE_REFAZER,
           CAST(ISNULL(r.ATIVA, 0) AS BIT)                                                 AS ROTINA_ATIVA,
           r.PROXIMA_EXECUCAO                                                              AS ROTINA_PROXIMA,
           r.ULTIMA_EXECUCAO                                                               AS ROTINA_ULTIMA,
           CAST(ISNULL(r.ULTIMO_RESULTADO, '') AS VARCHAR(10))                             AS ROTINA_RESULTADO
    FROM (SELECT 1 AS UM) u
    LEFT JOIN SIS.Rotina r WITH (NOLOCK) ON r.CODIGO = 'CALENDARIO_ESTENDER';
END;
GO
