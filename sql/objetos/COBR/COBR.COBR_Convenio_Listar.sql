/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Convênios de cobrança com a empresa, a conta e o último nosso número
                do ano (por byte do canal em uso). Um por linha; @IdConvenio limita a um.
                Permissão: VER em COBR_CONVENIO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
    v1.1 (22/12/2026) - B3a: CHAVE_PIX e ULTIMA_REMESSA (do ambiente em uso).
    v1.2 (23/12/2026) - B5b: dados da conta, QTD_SEM_BOLETO (regra 4), JA_NUMEROU (códigos
                        travados), PODE_MARCAR_SITE, EMPRESA_COMPLETA (exigida para
                        ligar) e quem criou e alterou.
    v1.3 (23/12/2026) - B7b3: API_AMBIENTES, os ambientes do Sicredi que este sistema pode
                        usar, para o botão Testar conexão.

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Listar]
    @IdUsuario   INT,
    @IdConvenio  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SELECT v.ID_CONVENIO, v.ID_CONTA, c.DESCRICAO AS CONTA, c.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, e.CNPJ,
           v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, v.CANAL, v.SITUACAO, v.BYTE_CNAB, v.BYTE_API, v.HIBRIDO, v.ESPECIE, v.ACEITE,
           v.MULTA_PERC, v.JUROS_MES_PERC,
           ISNULL(v.MULTA_PERC, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0))         AS MULTA_EFETIVA,
           ISNULL(v.JUROS_MES_PERC, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0)) AS JUROS_EFETIVO,
           v.INSTRUCAO, v.DT_HOMOLOGACAO, ISNULL(n.ULTIMO_NUMERO, 0) AS ULTIMO_NUMERO,
           v.CHAVE_PIX, ISNULL(rn.ULTIMO_NUMERO, 0) AS ULTIMA_REMESSA,
           c.AGENCIA, c.NUMERO AS CONTA_NUMERO, c.NUMERO_DV AS CONTA_DV,
           (SELECT COUNT(*) FROM COBR.fn_COBR_Parcelas_Sem_Boleto(c.ID_EMPRESA)) AS QTD_SEM_BOLETO,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM COBR.Nosso_Numero x WITH (NOLOCK) WHERE x.ID_CONVENIO = v.ID_CONVENIO AND x.ULTIMO_NUMERO > 0) THEN 1 ELSE 0 END AS BIT) AS JA_NUMEROU,
           CAST(SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') AS BIT) AS PODE_MARCAR_SITE,
           CAST(CASE WHEN dc.VALIDO = 1 AND LEN(e.CNPJ) = 14 AND e.LOGRADOURO <> N'' AND e.CIDADE <> N'' AND LEN(e.UF) = 2 THEN 1 ELSE 0 END AS BIT) AS EMPRESA_COMPLETA,
           v.DT_CRIACAO, v.USUARIO_CRIACAO, v.DT_ALTERACAO, ISNULL(v.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO,
           CONCAT(a.HOMOLOGACAO, CASE WHEN a.PRODUCAO <> a.HOMOLOGACAO THEN ',' + a.PRODUCAO END) AS API_AMBIENTES
    FROM COBR.Convenio v WITH (NOLOCK)
    INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
    CROSS APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) dc
    CROSS JOIN (SELECT COBR.fn_COBR_Api_Ambiente(1) AS HOMOLOGACAO, COBR.fn_COBR_Api_Ambiente(0) AS PRODUCAO) a
    LEFT  JOIN COBR.Nosso_Numero n WITH (NOLOCK) ON n.ID_CONVENIO = v.ID_CONVENIO AND n.ANO = YEAR(SYSDATETIME())
                                                AND n.BYTE_GERACAO = CASE v.CANAL WHEN 'API' THEN v.BYTE_API ELSE v.BYTE_CNAB END
    LEFT  JOIN COBR.Remessa_Numero rn WITH (NOLOCK) ON rn.ID_CONVENIO = v.ID_CONVENIO AND rn.HOMOLOGACAO = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END
    WHERE SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 1
      AND (@IdConvenio IS NULL OR v.ID_CONVENIO = @IdConvenio)
    ORDER BY EMPRESA, c.DESCRICAO;
END;
GO
