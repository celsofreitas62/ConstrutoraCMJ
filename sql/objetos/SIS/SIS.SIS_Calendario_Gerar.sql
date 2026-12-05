/*******************************************************************************
  Objeto      : [SIS].[SIS_Calendario_Gerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Refaz o SIS.Calendario (P01): um dia por linha, de 1º/jan de
                CALENDARIO_ANO_INICIAL até 31/dez do ano atual +
                CALENDARIO_ANOS_FRENTE, com os feriados de
                SIS.fn_SIS_Feriado_Datas (fonte única). Só grava o que mudou
                (linhas já certas ficam como estão) e tira os dias fora da
                faixa. Chamada pela trigger tg_SIS_Feriado_Calendario (toda
                mudança de feriado), pela carga dos feriados e, a partir da
                P01b, pela tela e ao mudar um parâmetro CALENDARIO_*.
                Automação: em erro registra em SIS.Log_Erro e relança
                (PADRAO_SQL regra 18). Pode ser chamada dentro de outra
                transação (regra 17). Sem resultado em tela (é chamada por
                trigger); devolve @QtdAlterados.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).

  Homologação:
    -- DECLARE @q INT; EXEC SIS.SIS_Calendario_Gerar @QtdAlterados = @q OUTPUT; SELECT @q;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Calendario_Gerar]
    @QtdAlterados INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc         NVARCHAR(128) = N'[SIS].[SIS_Calendario_Gerar]';
    DECLARE @EtapaAtual       VARCHAR(100)  = 'Faixa';
    DECLARE @TranCountEntrada INT           = @@TRANCOUNT;
    DECLARE @AnoIni           INT           = SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_ANO_INICIAL');
    DECLARE @AnosFrente       INT           = SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_ANOS_FRENTE');
    DECLARE @SabadoEmpresa    BIT           = SIS.fn_SIS_Parametro_SN('CALENDARIO_SABADO_EMPRESA');
    DECLARE @AnoFim           INT;
    DECLARE @DtIni            DATE;
    DECLARE @DtFim            DATE;
    DECLARE @Agora            DATETIME2(0)  = SYSDATETIME();

    SET @QtdAlterados = 0;
    DROP TABLE IF EXISTS #Cal;

    BEGIN TRY
        IF @AnoIni < 1900 OR @AnoIni > YEAR(@Agora) SET @AnoIni = 2000;
        IF @AnosFrente < 1 OR @AnosFrente > 100     SET @AnosFrente = 15;
        SET @AnoFim = YEAR(@Agora) + @AnosFrente;
        SET @DtIni  = DATEFROMPARTS(@AnoIni, 1, 1);
        SET @DtFim  = DATEFROMPARTS(@AnoFim, 12, 31);

        SET @EtapaAtual = 'Cálculo dos dias';
        WITH Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
        Num AS (
            SELECT a.n * 10000 + b.n * 1000 + c.n * 100 + d.n * 10 + e.n AS n
            FROM Digito a CROSS JOIN Digito b CROSS JOIN Digito c CROSS JOIN Digito d CROSS JOIN Digito e
            WHERE a.n * 10000 + b.n * 1000 + c.n * 100 + d.n * 10 + e.n <= DATEDIFF(DAY, @DtIni, @DtFim)
        ),
        Fer AS (
            SELECT f.DT,
                   STRING_AGG(CAST(f.DESCRICAO AS NVARCHAR(MAX)), N' / ') WITHIN GROUP (ORDER BY f.DESCRICAO) AS FERIADO,
                   MAX(CAST(f.BANCO_FECHA AS INT))   AS FB,
                   MAX(CAST(f.EMPRESA_FECHA AS INT)) AS FE
            FROM SIS.fn_SIS_Feriado_Datas(@AnoIni, @AnoFim) f
            GROUP BY f.DT
        )
        SELECT d.DT,
               CAST(YEAR(d.DT) AS SMALLINT)                                 AS ANO,
               CAST(MONTH(d.DT) AS TINYINT)                                 AS MES,
               w.DIA_SEMANA,
               CAST(LEFT(ISNULL(fe.FERIADO, N''), 200) AS NVARCHAR(200))    AS FERIADO,
               CAST(ISNULL(fe.FB, 0) AS BIT)                                AS FECHA_BANCO,
               CAST(ISNULL(fe.FE, 0) AS BIT)                                AS FECHA_EMPRESA,
               CAST(CASE WHEN w.DIA_SEMANA IN (1, 7) OR ISNULL(fe.FB, 0) = 1 THEN 0 ELSE 1 END AS BIT) AS UTIL_BANCO,
               CAST(CASE WHEN w.DIA_SEMANA = 1
                           OR (w.DIA_SEMANA = 7 AND @SabadoEmpresa = 0)
                           OR ISNULL(fe.FE, 0) = 1 THEN 0 ELSE 1 END AS BIT)       AS UTIL_EMPRESA
        INTO #Cal
        FROM Num
        CROSS APPLY (SELECT DATEADD(DAY, Num.n, @DtIni) AS DT) d
        CROSS APPLY (SELECT CAST(DATEDIFF(DAY, '19000107', d.DT) % 7 + 1 AS TINYINT) AS DIA_SEMANA) w
        LEFT JOIN Fer fe ON fe.DT = d.DT;

        SET @EtapaAtual = 'Gravação';
        IF @TranCountEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION CalendarioGerar;

            DELETE c
            FROM SIS.Calendario c
            WHERE c.DT < @DtIni OR c.DT > @DtFim;
            SET @QtdAlterados += @@ROWCOUNT;

            UPDATE c
               SET c.ANO           = n.ANO,
                   c.MES           = n.MES,
                   c.DIA_SEMANA    = n.DIA_SEMANA,
                   c.FERIADO       = n.FERIADO,
                   c.FECHA_BANCO   = n.FECHA_BANCO,
                   c.FECHA_EMPRESA = n.FECHA_EMPRESA,
                   c.UTIL_BANCO    = n.UTIL_BANCO,
                   c.UTIL_EMPRESA  = n.UTIL_EMPRESA,
                   c.DT_GERACAO    = @Agora
            FROM SIS.Calendario c
            INNER JOIN #Cal n ON n.DT = c.DT
            WHERE c.FERIADO COLLATE Latin1_General_BIN2 <> n.FERIADO COLLATE Latin1_General_BIN2
               OR c.FECHA_BANCO <> n.FECHA_BANCO OR c.FECHA_EMPRESA <> n.FECHA_EMPRESA
               OR c.UTIL_BANCO <> n.UTIL_BANCO OR c.UTIL_EMPRESA <> n.UTIL_EMPRESA
               OR c.DIA_SEMANA <> n.DIA_SEMANA;
            SET @QtdAlterados += @@ROWCOUNT;

            INSERT INTO SIS.Calendario (DT, ANO, MES, DIA_SEMANA, FERIADO, FECHA_BANCO, FECHA_EMPRESA, UTIL_BANCO, UTIL_EMPRESA, DT_GERACAO)
            SELECT n.DT, n.ANO, n.MES, n.DIA_SEMANA, n.FERIADO, n.FECHA_BANCO, n.FECHA_EMPRESA, n.UTIL_BANCO, n.UTIL_EMPRESA, @Agora
            FROM #Cal n
            WHERE NOT EXISTS (SELECT 1 FROM SIS.Calendario c WHERE c.DT = n.DT);
            SET @QtdAlterados += @@ROWCOUNT;

        IF @TranCountEntrada = 0 COMMIT TRANSACTION;

        DROP TABLE IF EXISTS #Cal;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (@TranCountEntrada = 0 AND @@TRANCOUNT > 0)
            ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1 AND @TranCountEntrada > 0
            ROLLBACK TRANSACTION CalendarioGerar;

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Cal;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO
