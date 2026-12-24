/*******************************************************************************
  Objeto      : [FIN].[FIN_Conferencia_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Ações da tela Conferência diária (P25):
                CONFERIR  roda a conferência agora (ação EXECUTAR; não manda
                          e-mail);
                IGNORAR   um ou vários casos em aberto, com motivo (ALTERAR);
                REABRIR   caso ignorado volta a ABERTO (ALTERAR).
                @Ids: JSON com os números, ex.: [1,2,3]. Tudo ou nada: se algum
                caso não puder, nada muda. O motivo fica em SIS.Aviso_Confirmado.
                Devolve SUCESSO, MENSAGEM, ID, QTD.
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Conferencia_Gravar]
    @IdUsuario  INT,
    @Acao       VARCHAR(10),
    @Ids        NVARCHAR(MAX) = NULL,
    @Motivo     NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Conferencia_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Msg        NVARCHAR(400);
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @Novos INT, @Abertos INT, @Qtd INT = 0, @Feitos INT;
    DECLARE @c TABLE (ID BIGINT NOT NULL PRIMARY KEY);

    BEGIN TRY
        SET @Acao   = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF @Acao NOT IN ('CONFERIR', 'IGNORAR', 'REABRIR')
            SET @Recusa = N'Ação inválida.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CONFERENCIA', CASE @Acao WHEN 'CONFERIR' THEN 'EXECUTAR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = CASE @Acao WHEN 'CONFERIR' THEN N'Você não tem permissão para rodar a conferência.' ELSE N'Você não tem permissão para mudar os casos da conferência.' END;
        ELSE IF @Acao <> 'CONFERIR' AND ISNULL(ISJSON(@Ids), 0) = 0
            SET @Recusa = N'Escolha pelo menos um caso.';
        ELSE IF @Acao = 'IGNORAR' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo (pelo menos 5 letras).';

        IF @Recusa = N'' AND @Acao <> 'CONFERIR'
        BEGIN
            INSERT INTO @c (ID) SELECT DISTINCT TRY_CONVERT(BIGINT, j.value) FROM OPENJSON(@Ids) j WHERE TRY_CONVERT(BIGINT, j.value) IS NOT NULL;
            SET @Qtd = (SELECT COUNT(*) FROM @c);
            IF @Qtd = 0 SET @Recusa = N'Escolha pelo menos um caso.';
        END;

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, @Recusa AS MENSAGEM, CAST(NULL AS BIGINT) AS ID, 0 AS QTD;
            RETURN;
        END;

        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        IF @Acao = 'CONFERIR'
        BEGIN
            SET @EtapaAtual = 'Conferência';
            EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = @Usuario, @QtdNovos = @Novos OUTPUT, @QtdAbertos = @Abertos OUTPUT;
            SELECT CAST(1 AS BIT) AS SUCESSO,
                   CAST(N'Conferência feita: ' + CONVERT(NVARCHAR(10), @Novos) + N' caso(s) novo(s), ' + CONVERT(NVARCHAR(10), @Abertos) + N' em aberto.' AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(NULL AS BIGINT) AS ID, @Abertos AS QTD;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;
        SELECT @Feitos = COUNT(*) FROM FIN.Conferencia_Caso x WITH (UPDLOCK, HOLDLOCK) INNER JOIN @c c ON c.ID = x.ID_CONFERENCIA_CASO
        WHERE x.SITUACAO = CASE @Acao WHEN 'IGNORAR' THEN 'ABERTO' ELSE 'IGNORADO' END;
        IF @Feitos <> @Qtd
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'A situação de algum caso mudou enquanto a tela estava aberta. Nada foi gravado: atualize a lista e tente de novo.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID, 0 AS QTD;
            RETURN;
        END;

        UPDATE x
           SET x.SITUACAO         = CASE @Acao WHEN 'IGNORAR' THEN 'IGNORADO' ELSE 'ABERTO' END,
               x.DT_IGNORADO      = CASE @Acao WHEN 'IGNORAR' THEN @Agora END,
               x.USUARIO_IGNORADO = CASE @Acao WHEN 'IGNORAR' THEN @Usuario ELSE N'' END,
               x.MOTIVO_IGNORADO  = CASE @Acao WHEN 'IGNORAR' THEN @Motivo ELSE N'' END,
               x.DT_ALTERACAO = @Agora, x.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Conferencia_Caso x INNER JOIN @c c ON c.ID = x.ID_CONFERENCIA_CASO;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Conferencia_Caso', x.ID_CONFERENCIA_CASO, CASE @Acao WHEN 'IGNORAR' THEN 'CONF_IGNORAR' ELSE 'CONF_REABRIR' END, 'MOTIVO', LEFT(x.DESCRICAO, 400), @Motivo, @IdUsuario, @Usuario
        FROM FIN.Conferencia_Caso x INNER JOIN @c c ON c.ID = x.ID_CONFERENCIA_CASO;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CONVERT(NVARCHAR(10), @Feitos) + CASE @Acao WHEN 'IGNORAR' THEN N' caso(s) ignorado(s).' ELSE N' caso(s) reaberto(s).' END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, @Feitos AS QTD;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @Msg = CASE WHEN ERROR_NUMBER() = 50001 THEN LEFT(ERROR_MESSAGE(), 400) ELSE N'Não foi possível concluir. O erro foi registrado para análise.' END;

        IF XACT_STATE() <> -1 AND ERROR_NUMBER() <> 50001
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, @Msg AS MENSAGEM, CAST(NULL AS BIGINT) AS ID, 0 AS QTD;
    END CATCH;
END;
GO
