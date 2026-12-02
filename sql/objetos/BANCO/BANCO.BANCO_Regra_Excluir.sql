/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Regra_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Exclui uma regra de classificação do extrato (etapa 04i4b):
                marca DT_EXCLUSAO (a regra some da lista e deixa de valer; a
                auditoria guarda o que ela era). Para só parar de usar por um
                tempo, desative pela ficha da regra.
                Permissão: EXCLUIR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Regra_Excluir]
    @IdUsuario  INT,
    @IdRegra    INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[BANCO].[BANCO_Regra_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'EXCLUIR') = 0
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Você não tem permissão para excluir regras da conciliação.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        UPDATE r
           SET r.ATIVO = 0, r.DT_EXCLUSAO = SYSDATETIME(), r.USUARIO_EXCLUSAO = ISNULL(@Usuario, N'sistema'),
               r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Regra_Classificacao r
        WHERE r.ID_REGRA = @IdRegra AND r.DT_EXCLUSAO IS NULL;

        IF @@ROWCOUNT = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Regra não encontrada.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
        ELSE
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Regra excluída.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível excluir a regra. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRegra AS ID;
    END CATCH;
END;
GO
