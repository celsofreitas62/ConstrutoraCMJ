/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Remessa_Boletos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Regra única do que entra na próxima remessa de um convênio (B3a), usada pela
                prévia e pela geração do arquivo (B3b).
                Candidatos (canal CNAB 240): EMITIDO = entrada (01); BAIXA_PEDIDA sem pedido de
                baixa valendo = baixa (02). CODIGO vazio = entra; senão, MENSAGEM diz por quê.
                AVISO = entra, mas convém olhar.
                Convênio que passou para a API: só baixas; boleto novo por arquivo não entra (B7d).
                @Homologacao: 1 = só os de homologação; 0 = só os de verdade.
                NOME, ENDERECO e CIDADE já saem como vão no arquivo (40, 40 e 15 letras).
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
    v1.1 (22/12/2026) - B3b: CNPJ com letras fica de fora (o arquivo só aceita números).
    v1.2 (24/12/2026) - B7d: OUTRO_CANAL.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Remessa_Boletos]
(
    @IdConvenio   INT,
    @Homologacao  BIT,
    @Hoje         DATE
)
RETURNS TABLE
AS
RETURN
(
    SELECT b.ID_BOLETO, m.MOVIMENTO, k.CODIGO,
           CAST(CASE k.CODIGO
                    WHEN 'OUTRO_AMBIENTE'      THEN CASE WHEN b.HOMOLOGACAO = 1 THEN N'Boleto de homologação: não vai para o banco de verdade. Cancele e emita outro.'
                                                         ELSE N'Boleto de verdade: não vai no arquivo de homologação.' END
                    WHEN 'OUTRO_CANAL'         THEN N'Este convênio agora usa a API do Sicredi: boleto novo não vai por arquivo. Cancele e emita outro.'
                    WHEN 'VENCIDO'             THEN N'Venceu em ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + N' sem ir ao banco: cancele e emita outro com vencimento novo.'
                    WHEN 'SEM_CHAVE_PIX'       THEN N'Boleto com QR Code PIX, mas o convênio está sem a chave PIX (Cobrança › Convênios de cobrança).'
                    WHEN 'ENCARGO_DECIMAIS'    THEN N'Multa ou juros com mais de 2 casas decimais: o Sicredi só aceita 2. Acerte no convênio, cancele e emita outro.'
                    WHEN 'PAGADOR_INVALIDO'    THEN N'Nome, endereço ou cidade do cliente sem nenhuma letra que o banco aceite: acerte o cadastro, cancele e emita outro.'
                    WHEN 'DOCUMENTO_LETRAS'    THEN N'CNPJ do cliente com letras: o arquivo do Sicredi só aceita números. Fale com a cooperativa.'
                    WHEN 'ENTRADA_NAO_ENVIADA' THEN N'O registro deste boleto está na remessa nº ' + CONVERT(NVARCHAR(10), en.NUMERO) + N', que ainda não foi marcada como enviada. A baixa só vai depois.'
                    ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM,
           CAST(CASE WHEN k.CODIGO <> '' OR m.MOVIMENTO <> '01' THEN N''
                     ELSE LTRIM(CASE WHEN b.DT_VENCIMENTO = @Hoje THEN N'Vence hoje. ' ELSE N'' END
                              + CASE WHEN LEN(t.NOME) > 40     THEN N'Nome cortado no banco: ' + RTRIM(LEFT(t.NOME, 40)) + N'. ' ELSE N'' END
                              + CASE WHEN LEN(t.ENDERECO) > 40 THEN N'Endereço cortado no banco: ' + RTRIM(LEFT(t.ENDERECO, 40)) + N'. ' ELSE N'' END
                              + CASE WHEN LEN(t.CIDADE) > 15   THEN N'Cidade cortada no banco: ' + RTRIM(LEFT(t.CIDADE, 15)) + N'. ' ELSE N'' END) END AS NVARCHAR(400)) AS AVISO,
           CAST(RTRIM(LEFT(t.NOME, 40)) AS VARCHAR(40)) AS NOME, CAST(RTRIM(LEFT(t.ENDERECO, 40)) AS VARCHAR(40)) AS ENDERECO, CAST(RTRIM(LEFT(t.CIDADE, 15)) AS VARCHAR(15)) AS CIDADE
    FROM COBR.Boleto b
    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
    CROSS APPLY (SELECT CAST(CASE b.SITUACAO WHEN 'EMITIDO' THEN '01' ELSE '02' END AS CHAR(2)) AS MOVIMENTO) m
    CROSS APPLY (SELECT COBR.fn_COBR_Texto_Cnab(b.PAGADOR_NOME, NULL) AS NOME, COBR.fn_COBR_Texto_Cnab(b.PAGADOR_ENDERECO, NULL) AS ENDERECO,
                        COBR.fn_COBR_Texto_Cnab(b.PAGADOR_CIDADE, NULL) AS CIDADE) t
    OUTER APPLY (SELECT TOP (1) r.NUMERO
                 FROM COBR.Remessa_Item i INNER JOIN COBR.Remessa r ON r.ID_REMESSA = i.ID_REMESSA
                 WHERE i.ID_BOLETO = b.ID_BOLETO AND i.MOVIMENTO = '01' AND i.ATIVO = 1 AND r.SITUACAO = 'GERADA'
                 ORDER BY r.ID_REMESSA DESC) en
    CROSS APPLY (SELECT CAST(CASE WHEN b.HOMOLOGACAO <> @Homologacao THEN 'OUTRO_AMBIENTE'
                                  WHEN m.MOVIMENTO = '02' AND en.NUMERO IS NOT NULL THEN 'ENTRADA_NAO_ENVIADA'
                                  WHEN m.MOVIMENTO = '02' THEN ''
                                  WHEN v.CANAL <> 'CNAB240' THEN 'OUTRO_CANAL'
                                  WHEN b.DT_VENCIMENTO < @Hoje THEN 'VENCIDO'
                                  WHEN b.HIBRIDO = 1 AND v.CHAVE_PIX = '' THEN 'SEM_CHAVE_PIX'
                                  WHEN b.MULTA_PERC <> ROUND(b.MULTA_PERC, 2) OR b.JUROS_MES_PERC <> ROUND(b.JUROS_MES_PERC, 2) THEN 'ENCARGO_DECIMAIS'
                                  WHEN b.PAGADOR_CPF_CNPJ LIKE '%[^0-9]%' OR LEN(b.PAGADOR_CPF_CNPJ) NOT IN (11, 14) THEN 'DOCUMENTO_LETRAS'
                                  WHEN t.NOME = '' OR t.ENDERECO = '' OR t.CIDADE = '' THEN 'PAGADOR_INVALIDO'
                                  ELSE '' END AS VARCHAR(40)) AS CODIGO) k
    WHERE b.ID_CONVENIO = @IdConvenio
      AND b.CANAL = 'CNAB240'
      AND (b.SITUACAO = 'EMITIDO'
           OR (b.SITUACAO = 'BAIXA_PEDIDA'
               AND NOT EXISTS (SELECT 1 FROM COBR.Remessa_Item x WHERE x.ID_BOLETO = b.ID_BOLETO AND x.MOVIMENTO = '02' AND x.ATIVO = 1)))
);
GO
