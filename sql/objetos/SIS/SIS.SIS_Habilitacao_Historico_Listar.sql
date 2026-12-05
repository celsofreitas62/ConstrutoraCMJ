/*******************************************************************************
  Objeto      : [SIS].[SIS_Habilitacao_Historico_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Aba Histórico da tela Sistema › Módulos e telas (P30): quem
                ligou, desligou, deixou "só para teste" ou revisou cada módulo
                e tela, e quem marcou ou desmarcou usuário de teste, com o
                motivo (SIS.Habilitacao_Historico), mais nova primeiro.
                @Dias: só os últimos N dias (0 = tudo); @Busca: no nome,
                código, usuário ou motivo. No máximo 1000 linhas.
                Permissão: SIS_MODULO / VER.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Habilitacao_Historico_Listar @IdUsuario = 2, @Dias = 30;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Habilitacao_Historico_Listar]
    @IdUsuario INT,
    @Dias      INT           = 0,
    @Busca     NVARCHAR(100) = N''
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Habilitacao_Historico_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Desde      DATETIME2(0);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o histórico dos módulos.', 1;

        SET @Dias  = ISNULL(@Dias, 0);
        SET @Busca = LTRIM(RTRIM(ISNULL(@Busca, N'')));
        SET @Desde = CASE WHEN @Dias > 0 THEN DATEADD(DAY, -@Dias, CAST(CAST(SYSDATETIME() AS DATE) AS DATETIME2(0))) ELSE CAST('19000101' AS DATETIME2(0)) END;

        SET @EtapaAtual = 'Consulta';
        SELECT TOP (1000)
               h.DT_OPERACAO,
               h.USUARIO,
               CAST(CASE h.TIPO WHEN 'MODULO' THEN N'Módulo' WHEN 'TELA' THEN N'Tela' ELSE N'Usuário de teste' END AS NVARCHAR(30)) AS TIPO,
               h.CODIGO,
               h.NOME,
               CAST(CASE h.ACAO WHEN 'LIGOU'         THEN N'Ligou'
                                WHEN 'LIGOU_TESTE'   THEN N'Ligou só para teste'
                                WHEN 'DESLIGOU'      THEN N'Desligou'
                                WHEN 'SO_TESTE'      THEN N'Passou a ser só para teste'
                                WHEN 'LIBEROU_TODOS' THEN N'Liberou para todos'
                                WHEN 'REVISOU'       THEN N'Revisou (manteve como estava)'
                                WHEN 'MARCOU'        THEN N'Marcado como usuário de teste'
                                ELSE N'Deixou de ser usuário de teste' END AS NVARCHAR(60)) AS ACAO,
               h.ACAO AS ACAO_CODIGO,
               h.MOTIVO,
               h.JUNTO_COM
        FROM SIS.Habilitacao_Historico h WITH (NOLOCK)
        WHERE h.DT_OPERACAO >= @Desde
          AND (   @Busca = N''
               OR h.NOME    LIKE N'%' + @Busca + N'%'
               OR h.CODIGO  LIKE N'%' + @Busca + N'%'
               OR h.USUARIO LIKE N'%' + @Busca + N'%'
               OR h.MOTIVO  LIKE N'%' + @Busca + N'%')
        ORDER BY h.ID_HABILITACAO_HISTORICO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o histórico dos módulos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
