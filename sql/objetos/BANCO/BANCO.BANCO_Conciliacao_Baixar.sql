/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Baixa pela linha do extrato uma ou mais contas em aberto (R06
                da Renata, M7): o banco mostra o pagamento ou o recebimento e
                a conta já existe no sistema. Numa só transação:
                  1) baixa as parcelas pelo saldo, na conta e na data da linha
                     (FIN.FIN_Baixa_Gravar, um movimento só pelo total:
                     @MovimentoPorParcela = 0), forma pela linha do extrato
                     (BANCO.fn_BANCO_Linha_Sugestao) se não vier;
                  2) concilia a linha com esse movimento.
                As regras da baixa são as da própria FIN_Baixa_Gravar (avisos e
                motivo pelos mesmos @AvisosConfirmados e @Motivo).
                Regras desta procedure:
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO), anterior ao
                            saldo inicial (ANTES_SALDO_INICIAL); parcela fora
                            das que podem ser baixadas pela linha
                            (PARCELA_INVALIDA: inexistente, tipo diferente,
                            sem saldo, cancelada, previsão); soma dos saldos
                            diferente do valor da linha (SOMA_DIFERENTE: com
                            juros ou desconto, baixe pela ficha e concilie).
                            Exceção (P09): UMA conta a receber e linha maior que
                            o saldo mais a multa e os juros do dia: a sobra vira
                            crédito do cliente (aviso CREDITO_GERAR da baixa).
                @SomenteConferir = 1: prévia (regras daqui + prévia da baixa).
                Chama a baixa por INSERT ... EXEC (tabelas #Cb* com nome
                próprio); dentro de transação aberta por quem chama, desfaz
                só o que fez (SAVE TRANSACTION, regra 17). Testes chamam com
                @SemResultado = 1 e as saídas.
                Permissão: ALTERAR em BANCO_CONCILIACAO (e BAIXAR em Contas a
                pagar ou a receber, conferida pela baixa).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), ID_MOVIMENTO,
                QTD_PARCELAS, PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo).
  Changelog:
    v1.0 (19/12/2026) - Criação (R06, M7).
    v1.1 (24/12/2026) - P09c: linha paga a maior gera crédito do cliente.
  Homologação (LOCAL): ver sql/testes/BANCO/R06_Homologacao_Baixar_Pela_Linha.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Baixar]
    @IdUsuario           INT,
    @IdExtratoLinha      BIGINT,
    @Parcelas            NVARCHAR(MAX)   = NULL,
    @Forma               VARCHAR(12)     = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @SomenteConferir     BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdMovimentoSaida    BIGINT          = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @IdConta      INT;
    DECLARE @Situacao     VARCHAR(10);
    DECLARE @DtLinha      DATE;
    DECLARE @ValorLinha   DECIMAL(18,2);
    DECLARE @DtSaldoIni   DATE;
    DECLARE @Tipo         CHAR(1);
    DECLARE @DocLinha     NVARCHAR(40);
    DECLARE @Soma         DECIMAL(18,2) = 0;
    DECLARE @Qtd          INT = 0;
    DECLARE @Itens        NVARCHAR(MAX);
    DECLARE @IdMovimento  BIGINT;
    DECLARE @Trava        INT;
    DECLARE @Multa        DECIMAL(18,2) = 0, @Juros DECIMAL(18,2) = 0, @Credito DECIMAL(18,2) = 0;
    DECLARE @NomeTrava    NVARCHAR(255);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;

    DROP TABLE IF EXISTS #CbRegra; DROP TABLE IF EXISTS #CbP; DROP TABLE IF EXISTS #CbBaixa;
    CREATE TABLE #CbRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #CbP (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, SALDO DECIMAL(18,2) NULL, OK BIT NOT NULL DEFAULT (0));
    CREATE TABLE #CbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL,
                           PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR,
               @DtSaldoIni = c.DT_SALDO_INICIAL, @DocLinha = LEFT(l.DOCUMENTO, 40)
        FROM BANCO.Extrato_Linha l INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT @Tipo = s.TIPO, @Forma = ISNULL(NULLIF(UPPER(LTRIM(RTRIM(@Forma))), ''), s.FORMA)
        FROM BANCO.fn_BANCO_Linha_Sugestao(@IdExtratoLinha) s;

        INSERT INTO #CbP (ID_PARCELA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
        FROM STRING_SPLIT(ISNULL(@Parcelas, N''), N',') s
        WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) > 0;
        IF NOT EXISTS (SELECT 1 FROM #CbP)
        BEGIN
            SET @Mensagem = N'Escolha pelo menos uma conta em aberto.';
            GOTO Fim;
        END;

        UPDATE x SET x.SALDO = p.SALDO, x.OK = 1
        FROM #CbP x
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = x.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE l.TIPO = @Tipo AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO > 0
          AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.PREVISAO = 0;
        SELECT @Qtd = COUNT(*), @Soma = ISNULL(SUM(SALDO), 0) FROM #CbP;

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');
        IF @DtSaldoIni IS NOT NULL AND @DtLinha < @DtSaldoIni
            INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('ANTES_SALDO_INICIAL', 'BLOQUEIO', N'Linha anterior ao saldo inicial da conta (só histórico).');
        INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'PARCELA_INVALIDA', 'BLOQUEIO',
               N'Há conta escolhida que não pode ser baixada por esta linha (já paga, cancelada, de previsão ou do tipo '
               + CASE @Tipo WHEN 'P' THEN N'a receber' ELSE N'a pagar' END + N').', x.ID_PARCELA
        FROM #CbP x WHERE x.OK = 0;
        -- P09: o cliente pagou a mais: parcela, multa e juros do dia, e o que sobrar é crédito dele
        IF NOT EXISTS (SELECT 1 FROM #CbRegra) AND @Tipo = 'R' AND @Qtd = 1 AND @ValorLinha > @Soma AND SIS.fn_SIS_Parametro_SN('FIN_CREDITO_CLIENTE') = 1
        BEGIN
            SELECT @Multa = s.MULTA, @Juros = s.JUROS FROM #CbP x CROSS APPLY FIN.fn_FIN_Baixa_Sugerir(x.ID_PARCELA, @DtLinha, NULL) s;
            SET @Credito = @ValorLinha - @Soma - @Multa - @Juros;
            IF @Credito <= 0 SELECT @Multa = 0, @Juros = 0, @Credito = 0;
        END;
        IF NOT EXISTS (SELECT 1 FROM #CbRegra) AND @Soma + @Multa + @Juros + @Credito <> ABS(@ValorLinha)
            INSERT INTO #CbRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('SOMA_DIFERENTE', 'BLOQUEIO', N'O saldo das contas escolhidas (' + FORMAT(@Soma, 'N2', 'pt-BR') + N') é diferente do valor da linha do extrato ('
                    + FORMAT(ABS(@ValorLinha), 'N2', 'pt-BR') + N'). Com juros, multa ou desconto, baixe pela ficha do lançamento e depois concilie.');

        IF EXISTS (SELECT 1 FROM #CbRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #CbRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                                  FROM #CbRegra r ORDER BY r.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
            GOTO Fim;
        END;

        SET @Itens = (SELECT x.ID_PARCELA AS idParcela, x.SALDO AS principal, @Multa AS multa, @Juros AS juros, @Credito AS credito FROM #CbP x ORDER BY x.ID_PARCELA FOR JSON PATH);

        IF @SomenteConferir = 1
        BEGIN
            SET @EtapaAtual = 'Prévia da baixa';
            INSERT INTO #CbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtLinha, @IdConta = @IdConta, @Forma = @Forma,
                 @Itens = @Itens, @Documento = @DocLinha, @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo,
                 @SomenteConferir = 1, @MovimentoPorParcela = 0;
            SELECT TOP 1 @Sucesso = ISNULL(x.SUCESSO, 0), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]'),
                         @Mensagem = CASE WHEN ISNULL(x.SUCESSO, 0) = 0 THEN ISNULL(x.MENSAGEM, N'A baixa foi recusada.')
                                          WHEN ISNULL(x.PENDENTE, 0) = 1 THEN x.MENSAGEM
                                          ELSE N'Pronto para baixar e conciliar.' END
            FROM #CbBaixa x;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION CbBaixar;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE')
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Gravação da baixa';
        INSERT INTO #CbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtLinha, @IdConta = @IdConta, @Forma = @Forma,
             @Itens = @Itens, @Documento = @DocLinha, @Observacao = N'Baixada pela conciliação do extrato.',
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0, @MovimentoPorParcela = 0;

        SELECT TOP 1 @IdMovimento = x.ID_MOVIMENTO FROM #CbBaixa x WHERE x.SUCESSO = 1;
        IF @IdMovimento IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'A baixa foi recusada.'), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]')
            FROM #CbBaixa x;
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Conciliação';
        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Baixada pela conciliação (' + CONVERT(NVARCHAR(10), @Qtd) + CASE WHEN @Qtd = 1 THEN N' conta).' ELSE N' contas).' END,
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;

        IF @@ROWCOUNT <> 1 OR (SELECT m.VALOR FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento) <> @ValorLinha
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CbBaixar;
            SET @Mensagem = N'O movimento da baixa não bate com a linha do extrato. Nada foi gravado.';
            SET @IdMovimento = NULL;
            GOTO Fim;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @Qtd = 1 THEN N'Conta baixada e linha conciliada.' + CASE WHEN @Credito > 0 THEN N' Crédito do cliente: ' + FORMAT(@Credito, 'N2', 'pt-BR') + N'.' ELSE N'' END ELSE CONVERT(NVARCHAR(10), @Qtd) + N' contas baixadas e linha conciliada.' END;

Fim:
        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdMovimentoSaida = @IdMovimento;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@IdMovimento AS BIGINT) AS ID_MOVIMENTO, CAST(@Qtd AS INT) AS QTD_PARCELAS,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #CbRegra; DROP TABLE IF EXISTS #CbP; DROP TABLE IF EXISTS #CbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível baixar pela linha. O erro foi registrado para análise.', @IdMovimentoSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #CbRegra; DROP TABLE IF EXISTS #CbP; DROP TABLE IF EXISTS #CbBaixa;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível baixar pela linha. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(0 AS INT) AS QTD_PARCELAS,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
