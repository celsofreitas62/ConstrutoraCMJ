/*******************************************************************************
  Objeto      : [FIN].[tg_FIN_Baixa_Boleto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Recebimento de parcela com boleto ATIVO (P16, B1c; regra aprovada pelo
                Celso em 22/12/2026), por qualquer caminho de baixa:
                  - o boleto não foi ao banco (ou é de homologação): CANCELADO;
                  - já foi e a baixa é de outra forma (PIX, dinheiro...): BAIXA_PEDIDA,
                    para o cliente não pagar duas vezes;
                  - já foi e a baixa é com a forma BOLETO: LIQUIDADO (foi pago por ele).
                O retorno do banco (B4c) marca LIQUIDADO o boleto pago antes de gravar a
                baixa. Se a parcela tem OUTRO boleto valendo, é ele que muda aqui: não foi
                pago, então é cancelado ou vai para BAIXA_PEDIDA, mesmo com a forma BOLETO.
                O mesmo vale para o boleto de fora do SisCMJ (COBR_Retorno_De_Fora_Baixar).
                Estornar a baixa não reativa o boleto, mas devolve para PENDENTE o pagamento de
                boleto de fora ligado a ela: a pessoa pode escolher a parcela certa.
                Automação de integridade: erro registra e relança (regra 18).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1c).
    v1.1 (23/12/2026) - B4c: outro boleto da parcela paga pelo retorno do banco.
    v1.2 (23/12/2026) - B4d1: boleto de fora (baixa e estorno).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [FIN].[tg_FIN_Baixa_Boleto]
ON [FIN].[Baixa]
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NOT NULL OR i.VALOR_PRINCIPAL > 0) RETURN;

    BEGIN TRY
        UPDATE r
           SET r.SITUACAO = 'PENDENTE', r.CODIGO = '', r.ID_PARCELA = NULL, r.ID_BAIXA = NULL,
               r.MENSAGEM = N'Boleto emitido fora do SisCMJ. A baixa foi estornada: escolha a parcela de novo.',
               r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = i.USUARIO_CRIACAO
        FROM COBR.Retorno_Item r INNER JOIN inserted i ON i.ID_BAIXA_ESTORNADA = r.ID_BAIXA
        WHERE r.ACAO = 'DE_FORA';

        UPDATE b
           SET b.SITUACAO = n.NOVA,
               b.MOTIVO_SITUACAO = CASE WHEN r.OUTRO = 1 THEN N'Parcela paga por outro boleto.' ELSE CASE n.NOVA WHEN 'LIQUIDADO' THEN N'Recebimento baixado com a forma Boleto.'
                                               WHEN 'CANCELADO' THEN N'Parcela recebida antes de o boleto ir ao banco.'
                                               ELSE N'Parcela recebida por fora do boleto (' + CONVERT(NVARCHAR(12), x.FORMA) + N').' END END,
               b.DT_ALTERACAO = SYSDATETIME(),
               b.USUARIO_ALTERACAO = x.USUARIO_CRIACAO
        FROM COBR.Boleto b
        INNER JOIN (SELECT i.ID_PARCELA, MAX(i.FORMA) AS FORMA, MAX(CASE WHEN i.FORMA = 'BOLETO' THEN 1 ELSE 0 END) AS PELO_BOLETO, MAX(i.USUARIO_CRIACAO) AS USUARIO_CRIACAO
                    FROM inserted i
                    WHERE i.ID_BAIXA_ESTORNADA IS NULL AND i.VALOR_PRINCIPAL > 0
                    GROUP BY i.ID_PARCELA) x ON x.ID_PARCELA = b.ID_PARCELA
        -- pagamento do banco sendo baixado agora (COBR_Retorno_Baixar) por outro boleto da mesma parcela
        CROSS APPLY (SELECT CASE WHEN x.PELO_BOLETO = 1
                                      AND EXISTS (SELECT 1 FROM COBR.Boleto o INNER JOIN COBR.Retorno_Item i ON i.ID_BOLETO = o.ID_BOLETO
                                                  WHERE o.ID_PARCELA = b.ID_PARCELA AND o.ID_BOLETO <> b.ID_BOLETO AND o.SITUACAO = 'LIQUIDADO'
                                                    AND i.ACAO = 'PAGAR' AND i.SITUACAO = 'PENDENTE' AND i.CODIGO = '')
                                      -- boleto de fora: a parcela só fica no item PENDENTE durante a baixa dele
                                      OR x.PELO_BOLETO = 1 AND EXISTS (SELECT 1 FROM COBR.Retorno_Item f WHERE f.ID_PARCELA = b.ID_PARCELA AND f.ACAO = 'DE_FORA' AND f.SITUACAO = 'PENDENTE') THEN 1 ELSE 0 END AS OUTRO) r
        CROSS APPLY (SELECT CASE WHEN b.SITUACAO = 'EMITIDO' OR b.HOMOLOGACAO = 1 THEN 'CANCELADO'
                                 WHEN x.PELO_BOLETO = 1 AND r.OUTRO = 0 THEN 'LIQUIDADO' ELSE 'BAIXA_PEDIDA' END AS NOVA) n
        WHERE b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') AND b.SITUACAO <> n.NOVA;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[FIN].[tg_FIN_Baixa_Boleto]', N'Boleto da parcela recebida', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
