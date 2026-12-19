/*******************************************************************************
  Pacote      : R09a - transferencia pela linha do extrato (BANCO_Conciliacao_Transferir); banco continua 3.4
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 19/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote r06 ja rodado (banco 3.4).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/R09_Homologacao_Transferir_Pela_Linha.sql.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Transferir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Transferir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Lança pela linha do extrato uma transferência entre contas
                (R09 da Renata, M8): ex.: resgate de aplicação (crédito na
                corrente vindo da aplicação), aplicação, transferência entre
                contas do grupo. Numa só transação:
                  1) grava a transferência (FIN.FIN_Transferencia_Gravar), na
                     data e no valor da linha: linha de saída = esta conta é a
                     origem e @IdOutraConta o destino; linha de entrada = o
                     contrário;
                  2) concilia a linha com o movimento desta conta.
                As regras da transferência são as da própria procedure
                (avisos e motivo pelos mesmos @AvisosConfirmados e @Motivo;
                SALDO_INSUFICIENTE costuma aparecer na aplicação, que não tem
                os rendimentos lançados).
                Regras desta procedure:
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO), anterior ao
                            saldo inicial (ANTES_SALDO_INICIAL); outra conta
                            igual a esta ou não informada (OUTRA_CONTA).
                @SomenteConferir = 1: prévia (regras daqui + prévia da
                transferência). Dentro de transação aberta por quem chama,
                desfaz só o que fez (SAVE TRANSACTION, regra 17); testes e
                rotinas chamam com @SemResultado = 1 e as saídas.
                Permissão: ALTERAR em BANCO_CONCILIACAO (e INCLUIR em
                BANCO_TRANSFERENCIA, conferida pela transferência).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha),
                ID_TRANSFERENCIA, ID_MOVIMENTO, PENDENTE, AVISOS (JSON).
  Changelog:
    v1.0 (19/12/2026) - Criação (R09, M8a).
    v1.1 (19/12/2026) - M8b: @LembrarRegra = 1 grava (ou atualiza) a regra
                        IGUAL desta conta para o texto-chave do histórico,
                        do tipo transferência com a outra conta (ORIGEM
                        APRENDIDA), para as próximas linhas iguais.
  Homologação (LOCAL): ver sql/testes/BANCO/R09_Homologacao_Transferir_Pela_Linha.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Transferir]
    @IdUsuario           INT,
    @IdExtratoLinha      BIGINT,
    @IdOutraConta        INT             = NULL,
    @Historico           NVARCHAR(200)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @SomenteConferir     BIT             = 0,
    @LembrarRegra        BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdTransferenciaSaida BIGINT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Transferir]';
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
    DECLARE @Valor        DECIMAL(18,2);
    DECLARE @DtSaldoIni   DATE;
    DECLARE @DocLinha     NVARCHAR(40);
    DECLARE @HistLinha    NVARCHAR(255);
    DECLARE @Origem       INT;
    DECLARE @Destino      INT;
    DECLARE @IdTransf     BIGINT;
    DECLARE @IdMovimento  BIGINT;
    DECLARE @Trava        INT;
    DECLARE @NomeTrava    NVARCHAR(255);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;

    DROP TABLE IF EXISTS #CtRegra; DROP TABLE IF EXISTS #CtTransf;
    CREATE TABLE #CtRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #CtTransf (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR,
               @DtSaldoIni = c.DT_SALDO_INICIAL, @DocLinha = LEFT(l.DOCUMENTO, 40), @HistLinha = l.HISTORICO
        FROM BANCO.Extrato_Linha l INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem <> N''
            GOTO Fim;

        SET @Valor     = ABS(@ValorLinha);
        SET @Historico = LEFT(ISNULL(NULLIF(LTRIM(RTRIM(@Historico)), N''), LEFT(@HistLinha, 200)), 200);
        SELECT @Origem  = CASE WHEN @ValorLinha < 0 THEN @IdConta ELSE @IdOutraConta END,
               @Destino = CASE WHEN @ValorLinha < 0 THEN @IdOutraConta ELSE @IdConta END;

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #CtRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');
        IF @DtSaldoIni IS NOT NULL AND @DtLinha < @DtSaldoIni
            INSERT INTO #CtRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('ANTES_SALDO_INICIAL', 'BLOQUEIO', N'Linha anterior ao saldo inicial da conta (só histórico).');
        IF @IdOutraConta IS NULL OR @IdOutraConta = @IdConta
            INSERT INTO #CtRegra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('OUTRA_CONTA', 'BLOQUEIO', N'Escolha a outra conta da transferência (diferente desta).', 'idOutraConta');

        IF EXISTS (SELECT 1 FROM #CtRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #CtRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                                  FROM #CtRegra r ORDER BY r.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
            GOTO Fim;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SET @EtapaAtual = 'Prévia da transferência';
            INSERT INTO #CtTransf (SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @IdUsuario, @DtTransferencia = @DtLinha, @IdContaOrigem = @Origem,
                 @IdContaDestino = @Destino, @Valor = @Valor, @Historico = @Historico, @Documento = @DocLinha,
                 @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 1;
            SELECT TOP 1 @Sucesso = ISNULL(x.SUCESSO, 0), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]'),
                         @Mensagem = CASE WHEN ISNULL(x.SUCESSO, 0) = 0 THEN ISNULL(x.MENSAGEM, N'A transferência foi recusada.')
                                          WHEN ISNULL(x.PENDENTE, 0) = 1 THEN x.MENSAGEM
                                          ELSE N'Pronto para transferir e conciliar.' END
            FROM #CtTransf x;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION CtTransferir;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CtTransferir;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE')
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CtTransferir;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Gravação da transferência';
        INSERT INTO #CtTransf (SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @IdUsuario, @DtTransferencia = @DtLinha, @IdContaOrigem = @Origem,
             @IdContaDestino = @Destino, @Valor = @Valor, @Historico = @Historico, @Documento = @DocLinha,
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;

        SELECT TOP 1 @IdTransf = x.ID FROM #CtTransf x WHERE x.SUCESSO = 1;
        IF @IdTransf IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CtTransferir;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'A transferência foi recusada.'), @Pendente = ISNULL(x.PENDENTE, 0), @Avisos = ISNULL(x.AVISOS, N'[]')
            FROM #CtTransf x;
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Conciliação';
        SELECT @IdMovimento = m.ID_MOVIMENTO FROM BANCO.Movimento m WHERE m.ID_TRANSFERENCIA = @IdTransf AND m.ID_CONTA = @IdConta AND m.SITUACAO = 'ATIVO';

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA', l.MOTIVO = N'Transferência lançada pela conciliação.',
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;

        IF @@ROWCOUNT <> 1 OR (SELECT m.VALOR FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento) <> @ValorLinha
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION CtTransferir;
            SET @Mensagem = N'O movimento da transferência não bate com a linha do extrato. Nada foi gravado.';
            SELECT @IdTransf = NULL, @IdMovimento = NULL;
            GOTO Fim;
        END;

        -- regra do tipo transferência (M8b)
        IF @LembrarRegra = 1
        BEGIN
            SET @EtapaAtual = 'Regra';
            DECLARE @Chave NVARCHAR(200) = BANCO.fn_BANCO_Texto_Chave(@HistLinha);
            DECLARE @Sinal CHAR(1) = CASE WHEN @ValorLinha < 0 THEN 'D' ELSE 'C' END;
            IF @Chave <> N''
            BEGIN
                UPDATE r
                   SET r.ID_CONTA_TRANSFERENCIA = @IdOutraConta, r.ID_PESSOA = NULL, r.ID_CENTRO_CUSTO = NULL, r.ID_PLANO_CONTA = NULL,
                       r.FORMA = '', r.ORIGEM = 'APRENDIDA', r.ATIVO = 1, r.QTD_USOS = r.QTD_USOS + 1, r.DT_ULTIMO_USO = @Agora,
                       r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
                FROM BANCO.Regra_Classificacao r
                WHERE r.DT_EXCLUSAO IS NULL AND r.ID_CONTA = @IdConta AND r.SINAL = @Sinal AND r.CONDICAO = 'IGUAL' AND r.TEXTO = @Chave;
                IF @@ROWCOUNT = 0
                    INSERT INTO BANCO.Regra_Classificacao (ID_CONTA, SINAL, CONDICAO, TEXTO, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, HISTORICO, FORMA,
                                                           LANCAR_AUTOMATICO, ORIGEM, QTD_USOS, DT_ULTIMO_USO, USUARIO_CRIACAO, ID_CONTA_TRANSFERENCIA)
                    VALUES (@IdConta, @Sinal, 'IGUAL', @Chave, NULL, NULL, NULL, N'', '', 0, 'APRENDIDA', 1, @Agora, @Usuario, @IdOutraConta);
            END;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Transferência lançada e linha conciliada.';

Fim:
        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdTransferenciaSaida = @IdTransf;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@IdTransf AS BIGINT) AS ID_TRANSFERENCIA, CAST(@IdMovimento AS BIGINT) AS ID_MOVIMENTO,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #CtRegra; DROP TABLE IF EXISTS #CtTransf;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível lançar a transferência. O erro foi registrado para análise.', @IdTransferenciaSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #CtRegra; DROP TABLE IF EXISTS #CtTransf;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar a transferência. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_TRANSFERENCIA, CAST(NULL AS BIGINT) AS ID_MOVIMENTO,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

PRINT N'Pacote r09a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
