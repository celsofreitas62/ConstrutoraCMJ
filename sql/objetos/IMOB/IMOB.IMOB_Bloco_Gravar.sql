/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Bloco_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui (@IdBloco vazio) ou altera um bloco ou torre da obra. Nome único na obra.
                Permissão: ALTERAR em IMOB_EMPREENDIMENTO (os blocos ficam na ficha da obra).
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON: codigo, nivel, mensagem,
                campo), como no Financeiro.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Bloco_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @Nome = N'Torre I';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Bloco_Gravar]
    @IdUsuario         INT,
    @IdBloco           INT           = NULL,
    @IdEmpreendimento  INT,
    @Nome              NVARCHAR(40),
    @Ordem             SMALLINT      = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Bloco_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);

    BEGIN TRY
        SET @Nome = LTRIM(RTRIM(ISNULL(@Nome, N'')));
        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'ALTERAR') = 0 THEN N'Você não tem permissão para gravar blocos.'
            WHEN @IdBloco IS NOT NULL AND SIS.fn_SIS_Na_Lixeira(N'IMOB.Bloco', @IdBloco) = 1 THEN N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).'
            WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento) THEN N'Bloco não encontrado nesta obra.'
            WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
            WHEN @Nome = N'' THEN N'Informe o nome do bloco.'
            WHEN EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.NOME = @Nome AND b.ID_BLOCO <> ISNULL(@IdBloco, 0)) THEN N'Já existe um bloco com este nome nesta obra (veja também a lixeira).'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        IF @IdBloco IS NULL
        BEGIN
            INSERT INTO IMOB.Bloco (ID_EMPREENDIMENTO, NOME, ORDEM, USUARIO_CRIACAO) VALUES (@IdEmpreendimento, @Nome, ISNULL(@Ordem, 0), ISNULL(@Usuario, N'sistema'));
            SET @IdBloco = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE b SET b.NOME = @Nome, b.ORDEM = ISNULL(@Ordem, 0), b.DT_ALTERACAO = SYSDATETIME(), b.USUARIO_ALTERACAO = @Usuario FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Bloco gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Já existe um bloco com este nome nesta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o bloco. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
