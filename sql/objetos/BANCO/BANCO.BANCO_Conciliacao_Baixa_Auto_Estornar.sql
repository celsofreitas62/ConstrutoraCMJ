/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Baixa_Auto_Estornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Estorna uma baixa automática da conciliação (BA-c): a linha
                do extrato foi ligada à conta errada. Numa só transação:
                  1) desfaz a conciliação da linha
                     (BANCO_Conciliacao_Situacao_Gravar DESFAZER);
                  2) estorna a(s) baixa(s) do movimento da linha
                     (FIN.FIN_Baixa_Estornar, data do estorno = hoje; o
                     movimento ganha o inverso e a conta volta a ficar em
                     aberto);
                  3) a linha volta a PENDENTE com BAIXA_AUTO = 0 e o motivo
                     "Baixa automática estornada: ...", para baixar pela
                     linha a conta certa.
                Tudo-ou-nada: se o estorno for recusado (ex.: caixa ou mês
                fechado), nada muda. Motivo obrigatório.
                Só para linha CONCILIADA com BAIXA_AUTO = 1.
                Permissão: ALTERAR em BANCO_CONCILIACAO e ESTORNAR em Contas a
                receber/pagar (conferidas pelas procedures chamadas).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), QTD_BAIXAS.
  Changelog:
    v1.0 (19/12/2026) - Criação (BA-c).
  Homologação (LOCAL): ver sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Baixa_Auto_Estornar]
    @IdUsuario        INT,
    @IdExtratoLinha   BIGINT,
    @Motivo           NVARCHAR(300)  = NULL,
    @SemResultado     BIT            = 0,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Baixa_Auto_Estornar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @IdLinhaTxt   NVARCHAR(20) = CONVERT(NVARCHAR(20), @IdExtratoLinha);
    DECLARE @MotivoBaixa  NVARCHAR(400);
    DECLARE @MotivoSit    NVARCHAR(300);
    DECLARE @IdBaixa      BIGINT;
    DECLARE @QtdBaixas    INT = 0;
    DECLARE @TranEntrada  INT = @@TRANCOUNT;

    DROP TABLE IF EXISTS #EaS; DROP TABLE IF EXISTS #EaB; DROP TABLE IF EXISTS #EaE;
    CREATE TABLE #EaS (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, QTD_LINHAS INT NULL, QTD_MOVIMENTOS INT NULL);
    CREATE TABLE #EaB (ID_BAIXA BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #EaE (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, QTD_BAIXAS INT NULL, VALOR DECIMAL(18,2) NULL,
                       PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha
                                                                         AND l.SITUACAO = 'CONCILIADA' AND l.BAIXA_AUTO = 1)
            SET @Mensagem = N'Esta linha não é uma baixa automática conciliada.';
        IF @Mensagem = N'' AND LEN(@Motivo) < 3
            SET @Mensagem = N'Informe o motivo do estorno.';
        IF @Mensagem <> N''
            GOTO Fim;

        -- baixas vivas do movimento ligado à linha
        INSERT INTO #EaB (ID_BAIXA)
        SELECT b.ID_BAIXA
        FROM BANCO.Movimento m
        INNER JOIN FIN.Baixa b ON b.ID_MOVIMENTO = m.ID_MOVIMENTO
        WHERE m.ID_EXTRATO_LINHA = @IdExtratoLinha AND m.SITUACAO = 'ATIVO'
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA);
        SELECT @QtdBaixas = COUNT(*), @IdBaixa = MIN(ID_BAIXA) FROM #EaB;
        IF @IdBaixa IS NULL
        BEGIN
            SET @Mensagem = N'Não há baixa viva ligada a esta linha (já foi estornada?).';
            GOTO Fim;
        END;

        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @MotivoBaixa = LEFT(N'Baixa automática da conciliação: ' + @Motivo, 400);
        SET @MotivoSit = LEFT(@MotivoBaixa, 300);

        SET @EtapaAtual = 'Gravação';
        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION BaEstornar;

        SET @EtapaAtual = 'Desfazer a conciliação';
        INSERT INTO #EaS (SUCESSO, MENSAGEM, QTD_LINHAS, QTD_MOVIMENTOS)
        EXEC BANCO.BANCO_Conciliacao_Situacao_Gravar @IdUsuario = @IdUsuario, @Acao = 'DESFAZER', @Linhas = @IdLinhaTxt, @Motivo = @MotivoSit;
        IF NOT EXISTS (SELECT 1 FROM #EaS WHERE SUCESSO = 1)
        BEGIN
            SELECT TOP 1 @Mensagem = ISNULL(MENSAGEM, N'A conciliação não pôde ser desfeita.') FROM #EaS;
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION BaEstornar;
            GOTO Fim;
        END;

        -- a baixa automática é de uma conta (um movimento pelo total): estorna o lote do movimento inteiro
        SET @EtapaAtual = 'Estorno da baixa';
        INSERT INTO #EaE (SUCESSO, MENSAGEM, ID, QTD_BAIXAS, VALOR, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @IdUsuario, @IdBaixa = @IdBaixa, @Motivo = @MotivoBaixa, @SomenteConferir = 0;
        IF NOT EXISTS (SELECT 1 FROM #EaE WHERE SUCESSO = 1)
           OR EXISTS (SELECT 1 FROM #EaB b WHERE NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA))
        BEGIN
            SELECT TOP 1 @Mensagem = ISNULL(NULLIF(MENSAGEM, N''), N'O estorno da baixa foi recusado.') FROM #EaE;
            IF @Mensagem = N'' SET @Mensagem = N'O estorno da baixa foi recusado. Nada foi alterado.';
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION BaEstornar;
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Linha';
        UPDATE l
           SET l.BAIXA_AUTO = 0,
               l.MOTIVO = LEFT(N'Baixa automática estornada: ' + @Motivo, 400),
               l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE' AND l.BAIXA_AUTO = 1;
        IF @@ROWCOUNT <> 1
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION BaEstornar;
            SET @Mensagem = N'A linha não voltou a pendente. Nada foi alterado.';
            GOTO Fim;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SET @Sucesso = 1;
        SET @Mensagem = N'Baixa automática estornada: a conta voltou a ficar em aberto e a linha do extrato voltou a pendente.';

Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(@QtdBaixas AS INT) AS QTD_BAIXAS;

        DROP TABLE IF EXISTS #EaS; DROP TABLE IF EXISTS #EaB; DROP TABLE IF EXISTS #EaE;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION BaEstornar;
        SELECT @SucessoSaida = 0, @MensagemSaida = N'Não foi possível estornar a baixa automática. O erro foi registrado para análise.';

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #EaS; DROP TABLE IF EXISTS #EaB; DROP TABLE IF EXISTS #EaE;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível estornar a baixa automática. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(0 AS INT) AS QTD_BAIXAS;
    END CATCH;
END;
GO
