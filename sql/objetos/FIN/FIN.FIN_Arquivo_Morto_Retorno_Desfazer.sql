/*******************************************************************************
  Objeto      : [FIN].[FIN_Arquivo_Morto_Retorno_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Desfaz o "Retornar ao movimento" (AM-c) de uma linha do arquivo
                morto: apaga o lançamento, a parcela e a baixa criados por ele e
                libera a linha para voltar de novo. O registro do retorno fica,
                com quem desfez e o motivo, e a auditoria guarda o que saiu.
                Só enquanto ninguém mexeu: recusa se o lançamento ou a parcela
                foi alterado, se há baixa ou estorno além do original, anexo,
                pendência ou reajuste, ou se o mês foi fechado (conta contábil).
                Permissão: a mesma do retorno (RETORNAR e administrador).
                Motivo obrigatório. Devolve 1 linha: SUCESSO, MENSAGEM e ID.

  Changelog:
    v1.0 (21/12/2026) - Criação (AM-c1).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Arquivo_Morto_Retorno_Desfazer @IdUsuario = 2, @IdArquivoMorto = 1, @Motivo = N'marcada por engano';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Arquivo_Morto_Retorno_Desfazer]
    @IdUsuario       INT,
    @IdArquivoMorto  BIGINT,
    @Motivo          NVARCHAR(400) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc      NVARCHAR(128) = N'[FIN].[FIN_Arquivo_Morto_Retorno_Desfazer]';
    DECLARE @EtapaAtual    VARCHAR(100)  = 'Validação';
    DECLARE @Recusa        NVARCHAR(400) = N'';
    DECLARE @Usuario       NVARCHAR(100);
    DECLARE @IdRetorno     BIGINT;
    DECLARE @IdLancamento  BIGINT;
    DECLARE @IdLote        BIGINT;
    DECLARE @Pago          BIT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_ARQUIVO_MORTO', 'RETORNAR') = 0 OR SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1
            SET @Recusa = N'Só os administradores podem desfazer o retorno do arquivo morto.';
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo para desfazer (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;

            SELECT @IdRetorno = t.ID_ARQUIVO_MORTO_RETORNO, @IdLancamento = t.ID_LANCAMENTO, @IdLote = t.ID_LOTE, @Pago = t.PAGO
            FROM FIN.Arquivo_Morto a
            INNER JOIN FIN.Arquivo_Morto_Retorno t WITH (UPDLOCK, HOLDLOCK) ON t.ORIGEM_ACCESS = a.ORIGEM_ACCESS AND t.CODIGO_ACCESS = a.CODIGO_ACCESS AND t.DESFEITO = 0
            WHERE a.ID_ARQUIVO_MORTO = @IdArquivoMorto;

            IF @IdRetorno IS NULL
                SET @Recusa = N'Esta linha não está retornada ao movimento.';
            ELSE IF NOT EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (UPDLOCK, HOLDLOCK)
                                WHERE l.ID_LANCAMENTO = @IdLancamento AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.DT_ALTERACAO IS NULL)
                 OR (SELECT COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento) <> 1
                 OR EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND (p.DT_ALTERACAO IS NOT NULL OR p.ID_LOTE <> @IdLote))
                 OR (SELECT COUNT(*) FROM FIN.Baixa b WITH (UPDLOCK, HOLDLOCK) INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                     WHERE p.ID_LANCAMENTO = @IdLancamento) <> CONVERT(INT, @Pago)
                 OR EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                            WHERE p.ID_LANCAMENTO = @IdLancamento AND (ISNULL(b.ID_LOTE, 0) <> @IdLote OR b.ID_MOVIMENTO IS NOT NULL OR b.DT_ALTERACAO IS NOT NULL))
                 OR EXISTS (SELECT 1 FROM FIN.Lancamento_Pendencia d WHERE d.ID_LANCAMENTO = @IdLancamento)
                 OR EXISTS (SELECT 1 FROM FIN.Parcela_Reajuste d INNER JOIN FIN.Parcela p ON p.ID_PARCELA = d.ID_PARCELA WHERE p.ID_LANCAMENTO = @IdLancamento)
                 OR EXISTS (SELECT 1 FROM FIN.Reajuste_Item d INNER JOIN FIN.Parcela p ON p.ID_PARCELA = d.ID_PARCELA WHERE p.ID_LANCAMENTO = @IdLancamento)
                 OR EXISTS (SELECT 1 FROM SIS.Anexo x WHERE x.TABELA_REFERENCIA = N'FIN.Lancamento' AND x.ID_REFERENCIA = @IdLancamento)
                SET @Recusa = N'O lançamento nº ' + CONVERT(NVARCHAR(20), @IdLancamento) + N' já foi alterado, baixado, cancelado ou recebeu anexo ou pendência: acerte pela ficha dele.';
            ELSE IF EXISTS (SELECT 1 FROM FIN.Lancamento l
                            INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
                            INNER JOIN FIN.Mes_Fechado f  ON f.ID_EMPRESA = l.ID_EMPRESA AND f.FECHADO = 1
                            WHERE l.ID_LANCAMENTO = @IdLancamento
                              AND (f.MES = l.DT_COMPETENCIA
                                   OR EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
                                              WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND f.MES = DATEFROMPARTS(YEAR(b.DT_PAGAMENTO), MONTH(b.DT_PAGAMENTO), 1))))
                SET @Recusa = N'O mês do lançamento está fechado (conta contábil).';

            IF @Recusa = N''
            BEGIN
                SET @EtapaAtual = 'Gravação';
                DELETE b FROM FIN.Baixa b INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA WHERE p.ID_LANCAMENTO = @IdLancamento;
                DELETE FROM FIN.Parcela WHERE ID_LANCAMENTO = @IdLancamento;
                DELETE FROM FIN.Lancamento WHERE ID_LANCAMENTO = @IdLancamento;

                UPDATE FIN.Arquivo_Morto_Retorno
                   SET DESFEITO = 1, DT_DESFEITO = SYSDATETIME(), USUARIO_DESFEITO = @Usuario, MOTIVO_DESFEITO = @Motivo
                WHERE ID_ARQUIVO_MORTO_RETORNO = @IdRetorno;

                -- lote sem nenhum retorno vigente = desfeito por inteiro
                UPDATE x
                   SET x.SITUACAO = 'CANCELADO', x.DT_ALTERACAO = SYSDATETIME(), x.USUARIO_ALTERACAO = @Usuario
                FROM SIS.Lote x
                WHERE x.ID_LOTE = @IdLote AND NOT EXISTS (SELECT 1 FROM FIN.Arquivo_Morto_Retorno t WHERE t.ID_LOTE = @IdLote AND t.DESFEITO = 0);
            END;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado: só solta os bloqueios
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Recusa = N'Não foi possível desfazer o retorno. Nada foi gravado; o erro foi registrado para análise.';
    END CATCH;

    SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
           CAST(CASE WHEN @Recusa = N'' THEN N'Retorno desfeito: a linha voltou a ficar só no arquivo morto.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
           @IdArquivoMorto AS ID;
END;
GO
