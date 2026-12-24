/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Item_Resolver]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Dar por resolvido um título do retorno que o sistema não resolve sozinho (B5e; desenho do B5
                aprovado pelo Celso em 23/12/2026). Tira da lista de pendentes, com motivo obrigatório, quem e
                quando. NÃO baixa nada no contas a receber: se a parcela continua em aberto, a mensagem diz.
                Se o banco recebeu por esse boleto, ele passa a LIQUIDADO, para não ser cobrado nem reimpresso.
                @Reabrir = 1: devolve para os pendentes (o motivo não é pedido). O boleto continua LIQUIDADO.
                Quem pode: fn_COBR_Retorno_Item_Regras. Permissão: IMPORTAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Item_Resolver]
    @IdUsuario      INT,
    @IdRetornoItem  BIGINT,
    @Motivo         NVARCHAR(400) = N'',
    @Reabrir        BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Retorno_Item_Resolver]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora      DATETIME2(0)  = SYSDATETIME();
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @IdBoleto   BIGINT, @IdParcela BIGINT, @IdLancamento BIGINT, @Trava BIGINT;
    DECLARE @Saldo      DECIMAL(18,2) = 0;
    DECLARE @Fim        BIT = 0, @Pago BIT = 0;
    DECLARE @Achou      BIT = 0;
    DECLARE @Resolvido  DATETIME2(0);
    DECLARE @Historia   NVARCHAR(400);

    SET @Motivo  = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
    SET @Reabrir = ISNULL(@Reabrir, 0);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Recusa = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF @Reabrir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Escreva o motivo, com pelo menos 5 letras.';

        BEGIN TRANSACTION;
        IF @Recusa = N''
        BEGIN
            -- mesma ordem do sistema: parcela, boleto, item
            SET @EtapaAtual = 'Travar';
            SELECT @IdBoleto = i.ID_BOLETO, @IdParcela = b.ID_PARCELA FROM COBR.Retorno_Item i LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Saldo = CASE WHEN p.SITUACAO = 'CANCELADA' THEN 0 ELSE p.SALDO END, @IdLancamento = p.ID_LANCAMENTO FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA = @IdParcela;
            SELECT @Trava = b.ID_BOLETO FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO = @IdBoleto;
            SELECT @Achou = 1, @Resolvido = i.DT_RESOLVIDO FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;

            SET @EtapaAtual = 'Regras';
            IF @Achou = 0
                SET @Recusa = N'Título não encontrado no retorno do banco.';
            ELSE IF @Reabrir = 1
                SET @Recusa = CASE WHEN @Resolvido IS NULL THEN N'Este título não foi dado por resolvido: não há o que reabrir.' ELSE N'' END;
            ELSE
                SELECT @Recusa = g.MOTIVO_RESOLVER, @Fim = g.FIM_DO_BOLETO, @Pago = g.PAGO,
                       @Historia = LEFT(UPPER(LEFT(r.NOME, 1)) + SUBSTRING(r.NOME, 2, 40) + N': pago' + ISNULL(N' em ' + CONVERT(NVARCHAR(10), i.DT_OCORRENCIA, 103), N'') + N', R$ ' + FORMAT(i.VALOR_PAGO, 'N2', 'pt-BR') + N'. Dado por resolvido: ' + @Motivo, 400)
                FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO CROSS APPLY COBR.fn_COBR_Retorno_Item_Regras(i.ID_RETORNO_ITEM, @Hoje) g
                WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            UPDATE COBR.Retorno_Item
               SET SITUACAO = CASE @Reabrir WHEN 1 THEN 'PENDENTE' ELSE 'INFORMATIVO' END,
                   MOTIVO_RESOLVIDO = CASE @Reabrir WHEN 1 THEN N'' ELSE @Motivo END,
                   DT_RESOLVIDO = CASE @Reabrir WHEN 1 THEN NULL ELSE @Agora END,
                   USUARIO_RESOLVIDO = CASE @Reabrir WHEN 1 THEN N'' ELSE @Usuario END,
                   DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
             WHERE ID_RETORNO_ITEM = @IdRetornoItem;

            IF @Reabrir = 0 AND @Fim = 1
                UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @Historia, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                         WHEN @Reabrir = 1 THEN N'O título voltou para os pendentes.'
                         ELSE N'Dado por resolvido.' + CASE WHEN @Pago = 1 AND @Saldo > 0 THEN N' Atenção: a parcela continua em aberto (R$ ' + FORMAT(@Saldo, 'N2', 'pt-BR') + N') na conta a receber nº ' + CONVERT(NVARCHAR(20), @IdLancamento) + N'.' ELSE N'' END END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRetornoItem AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar. Nada mudou; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRetornoItem AS ID;
    END CATCH;
END;
GO
