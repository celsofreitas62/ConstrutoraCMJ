/*******************************************************************************
  Objeto      : [FIN].[FIN_Conferencia_Situacao_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Quadro da tela Conferência diária (P25), 1 linha:
                última conferência, quantos casos em cada situação, data de corte,
                regras desligadas e se a rotina da madrugada está ligada.
                Permissão: VER em FIN_CONFERENCIA.
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Conferencia_Situacao_Obter]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Conferencia_Situacao_Obter]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CONFERENCIA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conferência diária.', 1;

        SELECT u.DT_RODADA, ISNULL(u.ORIGEM, '') AS ORIGEM, ISNULL(u.USUARIO, N'') AS USUARIO, ISNULL(u.QTD_NOVOS, 0) AS QTD_NOVOS, ISNULL(u.QTD_RESOLVIDOS, 0) AS QTD_RESOLVIDOS,
               (SELECT COUNT(*) FROM FIN.Conferencia_Caso c WITH (NOLOCK) WHERE c.SITUACAO = 'ABERTO')    AS QTD_ABERTOS,
               (SELECT COUNT(*) FROM FIN.Conferencia_Caso c WITH (NOLOCK) WHERE c.SITUACAO = 'IGNORADO')  AS QTD_IGNORADOS,
               TRY_CONVERT(DATE, SIS.fn_SIS_Parametro('FIN_CONF_A_PARTIR_DE')) AS DT_CORTE,
               CAST(ISNULL((SELECT STRING_AGG(r.NOME, N'; ') WITHIN GROUP (ORDER BY r.ORDEM) FROM FIN.fn_FIN_Conferencia_Regras() r WHERE r.LIGADA = 0), N'') AS NVARCHAR(1500)) AS REGRAS_DESLIGADAS,
               CAST(ISNULL((SELECT x.ATIVA FROM SIS.Rotina x WITH (NOLOCK) WHERE x.CODIGO = 'CONFERENCIA_DIARIA'), 0) AS BIT) AS ROTINA_LIGADA
        FROM (SELECT 1 AS UM) z
        OUTER APPLY (SELECT TOP (1) d.DT_RODADA, d.ORIGEM, d.USUARIO, d.QTD_NOVOS, d.QTD_RESOLVIDOS FROM FIN.Conferencia_Rodada d WITH (NOLOCK) ORDER BY d.ID_CONFERENCIA_RODADA DESC) u;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível ler a conferência. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
