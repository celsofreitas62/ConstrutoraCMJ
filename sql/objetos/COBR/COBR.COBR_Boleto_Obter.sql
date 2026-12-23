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
    v1.2 (22/12/2026) - B2c: lê a vw_COBR_Boleto_Documento e devolve também SAIDAS
                        (JSON: cada impressão, download e e-mail do boleto).
    v1.3 (23/12/2026) - B5c1: EMPRESA e PAGO_PENDENTE (pago no banco e ainda não
                        baixado), para a janela da tela Boletos.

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

    SELECT b.ID_BOLETO, b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, b.CANAL, b.HOMOLOGACAO, b.SITUACAO,
           b.MOTIVO_SITUACAO, b.NOSSO_NUMERO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS, b.REFERENTE,
           b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR, b.MULTA_PERC, b.JUROS_MES_PERC, b.MULTA_VALOR, b.JUROS_DIA_VALOR, b.ESPECIE, b.ACEITE,
           b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME, b.BENEFICIARIO_CNPJ, b.BENEFICIARIO_ENDERECO,
           b.PAGADOR_NOME, b.PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO, b.PAGADOR_CEP, b.PAGADOR_CIDADE, b.PAGADOR_UF,
           b.CODIGO_BARRAS, b.LINHA_DIGITAVEL, b.LINHA_DIGITAVEL_TEXTO, b.PIX_COPIA_COLA, b.REGISTRADO, b.AVISO_GOLPE,
           ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, ISNULL(pg.TEXTO, N'') AS PAGO_PENDENTE,
           CAST(ISNULL((SELECT h.DT_CRIACAO AS data, h.SITUACAO_ANTES AS antes, h.SITUACAO_DEPOIS AS depois, h.MOTIVO AS motivo, h.USUARIO_CRIACAO AS usuario
                        FROM COBR.Boleto_Historico h WHERE h.ID_BOLETO = b.ID_BOLETO ORDER BY h.ID_BOLETO_HISTORICO FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS HISTORICO,
           CAST(ISNULL((SELECT s.DT_HORA AS data, s.ACAO AS acao, x.CONFERENCIA AS conferencia, s.DESTINATARIOS AS destinatarios, s.USUARIO_CRIACAO AS usuario
                        FROM COBR.Boleto_Saida x INNER JOIN SIS.Saida s ON s.ID_SAIDA = x.ID_SAIDA
                        WHERE x.ID_BOLETO = b.ID_BOLETO ORDER BY x.ID_BOLETO_SAIDA FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS SAIDAS
    FROM COBR.vw_COBR_Boleto_Documento b
    INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = b.ID_EMPRESA
    OUTER APPLY COBR.fn_COBR_Boleto_Pago_Pendente(b.ID_BOLETO) pg
    WHERE b.ID_BOLETO = @IdBoleto
      AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 1;
END;
GO
