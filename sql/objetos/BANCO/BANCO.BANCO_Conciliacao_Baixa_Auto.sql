/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Baixa_Auto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Baixa automática na conciliação (BA-a; pedido da Renata,
                decisão do Celso de 19/12/2026). Linhas do extrato que têm
                uma única conta em aberto com o mesmo valor, da mesma empresa
                e com vencimento próximo (BANCO.fn_BANCO_Baixa_Auto_Candidatas,
                fonte única) são baixadas e conciliadas pela
                BANCO_Conciliacao_Baixar, com as regras dela e da baixa.
                Parâmetros: BANCO_CONCILIA_BAIXA_AUTO (liga/desliga),
                BANCO_CONCILIA_BAIXA_AUTO_DIAS, BANCO_CONCILIA_BAIXA_AUTO_TIPOS
                (no início só R) e BANCO_CONCILIA_DIAS_TOLERANCIA.
                @SomenteConferir = 1 (padrão): só a prévia. Cada par passa pela
                prévia da BANCO_Conciliacao_Baixar; par com aviso (ex.: juros
                do atraso calculados e não pagos, recebido antes da emissão)
                ou recusa fica FORA da baixa automática, com o motivo, para a
                pessoa baixar pela linha (nada é confirmado por ela).
                @SomenteConferir = 0: grava as linhas aptas (todas, ou só as
                de @Linhas, ids separados por vírgula: o que a Renata
                confirmou). Cada linha é uma unidade própria (fila isolada,
                regra 13): baixa + conciliação + BAIXA_AUTO = 1 numa
                transação; se uma falhar, desfaz só ela e segue.
                @IdExtratoArquivo: só as linhas desse arquivo (prévia da
                importação).
                Permissão: ALTERAR em BANCO_CONCILIACAO (e BAIXAR em Contas a
                receber/pagar, conferida pela baixa).
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_APTAS, QTD_FORA,
                QTD_BAIXADAS, ITENS (JSON por linha: idExtratoLinha, data,
                valor, historicoLinha, idParcela, idLancamento, tipo,
                parceiro, parcela, vencimento, saldo, documento, historico,
                dias, apta, baixada, motivo, idMovimento).
                Usa INSERT ... EXEC por dentro (pela BANCO_Conciliacao_Baixar):
                quem chama de outra procedure ou de teste usa @SemResultado = 1
                e as saídas (@ItensSaida), nunca INSERT ... EXEC.
  Changelog:
    v1.0 (19/12/2026) - Criação (BA-a).
  Homologação (LOCAL): ver sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Baixa_Auto]
    @IdUsuario           INT,
    @IdConta             INT,
    @IdExtratoArquivo    BIGINT          = NULL,
    @Linhas              NVARCHAR(MAX)   = NULL,
    @SomenteConferir     BIT             = 1,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @QtdAptasSaida       INT             = NULL OUTPUT,
    @QtdBaixadasSaida    INT             = NULL OUTPUT,
    @ItensSaida          NVARCHAR(MAX)   = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Baixa_Auto]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Ligado       BIT = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_BAIXA_AUTO'), N'N')) = N'S' THEN 1 ELSE 0 END;
    DECLARE @Dias         INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_BAIXA_AUTO_DIAS'), 5);
    DECLARE @Tipos        VARCHAR(20) = LEFT(UPPER(REPLACE(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_BAIXA_AUTO_TIPOS'), N'R'), N' ', N'')), 20);
    DECLARE @Tolerancia   INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;
    DECLARE @Ordem        INT = 0;
    DECLARE @IdLinha      BIGINT;
    DECLARE @Parcela      NVARCHAR(20);
    DECLARE @Ok           BIT;
    DECLARE @Pend         BIT;
    DECLARE @Msg          NVARCHAR(400);
    DECLARE @Mov          BIGINT;
    DECLARE @Itens        NVARCHAR(MAX) = N'[]';
    DECLARE @QtdAptas     INT = 0;
    DECLARE @QtdFora      INT = 0;
    DECLARE @QtdBaixadas  INT = 0;

    DROP TABLE IF EXISTS #BaC;
    CREATE TABLE #BaC (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL UNIQUE, DT_LANCAMENTO DATE NOT NULL,
                       VALOR DECIMAL(18,2) NOT NULL, HISTORICO_LINHA NVARCHAR(255) NOT NULL, ID_PARCELA BIGINT NOT NULL,
                       ID_LANCAMENTO BIGINT NOT NULL, TIPO CHAR(1) NOT NULL, PARCEIRO NVARCHAR(150) NOT NULL, PARCELA NVARCHAR(12) NOT NULL,
                       DT_VENCIMENTO DATE NOT NULL, SALDO DECIMAL(18,2) NOT NULL, DOCUMENTO NVARCHAR(40) NOT NULL, HISTORICO NVARCHAR(200) NOT NULL,
                       DIAS INT NOT NULL, ESCOLHIDA BIT NOT NULL DEFAULT (1), APTA BIT NOT NULL DEFAULT (0), BAIXADA BIT NOT NULL DEFAULT (0),
                       MOTIVO NVARCHAR(400) NOT NULL DEFAULT (N''), ID_MOVIMENTO BIGINT NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND @Ligado = 0
            SET @Mensagem = N'A baixa automática na conciliação está desligada (parâmetro BANCO_CONCILIA_BAIXA_AUTO).';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WITH (NOLOCK) WHERE c.ID_CONTA = @IdConta)
            SET @Mensagem = N'Conta não encontrada.';
        IF @Mensagem <> N''
            GOTO Fim;

        SET @EtapaAtual = 'Candidatas';
        INSERT INTO #BaC (ID_EXTRATO_LINHA, DT_LANCAMENTO, VALOR, HISTORICO_LINHA, ID_PARCELA, ID_LANCAMENTO, TIPO, PARCEIRO, PARCELA,
                          DT_VENCIMENTO, SALDO, DOCUMENTO, HISTORICO, DIAS)
        SELECT b.ID_EXTRATO_LINHA, b.DT_LANCAMENTO, b.VALOR, ISNULL(b.HISTORICO_LINHA, N''), b.ID_PARCELA, b.ID_LANCAMENTO, b.TIPO,
               ISNULL(LEFT(pe.NOME, 150), N''), CONCAT(b.NUMERO, N'/', b.QTD_PARCELAS), b.DT_VENCIMENTO, b.SALDO,
               ISNULL(LEFT(b.DOCUMENTO, 40), N''), ISNULL(LEFT(b.HISTORICO, 200), N''), ISNULL(b.DIAS, 0)
        FROM BANCO.fn_BANCO_Baixa_Auto_Candidatas(@IdConta, @IdExtratoArquivo, @Dias, @Tipos, @Tolerancia) b
        LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = b.ID_PESSOA
        ORDER BY b.DT_LANCAMENTO, b.ID_EXTRATO_LINHA;

        IF @SomenteConferir = 0 AND NULLIF(LTRIM(RTRIM(ISNULL(@Linhas, N''))), N'') IS NOT NULL
            UPDATE c SET c.ESCOLHIDA = 0
            FROM #BaC c
            WHERE c.ID_EXTRATO_LINHA NOT IN (SELECT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) FROM STRING_SPLIT(@Linhas, N',') s
                                             WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) > 0);

        ---------------------------------------------------------------------
        -- Prévia de cada par pelas regras da baixa pela linha
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Prévia';
        WHILE 1 = 1
        BEGIN
            SELECT TOP 1 @Ordem = c.ORDEM, @IdLinha = c.ID_EXTRATO_LINHA, @Parcela = CONVERT(NVARCHAR(20), c.ID_PARCELA)
            FROM #BaC c WHERE c.ORDEM > @Ordem AND c.ESCOLHIDA = 1 ORDER BY c.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;

            SELECT @Ok = 0, @Pend = 0, @Msg = N'';
            EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @Parcelas = @Parcela,
                 @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT, @MensagemSaida = @Msg OUTPUT;

            UPDATE #BaC
               SET APTA = CASE WHEN ISNULL(@Ok, 0) = 1 AND ISNULL(@Pend, 0) = 0 THEN 1 ELSE 0 END,
                   MOTIVO = CASE WHEN ISNULL(@Ok, 0) = 1 AND ISNULL(@Pend, 0) = 0 THEN N''
                                 ELSE N'Baixe pela linha: ' + ISNULL(NULLIF(@Msg, N''), N'a baixa pede conferência.') END
             WHERE ORDEM = @Ordem;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SET @Sucesso = 1;
            GOTO Totais;
        END;

        ---------------------------------------------------------------------
        -- Gravação: uma linha por vez (fila isolada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @Ordem = 0;
        WHILE 1 = 1
        BEGIN
            SELECT TOP 1 @Ordem = c.ORDEM, @IdLinha = c.ID_EXTRATO_LINHA, @Parcela = CONVERT(NVARCHAR(20), c.ID_PARCELA)
            FROM #BaC c WHERE c.ORDEM > @Ordem AND c.ESCOLHIDA = 1 AND c.APTA = 1 ORDER BY c.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;

            SELECT @Ok = 0, @Pend = 0, @Msg = N'', @Mov = NULL;
            BEGIN TRY
                IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION BaAuto;

                EXEC BANCO.BANCO_Conciliacao_Baixar @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @Parcelas = @Parcela,
                     @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pend OUTPUT,
                     @MensagemSaida = @Msg OUTPUT, @IdMovimentoSaida = @Mov OUTPUT;

                IF ISNULL(@Ok, 0) = 1 AND @Mov IS NOT NULL
                BEGIN
                    UPDATE l
                       SET l.BAIXA_AUTO = 1,
                           l.MOTIVO = N'Baixa automática pela conciliação (1 conta).',
                           l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
                    FROM BANCO.Extrato_Linha l
                    WHERE l.ID_EXTRATO_LINHA = @IdLinha AND l.SITUACAO = 'CONCILIADA' AND l.BAIXA_AUTO = 0;
                    IF @@ROWCOUNT <> 1
                        THROW 50001, N'A linha não ficou conciliada depois da baixa automática.', 1;
                    IF @TranEntrada = 0 COMMIT TRANSACTION;
                    UPDATE #BaC SET BAIXADA = 1, ID_MOVIMENTO = @Mov, MOTIVO = N'' WHERE ORDEM = @Ordem;
                END
                ELSE
                BEGIN
                    IF @TranEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
                    IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION BaAuto;
                    UPDATE #BaC SET MOTIVO = N'Não baixada: ' + ISNULL(NULLIF(@Msg, N''), N'a baixa foi recusada.') WHERE ORDEM = @Ordem;
                END;
            END TRY
            BEGIN CATCH
                IF @TranEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
                IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION BaAuto;
                IF XACT_STATE() <> -1
                BEGIN
                    INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                    VALUES (@NomeProc, 'Gravação da linha ' + CONVERT(VARCHAR(20), @IdLinha), ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
                    UPDATE #BaC SET MOTIVO = N'Não baixada: erro registrado para análise.' WHERE ORDEM = @Ordem;
                END;
                IF XACT_STATE() = -1 THROW;
            END CATCH;
        END;
        SET @Sucesso = 1;

Totais:
        SELECT @QtdAptas = ISNULL(SUM(CASE WHEN APTA = 1 THEN 1 ELSE 0 END), 0),
               @QtdFora = ISNULL(SUM(CASE WHEN APTA = 0 THEN 1 ELSE 0 END), 0),
               @QtdBaixadas = ISNULL(SUM(CASE WHEN BAIXADA = 1 THEN 1 ELSE 0 END), 0)
        FROM #BaC WHERE ESCOLHIDA = 1;
        SET @Itens = ISNULL((SELECT c.ID_EXTRATO_LINHA AS idExtratoLinha, CONVERT(VARCHAR(10), c.DT_LANCAMENTO, 23) AS data, c.VALOR AS valor,
                                    c.HISTORICO_LINHA AS historicoLinha, c.ID_PARCELA AS idParcela, c.ID_LANCAMENTO AS idLancamento, c.TIPO AS tipo,
                                    c.PARCEIRO AS parceiro, c.PARCELA AS parcela, CONVERT(VARCHAR(10), c.DT_VENCIMENTO, 23) AS vencimento,
                                    c.SALDO AS saldo, c.DOCUMENTO AS documento, c.HISTORICO AS historico, c.DIAS AS dias,
                                    CAST(c.APTA AS BIT) AS apta, CAST(c.BAIXADA AS BIT) AS baixada, c.MOTIVO AS motivo, c.ID_MOVIMENTO AS idMovimento
                             FROM #BaC c WHERE c.ESCOLHIDA = 1 ORDER BY c.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SET @Mensagem =
            CASE WHEN @SomenteConferir = 1 AND @QtdAptas + @QtdFora = 0 THEN N'Nenhuma linha para baixa automática.'
                 WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @QtdAptas) + CASE WHEN @QtdAptas = 1 THEN N' linha pronta' ELSE N' linhas prontas' END
                      + N' para baixa automática' + CASE WHEN @QtdFora > 0 THEN N'; ' + CONVERT(NVARCHAR(10), @QtdFora) + N' para baixar pela linha.' ELSE N'.' END
                 WHEN @QtdBaixadas = 0 THEN N'Nenhuma conta foi baixada.'
                 ELSE CONVERT(NVARCHAR(10), @QtdBaixadas) + CASE WHEN @QtdBaixadas = 1 THEN N' conta baixada e conciliada' ELSE N' contas baixadas e conciliadas' END
                      + N' pela baixa automática.' END;

Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @QtdAptasSaida = @QtdAptas, @QtdBaixadasSaida = @QtdBaixadas, @ItensSaida = @Itens;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@QtdAptas AS INT) AS QTD_APTAS,
               CAST(@QtdFora AS INT) AS QTD_FORA, CAST(@QtdBaixadas AS INT) AS QTD_BAIXADAS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS;

        DROP TABLE IF EXISTS #BaC;
    END TRY
    BEGIN CATCH
        IF @TranEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @MensagemSaida = N'Não foi possível fazer a baixa automática. O erro foi registrado para análise.',
               @QtdAptasSaida = 0, @QtdBaixadasSaida = @QtdBaixadas, @ItensSaida = N'[]';

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
            DROP TABLE IF EXISTS #BaC;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível fazer a baixa automática. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS INT) AS QTD_APTAS, CAST(0 AS INT) AS QTD_FORA, CAST(@QtdBaixadas AS INT) AS QTD_BAIXADAS, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS;
    END CATCH;
END;
GO
