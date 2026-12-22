/*******************************************************************************
  Objeto      : [COBR].[tg_COBR_Boleto_Historico]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Grava a linha do tempo do boleto (B1b): emissão e cada mudança de
                SITUACAO. Automação de integridade: erro registra e relança (regra 18).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [COBR].[tg_COBR_Boleto_Historico]
ON [COBR].[Boleto]
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(SITUACAO) RETURN;

    BEGIN TRY
        INSERT INTO COBR.Boleto_Historico (ID_BOLETO, SITUACAO_ANTES, SITUACAO_DEPOIS, MOTIVO, USUARIO_CRIACAO)
        SELECT i.ID_BOLETO, ISNULL(d.SITUACAO, ''), i.SITUACAO, CASE WHEN d.ID_BOLETO IS NULL THEN N'Boleto emitido.' ELSE i.MOTIVO_SITUACAO END,
               ISNULL(ISNULL(CASE WHEN d.ID_BOLETO IS NULL THEN i.USUARIO_CRIACAO ELSE i.USUARIO_ALTERACAO END, CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO'))), SUSER_SNAME())
        FROM inserted i
        LEFT JOIN deleted d ON d.ID_BOLETO = i.ID_BOLETO
        WHERE d.ID_BOLETO IS NULL OR d.SITUACAO <> i.SITUACAO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[COBR].[tg_COBR_Boleto_Historico]', N'Histórico do boleto', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
