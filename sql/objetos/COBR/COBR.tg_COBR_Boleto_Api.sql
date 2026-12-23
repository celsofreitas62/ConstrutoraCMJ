/*******************************************************************************
  Objeto      : [COBR].[tg_COBR_Boleto_Api]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Põe na fila da API do Sicredi o que o boleto do canal API precisa (B7a), qualquer que seja
                o caminho da mudança (tela, recebimento por fora, estorno):
                - boleto novo: pedido REGISTRAR;
                - BAIXA_PEDIDA: pedido BAIXAR; registro parado com erro volta para a fila, para se
                  saber se o banco tem o boleto;
                - encerrado: os pedidos que esperavam são cancelados.
                Boleto do canal CNAB 240 não passa por aqui.
                Automação de integridade: erro registra e relança (regra 18).
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [COBR].[tg_COBR_Boleto_Api]
ON [COBR].[Boleto]
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(SITUACAO) OR NOT EXISTS (SELECT 1 FROM inserted i WHERE i.CANAL = 'API') RETURN;

    BEGIN TRY
        INSERT INTO COBR.Api_Pedido (ID_BOLETO, TIPO)
        SELECT i.ID_BOLETO, 'REGISTRAR'
        FROM inserted i
        LEFT JOIN deleted d ON d.ID_BOLETO = i.ID_BOLETO
        WHERE i.CANAL = 'API' AND i.SITUACAO = 'EMITIDO' AND d.ID_BOLETO IS NULL
        ORDER BY i.ID_BOLETO;

        UPDATE p
           SET p.STATUS = 'PENDENTE', p.CONSULTAR_ANTES = p.TEVE_INCERTO, p.PROXIMA_TENTATIVA = SYSDATETIME(), p.DT_ALTERACAO = SYSDATETIME(),
               p.TENTATIVAS = CASE WHEN p.STATUS = 'ERRO' THEN 0 ELSE p.TENTATIVAS END
        FROM COBR.Api_Pedido p
        INNER JOIN inserted i ON i.ID_BOLETO = p.ID_BOLETO
        INNER JOIN deleted d  ON d.ID_BOLETO = i.ID_BOLETO
        WHERE i.CANAL = 'API' AND i.SITUACAO = 'BAIXA_PEDIDA' AND d.SITUACAO <> i.SITUACAO AND p.TIPO = 'REGISTRAR' AND p.STATUS IN ('PENDENTE', 'ERRO');

        INSERT INTO COBR.Api_Pedido (ID_BOLETO, TIPO)
        SELECT i.ID_BOLETO, 'BAIXAR'
        FROM inserted i
        LEFT JOIN deleted d ON d.ID_BOLETO = i.ID_BOLETO
        WHERE i.CANAL = 'API' AND i.SITUACAO = 'BAIXA_PEDIDA' AND ISNULL(d.SITUACAO, '') <> i.SITUACAO
          AND NOT EXISTS (SELECT 1 FROM COBR.Api_Pedido x WHERE x.ID_BOLETO = i.ID_BOLETO AND x.TIPO = 'BAIXAR' AND x.STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO'))
        ORDER BY i.ID_BOLETO;

        UPDATE p
           SET p.STATUS = 'CANCELADO', p.MENSAGEM = N'Boleto encerrado antes deste pedido.', p.DT_CONCLUSAO = SYSDATETIME(), p.DT_ALTERACAO = SYSDATETIME()
        FROM COBR.Api_Pedido p
        INNER JOIN inserted i ON i.ID_BOLETO = p.ID_BOLETO
        WHERE i.CANAL = 'API' AND i.SITUACAO IN ('RECUSADO', 'LIQUIDADO', 'BAIXADO', 'CANCELADO') AND p.STATUS IN ('PENDENTE', 'ERRO');
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[COBR].[tg_COBR_Boleto_Api]', N'Fila da API do Sicredi', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
