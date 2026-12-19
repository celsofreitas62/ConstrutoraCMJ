/*******************************************************************************
  Pacote      : R05b - varias linhas do extrato conciliadas com um movimento (Extrato_Linha v1.2 ID_LINHA_PRINCIPAL, Conciliacao_Confirmar v1.2, Situacao_Gravar v1.2, Listar v1.2); banco continua 3.4
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 19/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote r05a ja rodado (banco 3.4).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/R05b_Homologacao_Juntar_Linhas.sql e 04i2_Homologacao_Conciliacao.sql.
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
-- Arquivo: sql/objetos/BANCO/BANCO.Extrato_Linha.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[Extrato_Linha]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Linhas do extrato OFX. FITID (identificador do banco) é único
                por conta. VALOR: positivo entrou, negativo saiu. SITUACAO: PENDENTE
                (sem par no sistema), CONCILIADA (ligada a um BANCO.Movimento) ou
                IGNORADA (decisão do usuário).

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (30/11/2026) - Etapa 04i1: MOTIVO, DT_SITUACAO e USUARIO_SITUACAO
                        (quem e por que conciliou, desfez ou ignorou; a
                        tabela não tem trigger de auditoria porque as
                        linhas vêm do arquivo do banco). Linha anterior ao
                        saldo inicial da conta já entra IGNORADA, com o
                        motivo.
    v1.2 (19/12/2026) - R05 parte 2 (Renata, M6): ID_LINHA_PRINCIPAL. Várias
                        linhas do extrato conciliadas com um movimento só
                        (ex.: pagamento em lote antigo, uma saída pelo total
                        no sistema e uma linha por pagamento no banco): os
                        movimentos ficam ligados à linha principal; as outras
                        linhas do grupo apontam para ela.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Extrato_Linha]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Extrato_Linha]
    (
        ID_EXTRATO_LINHA    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_EXTRATO_ARQUIVO  BIGINT         NOT NULL,
        ID_CONTA            INT            NOT NULL,
        FITID               VARCHAR(100)   NOT NULL,
        DT_LANCAMENTO       DATE           NOT NULL,
        VALOR               DECIMAL(18,2)  NOT NULL,
        TIPO_OFX            VARCHAR(20)    NOT NULL CONSTRAINT DF_Extrato_Linha_TIPO_OFX  DEFAULT (''),
        DOCUMENTO           NVARCHAR(40)   NOT NULL CONSTRAINT DF_Extrato_Linha_DOCUMENTO DEFAULT (N''),
        HISTORICO           NVARCHAR(255)  NOT NULL CONSTRAINT DF_Extrato_Linha_HISTORICO DEFAULT (N''),
        SITUACAO            VARCHAR(10)    NOT NULL CONSTRAINT DF_Extrato_Linha_SITUACAO  DEFAULT ('PENDENTE'),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Extrato_Linha_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Extrato_Linha_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Extrato_Linha          PRIMARY KEY CLUSTERED (ID_EXTRATO_LINHA),
        CONSTRAINT UQ_Extrato_Linha_FITID    UNIQUE (ID_CONTA, FITID),
        CONSTRAINT FK_Extrato_Linha_Arquivo  FOREIGN KEY (ID_EXTRATO_ARQUIVO) REFERENCES [BANCO].[Extrato_Arquivo] (ID_EXTRATO_ARQUIVO),
        CONSTRAINT FK_Extrato_Linha_Conta    FOREIGN KEY (ID_CONTA) REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Extrato_Linha_SITUACAO CHECK (SITUACAO IN ('PENDENTE', 'CONCILIADA', 'IGNORADA'))
    );
    CREATE INDEX IX_Extrato_Linha_CONTA_DATA ON [BANCO].[Extrato_Linha] (ID_CONTA, DT_LANCAMENTO, SITUACAO);
END;
GO

-- v1.1 (04i1): decisão sobre a linha
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'MOTIVO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD MOTIVO NVARCHAR(400) NOT NULL CONSTRAINT DF_Extrato_Linha_MOTIVO DEFAULT (N'');
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'DT_SITUACAO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD DT_SITUACAO DATETIME2(0) NULL;
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'USUARIO_SITUACAO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD USUARIO_SITUACAO NVARCHAR(100) NULL;
GO

-- v1.2 (R05 parte 2): grupo de linhas conciliadas juntas
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'ID_LINHA_PRINCIPAL') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD ID_LINHA_PRINCIPAL BIGINT NULL
        CONSTRAINT FK_Extrato_Linha_Principal FOREIGN KEY REFERENCES [BANCO].[Extrato_Linha] (ID_EXTRATO_LINHA);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Extrato_Linha_PRINCIPAL' AND object_id = OBJECT_ID(N'BANCO.Extrato_Linha'))
    CREATE INDEX IX_Extrato_Linha_PRINCIPAL ON [BANCO].[Extrato_Linha] (ID_LINHA_PRINCIPAL) WHERE ID_LINHA_PRINCIPAL IS NOT NULL;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Confirmar.sql
-- =============================================================================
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
        WHERE m.TIPO = 'SALDO_INICIAL' OR m.DT_MOVIMENTO < k.DT_SALDO_INICIAL;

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
        WHERE ABS(DATEDIFF(DAY, @DtLinha, m.DT_MOVIMENTO)) > @Tolerancia;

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

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Situacao_Gravar.sql
-- =============================================================================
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

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Linhas do extrato do banco no período, lado esquerdo da tela
                Bancos › Conciliação (etapa 04i2c), com as sugestões de cada
                linha pendente (até 5, pelos PONTOS da
                BANCO.fn_BANCO_Conciliacao_Candidatos), os movimentos já
                ligados (conciliadas) e o par da devolução do banco.
                @Situacao: TODAS (padrão), PENDENTE, SUGESTAO (pendente com
                candidato), SEM_PAR (pendente sem candidato), CONCILIADA,
                IGNORADA. @Procurar: histórico, documento ou valor.
                Período padrão: últimos 30 dias; no máximo
                BANCO_EXTRATO_MAX_DIAS.
                Permissão: VER em BANCO_CONCILIACAO (recusa por THROW 50001).
                Colunas: ID_EXTRATO_LINHA, DT_LANCAMENTO, VALOR, TIPO_OFX,
                DOCUMENTO, HISTORICO, FITID, SITUACAO, MOTIVO, DT_SITUACAO,
                USUARIO_SITUACAO, ID_EXTRATO_ARQUIVO, ARQUIVO, QTD_SUGESTOES,
                SUGESTOES (JSON: idMovimento, data, valor, tipo, historico,
                documento, pessoa, idLancamento, dias, docIgual, pontos,
                confianca), MOVIMENTOS (JSON: idMovimento, data, valor, tipo,
                historico, documento, pessoa, idLancamento),
                ID_DEVOLUCAO_PAR, ANTES_SALDO_INICIAL.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).
    v1.1 (02/12/2026) - Etapa 04i4b: nas pendentes, LIQUIDACAO (parece
                        liquidação de cobrança) e a regra de classificação que
                        vale para a linha (ID_REGRA, REGRA_AUTOMATICA e
                        REGRA_RESUMO: parceiro · conta do plano · centro).
    v1.2 (19/12/2026) - R05 parte 2 (M6): linha conciliada junto com outra
                        (ID_LINHA_PRINCIPAL) mostra os movimentos da principal.

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
    -- EXEC BANCO.BANCO_Conciliacao_Listar @IdUsuario = 2, @IdConta = 1, @Situacao = 'PENDENTE';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Listar]
    @IdUsuario  INT,
    @IdConta    INT,
    @De         DATE          = NULL,
    @Ate        DATE          = NULL,
    @Situacao   VARCHAR(10)   = 'TODAS',
    @Procurar   NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Listar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias     INT;
    DECLARE @Tolerancia  INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a conciliação.', 1;
        IF NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            THROW 50001, N'Conta não encontrada ou sem banco (caixa e permuta não têm extrato).', 1;

        SET @MaxDias    = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        SET @Tolerancia = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @Ate = ISNULL(@Ate, @Hoje);
        SET @De  = ISNULL(@De, DATEADD(DAY, -30, @Ate));
        IF @De > @Ate
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @De, @Ate) > @MaxDias
            THROW 50001, N'Período grande demais para a conciliação. Escolha um período menor.', 1;
        DECLARE @ProcValor DECIMAL(18,2);

        SET @Situacao = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Situacao)), ''), 'TODAS'));
        SET @Procurar = NULLIF(LTRIM(RTRIM(ISNULL(@Procurar, N''))), N'');
        SET @ProcValor = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Procurar, N'.', N''), N',', N'.'));

        SET @EtapaAtual = 'Consulta';

        CREATE TABLE #LC (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL,
                          PONTOS INT NOT NULL, CONFIANCA VARCHAR(5) NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
        INSERT INTO #LC (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL, PONTOS, CONFIANCA)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL, c.PONTOS, c.CONFIANCA
        FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c;

        CREATE TABLE #LD (ID_A BIGINT NOT NULL, ID_B BIGINT NOT NULL);
        INSERT INTO #LD (ID_A, ID_B)
        SELECT d.ID_EXTRATO_LINHA_SAIDA, d.ID_EXTRATO_LINHA_VOLTA FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia) d
        UNION ALL
        SELECT d.ID_EXTRATO_LINHA_VOLTA, d.ID_EXTRATO_LINHA_SAIDA FROM BANCO.fn_BANCO_Conciliacao_Devolucoes(@IdConta, @Tolerancia) d;

        SELECT l.ID_EXTRATO_LINHA, CONVERT(VARCHAR(10), l.DT_LANCAMENTO, 23) AS DT_LANCAMENTO, l.VALOR, l.TIPO_OFX, l.DOCUMENTO, l.HISTORICO, l.FITID,
               l.SITUACAO, l.MOTIVO, ISNULL(CONVERT(VARCHAR(19), l.DT_SITUACAO, 120), '') AS DT_SITUACAO, ISNULL(l.USUARIO_SITUACAO, N'') AS USUARIO_SITUACAO,
               l.ID_EXTRATO_ARQUIVO, a.NOME_ARQUIVO AS ARQUIVO,
               (SELECT COUNT(*) FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA) AS QTD_SUGESTOES,
               ISNULL((SELECT TOP 5 m.ID_MOVIMENTO AS idMovimento, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS data, m.VALOR AS valor, m.TIPO AS tipo,
                              m.HISTORICO AS historico, m.DOCUMENTO AS documento, ISNULL(o.PESSOA, N'') AS pessoa, ISNULL(o.ID_LANCAMENTO, 0) AS idLancamento,
                              x.DIAS AS dias, x.DOC_IGUAL AS docIgual, x.PONTOS AS pontos, x.CONFIANCA AS confianca
                       FROM #LC x
                       INNER JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = x.ID_MOVIMENTO
                       OUTER APPLY (SELECT TOP 1 lc.ID_LANCAMENTO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA
                                    FROM FIN.Baixa bx WITH (NOLOCK)
                                    INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                                    INNER JOIN FIN.Lancamento lc WITH (NOLOCK) ON lc.ID_LANCAMENTO = p.ID_LANCAMENTO
                                    LEFT  JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = lc.ID_PESSOA
                                    WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO ORDER BY bx.ID_BAIXA) o
                       WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
                       ORDER BY x.PONTOS DESC, m.DT_MOVIMENTO, m.ID_MOVIMENTO
                       FOR JSON PATH), N'[]') AS SUGESTOES,
               ISNULL((SELECT m.ID_MOVIMENTO AS idMovimento, CONVERT(VARCHAR(10), m.DT_MOVIMENTO, 23) AS data, m.VALOR AS valor, m.TIPO AS tipo,
                              m.HISTORICO AS historico, m.DOCUMENTO AS documento, ISNULL(o.PESSOA, N'') AS pessoa, ISNULL(o.ID_LANCAMENTO, 0) AS idLancamento
                       FROM BANCO.Movimento m WITH (NOLOCK)
                       OUTER APPLY (SELECT TOP 1 lc.ID_LANCAMENTO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA
                                    FROM FIN.Baixa bx WITH (NOLOCK)
                                    INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                                    INNER JOIN FIN.Lancamento lc WITH (NOLOCK) ON lc.ID_LANCAMENTO = p.ID_LANCAMENTO
                                    LEFT  JOIN CAD.Pessoa pe     WITH (NOLOCK) ON pe.ID_PESSOA = lc.ID_PESSOA
                                    WHERE bx.ID_MOVIMENTO = m.ID_MOVIMENTO ORDER BY bx.ID_BAIXA) o
                       WHERE m.ID_EXTRATO_LINHA = ISNULL(l.ID_LINHA_PRINCIPAL, l.ID_EXTRATO_LINHA) AND l.SITUACAO = 'CONCILIADA'
                       ORDER BY m.DT_MOVIMENTO, m.ID_MOVIMENTO
                       FOR JSON PATH), N'[]') AS MOVIMENTOS,
               (SELECT TOP 1 d.ID_B FROM #LD d WHERE d.ID_A = l.ID_EXTRATO_LINHA) AS ID_DEVOLUCAO_PAR,
               CAST(CASE WHEN l.DT_LANCAMENTO < c.DT_SALDO_INICIAL THEN 1 ELSE 0 END AS BIT) AS ANTES_SALDO_INICIAL,
               CAST(CASE WHEN l.SITUACAO = 'PENDENTE' THEN s.LIQUIDACAO ELSE 0 END AS BIT) AS LIQUIDACAO,
               g.ID_REGRA, CAST(ISNULL(g.LANCAR_AUTOMATICO, 0) AS BIT) AS REGRA_AUTOMATICA,
               CASE WHEN g.ID_REGRA IS NULL THEN N''
                    ELSE ISNULL(ISNULL(NULLIF(rp.NOME_FANTASIA, N''), rp.NOME) + N' · ', N'') + rpc.DESCRICAO + N' · ' + rcc.DESCRICAO END AS REGRA_RESUMO
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
        INNER JOIN BANCO.Extrato_Arquivo a WITH (NOLOCK) ON a.ID_EXTRATO_ARQUIVO = l.ID_EXTRATO_ARQUIVO
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        OUTER APPLY (SELECT x.ID_REGRA, x.LANCAR_AUTOMATICO, x.ID_PESSOA, x.ID_PLANO_CONTA, x.ID_CENTRO_CUSTO
                     FROM BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) x WHERE l.SITUACAO = 'PENDENTE') g
        LEFT  JOIN CAD.Pessoa rp        WITH (NOLOCK) ON rp.ID_PESSOA = g.ID_PESSOA
        LEFT  JOIN CAD.Plano_Conta rpc  WITH (NOLOCK) ON rpc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo rcc WITH (NOLOCK) ON rcc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
        WHERE l.ID_CONTA = @IdConta
          AND l.DT_LANCAMENTO BETWEEN @De AND @Ate
          AND (@Situacao = 'TODAS'
               OR (@Situacao IN ('PENDENTE', 'CONCILIADA', 'IGNORADA') AND l.SITUACAO = @Situacao)
               OR (@Situacao = 'SUGESTAO' AND l.SITUACAO = 'PENDENTE' AND EXISTS (SELECT 1 FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA))
               OR (@Situacao = 'SEM_PAR' AND l.SITUACAO = 'PENDENTE' AND NOT EXISTS (SELECT 1 FROM #LC x WHERE x.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
          AND (@Procurar IS NULL OR l.HISTORICO LIKE N'%' + @Procurar + N'%' OR l.DOCUMENTO LIKE N'%' + @Procurar + N'%'
               OR (@ProcValor IS NOT NULL AND ABS(l.VALOR) = ABS(@ProcValor)))
        ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA;

        DROP TABLE IF EXISTS #LC; DROP TABLE IF EXISTS #LD;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível consultar a conciliação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

PRINT N'Pacote r05b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
