/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Lança de uma vez as linhas pendentes do extrato que têm regra
                de classificação (etapa 04i4b, aprovado em 02/12/2026), cada
                uma pela BANCO_Conciliacao_Lancar (mesmas regras do lançamento
                e da baixa; cada linha é tudo-ou-nada: as outras seguem).
                Dois usos:
                  - "Lançar as selecionadas" (@Linhas = IDs separados por
                    vírgula; NULL = todas as pendentes da conta com regra);
                  - lançamento automático depois da importação
                    (@SoAutomaticas = 1): só com o parâmetro
                    BANCO_REGRA_LANCAR_AUTOMATICO = S e só regras marcadas
                    "lançar sozinho"; ficam de fora as linhas com par possível
                    no sistema (também vários recebimentos que somam a linha)
                    e as que parecem liquidação de cobrança.
                Linha com aviso ou motivo a confirmar não é lançada em lote
                (fica PENDENTE para lançar uma a uma, com a confirmação).
                @SomenteConferir = 1: prévia de cada linha, nada gravado.
                Laço por linha (exceção à regra 6: cada linha passa por todas
                as regras do FIN; volume pequeno, dezenas por mês).
                Quem chama de dentro de outra rotina ou de um teste usa
                @SemResultado = 1 e as saídas (a Lancar usa INSERT ... EXEC).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD (linhas com regra),
                QTD_OK (lançadas, ou prontas na prévia), QTD_PENDENTES,
                QTD_RECUSADAS, LINHAS (JSON: idLinha, data, valor, historico,
                idRegra, regra, resultado OK/PENDENTE/RECUSADA, mensagem,
                idLancamento).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (19/12/2026) - R09 (M8b): linha com regra do tipo transferência vai
                        pela BANCO_Conciliacao_Transferir (a outra conta é a
                        da regra; soma um uso na regra ao gravar).
    v1.3 (23/12/2026) - B4d2b (boleto): o lançamento automático deixa de fora a
                        linha que é a soma de vários recebimentos
                        (fn_BANCO_Conciliacao_Conjuntos), para não duplicar a receita.
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
    @IdUsuario         INT,
    @IdConta           INT,
    @Linhas            NVARCHAR(MAX)  = NULL,
    @SoAutomaticas     BIT            = 0,
    @SomenteConferir   BIT            = 1,
    @SemResultado      BIT            = 0,
    @QtdSaida          INT            = NULL OUTPUT,
    @QtdOkSaida        INT            = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Regras_Aplicar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Ordem       INT = 0;
    DECLARE @IdLinha     BIGINT;
    DECLARE @Suc BIT, @Pen BIT, @Msg NVARCHAR(400), @IdLanc BIGINT, @IdRg INT, @ContaTransf INT, @IdTr BIGINT;
    DECLARE @Qtd INT = 0, @QtdOk INT = 0, @QtdPen INT = 0, @QtdRec INT = 0;

    DECLARE @De DATE, @Ate DATE;
    DECLARE @Conj TABLE (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);

    DROP TABLE IF EXISTS #RaLinha;
    CREATE TABLE #RaLinha (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL, ID_REGRA INT NOT NULL,
                           RESULTADO VARCHAR(10) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), ID_LANCAMENTO BIGINT NULL);

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta)
            SET @Mensagem = N'Conta não encontrada.';
        IF @Mensagem = N'' AND @SoAutomaticas = 1 AND ISNULL(SIS.fn_SIS_Parametro('BANCO_REGRA_LANCAR_AUTOMATICO'), N'N') <> N'S'
        BEGIN
            SET @Sucesso = 1;
            SET @Mensagem = N'Lançamento automático pelas regras desligado (parâmetro BANCO_REGRA_LANCAR_AUTOMATICO).';
        END;
        IF @Mensagem <> N''
            GOTO Fim;

        IF @SoAutomaticas = 1
        BEGIN
            SELECT @De = MIN(l.DT_LANCAMENTO), @Ate = MAX(l.DT_LANCAMENTO) FROM BANCO.Extrato_Linha l WHERE l.ID_CONTA = @IdConta AND l.SITUACAO = 'PENDENTE';
            IF @De IS NOT NULL
                INSERT INTO @Conj (ID_EXTRATO_LINHA)
                SELECT DISTINCT j.ID_EXTRATO_LINHA FROM BANCO.fn_BANCO_Conciliacao_Conjuntos(@IdConta, @De, @Ate, @Tolerancia) j;
        END;

        INSERT INTO #RaLinha (ID_EXTRATO_LINHA, ID_REGRA)
        SELECT l.ID_EXTRATO_LINHA, g.ID_REGRA
        FROM BANCO.Extrato_Linha l
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) g
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        WHERE l.ID_CONTA = @IdConta AND l.SITUACAO = 'PENDENTE'
          AND (c.DT_SALDO_INICIAL IS NULL OR l.DT_LANCAMENTO >= c.DT_SALDO_INICIAL)
          AND (@Linhas IS NULL OR l.ID_EXTRATO_LINHA IN (SELECT TRY_CONVERT(BIGINT, LTRIM(RTRIM(x.value))) FROM STRING_SPLIT(@Linhas, N',') x))
          AND (@SoAutomaticas = 0
               OR (g.LANCAR_AUTOMATICO = 1 AND s.LIQUIDACAO = 0
                   AND NOT EXISTS (SELECT 1 FROM @Conj j WHERE j.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)
                   AND NOT EXISTS (SELECT 1 FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) k WHERE k.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
        ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA;
        SET @Qtd = @@ROWCOUNT;

        SET @EtapaAtual = CASE WHEN @SomenteConferir = 1 THEN 'Prévia' ELSE 'Lançamento' END;
        WHILE 1 = 1
        BEGIN
            SELECT TOP 1 @Ordem = r.ORDEM, @IdLinha = r.ID_EXTRATO_LINHA, @IdRg = r.ID_REGRA FROM #RaLinha r WHERE r.ORDEM > @Ordem ORDER BY r.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;
            SELECT @Suc = NULL, @Pen = NULL, @Msg = NULL, @IdLanc = NULL, @IdTr = NULL;
            SET @ContaTransf = (SELECT g.ID_CONTA_TRANSFERENCIA FROM BANCO.Regra_Classificacao g WHERE g.ID_REGRA = @IdRg);
            IF @ContaTransf IS NOT NULL
            BEGIN
                EXEC BANCO.BANCO_Conciliacao_Transferir @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @IdOutraConta = @ContaTransf,
                     @SomenteConferir = @SomenteConferir, @SemResultado = 1,
                     @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdTransferenciaSaida = @IdTr OUTPUT;
                IF @SomenteConferir = 0 AND ISNULL(@Suc, 0) = 1 AND ISNULL(@Pen, 0) = 0
                    UPDATE BANCO.Regra_Classificacao SET QTD_USOS = QTD_USOS + 1, DT_ULTIMO_USO = SYSDATETIME() WHERE ID_REGRA = @IdRg;
            END
            ELSE
            EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @LembrarRegra = 1,
                 @SomenteConferir = @SomenteConferir, @SemResultado = 1,
                 @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdLancamentoSaida = @IdLanc OUTPUT;
            UPDATE #RaLinha
               SET RESULTADO = CASE WHEN ISNULL(@Pen, 0) = 1 THEN 'PENDENTE' WHEN ISNULL(@Suc, 0) = 1 THEN 'OK' ELSE 'RECUSADA' END,
                   MENSAGEM = ISNULL(@Msg, N''), ID_LANCAMENTO = @IdLanc
            WHERE ORDEM = @Ordem;
        END;

        SELECT @QtdOk = SUM(CASE WHEN RESULTADO = 'OK' THEN 1 ELSE 0 END), @QtdPen = SUM(CASE WHEN RESULTADO = 'PENDENTE' THEN 1 ELSE 0 END),
               @QtdRec = SUM(CASE WHEN RESULTADO = 'RECUSADA' THEN 1 ELSE 0 END)
        FROM #RaLinha;
        SELECT @QtdOk = ISNULL(@QtdOk, 0), @QtdPen = ISNULL(@QtdPen, 0), @QtdRec = ISNULL(@QtdRec, 0);

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @Qtd = 0 THEN N'Nenhuma linha pendente com regra para lançar.'
                             WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) prontas para lançar.'
                             ELSE CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) lançadas e conciliadas.' END
                        + CASE WHEN @QtdPen > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdPen) + N' pedem confirmação: lance uma a uma.' ELSE N'' END
                        + CASE WHEN @QtdRec > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdRec) + N' recusadas (veja o motivo).' ELSE N'' END;

