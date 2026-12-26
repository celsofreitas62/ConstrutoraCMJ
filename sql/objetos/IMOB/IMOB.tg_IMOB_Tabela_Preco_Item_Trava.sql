/*******************************************************************************
  Objeto      : [IMOB].[tg_IMOB_Tabela_Preco_Item_Trava]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Preço nunca é apagado nem trocado (regra 4 do desenho I1): só o rascunho muda.
                As procedures já recusam antes; isto protege de script e de rotina nova.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [IMOB].[tg_IMOB_Tabela_Preco_Item_Trava]
ON [IMOB].[Tabela_Preco_Item]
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
