/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Api_Pagos_Ler]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Lê a lista de pagos que o serviço trouxe da API do Sicredi (JSON; B7e) e diz o que ainda não
                está gravado (NOVO = 1). O banco devolve os mesmos pagamentos a cada consulta: o já
                gravado (mesmo nosso número, valor e data) não entra de novo. Dois iguais na mesma lista
                são dois pagamentos (VEZ 1 e 2).
                direto = true: veio da consulta do boleto, não da lista do dia; só é novo se nenhum
                pagamento dele foi gravado.
                Campos: nossoNumero, seuNumero, tipo, pago, valor, valorPago, juros, multa, desconto,
                abatimento, credito, valorDetalhe, vencimento, documento, nome, direto.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Api_Pagos_Ler] (@IdConvenio INT, @Itens NVARCHAR(MAX))
RETURNS TABLE
AS
RETURN
(
    SELECT v.*, CAST(CASE WHEN v.DIRETO = 1 AND EXISTS (SELECT 1 FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO
                                                        WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = 0 AND i.NOSSO_NUMERO = v.NOSSO_NUMERO AND i.VALOR_PAGO > 0) THEN 0
                          WHEN v.DIRETO = 0 AND v.VEZ <= (SELECT COUNT(*) FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO
                                                          WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = 0 AND r.ORIGEM = 'API' AND i.NOSSO_NUMERO = v.NOSSO_NUMERO AND i.VALOR_PAGO = v.VALOR_PAGO AND i.DT_OCORRENCIA = v.DT_PAGO) THEN 0
                          ELSE 1 END AS BIT) AS NOVO
    FROM
    (
        SELECT CONVERT(INT, a.[key]) + 1 AS ORDEM, ISNULL(j.nossoNumero, '') AS NOSSO_NUMERO, ISNULL(j.seuNumero, '') AS SEU_NUMERO, ISNULL(j.tipo, N'') AS TIPO, j.pago AS DT_PAGO, ISNULL(j.valor, 0) AS VALOR,
               ISNULL(j.valorPago, 0) AS VALOR_PAGO, ISNULL(j.juros, 0) AS JUROS, ISNULL(j.multa, 0) AS MULTA, ISNULL(j.desconto, 0) AS DESCONTO, ISNULL(j.abatimento, 0) AS ABATIMENTO,
               j.credito AS DT_CREDITO, j.valorDetalhe AS VALOR_DETALHE, j.vencimento AS DT_VENCIMENTO, ISNULL(j.documento, '') AS DOCUMENTO, ISNULL(j.nome, N'') AS NOME, ISNULL(j.direto, 0) AS DIRETO,
               ROW_NUMBER() OVER (PARTITION BY j.nossoNumero, j.valorPago, j.pago ORDER BY CONVERT(INT, a.[key])) AS VEZ
        FROM OPENJSON(CASE WHEN ISJSON(@Itens) = 1 THEN @Itens ELSE N'[]' END) a
        CROSS APPLY OPENJSON(a.[value]) WITH (nossoNumero VARCHAR(20), seuNumero VARCHAR(15), tipo NVARCHAR(60), pago DATE, valor DECIMAL(18,2), valorPago DECIMAL(18,2), juros DECIMAL(18,2), multa DECIMAL(18,2),
                                              desconto DECIMAL(18,2), abatimento DECIMAL(18,2), credito DATE, valorDetalhe DECIMAL(18,2), vencimento DATE, documento VARCHAR(14), nome NVARCHAR(40), direto BIT) j
    ) v
);
GO
