/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Baixar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Baixa no contas a receber os boletos que o banco informou como pagos (B4c; regras aprovadas
                pelo Celso em 23/12/2026). Pega os itens PAGAR ainda PENDENTE de COBR.Retorno_Item com a
                data do crédito já chegada: os do retorno que acabou de entrar e os que esperavam.
                Cada um: boleto LIQUIDADO, FIN.FIN_Baixa_Gravar na DATA DO CRÉDITO, conta do convênio,
                forma BOLETO, valor do boleto + multa e juros do banco, documento = nosso número (um
                movimento por boleto, para conciliar), e o item passa a APLICADO com o ID_BAIXA.
                Tarifa não entra: vem pelo extrato.
                Antes de baixar, confere a parcela de novo (fn_COBR_Retorno_Parcela):
                  JA_BAIXADA        mesmo dinheiro (ex.: entrou pelo extrato): INFORMATIVO, boleto LIQUIDADO
                  PAGO_DUAS_VEZES, SALDO_DIFERENTE, PARCELA_INVALIDA: continua PENDENTE, com o motivo
                Regra do financeiro que recusa (mês fechado, trava de datas, pendência...): o item
                continua PENDENTE com CODIGO BAIXA_RECUSADA e o motivo, e os outros baixam. O que pede
                justificativa sai com @Motivo, para quem tem a permissão.
                Erro técnico: desfaz tudo (regra 16).
                @IdRetorno: só os desse retorno; vazio = todos os pendentes.
                @SomenteConferir = 1: mostra o que aconteceria, sem gravar.
                Usa INSERT ... EXEC por dentro: outra procedure ou teste chama com @SemResultado = 1 e as
                saídas. @Hoje só para teste.
                Permissão: IMPORTAR em COBR_BOLETO e BAIXAR em FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_BAIXADOS, VALOR_BAIXADOS, QTD_JA_BAIXADOS, QTD_FORA,
                QTD_ESPERA (crédito futuro), ITENS (JSON: idRetornoItem, retorno, idBoleto, nossoNumero,
                cliente, idLancamento, idParcela, valorPago, multa, juros, credito, resultado = BAIXADO,
                JA_BAIXADO, FORA ou ESPERA, codigo, mensagem, idBaixa).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4c).
    v1.1 (24/12/2026) - B7e: vale também para os pagamentos trazidos pela API do Sicredi (NOME nos textos).
    v1.2 (24/12/2026) - PF2: os avisos novos da baixa (repetida, antes do saldo) não seguram o que o banco confirmou.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Baixar]
    @IdUsuario        INT,
    @IdRetorno        BIGINT         = NULL,
    @Motivo           NVARCHAR(400)  = NULL,
    @SomenteConferir  BIT            = 0,
    @SemResultado     BIT            = 0,
    @Hoje             DATE           = NULL,
    @SucessoSaida     BIT            = NULL OUTPUT,
    @MensagemSaida    NVARCHAR(400)  = NULL OUTPUT,
    @QtdSaida         INT            = NULL OUTPUT,
    @ValorSaida       DECIMAL(18,2)  = NULL OUTPUT,
    @ItensSaida       NVARCHAR(MAX)  = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Retorno_Baixar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;
    DECLARE @Dias         INT           = ISNULL(TRY_CONVERT(INT, SIS.fn_SIS_Parametro('BANCO_CONCILIA_DIAS_TOLERANCIA')), 3);
    -- o banco é a fonte: estes avisos da baixa são confirmados e ficam registrados em SIS.Aviso_Confirmado
    DECLARE @Avisos       NVARCHAR(200) = N'ENCARGO_AJUSTADO,PAGTO_ANTES_EMISSAO,CONTA_OUTRA_EMPRESA,BOLETO_ATIVO,BAIXA_REPETIDA,BAIXA_ANTES_SALDO';
    DECLARE @Trava        INT;
    DECLARE @Ordem        INT = 0, @IdItem BIGINT, @IdBoleto BIGINT, @IdParcela BIGINT, @IdConta INT, @Credito DATE, @Pago DECIMAL(18,2), @Valor DECIMAL(18,2);
    DECLARE @Codigo       VARCHAR(40), @Texto NVARCHAR(400), @Aviso NVARCHAR(400), @Resultado VARCHAR(10), @IdBaixa BIGINT;
    DECLARE @Itens        NVARCHAR(MAX), @Documento NVARCHAR(40), @Obs NVARCHAR(400), @MotivoBoleto NVARCHAR(400);
    DECLARE @Baixados     INT = 0, @Ja INT = 0, @Fora INT = 0, @Espera INT = 0;
    DECLARE @Total        DECIMAL(18,2) = 0;
    DECLARE @Json         NVARCHAR(MAX) = N'[]';

    SET @Hoje   = ISNULL(@Hoje, CONVERT(DATE, SYSDATETIME()));
    SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

    DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
    CREATE TABLE #RbItem (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_RETORNO_ITEM BIGINT NOT NULL, NUMERO INT NOT NULL, NOME NVARCHAR(40) NOT NULL, ID_BOLETO BIGINT NOT NULL, ID_PARCELA BIGINT NOT NULL, ID_LANCAMENTO BIGINT NOT NULL, ID_CONTA INT NOT NULL,
                          NOSSO_NUMERO VARCHAR(11) NOT NULL, CLIENTE NVARCHAR(150) NOT NULL, VALOR DECIMAL(18,2) NOT NULL, MULTA DECIMAL(18,2) NOT NULL, JUROS DECIMAL(18,2) NOT NULL, VALOR_PAGO DECIMAL(18,2) NOT NULL,
                          DT_OCORRENCIA DATE NOT NULL, DT_CREDITO DATE NOT NULL, RESULTADO VARCHAR(10) NOT NULL DEFAULT ('ESPERA'), CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), ID_BAIXA BIGINT NULL);
    CREATE TABLE #RbBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar o retorno do banco.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'BAIXAR') = 0
            SET @Mensagem = N'Você não tem permissão para baixar contas a receber. Os pagamentos ficam pendentes no retorno.';
        IF @Mensagem <> N'' GOTO Fim;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION RbBaixar;

        SET @EtapaAtual = 'Pagamentos pendentes';
        INSERT INTO #RbItem (ID_RETORNO_ITEM, NUMERO, NOME, ID_BOLETO, ID_PARCELA, ID_LANCAMENTO, ID_CONTA, NOSSO_NUMERO, CLIENTE, VALOR, MULTA, JUROS, VALOR_PAGO, DT_OCORRENCIA, DT_CREDITO)
        SELECT i.ID_RETORNO_ITEM, r.NUMERO, r.NOME, b.ID_BOLETO, b.ID_PARCELA, b.ID_LANCAMENTO, v.ID_CONTA, b.NOSSO_NUMERO_TEXTO, b.PAGADOR_NOME, i.VALOR, i.MULTA, i.JUROS, i.VALOR_PAGO, i.DT_OCORRENCIA, i.DT_CREDITO
        FROM COBR.Retorno_Item i
        INNER JOIN COBR.Retorno r  ON r.ID_RETORNO = i.ID_RETORNO AND r.HOMOLOGACAO = 0
        INNER JOIN COBR.Boleto b   ON b.ID_BOLETO = i.ID_BOLETO AND b.HOMOLOGACAO = 0
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
        WHERE i.ACAO = 'PAGAR' AND i.SITUACAO = 'PENDENTE' AND (@IdRetorno IS NULL OR i.ID_RETORNO = @IdRetorno)
        ORDER BY i.DT_CREDITO, i.ID_RETORNO_ITEM;

        -- mesma ordem do sistema: parcela, boleto; por último o item, que outra pessoa pode ter baixado enquanto esperava
        SET @EtapaAtual = 'Travar';
        SELECT @Trava = COUNT(*) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_PARCELA IN (SELECT x.ID_PARCELA FROM #RbItem x);
        SELECT @Trava = COUNT(*) FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO IN (SELECT x.ID_BOLETO FROM #RbItem x);
        DELETE x FROM #RbItem x
        WHERE NOT EXISTS (SELECT 1 FROM COBR.Retorno_Item i WITH (UPDLOCK, HOLDLOCK) WHERE i.ID_RETORNO_ITEM = x.ID_RETORNO_ITEM AND i.SITUACAO = 'PENDENTE');

        WHILE 1 = 1
        BEGIN
            SELECT TOP (1) @Ordem = x.ORDEM, @IdItem = x.ID_RETORNO_ITEM, @IdBoleto = x.ID_BOLETO, @IdParcela = x.ID_PARCELA, @IdConta = x.ID_CONTA, @Credito = x.DT_CREDITO, @Pago = x.VALOR_PAGO, @Valor = x.VALOR,
                           @Documento = x.NOSSO_NUMERO,
                           @Itens = (SELECT x.ID_PARCELA AS idParcela, x.VALOR AS principal, x.MULTA AS multa, x.JUROS AS juros FOR JSON PATH),
                           @Obs = N'Boleto ' + x.NOSSO_NUMERO + N', ' + x.NOME + N', pago em ' + CONVERT(NVARCHAR(10), x.DT_OCORRENCIA, 103) + N'.',
                           @MotivoBoleto = UPPER(LEFT(x.NOME, 1)) + SUBSTRING(x.NOME, 2, 40) + N': Pago em ' + CONVERT(NVARCHAR(10), x.DT_OCORRENCIA, 103) + N', crédito em ' + CONVERT(NVARCHAR(10), x.DT_CREDITO, 103)
                                         + N', R$ ' + FORMAT(x.VALOR_PAGO, 'N2', 'pt-BR') + N'.'
            FROM #RbItem x WHERE x.ORDEM > @Ordem AND x.DT_CREDITO <= @Hoje ORDER BY x.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;

            SET @EtapaAtual = LEFT('Conferir o boleto ' + @Documento, 100);
            SELECT @IdBaixa = NULL, @Resultado = 'BAIXADO';
            SELECT @Codigo = f.CODIGO, @Texto = f.TEXTO, @Aviso = f.AVISO FROM COBR.fn_COBR_Retorno_Parcela(@IdParcela, @IdConta, @Valor, @Pago, @Credito, @Dias) f;
            IF @Codigo <> ''
                SELECT @Resultado = CASE @Codigo WHEN 'JA_BAIXADA' THEN 'JA_BAIXADO' ELSE 'FORA' END,
                       @Texto = LEFT(N'Pago no banco.' + @Texto + CASE WHEN @Aviso <> N'' THEN N' ' + @Aviso ELSE N'' END, 400);
            ELSE
            BEGIN
                DELETE FROM #RbBaixa;
                INSERT INTO #RbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
                EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                     @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 1;
                IF NOT EXISTS (SELECT 1 FROM #RbBaixa x WHERE x.SUCESSO = 1 AND x.PENDENTE = 0)
                    SELECT @Resultado = 'FORA', @Codigo = 'BAIXA_RECUSADA',
                           @Texto = LEFT(N'Pago no banco, falta baixar: ' + ISNULL((SELECT TOP (1) COALESCE((SELECT TOP (1) j.mensagem FROM OPENJSON(x.AVISOS) WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                                                                             WHERE j.nivel IN ('BLOQUEIO', 'MOTIVO') ORDER BY j.nivel), x.MENSAGEM) FROM #RbBaixa x), N'a baixa foi recusada.'), 400);
            END;

            IF @Resultado = 'BAIXADO' AND @SomenteConferir = 0
            BEGIN
                SET @EtapaAtual = LEFT('Baixar o boleto ' + @Documento, 100);
                -- o item tem de estar PENDENTE e sem CODIGO, e o boleto LIQUIDADO, antes da baixa: é assim que a
                -- tg_FIN_Baixa_Boleto sabe qual boleto foi pago quando a parcela tem outro valendo
                UPDATE COBR.Retorno_Item SET CODIGO = '' WHERE ID_RETORNO_ITEM = @IdItem AND CODIGO <> '';
                UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @MotivoBoleto, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';

                DELETE FROM #RbBaixa;
                INSERT INTO #RbBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
                EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @Credito, @IdConta = @IdConta, @Forma = 'BOLETO', @Itens = @Itens, @Documento = @Documento, @Observacao = @Obs,
                     @AvisosConfirmados = @Avisos, @Motivo = @Motivo, @SomenteConferir = 0;
                SELECT TOP (1) @IdBaixa = x.ID FROM #RbBaixa x WHERE x.SUCESSO = 1;
                IF NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_BAIXA = @IdBaixa AND b.ID_PARCELA = @IdParcela AND b.VALOR_LIQUIDO = @Pago AND b.DT_PAGAMENTO = @Credito)
                    THROW 50001, N'A baixa do boleto pago não ficou gravada como o banco informou.', 1;
                SET @Texto = N'Pago no banco. Baixado em ' + CONVERT(NVARCHAR(10), @Credito, 103) + N', a data do crédito.';
            END;

            IF @SomenteConferir = 0
            BEGIN
                IF @Codigo IN ('JA_BAIXADA', 'PAGO_DUAS_VEZES')
                    UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO', MOTIVO_SITUACAO = @MotivoBoleto, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario WHERE ID_BOLETO = @IdBoleto AND SITUACAO <> 'LIQUIDADO';
                UPDATE COBR.Retorno_Item
                   SET SITUACAO = CASE @Resultado WHEN 'BAIXADO' THEN 'APLICADO' WHEN 'JA_BAIXADO' THEN 'INFORMATIVO' ELSE 'PENDENTE' END,
                       CODIGO = @Codigo, MENSAGEM = @Texto, ID_BAIXA = @IdBaixa, DT_ALTERACAO = @Agora, USUARIO_ALTERACAO = @Usuario
                 WHERE ID_RETORNO_ITEM = @IdItem AND (@Resultado <> 'FORA' OR CODIGO <> @Codigo OR MENSAGEM <> @Texto);
            END;
            UPDATE #RbItem SET RESULTADO = @Resultado, CODIGO = @Codigo, MENSAGEM = @Texto, ID_BAIXA = @IdBaixa WHERE ORDEM = @Ordem;
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SELECT @Baixados = ISNULL(SUM(CASE x.RESULTADO WHEN 'BAIXADO' THEN 1 ELSE 0 END), 0), @Total = ISNULL(SUM(CASE x.RESULTADO WHEN 'BAIXADO' THEN x.VALOR_PAGO ELSE 0 END), 0),
               @Ja = ISNULL(SUM(CASE x.RESULTADO WHEN 'JA_BAIXADO' THEN 1 ELSE 0 END), 0), @Fora = ISNULL(SUM(CASE x.RESULTADO WHEN 'FORA' THEN 1 ELSE 0 END), 0),
               @Espera = ISNULL(SUM(CASE x.RESULTADO WHEN 'ESPERA' THEN 1 ELSE 0 END), 0)
        FROM #RbItem x;
        SET @Json = ISNULL((SELECT x.ID_RETORNO_ITEM AS idRetornoItem, x.NUMERO AS retorno, x.ID_BOLETO AS idBoleto, x.NOSSO_NUMERO AS nossoNumero, x.CLIENTE AS cliente, x.ID_LANCAMENTO AS idLancamento, x.ID_PARCELA AS idParcela,
                                   x.VALOR_PAGO AS valorPago, x.MULTA AS multa, x.JUROS AS juros, x.DT_CREDITO AS credito, x.RESULTADO AS resultado, x.CODIGO AS codigo,
                                   CASE x.RESULTADO WHEN 'ESPERA' THEN N'O crédito só cai em ' + CONVERT(NVARCHAR(10), x.DT_CREDITO, 103) + N'.' ELSE x.MENSAGEM END AS mensagem, x.ID_BAIXA AS idBaixa
                            FROM #RbItem x ORDER BY CASE x.RESULTADO WHEN 'FORA' THEN 1 WHEN 'JA_BAIXADO' THEN 2 WHEN 'BAIXADO' THEN 3 ELSE 4 END, x.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SET @Sucesso = 1;
        SET @Mensagem = CASE WHEN @Baixados + @Ja + @Fora + @Espera = 0 THEN N'Nenhum pagamento de boleto para baixar.'
                             ELSE CASE WHEN @Baixados = 0 THEN CASE @SomenteConferir WHEN 1 THEN N'Nenhum pagamento para baixar agora.' ELSE N'Nenhum pagamento baixado.' END
                                       ELSE CONVERT(NVARCHAR(10), @Baixados) + CASE @Baixados WHEN 1 THEN N' pagamento ' ELSE N' pagamentos ' END
                                          + CASE @SomenteConferir WHEN 1 THEN N'para baixar' ELSE CASE @Baixados WHEN 1 THEN N'baixado' ELSE N'baixados' END END + N' (R$ ' + FORMAT(@Total, 'N2', 'pt-BR') + N').' END
                                  + CASE WHEN @Ja > 0 THEN N' Já estavam baixados: ' + CONVERT(NVARCHAR(10), @Ja) + N'.' ELSE N'' END
                                  + CASE WHEN @Fora > 0 THEN N' Precisam de atenção: ' + CONVERT(NVARCHAR(10), @Fora) + N'.' ELSE N'' END
                                  + CASE WHEN @Espera > 0 THEN N' Esperando a data do crédito: ' + CONVERT(NVARCHAR(10), @Espera) + N'.' ELSE N'' END END;
Fim:
        SELECT @SucessoSaida = @Sucesso, @MensagemSaida = @Mensagem, @QtdSaida = @Baixados, @ValorSaida = @Total, @ItensSaida = @Json;
        IF @SemResultado = 0
            SELECT @Sucesso AS SUCESSO, @Mensagem AS MENSAGEM, @Baixados AS QTD_BAIXADOS, @Total AS VALOR_BAIXADOS, @Ja AS QTD_JA_BAIXADOS, @Fora AS QTD_FORA, @Espera AS QTD_ESPERA, @Json AS ITENS;
        DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND (@TranEntrada = 0 OR XACT_STATE() = -1) ROLLBACK TRANSACTION;
        ELSE IF @TranEntrada > 0 AND XACT_STATE() = 1 ROLLBACK TRANSACTION RbBaixar;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #RbItem; DROP TABLE IF EXISTS #RbBaixa;
        SELECT @SucessoSaida = 0, @QtdSaida = 0, @ValorSaida = 0, @ItensSaida = N'[]',
               @MensagemSaida = N'Não foi possível baixar os boletos pagos. Nenhum foi baixado; o erro foi registrado para análise.';
        IF @SemResultado = 0
            SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM, CAST(0 AS INT) AS QTD_BAIXADOS, CAST(0 AS DECIMAL(18,2)) AS VALOR_BAIXADOS, CAST(0 AS INT) AS QTD_JA_BAIXADOS, CAST(0 AS INT) AS QTD_FORA,
                   CAST(0 AS INT) AS QTD_ESPERA, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS;
    END CATCH;
END;
GO
