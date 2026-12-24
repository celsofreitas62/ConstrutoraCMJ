/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Api_Pagos_Convenios]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Convênios em que o sistema pergunta ao Sicredi o que foi pago (B7e e B7f): os que estão em
                PRODUCAO no canal API e os que voltaram para o CNAB 240 mas ainda têm boleto da API valendo.
                Fonte única da COBR_Api_Pagos_Capturar, _Listar e _Agora.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7f).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Api_Pagos_Convenios] ()
RETURNS TABLE
AS
RETURN
(
    SELECT v.ID_CONVENIO
    FROM COBR.Convenio v
    WHERE (v.CANAL = 'API' AND v.SITUACAO = 'PRODUCAO')
       OR EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_CONVENIO = v.ID_CONVENIO AND b.CANAL = 'API' AND b.HOMOLOGACAO = 0 AND b.SITUACAO IN ('ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
);
GO
