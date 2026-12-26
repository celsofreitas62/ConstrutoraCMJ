/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Tela Empreendimentos e escolha da obra nas telas de Imóveis: uma linha por obra,
                com a empresa do centro de custo e as unidades por situação (só as ativas).
                DT_LIMITE_ENTREGA = entrega prevista + carência. Não lista a lixeira.
                Permissão: VER em Empreendimentos, Unidades, Tabela de preços ou Espelho. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
    v1.1 (26/12/2026) - I4b: também para a tabela de preços.
    v1.2 (26/12/2026) - I5: também para o espelho de vendas.

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Listar]
    @IdUsuario     INT,
    @Situacao      VARCHAR(12) = NULL,
    @SomenteAtivos BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_ESPELHO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os empreendimentos.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT e.ID_EMPREENDIMENTO, e.NOME, e.TIPO, e.SITUACAO, e.ID_CENTRO_CUSTO, cc.CODIGO AS CENTRO_CODIGO, cc.DESCRICAO AS CENTRO_DESCRICAO,
               cc.ID_EMPRESA, em.RAZAO_SOCIAL AS EMPRESA_RAZAO_SOCIAL, em.NOME_FANTASIA AS EMPRESA_NOME_FANTASIA, em.CNPJ AS EMPRESA_CNPJ,
               e.CIDADE, e.UF, e.REGISTRO_INCORPORACAO, e.DT_INICIO, e.DT_ENTREGA_PREVISTA, e.CARENCIA_DIAS,
               DATEADD(DAY, ISNULL(e.CARENCIA_DIAS, 0), e.DT_ENTREGA_PREVISTA) AS DT_LIMITE_ENTREGA, e.DT_HABITE_SE, e.DT_ENTREGA, e.QTD_UNIDADES_PREVISTA,
               ISNULL(q.QTD, 0) AS QTD_UNIDADES, ISNULL(q.DISP, 0) AS QTD_DISPONIVEL, ISNULL(q.RES, 0) AS QTD_RESERVADA, ISNULL(q.VEND, 0) AS QTD_VENDIDA,
               ISNULL(q.PERM, 0) AS QTD_PERMUTADA, ISNULL(q.FORA, 0) AS QTD_FORA_VENDA,
               (SELECT COUNT(*) FROM IMOB.Vaga v WITH (NOLOCK) WHERE v.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND v.ATIVO = 1 AND v.DT_EXCLUSAO IS NULL) AS QTD_VAGAS,
               e.ATIVO, e.DT_CRIACAO, e.USUARIO_CRIACAO, e.DT_ALTERACAO, ISNULL(e.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Empreendimento e WITH (NOLOCK)
        INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO
        INNER JOIN CAD.Empresa em WITH (NOLOCK) ON em.ID_EMPRESA = cc.ID_EMPRESA
        LEFT  JOIN CAD.Indice io WITH (NOLOCK) ON io.ID_INDICE = e.ID_INDICE_OBRA
        LEFT  JOIN CAD.Indice ia WITH (NOLOCK) ON ia.ID_INDICE = e.ID_INDICE_APOS
        OUTER APPLY (SELECT COUNT(*) AS QTD,
                            SUM(CASE WHEN u.SITUACAO = 'DISPONIVEL' THEN 1 ELSE 0 END) AS DISP, SUM(CASE WHEN u.SITUACAO = 'RESERVADA' THEN 1 ELSE 0 END) AS RES,
                            SUM(CASE WHEN u.SITUACAO = 'VENDIDA' THEN 1 ELSE 0 END) AS VEND, SUM(CASE WHEN u.SITUACAO = 'PERMUTADA' THEN 1 ELSE 0 END) AS PERM,
                            SUM(CASE WHEN u.SITUACAO = 'FORA_VENDA' THEN 1 ELSE 0 END) AS FORA
                     FROM IMOB.Unidade u WITH (NOLOCK) WHERE u.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL) q
        WHERE e.DT_EXCLUSAO IS NULL
          AND (ISNULL(@Situacao, '') = '' OR e.SITUACAO = @Situacao)
          AND (ISNULL(@SomenteAtivos, 0) = 0 OR e.ATIVO = 1)
        ORDER BY e.ATIVO DESC, e.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os empreendimentos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
