/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Situacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Muda a situação de uma ou mais linhas do extrato da mesma conta
                (etapa 04i2b, aprovado em 30/11/2026). Tudo-ou-nada: se uma
                linha não puder, nenhuma muda.
                @Acao:
                  DESFAZER  CONCILIADA › PENDENTE; os movimentos ligados ficam
                            livres (CONCILIADO 0, sem linha); motivo
                            obrigatório. Depois disso o movimento pode ser
                            estornado ou alterado.
                  IGNORAR   PENDENTE › IGNORADA; motivo obrigatório (também
                            a devolução do banco em par: as duas linhas
                            juntas, fn_BANCO_Conciliacao_Devolucoes).
                  REABRIR   IGNORADA › PENDENTE ("voltar a pendente"); motivo
                            opcional; linha anterior ao saldo inicial da conta
                            não volta (é só histórico).
                @Linhas: IDs separados por vírgula. O motivo fica em MOTIVO,
                com quem e quando (DT_SITUACAO, USUARIO_SITUACAO); a mudança
                dos movimentos fica na auditoria do BANCO.Movimento.
                Uma conciliação por conta de cada vez (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_LINHAS,
                QTD_MOVIMENTOS (liberados no DESFAZER).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (19/12/2026) - R05 parte 2 (M6): DESFAZER de uma linha de um grupo
                        conciliado junto (ID_LINHA_PRINCIPAL) desfaz o grupo
                        inteiro; as linhas saem do grupo.

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Situacao_Gravar]
    @IdUsuario  INT,
    @Acao       VARCHAR(10),
    @Linhas     NVARCHAR(MAX)  = NULL,
    @Motivo     NVARCHAR(300)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Situacao_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @De          VARCHAR(10);
    DECLARE @Para        VARCHAR(10);
    DECLARE @Qtd         INT = 0;
    DECLARE @QtdMov      INT = 0;
    DECLARE @IdConta     INT;
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();
    DECLARE @Texto       NVARCHAR(400);

    CREATE TABLE #SL (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);

    BEGIN TRY
        SET @Acao   = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SELECT @De = CASE @Acao WHEN 'DESFAZER' THEN 'CONCILIADA' WHEN 'IGNORAR' THEN 'PENDENTE' WHEN 'REABRIR' THEN 'IGNORADA' END,
               @Para = CASE @Acao WHEN 'DESFAZER' THEN 'PENDENTE' WHEN 'IGNORAR' THEN 'IGNORADA' WHEN 'REABRIR' THEN 'PENDENTE' END;

        INSERT INTO #SL (ID_EXTRATO_LINHA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
        FROM STRING_SPLIT(ISNULL(@Linhas, N''), N',') s
        WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) IS NOT NULL;

        -- R05 parte 2: desfazer leva o grupo inteiro (principal e linhas juntadas)
        IF @Acao = 'DESFAZER'
        BEGIN
            INSERT INTO #SL (ID_EXTRATO_LINHA)
            SELECT DISTINCT l.ID_LINHA_PRINCIPAL FROM BANCO.Extrato_Linha l INNER JOIN #SL s ON s.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
            WHERE l.ID_LINHA_PRINCIPAL IS NOT NULL AND NOT EXISTS (SELECT 1 FROM #SL x WHERE x.ID_EXTRATO_LINHA = l.ID_LINHA_PRINCIPAL);
            INSERT INTO #SL (ID_EXTRATO_LINHA)
            SELECT l.ID_EXTRATO_LINHA FROM BANCO.Extrato_Linha l
            WHERE l.ID_LINHA_PRINCIPAL IN (SELECT ID_EXTRATO_LINHA FROM #SL)
              AND NOT EXISTS (SELECT 1 FROM #SL x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA);
        END;
        SET @Qtd = (SELECT COUNT(*) FROM #SL);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND @De IS NULL
            SET @Mensagem = N'Ação inválida.';
        IF @Mensagem = N'' AND @Qtd = 0
            SET @Mensagem = N'Escolha pelo menos uma linha do extrato.';
        IF @Mensagem = N'' AND @Acao IN ('DESFAZER', 'IGNORAR') AND LEN(@Motivo) < 3
            SET @Mensagem = N'Informe o motivo.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #SL s WHERE NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA))
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem = N'' AND (SELECT COUNT(DISTINCT l.ID_CONTA) FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA) > 1
            SET @Mensagem = N'Escolha linhas de uma conta só.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA WHERE l.SITUACAO <> @De)
            SET @Mensagem = CASE @Acao WHEN 'DESFAZER' THEN N'Só linhas conciliadas podem ter a conciliação desfeita.'
                                       WHEN 'IGNORAR'  THEN N'Só linhas pendentes podem ser ignoradas.'
                                       ELSE N'Só linhas ignoradas podem voltar a pendente.' END;
        IF @Mensagem = N'' AND @Acao = 'REABRIR'
           AND EXISTS (SELECT 1 FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA
                       INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA WHERE l.DT_LANCAMENTO < c.DT_SALDO_INICIAL)
            SET @Mensagem = N'Linha anterior ao saldo inicial da conta não volta a pendente (é só histórico).';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT TOP 1 @IdConta = l.ID_CONTA FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA;
        SET @Texto = CASE @Acao WHEN 'DESFAZER' THEN N'Conciliação desfeita: ' + @Motivo
                                WHEN 'IGNORAR'  THEN @Motivo
                                ELSE N'Voltou a pendente' + CASE WHEN @Motivo <> N'' THEN N': ' + @Motivo ELSE N'.' END END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF @Acao = 'DESFAZER'
        BEGIN
            UPDATE m
            SET m.CONCILIADO = 0, m.ID_EXTRATO_LINHA = NULL, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Movimento m
            INNER JOIN #SL s ON s.ID_EXTRATO_LINHA = m.ID_EXTRATO_LINHA;
            SET @QtdMov = @@ROWCOUNT;
        END;

        UPDATE l
        SET l.SITUACAO = @Para, l.MOTIVO = LEFT(@Texto, 400),
            l.ID_LINHA_PRINCIPAL = CASE WHEN @Acao = 'DESFAZER' THEN NULL ELSE l.ID_LINHA_PRINCIPAL END,
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        INNER JOIN #SL s ON s.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        WHERE l.SITUACAO = @De;

        IF @@ROWCOUNT <> @Qtd
        BEGIN
            ROLLBACK TRANSACTION;
            SET @QtdMov   = 0;
            SET @Mensagem = N'Alguma linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE @Acao WHEN 'DESFAZER' THEN N'Conciliação desfeita.' WHEN 'IGNORAR' THEN N'Linha(s) ignorada(s).' ELSE N'Linha(s) de volta a pendente.' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@Qtd AS INT) AS QTD_LINHAS, CAST(@QtdMov AS INT) AS QTD_MOVIMENTOS;
        DROP TABLE IF EXISTS #SL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #SL;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS INT) AS QTD_LINHAS, CAST(0 AS INT) AS QTD_MOVIMENTOS;
    END CATCH;
END;
GO
