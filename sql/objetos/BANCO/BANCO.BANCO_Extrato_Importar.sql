/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Extrato_Importar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Importa um extrato OFX já lido pelo programa (etapa 04i1,
                desenho aprovado em 30/11/2026). O programa lê o arquivo,
                calcula o hash SHA-256 e manda o cabeçalho e as linhas em
                JSON: [{fitid, data, valor, tipo, documento, historico}].
                Grava BANCO.Extrato_Arquivo e as linhas novas em
                BANCO.Extrato_Linha (situação PENDENTE). Tudo-ou-nada.
                Conta: pela BANCO.fn_BANCO_Conta_Identificar (banco/agência/
                conta de dentro do arquivo); @IdConta = conta escolhida pelo
                usuário quando o sistema não achou ou achou mais de uma.
                FITID: vazio vira "SEM_ID-aaaammdd-valor"; repetido dentro
                do mesmo arquivo ganha "#2", "#3"... (cada linha do arquivo
                é um lançamento do banco); já importado por outro arquivo da
                mesma conta (períodos que se cruzam) é pulado.
                Regras (mesmo contrato da baixa: BLOQUEIO, AVISO;
                @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  arquivo já importado (hash); conta não achada ou
                            achada mais de uma (CONTAS traz as candidatas);
                            conta inativa, na lixeira ou sem banco; todas as
                            linhas já importadas;
                  AVISO     linhas já importadas puladas (LINHAS_REPETIDAS);
                            linhas antes do saldo inicial da conta, que
                            entram IGNORADAS (ANTES_SALDO_INICIAL); conta
                            marcada para não conciliar (CONTA_NAO_CONCILIA);
                            conta escolhida diferente da do arquivo
                            (CONTA_DIFERENTE).
                Saldo: devolve o saldo do banco (LEDGERBAL) e o do sistema na
                mesma data (BANCO.fn_BANCO_Conta_Saldo), só para conferência
                (diferença antes de conciliar é normal).
                Avisos confirmados em SIS.Aviso_Confirmado (TABELA
                BANCO.Extrato_Arquivo).
                Permissão: IMPORTAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, ID_CONTA,
                CONTA_DESCRICAO, QTD_LINHAS, QTD_NOVAS, QTD_REPETIDAS,
                QTD_ANTES_SALDO, SALDO_BANCO, DT_SALDO, SALDO_SISTEMA,
                PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo), CONTAS (JSON: idConta, descricao),
                QTD_CONCILIADAS, QTD_SUGESTOES, QTD_SEM_PAR.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i1).
    v1.1 (30/11/2026) - Etapa 04i2a: com BANCO_CONCILIA_AUTOMATICA = S, as
                        linhas novas passam pela conciliação automática na
                        mesma transação (BANCO_Conciliacao_Auto_Aplicar:
                        só o par único dos dois lados); trava por conta
                        (sp_getapplock); devolve também QTD_CONCILIADAS,
                        QTD_SUGESTOES e QTD_SEM_PAR.
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.3 (19/12/2026) - R11 (Renata): conta de aplicação com o mesmo número da
                        corrente. Com BANCO_OFX_PREFERE_CORRENTE = S, quando
                        mais de uma conta confere, o sistema fica com a que
                        tem "Concilia pelo extrato" e, entre elas, a corrente
                        (depois poupança, depois aplicação), se só uma ficar
                        na frente. Conta escolhida que não é a preferida e
                        confere igual com o arquivo: aviso CONTA_PREFERIDA.

  Homologação (LOCAL): ver sql/testes/BANCO/04i1_Homologacao_Importar_OFX.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Extrato_Importar]
    @IdUsuario          INT,
    @NomeArquivo        NVARCHAR(260)   = NULL,
    @Hash               VARCHAR(64)     = NULL,
    @Origem             VARCHAR(10)     = 'ENVIO',
    @BancoOfx           VARCHAR(10)     = NULL,
    @AgenciaOfx         VARCHAR(20)     = NULL,
    @ContaOfx           VARCHAR(30)     = NULL,
    @DtInicio           DATE            = NULL,
    @DtFim              DATE            = NULL,
    @SaldoFinal         DECIMAL(18,2)   = NULL,
    @DtSaldoFinal       DATE            = NULL,
    @Linhas             NVARCHAR(MAX)   = NULL,
    @IdConta            INT             = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc      NVARCHAR(128) = N'[BANCO].[BANCO_Extrato_Importar]';
    DECLARE @EtapaAtual    VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso       BIT           = 0;
    DECLARE @Mensagem      NVARCHAR(400) = N'';
    DECLARE @Usuario       NVARCHAR(100);
    DECLARE @Avisos        NVARCHAR(MAX) = N'[]';
    DECLARE @Contas        NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente      BIT = 0;
    DECLARE @Id            BIGINT;
    DECLARE @IdContaUsada  INT;
    DECLARE @Descricao     NVARCHAR(60)  = N'';
    DECLARE @Concilia      BIT;
    DECLARE @DtSaldoIni    DATE;
    DECLARE @TemBanco      BIT;
    DECLARE @Ativa         BIT;
    DECLARE @QtdLinhas     INT = 0;
    DECLARE @QtdNovas      INT = 0;
    DECLARE @QtdRepetidas  INT = 0;
    DECLARE @QtdAntes      INT = 0;
    DECLARE @SaldoSistema  DECIMAL(18,2);
    DECLARE @TemSaldo      BIT;
    DECLARE @Prioridade    TINYINT;
    DECLARE @QtdCand       INT;
    DECLARE @PrefereCorr   BIT;
    DECLARE @OrdemMin      TINYINT;
    DECLARE @Preferida     NVARCHAR(60);
    DECLARE @DadosArquivo  NVARCHAR(200);
    DECLARE @Quando        NVARCHAR(200);
    DECLARE @QtdConciliadas INT = 0;
    DECLARE @QtdSugestoes  INT = 0;
    DECLARE @QtdSemPar     INT = 0;
    DECLARE @Trava         INT;
    DECLARE @NomeTrava     NVARCHAR(255);

    CREATE TABLE #L (SEQ INT IDENTITY(1,1) PRIMARY KEY, FITID VARCHAR(100) NOT NULL, DT DATE NULL, VALOR DECIMAL(18,2) NULL,
                     TIPO_OFX VARCHAR(20) NOT NULL, DOCUMENTO NVARCHAR(40) NOT NULL, HISTORICO NVARCHAR(255) NOT NULL,
                     REPETIDA BIT NOT NULL DEFAULT (0), ANTES BIT NOT NULL DEFAULT (0));
    CREATE TABLE #Cand (ID_CONTA INT NOT NULL PRIMARY KEY, DESCRICAO NVARCHAR(60) NOT NULL, PRIORIDADE TINYINT NOT NULL, ORDEM TINYINT NOT NULL DEFAULT (0));
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @NomeArquivo       = LTRIM(RTRIM(ISNULL(@NomeArquivo, N'')));
        SET @Hash              = LOWER(LTRIM(RTRIM(ISNULL(@Hash, ''))));
        SET @Origem            = CASE WHEN UPPER(ISNULL(@Origem, '')) = 'PASTA' THEN 'PASTA' ELSE 'ENVIO' END;
        SET @BancoOfx          = LTRIM(RTRIM(ISNULL(@BancoOfx, '')));
        SET @AgenciaOfx        = LTRIM(RTRIM(ISNULL(@AgenciaOfx, '')));
        SET @ContaOfx          = LTRIM(RTRIM(ISNULL(@ContaOfx, '')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @DadosArquivo      = N'banco ' + CASE WHEN @BancoOfx = '' THEN N'(vazio)' ELSE CONVERT(NVARCHAR(10), @BancoOfx) END
                                 + N', agência ' + CASE WHEN @AgenciaOfx = '' THEN N'(vazia)' ELSE CONVERT(NVARCHAR(20), @AgenciaOfx) END
                                 + N', conta ' + CASE WHEN @ContaOfx = '' THEN N'(vazia)' ELSE CONVERT(NVARCHAR(30), @ContaOfx) END;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar extratos.';
        IF @Mensagem = N'' AND (@NomeArquivo = N'' OR LEN(@Hash) <> 64)
            SET @Mensagem = N'Arquivo inválido (sem nome ou sem a identificação do conteúdo).';
        IF @Mensagem = N'' AND ISJSON(ISNULL(@Linhas, N'')) = 0
            SET @Mensagem = N'Não foi possível ler os lançamentos do arquivo.';
        IF @Mensagem <> N'' GOTO Fim;

        ---------------------------------------------------------------------
        -- Linhas do arquivo
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Leitura das linhas';
        INSERT INTO #L (FITID, DT, VALOR, TIPO_OFX, DOCUMENTO, HISTORICO)
        SELECT LEFT(LTRIM(RTRIM(ISNULL(j.fitid, ''))), 90), TRY_CONVERT(DATE, j.data, 23), TRY_CONVERT(DECIMAL(18,2), j.valor),
               LEFT(UPPER(LTRIM(RTRIM(ISNULL(j.tipo, '')))), 20), LEFT(LTRIM(RTRIM(ISNULL(j.documento, N''))), 40),
               LEFT(LTRIM(RTRIM(ISNULL(j.historico, N''))), 255)
        FROM OPENJSON(@Linhas) WITH (fitid VARCHAR(200) '$.fitid', data VARCHAR(30) '$.data', valor VARCHAR(40) '$.valor',
                                     tipo VARCHAR(40) '$.tipo', documento NVARCHAR(100) '$.documento', historico NVARCHAR(400) '$.historico') j;
        SET @QtdLinhas = @@ROWCOUNT;

        IF @QtdLinhas = 0
            SET @Mensagem = N'O arquivo não tem lançamentos (mês sem movimento não gera extrato; nada a importar).';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #L WHERE DT IS NULL OR VALOR IS NULL)
            SET @Mensagem = N'O arquivo tem lançamento sem data ou sem valor válido. Confira se é um extrato OFX do banco.';
        IF @Mensagem <> N'' GOTO Fim;

        -- FITID vazio: identificação montada pela data e valor; repetido no mesmo arquivo ganha #2, #3...
        UPDATE #L SET FITID = 'SEM_ID-' + CONVERT(VARCHAR(8), DT, 112) + '-' + CONVERT(VARCHAR(30), VALOR) WHERE FITID = '';
        WITH r AS (SELECT FITID, ROW_NUMBER() OVER (PARTITION BY FITID ORDER BY SEQ) AS RN FROM #L)
        UPDATE r SET FITID = FITID + '#' + CONVERT(VARCHAR(10), RN) WHERE RN > 1;

        IF @DtInicio IS NULL SELECT @DtInicio = MIN(DT) FROM #L;
        IF @DtFim    IS NULL SELECT @DtFim    = MAX(DT) FROM #L;

        ---------------------------------------------------------------------
        -- Arquivo repetido e conta
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Conta';
        SELECT TOP 1 @Quando = N'Este arquivo já foi importado em ' + CONVERT(NVARCHAR(10), a.DT_CRIACAO, 103) + N' por '
                               + a.USUARIO_CRIACAO + N' (conta ' + c.DESCRICAO + N').'
        FROM BANCO.Extrato_Arquivo a WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = a.ID_CONTA
        WHERE a.HASH_SHA256 = @Hash
        ORDER BY a.ID_EXTRATO_ARQUIVO;
        IF @Quando IS NOT NULL
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM) VALUES ('ARQUIVO_REPETIDO', 'BLOQUEIO', @Quando);

        -- ORDEM (R11): 0 = concilia pelo extrato e corrente ... 12 = não concilia e aplicação
        INSERT INTO #Cand (ID_CONTA, DESCRICAO, PRIORIDADE, ORDEM)
        SELECT f.ID_CONTA, f.DESCRICAO, MIN(f.PRIORIDADE),
               MIN(CASE WHEN f.CONCILIA = 1 THEN 0 ELSE 10 END
                   + CASE f.TIPO WHEN 'CORRENTE' THEN 0 WHEN 'POUPANCA' THEN 1 ELSE 2 END)
        FROM BANCO.fn_BANCO_Conta_Identificar(@BancoOfx, @AgenciaOfx, @ContaOfx) f
        GROUP BY f.ID_CONTA, f.DESCRICAO;

        SELECT @Prioridade = MIN(PRIORIDADE) FROM #Cand;
        SELECT @QtdCand = COUNT(*) FROM #Cand WHERE PRIORIDADE = @Prioridade;

        -- R11: mais de uma conta confere (aplicação com o número da corrente): fica com a preferida, se for uma só
        SET @PrefereCorr = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_OFX_PREFERE_CORRENTE'), N'S')) = N'S' THEN 1 ELSE 0 END;
        SELECT @OrdemMin = MIN(ORDEM) FROM #Cand WHERE PRIORIDADE = @Prioridade;
        IF @PrefereCorr = 1 AND ISNULL(@QtdCand, 0) > 1
           AND (SELECT COUNT(*) FROM #Cand WHERE PRIORIDADE = @Prioridade AND ORDEM = @OrdemMin) = 1
        BEGIN
            SELECT @Preferida = DESCRICAO FROM #Cand WHERE PRIORIDADE = @Prioridade AND ORDEM = @OrdemMin;
            IF @IdConta IS NULL
                SELECT @IdContaUsada = ID_CONTA, @QtdCand = 1 FROM #Cand WHERE PRIORIDADE = @Prioridade AND ORDEM = @OrdemMin;
            ELSE IF EXISTS (SELECT 1 FROM #Cand WHERE ID_CONTA = @IdConta AND PRIORIDADE = @Prioridade AND ORDEM > @OrdemMin)
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                SELECT 'CONTA_PREFERIDA', 'AVISO',
                       N'A conta escolhida (' + c.DESCRICAO + N') tem o mesmo número da conta ' + @Preferida
                       + N', que é a usada para o extrato. Confirme que o arquivo é mesmo desta conta.', @IdConta, 'idConta'
                FROM #Cand c WHERE c.ID_CONTA = @IdConta;
        END;
        SET @Contas = ISNULL((SELECT c.ID_CONTA AS idConta, c.DESCRICAO AS descricao FROM #Cand c ORDER BY c.PRIORIDADE, c.DESCRICAO FOR JSON PATH), N'[]');

        IF @IdConta IS NULL AND @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) = 1
            SELECT @IdContaUsada = ID_CONTA FROM #Cand WHERE PRIORIDADE = @Prioridade;
        IF @IdConta IS NOT NULL
            SET @IdContaUsada = @IdConta;

        IF @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONTA_NAO_ENCONTRADA', 'BLOQUEIO',
                    N'Nenhuma conta do sistema confere com o arquivo (' + @DadosArquivo + N'). Confira o cadastro da conta ou escolha a conta.', 'idConta');
        IF @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONTA_AMBIGUA', 'BLOQUEIO',
                    N'Mais de uma conta do sistema confere com o arquivo (' + @DadosArquivo + N'). Escolha a conta.', 'idConta');

        IF @IdContaUsada IS NOT NULL
        BEGIN
            SELECT @Descricao = c.DESCRICAO, @Concilia = c.CONCILIA, @DtSaldoIni = c.DT_SALDO_INICIAL,
                   @TemBanco = CAST(CASE WHEN c.ID_BANCO IS NULL THEN 0 ELSE 1 END AS BIT),
                   @Ativa = CAST(CASE WHEN c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL THEN 1 ELSE 0 END AS BIT)
            FROM BANCO.Conta c
            WHERE c.ID_CONTA = @IdContaUsada;

            IF @Ativa IS NULL
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INVALIDA', 'BLOQUEIO', N'Conta não encontrada.', 'idConta');
            IF @Ativa = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta ' + @Descricao + N' está desativada ou na lixeira.', @IdContaUsada, 'idConta');
            IF @TemBanco = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_SEM_BANCO', 'BLOQUEIO', N'A conta ' + @Descricao + N' não é de banco (caixa ou permuta não têm extrato).', @IdContaUsada, 'idConta');
            IF @IdConta IS NOT NULL AND EXISTS (SELECT 1 FROM #Cand) AND NOT EXISTS (SELECT 1 FROM #Cand WHERE ID_CONTA = @IdConta)
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_DIFERENTE', 'AVISO',
                        N'O arquivo é de outra conta (' + @DadosArquivo + N'), diferente de ' + @Descricao + N'. Confirme que é a conta certa.', @IdContaUsada, 'idConta');
            IF @Concilia = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
                VALUES ('CONTA_NAO_CONCILIA', 'AVISO',
                        N'A conta ' + @Descricao + N' está marcada para não conciliar. O extrato será importado mesmo assim.', @IdContaUsada);

            -- Linhas já importadas (outro arquivo da mesma conta) e anteriores ao saldo inicial
            UPDATE l SET REPETIDA = 1
            FROM #L l
            WHERE EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (NOLOCK) WHERE e.ID_CONTA = @IdContaUsada AND e.FITID = l.FITID);
            SET @QtdRepetidas = @@ROWCOUNT;

            IF @DtSaldoIni IS NOT NULL
                UPDATE #L SET ANTES = 1 WHERE REPETIDA = 0 AND DT < @DtSaldoIni;
            SELECT @QtdAntes = COUNT(*) FROM #L WHERE ANTES = 1;
            SET @QtdNovas = @QtdLinhas - @QtdRepetidas;

            IF @QtdNovas = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('NADA_NOVO', 'BLOQUEIO', N'Todas as ' + CONVERT(NVARCHAR(10), @QtdLinhas) + N' linhas deste arquivo já foram importadas antes (conta ' + @Descricao + N').');
            IF @QtdNovas > 0 AND @QtdRepetidas > 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('LINHAS_REPETIDAS', 'AVISO',
                        CONVERT(NVARCHAR(10), @QtdRepetidas) + N' das ' + CONVERT(NVARCHAR(10), @QtdLinhas)
                        + N' linhas já foram importadas por outro arquivo da mesma conta e serão puladas.');
            IF @QtdAntes > 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('ANTES_SALDO_INICIAL', 'AVISO',
                        CONVERT(NVARCHAR(10), @QtdAntes) + N' linhas são anteriores ao saldo inicial da conta ('
                        + CONVERT(NVARCHAR(10), @DtSaldoIni, 103) + N') e entram como ignoradas.');

            IF @DtSaldoFinal IS NOT NULL
                SELECT @SaldoSistema = CASE WHEN s.TEM_SALDO = 1 THEN s.SALDO END
                FROM BANCO.fn_BANCO_Conta_Saldo(@IdContaUsada, @DtSaldoFinal) s;
        END;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM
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
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de importar.' ELSE N'Pronto para importar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdContaUsada);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está importando ou conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM BANCO.Extrato_Arquivo a WITH (UPDLOCK, HOLDLOCK) WHERE a.HASH_SHA256 = @Hash)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Este arquivo acabou de ser importado por outra pessoa.';
            GOTO Fim;
        END;

        INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256, DT_INICIO, DT_FIM, SALDO_FINAL, QTD_LINHAS,
                                           BANCO_OFX, AGENCIA_OFX, CONTA_OFX, DT_SALDO_FINAL, SALDO_SISTEMA, ORIGEM, USUARIO_CRIACAO)
        VALUES (@IdContaUsada, LEFT(@NomeArquivo, 260), @Hash, @DtInicio, @DtFim, @SaldoFinal, 0,
                ISNULL(@BancoOfx, ''), ISNULL(@AgenciaOfx, ''), ISNULL(@ContaOfx, ''), @DtSaldoFinal, @SaldoSistema, @Origem, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, TIPO_OFX, DOCUMENTO, HISTORICO,
                                         SITUACAO, MOTIVO, DT_SITUACAO, USUARIO_SITUACAO, USUARIO_CRIACAO)
        SELECT @Id, @IdContaUsada, l.FITID, l.DT, l.VALOR, ISNULL(l.TIPO_OFX, ''), ISNULL(l.DOCUMENTO, N''), ISNULL(l.HISTORICO, N''),
               CASE WHEN l.ANTES = 1 THEN 'IGNORADA' ELSE 'PENDENTE' END,
               CASE WHEN l.ANTES = 1 THEN N'Anterior ao saldo inicial da conta (' + CONVERT(NVARCHAR(10), @DtSaldoIni, 103) + N').' ELSE N'' END,
               CASE WHEN l.ANTES = 1 THEN SYSDATETIME() END,
               CASE WHEN l.ANTES = 1 THEN @Usuario END,
               @Usuario
        FROM #L l
        WHERE l.REPETIDA = 0
          AND NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_CONTA = @IdContaUsada AND e.FITID = l.FITID)
        ORDER BY l.SEQ;
        SET @QtdNovas = @@ROWCOUNT;

        UPDATE BANCO.Extrato_Arquivo SET QTD_LINHAS = @QtdNovas WHERE ID_EXTRATO_ARQUIVO = @Id;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Arquivo', @Id, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r
        WHERE r.NIVEL = 'AVISO';

        -- conciliação automática das linhas novas (04i2a)
        IF UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_AUTOMATICA'), N'S')) = N'S' AND @QtdNovas > 0
            EXEC BANCO.BANCO_Conciliacao_Auto_Aplicar @IdConta = @IdContaUsada, @IdExtratoArquivo = @Id, @Usuario = @Usuario, @Gravar = 1,
                 @QtdConciliadas = @QtdConciliadas OUTPUT, @QtdSugestoes = @QtdSugestoes OUTPUT, @QtdSemPar = @QtdSemPar OUTPUT;

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Extrato importado: ' + CONVERT(NVARCHAR(10), @QtdNovas) + N' linhas na conta ' + @Descricao + N'.'
                        + CASE WHEN @QtdConciliadas > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdConciliadas) + N' conciliadas automaticamente.' ELSE N'' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@Id AS BIGINT) AS ID,
               CAST(@IdContaUsada AS INT) AS ID_CONTA, CAST(ISNULL(@Descricao, N'') AS NVARCHAR(60)) AS CONTA_DESCRICAO,
               CAST(@QtdLinhas AS INT) AS QTD_LINHAS, CAST(@QtdNovas AS INT) AS QTD_NOVAS, CAST(@QtdRepetidas AS INT) AS QTD_REPETIDAS,
               CAST(@QtdAntes AS INT) AS QTD_ANTES_SALDO, CAST(@SaldoFinal AS DECIMAL(18,2)) AS SALDO_BANCO, CAST(@DtSaldoFinal AS DATE) AS DT_SALDO,
               CAST(@SaldoSistema AS DECIMAL(18,2)) AS SALDO_SISTEMA, @Pendente AS PENDENTE,
               CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS, CAST(@Contas AS NVARCHAR(MAX)) AS CONTAS,
               CAST(@QtdConciliadas AS INT) AS QTD_CONCILIADAS, CAST(@QtdSugestoes AS INT) AS QTD_SUGESTOES, CAST(@QtdSemPar AS INT) AS QTD_SEM_PAR;

        DROP TABLE IF EXISTS #L; DROP TABLE IF EXISTS #Cand; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L; DROP TABLE IF EXISTS #Cand; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível importar o extrato. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS INT) AS ID_CONTA, CAST(N'' AS NVARCHAR(60)) AS CONTA_DESCRICAO,
               CAST(0 AS INT) AS QTD_LINHAS, CAST(0 AS INT) AS QTD_NOVAS, CAST(0 AS INT) AS QTD_REPETIDAS, CAST(0 AS INT) AS QTD_ANTES_SALDO,
               CAST(NULL AS DECIMAL(18,2)) AS SALDO_BANCO, CAST(NULL AS DATE) AS DT_SALDO, CAST(NULL AS DECIMAL(18,2)) AS SALDO_SISTEMA,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS, CAST(N'[]' AS NVARCHAR(MAX)) AS CONTAS,
               CAST(0 AS INT) AS QTD_CONCILIADAS, CAST(0 AS INT) AS QTD_SUGESTOES, CAST(0 AS INT) AS QTD_SEM_PAR;
    END CATCH;
END;
GO
