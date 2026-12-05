/*******************************************************************************
  Objeto      : [SIS].[SIS_Testador_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Marca ou desmarca um usuário de teste (SIS.Usuario.TESTADOR,
                P30): ele passa a ver as telas ligadas "só para teste". A
                mudança fica na auditoria (aba Histórico da tela Sistema ›
                Módulos e telas) e em SIS.Habilitacao_Historico. Recusa
                usuário inativo, interno ou nível 2
                (este já vê tudo).
                Permissão: SIS_MODULO / ALTERAR.
                Devolve 1 linha: SUCESSO, MENSAGEM.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).

  Homologação (LOCAL): ver sql/testes/SIS/P30_Homologacao_Modulos.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Testador_Gravar]
    @IdUsuario     INT,
    @IdUsuarioAlvo INT,
    @Testador      BIT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Testador_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Nome       NVARCHAR(100) = N'';
    DECLARE @Nivel      TINYINT;
    DECLARE @Linhas     INT           = 0;
    DECLARE @Login      VARCHAR(40)   = '';

    BEGIN TRY
        SET @Testador = ISNULL(@Testador, 0);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para marcar usuários de teste.';

        IF @Recusa = N''
            SELECT @Nome = u.NOME, @Nivel = p.NIVEL_ADMIN, @Login = u.LOGIN
            FROM SIS.Usuario u
            INNER JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
            WHERE u.ID_USUARIO = @IdUsuarioAlvo AND u.ATIVO = 1 AND u.INTERNO = 0;

        IF @Recusa = N'' AND @Nivel IS NULL
            SET @Recusa = N'Usuário não encontrado ou desativado.';

        IF @Recusa = N'' AND @Nivel = 2
            SET @Recusa = N'O administrador geral já vê todas as telas; não precisa ser usuário de teste.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        BEGIN TRANSACTION;
            UPDATE u SET u.TESTADOR = @Testador, u.DT_ALTERACAO = SYSDATETIME(), u.USUARIO_ALTERACAO = @Usuario
            FROM SIS.Usuario u
            WHERE u.ID_USUARIO = @IdUsuarioAlvo AND u.TESTADOR <> @Testador;
            SET @Linhas = @@ROWCOUNT;

            IF @Linhas > 0
                INSERT INTO SIS.Habilitacao_Historico (USUARIO, TIPO, CODIGO, NOME, ACAO)
                VALUES (ISNULL(@Usuario, N''), 'TESTADOR', ISNULL(@Login, ''), ISNULL(@Nome, N''), CASE WHEN @Testador = 1 THEN 'MARCOU' ELSE 'DESMARCOU' END);
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 0 THEN N'Nenhuma alteração.'
                         WHEN @Testador = 1 THEN @Nome + N' agora vê também as telas ligadas só para teste.'
                         ELSE @Nome + N' deixou de ver as telas ligadas só para teste.' END AS NVARCHAR(400)) AS MENSAGEM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o usuário de teste. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM;
    END CATCH;
END;
GO
