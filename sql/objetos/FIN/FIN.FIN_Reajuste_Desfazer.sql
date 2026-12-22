/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Desfaz um reajuste das parcelas de venda (P33a2): volta o valor
                de antes em cada parcela e no lançamento e o último mês e fator
                da FIN.Parcela_Reajuste. Tudo ou nada: só o reajuste mais novo
                do índice (os de cima dependem dele) e só se nenhuma parcela
                mudou depois (baixa em dinheiro, alteração na ficha ou outro
                reajuste; v1.1: o crédito abatido, baixa só de abatimento, não
                conta como mudança, P48);
                a recusa lista quantas mudaram. Motivo obrigatório.
                @SomenteConferir = 1: só diz se dá para desfazer.
                Permissão: DESFAZER na tela FIN_REAJUSTE.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_PARCELAS, QTD_MUDARAM.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
    v1.1 (14/12/2026) - P44d / P48: parcela só com crédito abatido pode ser
                        desfeita (volta o valor; o crédito continua).
    v1.2 (22/12/2026) - B1c (P16): recusa quando alguma parcela tem boleto ativo.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Desfazer]
    @IdUsuario        INT,
    @IdReajuste       INT,
    @Motivo           NVARCHAR(400) = N'',
    @SomenteConferir  BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Desfazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa NVARCHAR(400) = N'', @Situacao VARCHAR(10), @IdIndice INT, @Mes DATE, @Qtd INT = 0, @Mudaram INT = 0, @IdLote BIGINT, @Nulo BIGINT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SELECT @Situacao = r.SITUACAO, @IdIndice = r.ID_INDICE, @Mes = r.MES_INDICE FROM FIN.Reajuste r WHERE r.ID_REAJUSTE = @IdReajuste;
        SELECT @Qtd = COUNT(*),
               @Mudaram = SUM(CASE WHEN p.VALOR <> i.VALOR_DEPOIS OR p.SITUACAO NOT IN ('ABERTA', 'PARCIAL')
                                        OR d.TEM_DINHEIRO = 1 OR i.VALOR_ANTES <= p.VALOR_BAIXADO
                                   THEN 1 ELSE 0 END)
        FROM FIN.Reajuste_Item i
        INNER JOIN FIN.Parcela p ON p.ID_PARCELA = i.ID_PARCELA
        OUTER APPLY (SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) v
                                                   INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                                                   WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0)
                                      THEN 1 ELSE 0 END AS INT) AS TEM_DINHEIRO) d
        WHERE i.ID_REAJUSTE = @IdReajuste;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'DESFAZER') = 0
            SET @Recusa = N'Você não tem permissão para desfazer reajustes.';
        ELSE IF @Situacao IS NULL
            SET @Recusa = N'Reajuste não encontrado.';
        ELSE IF @Situacao <> 'APLICADO'
            SET @Recusa = N'Este reajuste já foi desfeito.';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.SITUACAO = 'APLICADO' AND r.ID_REAJUSTE <> @IdReajuste
                          AND (r.MES_INDICE > @Mes OR (r.MES_INDICE = @Mes AND r.ID_REAJUSTE > @IdReajuste)))
            SET @Recusa = N'Há um reajuste mais novo deste índice: desfaça o mais novo primeiro.';
        ELSE IF @Mudaram > 0
            SET @Recusa = CAST(@Mudaram AS NVARCHAR(10)) + N' parcela(s) mudaram depois do reajuste (baixa ou alteração): não dá para desfazer.';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste_Item i INNER JOIN COBR.Boleto b ON b.ID_PARCELA = i.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
                        WHERE i.ID_REAJUSTE = @IdReajuste)
            SET @Recusa = CAST((SELECT COUNT(*) FROM FIN.Reajuste_Item i INNER JOIN COBR.Boleto b ON b.ID_PARCELA = i.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
                                WHERE i.ID_REAJUSTE = @IdReajuste) AS NVARCHAR(10)) + N' parcela(s) deste reajuste têm boleto ativo: não dá para desfazer.';
        ELSE IF @SomenteConferir = 0 AND @Motivo = N''
            SET @Recusa = N'Informe o motivo para desfazer o reajuste.';

        IF @Recusa <> N'' OR ISNULL(@SomenteConferir, 0) = 1
        BEGIN
            SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CASE WHEN @Recusa <> N'' THEN @Recusa ELSE CAST(@Qtd AS NVARCHAR(10)) + N' parcela(s) voltam ao valor de antes.' END AS MENSAGEM,
                   @Qtd AS QTD_PARCELAS, ISNULL(@Mudaram, 0) AS QTD_MUDARAM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @IdLote = (SELECT r.ID_LOTE FROM FIN.Reajuste r WHERE r.ID_REAJUSTE = @IdReajuste);
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
        BEGIN TRANSACTION;

        UPDATE p SET p.VALOR = i.VALOR_ANTES, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela p INNER JOIN FIN.Reajuste_Item i ON i.ID_PARCELA = p.ID_PARCELA
        WHERE i.ID_REAJUSTE = @IdReajuste;

        UPDATE l SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Lancamento l
        INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                    WHERE p.ID_LANCAMENTO IN (SELECT i.ID_LANCAMENTO FROM FIN.Reajuste_Item i WHERE i.ID_REAJUSTE = @IdReajuste) AND p.SITUACAO <> 'CANCELADA'
                    GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
        WHERE l.VALOR_TOTAL <> s.TOTAL;

        UPDATE r SET r.ULTIMO_MES_INDICE = i.ULTIMO_MES_ANTES, r.ULTIMO_FATOR = i.ULTIMO_FATOR_ANTES, r.DT_ULTIMO_REAJUSTE = i.DT_ULTIMO_ANTES,
                     r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela_Reajuste r INNER JOIN FIN.Reajuste_Item i ON i.ID_PARCELA = r.ID_PARCELA
        WHERE i.ID_REAJUSTE = @IdReajuste;

        UPDATE FIN.Reajuste
           SET SITUACAO = 'DESFEITO', MOTIVO_DESFEITO = @Motivo, DT_DESFEITO = SYSDATETIME(), USUARIO_DESFEITO = @Usuario,
               DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
        WHERE ID_REAJUSTE = @IdReajuste;

        COMMIT TRANSACTION;
        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(@Qtd AS NVARCHAR(10)) + N' parcela(s) voltaram ao valor de antes do reajuste.' AS MENSAGEM,
               @Qtd AS QTD_PARCELAS, 0 AS QTD_MUDARAM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, N'Não foi possível desfazer o reajuste. O erro foi registrado para análise.' AS MENSAGEM, 0 AS QTD_PARCELAS, 0 AS QTD_MUDARAM;
    END CATCH;
END;
GO
