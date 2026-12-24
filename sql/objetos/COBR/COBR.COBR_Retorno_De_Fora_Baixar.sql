/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_De_Fora_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Baixa o pagamento de UM boleto emitido fora do SisCMJ na parcela que a pessoa escolheu
                (B4d1, regra 7 aprovada pelo Celso em 23/12/2026). Mesma baixa do boleto do SisCMJ:
                FIN.FIN_Baixa_Gravar na data do crédito, conta do convênio, forma BOLETO, multa e juros
                do banco, documento = nosso número. O item vira APLICADO com ID_PARCELA e ID_BAIXA.
                Parcela já recebida com este mesmo dinheiro (entrou pelo extrato): não baixa de novo, só
                liga o item à baixa que existe (INFORMATIVO).
                Não aceita: parcela de outra empresa, saldo diferente do valor do boleto, paga duas vezes.
                AVISO preenchido (outro cliente, outro vencimento, boleto do SisCMJ valendo...): grava só
                com @Confirmado = 1; sem isso devolve PENDENTE = 1. O que o financeiro só aceita com
                justificativa sai com @Motivo.
                Errou a parcela: estornar a baixa devolve o pagamento para a lista (tg_FIN_Baixa_Boleto).
                @SomenteConferir = 1: prévia. Usa INSERT ... EXEC por dentro: outra procedure ou teste
                chama com @SemResultado = 1 e as saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, AVISO, PENDENTE, ID_BAIXA, ID_LANCAMENTO.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4d1).
    v1.1 (24/12/2026) - PF2: os avisos novos da baixa (repetida, antes do saldo) não seguram o que o banco confirmou.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_De_Fora_Baixar]
    @IdUsuario        INT,
    @IdRetornoItem    BIGINT,
    @IdParcela        BIGINT,
    @Confirmado       BIT            = 0,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @AvisoSaida       NVARCHAR(400)  = NULL OUTPUT,
    @PendenteSaida    BIT            = NULL OUTPUT,
    @IdBaixaSaida     BIGINT         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_De_Fora_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0, @Pendente BIT = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Aviso        NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO,BAIXA_REPETIDA,BAIXA_ANTES_SALDO';
    DECLARE @Trava        BIGINT;
    DECLARE @IdConta      INT, @IdBaixa BIGINT, @IdLancamento BIGINT, @Credito DATE, @Pago DECIMAL(18,2);
    DECLARE @Codigo       VARCHAR(40), @Itens NVARCHAR(MAX), @Documento NVARCHAR(40), @Obs NVARCHAR(400), @Parcela NVARCHAR(300);

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #DbBaixa;
    CREATE TABLE #DbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION DbBaixar;

        -- mesma ordem do sistema: parcela, boleto, item
        SET @EtapaAtual = 'Travar';
        SELECT @Trava = p.ID_PARCELA FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA = @IdParcela;
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_PARCELA = @IdParcela;
        SELECT @Trava = i.ID_RETORNO_ITEM FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = @IdRetornoItem;

        SET @EtapaAtual = 'Conferir o pagamento';
        SELECT @Mensagem = f.TEXTO, @IdConta = f.ID_CONTA, @Credito = f.DT_CREDITO, @Pago = f.VALOR_PAGO, @Documento = f.NOSSO_NUMERO_TEXTO,
               @Itens = (SELECT @IdParcela AS idParcela, f.VALOR AS principal, f.MULTA AS multa, f.JUROS AS juros FOR JSON PATH),
               @Obs = N'Boleto ' + f.NOSSO_NUMERO_TEXTO + N' (de fora do SisCMJ), ' + f.NOME + ISNULL(N', pago em ' + CONVERT(NVARCHAR(10), f.DT_OCORRENCIA, 103), N'') + N'.'
        FROM COBR.fn_COBR_Retorno_De_Fora_Item(@IdRetornoItem, @Hoje) f;
        IF @IdConta IS NULL SET @Mensagem = N'Pagamento não encontrado no retorno do banco.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Conferir a parcela';
            SELECT @Codigo = p.CODIGO, @IdLancamento = p.ID_LANCAMENTO, @IdBaixa = p.ID_BAIXA,
                   @Parcela = p.CLIENTE + N', parcela ' + CONVERT(NVARCHAR(5), p.NUMERO) + N'/' + CONVERT(NVARCHAR(5), p.QTD_PARCELAS),
                   @Mensagem = CASE WHEN p.PODE = 0 THEN LTRIM(p.TEXTO) ELSE N'' END,
                   @Aviso = LEFT(LTRIM(CASE WHEN p.MESMO_CLIENTE = 0 THEN CASE WHEN ISNULL(c.CPF_CNPJ, '') = '' THEN N'O cliente da parcela está sem CPF/CNPJ no cadastro: confira se é ' + i.PAGADOR_NOME + N'.'
                                                                             ELSE N'O boleto foi pago em nome de ' + i.PAGADOR_NOME + N', e a parcela é de ' + p.CLIENTE + N'.' END ELSE N'' END
                                 + CASE WHEN p.DIAS > @Dias THEN N' O vencimento do boleto (' + ISNULL(CONVERT(NVARCHAR(10), i.DT_VENCIMENTO, 103), N'sem data') + N') é diferente do da parcela (' + CONVERT(NVARCHAR(10), p.DT_VENCIMENTO, 103) + N').' ELSE N'' END
                                 + CASE WHEN p.CODIGO = '' AND EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
                                        THEN N' A parcela tem um boleto do SisCMJ valendo: ele será cancelado ou irá para o pedido de baixa.' ELSE N'' END
                                 + CASE WHEN p.AVISO <> N'' THEN N' ' + p.AVISO ELSE N'' END), 400)
            FROM COBR.fn_COBR_Retorno_De_Fora_Parcelas(@IdRetornoItem, @IdParcela, @Dias) p
            INNER JOIN COBR.Retorno_Item i ON i.ID_RETORNO_ITEM = @IdRetornoItem
            LEFT JOIN CAD.Pessoa c ON c.ID_PESSOA = p.ID_PESSOA;
            IF @IdLancamento IS NULL SET @Mensagem = N'Escolha uma parcela a receber, em ordem, da mesma empresa do boleto.';
        END;

        IF @Mensagem = N'' AND @Codigo = ''
        BEGIN
            SET @EtapaAtual = 'Conferir a baixa';
            INSERT INTO #DbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
            IF NOT EXISTS (SELECT 1 FROM #DbBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                SET @Mensagem = ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #DbBaixa x), N'A baixa foi recusada.');
        END;

        IF @Mensagem <> N'' SET @IdBaixa = NULL;
        ELSE IF @SomenteConferir = 1 OR (@Aviso <> N'' AND @Confirmado = 0)
        BEGIN
            SELECT @Sucesso = @SomenteConferir, @Pendente = CASE WHEN @Aviso <> N'' AND @Confirmado = 0 THEN 1 ELSE 0 END;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira o aviso antes de confirmar.'
                                 WHEN @Codigo = 'JA_BAIXADA' THEN N'Este dinheiro já está baixado na parcela: o pagamento só será ligado a ela.' ELSE N'Pronto para baixar.' END;
            SET @IdBaixa = NULL;
        END
        ELSE IF @Codigo = 'JA_BAIXADA'
        BEGIN
            SET @EtapaAtual = 'Ligar à baixa que existe';
            UPDATE COBR.Retorno_Item SET SITUACAO = 'INFORMATIVO', CODIGO = 'JA_BAIXADA', MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. Já estava baixado: ' + @Parcela + N'.', 400), ID_PARCELA = @IdParcela, ID_BAIXA = @IdBaixa,
                                         DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Sucesso = 1, @Mensagem = LEFT(N'Já estava baixado. O pagamento foi ligado a ' + @Parcela + N'.', 400);
        END
        ELSE
        BEGIN
            SET @EtapaAtual = 'Baixar';
            -- a parcela no item ainda PENDENTE diz à tg_FIN_Baixa_Boleto que quem pagou foi o boleto de fora
            UPDATE COBR.Retorno_Item SET ID_PARCELA = @IdParcela WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            DELETE FROM #DbBaixa;
            INSERT INTO #DbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
            EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                 @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
            SELECT TOP (1) @IdBaixa = x.ID FROM #DbBaixa x WHERE x.SUCESSO = 1;
            IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND b.VALOR_LIQUIDO = @Pago AND b.DT_PAGAMENTO = @Credito)
                THROW 50001, N'A baixa do boleto de fora não ficou gravada como o banco informou.', 1;
            UPDATE COBR.Retorno_Item SET SITUACAO = 'APLICADO', CODIGO = '', MENSAGEM = LEFT(N'Boleto emitido fora do SisCMJ. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N': ' + @Parcela + N'.', 400), ID_BAIXA = @IdBaixa,
                                         DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_RETORNO_ITEM = @IdRetornoItem;
            SELECT @Sucesso = 1, @Mensagem = LEFT(N'Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N': ' + @Parcela + N', R$ ' + FORMAT(@Pago, 'N2', 'pt-BR') + N'.', 400);
        END;
        IF @TranEntrada = 0 COMMIT TRANSACTION;   -- na recusa e na prévia, nada foi gravado
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @AvisoSaida = @Aviso, @PendenteSaida = @Pendente, @IdBaixaSaida = @IdBaixa;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @Aviso AS AVISO, @Pendente AS PENDENTE, @IdBaixa AS ID_BAIXA, @IdLancamento AS ID_LANCAMENTO;
        DROP TABLE IF EXISTS #DbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION DbBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #DbBaixa;
        SELECT @SucessoSaida = 0, @AvisoSaida = N'', @PendenteSaida = 0, @IdBaixaSaida = NULL,
               @MensagemSaida = N'Não foi possível baixar o boleto. Nada mudou; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(N'' AS NVARCHAR(400)) AS AVISO, CAST(0 AS BIT) AS PENDENTE, CAST(NULL AS BIGINT) AS ID_BAIXA, CAST(NULL AS BIGINT) AS ID_LANCAMENTO;
    END CATCH;
END;
GO
