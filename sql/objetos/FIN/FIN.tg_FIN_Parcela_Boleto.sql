/*******************************************************************************
  Objeto      : [FIN].[tg_FIN_Parcela_Boleto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Trava do P16 no banco de dados (boleto, B1c): parcela com boleto ATIVO
                não muda de valor nem de vencimento, não é cancelada nem apagada,
                qualquer que seja a tela ou rotina. As telas recusam antes, com a frase
                da COBR.fn_COBR_Lancamento_Boletos; aqui é a última defesa.
                Baixa, situação paga/parcial e numeração continuam livres.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [FIN].[tg_FIN_Parcela_Boleto]
ON [FIN].[Parcela]
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    IF EXISTS (SELECT 1 FROM inserted) AND NOT (UPDATE(VALOR) OR UPDATE(DT_VENCIMENTO) OR UPDATE(SITUACAO)) RETURN;

    IF EXISTS (SELECT 1
               FROM deleted d
               INNER JOIN COBR.Boleto b ON b.ID_PARCELA = d.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
               LEFT  JOIN inserted i    ON i.ID_PARCELA = d.ID_PARCELA
               WHERE i.ID_PARCELA IS NULL OR i.VALOR <> d.VALOR OR i.DT_VENCIMENTO <> d.DT_VENCIMENTO
                  OR (i.SITUACAO = 'CANCELADA' AND d.SITUACAO <> 'CANCELADA'))
        THROW 50016, N'Parcela com boleto ativo: cancele o boleto ou peça a baixa ao banco antes de alterar.', 1;
END;
GO
