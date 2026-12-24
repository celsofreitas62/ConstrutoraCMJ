/*******************************************************************************
  Objeto      : [FIN].[FIN_Renegociacao_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Desfaz uma renegociação (P40, regra 7), com motivo: estorna as
                baixas das parcelas antigas, que voltam como estavam, e cancela o
                lançamento das novas. Só enquanto nenhuma parcela nova tiver
                recebimento, outra renegociação ou boleto valendo. Tudo ou nada;
                a renegociação fica no histórico como DESFEITA.
                Chama o estorno por INSERT ... EXEC: teste usa @SemResultado = 1.
                @SomenteConferir = 1 (padrão): só diz se pode.
                Permissão: RENEGOCIAR em FIN_RECEBER.
                Devolve SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Renegociacao_Desfazer]
    @IdUsuario         INT,
    @IdRenegociacao    INT,
    @Motivo            NVARCHAR(400) = NULL,
    @SomenteConferir   BIT           = 1,
    @SemResultado      BIT           = 0,
    @SucessoSaida      BIT           = NULL OUTPUT,
    @MensagemSaida     NVARCHAR(400) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Renegociacao_Desfazer]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Usuario     NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @TranEntrada INT = @@TRANCOUNT, @Sucesso BIT = 0, @Mensagem NVARCHAR(400) = N'', @Situacao VARCHAR(10), @IdLancamento BIGINT, @Trava BIGINT, @IdBaixa BIGINT, @Qtd INT, @AvisoSite NVARCHAR(400) = N'';

    DROP TABLE IF EXISTS #RnEstorno;
    CREATE TABLE #RnEstorno (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, QTD INT NULL, VALOR DECIMAL(18,2) NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'RENEGOCIAR') = 0
        BEGIN
            SET @Mensagem = N'Você não tem permissão para desfazer renegociações.';
            GOTO Fim;
        END;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RnDesfazer;

        SELECT @Situacao = n.SITUACAO, @IdLancamento = n.ID_LANCAMENTO FROM FIN.Renegociacao n WITH (UPDLOCK, HOLDLOCK) WHERE n.ID_RENEGOCIACAO = @IdRenegociacao;
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento;

        SET @Mensagem = CASE
            WHEN @Situacao IS NULL THEN N'Renegociação não encontrada.'
            WHEN @Situacao <> 'ATIVA' THEN N'Esta renegociação já foi desfeita.'
            WHEN EXISTS (SELECT 1 FROM FIN.Renegociacao_Parcela x INNER JOIN FIN.Renegociacao_Origem o ON o.ID_PARCELA = x.ID_PARCELA INNER JOIN FIN.Renegociacao n ON n.ID_RENEGOCIACAO = o.ID_RENEGOCIACAO AND n.SITUACAO = 'ATIVA'
                         WHERE x.ID_RENEGOCIACAO = @IdRenegociacao) THEN N'Uma das parcelas novas já foi renegociada de novo: desfaça antes a renegociação mais nova.'
            WHEN EXISTS (SELECT 1 FROM FIN.Renegociacao_Parcela x WHERE x.ID_RENEGOCIACAO = @IdRenegociacao AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(x.ID_PARCELA))) THEN N'Uma das parcelas novas já tem recebimento: estorne antes.'
            WHEN EXISTS (SELECT 1 FROM COBR.fn_COBR_Lancamento_Boletos(@IdLancamento)) THEN N'Uma das parcelas novas tem boleto valendo: cancele o boleto antes.'
            WHEN EXISTS (SELECT 1 FROM FIN.Lancamento l INNER JOIN FIN.Mes_Fechado m ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
                         INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1 WHERE l.ID_LANCAMENTO = @IdLancamento) THEN N'O mês da renegociação está fechado (conta contábil).'
            WHEN @SomenteConferir = 0 AND LEN(@Motivo) < 5 THEN N'Informe o motivo (pelo menos 5 letras).'
            ELSE N'' END;
        IF @Mensagem <> N'' GOTO Desfaz;

        SELECT @Qtd = COUNT(*) FROM FIN.Renegociacao_Origem o WHERE o.ID_RENEGOCIACAO = @IdRenegociacao;
        SELECT @AvisoSite = s.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos_Site(@IdLancamento) s;
        IF @SomenteConferir = 1
        BEGIN
            SELECT @Sucesso = 1, @Mensagem = LEFT(CASE WHEN @Qtd = 1 THEN N'A parcela antiga volta a ficar em aberto, como estava,' ELSE N'As ' + CONVERT(NVARCHAR(5), @Qtd) + N' parcelas antigas voltam a ficar em aberto, como estavam,' END
                   + N' e as parcelas novas são canceladas.' + CASE WHEN @AvisoSite <> N'' THEN N' Atenção: ' + @AvisoSite ELSE N'' END, 400);
            GOTO Desfaz;
        END;

        SET @EtapaAtual = 'Estorno das antigas';
        SET @IdBaixa = 0;
        WHILE 1 = 1
        BEGIN
            SET @IdBaixa = (SELECT MIN(o.ID_BAIXA) FROM FIN.Renegociacao_Origem o WHERE o.ID_RENEGOCIACAO = @IdRenegociacao AND o.ID_BAIXA > @IdBaixa);
            IF @IdBaixa IS NULL BREAK;
            DELETE FROM #RnEstorno;
            INSERT INTO #RnEstorno (SUCESSO, MENSAGEM, ID, QTD, VALOR, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @IdUsuario, @IdBaixa = @IdBaixa, @Motivo = @Motivo, @DaRenegociacao = 1;
            IF NOT EXISTS (SELECT 1 FROM #RnEstorno WHERE SUCESSO = 1)
            BEGIN
                SET @Mensagem = ISNULL((SELECT TOP 1 MENSAGEM FROM #RnEstorno), N'O estorno da parcela antiga foi recusado.');
                GOTO Desfaz;
            END;
        END;

        SET @EtapaAtual = 'Cancelar as novas';
        UPDATE p SET p.SITUACAO = 'CANCELADA', p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento;
        UPDATE l SET l.SITUACAO = 'CANCELADO', l.DT_CANCELAMENTO = SYSDATETIME(), l.USUARIO_CANCELAMENTO = @Usuario, l.MOTIVO_CANCELAMENTO = LEFT(N'Renegociação desfeita: ' + @Motivo, 400),
                     l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Lancamento l WHERE l.ID_LANCAMENTO = @IdLancamento;
        UPDATE n SET n.SITUACAO = 'DESFEITA', n.DT_DESFEITA = SYSDATETIME(), n.USUARIO_DESFEITA = @Usuario, n.MOTIVO_DESFEITA = @Motivo, n.DT_ALTERACAO = SYSDATETIME(), n.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Renegociacao n WHERE n.ID_RENEGOCIACAO = @IdRenegociacao;

        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SELECT @Sucesso = 1, @Mensagem = LEFT(N'Renegociação nº ' + CONVERT(NVARCHAR(10), @IdRenegociacao) + N' desfeita. ' + CASE WHEN @Qtd = 1 THEN N'A parcela antiga voltou a ficar em aberto.' ELSE N'As parcelas antigas voltaram a ficar em aberto.' END
               + CASE WHEN @AvisoSite <> N'' THEN N' Atenção: ' + @AvisoSite ELSE N'' END, 400);
        GOTO Fim;

Desfaz:
        IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION RnDesfazer;
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @IdRenegociacao AS ID;
        DROP TABLE IF EXISTS #RnEstorno;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            DROP TABLE IF EXISTS #RnEstorno;
        END;

        SELECT @SucessoSaida = 0, @MensagemSaida = N'Não foi possível desfazer a renegociação. Nada foi gravado; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@MensagemSaida AS NVARCHAR(400)) AS MENSAGEM, @IdRenegociacao AS ID;
    END CATCH;
END;
GO
