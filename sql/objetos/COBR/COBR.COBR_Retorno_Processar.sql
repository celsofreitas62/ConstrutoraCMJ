/*******************************************************************************
  Objeto      : [COBR].[COBR_Retorno_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Grava o retorno do banco que a pessoa viu na prévia (B4b; regras aprovadas pelo Celso em
                23/12/2026). Tudo ou nada. Usa as mesmas regras da prévia, conferidas de novo com o
                convênio, as parcelas e os boletos travados:
                - REGISTRAR      boleto vira REGISTRADO e guarda o código PIX;
                - RECUSAR        boleto vira RECUSADO e a parcela fica livre;
                - BAIXAR         boleto vira BAIXADO e a parcela continua em aberto;
                - RECUSA_PEDIDO  o pedido de baixa volta para a próxima remessa;
                - QRCODE         guarda o código PIX;
                - remessa GERADA que o banco já respondeu é marcada como enviada.
                PAGAR, CONFERIR e pagamento de boleto de fora ficam gravados como PENDENTE em
                COBR.Retorno_Item, sem mexer no financeiro: quem baixa é a COBR_Retorno_Baixar, chamada
                logo depois. Boleto pago cuja parcela já tinha sido recebida vira LIQUIDADO aqui.
                @QtdPagos e @ValorPagos = totais de pagamentos da prévia que a pessoa viu: mudou =
                recusa (alguém recebeu a parcela no meio). Vazio não compara; a API sempre manda.
                Arquivo sem nenhum título também é gravado, para não faltar na sequência.
                @Hash = HASH_SHA256 da prévia: garante que é o mesmo arquivo. @Arquivo = nome do
                arquivo, só informa.
                Permissão: IMPORTAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, AVISO, ID, NUMERO, QTD_TITULOS, QTD_REGISTRADOS,
                QTD_RECUSADOS, QTD_BAIXADOS, QTD_PIX, QTD_PAGOS, VALOR_PAGOS, QTD_CONFERIR, QTD_DE_FORA.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4b).
    v1.1 (23/12/2026) - B4c: totais da prévia; boleto pago de parcela já recebida vira LIQUIDADO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Retorno_Processar]
    @IdUsuario  INT,
    @Conteudo   VARCHAR(MAX),
    @Hash       CHAR(64),
    @Arquivo    NVARCHAR(260) = N'',
    @QtdPagos   INT           = NULL,
    @ValorPagos DECIMAL(18,2) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[COBR].[COBR_Retorno_Processar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Conferir o arquivo';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Aviso       NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora       DATETIME2(0)  = SYSDATETIME();
    DECLARE @Hoje        DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Geracao     DATETIME2(0);
    DECLARE @HashArquivo CHAR(64);
    DECLARE @Prefixo     NVARCHAR(40);
    DECLARE @Remessas    NVARCHAR(400);
    DECLARE @IdConvenio  INT;
    DECLARE @Trava       INT;
    DECLARE @Homologa    BIT = 0;
    DECLARE @IdRetorno   BIGINT;
    DECLARE @Numero      INT = 0, @Linhas INT = 0, @Esperado INT;
    DECLARE @Titulos     INT = 0, @Registros INT = 0, @Recusados INT = 0, @Baixados INT = 0, @Pix INT = 0, @Pagos INT = 0, @Conferir INT = 0, @DeFora INT = 0;
    DECLARE @TotalPagos  DECIMAL(18,2) = 0;
    DECLARE @R TABLE (ID_REMESSA BIGINT NOT NULL PRIMARY KEY, NUMERO INT NOT NULL);
    DECLARE @Q TABLE (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, PIX VARCHAR(500) NOT NULL);

    BEGIN TRY
        DROP TABLE IF EXISTS #T;
        SELECT @Recusa = a.MENSAGEM, @IdConvenio = a.ID_CONVENIO, @HashArquivo = a.HASH_SHA256 FROM COBR.fn_COBR_Retorno_Abrir(@IdUsuario, @Conteudo) a;
        IF @Recusa = N'' AND ISNULL(@Hash, '') <> @HashArquivo
            SET @Recusa = N'O arquivo não é o mesmo da prévia: confira de novo antes de gravar.';

        BEGIN TRANSACTION;
        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Travar';
            -- mesma ordem da emissão e da baixa: parcela, convênio, boleto
            SELECT @Trava = COUNT(*)
            FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK)
            WHERE p.ID_PARCELA IN (SELECT b.ID_PARCELA FROM COBR.Boleto b INNER JOIN COBR.fn_COBR_Retorno_Ler(@Conteudo) t ON t.NOSSO_NUMERO = b.NOSSO_NUMERO WHERE b.ID_CONVENIO = @IdConvenio);
            SELECT @Trava = v.ID_CONVENIO FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;
            SELECT @Trava = COUNT(*)
            FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK)
            WHERE b.ID_CONVENIO = @IdConvenio AND b.NOSSO_NUMERO IN (SELECT t.NOSSO_NUMERO FROM COBR.fn_COBR_Retorno_Ler(@Conteudo) t);

            -- de novo, agora sem ninguém no meio: outra pessoa pode ter gravado o mesmo arquivo
            SET @EtapaAtual = 'Aplicar as regras';
            SELECT @Recusa = a.MENSAGEM, @Aviso = a.AVISO, @IdConvenio = a.ID_CONVENIO, @Homologa = a.HOMOLOGACAO, @Numero = a.NUMERO, @Geracao = a.DT_GERACAO, @Linhas = a.QTD_LINHAS
            FROM COBR.fn_COBR_Retorno_Abrir(@IdUsuario, @Conteudo) a;
        END;

        IF @Recusa = N''
        BEGIN
            SELECT t.* INTO #T FROM COBR.fn_COBR_Retorno_Titulos(@Conteudo, @IdConvenio, @Homologa, @Hoje) t;
            SET @Prefixo = N'Retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N': ';

            SELECT @Titulos    = COUNT(*),
                   @Registros  = COUNT(DISTINCT CASE WHEN t.ACAO = 'REGISTRAR' THEN t.ID_BOLETO END),
                   @Recusados  = COUNT(DISTINCT CASE WHEN t.ACAO = 'RECUSAR' THEN t.ID_BOLETO END),
                   @Baixados   = COUNT(DISTINCT CASE WHEN t.ACAO = 'BAIXAR' THEN t.ID_BOLETO END),
                   @Pagos      = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN 1 ELSE 0 END), 0),
                   @TotalPagos = ISNULL(SUM(CASE WHEN t.ACAO = 'PAGAR' THEN t.VALOR_PAGO ELSE 0 END), 0),
                   @Conferir   = ISNULL(SUM(CASE WHEN t.ACAO = 'CONFERIR' THEN 1 ELSE 0 END), 0),
                   @DeFora     = ISNULL(SUM(CASE WHEN t.ACAO = 'DE_FORA' THEN 1 ELSE 0 END), 0)
            FROM #T t;
            IF @Pagos <> ISNULL(@QtdPagos, @Pagos) OR @TotalPagos <> ISNULL(@ValorPagos, @TotalPagos)
                SELECT @Recusa = N'Os pagamentos a baixar mudaram depois da prévia: confira de novo antes de gravar.',
                       @Titulos = 0, @Registros = 0, @Recusados = 0, @Baixados = 0, @Pagos = 0, @TotalPagos = 0, @Conferir = 0, @DeFora = 0;
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Guardar o arquivo';
            INSERT INTO COBR.Retorno (ID_CONVENIO, HOMOLOGACAO, NUMERO, ARQUIVO, DT_GERACAO, QTD_TITULOS, VALOR_PAGO, HASH_SHA256, DT_CRIACAO, USUARIO_CRIACAO)
            SELECT @IdConvenio, @Homologa, @Numero, LEFT(LTRIM(RTRIM(ISNULL(@Arquivo, N''))), 260), @Geracao, @Titulos, ISNULL((SELECT SUM(t.VALOR_PAGO) FROM #T t), 0), @HashArquivo, @Agora, @Usuario;
            SET @IdRetorno = CONVERT(BIGINT, SCOPE_IDENTITY());

            INSERT INTO COBR.Retorno_Arquivo (ID_RETORNO, CONTEUDO, QTD_LINHAS, DT_CRIACAO, USUARIO_CRIACAO) VALUES (@IdRetorno, @Conteudo, @Linhas, @Agora, @Usuario);

            INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO,
                                           VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID, ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS, SITUACAO, DT_CRIACAO, USUARIO_CRIACAO)
            SELECT @IdRetorno, t.LINHA, t.MOVIMENTO, t.MOTIVOS, t.NOSSO_NUMERO, t.SEU_NUMERO, t.USO_EMPRESA, t.DT_VENCIMENTO, t.VALOR, t.PAGADOR_CPF_CNPJ, t.PAGADOR_NOME, t.TARIFA, t.ACRESCIMO, t.DESCONTO, t.ABATIMENTO, t.IOF, t.VALOR_PAGO,
                   t.VALOR_LIQUIDO, t.OUTRAS_DESPESAS, t.OUTROS_CREDITOS, t.DT_OCORRENCIA, t.DT_CREDITO, t.PIX_URL, t.PIX_TXID, t.ID_BOLETO, t.ACAO, t.CODIGO, t.MENSAGEM, t.AVISO, t.MULTA, t.JUROS,
                   CASE WHEN t.ACAO IN ('REGISTRAR', 'RECUSAR', 'BAIXAR', 'RECUSA_PEDIDO', 'QRCODE') THEN 'APLICADO'
                        WHEN t.ACAO IN ('PAGAR', 'CONFERIR') OR (t.ACAO = 'DE_FORA' AND t.VALOR_PAGO > 0) THEN 'PENDENTE' ELSE 'INFORMATIVO' END, @Agora, @Usuario
            FROM #T t ORDER BY t.LINHA;

            -- a remessa vem antes: recusar tira o item dela
            SET @EtapaAtual = 'Remessas respondidas';
            INSERT INTO @R (ID_REMESSA, NUMERO)
            SELECT r.ID_REMESSA, r.NUMERO FROM COBR.Remessa r
            WHERE r.ID_CONVENIO = @IdConvenio AND r.SITUACAO = 'GERADA'
              AND EXISTS (SELECT 1 FROM COBR.Remessa_Item i INNER JOIN #T t ON t.ID_BOLETO = i.ID_BOLETO
                                 CROSS APPLY COBR.fn_COBR_Retorno_Prova_Envio(i.MOVIMENTO, t.MOVIMENTO, t.MOTIVOS, t.ACAO, t.CODIGO) e WHERE i.ID_REMESSA = r.ID_REMESSA AND i.ATIVO = 1 AND e.PROVA = 1);
            UPDATE r SET r.SITUACAO = 'ENVIADA', r.MOTIVO_SITUACAO = N'O banco respondeu no retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N'.', r.DT_ENVIO = @Agora, r.USUARIO_ENVIO = @Usuario,
                         r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa r INNER JOIN @R x ON x.ID_REMESSA = r.ID_REMESSA;
            SELECT @Remessas = STRING_AGG(N'nº ' + CONVERT(NVARCHAR(10), x.NUMERO), N', ') WITHIN GROUP (ORDER BY x.NUMERO) FROM @R x;
            IF @Remessas IS NOT NULL
                SET @Aviso = LEFT(@Aviso + CASE WHEN @Aviso <> N'' THEN N' ' ELSE N'' END + N'O banco já respondeu a remessa ' + @Remessas + N': ela foi marcada como enviada.', 400);

            SET @EtapaAtual = 'Registrados';
            UPDATE b SET b.SITUACAO = 'REGISTRADO', b.MOTIVO_SITUACAO = LEFT(@Prefixo + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b CROSS APPLY (SELECT TOP (1) t.MENSAGEM FROM #T t WHERE t.ID_BOLETO = b.ID_BOLETO AND t.ACAO = 'REGISTRAR' ORDER BY t.LINHA) x
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO IN ('EMITIDO', 'ENVIADO');
            IF @@ROWCOUNT <> @Registros THROW 50001, N'Quantidade de boletos registrados diferente da conferida.', 1;

            SET @EtapaAtual = 'Código PIX';
            INSERT INTO @Q (ID_BOLETO, PIX)
            SELECT q.ID_BOLETO, q.PIX
            FROM (SELECT t.ID_BOLETO, p.PIX, ROW_NUMBER() OVER (PARTITION BY t.ID_BOLETO ORDER BY t.LINHA DESC) AS VEZ
                  FROM #T t CROSS APPLY (SELECT COBR.fn_COBR_Pix_Copia_Cola(t.PIX_URL) AS PIX) p
                  WHERE t.ID_BOLETO IS NOT NULL AND t.ACAO IN ('REGISTRAR', 'QRCODE') AND p.PIX <> '') q
            WHERE q.VEZ = 1;
            SET @Pix = @@ROWCOUNT;
            UPDATE b SET b.PIX_COPIA_COLA = q.PIX, b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b INNER JOIN @Q q ON q.ID_BOLETO = b.ID_BOLETO WHERE b.PIX_COPIA_COLA <> q.PIX;

            SET @EtapaAtual = 'Recusados';
            UPDATE b SET b.SITUACAO = 'RECUSADO', b.MOTIVO_SITUACAO = LEFT(@Prefixo + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b CROSS APPLY (SELECT TOP (1) t.MENSAGEM FROM #T t WHERE t.ID_BOLETO = b.ID_BOLETO AND t.ACAO = 'RECUSAR' ORDER BY t.LINHA) x
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'BAIXA_PEDIDA');
            IF @@ROWCOUNT <> @Recusados THROW 50001, N'Quantidade de boletos recusados diferente da conferida.', 1;

            SET @EtapaAtual = 'Baixados pelo banco';
            UPDATE b SET b.SITUACAO = 'BAIXADO', b.MOTIVO_SITUACAO = LEFT(@Prefixo + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b CROSS APPLY (SELECT TOP (1) t.MENSAGEM FROM #T t WHERE t.ID_BOLETO = b.ID_BOLETO AND t.ACAO = 'BAIXAR' ORDER BY t.LINHA) x
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA');
            IF @@ROWCOUNT <> @Baixados THROW 50001, N'Quantidade de boletos baixados diferente da conferida.', 1;

            -- pago no banco, com a parcela já recebida: o boleto acabou, e não precisa mais de pedido de baixa
            SET @EtapaAtual = 'Pagos de parcela já recebida';
            UPDATE b SET b.SITUACAO = 'LIQUIDADO', b.MOTIVO_SITUACAO = LEFT(@Prefixo + x.MENSAGEM, 400), b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b
            CROSS APPLY (SELECT TOP (1) t.MENSAGEM FROM #T t WHERE t.ID_BOLETO = b.ID_BOLETO AND t.CODIGO IN ('JA_BAIXADA', 'PAGO_DUAS_VEZES') ORDER BY t.LINHA) x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA
            WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO <> 'LIQUIDADO' AND p.SALDO <= 0;

            -- o que o banco recusou deixa de valer na remessa: pedido de baixa pode ir de novo
            SET @EtapaAtual = 'Pedidos recusados';
            SELECT @Esperado = COUNT(DISTINCT t.ID_BOLETO) FROM #T t WHERE t.ACAO = 'RECUSA_PEDIDO';
            UPDATE i SET i.ATIVO = 0, i.DT_ALTERACAO = @Agora, i.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Item i WHERE i.ATIVO = 1 AND i.MOVIMENTO = '02' AND EXISTS (SELECT 1 FROM #T t WHERE t.ID_BOLETO = i.ID_BOLETO AND t.ACAO = 'RECUSA_PEDIDO');
            IF @@ROWCOUNT <> @Esperado THROW 50001, N'Quantidade de pedidos recusados diferente da conferida.', 1;
            UPDATE i SET i.ATIVO = 0, i.DT_ALTERACAO = @Agora, i.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Item i WHERE i.ATIVO = 1 AND EXISTS (SELECT 1 FROM #T t WHERE t.ID_BOLETO = i.ID_BOLETO AND t.ACAO = 'RECUSAR');
            SET @Recusados += @Esperado;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        DROP TABLE IF EXISTS #T;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                         WHEN @Titulos = 0 THEN N'Retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N' gravado: o banco não informou nenhum boleto.'
                         ELSE N'Retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N' gravado: ' + CONVERT(NVARCHAR(10), @Registros) + CASE @Registros WHEN 1 THEN N' registrado' ELSE N' registrados' END
                            + CASE WHEN @Recusados > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Recusados) + CASE @Recusados WHEN 1 THEN N' recusado' ELSE N' recusados' END ELSE N'' END
                            + CASE WHEN @Baixados > 0 THEN N', ' + CONVERT(NVARCHAR(10), @Baixados) + CASE @Baixados WHEN 1 THEN N' baixado' ELSE N' baixados' END ELSE N'' END + N'.'
                            + CASE WHEN @Pagos > 0 THEN N' Pagamentos a baixar: ' + CONVERT(NVARCHAR(10), @Pagos) + N' (R$ ' + FORMAT(@TotalPagos, 'N2', 'pt-BR') + N').' ELSE N'' END
                            + CASE WHEN @DeFora > 0 THEN N' De fora do SisCMJ: ' + CONVERT(NVARCHAR(10), @DeFora) + N'.' ELSE N'' END
                            + CASE WHEN @Conferir > 0 THEN N' Para conferir: ' + CONVERT(NVARCHAR(10), @Conferir) + N'.' ELSE N'' END END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(CASE WHEN @Recusa = N'' THEN @Aviso ELSE N'' END AS NVARCHAR(400)) AS AVISO, @IdRetorno AS ID, CASE WHEN @Recusa = N'' THEN @Numero END AS NUMERO, @Titulos AS QTD_TITULOS, @Registros AS QTD_REGISTRADOS,
               @Recusados AS QTD_RECUSADOS, @Baixados AS QTD_BAIXADOS, @Pix AS QTD_PIX, @Pagos AS QTD_PAGOS, @TotalPagos AS VALOR_PAGOS, @Conferir AS QTD_CONFERIR, @DeFora AS QTD_DE_FORA;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        DROP TABLE IF EXISTS #T;
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o retorno do banco. Nada mudou; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, CAST(N'' AS NVARCHAR(400)) AS AVISO,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS INT) AS NUMERO, CAST(0 AS INT) AS QTD_TITULOS, CAST(0 AS INT) AS QTD_REGISTRADOS, CAST(0 AS INT) AS QTD_RECUSADOS, CAST(0 AS INT) AS QTD_BAIXADOS, CAST(0 AS INT) AS QTD_PIX,
               CAST(0 AS INT) AS QTD_PAGOS, CAST(0 AS DECIMAL(18,2)) AS VALOR_PAGOS, CAST(0 AS INT) AS QTD_CONFERIR, CAST(0 AS INT) AS QTD_DE_FORA;
    END CATCH;
END;
GO
