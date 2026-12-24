/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Outro_Caminho]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : O mesmo pagamento já chegou pelo outro caminho (arquivo de retorno ou API)? Uma linha por
                título gravado com o mesmo nosso número, o mesmo valor pago e data até @Dias. Sem linha =
                não. Vale para boleto do SisCMJ e de fora. Acontece quando a empresa troca de canal ou
                quando alguém importa o arquivo de uma empresa que usa a API.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Outro_Caminho]
(
    @IdConvenio    INT,
    @NossoNumero   VARCHAR(20),
    @Origem        VARCHAR(5),
    @ValorPago     DECIMAL(18,2),
    @DtOcorrencia  DATE,
    @Dias          INT
)
RETURNS TABLE
AS
RETURN
(
    SELECT i.ID_RETORNO_ITEM
    FROM COBR.Retorno_Item i
    INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO
    WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = 0 AND r.ORIGEM <> @Origem AND i.NOSSO_NUMERO = @NossoNumero
      AND i.VALOR_PAGO = @ValorPago AND @ValorPago > 0 AND ABS(DATEDIFF(DAY, i.DT_OCORRENCIA, @DtOcorrencia)) <= @Dias
      AND EXISTS (SELECT 1 FROM COBR.fn_COBR_Retorno_Movimentos() m WHERE m.CODIGO = i.MOVIMENTO AND m.ACAO = 'PAGAR')
);
GO
