/*******************************************************************************
  Pacote      : P02e1 - geracao automatica das ocorrencias mensais: rotina diaria OCORRENCIA_GERAR, parametros FIN_OCORRENCIA_AUTO_* (nasce desligada), gera as que passaram e avisa as recusadas por e-mail; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p02a a p02d já rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P02e1_Homologacao_Geracao_Automatica.sql, P02b, P02b2, P02a e 04f.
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
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Gerar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Gerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Gera os lançamentos das ocorrências mensais (P02b; decisões do
                Celso de 05/12/2026) de @CompetenciaDe a @CompetenciaAte (padrão:
                o mês atual), só o que ainda não foi gerado, de ocorrências não
                encerradas e não pausadas no mês (@IdOcorrencia = só uma;
                @Automatica = 1 só as marcadas "geração automática").
                  - Cada lançamento passa pela FIN.FIN_Lancamento_Gravar (as
                    mesmas regras da ficha: trava de datas, mês fechado,
                    centro encerrado, duplicidade...). Avisos são confirmados
                    pela própria geração; bloqueio ou trava de datas recusam.
                  - Emissão = dia da geração (a trava não aceita emissão no
                    futuro); competência = mês da ocorrência; 1 parcela no
                    vencimento calculado (dia útil, P01), conta prevista da
                    ocorrência; documento e histórico com "MM/AAAA" no fim.
                  - ORIGEM = RECORRENTE, ID_ORIGEM = ocorrência; um LOTE por
                    mês gerado ("lote do mês"); FIN.Ocorrencia_Geracao liga
                    ocorrência + mês + lançamento.
                  - @SomenteConferir = 1 (padrão): só a prévia, nada é gravado.
                  - Gravação TUDO-OU-NADA (regra 16): um item recusado =
                    nada é gerado; a lista mostra qual e por quê.
                Permissão: GERAR na tela FIN_OCORRENCIA e INCLUIR em Contas a
                pagar / a receber conforme o tipo.
                Devolve a lista (uma linha por ocorrência e mês) com
                SITUACAO: OK, AVISO (avisos que a geração confirma), RECUSADO,
                GERADO; sem nada na lista, uma linha de resumo (ID_OCORRENCIA
                nulo, SITUACAO NADA ou RECUSADO) com a mensagem; e @Sucesso, @Mensagem, @QtdGerados em OUTPUT.
                @SemResultado = 1: sem a lista (rotina automática).
                @IgnorarRecusados = 1 (só a geração automática, decisão do
                Celso de 06/12/2026, P02e): gera as que passaram e deixa de
                fora as recusadas (a mensagem diz quantas). Quem chama pode
                criar #Ocorrencia_Gerar_Excluir (ID_OCORRENCIA, COMPETENCIA,
                MENSAGEM) para recusar itens de antemão e
                #Ocorrencia_Gerar_Resultado (mesmas colunas da lista) para
                receber a lista sem INSERT...EXEC.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b).
    v1.1 (06/12/2026) - P02e1: @IgnorarRecusados, #Ocorrencia_Gerar_Excluir
                        e #Ocorrencia_Gerar_Resultado (geração automática);
                        o item recusado na gravação continua marcado na lista
                        depois do ROLLBACK (antes a marca se perdia).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = 1, @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Gerar]
    @IdUsuario         INT,
    @CompetenciaDe     DATE          = NULL,
    @CompetenciaAte    DATE          = NULL,
    @IdOcorrencia      INT           = NULL,
    @SomenteConferir   BIT           = 1,
    @Automatica        BIT           = 0,
    @SemResultado      BIT           = 0,
    @IgnorarRecusados  BIT           = 0,
    @Sucesso           BIT           = NULL OUTPUT,
    @Mensagem          NVARCHAR(400) = NULL OUTPUT,
    @QtdGerados        INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Gerar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MesAtual   DATE          = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
    DECLARE @Hoje       DATE          = CAST(SYSDATETIME() AS DATE);
    DECLARE @i INT, @Total INT, @Trava INT, @IdLote BIGINT, @Comp DATE, @CompAnterior DATE, @IdLanc BIGINT, @QtdLote INT;
    DECLARE @pIdOc INT, @pTipo CHAR(1), @pCentro INT, @pPessoa INT, @pPlano INT, @pHist INT, @pDoc NVARCHAR(40), @pHistorico NVARCHAR(200),
            @pObs NVARCHAR(2000), @pValor DECIMAL(18,2), @pIntegracao VARCHAR(12), @pParcelas NVARCHAR(400), @pAvisos NVARCHAR(1000), @pVenc DATE;
    DECLARE @DescLote NVARCHAR(400), @Nulo BIGINT, @MsgRecusa NVARCHAR(400);
    DECLARE @R TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));

    SET @Sucesso = 0; SET @Mensagem = N''; SET @QtdGerados = 0;
    DROP TABLE IF EXISTS #Item;
    CREATE TABLE #Item (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_OCORRENCIA INT, DESCRICAO NVARCHAR(80), TIPO CHAR(1), COMPETENCIA DATE, NUMERO INT,
                        DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), ID_CONTA_PREVISTA INT, SITUACAO VARCHAR(10) NOT NULL DEFAULT (''),
                        MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), CONFIRMAR NVARCHAR(1000) NOT NULL DEFAULT (N''),
                        ID_LANCAMENTO BIGINT NULL, ID_LOTE BIGINT NULL);

    BEGIN TRY
        SET @CompetenciaDe  = ISNULL(DATEADD(DAY, 1 - DAY(@CompetenciaDe), @CompetenciaDe), @MesAtual);
        SET @CompetenciaAte = ISNULL(DATEADD(DAY, 1 - DAY(@CompetenciaAte), @CompetenciaAte), @CompetenciaDe);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'GERAR') = 0
            SET @Mensagem = N'Você não tem permissão para gerar as ocorrências mensais.';
        ELSE IF @CompetenciaAte < @CompetenciaDe
            SET @Mensagem = N'O mês final não pode ser antes do mês inicial.';
        ELSE IF DATEDIFF(MONTH, @CompetenciaDe, @CompetenciaAte) > 24
            SET @Mensagem = N'Gere no máximo 25 meses de uma vez.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Seleção';
            INSERT INTO #Item (ID_OCORRENCIA, DESCRICAO, TIPO, COMPETENCIA, NUMERO, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA)
            SELECT o.ID_OCORRENCIA, o.DESCRICAO, o.TIPO, d.COMPETENCIA, d.NUMERO, d.DT_VENCIMENTO, o.VALOR, o.ID_CONTA_PREVISTA
            FROM FIN.fn_FIN_Ocorrencia_Datas(@CompetenciaDe, @CompetenciaAte) d
            INNER JOIN FIN.Ocorrencia o ON o.ID_OCORRENCIA = d.ID_OCORRENCIA
            WHERE d.GERADA = 0
              AND d.PAUSADA = 0
              AND o.SITUACAO <> 'ENCERRADA'
              AND (@IdOcorrencia IS NULL OR o.ID_OCORRENCIA = @IdOcorrencia)
              AND (ISNULL(@Automatica, 0) = 0 OR o.GERACAO_AUTOMATICA = 1)
            ORDER BY d.COMPETENCIA, o.TIPO, o.DESCRICAO, o.ID_OCORRENCIA;
            SET @Total = @@ROWCOUNT;

            UPDATE #Item
               SET SITUACAO = 'RECUSADO',
                   MENSAGEM = N'Sem permissão para incluir em Contas a ' + CASE TIPO WHEN 'P' THEN N'pagar' ELSE N'receber' END + N'.'
            WHERE SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE TIPO WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'INCLUIR') = 0;

            -- Itens que quem chamou já sabe que serão recusados (geração automática, nova tentativa)
            IF OBJECT_ID('tempdb..#Ocorrencia_Gerar_Excluir') IS NOT NULL
                EXEC sys.sp_executesql N'UPDATE it SET SITUACAO = ''RECUSADO'', MENSAGEM = LEFT(ISNULL(e.MENSAGEM, N''Recusado.''), 400)
                                         FROM #Item it INNER JOIN #Ocorrencia_Gerar_Excluir e
                                           ON e.ID_OCORRENCIA = it.ID_OCORRENCIA AND e.COMPETENCIA = it.COMPETENCIA
                                         WHERE it.SITUACAO = '''';';

            -- 1) Prévia de cada lançamento pelas regras da ficha
            SET @EtapaAtual = 'Prévia';
            SET @i = 1;
            WHILE @i <= @Total
            BEGIN
                IF EXISTS (SELECT 1 FROM #Item WHERE ORDEM = @i AND SITUACAO = '')
                BEGIN
                    SELECT @pIdOc = o.ID_OCORRENCIA, @pTipo = o.TIPO, @pCentro = o.ID_CENTRO_CUSTO, @pPessoa = o.ID_PESSOA, @pPlano = o.ID_PLANO_CONTA,
                           @pHist = o.ID_HISTORICO_PADRAO, @pObs = o.OBSERVACAO, @pValor = o.VALOR, @pIntegracao = o.INTEGRACAO,
                           @pDoc = CASE WHEN o.DOCUMENTO = N'' THEN N'' ELSE LEFT(o.DOCUMENTO, 32) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7) END,
                           @pHistorico = LEFT(ISNULL(NULLIF(o.HISTORICO, N''), o.DESCRICAO), 190) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7),
                           @Comp = it.COMPETENCIA, @pVenc = it.DT_VENCIMENTO,
                           @pParcelas = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), it.DT_VENCIMENTO, 23) + N'","valor":' + CONVERT(NVARCHAR(30), o.VALOR)
                                      + CASE WHEN o.ID_CONTA_PREVISTA IS NULL THEN N'' ELSE N',"idContaPrevista":' + CONVERT(NVARCHAR(12), o.ID_CONTA_PREVISTA) END + N'}]'
                    FROM #Item it INNER JOIN FIN.Ocorrencia o ON o.ID_OCORRENCIA = it.ID_OCORRENCIA
                    WHERE it.ORDEM = @i;

                    DELETE FROM @R;
                    INSERT INTO @R (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                    EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @pTipo, @IdCentroCusto = @pCentro, @IdPessoa = @pPessoa,
                         @IdPlanoConta = @pPlano, @IdHistoricoPadrao = @pHist, @Documento = @pDoc, @DtEmissao = @Hoje, @DtCompetencia = @Comp,
                         @Historico = @pHistorico, @Observacao = @pObs, @ValorTotal = @pValor, @Integracao = @pIntegracao,
                         @Parcelas = @pParcelas, @SomenteConferir = 1;

                    UPDATE it
                       SET SITUACAO  = CASE WHEN r.SUCESSO = 0 THEN 'RECUSADO'
                                            WHEN EXISTS (SELECT 1 FROM OPENJSON(ISNULL(r.AVISOS, N'[]')) WITH (nivel VARCHAR(12) '$.nivel') j WHERE j.nivel = 'MOTIVO') THEN 'RECUSADO'
                                            WHEN EXISTS (SELECT 1 FROM OPENJSON(ISNULL(r.AVISOS, N'[]')) WITH (nivel VARCHAR(12) '$.nivel') j WHERE j.nivel = 'AVISO') THEN 'AVISO'
                                            ELSE 'OK' END,
                           MENSAGEM  = LEFT(CASE WHEN r.SUCESSO = 0 THEN ISNULL(r.MENSAGEM, N'Recusado.')
                                                 ELSE ISNULL((SELECT STRING_AGG(CAST(j.mensagem AS NVARCHAR(MAX)), N' ') FROM OPENJSON(ISNULL(r.AVISOS, N'[]'))
                                                              WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                              WHERE j.nivel IN ('MOTIVO', 'AVISO')), N'') END, 400),
                           CONFIRMAR = ISNULL((SELECT STRING_AGG(CAST(j.codigo AS NVARCHAR(MAX)), N',') FROM OPENJSON(ISNULL(r.AVISOS, N'[]'))
                                               WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel') j WHERE j.nivel = 'AVISO'), N'')
                    FROM #Item it CROSS JOIN (SELECT TOP 1 * FROM @R) r
                    WHERE it.ORDEM = @i;

                    UPDATE #Item SET SITUACAO = 'RECUSADO', MENSAGEM = N'A prévia do lançamento não respondeu.' WHERE ORDEM = @i AND SITUACAO = '';
                    UPDATE #Item SET MENSAGEM = N'Data fora da trava de datas: a geração não lança fora da trava. ' + MENSAGEM
                    WHERE ORDEM = @i AND SITUACAO = 'RECUSADO' AND MENSAGEM NOT LIKE N'Sem permissão%'
                      AND EXISTS (SELECT 1 FROM @R r CROSS APPLY OPENJSON(ISNULL(r.AVISOS, N'[]')) WITH (nivel VARCHAR(12) '$.nivel') j WHERE r.SUCESSO = 1 AND j.nivel = 'MOTIVO');
                END;
                SET @i += 1;
            END;

            IF @Total = 0
                SELECT @Sucesso = 1, @Mensagem = N'Nada a gerar: todas as ocorrências do período já foram geradas (ou estão pausadas ou encerradas).';
            ELSE IF EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'RECUSADO')
                    AND (ISNULL(@IgnorarRecusados, 0) = 0 OR NOT EXISTS (SELECT 1 FROM #Item WHERE SITUACAO <> 'RECUSADO'))
                SELECT @Sucesso = 0,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #Item WHERE SITUACAO = 'RECUSADO') AS NVARCHAR(10))
                                 + N' lançamento(s) recusado(s): ' + CASE WHEN @SomenteConferir = 1 THEN N'corrija antes de gerar' ELSE N'nada foi gerado' END
                                 + CASE WHEN ISNULL(@IgnorarRecusados, 0) = 1 THEN N'.' ELSE N' (a geração é tudo ou nada).' END;
            ELSE IF @SomenteConferir = 1
                SELECT @Sucesso = 1,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #Item WHERE SITUACAO <> 'RECUSADO') AS NVARCHAR(10)) + N' lançamento(s) prontos para gerar'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'AVISO') THEN N' (alguns com aviso, que a geração confirma)' ELSE N'' END
                                 + CASE WHEN EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'RECUSADO')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #Item WHERE SITUACAO = 'RECUSADO') AS NVARCHAR(10)) + N' recusado(s) ficam de fora'
                                        ELSE N'' END + N'.';
        END;

        -- 2) Gravação (tudo-ou-nada)
        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;

            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_OCORRENCIA_GERAR', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Outra geração das ocorrências mensais está em andamento. Tente de novo em alguns segundos.';
            END;

            IF @Mensagem = N''
               AND EXISTS (SELECT 1 FROM #Item it INNER JOIN FIN.Ocorrencia_Geracao g WITH (UPDLOCK, HOLDLOCK)
                           ON g.ID_OCORRENCIA = it.ID_OCORRENCIA AND g.COMPETENCIA = it.COMPETENCIA AND g.SITUACAO = 'ATIVA')
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Algum mês acabou de ser gerado por outra pessoa. Abra a prévia de novo.';
            END;

            SET @i = 1; SET @CompAnterior = NULL; SET @QtdLote = 0;
            WHILE @Mensagem = N'' AND @i <= @Total
            BEGIN
                IF EXISTS (SELECT 1 FROM #Item WHERE ORDEM = @i AND SITUACAO = 'RECUSADO')
                BEGIN
                    SET @i += 1;   -- só chega aqui com @IgnorarRecusados = 1
                    CONTINUE;
                END;

                SELECT @Comp = COMPETENCIA FROM #Item WHERE ORDEM = @i;
                IF @CompAnterior IS NULL OR @Comp <> @CompAnterior
                BEGIN
                    IF @IdLote IS NOT NULL EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdLote;
                    SET @DescLote = N'Ocorrências mensais ' + RIGHT(CONVERT(NVARCHAR(10), @Comp, 103), 7)
                                                    + CASE WHEN ISNULL(@Automatica, 0) = 1 THEN N' (geração automática)' ELSE N'' END;
                    EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'RECORRENTE', @Descricao = @DescLote,
                         @TabelaReferencia = N'FIN.Ocorrencia', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;
                    SET @CompAnterior = @Comp; SET @QtdLote = 0;
                END;

                SELECT @pIdOc = o.ID_OCORRENCIA, @pTipo = o.TIPO, @pCentro = o.ID_CENTRO_CUSTO, @pPessoa = o.ID_PESSOA, @pPlano = o.ID_PLANO_CONTA,
                       @pHist = o.ID_HISTORICO_PADRAO, @pObs = o.OBSERVACAO, @pValor = o.VALOR, @pIntegracao = o.INTEGRACAO, @pVenc = it.DT_VENCIMENTO,
                       @pDoc = CASE WHEN o.DOCUMENTO = N'' THEN N'' ELSE LEFT(o.DOCUMENTO, 32) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7) END,
                       @pHistorico = LEFT(ISNULL(NULLIF(o.HISTORICO, N''), o.DESCRICAO), 190) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7),
                       @pAvisos = it.CONFIRMAR,
                       @pParcelas = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), it.DT_VENCIMENTO, 23) + N'","valor":' + CONVERT(NVARCHAR(30), o.VALOR)
                                  + CASE WHEN o.ID_CONTA_PREVISTA IS NULL THEN N'' ELSE N',"idContaPrevista":' + CONVERT(NVARCHAR(12), o.ID_CONTA_PREVISTA) END + N'}]'
                FROM #Item it INNER JOIN FIN.Ocorrencia o ON o.ID_OCORRENCIA = it.ID_OCORRENCIA
                WHERE it.ORDEM = @i;

                DELETE FROM @R;
                INSERT INTO @R (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @pTipo, @IdCentroCusto = @pCentro, @IdPessoa = @pPessoa,
                     @IdPlanoConta = @pPlano, @IdHistoricoPadrao = @pHist, @Documento = @pDoc, @DtEmissao = @Hoje, @DtCompetencia = @Comp,
                     @Historico = @pHistorico, @Observacao = @pObs, @ValorTotal = @pValor, @Integracao = @pIntegracao,
                     @Parcelas = @pParcelas, @AvisosConfirmados = @pAvisos, @SomenteConferir = 0;

                SET @IdLanc = (SELECT TOP 1 r.ID FROM @R r WHERE r.SUCESSO = 1);
                IF @@TRANCOUNT = 0 OR XACT_STATE() <> 1 OR @IdLanc IS NULL
                BEGIN
                    SET @MsgRecusa = LEFT(ISNULL((SELECT TOP 1 r.MENSAGEM FROM @R r), N'O lançamento foi recusado.'), 400);
                    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
                    UPDATE #Item SET SITUACAO = 'RECUSADO', MENSAGEM = @MsgRecusa WHERE ORDEM = @i;   -- depois do ROLLBACK, senão a marca se perde
                    EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
                    SELECT @Sucesso = 0, @Mensagem = N'Um lançamento foi recusado na gravação: nada foi gerado (a geração é tudo ou nada).';
                    BREAK;
                END;

                UPDATE l SET l.ORIGEM = 'RECORRENTE', l.ID_ORIGEM = @pIdOc, l.ID_LOTE = @IdLote
                FROM FIN.Lancamento l WHERE l.ID_LANCAMENTO = @IdLanc;
                UPDATE p SET p.ID_LOTE = @IdLote
                FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLanc AND ISNULL(p.ID_LOTE, 0) <> @IdLote;

                INSERT INTO FIN.Ocorrencia_Geracao (ID_OCORRENCIA, COMPETENCIA, NUMERO, ID_LANCAMENTO, ID_LOTE, VALOR_GERADO, DT_VENCIMENTO_GERADO, USUARIO_CRIACAO)
                SELECT it.ID_OCORRENCIA, it.COMPETENCIA, it.NUMERO, @IdLanc, @IdLote, @pValor, @pVenc, ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema')
                FROM #Item it WHERE it.ORDEM = @i;

                UPDATE #Item SET SITUACAO = 'GERADO', ID_LANCAMENTO = @IdLanc, ID_LOTE = @IdLote WHERE ORDEM = @i;
                SET @QtdLote += 1; SET @QtdGerados += 1;
                SET @i += 1;
            END;

            IF @Mensagem = N''
            BEGIN
                EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdLote;

                UPDATE o
                   SET o.ULTIMA_COMPETENCIA = CASE WHEN o.COMPETENCIA_ACCESS_ATE > x.ULTIMA THEN o.COMPETENCIA_ACCESS_ATE ELSE x.ULTIMA END,
                       o.QTD_GERADAS        = x.QTD
                FROM FIN.Ocorrencia o
                INNER JOIN (SELECT g.ID_OCORRENCIA, MAX(g.COMPETENCIA) AS ULTIMA, COUNT(*) AS QTD
                            FROM FIN.Ocorrencia_Geracao g
                            WHERE g.SITUACAO = 'ATIVA' AND g.ID_OCORRENCIA IN (SELECT ID_OCORRENCIA FROM #Item)
                            GROUP BY g.ID_OCORRENCIA) x ON x.ID_OCORRENCIA = o.ID_OCORRENCIA;

                COMMIT TRANSACTION;
                SELECT @Sucesso = 1,
                       @Mensagem = CAST(@QtdGerados AS NVARCHAR(10)) + N' lançamento(s) gerado(s) em '
                                 + CAST((SELECT COUNT(DISTINCT COMPETENCIA) FROM #Item WHERE SITUACAO = 'GERADO') AS NVARCHAR(5)) + N' lote(s) do mês'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'RECUSADO')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #Item WHERE SITUACAO = 'RECUSADO') AS NVARCHAR(10)) + N' recusado(s) ficaram de fora'
                                        ELSE N'' END + N'.';
            END
            ELSE
                SET @QtdGerados = 0;
        END;

        -- Lista para quem chamou (geração automática), sem INSERT...EXEC
        IF OBJECT_ID('tempdb..#Ocorrencia_Gerar_Resultado') IS NOT NULL
            EXEC sys.sp_executesql N'INSERT INTO #Ocorrencia_Gerar_Resultado (ID_OCORRENCIA, DESCRICAO, TIPO, COMPETENCIA, DT_VENCIMENTO, VALOR, SITUACAO, MENSAGEM, ID_LANCAMENTO, ID_LOTE)
                                     SELECT it.ID_OCORRENCIA, it.DESCRICAO, it.TIPO, it.COMPETENCIA, it.DT_VENCIMENTO, it.VALOR,
                                            CASE WHEN it.SITUACAO = '''' THEN ''OK'' ELSE it.SITUACAO END, it.MENSAGEM, it.ID_LANCAMENTO, it.ID_LOTE
                                     FROM #Item it ORDER BY it.ORDEM;';

        IF ISNULL(@SemResultado, 0) = 0 AND NOT EXISTS (SELECT 1 FROM #Item)
            INSERT INTO #Item (ID_OCORRENCIA, DESCRICAO, SITUACAO, MENSAGEM)
            VALUES (NULL, N'', CASE WHEN @Sucesso = 1 THEN 'NADA' ELSE 'RECUSADO' END, @Mensagem);

        IF ISNULL(@SemResultado, 0) = 0
            SELECT it.ID_OCORRENCIA, it.DESCRICAO, it.TIPO, it.COMPETENCIA, it.NUMERO, it.DT_VENCIMENTO, it.VALOR,
                   CAST(CASE WHEN it.SITUACAO = '' THEN 'OK' ELSE it.SITUACAO END AS VARCHAR(10)) AS SITUACAO,
                   it.MENSAGEM, it.ID_LANCAMENTO, it.ID_LOTE,
                   @Sucesso AS SUCESSO_GERAL, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM_GERAL
            FROM #Item it
            ORDER BY it.ORDEM;

        DROP TABLE IF EXISTS #Item;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        SELECT @Sucesso = 0, @Mensagem = N'Não foi possível gerar as ocorrências mensais. O erro foi registrado para análise.', @QtdGerados = 0;
        IF ISNULL(@SemResultado, 0) = 0
            SELECT CAST(NULL AS INT) AS ID_OCORRENCIA, CAST(N'' AS NVARCHAR(80)) AS DESCRICAO, CAST('' AS CHAR(1)) AS TIPO, CAST(NULL AS DATE) AS COMPETENCIA,
                   CAST(NULL AS INT) AS NUMERO, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS VALOR,
                   CAST('ERRO' AS VARCHAR(10)) AS SITUACAO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_LANCAMENTO,
                   CAST(NULL AS BIGINT) AS ID_LOTE, @Sucesso AS SUCESSO_GERAL, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM_GERAL;
        DROP TABLE IF EXISTS #Item;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Automatica_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Automatica_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Rotina agendada OCORRENCIA_GERAR (todo dia; P02e1, decisões
                do Celso de 06/12/2026). Gera sozinha os lançamentos das
                ocorrências mensais marcadas "geração automática":
                  - só com o parâmetro FIN_OCORRENCIA_AUTO_ATIVA = S (nasce N:
                    liga na virada do Access para não gerar em dobro);
                  - gera do mês atual até FIN_OCORRENCIA_AUTO_MESES_FRENTE
                    mês(es) à frente quando faltam FIN_OCORRENCIA_AUTO_DIAS_ANTES
                    dias ou menos para a virada do mês (fora dessa janela,
                    só o que faltou do mês atual);
                  - decisão (a): gera as que passaram e deixa de fora as
                    recusadas (FIN_Ocorrencia_Gerar @IgnorarRecusados = 1). Se
                    um lançamento for recusado já na gravação, tenta de novo
                    sem ele (até 3 vezes);
                  - e-mail para o grupo FIN_OCORRENCIA_AUTO_GRUPO (fábrica
                    SISTEMA_AVISO): resumo do que foi gerado (INFO) ou ALERTA
                    com as recusadas e o motivo. No máximo um por dia; sem
                    nada a gerar, não manda nada.
                Usuário: o interno "sistema" (o mesmo do agendador).
                @Hoje só para os testes (padrão: hoje).

  Changelog:
    v1.0 (06/12/2026) - Criação (P02e1).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Ocorrencia_Automatica_Processar @bRunLocal = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Automatica_Processar]
    @bRunLocal  BIT  = NULL,
    @Hoje       DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);
    SET @Hoje      = ISNULL(@Hoje, CAST(SYSDATETIME() AS DATE));

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Automatica_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Parâmetros';
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @IdSistema  INT           = (SELECT u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema');
    DECLARE @MesAtual   DATE          = DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1);
    DECLARE @Dias INT, @Frente INT, @Janela INT, @Ate DATE;
    DECLARE @Tentativa INT = 0, @Sucesso BIT, @Mensagem NVARCHAR(400), @Qtd INT, @QtdTotal INT = 0, @QtdRecusa INT = 0, @Falhou BIT = 0;
    DECLARE @Grupo VARCHAR(30), @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;

    IF UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_OCORRENCIA_AUTO_ATIVA'), N'N')))) <> N'S'
        RETURN;   -- desligada: não faz nada e não avisa

    DROP TABLE IF EXISTS #Ocorrencia_Gerar_Excluir;
    DROP TABLE IF EXISTS #Ocorrencia_Gerar_Resultado;
    DROP TABLE IF EXISTS #Gerado;
    CREATE TABLE #Ocorrencia_Gerar_Excluir (ID_OCORRENCIA INT NOT NULL, COMPETENCIA DATE NOT NULL, MENSAGEM NVARCHAR(400) NULL,
                                            PRIMARY KEY (ID_OCORRENCIA, COMPETENCIA));
    CREATE TABLE #Ocorrencia_Gerar_Resultado (ID_OCORRENCIA INT NULL, DESCRICAO NVARCHAR(80) NULL, TIPO CHAR(1) NULL, COMPETENCIA DATE NULL,
                                              DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL, SITUACAO VARCHAR(10) NULL,
                                              MENSAGEM NVARCHAR(400) NULL, ID_LANCAMENTO BIGINT NULL, ID_LOTE BIGINT NULL);
    CREATE TABLE #Gerado (ID_OCORRENCIA INT, DESCRICAO NVARCHAR(80), TIPO CHAR(1), COMPETENCIA DATE, VALOR DECIMAL(18,2),
                          SITUACAO VARCHAR(10), MENSAGEM NVARCHAR(400), ID_LOTE BIGINT);

    -- 1) Geração
    BEGIN TRY
        SET @Dias   = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_OCORRENCIA_AUTO_DIAS_ANTES'), 5);
        SET @Frente = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_OCORRENCIA_AUTO_MESES_FRENTE'), 1);
        IF @Dias < 0 SET @Dias = 0;
        IF @Frente < 0 SET @Frente = 0;
        IF @Frente > 12 SET @Frente = 12;
        SET @Janela = CASE WHEN @Hoje >= DATEADD(DAY, -@Dias, DATEADD(MONTH, 1, @MesAtual)) THEN 1 ELSE 0 END;
        SET @Ate    = DATEADD(MONTH, CASE WHEN @Frente - 1 + @Janela > 0 THEN @Frente - 1 + @Janela ELSE 0 END, @MesAtual);

        IF @IdSistema IS NULL
            THROW 50002, N'Usuário interno "sistema" não encontrado.', 1;

        SET @EtapaAtual = 'Geração';
        WHILE @Tentativa < 3
        BEGIN
            SET @Tentativa += 1;
            TRUNCATE TABLE #Ocorrencia_Gerar_Resultado;
            SELECT @Sucesso = NULL, @Mensagem = NULL, @Qtd = 0;

            EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @IdSistema, @CompetenciaDe = @MesAtual, @CompetenciaAte = @Ate,
                 @SomenteConferir = 0, @Automatica = 1, @SemResultado = 1, @IgnorarRecusados = 1,
                 @Sucesso = @Sucesso OUTPUT, @Mensagem = @Mensagem OUTPUT, @QtdGerados = @Qtd OUTPUT;

            SET @QtdTotal += ISNULL(@Qtd, 0);
            INSERT INTO #Gerado (ID_OCORRENCIA, DESCRICAO, TIPO, COMPETENCIA, VALOR, SITUACAO, MENSAGEM, ID_LOTE)
            SELECT r.ID_OCORRENCIA, r.DESCRICAO, r.TIPO, r.COMPETENCIA, r.VALOR, r.SITUACAO, r.MENSAGEM, r.ID_LOTE
            FROM #Ocorrencia_Gerar_Resultado r WHERE r.SITUACAO = 'GERADO';

            IF @Sucesso = 1 BREAK;

            -- Recusa na gravação (rara: a prévia passou): tenta de novo sem o item recusado
            IF NOT EXISTS (SELECT 1 FROM #Ocorrencia_Gerar_Resultado r
                           WHERE r.SITUACAO = 'RECUSADO' AND r.ID_OCORRENCIA IS NOT NULL
                             AND NOT EXISTS (SELECT 1 FROM #Ocorrencia_Gerar_Excluir e WHERE e.ID_OCORRENCIA = r.ID_OCORRENCIA AND e.COMPETENCIA = r.COMPETENCIA))
               OR NOT EXISTS (SELECT 1 FROM #Ocorrencia_Gerar_Resultado r WHERE r.SITUACAO <> 'RECUSADO')
                BREAK;

            INSERT INTO #Ocorrencia_Gerar_Excluir (ID_OCORRENCIA, COMPETENCIA, MENSAGEM)
            SELECT DISTINCT r.ID_OCORRENCIA, r.COMPETENCIA, r.MENSAGEM
            FROM #Ocorrencia_Gerar_Resultado r
            WHERE r.SITUACAO = 'RECUSADO' AND r.ID_OCORRENCIA IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM #Ocorrencia_Gerar_Excluir e WHERE e.ID_OCORRENCIA = r.ID_OCORRENCIA AND e.COMPETENCIA = r.COMPETENCIA);
        END;

        -- As recusadas da última tentativa (inclui as excluídas de antemão)
        INSERT INTO #Gerado (ID_OCORRENCIA, DESCRICAO, TIPO, COMPETENCIA, VALOR, SITUACAO, MENSAGEM, ID_LOTE)
        SELECT r.ID_OCORRENCIA, r.DESCRICAO, r.TIPO, r.COMPETENCIA, r.VALOR, r.SITUACAO, r.MENSAGEM, NULL
        FROM #Ocorrencia_Gerar_Resultado r WHERE r.SITUACAO = 'RECUSADO' AND r.ID_OCORRENCIA IS NOT NULL;
        SET @QtdRecusa = @@ROWCOUNT;

        -- Falha técnica (erro registrado, outra geração em andamento...): nada recusado a mostrar e nada gerado
        IF ISNULL(@Sucesso, 0) = 0 AND @QtdRecusa = 0 AND @QtdTotal = 0
            SET @Falhou = 1;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Falhou = 1, @Mensagem = LEFT(ERROR_MESSAGE(), 400);
    END CATCH;

    -- 2) Aviso por e-mail (bloco independente: sai mesmo se a geração falhar)
    BEGIN TRY
        SET @EtapaAtual = 'Aviso';
        IF @QtdTotal > 0 OR @QtdRecusa > 0 OR @Falhou = 1
        BEGIN
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_OCORRENCIA_AUTO_GRUPO'), N''))));
            SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;

            IF @Para = N''
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso da geração automática não enviado: o grupo de e-mail do parâmetro FIN_OCORRENCIA_AUTO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
            ELSE
            BEGIN
                SET @Texto = N'';
                IF @Falhou = 1
                    SET @Texto += N'<p>A geração automática das ocorrências mensais <b>não conseguiu gerar</b>: '
                               + SIS.fn_SIS_Texto_HTML(ISNULL(@Mensagem, N'erro sem mensagem')) + N' O detalhe está em <b>Sistema › Log de erros</b>. '
                               + N'Ela tenta de novo amanhã; se preferir, gere à mão em <b>Financeiro › Ocorrências mensais › Gerar</b>.</p>';

                IF @QtdTotal > 0
                    SET @Texto += N'<p>A geração automática lançou <b>' + CAST(@QtdTotal AS NVARCHAR(10)) + N'</b> conta(s) das ocorrências mensais:</p>'
                               + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Mês</th><th>Lote</th><th>A pagar</th><th>Valor a pagar</th><th>A receber</th><th>Valor a receber</th></tr>'
                               + (SELECT STRING_AGG(CAST(N'<tr><td>' + RIGHT(CONVERT(NVARCHAR(10), x.COMPETENCIA, 103), 7) + N'</td><td>' + CAST(x.ID_LOTE AS NVARCHAR(20))
                                                    + N'</td><td align="right">' + CAST(x.QP AS NVARCHAR(10)) + N'</td><td align="right">' + FORMAT(x.VP, 'N2', 'pt-BR')
                                                    + N'</td><td align="right">' + CAST(x.QR AS NVARCHAR(10)) + N'</td><td align="right">' + FORMAT(x.VR, 'N2', 'pt-BR') + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                                         WITHIN GROUP (ORDER BY x.COMPETENCIA)
                                  FROM (SELECT g.COMPETENCIA, MAX(g.ID_LOTE) AS ID_LOTE,
                                               SUM(CASE WHEN g.TIPO = 'P' THEN 1 ELSE 0 END) AS QP, SUM(CASE WHEN g.TIPO = 'P' THEN g.VALOR ELSE 0 END) AS VP,
                                               SUM(CASE WHEN g.TIPO = 'R' THEN 1 ELSE 0 END) AS QR, SUM(CASE WHEN g.TIPO = 'R' THEN g.VALOR ELSE 0 END) AS VR
                                        FROM #Gerado g WHERE g.SITUACAO = 'GERADO' GROUP BY g.COMPETENCIA) x)
                               + N'</table><p>Para conferir ou desfazer: <b>Financeiro › Ocorrências mensais › Lotes</b>.</p>';

                IF @QtdRecusa > 0
                    SET @Texto += N'<p><b>' + CAST(@QtdRecusa AS NVARCHAR(10)) + N' ocorrência(s) ficaram de fora</b> (recusadas pelas regras do lançamento). '
                               + N'Corrija o motivo e gere à mão em <b>Financeiro › Ocorrências mensais › Gerar</b>; enquanto não for gerada, este aviso se repete a cada dia.</p>'
                               + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Ocorrência</th><th>Tipo</th><th>Mês</th><th>Valor</th><th>Motivo</th></tr>'
                               + (SELECT STRING_AGG(CAST(N'<tr><td>' + SIS.fn_SIS_Texto_HTML(g.DESCRICAO) + N' (nº ' + CAST(g.ID_OCORRENCIA AS NVARCHAR(10)) + N')</td><td>'
                                                    + CASE g.TIPO WHEN 'P' THEN N'A pagar' ELSE N'A receber' END + N'</td><td>' + RIGHT(CONVERT(NVARCHAR(10), g.COMPETENCIA, 103), 7)
                                                    + N'</td><td align="right">' + FORMAT(ISNULL(g.VALOR, 0), 'N2', 'pt-BR') + N'</td><td>' + SIS.fn_SIS_Texto_HTML(g.MENSAGEM) + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                                         WITHIN GROUP (ORDER BY g.COMPETENCIA, g.DESCRICAO)
                                  FROM #Gerado g WHERE g.SITUACAO = 'RECUSADO')
                               + N'</table>';

                SET @Corpo = SIS.fn_SIS_Email_HTML(CASE WHEN @Falhou = 1 OR @QtdRecusa > 0 THEN N'Geração automática das ocorrências mensais precisa de atenção'
                                                        ELSE N'Ocorrências mensais geradas' END,
                                                   CASE WHEN @Falhou = 1 OR @QtdRecusa > 0 THEN 'ALERTA' ELSE 'INFO' END,
                                                   @Texto, @NomeProc, @Grupo, 0);
                SET @Assunto = LEFT(@Sistema + CASE WHEN @Falhou = 1 OR @QtdRecusa > 0 THEN N' - Geração automática das ocorrências mensais precisa de atenção'
                                                    ELSE N' - Ocorrências mensais geradas (' + CAST(@QtdTotal AS NVARCHAR(10)) + N')' END, 400);
                SET @Chave = N'OCORRENCIA_AUTO_' + CONVERT(NVARCHAR(8), @Hoje, 112)
                           + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;

                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'OCORRENCIA_AUTOMATICA',
                     @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
            END;
        END;
    END TRY
    BEGIN CATCH
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Falhou = 1;
    END CATCH;

    DROP TABLE IF EXISTS #Ocorrencia_Gerar_Excluir;
    DROP TABLE IF EXISTS #Ocorrencia_Gerar_Resultado;
    DROP TABLE IF EXISTS #Gerado;

    IF @Falhou = 1
        THROW 50002, N'Geração automática das ocorrências mensais terminou com falha (ver o log de erros).', 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros do financeiro em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Trava de datas (aprovada em 18/11/2026) e proteções contra
                erro de digitação nos lançamentos (P17, aprovado em 25/11/2026).
                Regras FIN_REGRA_*: AVISO (pede confirmação, que fica
                registrada), BLOQUEIO (não deixa gravar) ou NAO (desligada).
                Só insere o que falta (regra 39): nunca sobrescreve o valor
                que a CMJ já alterou. NIVEL_MINIMO e OPCOES são da instalação
                e são acertados sempre. Os parâmetros de uso têm NIVEL_MINIMO
                1 (os dois administradores alteram em "Parâmetros de uso").
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (25/11/2026) - Etapa 04f2a: parâmetros da lista (dias "a vencer",
                        situação e visão ao abrir, canceladas em "todas").
    v1.2 (26/11/2026) - Etapa 04f2c (P27): regras das pendências automáticas
                        FIN_PEND_* (todas só para lançamentos em aberto;
                        data de corte e valor do anexo alteráveis pela
                        administradora, pedido do Celso em 26/11/2026).
    v1.3 (26/11/2026) - Etapa 04g: baixa (juros, multa, carência, cálculo
                        no a pagar, limite de desconto) e fechamento de caixa
                        (tipos de conta, aviso na transferência entre
                        empresas). Aprovado pelo Celso em 26/11/2026.
    v1.4 (27/11/2026) - Etapa 04g2: BANCO_EXTRATO_MAX_DIAS (período máximo do
                        extrato) e FIN_CAIXA_FECHAMENTO_ATRASO_DIAS (dias sem
                        fechar o caixa até a conta aparecer como atrasada).
    v1.5 (27/11/2026) - Etapa 04g3: FIN_BAIXA_FORMA_PADRAO (forma de pagamento
                        que a janela de baixa já traz escolhida). Aprovado
                        pelo Celso em 27/11/2026.
    v1.6 (30/11/2026) - Etapa 04i1 (conciliação pelo OFX, aprovada pelo
                        Celso em 30/11/2026): BANCO_OFX_TAMANHO_MAX_KB,
                        BANCO_CONCILIA_DIAS_TOLERANCIA,
                        BANCO_CONCILIA_AUTOMATICA e
                        BANCO_CONCILIA_ATRASO_DIAS (aviso de conta sem
                        conciliar, sugestão 3 aprovada).
    v1.7 (02/12/2026) - Etapa 04i4 (lançar pela linha e regras, aprovado pelo
                        Celso em 02/12/2026): BANCO_LIQUIDACAO_TEXTOS (aviso
                        de liquidação de cobrança ao lançar pela linha) e
                        BANCO_REGRA_LANCAR_AUTOMATICO (regras marcadas lançam
                        sozinhas; nasce N).
    v1.8 (05/12/2026) - P01 (feriados e dias úteis, aprovado pelo Celso em
                        05/12/2026): FIN_VENC_NAO_UTIL_PAGAR e
                        FIN_VENC_NAO_UTIL_RECEBER (vencimento em dia sem
                        expediente bancário vai para o próximo dia útil).
    v1.9 (06/12/2026) - P02e1 (geração automática das ocorrências mensais,
                        decisões do Celso de 06/12/2026):
                        FIN_OCORRENCIA_AUTO_ATIVA (nasce N), _DIAS_ANTES (5),
                        _MESES_FRENTE (1) e _GRUPO (SISTEMA_AVISO).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;

SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('FIN_TRAVA_DATAS_ATIVA' AS VARCHAR(60)), CAST(N'S' AS NVARCHAR(4000)), CAST('SN' AS VARCHAR(10)),
         CAST(N'Liga a trava de datas dos lançamentos (datas muito antigas ou futuras são recusadas; quem tem a permissão "Lançar fora da trava de datas" grava informando o motivo).' AS NVARCHAR(400)),
         CAST(1 AS TINYINT), CAST(N'' AS NVARCHAR(200))),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', N'5', 'INTEIRO',
         N'Data anterior ao 1º dia do mês atual é recusada, menos até este dia do mês, quando o mês anterior ainda é aceito.', 1, N''),
        ('FIN_EMISSAO_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de emissão do documento pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_BAIXA_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de pagamento, recebimento, transferência ou movimento bancário pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_VENCIMENTO_ANOS_FUTURO', N'35', 'INTEIRO',
         N'Até quantos anos à frente um vencimento pode ser lançado.', 1, N''),
        ('FIN_DATA_AVISO_DIAS', N'3', 'INTEIRO',
         N'Data de emissão (ou vencimento no passado) a mais destes dias de hoje, mesmo dentro do permitido: a tela pede para confirmar a data.', 1, N''),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', N'BLOQUEIO', 'TEXTO',
         N'Mesmo parceiro e mesmo número de documento já lançado (no mesmo tipo, a pagar ou a receber). Vale para documento com número.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_DUPLIC_VALOR', N'AVISO', 'TEXTO',
         N'Possível duplicidade: mesmo parceiro, mesmo valor de parcela e vencimento próximo (dias em FIN_DUPLIC_VALOR_DIAS).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_DUPLIC_VALOR_DIAS', N'5', 'INTEIRO',
         N'Diferença de dias no vencimento para considerar possível duplicidade.', 1, N''),
        ('FIN_REGRA_VALOR_FORA_PADRAO', N'AVISO', 'TEXTO',
         N'Valor fora do padrão: maior que FIN_VALOR_FORA_PADRAO_VEZES vezes a média dos lançamentos do mesmo parceiro e conta do plano.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_VALOR_FORA_PADRAO_VEZES', N'3', 'DECIMAL',
         N'Quantas vezes acima da média o valor precisa estar para o aviso de valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', N'3', 'INTEIRO',
         N'Quantos lançamentos anteriores (mesmo parceiro e conta) são necessários para calcular a média do valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MESES', N'12', 'INTEIRO',
         N'Quantos meses para trás entram na média do valor fora do padrão.', 1, N''),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', N'AVISO', 'TEXTO',
         N'Vencimento de alguma parcela antes da data de emissão do documento.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', N'AVISO', 'TEXTO',
         N'Mês de competência distante do mês de emissão (mais que FIN_COMPETENCIA_MESES meses).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_COMPETENCIA_MESES', N'3', 'INTEIRO',
         N'Diferença máxima, em meses, entre a competência e a emissão antes do aviso.', 1, N''),
        ('FIN_REGRA_TIPO_PARCEIRO', N'AVISO', 'TEXTO',
         N'Parceiro sem o tipo Fornecedor (contas a pagar) ou Cliente (contas a receber); o aviso oferece marcar o tipo.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_TIPO_CONTA', N'AVISO', 'TEXTO',
         N'Conta do plano de receita usada em contas a pagar, ou de despesa em contas a receber.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_LISTA_POR_PAGINA', N'100', 'INTEIRO',
         N'Quantas linhas por página nas listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_DIAS_A_VENCER', N'7', 'INTEIRO',
         N'Quantos dias à frente contam como "a vencer" no contador e no filtro das listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_SITUACAO_INICIAL', N'EM_ABERTO', 'TEXTO',
         N'Situação já escolhida ao abrir as listas de contas a pagar e a receber (TODAS = sem filtro).', 1, N'EM_ABERTO;VENCIDA;HOJE;A_VENCER;TODAS'),
        ('FIN_LISTA_VISAO_INICIAL', N'PARCELA', 'TEXTO',
         N'Visão ao abrir as listas: PARCELA (uma linha por vencimento) ou LANCAMENTO (uma linha por lançamento).', 1, N'PARCELA;LANCAMENTO'),
        ('FIN_LISTA_OCULTA_CANCELADAS', N'S', 'SN',
         N'S = a situação "Todas" não mostra as parcelas canceladas (aparecem só escolhendo "Cancelada").', 1, N''),
        ('FIN_PEND_SEM_CENTRO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem centro de custo.', 1, N''),
        ('FIN_PEND_SEM_PLANO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem conta do plano de contas.', 1, N''),
        ('FIN_PEND_SEM_DOCUMENTO', N'P', 'TEXTO',
         N'Pendência automática: lançamento em aberto sem número de documento. P = só contas a pagar, R = só a receber, A = ambos, N = desligada.', 1, N'P;R;A;N'),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', N'1000.00', 'DECIMAL',
         N'Pendência automática: conta a pagar em aberto com valor total acima deste, sem nenhum anexo (nota, boleto, contrato). 0 = desligada.', 1, N''),
        ('FIN_PEND_RECEBER_NAO_APTO', N'S', 'SN',
         N'Pendência automática: conta a receber em aberto de parceiro com o cadastro não apto para cobrança (falta CPF/CNPJ, endereço completo ou e-mail de cobrança).', 1, N''),
        ('FIN_PEND_VENCIDA_DIAS', N'30', 'INTEIRO',
         N'Pendência automática: parcela em aberto vencida há mais destes dias. 0 = desligada.', 1, N''),
        ('FIN_PEND_A_PARTIR_DE', N'2022-01-01', 'DATA',
         N'As pendências automáticas só olham os lançamentos em aberto com emissão a partir desta data. 01/01/2022 (início dos dados migrados) = todos.', 1, N''),
        ('FIN_BAIXA_MULTA_PERC', N'2.00', 'DECIMAL',
         N'Baixa com atraso: multa sugerida, em % do saldo da parcela (uma vez). 0 = sem multa.', 1, N''),
        ('FIN_BAIXA_JUROS_MES_PERC', N'1.00', 'DECIMAL',
         N'Baixa com atraso: juros sugeridos, em % ao mês, proporcionais aos dias de atraso (pro rata). 0 = sem juros.', 1, N''),
        ('FIN_BAIXA_CARENCIA_DIAS', N'0', 'INTEIRO',
         N'Baixa: dias depois do vencimento sem multa nem juros. Passou da carência, conta desde o vencimento.', 1, N''),
        ('FIN_BAIXA_CALCULA_PAGAR', N'N', 'SN',
         N'Calcular juros e multa também nas contas a pagar (N = o valor informado pelo fornecedor é digitado).', 1, N''),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', N'5.00', 'DECIMAL',
         N'Desconto máximo na baixa a receber, em % do saldo da parcela. Acima disso, só com a ação "Desconto acima do limite" e motivo. 0 = sem limite.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', N'CAIXA', 'TEXTO',
         N'Tipos de conta que usam o fechamento de caixa, separados por vírgula (CAIXA, CORRENTE, POUPANCA, APLICACAO, PERMUTA). Vazio = nenhum.', 1, N''),
        ('FIN_TRANSF_ENTRE_EMPRESAS', N'AVISO', 'TEXTO',
         N'Transferência entre contas de empresas diferentes do grupo: AVISO (pede confirmação), BLOQUEIO (não deixa) ou NAO (sem aviso).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
        ('BANCO_OFX_TAMANHO_MAX_KB', N'5120', 'INTEIRO',
         N'Conciliação: tamanho máximo de cada arquivo OFX importado, em KB.', 1, N''),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', N'3', 'INTEIRO',
         N'Conciliação: diferença máxima de dias entre a data do extrato e a do movimento do sistema para formar um par (mesmo valor).', 1, N''),
        ('BANCO_CONCILIA_AUTOMATICA', N'S', 'SN',
         N'Conciliação: conciliar sozinho na importação quando houver um único par possível (N = tudo vira sugestão para o usuário confirmar).', 1, N''),
        ('BANCO_CONCILIA_ATRASO_DIAS', N'7', 'INTEIRO',
         N'Conciliação: dias com movimento sem conciliar até a conta aparecer como "conciliação atrasada" na tela de saldos. 0 = não avisa.', 1, N''),
        ('BANCO_LIQUIDACAO_TEXTOS', N'LIQ.COBRANCA,RECEB. COB', 'TEXTO',
         N'Conciliação: trechos do histórico do extrato (separados por vírgula) que indicam liquidação de cobrança (crédito agrupado das parcelas). Ao lançar uma linha assim, o sistema avisa para usar "Procurar outros movimentos" e não duplicar a receita.', 1, N''),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', N'N', 'SN',
         N'Conciliação: S = as regras de classificação marcadas "lançar sozinho" criam o lançamento já baixado e conciliado na importação (só quando não há aviso). N = as regras só sugerem.', 1, N''),
        ('FIN_VENC_NAO_UTIL_PAGAR', N'PROXIMO', 'TEXTO',
         N'Contas a pagar: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_VENC_NAO_UTIL_RECEBER', N'PROXIMO', 'TEXTO',
         N'Contas a receber: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_OCORRENCIA_AUTO_ATIVA', N'N', 'SN',
         N'Ocorrências mensais: S = a rotina diária "Ocorrências mensais: gerar" lança sozinha as ocorrências marcadas "geração automática". Nasce N: ligue na virada do Access, para não lançar em dobro.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', N'5', 'INTEIRO',
         N'Ocorrências mensais: quantos dias antes da virada do mês a geração automática já lança o(s) mês(es) seguinte(s).', 1, N''),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', N'1', 'INTEIRO',
         N'Ocorrências mensais: quantos meses à frente a geração automática lança (1 = só o mês seguinte; máximo 12). Os meses mais distantes aparecem na agenda como previsão.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Ocorrências mensais: grupo de e-mail que recebe o resumo da geração automática e o alerta das ocorrências recusadas (Sistema › E-mails › Grupos de e-mail).', 1, N'')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Rotina.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Rotina]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Rotinas automáticas da base SIS. Só insere o que falta
                (regra 39): agenda já mudada pela tela não é desfeita.
                Cada etapa seguinte acrescenta aqui as rotinas do seu módulo
                (ex.: avisos de vencimento, retorno do banco), com a
                procedure sem parâmetros que a rotina chama.
                A próxima execução é calculada na inclusão.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d): limpeza do log passo a passo e
                        liberação de e-mails presos.
    v1.1 (22/11/2026) - Etapa 04b (P20): LIXEIRA_LIMPEZA (limpeza e aviso da
                        lixeira, todo dia às 06:40).
    v1.2 (05/12/2026) - P01b: CALENDARIO_ESTENDER (todo dia 1º às 05:20: estende
                        o calendário de dias úteis e avisa se ficar curto).
    v1.3 (06/12/2026) - P02e1: OCORRENCIA_GERAR (todo dia às 05:40: geração
                        automática das ocorrências mensais; só age com
                        FIN_OCORRENCIA_AUTO_ATIVA = S).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Rotina (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, ID_MODULO, FREQUENCIA, INTERVALO_MINUTOS, HORARIO, DIAS_SEMANA, DIA_MES,
                        TEMPO_LIMITE_MINUTOS, ATIVA, PROXIMA_EXECUCAO, USUARIO_CRIACAO)
SELECT v.CODIGO, v.NOME, v.DESCRICAO, v.PROCEDIMENTO, m.ID_MODULO, v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES,
       v.LIMITE, 1, SIS.fn_SIS_Rotina_Proxima(v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES, SYSDATETIME()), N'instalacao'
FROM (VALUES
        (CAST('LOG_LIMPEZA' AS VARCHAR(40)), CAST(N'Limpeza do log passo a passo' AS NVARCHAR(80)),
         CAST(N'Apaga o log passo a passo das rotinas mais antigo que o parâmetro LOG_PASSO_DIAS_RETENCAO. O log de erros não é apagado.' AS NVARCHAR(400)),
         CAST(N'SIS.SIS_Log_Limpar_Processar' AS NVARCHAR(256)), CAST('SIS' AS VARCHAR(10)), CAST('DIARIA' AS VARCHAR(10)),
         CAST(0 AS INT), CAST('03:10' AS TIME(0)), CAST('' AS VARCHAR(20)), CAST(0 AS TINYINT), CAST(60 AS INT)),
        ('EMAIL_PRESOS', N'Liberar e-mails presos',
         N'Devolve para a fila os e-mails que ficaram "processando" (o serviço parou no meio do envio), conforme o parâmetro EMAIL_MINUTOS_PRESO.',
         N'SIS.SIS_Email_Presos_Liberar', 'SIS', 'MINUTOS', 10, '00:00', '', 0, 10),
        ('LIXEIRA_LIMPEZA', N'Lixeira: limpeza e aviso',
         N'Apaga de vez o que passou do prazo da lixeira (LIXEIRA_DIAS_GUARDA ou o prazo da tela) e avisa por e-mail o que será apagado nos próximos LIXEIRA_AVISO_DIAS dia(s).',
         N'SIS.SIS_Lixeira_Processar', 'SIS', 'DIARIA', 0, '06:40', '', 0, 30),
        ('CALENDARIO_ESTENDER', N'Calendário: estender',
         N'Refaz o calendário de dias úteis (anda sozinho um ano a cada virada de ano) e avisa por e-mail (CALENDARIO_AVISO_GRUPO) se falhar ou se ficar com menos de CALENDARIO_AVISO_ANOS anos à frente.',
         N'SIS.SIS_Calendario_Processar', 'SIS', 'MENSAL', 0, '05:20', '', 1, 10),
        ('OCORRENCIA_GERAR', N'Ocorrências mensais: gerar',
         N'Lança sozinha as ocorrências mensais marcadas "geração automática" (FIN_OCORRENCIA_AUTO_DIAS_ANTES dias antes da virada, FIN_OCORRENCIA_AUTO_MESES_FRENTE mês à frente) e avisa por e-mail (FIN_OCORRENCIA_AUTO_GRUPO). Só age com FIN_OCORRENCIA_AUTO_ATIVA = S.',
         N'FIN.FIN_Ocorrencia_Automatica_Processar', 'FIN', 'DIARIA', 0, '05:40', '', 0, 30)
     ) v (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, MODULO, FREQUENCIA, INTERVALO, HORARIO, DIAS, DIA_MES, LIMITE)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Rotina r WHERE r.CODIGO = v.CODIGO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Email_Tipo_Dica]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026
  Descrição   : Dicas de configuração dos tipos de e-mail que o sistema manda
                (aparecem nos e-mails do ambiente de teste). Só insere o que
                falta (PADRAO_SQL regra 39). Tipo de e-mail novo: acrescentar
                aqui a linha dele.

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28b2): todos (*), ALERTA, ALERTA_EMAIL,
                        NOTA_VERSAO, LIXEIRA_AVISO, COMUNICADO e COMUNICADO_PREVIA.
    v1.1 (05/12/2026) - P01b: CALENDARIO_AVISO.
    v1.2 (06/12/2026) - P02e1: OCORRENCIA_AUTOMATICA.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Email_Tipo_Dica (TIPO, NOME, DICAS)
SELECT v.TIPO, v.NOME, v.DICAS
FROM (VALUES
        ('*', N'Todos os e-mails',
         N'Nome do sistema no remetente e nos textos: parâmetro SISTEMA_NOME (Sistema › Configuração › Parâmetros).|Logomarca e cores do e-mail: parâmetros EMPRESA_LOGO_EMAIL, EMPRESA_COR_PRINCIPAL e EMAIL_COR_ALERTA.|CNPJ no rodapé dos e-mails a clientes e terceiros: parâmetro EMAIL_RODAPE_CNPJ.|Ver tudo o que o sistema mandou, reenviar ou cancelar: Sistema › E-mails › E-mails enviados.'),
        ('ALERTA', N'Alerta técnico (backup, atualização, restauração)',
         N'Quem recebe: o endereço do parâmetro EMAIL_ADMIN_ALERTA.|Quando o atraso do backup vira alerta: parâmetros BACKUP_HORAS_ALERTA_COMPLETO, BACKUP_HORAS_ALERTA_LOG e BACKUP_DIAS_ALERTA_TESTE.|Situação dos backups e restauração: Sistema › Backups.'),
        ('ALERTA_EMAIL', N'Aviso de e-mail que não saiu',
         N'Quem recebe: o endereço do parâmetro EMAIL_ADMIN_ALERTA.|Reenviar ou cancelar o e-mail com problema: Sistema › E-mails › E-mails enviados.'),
        ('NOTA_VERSAO', N'Nota de versão nova instalada',
         N'Quem recebe: o grupo de e-mail do parâmetro VERSAO_AVISO_GRUPO (Sistema › E-mails › Grupos de e-mail).|Ligar ou desligar este e-mail: parâmetro VERSAO_AVISO_EMAIL_ATIVO.|Janela "O que há de novo" nas telas: parâmetros NOVIDADES_AVISO_ATIVO e NOVIDADES_VERSOES_MAX. Todas as notas: Sistema › Versões.'),
        ('LIXEIRA_AVISO', N'Aviso do que vai ser apagado da lixeira',
         N'Quem recebe: o grupo de e-mail do parâmetro LIXEIRA_AVISO_GRUPO (Sistema › E-mails › Grupos de e-mail).|Com quantos dias de antecedência avisa: parâmetro LIXEIRA_AVISO_DIAS.|Quanto tempo fica guardado: parâmetro LIXEIRA_DIAS_GUARDA ou o prazo de cada tela (Sistema › Lixeira › aba Prazos).'),
        ('COMUNICADO', N'Comunicado (boletim)',
         N'Quem recebe: os grupos de e-mail do comunicado (Sistema › E-mails › Grupos de e-mail).|Conta de envio: a Externa, quando existir o e-mail do domínio da empresa; até lá sai pela conta interna.'),
        ('COMUNICADO_PREVIA', N'Prévia de comunicado para aprovar',
         N'Quem recebe a prévia: o grupo de aprovação do comunicado (Sistema › E-mails › Grupos de e-mail).|O comunicado só sai para os destinatários depois de aprovado.'),
        ('CALENDARIO_AVISO', N'Aviso do calendário de dias úteis',
         N'Quem recebe: o grupo de e-mail do parâmetro CALENDARIO_AVISO_GRUPO (fábrica: SISTEMA_AVISO; Sistema › E-mails › Grupos de e-mail).|Quando avisa: falha da rotina "Calendário: estender" ou calendário pronto com menos anos à frente que o parâmetro CALENDARIO_AVISO_ANOS.|Situação e botão Refazer calendário: Cadastros › Feriados.'),
        ('OCORRENCIA_AUTOMATICA', N'Geração automática das ocorrências mensais',
         N'Quem recebe: o grupo de e-mail do parâmetro FIN_OCORRENCIA_AUTO_GRUPO (fábrica: SISTEMA_AVISO).|Quando avisa: no dia em que a rotina "Ocorrências mensais: gerar" lança algo (resumo) ou deixa ocorrências de fora (ALERTA, repete a cada dia até serem geradas).|Liga e desliga: parâmetro FIN_OCORRENCIA_AUTO_ATIVA; lotes gerados em Financeiro › Ocorrências mensais › Lotes.')
     ) v (TIPO, NOME, DICAS)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Email_Tipo_Dica d WHERE d.TIPO = v.TIPO);
GO

PRINT N'Pacote p02e1 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
