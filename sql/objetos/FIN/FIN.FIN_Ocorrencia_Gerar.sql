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
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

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
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Item;
        END;
    END CATCH;
END;
GO
