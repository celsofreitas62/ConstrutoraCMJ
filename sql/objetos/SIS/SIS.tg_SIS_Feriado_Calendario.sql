/*******************************************************************************
  Objeto      : [SIS].[tg_SIS_Feriado_Calendario]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Toda inclusão, alteração ou exclusão em SIS.Feriado refaz o
                SIS.Calendario na mesma transação (P01): o calendário nunca
                fica diferente dos feriados. Integridade: se a geração falhar,
                a mudança do feriado é desfeita (PADRAO_SQL regra 18).

  Changelog:
    v1.0 (05/12/2026) - Criação (P01a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [SIS].[tg_SIS_Feriado_Calendario]
ON [SIS].[Feriado]
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    EXEC SIS.SIS_Calendario_Gerar;
END;
GO
