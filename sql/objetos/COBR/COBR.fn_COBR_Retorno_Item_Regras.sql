/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Item_Regras]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : O que falta em cada título do retorno e o que a pessoa pode fazer. Regra única (B5e) da
                lista de pendentes, do histórico e do "dar por resolvido".
                TIPO (vazio = nada pendente):
                  DE_FORA   pagamento de boleto emitido fora do SisCMJ: escolher a parcela
                  ESPERA    pago; o crédito ainda não caiu, e a rotina baixa sozinha
                  BAIXAR    pago e ainda não baixado: pode tentar de novo (EXPLICACAO diz por quê)
                  CONFERIR  não fecha: a pessoa resolve e depois dá por resolvido
                PAGO = 1: o banco informou dinheiro recebido. PODE_ESCOLHER: só DE_FORA.
                MOTIVO_RESOLVER vazio = pode dar por resolvido.
                FIM_DO_BOLETO = 1: dar por resolvido encerra o boleto como pago (o banco recebeu por ele). Não
                vale quando os dados do arquivo não são os do boleto.
                PODE_A_MAIOR = 1: pago a mais, com o crédito já na conta e sem outro valor no meio: pode
                receber com crédito para o cliente (COBR_Retorno_A_Maior_Baixar).
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
    v1.1 (24/12/2026) - P09c: PODE_A_MAIOR.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Item_Regras] (@IdRetornoItem BIGINT, @Hoje DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT i.ID_RETORNO_ITEM, CAST(t.TIPO AS VARCHAR(10)) AS TIPO, CAST(g.PAGO AS BIT) AS PAGO,
           CAST(CASE WHEN t.TIPO = 'DE_FORA' AND f.CODIGO = '' THEN 1 ELSE 0 END AS BIT) AS PODE_ESCOLHER,
           CAST(LEFT(CASE t.TIPO WHEN 'DE_FORA' THEN CASE WHEN f.TEXTO <> N'' THEN f.TEXTO ELSE N'Escolha a parcela que este boleto pagou.' END
                                 WHEN 'ESPERA'  THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), i.DT_CREDITO, 103) + N': a baixa é feita sozinha a partir desse dia.'
                                 WHEN 'BAIXAR'  THEN CASE WHEN i.CODIGO = '' THEN N'Pago no banco, falta baixar no contas a receber.' ELSE i.MENSAGEM END
                                 ELSE i.MENSAGEM + CASE WHEN i.AVISO <> N'' THEN N' ' + i.AVISO ELSE N'' END END, 400) AS NVARCHAR(400)) AS EXPLICACAO,
           CAST(CASE WHEN t.TIPO = '' THEN N'Este título não está pendente.'
                     WHEN t.TIPO = 'ESPERA' OR (t.TIPO = 'BAIXAR' AND i.CODIGO = '') THEN N'Este pagamento ainda vai ser baixado no contas a receber: não precisa dar por resolvido.'
                     ELSE N'' END AS NVARCHAR(400)) AS MOTIVO_RESOLVER,
           CAST(CASE WHEN g.PAGO = 1 AND i.ID_BOLETO IS NOT NULL AND r.HOMOLOGACAO = 0 AND i.CODIGO <> 'DADOS_NAO_BATEM' THEN 1 ELSE 0 END AS BIT) AS FIM_DO_BOLETO,
           CAST(CASE WHEN t.TIPO = 'CONFERIR' AND i.CODIGO = 'VALOR_NAO_FECHA' AND i.ID_BOLETO IS NOT NULL AND r.HOMOLOGACAO = 0 AND i.DT_OCORRENCIA IS NOT NULL AND i.DT_CREDITO <= @Hoje
                          AND i.DESCONTO + i.ABATIMENTO + i.IOF + i.OUTRAS_DESPESAS + i.OUTROS_CREDITOS = 0 AND i.VALOR_LIQUIDO = i.VALOR_PAGO AND i.VALOR_PAGO > i.VALOR + i.ACRESCIMO THEN 1 ELSE 0 END AS BIT) AS PODE_A_MAIOR
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO
    CROSS APPLY (SELECT CASE WHEN i.VALOR_PAGO > 0 AND EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() m WHERE m.CODIGO = i.MOVIMENTO AND m.ACAO = 'PAGAR') THEN 1 ELSE 0 END AS PAGO) g
    CROSS APPLY (SELECT CASE WHEN i.SITUACAO <> 'PENDENTE' THEN ''
                             WHEN i.ACAO = 'DE_FORA' THEN 'DE_FORA'
                             WHEN i.ACAO = 'PAGAR' AND i.DT_CREDITO > @Hoje THEN 'ESPERA'
                             WHEN i.ACAO = 'PAGAR' THEN 'BAIXAR' ELSE 'CONFERIR' END AS TIPO) t
    OUTER APPLY (SELECT x.CODIGO, x.TEXTO FROM COBR.fn_COBR_Retorno_De_Fora_Item(i.ID_RETORNO_ITEM, @Hoje) x WHERE t.TIPO = 'DE_FORA') f
    WHERE i.ID_RETORNO_ITEM = @IdRetornoItem
);
GO
