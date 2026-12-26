/*******************************************************************************
  Objeto      : [IMOB].[tg_IMOB_Condicao_Trava]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : A condição de uma tabela que já valeu não muda: só a do rascunho.
                As procedures já recusam antes; isto protege de script e de rotina nova.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [IMOB].[tg_IMOB_Condicao_Trava]
ON [IMOB].[Condicao]
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (SELECT 1 FROM (SELECT i.ID_TABELA_PRECO AS ID FROM inserted i UNION SELECT d.ID_TABELA_PRECO FROM deleted d) x
               INNER JOIN IMOB.Tabela_Preco t ON t.ID_TABELA_PRECO = x.ID
               WHERE t.SITUACAO <> 'RASCUNHO')
        THROW 50001, N'A tabela de preços já valeu ou foi cancelada: preço e condição não mudam. Crie outra tabela.', 1;
END;
GO