Fim:
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, @QtdOk AS QTD_OK, @QtdPen AS QTD_PENDENTES,
               @QtdRec AS QTD_RECUSADAS,
               CAST(ISNULL((SELECT r.ID_EXTRATO_LINHA AS idLinha, CONVERT(VARCHAR(10), l.DT_LANCAMENTO, 23) AS data, l.VALOR AS valor,
                                   l.HISTORICO AS historico, r.ID_REGRA AS idRegra,
                                   CASE WHEN g.ID_CONTA_TRANSFERENCIA IS NOT NULL THEN N'Transferência · ' + ISNULL(ct.DESCRICAO, N'')
                                        ELSE ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) + N' · ', N'') + pc.DESCRICAO + N' · ' + cc.DESCRICAO END AS regra,
                                   r.RESULTADO AS resultado, r.MENSAGEM AS mensagem, r.ID_LANCAMENTO AS idLancamento
                            FROM #RaLinha r
                            INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = r.ID_EXTRATO_LINHA
                            INNER JOIN BANCO.Regra_Classificacao g ON g.ID_REGRA = r.ID_REGRA
                            LEFT  JOIN CAD.Pessoa pe ON pe.ID_PESSOA = g.ID_PESSOA
                            LEFT  JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
                            LEFT  JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
                            LEFT  JOIN BANCO.Conta ct ON ct.ID_CONTA = g.ID_CONTA_TRANSFERENCIA
                            ORDER BY r.ORDEM
                            FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS LINHAS;

        DROP TABLE IF EXISTS #RaLinha;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #RaLinha;
        END;
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar pelas regras. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD, @QtdOk AS QTD_OK, 0 AS QTD_PENDENTES, 0 AS QTD_RECUSADAS, CAST(N'[]' AS NVARCHAR(MAX)) AS LINHAS;
    END CATCH;
END;
GO
