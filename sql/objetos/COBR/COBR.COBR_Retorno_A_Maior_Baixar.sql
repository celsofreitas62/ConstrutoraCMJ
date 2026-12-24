/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_A_Maior_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Baixa o boleto do SisCMJ que o cliente pagou A MAIS (P09; regras aprovadas pelo Celso em
                24/12/2026). O retorno deixa esse título para conferir (VALOR_NAO_FECHA); aqui a pessoa confirma:
                a parcela fica paga, a multa e os juros são cobrados primeiro (os do banco ou, se ele não
                separou, os do dia do pagamento) e o que sobra vira crédito do cliente (FIN.Credito).
                Mesma baixa dos outros boletos: FIN.FIN_Baixa_Gravar na data do crédito, conta do convênio,
                forma BOLETO, documento = nosso número. Boleto LIQUIDADO e item APLICADO com a baixa.
                Quais títulos: PODE_A_MAIOR da fn_COBR_Retorno_Item_Regras; a parcela é conferida de novo
                (fn_COBR_Retorno_Parcela).
                @SomenteConferir = 1: prévia, com os valores na mensagem. O que o financeiro só aceita com
                justificativa sai com @Motivo. Usa INSERT ... EXEC por dentro: outra procedure ou teste chama
                com @SemResultado = 1 e as saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_BAIXA, ID_LANCAMENTO.
  Changelog:
    v1.0 (24/12/2026) - Criação (P09c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_A_Maior_Baixar]
    @IdUsuario        INT,
    @IdRetornoItem    BIGINT,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @IdBaixaSaida     BIGINT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_A_Maior_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO,BAIXA_REPETIDA,BAIXA_ANTES_SALDO,CREDITO_GERAR';
    DECLARE @Trava        BIGINT, @Pode BIT = 0;
    DECLARE @IdBoleto     BIGINT, @IdParcela BIGINT, @IdLancamento BIGINT, @IdConta INT, @IdBaixa BIGINT;
    DECLARE @Valor        DECIMAL(18,2), @Pago DECIMAL(18,2), @Multa DECIMAL(18,2), @Juros DECIMAL(18,2), @Sobra DECIMAL(18,2), @SugMulta DECIMAL(18,2), @SugJuros DECIMAL(18,2);
    DECLARE @Ocorrencia   DATE, @Credito DATE, @Documento NVARCHAR(40), @Nome NVARCHAR(40), @Cliente NVARCHAR(150), @Itens NVARCHAR(MAX), @Obs NVARCHAR(400), @Resumo NVARCHAR(300);

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #AmBaixa;
    CREATE TABLE #AmBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION AmBaixar;

        -- mesma ordem do sistema: parcela, boleto, item
        SET @EtapaAtual = 'Travar';
        SELECT @IdBoleto = i.ID_BOLETO, @IdParcela = b.ID_PARCELA FROM COBR.Retorno_Item i INNER JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
        SELECT @Trava = p.ID_PARCELA FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA = @IdParcela;
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_PARCELA = @IdParcela;
        SELECT @Trava = i.ID_RETORNO_ITEM FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;

        SET @EtapaAtual = 'Conferir o pagamento';
        SELECT @Pode = g.PODE_A_MAIOR, @IdLancamento = b.ID_LANCAMENTO, @IdConta = v.ID_CONTA, @Valor = i.VALOR, @Pago = i.VALOR_PAGO, @Ocorrencia = i.DT_OCORRENCIA, @Credito = i.DT_CREDITO,
               @Multa = CASE WHEN i.MULTA + i.JUROS = i.ACRESCIMO THEN i.MULTA ELSE 0 END, @Juros = CASE WHEN i.MULTA + i.JUROS = i.ACRESCIMO THEN i.JUROS ELSE i.ACRESCIMO END,
               @Documento = b.NOSSO_NUMERO_TEXTO, @Cliente = b.PAGADOR_NOME, @Nome = r.NOME,
               @Mensagem = CASE WHEN b.VALOR <> i.VALOR THEN N'O valor do boleto informado pelo banco é diferente do valor no SisCMJ.' ELSE LTRIM(f.TEXTO) END
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO
        INNER JOIN COBR.Boleto b   ON b.ID_BOLETO = i.ID_BOLETO
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
        CROSS APPLY COBR.fn_COBR_Retorno_Item_Regras(i.ID_RETORNO_ITEM, @Hoje) g
        CROSS APPLY COBR.fn_COBR_Retorno_Parcela(b.ID_PARCELA, v.ID_CONTA, i.VALOR, i.VALOR_PAGO, i.DT_CREDITO, @Dias) f
        WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;
        IF @Pode = 0 SET @Mensagem = N'Este título não é um pagamento a maior esperando a baixa.';

        IF @Mensagem = N''
        BEGIN
            -- o banco não separou os encargos: o que veio a mais paga primeiro a multa e os juros do dia do pagamento
            SET @Sobra = @Pago - @Valor - @Multa - @Juros;
            IF @Multa + @Juros = 0
            BEGIN
                SELECT @SugMulta = s.MULTA, @SugJuros = s.JUROS FROM FIN.fn_FIN_Baixa_Sugerir(@IdParcela, @Ocorrencia, @Valor) s;
                SET @Multa = CASE WHEN @SugMulta > @Sobra THEN @Sobra ELSE @SugMulta END;
                SET @Juros = CASE WHEN @SugJuros > @Sobra - @Multa THEN @Sobra - @Multa ELSE @SugJuros END;
                SET @Sobra = @Sobra - @Multa - @Juros;
            END;
            SET @Resumo = N'Pago R$ ' + FORMAT(@Pago, 'N2', 'pt-BR') + N': R$ ' + FORMAT(@Valor, 'N2', 'pt-BR') + N' da parcela'
                        + CASE WHEN @Multa + @Juros > 0 THEN N', R$ ' + FORMAT(@Multa + @Juros, 'N2', 'pt-BR') + N' de multa e juros' ELSE N'' END
                        + CASE WHEN @Sobra > 0 THEN N' e R$ ' + FORMAT(@Sobra, 'N2', 'pt-BR') + N' de crédito para ' + @Cliente ELSE N', sem sobra para crédito' END + N'.';
            SET @Itens = (SELECT @IdParcela AS idParcela, @Valor AS principal, @Multa AS multa, @Juros AS juros, @Sobra AS credito FOR JSON PATH);
            SET @Obs   = N'Boleto ' + @Documento + N', ' + @Nome + N', pago em ' + CONVERT(NVARCHAR(10), @Ocorrencia, 103) + N', a maior.';

            SET @EtapaAtual = 'Baixar';
            -- item PAGAR, PENDENTE e sem CODIGO, com o boleto LIQUIDADO: é assim que a tg_FIN_Baixa_Boleto e a regra dos encargos sabem que quem pagou foi este boleto
            UPDATE COBR.Retorno_Item SET ACAO = 'PAGAR', CODIGO = '' WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = LEFT(UPPER(LEFT(@Nome, 1)) + SUBSTRING(@Nome, 2, 40) + N': ' + @Resumo, 400), DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
            WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';

            INSERT INTO #AmBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
            IF NOT EXISTS (SELECT 1 FROM #AmBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                SET @Mensagem = ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #AmBaixa x), N'A baixa foi recusada.');
        END;

        IF @Mensagem <> N'' OR @SomenteConferir = 1
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION AmBaixar;   -- recusa ou prévia: nada fica gravado
            IF @Mensagem = N'' SELECT @Sucesso = 1, @Mensagem = @Resumo;
            GOTO Fim;
        END;

        DELETE FROM #AmBaixa;
        INSERT INTO #AmBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
             @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
        SELECT TOP (1) @IdBaixa = x.ID FROM #AmBaixa x WHERE x.SUCESSO = 1;
        IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
                       WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND m.VALOR = @Pago AND b.DT_PAGAMENTO = @Credito)
            THROW 50001, N'A baixa do boleto pago a maior não ficou gravada como o banco informou.', 1;
        UPDATE COBR.Retorno_Item
           SET SITUACAO = 'APLICADO', MENSAGEM = LEFT(N'Pago a maior no banco. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N', a data do crédito. ' + @Resumo, 400), ID_BAIXA = @IdBaixa,
               DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
         WHERE ID_RETORNO_ITEM = @IdRetornoItem;
        IF @TranEntrada = 0 COMMIT TRANSACTION;
        SELECT @Sucesso = 1, @Mensagem = LEFT(N'Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N'. ' + @Resumo, 400);
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @IdBaixaSaida = @IdBaixa;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @IdBaixa AS ID_BAIXA, @IdLancamento AS ID_LANCAMENTO;
        DROP TABLE IF EXISTS #AmBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION AmBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #AmBaixa;
        SELECT @SucessoSaida = 0, @IdBaixaSaida = NULL, @MensagemSaida = N'Não foi possível baixar o boleto. Nada mudou; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_BAIXA, CAST(NULL AS BIGINT) AS ID_LANCAMENTO;
    END CATCH;
END;
GO
