/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Confirmar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Conciliação manual de uma linha do extrato com um ou mais
                movimentos do sistema (etapa 04i2b, aprovado em 30/11/2026):
                ex.: um depósito do banco = vários cheques recebidos.
                @Movimentos: IDs separados por vírgula. Tudo-ou-nada.
                Regras (mesmo contrato da baixa: BLOQUEIO, AVISO;
                @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO); movimento
                            de outra conta (OUTRA_CONTA), estornado
                            (ESTORNADO), já conciliado (JA_CONCILIADO),
                            saldo inicial ou anterior ao saldo inicial da
                            conta (ANTES_SALDO_INICIAL); soma dos movimentos
                            diferente do valor da linha (SOMA_DIFERENTE);
                  AVISO     movimento com data além da tolerância
                            (DATA_DISTANTE, parâmetro
                            BANCO_CONCILIA_DIAS_TOLERANCIA).
                Avisos confirmados em SIS.Aviso_Confirmado (TABELA
                BANCO.Extrato_Linha). Uma conciliação por conta de cada vez
                (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), QTD_MOVIMENTOS,
                SOMA, VALOR_LINHA, PENDENTE, AVISOS (JSON: codigo, nivel,
                mensagem, idReferencia, campo).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (19/12/2026) - R05 parte 2 (Renata, M6): @LinhasExtras, outras linhas
                        pendentes do extrato da mesma conta conciliadas junto
                        (várias linhas = um ou mais movimentos; ex.: lote
                        antigo com uma saída só pelo total). A soma das
                        linhas tem que bater com a dos movimentos; as linhas
                        extras ficam CONCILIADA com ID_LINHA_PRINCIPAL.
                        BLOQUEIO LINHA_EXTRA (inexistente, de outra conta ou
                        não pendente). VALOR_LINHA devolvido = soma das linhas.

    v1.3 (22/12/2026) - R24: cheque em trânsito concilia mesmo anterior ao saldo
                        inicial, sem o aviso DATA_DISTANTE.

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Confirmar]
    @IdUsuario          INT,
    @IdExtratoLinha     BIGINT,
    @Movimentos         NVARCHAR(MAX)   = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @SomenteConferir    BIT             = 0,
    @LinhasExtras       NVARCHAR(MAX)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Confirmar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente    BIT = 0;
    DECLARE @IdConta     INT;
    DECLARE @Situacao    VARCHAR(10);
    DECLARE @DtLinha     DATE;
    DECLARE @ValorLinha  DECIMAL(18,2);
    DECLARE @Soma        DECIMAL(18,2) = 0;
    DECLARE @Qtd         INT = 0;
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();

    CREATE TABLE #CM (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #EL (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);
    DECLARE @QtdExtras INT = 0;
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR
        FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';

        IF @Mensagem = N''
            INSERT INTO #CM (ID_MOVIMENTO)
            SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
            FROM STRING_SPLIT(ISNULL(@Movimentos, N''), N',') s
            WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) IS NOT NULL;
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM #CM)
            SET @Mensagem = N'Escolha pelo menos um movimento do sistema.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #CM c WHERE NOT EXISTS (SELECT 1 FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = c.ID_MOVIMENTO))
            SET @Mensagem = N'Movimento do sistema não encontrado.';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT @Qtd = COUNT(*), @Soma = ISNULL(SUM(m.VALOR), 0)
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO;

        -- R05 parte 2: outras linhas do extrato conciliadas junto
        INSERT INTO #EL (ID_EXTRATO_LINHA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
        FROM STRING_SPLIT(ISNULL(@LinhasExtras, N''), N',') s
        WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) IS NOT NULL
          AND TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) > 0
          AND TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) <> @IdExtratoLinha;
        SET @QtdExtras = (SELECT COUNT(*) FROM #EL);
        IF @QtdExtras > 0
        BEGIN
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
            SELECT TOP 1 'LINHA_EXTRA', 'BLOQUEIO',
                   CASE WHEN l.ID_EXTRATO_LINHA IS NULL THEN N'Linha do extrato escolhida para juntar não encontrada.'
                        WHEN l.ID_CONTA <> @IdConta THEN N'Há linha de outra conta na escolha para juntar.'
                        ELSE N'Há linha escolhida para juntar que não está pendente (' + LOWER(l.SITUACAO) + N').' END, e.ID_EXTRATO_LINHA
            FROM #EL e LEFT JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = e.ID_EXTRATO_LINHA
            WHERE l.ID_EXTRATO_LINHA IS NULL OR l.ID_CONTA <> @IdConta OR l.SITUACAO <> 'PENDENTE';
            SELECT @ValorLinha = @ValorLinha + ISNULL(SUM(l.VALOR), 0)
            FROM #EL e INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = e.ID_EXTRATO_LINHA;
        END;

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'OUTRA_CONTA', 'BLOQUEIO', N'Há movimento de outra conta na escolha.', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.ID_CONTA <> @IdConta;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'ESTORNADO', 'BLOQUEIO', N'Há movimento estornado na escolha (' + m.HISTORICO + N').', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.SITUACAO <> 'ATIVO';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'JA_CONCILIADO', 'BLOQUEIO', N'Há movimento que já foi conciliado com outra linha do extrato (' + m.HISTORICO + N').', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.CONCILIADO = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'ANTES_SALDO_INICIAL', 'BLOQUEIO', N'Há movimento de saldo inicial ou anterior ao saldo inicial da conta (só histórico).', m.ID_MOVIMENTO
        FROM #CM c
        INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO
        INNER JOIN BANCO.Conta k ON k.ID_CONTA = m.ID_CONTA
        WHERE m.TIPO = 'SALDO_INICIAL' OR (m.DT_MOVIMENTO < k.DT_SALDO_INICIAL AND m.EM_TRANSITO = 0);

        IF @Soma <> @ValorLinha
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('SOMA_DIFERENTE', 'BLOQUEIO', N'A soma dos movimentos escolhidos (' + FORMAT(@Soma, 'N2', 'pt-BR') + N') é diferente do valor '
                    + CASE WHEN @QtdExtras > 0 THEN N'das linhas do extrato escolhidas (' ELSE N'da linha do extrato (' END
                    + FORMAT(@ValorLinha, 'N2', 'pt-BR') + N'). Diferença: ' + FORMAT(@ValorLinha - @Soma, 'N2', 'pt-BR') + N'.');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
        SELECT TOP 1 'DATA_DISTANTE', 'AVISO',
               N'Há movimento com ' + CONVERT(NVARCHAR(10), MAX(ABS(DATEDIFF(DAY, @DtLinha, m.DT_MOVIMENTO))) OVER ()) + N' dias de diferença da data do extrato (tolerância: '
               + CONVERT(NVARCHAR(10), @Tolerancia) + N' dias). Confira se é o mesmo lançamento.'
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO
        WHERE ABS(DATEDIFF(DAY, @DtLinha, m.DT_MOVIMENTO)) > @Tolerancia
          AND NOT (m.EM_TRANSITO = 1 AND @DtLinha >= m.DT_MOVIMENTO);

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                     AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de conciliar.' ELSE N'Pronto para conciliar.' END;
            GOTO Fim;
        END;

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

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Conciliada manualmente com ' + CONVERT(NVARCHAR(10), @Qtd) + CASE WHEN @Qtd = 1 THEN N' movimento' ELSE N' movimentos' END
                       + CASE WHEN @QtdExtras > 0 THEN N', junto com mais ' + CONVERT(NVARCHAR(10), @QtdExtras) + CASE WHEN @QtdExtras = 1 THEN N' linha do extrato.' ELSE N' linhas do extrato.' END ELSE N'.' END,
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        IF @@ROWCOUNT = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        IF @QtdExtras > 0
        BEGIN
            UPDATE l
            SET l.SITUACAO = 'CONCILIADA', l.ID_LINHA_PRINCIPAL = @IdExtratoLinha,
                l.MOTIVO = N'Conciliada junto com a linha de ' + CONVERT(NVARCHAR(10), @DtLinha, 103) + N' (' + FORMAT(p.VALOR, 'N2', 'pt-BR') + N'): '
                           + LEFT(p.HISTORICO, 200) + N'.',
                l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Extrato_Linha l
            INNER JOIN #EL e ON e.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
            CROSS JOIN (SELECT VALOR, HISTORICO FROM BANCO.Extrato_Linha WHERE ID_EXTRATO_LINHA = @IdExtratoLinha) p
            WHERE l.SITUACAO = 'PENDENTE' AND l.ID_CONTA = @IdConta;
            IF @@ROWCOUNT <> @QtdExtras
            BEGIN
                ROLLBACK TRANSACTION;
                SET @Mensagem = N'Alguma linha do extrato acabou de ser alterada por outra pessoa. Atualize a tela.';
                GOTO Fim;
            END;
        END;

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        INNER JOIN #CM c ON c.ID_MOVIMENTO = m.ID_MOVIMENTO
        WHERE m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.ID_CONTA = @IdConta;

        IF @@ROWCOUNT <> @Qtd
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Algum movimento acabou de ser alterado por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Linha', @IdExtratoLinha, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r WHERE r.NIVEL = 'AVISO';

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @QtdExtras > 0 THEN CONVERT(NVARCHAR(10), @QtdExtras + 1) + N' linhas conciliadas juntas.' ELSE N'Linha conciliada.' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@Qtd AS INT) AS QTD_MOVIMENTOS, CAST(@Soma AS DECIMAL(18,2)) AS SOMA, CAST(@ValorLinha AS DECIMAL(18,2)) AS VALOR_LINHA,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #CM; DROP TABLE IF EXISTS #EL; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #CM; DROP TABLE IF EXISTS #EL; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível conciliar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(0 AS INT) AS QTD_MOVIMENTOS, CAST(NULL AS DECIMAL(18,2)) AS SOMA,
               CAST(NULL AS DECIMAL(18,2)) AS VALOR_LINHA, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO
