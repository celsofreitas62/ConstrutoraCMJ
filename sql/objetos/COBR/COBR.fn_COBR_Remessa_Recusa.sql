/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Remessa_Recusa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Por que este usuário não pode gerar remessa neste convênio (B3a); vazio = pode.
                Usada pela prévia e pela geração (B3b). A conta corrente vai no arquivo com o
                dígito separado, por isso os dois são exigidos.
                Convênio que passou para a API só gera remessa se um boleto antigo, registrado por
                arquivo, tiver baixa a pedir (o boleto termina no canal em que nasceu; B7d).
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
    v1.1 (24/12/2026) - B7d: canal API com baixa de boleto do CNAB 240 esperando.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Remessa_Recusa]
(
    @IdUsuario   INT,
    @IdConvenio  INT
)
RETURNS NVARCHAR(400)
AS
BEGIN
    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
        RETURN N'Você não tem permissão para enviar boletos ao banco.';

    RETURN ISNULL((SELECT CASE WHEN v.SITUACAO = 'DESLIGADO' THEN N'O convênio está desligado (Cobrança › Convênios de cobrança).'
                               WHEN v.CANAL <> 'CNAB240' AND NOT EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_CONVENIO = v.ID_CONVENIO AND b.CANAL = 'CNAB240' AND b.SITUACAO = 'BAIXA_PEDIDA'
                                       AND NOT EXISTS (SELECT 1 FROM COBR.Remessa_Item x WHERE x.ID_BOLETO = b.ID_BOLETO AND x.MOVIMENTO = '02' AND x.ATIVO = 1))
                                    THEN N'Este convênio usa a API do Sicredi: os boletos não vão por arquivo.'
                               WHEN c.NUMERO = '' OR REPLACE(REPLACE(c.NUMERO, '-', ''), '.', '') LIKE '%[^0-9]%' OR LEN(REPLACE(REPLACE(c.NUMERO, '-', ''), '.', '')) > 12
                                 OR c.NUMERO_DV NOT LIKE '[0-9]'
                                    THEN N'Acerte o número e o dígito da conta corrente, em campos separados (Bancos › Contas).'
                               ELSE N'' END
                   FROM COBR.Convenio v INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA
                   WHERE v.ID_CONVENIO = @IdConvenio), N'Convênio não encontrado.');
END;
GO
