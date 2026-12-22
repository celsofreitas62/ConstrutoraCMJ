/*******************************************************************************
  Objeto      : [FIN].[tg_FIN_Baixa_Recibo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Cancela o recibo quando uma das baixas dele é estornada (ou
                apagada, no "Desfazer retorno" do arquivo morto) (P29). Vale para
                qualquer caminho de estorno. O número não é reaproveitado; as
                baixas que sobrarem podem ganhar um recibo novo.
                Automação de integridade: erro registra e relança (regra 18).
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [FIN].[tg_FIN_Baixa_Recibo]
ON [FIN].[Baixa]
AFTER INSERT, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NOT NULL)
       AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    BEGIN TRY
        UPDATE r
           SET r.SITUACAO = 'CANCELADO',
               r.DT_CANCELAMENTO = SYSDATETIME(),
               r.USUARIO_CANCELAMENTO = ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME()),
               r.MOTIVO_CANCELAMENTO = CASE WHEN EXISTS (SELECT 1 FROM deleted) THEN N'Baixa desfeita.' ELSE N'Baixa estornada.' END,
               r.DT_ALTERACAO = SYSDATETIME(),
               r.USUARIO_ALTERACAO = ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())
        FROM FIN.Recibo r
        WHERE r.SITUACAO = 'EMITIDO'
          AND EXISTS (SELECT 1
                      FROM FIN.Recibo_Item ri
                      INNER JOIN (SELECT i.ID_BAIXA_ESTORNADA AS ID_BAIXA FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NOT NULL
                                  UNION ALL
                                  SELECT d.ID_BAIXA FROM deleted d) x ON x.ID_BAIXA = ri.ID_BAIXA
                      WHERE ri.ID_RECIBO = r.ID_RECIBO);
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[FIN].[tg_FIN_Baixa_Recibo]', N'Cancelar recibo', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
