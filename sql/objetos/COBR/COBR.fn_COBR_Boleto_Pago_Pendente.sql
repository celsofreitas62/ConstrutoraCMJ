/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Pago_Pendente]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Boleto que o banco já informou como pago e que ainda não baixou no contas a
                receber (retorno gravado, pagamento pendente): TEXTO diz por quê (crédito
                futuro ou o motivo da recusa). Sem linha = não há pagamento pendente. Regra
                única da lista, do resumo e da ficha; evita cobrar ou reimprimir boleto pago.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5c1).
    v1.1 (23/12/2026) - B5e: conta também o pagamento que ficou para conferir (CONFERIR), menos o
                        pago em dobro: o boleto já está encerrado, e a pendência fica no retorno.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Pago_Pendente] (@IdBoleto BIGINT)
RETURNS TABLE
AS
RETURN
(
    SELECT TOP (1) CAST(LEFT(N'O banco já informou o pagamento. '
                  + CASE WHEN i.MENSAGEM <> N'' THEN i.MENSAGEM
                         WHEN i.DT_CREDITO IS NOT NULL THEN N'Falta baixar: crédito em ' + CONVERT(NVARCHAR(10), i.DT_CREDITO, 103) + N'.'
                         ELSE N'Falta baixar no contas a receber.' END, 400) AS NVARCHAR(400)) AS TEXTO
    FROM COBR.Retorno_Item i
    WHERE i.ID_BOLETO = @IdBoleto AND i.SITUACAO = 'PENDENTE'
      AND (i.ACAO = 'PAGAR' OR (i.ACAO = 'CONFERIR' AND i.CODIGO <> 'PAGO_DUAS_VEZES' AND i.VALOR_PAGO > 0 AND EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() m WHERE m.CODIGO = i.MOVIMENTO AND m.ACAO = 'PAGAR')))
    ORDER BY i.ID_RETORNO_ITEM DESC
);
GO
