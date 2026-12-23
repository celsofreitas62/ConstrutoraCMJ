/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Dados_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Desfaz uma gravação dos dados de reajuste (R27a, regra 4): cada
                parcela volta aos dados e ao valor de antes; a que não tinha
                dados fica sem eles de novo. Tudo ou nada: recusa se alguma
                parcela mudou depois (dados, valor, reajuste do mês, retirada da
                ficha) e, quando o valor precisa voltar, se ela tem boleto
                ativo, baixa em dinheiro, crédito maior que o valor de antes ou
                mês fechado. Motivo obrigatório.
                @SomenteConferir = 1: só diz se dá para desfazer.
                Permissão: DESFAZER na tela FIN_REAJUSTE.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_PARCELAS, QTD_MUDARAM.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Dados_Desfazer]
    @IdUsuario        INT,
    @IdReajusteDados  INT,
    @Motivo           NVARCHAR(400) = N'',
    @SomenteConferir  BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Dados_Desfazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa NVARCHAR(400) = N'', @Situacao VARCHAR(10), @IdLancamento BIGINT, @Qtd INT = 0, @Mudaram INT = 0, @Presas INT = 0, @QtdValor INT = 0,
            @Trava INT = 0, @AbriuTran BIT = 0, @IdLote BIGINT, @Nulo BIGINT, @Max BIGINT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);
        SELECT @IdLancamento = g.ID_LANCAMENTO FROM FIN.Reajuste_Dados g WHERE g.ID_REAJUSTE_DADOS = @IdReajusteDados;

        IF @SomenteConferir = 0
        BEGIN
            EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
            BEGIN TRANSACTION;
            SET @AbriuTran = 1;
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            SELECT @Max = MAX(p.ID_PARCELA) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento;
        END;

        SELECT @Situacao = g.SITUACAO FROM FIN.Reajuste_Dados g WHERE g.ID_REAJUSTE_DADOS = @IdReajusteDados;

        SELECT @Qtd = COUNT(*),
               @QtdValor = ISNULL(SUM(CASE WHEN i.VALOR_ANTES <> i.VALOR_DEPOIS THEN 1 ELSE 0 END), 0),
               @Mudaram = ISNULL(SUM(CASE WHEN p.ID_PARCELA IS NULL OR r.ID_PARCELA IS NULL OR p.SITUACAO = 'CANCELADA'
                                            OR r.SOFRE_REAJUSTE <> i.SOFRE_DEPOIS OR ISNULL(r.ID_INDICE, 0) <> ISNULL(i.ID_INDICE_DEPOIS, 0)
                                            OR ISNULL(r.MES_BASE, '19000101') <> ISNULL(i.MES_BASE_DEPOIS, '19000101') OR r.VALOR_BASE <> i.VALOR_BASE_DEPOIS
                                            OR r.TIPO_PARCELA <> i.TIPO_PARCELA_DEPOIS OR ISNULL(r.NUMERO_PARCELA, 0) <> ISNULL(i.NUMERO_PARCELA_DEPOIS, 0)
                                            OR ISNULL(r.QTD_PARCELAS, 0) <> ISNULL(i.QTD_PARCELAS_DEPOIS, 0)
                                            OR ISNULL(r.ULTIMO_MES_INDICE, '19000101') <> ISNULL(i.ULTIMO_MES_DEPOIS, '19000101')
                                            OR (i.VALOR_ANTES <> i.VALOR_DEPOIS AND p.VALOR <> i.VALOR_DEPOIS)
                                       THEN 1 ELSE 0 END), 0),
               @Presas = ISNULL(SUM(CASE WHEN i.VALOR_ANTES <> i.VALOR_DEPOIS AND p.ID_PARCELA IS NOT NULL AND t.PRESA = 1 THEN 1 ELSE 0 END), 0)
        FROM FIN.Reajuste_Dados_Item i
        LEFT JOIN FIN.Parcela p          ON p.ID_PARCELA = i.ID_PARCELA
        LEFT JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = i.ID_PARCELA
        OUTER APPLY (SELECT CASE WHEN p.SITUACAO = 'PAGA' OR (p.VALOR_BAIXADO > 0 AND i.VALOR_ANTES <= p.VALOR_BAIXADO)
                                   OR EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
                                   OR EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) v INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                                              WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0)
                                   OR EXISTS (SELECT 1 FROM FIN.Lancamento l
                                              INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
                                              INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
                                              WHERE l.ID_LANCAMENTO = p.ID_LANCAMENTO)
                                 THEN 1 ELSE 0 END AS PRESA) t
        WHERE i.ID_REAJUSTE_DADOS = @IdReajusteDados;

        IF @Trava < 0
            SET @Recusa = N'Um reajuste está em andamento. Tente de novo em alguns segundos.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'DESFAZER') = 0
            SET @Recusa = N'Você não tem permissão para desfazer os dados de reajuste.';
        ELSE IF @Situacao IS NULL
            SET @Recusa = N'Registro não encontrado.';
        ELSE IF @Situacao <> 'GRAVADO'
            SET @Recusa = N'Estes dados de reajuste já foram desfeitos.';
        ELSE IF @Mudaram > 0
            SET @Recusa = CAST(@Mudaram AS NVARCHAR(10)) + N' parcela(s) mudaram depois desta gravação: não dá para desfazer. Corrija os dados pela janela.';
        ELSE IF @Presas > 0
            SET @Recusa = CAST(@Presas AS NVARCHAR(10)) + N' parcela(s) têm boleto ativo, recebimento ou mês fechado: o valor não pode voltar.';
        ELSE IF @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo para desfazer os dados de reajuste.';

        IF @Recusa <> N'' OR @SomenteConferir = 1
        BEGIN
            IF @AbriuTran = 1 COMMIT TRANSACTION;   -- nada foi gravado: só solta as travas
            SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Recusa <> N'' THEN @Recusa ELSE CAST(@Qtd AS NVARCHAR(10)) + N' parcela(s) voltam ao que eram antes.' END AS NVARCHAR(400)) AS MENSAGEM,
                   @Qtd AS QTD_PARCELAS, @Mudaram AS QTD_MUDARAM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE_DADOS', @Descricao = N'Dados de reajuste desfeitos',
             @TabelaReferencia = N'FIN.Lancamento', @IdReferencia = @IdLancamento, @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

        IF @QtdValor > 0
        BEGIN
            UPDATE p
               SET p.VALOR = i.VALOR_ANTES, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela p
            INNER JOIN FIN.Reajuste_Dados_Item i ON i.ID_PARCELA = p.ID_PARCELA
            WHERE i.ID_REAJUSTE_DADOS = @IdReajusteDados AND i.VALOR_ANTES <> i.VALOR_DEPOIS;

            UPDATE l
               SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l
            INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                        WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO <> 'CANCELADA' GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
            WHERE l.VALOR_TOTAL <> s.TOTAL;
        END;

        UPDATE r
           SET r.SOFRE_REAJUSTE = i.SOFRE_ANTES, r.ID_INDICE = i.ID_INDICE_ANTES, r.MES_BASE = i.MES_BASE_ANTES, r.NUMERO_INDICE_BASE = i.NUMERO_INDICE_BASE_ANTES,
               r.VALOR_BASE = i.VALOR_BASE_ANTES, r.TIPO_PARCELA = i.TIPO_PARCELA_ANTES, r.NUMERO_PARCELA = i.NUMERO_PARCELA_ANTES, r.QTD_PARCELAS = i.QTD_PARCELAS_ANTES,
               r.ULTIMO_MES_INDICE = i.ULTIMO_MES_ANTES, r.ULTIMO_FATOR = i.ULTIMO_FATOR_ANTES, r.DT_ULTIMO_REAJUSTE = i.DT_ULTIMO_ANTES,
               r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela_Reajuste r
        INNER JOIN FIN.Reajuste_Dados_Item i ON i.ID_PARCELA = r.ID_PARCELA
        WHERE i.ID_REAJUSTE_DADOS = @IdReajusteDados AND i.TINHA_DADOS = 1;

        DELETE r
        FROM FIN.Parcela_Reajuste r
        INNER JOIN FIN.Reajuste_Dados_Item i ON i.ID_PARCELA = r.ID_PARCELA
        WHERE i.ID_REAJUSTE_DADOS = @IdReajusteDados AND i.TINHA_DADOS = 0;

        UPDATE FIN.Reajuste_Dados
           SET SITUACAO = 'DESFEITO', MOTIVO_DESFEITO = @Motivo, DT_DESFEITO = SYSDATETIME(), USUARIO_DESFEITO = @Usuario,
               DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
        WHERE ID_REAJUSTE_DADOS = @IdReajusteDados;

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CAST(@Qtd AS NVARCHAR(10)) + N' parcela(s) voltaram ao que eram antes.' AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD_PARCELAS, 0 AS QTD_MUDARAM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível desfazer os dados de reajuste. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               0 AS QTD_PARCELAS, 0 AS QTD_MUDARAM;
    END CATCH;
END;
GO
