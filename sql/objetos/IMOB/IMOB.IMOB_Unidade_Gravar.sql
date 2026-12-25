/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui (@IdUnidade vazio) ou altera uma unidade. A nova nasce Disponível; a
                situação só muda pela IMOB_Unidade_Situacao_Gravar. Não pode repetir número nem
                número da unidade no mesmo bloco; a unidade não troca de obra. A ficha manda
                todos os campos: vazio apaga.
                Unidade vendida ou permutada: mudar número, área ou fração já preenchidos pede
                motivo (o contrato foi feito com os dados antigos); preencher o que falta, não.
                Permissão: INCLUIR ou ALTERAR em IMOB_UNIDADE.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON: codigo, nivel, mensagem,
                campo), como no Financeiro.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @Tipo = 'SALA', @Numero = '105';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Gravar]
    @IdUsuario               INT,
    @IdUnidade               INT             = NULL,
    @IdEmpreendimento        INT,
    @IdBloco                 INT             = NULL,
    @Tipo                    VARCHAR(12),
    @Numero                  VARCHAR(20),
    @NumeroUnidade           VARCHAR(10)     = NULL,
    @Pavimento               SMALLINT        = NULL,
    @Dormitorios             TINYINT         = NULL,
    @Suites                  TINYINT         = NULL,
    @Banheiros               TINYINT         = NULL,
    @Comodos                 NVARCHAR(1000)  = NULL,
    @AreaPrivativa           DECIMAL(12,4)   = NULL,
    @AreaPrivativaPadrao     DECIMAL(12,4)   = NULL,
    @AreaPrivativaDiferente  DECIMAL(12,4)   = NULL,
    @AreaVaranda             DECIMAL(12,4)   = NULL,
    @AreaGaragem             DECIMAL(12,4)   = NULL,
    @AreaComum               DECIMAL(12,4)   = NULL,
    @AreaTotal               DECIMAL(12,4)   = NULL,
    @AreaDescoberta          DECIMAL(12,4)   = NULL,
    @FracaoIdeal             DECIMAL(9,6)    = NULL,
    @FracaoTerreno           DECIMAL(12,4)   = NULL,
    @Matricula               NVARCHAR(40)    = NULL,
    @Confrontacoes           NVARCHAR(1000)  = NULL,
    @DescricaoContrato       NVARCHAR(4000)  = NULL,
    @Observacao              NVARCHAR(1000)  = NULL,
    @AvisosConfirmados       NVARCHAR(1000)  = NULL,
    @Motivo                  NVARCHAR(400)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Avisos     NVARCHAR(MAX) = N'[]';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Regra      TABLE (CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, CAMPO VARCHAR(40) NOT NULL);
    DECLARE @Situacao VARCHAR(12), @ObraAntes INT, @Nova BIT = CASE WHEN @IdUnidade IS NULL THEN 1 ELSE 0 END;

    BEGIN TRY
        SET @Tipo = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Numero = UPPER(LTRIM(RTRIM(ISNULL(@Numero, ''))));
        SET @NumeroUnidade = UPPER(LTRIM(RTRIM(ISNULL(@NumeroUnidade, ''))));
        SET @Comodos = LTRIM(RTRIM(ISNULL(@Comodos, N'')));
        SET @Matricula = LTRIM(RTRIM(ISNULL(@Matricula, N'')));
        SET @Confrontacoes = LTRIM(RTRIM(ISNULL(@Confrontacoes, N'')));
        SET @DescricaoContrato = LTRIM(RTRIM(ISNULL(@DescricaoContrato, N'')));
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', CASE WHEN @Nova = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar unidades.';
        IF @Recusa = N'' AND @Nova = 0
        BEGIN
            SELECT @Situacao = u.SITUACAO, @ObraAntes = u.ID_EMPREENDIMENTO FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade;
            SET @Recusa = CASE WHEN @Situacao IS NULL THEN N'Unidade não encontrada.'
                               WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Unidade', @IdUnidade) = 1 THEN N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).'
                               WHEN @ObraAntes <> ISNULL(@IdEmpreendimento, 0) THEN N'A unidade não pode trocar de obra.' ELSE N'' END;
        END;
        IF @Recusa = N''
            SET @Recusa = CASE
                WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
                WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.ATIVO = 1) THEN N'O bloco escolhido não é desta obra ou está desativado.'
                WHEN @Tipo NOT IN ('APARTAMENTO', 'SALA', 'LOJA', 'CASA', 'LOTE') THEN N'Tipo inválido: apartamento, sala, loja, casa ou lote.'
                WHEN @Numero = '' THEN N'Informe o número da unidade.'
                WHEN @Suites > @Dormitorios THEN N'As suítes já contam nos dormitórios: não podem ser mais do que eles.'
                WHEN @AreaPrivativa < 0 OR @AreaPrivativaPadrao < 0 OR @AreaPrivativaDiferente < 0 OR @AreaVaranda < 0 OR @AreaGaragem < 0 OR @AreaComum < 0
                     OR @AreaTotal < 0 OR @AreaDescoberta < 0 OR @FracaoTerreno < 0 THEN N'A área não pode ser negativa.'
                WHEN @FracaoIdeal <= 0 OR @FracaoIdeal > 100 THEN N'A fração ideal é um percentual maior que 0 e até 100.'
                WHEN EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(u.ID_BLOCO, 0) = ISNULL(@IdBloco, 0) AND u.TIPO = @Tipo AND u.NUMERO = @Numero AND u.ID_UNIDADE <> ISNULL(@IdUnidade, 0))
                     THEN N'Já existe ' + IMOB.fn_IMOB_Unidade_Nome(@Tipo, @Numero) + N' nesta obra (veja também a lixeira).'
                WHEN @NumeroUnidade <> '' AND EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(u.ID_BLOCO, 0) = ISNULL(@IdBloco, 0) AND u.NUMERO_UNIDADE = @NumeroUnidade AND u.ID_UNIDADE <> ISNULL(@IdUnidade, 0))
                     THEN N'O número da unidade ' + CONVERT(NVARCHAR(10), @NumeroUnidade) + N' já é de outra unidade desta obra (veja também a lixeira).'
                ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF @Situacao IN ('VENDIDA', 'PERMUTADA')
           AND EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade
                       AND (u.NUMERO <> @Numero OR u.TIPO <> @Tipo OR (u.NUMERO_UNIDADE <> '' AND u.NUMERO_UNIDADE <> @NumeroUnidade)
                            OR (u.AREA_PRIVATIVA IS NOT NULL AND ISNULL(@AreaPrivativa, -1) <> u.AREA_PRIVATIVA) OR (u.AREA_PRIVATIVA_PADRAO IS NOT NULL AND ISNULL(@AreaPrivativaPadrao, -1) <> u.AREA_PRIVATIVA_PADRAO) OR (u.AREA_PRIVATIVA_DIFERENTE IS NOT NULL AND ISNULL(@AreaPrivativaDiferente, -1) <> u.AREA_PRIVATIVA_DIFERENTE) OR (u.AREA_COMUM IS NOT NULL AND ISNULL(@AreaComum, -1) <> u.AREA_COMUM) OR (u.AREA_TOTAL IS NOT NULL AND ISNULL(@AreaTotal, -1) <> u.AREA_TOTAL) OR (u.AREA_DESCOBERTA IS NOT NULL AND ISNULL(@AreaDescoberta, -1) <> u.AREA_DESCOBERTA) OR (u.FRACAO_IDEAL IS NOT NULL AND ISNULL(@FracaoIdeal, -1) <> u.FRACAO_IDEAL) OR (u.FRACAO_TERRENO IS NOT NULL AND ISNULL(@FracaoTerreno, -1) <> u.FRACAO_TERRENO)))
            INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('UNIDADE_VENDIDA', 'MOTIVO', N'A unidade está ' + LOWER(IMOB.fn_IMOB_Situacao_Nome(@Situacao)) + N': o contrato foi feito com o número, as áreas e a fração antigos. Informe o motivo da mudança.', 'numero');

        -- Resultado das regras (mesmo formato do Financeiro)
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.CAMPO AS campo FROM @Regra r FOR JSON PATH), N'[]');
        IF EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.CODIGO;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;
        IF (EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM @Regra r WHERE r.NIVEL = 'AVISO' AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(CASE WHEN EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') THEN N'Informe o motivo para gravar.' ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(1 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;
        IF @Nova = 1
        BEGIN
            INSERT INTO IMOB.Unidade (ID_EMPREENDIMENTO, ID_BLOCO, TIPO, NUMERO, NUMERO_UNIDADE, PAVIMENTO,
                                    DORMITORIOS, SUITES, BANHEIROS, COMODOS, AREA_PRIVATIVA, AREA_PRIVATIVA_PADRAO,
                                    AREA_PRIVATIVA_DIFERENTE, AREA_VARANDA, AREA_GARAGEM, AREA_COMUM, AREA_TOTAL, AREA_DESCOBERTA,
                                    FRACAO_IDEAL, FRACAO_TERRENO, MATRICULA, CONFRONTACOES, DESCRICAO_CONTRATO, OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdEmpreendimento, @IdBloco, @Tipo, @Numero, @NumeroUnidade, @Pavimento,
                                    @Dormitorios, @Suites, @Banheiros, @Comodos, @AreaPrivativa, @AreaPrivativaPadrao,
                                    @AreaPrivativaDiferente, @AreaVaranda, @AreaGaragem, @AreaComum, @AreaTotal, @AreaDescoberta,
                                    @FracaoIdeal, @FracaoTerreno, @Matricula, @Confrontacoes, @DescricaoContrato, @Observacao, ISNULL(@Usuario, N'sistema'));
            SET @IdUnidade = SCOPE_IDENTITY();
            INSERT INTO IMOB.Unidade_Situacao (ID_UNIDADE, SITUACAO, ORIGEM, USUARIO_CRIACAO) VALUES (@IdUnidade, 'DISPONIVEL', 'CADASTRO', ISNULL(@Usuario, N'sistema'));
        END
        ELSE
            UPDATE t
               SET t.ID_EMPREENDIMENTO = @IdEmpreendimento, t.ID_BLOCO = @IdBloco, t.TIPO = @Tipo, t.NUMERO = @Numero,
                   t.NUMERO_UNIDADE = @NumeroUnidade, t.PAVIMENTO = @Pavimento, t.DORMITORIOS = @Dormitorios, t.SUITES = @Suites,
                   t.BANHEIROS = @Banheiros, t.COMODOS = @Comodos, t.AREA_PRIVATIVA = @AreaPrivativa, t.AREA_PRIVATIVA_PADRAO = @AreaPrivativaPadrao,
                   t.AREA_PRIVATIVA_DIFERENTE = @AreaPrivativaDiferente, t.AREA_VARANDA = @AreaVaranda, t.AREA_GARAGEM = @AreaGaragem, t.AREA_COMUM = @AreaComum,
                   t.AREA_TOTAL = @AreaTotal, t.AREA_DESCOBERTA = @AreaDescoberta, t.FRACAO_IDEAL = @FracaoIdeal, t.FRACAO_TERRENO = @FracaoTerreno,
                   t.MATRICULA = @Matricula, t.CONFRONTACOES = @Confrontacoes, t.DESCRICAO_CONTRATO = @DescricaoContrato, t.OBSERVACAO = @Observacao,
                   t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
            FROM IMOB.Unidade t
            WHERE t.ID_UNIDADE = @IdUnidade;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            SELECT N'IMOB.Unidade', @IdUnidade, r.CODIGO, r.NIVEL, r.MENSAGEM, CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END, @IdUsuario, ISNULL(@Usuario, N'sistema')
            FROM @Regra r;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Unidade gravada.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este número acabou de ser usado em outra unidade desta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a unidade. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
