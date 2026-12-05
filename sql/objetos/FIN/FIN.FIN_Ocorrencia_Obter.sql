/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Ficha de uma ocorrência mensal (P02): todos os campos e os
                nomes para mostrar. Sem permissão no tipo (pagar/receber) ou
                inexistente: THROW 50001.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Obter]
    @IdUsuario      INT,
    @IdOcorrencia   INT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Tipo CHAR(1) = (SELECT o.TIPO FROM FIN.Ocorrencia o WHERE o.ID_OCORRENCIA = @IdOcorrencia);

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver as ocorrências mensais.', 1;
    IF @Tipo IS NULL
        THROW 50001, N'Ocorrência mensal não encontrada.', 1;
    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver esta ocorrência mensal.', 1;

    SELECT o.ID_OCORRENCIA, o.DESCRICAO, o.TIPO, o.ID_EMPRESA,
           ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)               AS EMPRESA,
           o.ID_CENTRO_CUSTO, ISNULL(CONVERT(NVARCHAR(30), c.CODIGO) + N' - ' + c.DESCRICAO, N'') AS CENTRO_CUSTO,
           o.ID_PESSOA, ISNULL(p.NOME, N'')                                    AS PARCEIRO,
           o.ID_PLANO_CONTA, ISNULL(CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO, N'') AS PLANO_CONTA,
           o.ID_HISTORICO_PADRAO, ISNULL(h.DESCRICAO, N'')                     AS HISTORICO_PADRAO,
           o.ID_CONTA_PREVISTA, ISNULL(b.DESCRICAO, N'')                       AS CONTA_PREVISTA,
           o.DOCUMENTO, o.HISTORICO, o.OBSERVACAO, o.INTEGRACAO,
           o.VALOR, o.VALOR_ESTIMADO, o.FREQUENCIA, o.DIA_VENCIMENTO, o.MESES_VENCIMENTO, o.AJUSTE_DIA_UTIL,
           o.COMPETENCIA_INICIO, o.COMPETENCIA_FIM, o.QTD_VEZES, o.ATUALIZA_VALOR, o.GERACAO_AUTOMATICA,
           o.SITUACAO, o.PAUSADA_ATE, o.MOTIVO_SITUACAO, o.ULTIMA_COMPETENCIA, o.QTD_GERADAS, o.CODIGO_ACCESS,
           o.DT_CRIACAO, o.USUARIO_CRIACAO, o.DT_ALTERACAO, o.USUARIO_ALTERACAO
    FROM FIN.Ocorrencia o WITH (NOLOCK)
    INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = o.ID_EMPRESA
    LEFT  JOIN CAD.Centro_Custo c WITH (NOLOCK) ON c.ID_CENTRO_CUSTO = o.ID_CENTRO_CUSTO
    LEFT  JOIN CAD.Pessoa p WITH (NOLOCK) ON p.ID_PESSOA = o.ID_PESSOA
    LEFT  JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = o.ID_PLANO_CONTA
    LEFT  JOIN FIN.Historico_Padrao h WITH (NOLOCK) ON h.ID_HISTORICO_PADRAO = o.ID_HISTORICO_PADRAO
    LEFT  JOIN BANCO.Conta b WITH (NOLOCK) ON b.ID_CONTA = o.ID_CONTA_PREVISTA
    WHERE o.ID_OCORRENCIA = @IdOcorrencia;
END;
GO
