/*******************************************************************************
  Objeto      : [FIN].[tg_FIN_Lancamento_Boleto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Trava do P16 no banco de dados (boleto, B1c): lançamento com boleto
                ATIVO não muda de cliente nem de empresa, não é cancelado, não vai para
                a lixeira e não vira previsão nem só contábil. Observação, anexos,
                histórico, documento, conta do plano e centro de custo da mesma empresa
                continuam livres.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [FIN].[tg_FIN_Lancamento_Boleto]
ON [FIN].[Lancamento]
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM deleted) RETURN;
    IF EXISTS (SELECT 1 FROM inserted) AND NOT (UPDATE(ID_PESSOA) OR UPDATE(ID_EMPRESA) OR UPDATE(SITUACAO) OR UPDATE(DT_EXCLUSAO) OR UPDATE(PREVISAO) OR UPDATE(INTEGRACAO)) RETURN;

    IF EXISTS (SELECT 1
               FROM deleted d
               INNER JOIN COBR.Boleto b ON b.ID_LANCAMENTO = d.ID_LANCAMENTO AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
               LEFT  JOIN inserted i    ON i.ID_LANCAMENTO = d.ID_LANCAMENTO
               WHERE i.ID_LANCAMENTO IS NULL OR ISNULL(i.ID_PESSOA, 0) <> ISNULL(d.ID_PESSOA, 0) OR i.ID_EMPRESA <> d.ID_EMPRESA
                  OR (i.SITUACAO = 'CANCELADO' AND d.SITUACAO <> 'CANCELADO') OR (i.DT_EXCLUSAO IS NOT NULL AND d.DT_EXCLUSAO IS NULL)
                  OR (i.PREVISAO = 1 AND d.PREVISAO = 0) OR (i.INTEGRACAO = 'SO_CONTABIL' AND d.INTEGRACAO <> 'SO_CONTABIL'))
        THROW 50016, N'Lançamento com boleto ativo: cancele o boleto ou peça a baixa ao banco antes de alterar.', 1;
END;
GO
