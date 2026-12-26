/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Tabela_Preco_Vigorar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Põe o rascunho em vigor: a tabela que valia passa a Anterior, e as unidades vendidas,
                permutadas ou desativadas depois do rascunho saem dele. Não mexe em unidade vendida nem
                em parcela de cliente (regra 5 do desenho).
                Confere pela fn_IMOB_Tabela_Preco_Conferencia: BLOQUEIO recusa; AVISO espera a
                confirmação em @AvisosConfirmados (códigos separados por vírgula), que fica registrada.
                Permissão: APROVAR em IMOB_TABELA_PRECO.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON), como no Financeiro.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Tabela_Preco_Vigorar @IdUsuario = 2, @IdTabela = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Tabela_Preco_Vigorar]
    @IdUsuario  INT,
    @IdTabela   INT,
    @AvisosConfirmados NVARCHAR(1000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Tabela_Preco_Vigorar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Situacao VARCHAR(10), @Obra INT, @MesBase DATE, @Avisos NVARCHAR(MAX) = N'[]', @Sairam INT = 0;
    DECLARE @Regra TABLE (CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, ORDEM INT NOT NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        BEGIN TRANSACTION;
        SELECT @Situacao = t.SITUACAO, @Obra = t.ID_EMPREENDIMENTO, @MesBase = t.MES_BASE FROM IMOB.Tabela_Preco t WITH (UPDLOCK, HOLDLOCK) WHERE t.ID_TABELA_PRECO = @IdTabela;
        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'APROVAR') = 0 THEN N'Você não tem permissão para pôr tabela de preços em vigor.'
            WHEN @Situacao IS NULL THEN N'Tabela de preços não encontrada.'
            WHEN @Situacao <> 'RASCUNHO' THEN N'Só um rascunho pode ser posto em vigor.'
            WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_EMPREENDIMENTO = @Obra AND e.ATIVO = 1) THEN N'O empreendimento está desativado: reative-o antes.'
            ELSE N'' END;
        IF @Recusa = N''
        BEGIN
            INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM, ORDEM) SELECT c.CODIGO, c.NIVEL, c.MENSAGEM, c.ORDEM FROM IMOB.fn_IMOB_Tabela_Preco_Conferencia(@IdTabela) c WHERE c.NIVEL IN ('BLOQUEIO', 'AVISO');
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, '' AS campo FROM @Regra r ORDER BY r.ORDEM FOR JSON PATH), N'[]');
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
        END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;
        IF EXISTS (SELECT 1 FROM @Regra r WHERE NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
        BEGIN
            COMMIT TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Confira os avisos antes de pôr em vigor.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, CAST(1 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        -- saem do rascunho as que não estão mais à venda (e a condição própria delas)
        DELETE ci FROM IMOB.Condicao_Item ci INNER JOIN IMOB.Condicao c ON c.ID_CONDICAO = ci.ID_CONDICAO INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = c.ID_UNIDADE
        WHERE c.ID_TABELA_PRECO = @IdTabela AND (u.SITUACAO IN ('VENDIDA', 'PERMUTADA') OR u.ATIVO = 0);
        DELETE c FROM IMOB.Condicao c INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = c.ID_UNIDADE WHERE c.ID_TABELA_PRECO = @IdTabela AND (u.SITUACAO IN ('VENDIDA', 'PERMUTADA') OR u.ATIVO = 0);
        DELETE i FROM IMOB.Tabela_Preco_Item i INNER JOIN IMOB.Unidade u ON u.ID_UNIDADE = i.ID_UNIDADE WHERE i.ID_TABELA_PRECO = @IdTabela AND (u.SITUACAO IN ('VENDIDA', 'PERMUTADA') OR u.ATIVO = 0);
        SET @Sairam = @@ROWCOUNT;

        UPDATE t SET t.SITUACAO = 'ANTERIOR', t.DT_FIM_VIGENCIA = SYSDATETIME(), t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Tabela_Preco t WHERE t.ID_EMPREENDIMENTO = @Obra AND t.SITUACAO = 'VIGENTE';
        UPDATE t SET t.SITUACAO = 'VIGENTE', t.DT_VIGENCIA = SYSDATETIME(), t.USUARIO_VIGENCIA = @Usuario, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdTabela;
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'IMOB.Tabela_Preco', @IdTabela, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', @IdUsuario, @Usuario FROM @Regra r;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Tabela de ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N' em vigor.' + CASE WHEN @Sairam > 0 THEN N' Saíram ' + CONVERT(NVARCHAR(10), @Sairam) + N' unidade(s) que não estão mais à venda.' ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível pôr a tabela em vigor. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdTabela AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
