/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Um boleto com tudo o que a ficha e o PDF precisam (B1b) e a linha do
                tempo em JSON (HISTORICO). Permissão: VER em COBR_BOLETO (sem ela ou
                sem o boleto, não devolve linha).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
    v1.1 (22/12/2026) - B2b: AVISO_GOLPE (parâmetro nº 199, com o nome e o CNPJ do
                        beneficiário já trocados) e REGISTRADO (o banco já aceitou).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Obter @IdUsuario = 2, @IdBoleto = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Obter]
    @IdUsuario  INT,
    @IdBoleto   BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SELECT b.ID_BOLETO, b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, b.CANAL, b.HOMOLOGACAO, b.SITUACAO, b.MOTIVO_SITUACAO,
           b.NOSSO_NUMERO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS, b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR,
           b.MULTA_PERC, b.JUROS_MES_PERC, CAST(ROUND(b.VALOR * b.MULTA_PERC / 100, 2) AS DECIMAL(18,2)) AS MULTA_VALOR,
           CAST(ROUND(b.VALOR * b.JUROS_MES_PERC / 100 / 30, 2) AS DECIMAL(18,2)) AS JUROS_DIA_VALOR,
           b.ESPECIE, b.ACEITE, b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME,
           CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(b.BENEFICIARIO_CNPJ, 0) AS VARCHAR(20)) AS BENEFICIARIO_CNPJ, b.BENEFICIARIO_ENDERECO,
           b.PAGADOR_NOME, CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(b.PAGADOR_CPF_CNPJ, 0) AS VARCHAR(20)) AS PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO,
           b.PAGADOR_CEP, b.PAGADOR_CIDADE, b.PAGADOR_UF, b.CODIGO_BARRAS, b.LINHA_DIGITAVEL,
           CAST(STUFF(STUFF(STUFF(STUFF(STUFF(STUFF(STUFF(b.LINHA_DIGITAVEL, 34, 0, ' '), 33, 0, ' '), 27, 0, '.'), 22, 0, ' '), 16, 0, '.'), 11, 0, ' '), 6, 0, '.') AS VARCHAR(54)) AS LINHA_DIGITAVEL_TEXTO,
           b.PIX_COPIA_COLA,
           CAST(CASE WHEN b.SITUACAO IN ('REGISTRADO', 'BAIXA_PEDIDA', 'LIQUIDADO', 'BAIXADO') THEN 1 ELSE 0 END AS BIT) AS REGISTRADO,
           CAST(LEFT(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('COBR_BOLETO_AVISO_GOLPE'), N''))), N'{BENEFICIARIO}', b.BENEFICIARIO_NOME),
                             N'{CNPJ}', SIS.fn_SIS_Mascarar_CPF_CNPJ(b.BENEFICIARIO_CNPJ, 0)), 2000) AS NVARCHAR(2000)) AS AVISO_GOLPE,
           CAST(ISNULL((SELECT h.DT_CRIACAO AS data, h.SITUACAO_ANTES AS antes, h.SITUACAO_DEPOIS AS depois, h.MOTIVO AS motivo, h.USUARIO_CRIACAO AS usuario
                        FROM COBR.Boleto_Historico h WHERE h.ID_BOLETO = b.ID_BOLETO ORDER BY h.ID_BOLETO_HISTORICO FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS HISTORICO
    FROM COBR.Boleto b
    WHERE b.ID_BOLETO = @IdBoleto
      AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 1;
END;
GO
