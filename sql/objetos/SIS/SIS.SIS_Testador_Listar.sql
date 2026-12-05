/*******************************************************************************
  Objeto      : [SIS].[SIS_Testador_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Cartão "Usuários de teste" da tela Sistema › Módulos e telas
                (P30): usuários ativos (não internos) com a marca TESTADOR.
                Usuário de teste vê também as telas ligadas "só para teste".
                O administrador geral (nível 2) vê sempre e não precisa ser
                marcado (PODE_MARCAR = 0).
                Permissão: SIS_MODULO / VER.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (05/12/2026) - Criação (P30).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Testador_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Testador_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Testador_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os usuários de teste.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT u.ID_USUARIO,
               CAST(u.LOGIN AS VARCHAR(40))   AS LOGIN,
               CAST(u.NOME AS NVARCHAR(100))  AS NOME,
               CAST(p.NOME AS NVARCHAR(60))   AS PERFIL,
               p.NIVEL_ADMIN,
               u.TESTADOR,
               CAST(CASE WHEN p.NIVEL_ADMIN = 2 THEN 0 ELSE 1 END AS BIT) AS PODE_MARCAR,
               u.BLOQUEADO
        FROM SIS.Usuario u WITH (NOLOCK)
        INNER JOIN SIS.Perfil p WITH (NOLOCK) ON p.ID_PERFIL = u.ID_PERFIL
        WHERE u.ATIVO = 1
          AND u.INTERNO = 0
        ORDER BY u.TESTADOR DESC, u.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os usuários de teste. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
