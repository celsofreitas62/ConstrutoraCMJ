/*******************************************************************************
  Objeto      : [COBR].[vw_COBR_Boleto_Documento]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : O boleto como a ficha e o PDF precisam (textos prontos, encargos em reais,
                REGISTRADO e aviso contra golpe). Fonte única da COBR_Boleto_Obter (um) e da
                COBR_Boleto_Impressao_Listar (vários).
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
    v1.1 (24/12/2026) - B7g2: depois do vencimento, PIX_COPIA_COLA sai vazio. O Sicredi (PJ Tech,
                        24/12/2026) só aceita o PIX do boleto até o vencimento; depois, só o
                        código de barras. É a regra ÚNICA: a janela, o PDF e o e-mail leem daqui.
                        O código que o banco devolveu continua em COBR.Boleto.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [COBR].[vw_COBR_Boleto_Documento]
AS
SELECT b.ID_BOLETO, b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, b.CANAL, b.HOMOLOGACAO, b.SITUACAO, b.MOTIVO_SITUACAO,
       b.NOSSO_NUMERO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS, b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR,
       b.MULTA_PERC, b.JUROS_MES_PERC, CAST(ROUND(b.VALOR * b.MULTA_PERC / 100, 2) AS DECIMAL(18,2)) AS MULTA_VALOR,
       CAST(ROUND(b.VALOR * b.JUROS_MES_PERC / 100 / 30, 2) AS DECIMAL(18,2)) AS JUROS_DIA_VALOR,
       b.ESPECIE, b.ACEITE, b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME,
       CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(b.BENEFICIARIO_CNPJ, 0) AS VARCHAR(20)) AS BENEFICIARIO_CNPJ, b.BENEFICIARIO_ENDERECO,
       b.PAGADOR_NOME, CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(b.PAGADOR_CPF_CNPJ, 0) AS VARCHAR(20)) AS PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO,
       b.PAGADOR_CEP, b.PAGADOR_CIDADE, b.PAGADOR_UF, b.CODIGO_BARRAS, b.LINHA_DIGITAVEL,
       CAST(STUFF(STUFF(STUFF(STUFF(STUFF(STUFF(STUFF(b.LINHA_DIGITAVEL, 34, 0, ' '), 33, 0, ' '), 27, 0, '.'), 22, 0, ' '), 16, 0, '.'), 11, 0, ' '), 6, 0, '.') AS VARCHAR(54)) AS LINHA_DIGITAVEL_TEXTO,
       CAST(CASE WHEN b.DT_VENCIMENTO < CONVERT(DATE, SYSDATETIME()) THEN N'' ELSE b.PIX_COPIA_COLA END AS NVARCHAR(500)) AS PIX_COPIA_COLA,
       CAST(CASE WHEN b.SITUACAO IN ('REGISTRADO', 'BAIXA_PEDIDA', 'LIQUIDADO', 'BAIXADO') THEN 1 ELSE 0 END AS BIT) AS REGISTRADO,
       CAST(LEFT(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('COBR_BOLETO_AVISO_GOLPE'), N''))), N'{BENEFICIARIO}', b.BENEFICIARIO_NOME),
                         N'{CNPJ}', SIS.fn_SIS_Mascarar_CPF_CNPJ(b.BENEFICIARIO_CNPJ, 0)), 2000) AS NVARCHAR(2000)) AS AVISO_GOLPE
FROM COBR.Boleto b;
GO
