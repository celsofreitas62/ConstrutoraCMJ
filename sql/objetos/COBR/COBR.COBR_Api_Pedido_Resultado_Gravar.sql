/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Resultado_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Aplica a resposta do Sicredi a um pedido capturado (B7a). Usada só pelo serviço.
                @Resultado:
                  REGISTRADO   o banco tem o boleto (resposta do registro ou da consulta);
                  ACEITO       pedido de baixa recebido: o banco conclui depois, falta confirmar;
                  EM_CARTEIRA, LIQUIDADO, BAIXADO  o que a consulta mostrou;
                  RECUSADO     regra do banco (400 ou 422), com o motivo;
                  NAO_EXISTE   a consulta não achou o boleto;
                  INCERTO      sem resposta certa (tempo esgotado, erro do banco): pode ter chegado;
                  NAO_ENVIADO  com certeza não chegou (sem internet, limite de pedidos);
                  SEM_LOGIN    o banco não aceitou o login, ou falta a credencial (regra 7): nada
                               foi enviado. Não gasta tentativa, volta em 10 minutos e avisa por
                               e-mail, um por empresa e dia. Repetido, não enche o log.
                Regras aprovadas pelo Celso em 23/12/2026: sem resposta certa, consulta antes de
                repetir; recusa mostra o motivo e libera a parcela. Recusa depois de uma tentativa
                incerta também é conferida, porque o boleto pode ter entrado na primeira.
                Dados do banco diferentes dos nossos: não vira REGISTRADO; para e avisa.
                Espera entre tentativas: 2, 4, 8, 16, 32 e depois 60 minutos. Passou de
                COBR_API_TENTATIVAS_MAX: ERRO e e-mail. Baixa aceita é confirmada de hora em hora,
                por até 3 dias.
                Pagamento (LIQUIDADO) não é baixado aqui: é o B7e.
                Devolve 1 linha: SUCESSO, MENSAGEM, STATUS, SITUACAO (do boleto).
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
    v1.1 (24/12/2026) - Resultado SEM_LOGIN (B7c2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Resultado_Gravar]
    @IdPedido        BIGINT,
    @IdRequisicao    UNIQUEIDENTIFIER,
    @Resultado       VARCHAR(12),
    @HttpStatus      INT            = 0,
    @Mensagem        NVARCHAR(400)  = N'',
    @NossoNumero     VARCHAR(20)    = '',
    @LinhaDigitavel  VARCHAR(60)    = '',
    @PixCopiaCola    NVARCHAR(500)  = N'',
    @Agora           DATETIME2(0)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Resultado_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Max        INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_TENTATIVAS_MAX'), 10);
    DECLARE @AvisoCom   INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_FALHAS_AVISO'), 3);
    DECLARE @IdBoleto BIGINT, @Situacao VARCHAR(12), @Homologa BIT, @Hibrido BIT, @NossoBol CHAR(9), @LinhaBol CHAR(47), @MotivoBol NVARCHAR(400);
    DECLARE @Tipo VARCHAR(10), @Acao VARCHAR(10), @Status VARCHAR(12), @Consultar BIT, @Teve BIT, @Recusa NVARCHAR(400), @Aceite DATETIME2(0), @Tentativas INT, @Req UNIQUEIDENTIFIER;
    DECLARE @Nova VARCHAR(12) = '', @Novo VARCHAR(12) = 'PENDENTE', @Espera INT = 0, @Motivo NVARCHAR(400) = N'', @Falha BIT = 0, @Parou BIT = 0;

    BEGIN TRY
        SET @Agora          = ISNULL(@Agora, SYSDATETIME());
        SET @Resultado      = UPPER(LTRIM(RTRIM(ISNULL(@Resultado, ''))));
        SET @Mensagem       = LEFT(LTRIM(RTRIM(ISNULL(@Mensagem, N''))), 400);
        SET @NossoNumero    = REPLACE(REPLACE(REPLACE(ISNULL(@NossoNumero, ''), '/', ''), '-', ''), ' ', '');
        SET @LinhaDigitavel = REPLACE(REPLACE(ISNULL(@LinhaDigitavel, ''), '.', ''), ' ', '');
        SET @PixCopiaCola   = LTRIM(RTRIM(ISNULL(@PixCopiaCola, N'')));
        IF @Resultado NOT IN ('REGISTRADO', 'ACEITO', 'EM_CARTEIRA', 'LIQUIDADO', 'BAIXADO', 'RECUSADO', 'NAO_EXISTE', 'INCERTO', 'NAO_ENVIADO', 'SEM_LOGIN')
            THROW 50001, N'Resultado da API desconhecido.', 1;

        BEGIN TRANSACTION;
        SELECT @IdBoleto = p.ID_BOLETO FROM COBR.Api_Pedido p WHERE p.ID_API_PEDIDO = @IdPedido;
        -- mesma ordem da tela: primeiro o boleto, depois o pedido
        SELECT @Situacao = b.SITUACAO, @Homologa = b.HOMOLOGACAO, @Hibrido = b.HIBRIDO, @NossoBol = b.NOSSO_NUMERO, @LinhaBol = b.LINHA_DIGITAVEL, @MotivoBol = b.MOTIVO_SITUACAO
        FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO = @IdBoleto;
        SELECT @Tipo = p.TIPO, @Acao = p.ACAO, @Status = p.STATUS, @Consultar = p.CONSULTAR_ANTES, @Teve = p.TEVE_INCERTO, @Recusa = p.RECUSA_BANCO,
               @Aceite = p.DT_ACEITE, @Tentativas = p.TENTATIVAS, @Req = p.ID_REQUISICAO
        FROM COBR.Api_Pedido p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_API_PEDIDO = @IdPedido;

        IF ISNULL(@Status, '') <> 'PROCESSANDO' OR @Req <> @IdRequisicao OR @IdRequisicao IS NULL
        BEGIN
            COMMIT TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este pedido não está mais esperando esta resposta.' AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(ISNULL(@Status, '') AS VARCHAR(12)) AS STATUS, CAST(ISNULL(@Situacao, '') AS VARCHAR(12)) AS SITUACAO;
            RETURN;
        END;

        INSERT INTO COBR.Api_Pedido_Log (ID_API_PEDIDO, TENTATIVA, ACAO, RESULTADO, HTTP_STATUS, MENSAGEM)
        SELECT @IdPedido, @Tentativas, @Acao, @Resultado, ISNULL(@HttpStatus, 0), @Mensagem
        WHERE @Resultado <> 'SEM_LOGIN'
           OR NOT EXISTS (SELECT 1 FROM (SELECT TOP (1) l.RESULTADO, l.MENSAGEM FROM COBR.Api_Pedido_Log l WHERE l.ID_API_PEDIDO = @IdPedido ORDER BY l.ID_API_PEDIDO_LOG DESC) u
                          WHERE u.RESULTADO = 'SEM_LOGIN' AND u.MENSAGEM = @Mensagem);

        SET @EtapaAtual = 'Regras';
        -- respostas que não combinam com a pergunta não decidem nada
        IF @Acao = 'CONSULTAR' AND @Resultado IN ('RECUSADO', 'ACEITO') SET @Resultado = 'NAO_ENVIADO';
        IF @Acao <> 'CONSULTAR' AND @Resultado IN ('NAO_EXISTE', 'EM_CARTEIRA', 'LIQUIDADO') SET @Resultado = 'INCERTO';
        IF (@Acao = 'REGISTRAR' AND @Resultado = 'ACEITO') OR (@Acao = 'BAIXAR' AND @Resultado = 'REGISTRADO') SET @Resultado = 'INCERTO';
        IF @Tipo = 'REGISTRAR' AND @Resultado IN ('EM_CARTEIRA', 'LIQUIDADO') SET @Resultado = 'REGISTRADO';
        IF @Tipo = 'BAIXAR' AND @Resultado = 'REGISTRADO' SET @Resultado = 'EM_CARTEIRA';
        IF @Tipo = 'REGISTRAR' AND @Resultado = 'REGISTRADO' AND @NossoNumero = '' AND @Homologa = 0 SET @Resultado = 'INCERTO';

        IF @Resultado = 'SEM_LOGIN'
            SELECT @Espera = 10, @Mensagem = CASE WHEN @Mensagem = N'' THEN N'O sistema não conseguiu entrar no Sicredi.' ELSE @Mensagem END;
        ELSE IF @Resultado IN ('INCERTO', 'NAO_ENVIADO')
        BEGIN
            SELECT @Falha = 1, @Espera = CASE WHEN @Tentativas >= 6 THEN 60 ELSE POWER(2, @Tentativas) END;
            IF @Resultado = 'INCERTO'
                SELECT @Consultar = 1, @Teve = CASE WHEN @Acao = 'CONSULTAR' THEN @Teve ELSE 1 END;
            IF @Mensagem = N'' SET @Mensagem = CASE @Resultado WHEN 'INCERTO' THEN N'O Sicredi não deu uma resposta certa.' ELSE N'Não foi possível falar com o Sicredi.' END;
            IF @Tentativas >= @Max SELECT @Novo = 'ERRO', @Parou = 1;
        END;
        ELSE IF @Resultado = 'BAIXADO'
            SELECT @Novo = 'CONCLUIDO', @Nova = 'BAIXADO', @Motivo = N'Baixa confirmada pelo Sicredi.';
        ELSE IF @Tipo = 'REGISTRAR'
        BEGIN
            IF @Resultado = 'REGISTRADO' AND @Homologa = 0 AND (@NossoNumero <> @NossoBol OR (@LinhaDigitavel <> '' AND @LinhaDigitavel <> @LinhaBol))
                SELECT @Novo = 'ERRO', @Parou = 1, @Consultar = 1, @Teve = 1,
                       @Mensagem = LEFT(N'O Sicredi respondeu com dados diferentes dos deste boleto (nosso número ' + @NossoNumero + N'). Não envie ao cliente e confira com o banco.', 400);
            ELSE IF @Resultado = 'REGISTRADO'
                SELECT @Novo = 'CONCLUIDO', @Nova = CASE WHEN @Situacao = 'BAIXA_PEDIDA' THEN '' ELSE 'REGISTRADO' END,
                       @Motivo = N'Registrado no Sicredi pela API.' + CASE WHEN @Hibrido = 1 AND @PixCopiaCola = N'' THEN N' Veio sem o QR Code PIX.' ELSE N'' END;
            ELSE IF @Resultado = 'RECUSADO' AND @Teve = 1
                SELECT @Consultar = 1, @Espera = 2, @Recusa = CASE WHEN @Mensagem = N'' THEN N'Recusado pelo Sicredi.' ELSE @Mensagem END;
            ELSE IF @Resultado = 'RECUSADO' OR @Recusa <> N''
                SELECT @Novo = 'RECUSADO', @Nova = CASE WHEN @Situacao = 'BAIXA_PEDIDA' THEN 'CANCELADO' ELSE 'RECUSADO' END,
                       @Mensagem = CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Mensagem = N'' THEN N'Recusado pelo Sicredi.' ELSE @Mensagem END,
                       @Motivo = LEFT(N'Sicredi: ' + CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Mensagem = N'' THEN N'recusado, sem dizer o motivo.' ELSE @Mensagem END, 400);
            ELSE IF @Situacao = 'BAIXA_PEDIDA'   -- NAO_EXISTE
                SELECT @Novo = 'CANCELADO', @Nova = 'CANCELADO', @Motivo = LEFT(N'O Sicredi não tem este boleto. ' + @MotivoBol, 400);
            ELSE
                SELECT @Consultar = 0;           -- NAO_EXISTE: agora pode mandar de novo
        END;
        ELSE   -- BAIXAR
        BEGIN
            IF @Resultado = 'ACEITO'
                SELECT @Aceite = @Agora, @Consultar = 1, @Espera = 10, @Recusa = N'';
            ELSE IF @Resultado = 'LIQUIDADO'
                SELECT @Novo = 'CONCLUIDO', @Mensagem = N'O boleto foi pago antes da baixa.';
            ELSE IF @Resultado = 'RECUSADO' AND @Recusa = N''
                SELECT @Consultar = 1, @Espera = 2, @Recusa = CASE WHEN @Mensagem = N'' THEN N'Baixa recusada pelo Sicredi.' ELSE @Mensagem END;
            ELSE IF @Resultado = 'EM_CARTEIRA' AND @Aceite >= DATEADD(DAY, -3, @Agora)
                SELECT @Espera = 60, @Mensagem = N'Baixa aceita: falta o Sicredi concluir.';
            ELSE IF @Resultado = 'EM_CARTEIRA' AND @Aceite IS NULL AND @Recusa = N''
                SELECT @Consultar = 0;
            ELSE
                SELECT @Novo = 'ERRO', @Parou = 1,
                       @Mensagem = LEFT(CASE WHEN @Resultado = 'NAO_EXISTE' THEN N'O Sicredi não achou este boleto para baixar.'
                                             WHEN @Recusa <> N'' THEN N'O Sicredi recusou a baixa: ' + @Recusa
                                             WHEN @Resultado = 'RECUSADO' THEN N'O Sicredi recusou a baixa: ' + @Mensagem
                                             ELSE N'O Sicredi aceitou a baixa, mas o boleto continua valendo depois de 3 dias.' END, 400);
        END;

        SET @EtapaAtual = 'Gravação';
        UPDATE p
           SET p.STATUS = @Novo, p.CONSULTAR_ANTES = @Consultar, p.TEVE_INCERTO = @Teve, p.RECUSA_BANCO = @Recusa, p.DT_ACEITE = @Aceite,
               p.TENTATIVAS = CASE WHEN @Resultado = 'ACEITO' THEN 0 WHEN @Resultado = 'SEM_LOGIN' AND p.TENTATIVAS > 0 THEN p.TENTATIVAS - 1 WHEN @Tipo = 'BAIXAR' AND @Resultado = 'EM_CARTEIRA' AND @Aceite IS NOT NULL THEN 0 ELSE p.TENTATIVAS END,
               p.PROXIMA_TENTATIVA = DATEADD(MINUTE, @Espera, @Agora), p.MENSAGEM = @Mensagem,
               p.DT_CONCLUSAO = CASE WHEN @Novo IN ('CONCLUIDO', 'RECUSADO', 'CANCELADO') THEN @Agora ELSE NULL END, p.DT_ALTERACAO = @Agora, p.USUARIO_ALTERACAO = N'sistema'
        FROM COBR.Api_Pedido p WHERE p.ID_API_PEDIDO = @IdPedido;

        -- boleto encerrado no meio do caminho (ex.: recebido) não volta
        IF @Situacao IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
            UPDATE b
               SET b.SITUACAO        = CASE WHEN @Nova <> '' THEN @Nova ELSE b.SITUACAO END,
                   b.MOTIVO_SITUACAO = CASE WHEN @Nova <> '' THEN @Motivo ELSE b.MOTIVO_SITUACAO END,
                   b.PIX_COPIA_COLA  = CASE WHEN @Tipo = 'REGISTRAR' AND @Novo = 'CONCLUIDO' AND @PixCopiaCola <> N'' THEN @PixCopiaCola ELSE b.PIX_COPIA_COLA END,
                   b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = N'sistema'
            FROM COBR.Boleto b
            WHERE b.ID_BOLETO = @IdBoleto AND (@Nova <> '' OR (@Tipo = 'REGISTRAR' AND @Novo = 'CONCLUIDO' AND @PixCopiaCola <> N''));
        COMMIT TRANSACTION;

        SET @EtapaAtual = 'Aviso';
        IF @Parou = 1 OR (@Falha = 1 AND @Tentativas = @AvisoCom)
            EXEC COBR.COBR_Api_Pedido_Avisar @IdPedido = @IdPedido, @Parou = @Parou;
        IF @Resultado = 'SEM_LOGIN'
            EXEC COBR.COBR_Api_Pedido_Avisar @IdPedido = @IdPedido, @Parou = 0, @Login = 1;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @Novo AS STATUS,
               (SELECT b.SITUACAO FROM COBR.Boleto b WHERE b.ID_BOLETO = @IdBoleto) AS SITUACAO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
