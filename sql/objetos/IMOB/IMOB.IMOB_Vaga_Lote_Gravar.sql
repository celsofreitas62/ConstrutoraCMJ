/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Vaga_Lote_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui várias vagas livres de uma vez (ex.: 1 a 40 no subsolo 1), tudo ou nada, com
                número de lote. @SomenteConferir = 1 (padrão): só a prévia.
                Permissão: INCLUIR em IMOB_UNIDADE.
                Devolve SUCESSO, MENSAGEM, QTD, ITENS (JSON) e ID_LOTE.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Vaga_Lote_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @NumeroDe = 1, @NumeroAte = 40, @LocalVaga = N'Subsolo 1';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Vaga_Lote_Gravar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT,
    @IdBloco           INT            = NULL,
    @NumeroDe          INT,
    @NumeroAte         INT,
    @LocalVaga         NVARCHAR(60)   = NULL,
    @Coberta           BIT            = 1,
    @Area              DECIMAL(12,4)  = NULL,
    @SomenteConferir   BIT            = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Vaga_Lote_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Max INT = ISNULL(NULLIF(SIS.fn_SIS_Parametro_Inteiro('IMOB_LOTE_MAX'), 0), 300);
    DECLARE @Qtd INT, @IdLote BIGINT, @Itens NVARCHAR(MAX), @Repetidas NVARCHAR(MAX), @Descricao NVARCHAR(400);
    DECLARE @I TABLE (ORDEM INT NOT NULL, NUMERO VARCHAR(10) NOT NULL, NOME NVARCHAR(40) NOT NULL, EXISTE BIT NOT NULL);

    BEGIN TRY
        SET @LocalVaga = LTRIM(RTRIM(ISNULL(@LocalVaga, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para incluir vagas.';
        ELSE
            SET @Recusa = CASE
                WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
                WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.ATIVO = 1) THEN N'O bloco escolhido não é desta obra ou está desativado.'
                WHEN ISNULL(@NumeroDe, -1) < 0 OR ISNULL(@NumeroAte, -1) < @NumeroDe OR @NumeroAte > 99999 THEN N'Confira os números: o último não pode ser antes do primeiro.'
                WHEN @NumeroAte - @NumeroDe + 1 > @Max THEN N'São ' + CONVERT(NVARCHAR(10), @NumeroAte - @NumeroDe + 1) + N' vagas; o limite é ' + CONVERT(NVARCHAR(10), @Max) + N' de cada vez.'
                WHEN @Area <= 0 THEN N'A área tem de ser maior que zero.'
                ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        SET @Qtd = @NumeroAte - @NumeroDe + 1;
        WITH N AS (SELECT TOP (@Qtd) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS N FROM sys.all_columns a CROSS JOIN sys.all_columns b)
        INSERT INTO @I (ORDEM, NUMERO, NOME, EXISTE)
        SELECT n.N, CONVERT(VARCHAR(10), @NumeroDe + n.N), N'Vaga ' + CONVERT(NVARCHAR(10), @NumeroDe + n.N),
               CASE WHEN EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(v.ID_BLOCO, 0) = ISNULL(@IdBloco, 0) AND v.NUMERO = CONVERT(VARCHAR(10), @NumeroDe + n.N)) THEN 1 ELSE 0 END
        FROM N n;

        SET @Itens = ISNULL((SELECT i.NUMERO AS numero, i.NOME AS nome, CAST(i.EXISTE AS BIT) AS existe FROM @I i ORDER BY i.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SELECT @Repetidas = STRING_AGG(CONVERT(NVARCHAR(MAX), i.NOME), N', ') WITHIN GROUP (ORDER BY i.ORDEM) FROM @I i WHERE i.EXISTE = 1;
        IF @Repetidas IS NOT NULL OR @SomenteConferir = 1
        BEGIN
            SELECT CAST(CASE WHEN @Repetidas IS NULL THEN 1 ELSE 0 END AS BIT) AS SUCESSO, CAST(CASE WHEN @Repetidas IS NULL THEN N'Serão incluídas ' + CONVERT(NVARCHAR(10), @Qtd) + N' vagas.' ELSE LEFT(N'Nada foi incluído. Já existem (veja também a lixeira): ' + @Repetidas + N'.', 400) END AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @Descricao = LEFT(CONVERT(NVARCHAR(10), @Qtd) + N' vagas: ' + (SELECT e.NOME FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento), 400);
        BEGIN TRANSACTION;
            EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'IMOB_VAGA', @Descricao = @Descricao, @TabelaReferencia = N'IMOB.Empreendimento', @IdReferencia = @IdEmpreendimento, @IdLote = @IdLote OUTPUT;
            INSERT INTO IMOB.Vaga (ID_EMPREENDIMENTO, ID_BLOCO, NUMERO, LOCAL_VAGA, COBERTA, AREA, ID_LOTE, USUARIO_CRIACAO)
            SELECT @IdEmpreendimento, @IdBloco, i.NUMERO, @LocalVaga, ISNULL(@Coberta, 1), @Area, @IdLote, ISNULL(@Usuario, N'sistema') FROM @I i ORDER BY i.ORDEM;
            EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Incluídas ' + CONVERT(NVARCHAR(10), @Qtd) + N' vagas (lote ' + CONVERT(NVARCHAR(20), @IdLote) + N').' AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, @IdLote AS ID_LOTE;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Um dos números acabou de ser incluído por outra pessoa. Nada foi gravado.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível incluir as vagas. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
    END CATCH;
END;
GO
