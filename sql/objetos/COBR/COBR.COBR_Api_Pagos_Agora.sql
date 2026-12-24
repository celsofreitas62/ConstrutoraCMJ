/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Agora]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Botão "Consultar agora" (B7f): pede a consulta dos boletos pagos de um convênio sem esperar a
                hora marcada. Só adianta a DT_PROXIMA; quem pergunta ao banco é o serviço
                (Infra/SicrediPagamentos.cs). Fora do horário dos parâmetros COBR_API_PAGOS_INICIO e _FIM, recusa.
                Permissão: IMPORTAR em COBR_BOLETO. Devolve 1 linha: SUCESSO, MENSAGEM, ID.
                @Agora só para teste.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7f).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Agora]
    @IdUsuario   INT,
    @IdConvenio  INT,
    @Agora       DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Agora]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Inicio     TIME(0) = ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_API_PAGOS_INICIO')), '07:00');
    DECLARE @Fim        TIME(0) = ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_API_PAGOS_FIM')), '20:00');

    BEGIN TRY
        SET @Agora = ISNULL(@Agora, SYSDATETIME());
        SET @Recusa = CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0 THEN N'Você não tem permissão para consultar os boletos pagos.'
                           WHEN NOT EXISTS (SELECT 1 FROM COBR.fn_COBR_Api_Pagos_Convenios() q WHERE q.ID_CONVENIO = @IdConvenio) THEN N'Esta empresa não usa a API do Sicredi em produção.'
                           WHEN SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA') = 0 OR ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_MINUTOS'), 60) <= 0
                                THEN N'A consulta dos boletos pagos está desligada (parâmetros COBR_API_LIGADA e COBR_API_PAGOS_MINUTOS).'
                           WHEN CONVERT(TIME(0), @Agora) NOT BETWEEN @Inicio AND @Fim
                                THEN N'O sistema só consulta os boletos pagos das ' + CONVERT(NVARCHAR(5), @Inicio, 108) + N' às ' + CONVERT(NVARCHAR(5), @Fim, 108) + N'. Nenhum pagamento se perde: eles entram na próxima consulta.'
                           ELSE N'' END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            INSERT INTO COBR.Api_Pagos (ID_CONVENIO)
            SELECT @IdConvenio WHERE NOT EXISTS (SELECT 1 FROM COBR.Api_Pagos a WITH (UPDLOCK, HOLDLOCK) WHERE a.ID_CONVENIO = @IdConvenio);
            UPDATE a SET a.DT_PROXIMA = @Agora
            FROM COBR.Api_Pagos a WHERE a.ID_CONVENIO = @IdConvenio AND a.DT_PROXIMA > @Agora;
            COMMIT TRANSACTION;
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO, CAST(CASE WHEN @Recusa = N'' THEN N'Consulta pedida.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível pedir a consulta. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END CATCH;
END;
GO
