/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Lote_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui várias unidades de uma vez, por pavimento, tudo ou nada, com número de lote.
                Do pavimento @PavimentoDe ao @PavimentoAte, @QtdPorPavimento em cada um. Número:
                  @Digitos 1 ou 2: pavimento + ordem (2º pavimento, 3ª: 23 ou 203);
                  @Digitos 0: em sequência, a partir de @NumeroInicial.
                @UnidadeInicial preenche o número da unidade no registro, em sequência.
                @SomenteConferir = 1 (padrão): só a prévia. Se algum número já existe, nada entra.
                Todas nascem Disponíveis; áreas e frações entram depois, na ficha.
                Permissão: INCLUIR em IMOB_UNIDADE.
                Devolve SUCESSO, MENSAGEM, QTD, ITENS (JSON) e ID_LOTE.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Lote_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @Tipo = 'SALA', @PavimentoDe = 1, @PavimentoAte = 2, @QtdPorPavimento = 12;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Lote_Gravar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT,
    @IdBloco           INT         = NULL,
    @Tipo              VARCHAR(12),
    @PavimentoDe       SMALLINT,
    @PavimentoAte      SMALLINT    = NULL,
    @QtdPorPavimento   SMALLINT,
    @Digitos           TINYINT     = 2,
    @NumeroInicial     INT         = 1,
    @UnidadeInicial    INT         = NULL,
    @SomenteConferir   BIT         = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Lote_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Max INT = ISNULL(NULLIF(SIS.fn_SIS_Parametro_Inteiro('IMOB_LOTE_MAX'), 0), 300);
    DECLARE @Qtd INT, @IdLote BIGINT, @Itens NVARCHAR(MAX), @Repetidas NVARCHAR(MAX), @Descricao NVARCHAR(400);
    DECLARE @I TABLE (ORDEM INT NOT NULL, PAVIMENTO SMALLINT NOT NULL, NUMERO VARCHAR(20) NOT NULL, NUMERO_UNIDADE VARCHAR(10) NOT NULL, NOME NVARCHAR(40) NOT NULL, EXISTE BIT NOT NULL);

    BEGIN TRY
        SET @Tipo = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @PavimentoAte = ISNULL(@PavimentoAte, @PavimentoDe);
        SET @NumeroInicial = ISNULL(@NumeroInicial, 1);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @Digitos = ISNULL(@Digitos, 2);
        SET @Qtd = (CONVERT(INT, @PavimentoAte) - @PavimentoDe + 1) * @QtdPorPavimento;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para incluir unidades.';
        ELSE
            SET @Recusa = CASE
                WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
                WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.ATIVO = 1) THEN N'O bloco escolhido não é desta obra ou está desativado.'
                WHEN @Tipo NOT IN ('APARTAMENTO', 'SALA', 'LOJA', 'CASA', 'LOTE') THEN N'Tipo inválido: apartamento, sala, loja, casa ou lote.'
                WHEN @PavimentoDe IS NULL OR @PavimentoAte < @PavimentoDe THEN N'Confira os pavimentos: o último não pode ser antes do primeiro.'
                WHEN ISNULL(@QtdPorPavimento, 0) < 1 THEN N'Informe quantas unidades há por pavimento.'
                WHEN @Digitos > 2 THEN N'Numeração inválida.'
                WHEN @Digitos > 0 AND @PavimentoDe < 1 THEN N'No térreo e no subsolo, use a numeração em sequência.'
                WHEN @Digitos = 1 AND @QtdPorPavimento > 9 THEN N'Com mais de 9 unidades por pavimento, use 2 algarismos depois do pavimento.'
                WHEN @Digitos = 2 AND @QtdPorPavimento > 99 THEN N'São no máximo 99 unidades por pavimento.'
                WHEN @NumeroInicial < 0 OR @UnidadeInicial < 0 THEN N'O primeiro número não pode ser negativo.'
                WHEN @Qtd > @Max THEN N'São ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidades; o limite é ' + CONVERT(NVARCHAR(10), @Max) + N' de cada vez.'
                ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        WITH N AS (SELECT TOP (@Qtd) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS N FROM sys.all_columns a CROSS JOIN sys.all_columns b)
        INSERT INTO @I (ORDEM, PAVIMENTO, NUMERO, NUMERO_UNIDADE, NOME, EXISTE)
        SELECT x.N, x.PAV, x.NUM, x.UNI, IMOB.fn_IMOB_Unidade_Nome(@Tipo, x.NUM),
               CASE WHEN EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(u.ID_BLOCO, 0) = ISNULL(@IdBloco, 0)
                                   AND ((u.TIPO = @Tipo AND u.NUMERO = x.NUM) OR (x.UNI <> '' AND u.NUMERO_UNIDADE = x.UNI))) THEN 1 ELSE 0 END
        FROM (SELECT n.N, p.PAV, CONVERT(VARCHAR(20), CASE @Digitos WHEN 0 THEN @NumeroInicial + n.N WHEN 1 THEN p.PAV * 10 + p.POS ELSE p.PAV * 100 + p.POS END) AS NUM,
                     CASE WHEN @UnidadeInicial IS NULL THEN '' ELSE CONVERT(VARCHAR(10), @UnidadeInicial + n.N) END AS UNI
              FROM N n CROSS APPLY (SELECT CONVERT(INT, @PavimentoDe + n.N / @QtdPorPavimento) AS PAV, CONVERT(INT, n.N % @QtdPorPavimento + 1) AS POS) p) x;

        SET @Itens = ISNULL((SELECT i.NUMERO AS numero, i.NOME AS nome, i.NUMERO_UNIDADE AS numeroUnidade, i.PAVIMENTO AS pavimento, CAST(i.EXISTE AS BIT) AS existe FROM @I i ORDER BY i.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SELECT @Repetidas = STRING_AGG(CONVERT(NVARCHAR(MAX), i.NOME), N', ') WITHIN GROUP (ORDER BY i.ORDEM) FROM @I i WHERE i.EXISTE = 1;
        IF @Repetidas IS NOT NULL OR @SomenteConferir = 1
        BEGIN
            SELECT CAST(CASE WHEN @Repetidas IS NULL THEN 1 ELSE 0 END AS BIT) AS SUCESSO, CAST(CASE WHEN @Repetidas IS NULL THEN N'Serão incluídas ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidades.' ELSE LEFT(N'Nada foi incluído. Já existem (veja também a lixeira): ' + @Repetidas + N'.', 400) END AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @Descricao = LEFT(CONVERT(NVARCHAR(10), @Qtd) + N' unidades: ' + (SELECT e.NOME FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento), 400);
        BEGIN TRANSACTION;
            EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'IMOB_UNIDADE', @Descricao = @Descricao, @TabelaReferencia = N'IMOB.Empreendimento', @IdReferencia = @IdEmpreendimento, @IdLote = @IdLote OUTPUT;
            INSERT INTO IMOB.Unidade (ID_EMPREENDIMENTO, ID_BLOCO, TIPO, NUMERO, NUMERO_UNIDADE, PAVIMENTO, ID_LOTE, USUARIO_CRIACAO)
            SELECT @IdEmpreendimento, @IdBloco, @Tipo, i.NUMERO, i.NUMERO_UNIDADE, i.PAVIMENTO, @IdLote, ISNULL(@Usuario, N'sistema') FROM @I i ORDER BY i.ORDEM;
            INSERT INTO IMOB.Unidade_Situacao (ID_UNIDADE, SITUACAO, ORIGEM, USUARIO_CRIACAO)
            SELECT u.ID_UNIDADE, 'DISPONIVEL', 'CADASTRO', ISNULL(@Usuario, N'sistema') FROM IMOB.Unidade u WHERE u.ID_LOTE = @IdLote;
            EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Incluídas ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidades (lote ' + CONVERT(NVARCHAR(20), @IdLote) + N').' AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, @IdLote AS ID_LOTE;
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

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível incluir as unidades. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
    END CATCH;
END;
GO
