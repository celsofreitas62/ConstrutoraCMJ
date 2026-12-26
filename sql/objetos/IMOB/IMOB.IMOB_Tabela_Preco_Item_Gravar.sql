/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Item_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Grava o preço de uma ou mais unidades num rascunho, tudo ou nada.
                @Precos (JSON): [{"idUnidade": 1, "preco": 450000.00}]; preço nulo tira a unidade da
                tabela. Quem não vem na lista fica como está.
                Unidade vendida ou permutada não entra (regra 5 do desenho).
                Permissão: ALTERAR em IMOB_TABELA_PRECO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Item_Gravar @IdUsuario = 2, @IdTabela = 1, @Precos = N'[{"idUnidade":1,"preco":450000}]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Item_Gravar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @Precos     NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Item_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Situacao VARCHAR(10), @Obra INT, @Vigente INT, @Qtd INT;
    DECLARE @P TABLE (ID_UNIDADE INT NULL, TEXTO NVARCHAR(50) NULL, PRECO DECIMAL(18,2) NULL);

    BEGIN TRY
        IF ISJSON(@Precos) = 1
            INSERT INTO @P (ID_UNIDADE, TEXTO, PRECO)
            SELECT TRY_CONVERT(INT, JSON_VALUE(j.value, '$.idUnidade')), JSON_VALUE(j.value, '$.preco'), TRY_CONVERT(DECIMAL(18,2), JSON_VALUE(j.value, '$.preco'))
            FROM OPENJSON(@Precos) j WHERE j.type = 5;

        BEGIN TRANSACTION;
        SELECT @Situacao = t.SITUACAO, @Obra = t.ID_EMPREENDIMENTO FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;
        SELECT @Vigente = t.ID_TABELA_PRECO FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @Obra AND t.SITUACAO = 'VIGENTE';

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'ALTERAR') = 0 THEN N'Você não tem permissão para alterar preços.'
            WHEN @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Situacao <> 'RASCUNHO' THEN N'Só o rascunho pode ser alterado. Para mudar preços, crie outra tabela.'
            WHEN NOT EXISTS (SELECT 1 FROM @P) THEN N'Informe o preço de pelo menos uma unidade.'
            WHEN EXISTS (SELECT 1 FROM @P p GROUP BY p.ID_UNIDADE HAVING COUNT(*) > 1) THEN N'Há unidade repetida na lista de preços.'
            WHEN EXISTS (SELECT 1 FROM @P p WHERE (p.TEXTO IS NOT NULL AND ISNULL(p.PRECO, 0) <= 0)) THEN N'O preço tem de ser um valor maior que zero.'
            WHEN EXISTS (SELECT 1 FROM @P p WHERE NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = p.ID_UNIDADE AND u.ID_EMPREENDIMENTO = @Obra AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL))
                 THEN N'Há unidade que não é desta obra ou está desativada.'
            WHEN EXISTS (SELECT 1 FROM @P p INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = p.ID_UNIDADE WHERE u.SITUACAO IN ('VENDIDA', 'PERMUTADA')) THEN N'Unidade vendida ou permutada não entra na tabela de preços.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SELECT @Qtd = COUNT(*) FROM @P;
        DELETE i FROM IMOB.Tabela_Preco_Item i INNER JOIN @P p ON p.ID_UNIDADE = i.ID_UNIDADE WHERE i.ID_TABELA_PRECO = @IdTabela AND p.PRECO IS NULL;
        UPDATE i SET i.PRECO = p.PRECO, i.ORIGEM_PRECO = 'DIGITADO', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Tabela_Preco_Item i INNER JOIN @P p ON p.ID_UNIDADE = i.ID_UNIDADE WHERE i.ID_TABELA_PRECO = @IdTabela AND p.PRECO <> i.PRECO;
        INSERT INTO IMOB.Tabela_Preco_Item (ID_TABELA_PRECO, ID_UNIDADE, PRECO, PRECO_ANTERIOR, ORIGEM_PRECO, USUARIO_CRIACAO)
        SELECT @IdTabela, p.ID_UNIDADE, p.PRECO, v.PRECO, 'DIGITADO', @Usuario
        FROM @P p LEFT JOIN IMOB.Tabela_Preco_Item v ON v.ID_TABELA_PRECO = @Vigente AND v.ID_UNIDADE = p.ID_UNIDADE
        WHERE p.PRECO IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Tabela_Preco_Item x WHERE x.ID_TABELA_PRECO = @IdTabela AND x.ID_UNIDADE = p.ID_UNIDADE);
        UPDATE t SET t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Qtd = 1 THEN N'Preço gravado.' ELSE N'Preços gravados: ' + CONVERT(NVARCHAR(10), @Qtd) + N'.' END AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar os preços. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID;
    END CATCH;
END;
GO
