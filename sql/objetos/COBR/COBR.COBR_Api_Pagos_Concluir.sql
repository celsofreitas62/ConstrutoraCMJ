/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Concluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Fim da consulta dos pagos de um convênio (B7e). Usada só pelo serviço.
                @Resultado:
                  OK           todos os dias foram consultados: próxima em COBR_API_PAGOS_MINUTOS;
                  SEM_LOGIN    o banco não aceitou o login, ou falta a credencial: volta em 10 minutos e
                               avisa (um e-mail por empresa e dia, o mesmo dos pedidos);
                  outro        falha: volta em 10, 20, 30... até 60 minutos; a partir de
                               COBR_API_FALHAS_AVISO seguidas, um e-mail por empresa e dia.
                Os dias já gravados não se perdem: a próxima consulta só repete a pergunta.
                Devolve 1 linha: SUCESSO, FALHAS. @Agora só para teste.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Concluir]
    @IdConvenio    INT,
    @IdRequisicao  UNIQUEIDENTIFIER,
    @Resultado     VARCHAR(12),
    @Mensagem      NVARCHAR(400) = N'',
    @Agora         DATETIME2(0)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Concluir]';
    DECLARE @Minutos    INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_MINUTOS'), 60);
    DECLARE @AvisoCom   INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_FALHAS_AVISO'), 3);
    DECLARE @Falhas     INT, @Login BIT = 0;

    BEGIN TRY
        SET @Agora     = ISNULL(@Agora, SYSDATETIME());
        SET @Resultado = UPPER(ISNULL(@Resultado, ''));
        SET @Minutos   = CASE WHEN @Minutos < 15 THEN 15 ELSE @Minutos END;
        SET @Mensagem  = LEFT(LTRIM(RTRIM(ISNULL(@Mensagem, N''))), 400);
        SET @Login     = CASE @Resultado WHEN 'SEM_LOGIN' THEN 1 ELSE 0 END;

        UPDATE a
           SET @Falhas = a.FALHAS = CASE @Resultado WHEN 'OK' THEN 0 WHEN 'SEM_LOGIN' THEN a.FALHAS ELSE a.FALHAS + 1 END,
               a.DT_PROXIMA = DATEADD(MINUTE, CASE @Resultado WHEN 'OK' THEN @Minutos WHEN 'SEM_LOGIN' THEN 10 ELSE CASE WHEN a.FALHAS >= 5 THEN 60 ELSE (a.FALHAS + 1) * 10 END END, @Agora),
               a.DT_ULTIMA_CERTA = CASE @Resultado WHEN 'OK' THEN @Agora ELSE a.DT_ULTIMA_CERTA END,
               a.DIA_CERTO = CASE @Resultado WHEN 'OK' THEN CONVERT(DATE, a.DT_CAPTURA) ELSE a.DIA_CERTO END,
               a.MENSAGEM = @Mensagem, a.DT_ALTERACAO = @Agora
        FROM COBR.Api_Pagos a WHERE a.ID_CONVENIO = @IdConvenio AND a.ID_REQUISICAO = @IdRequisicao;

        IF @Falhas IS NOT NULL AND (@Login = 1 OR (@Resultado <> 'OK' AND @AvisoCom > 0 AND @Falhas >= @AvisoCom))
            EXEC COBR.COBR_Api_Pagos_Avisar @IdConvenio = @IdConvenio, @Login = @Login;

        SELECT CAST(CASE WHEN @Falhas IS NULL THEN 0 ELSE 1 END AS BIT) AS SUCESSO, ISNULL(@Falhas, 0) AS FALHAS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Concluir', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
