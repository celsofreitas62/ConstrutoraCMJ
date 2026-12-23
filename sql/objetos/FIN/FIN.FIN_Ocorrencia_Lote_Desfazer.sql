/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Lote_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Desfaz um lote do mês das ocorrências mensais (P02b): cancela
                (FIN.FIN_Lancamento_Cancelar, com o motivo) os lançamentos do
                lote que ainda não têm pagamento/recebimento; os que já têm
                ficam (e continuam valendo). Os meses desfeitos voltam a poder
                ser gerados. Lote sem nenhum lançamento valendo fica CANCELADO.
                @SomenteConferir = 1: só diz quantos sairiam e quantos ficam.
                Tudo-ou-nada (regra 16). Permissão: GERAR em FIN_OCORRENCIA e
                CANCELAR em Contas a pagar/receber (conferido no cancelamento).
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_DESFAZER, QTD_FICAM.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b).
    v1.1 (23/12/2026) - B5c2 (regra 7): na prévia e no fim, avisa quantos dos
                        lançamentos têm boleto feito no site do Sicredi.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Lote_Desfazer]
    @IdUsuario        INT,
    @IdLote           BIGINT,
    @Motivo           NVARCHAR(400) = N'',
    @SomenteConferir  BIT           = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Lote_Desfazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @QtdSai INT = 0, @QtdFica INT = 0, @i INT = 1, @IdLanc BIGINT, @Falha NVARCHAR(400), @QtdSite INT = 0, @AvisoSite NVARCHAR(200) = N'';
    DECLARE @Sai TABLE (ORDEM INT IDENTITY(1,1), ID_OCORRENCIA_GERACAO BIGINT, ID_LANCAMENTO BIGINT, CANCELADO BIT);
    DECLARE @R TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'GERAR') = 0
            SET @Recusa = N'Você não tem permissão para desfazer a geração das ocorrências mensais.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM SIS.Lote lt WHERE lt.ID_LOTE = @IdLote AND lt.ORIGEM = 'RECORRENTE')
            SET @Recusa = N'Lote das ocorrências mensais não encontrado.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM SIS.Lote lt WHERE lt.ID_LOTE = @IdLote AND lt.SITUACAO = 'CANCELADO')
            SET @Recusa = N'Este lote já foi desfeito.';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo para desfazer o lote (pelo menos 5 letras).';
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_DESFAZER, 0 AS QTD_FICAM;
            RETURN;
        END;

        INSERT INTO @Sai (ID_OCORRENCIA_GERACAO, ID_LANCAMENTO, CANCELADO)
        SELECT g.ID_OCORRENCIA_GERACAO, g.ID_LANCAMENTO, CAST(CASE WHEN l.SITUACAO = 'CANCELADO' THEN 1 ELSE 0 END AS BIT)
        FROM FIN.Ocorrencia_Geracao g
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO
        WHERE g.ID_LOTE = @IdLote AND g.SITUACAO = 'ATIVA'
          AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p CROSS APPLY FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) b WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO)
        ORDER BY g.ID_OCORRENCIA_GERACAO;
        SET @QtdSai = @@ROWCOUNT;
        SELECT @QtdFica = COUNT(*) FROM FIN.Ocorrencia_Geracao g WHERE g.ID_LOTE = @IdLote AND g.SITUACAO = 'ATIVA';
        SET @QtdFica = @QtdFica - @QtdSai;
        SELECT @QtdSite = COUNT(*) FROM @Sai s CROSS APPLY COBR.fn_COBR_Lancamento_Boletos_Site(s.ID_LANCAMENTO) b WHERE s.CANCELADO = 0 AND b.QTD > 0;
        IF @QtdSite > 0
            SET @AvisoSite = N' Atenção: ' + CAST(@QtdSite AS NVARCHAR(10)) + N' com boleto feito no site do Sicredi, que continua valendo. Cancele também no site do banco.';

        IF @SomenteConferir = 1 OR @QtdSai = 0
        BEGIN
            SELECT CAST(CASE WHEN @QtdSai > 0 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @QtdSai = 0 THEN N'Nada a desfazer: todos os lançamentos deste lote já têm pagamento ou recebimento.'
                             ELSE CAST(@QtdSai AS NVARCHAR(10)) + N' lançamento(s) serão cancelados'
                                + CASE WHEN @QtdFica > 0 THEN N'; ' + CAST(@QtdFica AS NVARCHAR(10)) + N' já têm pagamento ou recebimento e ficam.' ELSE N'.' END + @AvisoSite END
                        AS NVARCHAR(400)) AS MENSAGEM,
                   @QtdSai AS QTD_DESFAZER, @QtdFica AS QTD_FICAM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        WHILE @i <= @QtdSai
        BEGIN
            SELECT @IdLanc = s.ID_LANCAMENTO FROM @Sai s WHERE s.ORDEM = @i AND s.CANCELADO = 0;
            IF @@ROWCOUNT = 1
            BEGIN
                DELETE FROM @R;
                INSERT INTO @R (SUCESSO, MENSAGEM, ID)
                EXEC FIN.FIN_Lancamento_Cancelar @IdUsuario = @IdUsuario, @IdLancamento = @IdLanc, @Motivo = @Motivo;
                IF @@TRANCOUNT = 0 OR XACT_STATE() <> 1 OR NOT EXISTS (SELECT 1 FROM @R WHERE SUCESSO = 1)
                BEGIN
                    SET @Falha = ISNULL((SELECT TOP 1 MENSAGEM FROM @R), N'O cancelamento foi recusado.');
                    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
                    SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Nada foi desfeito: ' + @Falha AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_DESFAZER, @QtdFica AS QTD_FICAM;
                    RETURN;
                END;
            END;
            SET @i += 1;
        END;

        UPDATE g SET g.SITUACAO = 'DESFEITA', g.DT_ALTERACAO = SYSDATETIME(), g.USUARIO_ALTERACAO = SIS.fn_SIS_Usuario_Login(@IdUsuario)
        FROM FIN.Ocorrencia_Geracao g INNER JOIN @Sai s ON s.ID_OCORRENCIA_GERACAO = g.ID_OCORRENCIA_GERACAO
        WHERE g.SITUACAO = 'ATIVA';

        UPDATE o
           SET o.ULTIMA_COMPETENCIA = CASE WHEN x.ULTIMA IS NULL THEN o.COMPETENCIA_ACCESS_ATE
                                           WHEN o.COMPETENCIA_ACCESS_ATE > x.ULTIMA THEN o.COMPETENCIA_ACCESS_ATE ELSE x.ULTIMA END,
               o.QTD_GERADAS        = ISNULL(x.QTD, 0)
        FROM FIN.Ocorrencia o
        OUTER APPLY (SELECT MAX(g.COMPETENCIA) AS ULTIMA, COUNT(g.ID_OCORRENCIA_GERACAO) AS QTD
                     FROM FIN.Ocorrencia_Geracao g WHERE g.ID_OCORRENCIA = o.ID_OCORRENCIA AND g.SITUACAO = 'ATIVA') x
        WHERE o.ID_OCORRENCIA IN (SELECT g.ID_OCORRENCIA FROM FIN.Ocorrencia_Geracao g WHERE g.ID_LOTE = @IdLote);

        IF @QtdFica = 0
            UPDATE SIS.Lote SET SITUACAO = 'CANCELADO', DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = SIS.fn_SIS_Usuario_Login(@IdUsuario)
            WHERE ID_LOTE = @IdLote AND SITUACAO <> 'CANCELADO';

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CAST(@QtdSai AS NVARCHAR(10)) + N' lançamento(s) cancelado(s); os meses podem ser gerados de novo.'
                    + CASE WHEN @QtdFica > 0 THEN N' ' + CAST(@QtdFica AS NVARCHAR(10)) + N' com pagamento ou recebimento ficaram.' ELSE N'' END + @AvisoSite AS NVARCHAR(400)) AS MENSAGEM,
               @QtdSai AS QTD_DESFAZER, @QtdFica AS QTD_FICAM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível desfazer o lote. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_DESFAZER, 0 AS QTD_FICAM;
    END CATCH;
END;
GO
