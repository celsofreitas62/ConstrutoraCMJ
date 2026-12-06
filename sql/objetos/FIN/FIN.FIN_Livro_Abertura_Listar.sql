/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Abertura_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Saldos de abertura do livro caixa contábil (P33b3; aba Saldos
                de abertura da tela FIN_LIVRO_CAIXA): um por empresa (conta
                vazia) e/ou um por conta da empresa (FIN.Livro_Abertura).
                Valem no modo INTEGRADOS; no modo REAL o livro usa o saldo
                inicial das contas bancárias (MODO_ATUAL avisa a tela).
                @IdEmpresa vazio = todas.
                Permissão: VER em FIN_LIVRO_CAIXA. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b3).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Abertura_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Abertura_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Livro_Abertura_Listar]';
    DECLARE @Modo     VARCHAR(10);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os saldos de abertura do livro caixa.', 1;

        SELECT @Modo = r.MODO FROM FIN.fn_FIN_Livro_Regras(NULL) r;

        SELECT a.ID_LIVRO_ABERTURA, a.ID_EMPRESA,
               CAST(ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL) AS NVARCHAR(120)) AS EMPRESA,
               ISNULL(a.ID_CONTA, 0) AS ID_CONTA,
               CAST(ISNULL(k.DESCRICAO, N'(empresa toda)') AS NVARCHAR(60)) AS CONTA,
               a.DT_ABERTURA, a.VALOR, a.ORIGEM, a.OBSERVACAO,
               a.DT_CRIACAO, a.USUARIO_CRIACAO,
               ISNULL(a.DT_ALTERACAO, a.DT_CRIACAO) AS DT_ULTIMA_ALTERACAO,
               ISNULL(a.USUARIO_ALTERACAO, a.USUARIO_CRIACAO) AS USUARIO_ULTIMA_ALTERACAO,
               CAST(ISNULL(@Modo, 'INTEGRADOS') AS VARCHAR(10)) AS MODO_ATUAL,
               CAST(SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'ALTERAR') AS BIT) AS PODE_ALTERAR
        FROM FIN.Livro_Abertura a WITH (NOLOCK)
        INNER JOIN CAD.Empresa em WITH (NOLOCK) ON em.ID_EMPRESA = a.ID_EMPRESA
        LEFT JOIN BANCO.Conta k   WITH (NOLOCK) ON k.ID_CONTA = a.ID_CONTA
        WHERE (@IdEmpresa IS NULL OR a.ID_EMPRESA = @IdEmpresa)
        ORDER BY EMPRESA, CASE WHEN a.ID_CONTA IS NULL THEN 0 ELSE 1 END, CONTA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Listar', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os saldos de abertura. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
