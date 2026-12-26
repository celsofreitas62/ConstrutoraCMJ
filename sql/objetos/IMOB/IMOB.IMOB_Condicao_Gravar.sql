/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Condicao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Grava a condição de pagamento de um rascunho: o modelo da obra (@IdUnidade vazio) ou a
                própria de uma unidade. Troca a condição inteira. As partes têm de somar 100% do preço
                (regra 6 do desenho).
                @Itens (JSON), na ordem: [{"tipo": "ENTRADA", "qtd": 1, "percentual": 10, "primeiroMes": 0}].
                Lista vazia ([]) na unidade: ela volta a usar o modelo da obra.
                Permissão: ALTERAR em IMOB_TABELA_PRECO. Devolve SUCESSO, MENSAGEM, ID (da condição).

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Condicao_Gravar @IdUsuario = 2, @IdTabela = 1, @Itens = N'[{"tipo":"AVISTA","qtd":1,"percentual":100}]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Condicao_Gravar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @IdUnidade  INT            = NULL,
    @Itens      NVARCHAR(MAX),
    @Observacao NVARCHAR(400)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Condicao_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Situacao VARCHAR(10), @Obra INT, @IdCondicao INT, @Soma DECIMAL(18,4), @Qtd INT;
    DECLARE @I TABLE (ORDEM SMALLINT NOT NULL, TIPO VARCHAR(15) NULL, QTD INT NULL, PERCENTUAL DECIMAL(9,4) NULL, PRIMEIRO_MES INT NULL);

    BEGIN TRY
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        IF ISJSON(@Itens) = 1
            INSERT INTO @I (ORDEM, TIPO, QTD, PERCENTUAL, PRIMEIRO_MES)
            SELECT CONVERT(SMALLINT, j.[key]) + 1, UPPER(LEFT(JSON_VALUE(j.value, '$.tipo'), 15)), TRY_CONVERT(INT, JSON_VALUE(j.value, '$.qtd')),
                   TRY_CONVERT(DECIMAL(9,4), JSON_VALUE(j.value, '$.percentual')), TRY_CONVERT(INT, ISNULL(JSON_VALUE(j.value, '$.primeiroMes'), '0'))
            FROM OPENJSON(@Itens) j WHERE j.type = 5;
        SELECT @Qtd = COUNT(*), @Soma = SUM(i.PERCENTUAL) FROM @I i;

        BEGIN TRANSACTION;
        SELECT @Situacao = t.SITUACAO, @Obra = t.ID_EMPREENDIMENTO FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;
        SELECT @IdCondicao = c.ID_CONDICAO FROM IMOB.Condicao c WHERE c.ID_TABELA_PRECO = @IdTabela AND ISNULL(c.ID_UNIDADE, 0) = ISNULL(@IdUnidade, 0);

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'ALTERAR') = 0 THEN N'Você não tem permissão para alterar a condição de pagamento.'
            WHEN @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Situacao <> 'RASCUNHO' THEN N'Só o rascunho pode ser alterado. Para mudar a condição, crie outra tabela.'
            WHEN @IdUnidade IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade AND u.ID_EMPREENDIMENTO = @Obra AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL) THEN N'A unidade não é desta obra ou está desativada.'
            WHEN EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade AND u.SITUACAO IN ('VENDIDA', 'PERMUTADA')) THEN N'Unidade vendida ou permutada não entra na tabela de preços.'
            WHEN ISNULL(ISJSON(@Itens), 0) = 0 THEN N'Informe as partes da condição de pagamento.'
            WHEN @Qtd = 0 AND @IdUnidade IS NULL THEN N'Informe pelo menos uma parte da condição de pagamento.'
            WHEN EXISTS (SELECT 1 FROM @I i WHERE i.TIPO IS NULL OR IMOB.fn_IMOB_Condicao_Tipo_Nome(i.TIPO) = N'') THEN N'Há parte com tipo inválido na condição de pagamento.'
            WHEN EXISTS (SELECT 1 FROM @I i WHERE i.QTD IS NULL OR i.QTD NOT BETWEEN 1 AND 480) THEN N'A quantidade de parcelas vai de 1 a 480.'
            WHEN EXISTS (SELECT 1 FROM @I i WHERE i.PERCENTUAL IS NULL OR i.PERCENTUAL <= 0) THEN N'O percentual de cada parte tem de ser maior que zero.'
            WHEN EXISTS (SELECT 1 FROM @I i WHERE i.PRIMEIRO_MES IS NULL OR i.PRIMEIRO_MES NOT BETWEEN 0 AND 600) THEN N'O início de cada parte vai de 0 (no ato) a 600 meses.'
            WHEN @Qtd > 0 AND @Soma <> 100 THEN N'As partes somam ' + FORMAT(@Soma, N'0.####', N'pt-BR') + N'% do preço, e não 100%.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdCondicao AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        DELETE i FROM IMOB.Condicao_Item i WHERE i.ID_CONDICAO = @IdCondicao;
        IF @Qtd = 0
        BEGIN
            DELETE c FROM IMOB.Condicao c WHERE c.ID_CONDICAO = @IdCondicao;
            SET @IdCondicao = NULL;
        END
        ELSE
        BEGIN
            IF @IdCondicao IS NULL
            BEGIN
                INSERT INTO IMOB.Condicao (ID_TABELA_PRECO, ID_UNIDADE, OBSERVACAO, USUARIO_CRIACAO) VALUES (@IdTabela, @IdUnidade, @Observacao, @Usuario);
                SET @IdCondicao = SCOPE_IDENTITY();
            END
            ELSE
                UPDATE c SET c.OBSERVACAO = @Observacao, c.DT_ALTERACAO = SYSDATETIME(), c.USUARIO_ALTERACAO = @Usuario FROM IMOB.Condicao c WHERE c.ID_CONDICAO = @IdCondicao;
            INSERT INTO IMOB.Condicao_Item (ID_CONDICAO, ORDEM, TIPO, QTD_PARCELAS, PERCENTUAL, PRIMEIRO_MES, USUARIO_CRIACAO)
            SELECT @IdCondicao, i.ORDEM, i.TIPO, i.QTD, i.PERCENTUAL, i.PRIMEIRO_MES, @Usuario FROM @I i ORDER BY i.ORDEM;
        END;
        UPDATE t SET t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Qtd = 0 THEN N'A unidade volta a usar a condição da obra.' ELSE N'Condição de pagamento gravada.' END AS NVARCHAR(400)) AS MENSAGEM, @IdCondicao AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a condição de pagamento. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END CATCH;
END;
GO
