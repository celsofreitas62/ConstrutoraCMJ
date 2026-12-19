/*******************************************************************************
  Pacote      : BA-c - lista e estorno da baixa automatica: BANCO_Conciliacao_Listar v1.4 (BAIXA_AUTO), BANCO_Conciliacao_Baixa_Auto_Estornar; banco continua 3.4
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 19/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote ba_a ja rodado (banco 3.4).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/BANCO/BA_Homologacao_Baixa_Automatica.sql e 04i2_Homologacao_Conciliacao.sql.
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
                IGNORADA, BAIXA_AUTO (conciliadas pela baixa automática).
                @Procurar: histórico, documento ou valor.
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
                ID_DEVOLUCAO_PAR, ANTES_SALDO_INICIAL, ..., BAIXA_AUTO.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2c).
    v1.1 (02/12/2026) - Etapa 04i4b: nas pendentes, LIQUIDACAO (parece
                        liquidação de cobrança) e a regra de classificação que
                        vale para a linha (ID_REGRA, REGRA_AUTOMATICA e
                        REGRA_RESUMO: parceiro · conta do plano · centro).
    v1.2 (19/12/2026) - R05 parte 2 (M6): linha conciliada junto com outra
                        (ID_LINHA_PRINCIPAL) mostra os movimentos da principal.
    v1.3 (19/12/2026) - R09 (M8b): REGRA_RESUMO da regra do tipo
                        transferência ("Transferência · conta").
    v1.4 (19/12/2026) - BA-c (baixa automática): coluna BAIXA_AUTO e
                        @Situacao = 'BAIXA_AUTO' (lista das baixas
                        automáticas, para conferir e estornar).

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
                    WHEN g.ID_CONTA_TRANSFERENCIA IS NOT NULL THEN N'Transferência · ' + ISNULL(rct.DESCRICAO, N'')
                    ELSE ISNULL(ISNULL(NULLIF(rp.NOME_FANTASIA, N''), rp.NOME) + N' · ', N'') + rpc.DESCRICAO + N' · ' + rcc.DESCRICAO END AS REGRA_RESUMO,
               l.BAIXA_AUTO
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
        INNER JOIN BANCO.Extrato_Arquivo a WITH (NOLOCK) ON a.ID_EXTRATO_ARQUIVO = l.ID_EXTRATO_ARQUIVO
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        OUTER APPLY (SELECT x.ID_REGRA, x.LANCAR_AUTOMATICO, x.ID_PESSOA, x.ID_PLANO_CONTA, x.ID_CENTRO_CUSTO, x.ID_CONTA_TRANSFERENCIA
                     FROM BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) x WHERE l.SITUACAO = 'PENDENTE') g
        LEFT  JOIN BANCO.Conta rct      WITH (NOLOCK) ON rct.ID_CONTA = g.ID_CONTA_TRANSFERENCIA
        LEFT  JOIN CAD.Pessoa rp        WITH (NOLOCK) ON rp.ID_PESSOA = g.ID_PESSOA
        LEFT  JOIN CAD.Plano_Conta rpc  WITH (NOLOCK) ON rpc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo rcc WITH (NOLOCK) ON rcc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
        WHERE l.ID_CONTA = @IdConta
          AND l.DT_LANCAMENTO BETWEEN @De AND @Ate
          AND (@Situacao = 'TODAS'
               OR (@Situacao IN ('PENDENTE', 'CONCILIADA', 'IGNORADA') AND l.SITUACAO = @Situacao)
               OR (@Situacao = 'BAIXA_AUTO' AND l.SITUACAO = 'CONCILIADA' AND l.BAIXA_AUTO = 1)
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

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Baixa_Auto_Estornar.sql
-- =============================================================================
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

PRINT N'Pacote ba_c concluído sem erro.';
GO

SET NOEXEC OFF;
GO
