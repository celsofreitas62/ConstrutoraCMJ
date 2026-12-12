/*******************************************************************************
  Objeto      : [FIN].[FIN_Vencimento_Conferir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 12/12/2026
  Descrição   : Confere os vencimentos digitados na ficha do lançamento (P02g,
                teste da Renata, item 2.2): para cada data diz se é dia útil
                bancário, o motivo quando não é (sábado, domingo ou o nome do
                feriado) e a data sugerida pela regra do parâmetro
                FIN_VENC_NAO_UTIL_PAGAR (@Tipo P) ou FIN_VENC_NAO_UTIL_RECEBER
                (@Tipo R): PROXIMO, ANTERIOR ou MANTER (MANTER = não avisa).
                Só leitura. @Datas = datas aaaa-mm-dd separadas por vírgula
                (até 360). Permissão: VER em FIN_PAGAR / FIN_RECEBER.
                Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (12/12/2026) - Criação (P02g M3a).
  Homologação (LOCAL):
    -- EXEC FIN.FIN_Vencimento_Conferir @IdUsuario = 2, @Tipo = 'P', @Datas = '2026-12-25,2026-12-26,2026-12-28';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Vencimento_Conferir]
    @IdUsuario  INT,
    @Tipo       CHAR(1),
    @Datas      VARCHAR(4000)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Vencimento_Conferir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Regra      VARCHAR(8);

    BEGIN TRY
        SET @Tipo = UPPER(ISNULL(@Tipo, ''));
        IF @Tipo NOT IN ('P', 'R')
            THROW 50001, N'Tipo de lançamento inválido.', 1;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE WHEN @Tipo = 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver estes lançamentos.', 1;

        SET @Regra = UPPER(LTRIM(RTRIM(CAST(ISNULL(SIS.fn_SIS_Parametro(
                         CASE WHEN @Tipo = 'P' THEN 'FIN_VENC_NAO_UTIL_PAGAR' ELSE 'FIN_VENC_NAO_UTIL_RECEBER' END), N'') AS VARCHAR(8)))));
        IF @Regra NOT IN ('PROXIMO', 'ANTERIOR', 'MANTER') SET @Regra = 'PROXIMO';

        SET @EtapaAtual = 'Consulta';
        WITH D AS
        (
            SELECT DISTINCT TOP (360) TRY_CONVERT(DATE, LTRIM(RTRIM(s.value)), 23) AS DT
            FROM STRING_SPLIT(ISNULL(@Datas, ''), ',') s
            WHERE TRY_CONVERT(DATE, LTRIM(RTRIM(s.value)), 23) IS NOT NULL
        )
        SELECT CONVERT(CHAR(10), d.DT, 23)                                          AS DATA,
               SIS.fn_SIS_Dia_Util(d.DT, 'BANCO')                                   AS UTIL,
               CAST(@Regra AS VARCHAR(8))                                           AS REGRA,
               CONVERT(CHAR(10), SIS.fn_SIS_Dia_Util_Ajustar(d.DT, 'BANCO', CASE WHEN @Regra = 'MANTER' THEN 'PROXIMO' ELSE @Regra END), 23) AS SUGERIDA,
               CAST(CASE WHEN SIS.fn_SIS_Dia_Util(d.DT, 'BANCO') = 1 THEN N''
                         WHEN f.DESCRICAO IS NOT NULL THEN f.DESCRICAO
                         WHEN DATEDIFF(DAY, '19000107', d.DT) % 7 = 0 THEN N'domingo'
                         WHEN DATEDIFF(DAY, '19000107', d.DT) % 7 = 6 THEN N'sábado'
                         ELSE N'dia sem expediente bancário' END AS NVARCHAR(120)) AS MOTIVO
        FROM D d
        OUTER APPLY (SELECT TOP 1 x.DESCRICAO
                     FROM SIS.fn_SIS_Feriado_Datas(YEAR(d.DT), YEAR(d.DT)) x
                     WHERE x.DT = d.DT AND x.BANCO_FECHA = 1
                     ORDER BY x.DESCRICAO) f
        ORDER BY d.DT;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível conferir os vencimentos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
