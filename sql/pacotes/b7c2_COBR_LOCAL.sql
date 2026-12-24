/*******************************************************************************
  Pacote      : B7c2 - boleto pela API do Sicredi: servico da fila (COBR_Api_Pedido_Capturar, _Resultado_Gravar e _Avisar v1.1, login recusado); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b7c1 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B7c2_Homologacao_Api_Login.sql, B7a, B7c1 e, com o rodar.cmd reaberto, sql/local/B7c2_Fila_Do_Comeco_Ao_Fim_LOCAL.sql.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pedido_Avisar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Avisar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Aviso por e-mail de falha na API do Sicredi (B7a, regra 7 aprovada pelo Celso em
                23/12/2026), ao grupo do parâmetro COBR_API_AVISO_GRUPO. Interna: chamada pela
                COBR_Api_Pedido_Resultado_Gravar.
                @Parou = 1: o pedido parou e espera alguém (um aviso por pedido e dia).
                @Parou = 0: falhas seguidas, ainda tentando (um aviso por empresa e dia).
                @Login = 1: o login não entrou, e todos os boletos da empresa esperam (um aviso por
                empresa e dia).
                Notificação não desfaz nada: erro registra e não relança.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
    v1.1 (24/12/2026) - @Login (B7c2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Avisar]
    @IdPedido  BIGINT,
    @Parou     BIT,
    @Login     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Avisar]';
    DECLARE @Grupo    VARCHAR(30)   = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('COBR_API_AVISO_GRUPO'), N''))));
    DECLARE @Sistema  NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;

    BEGIN TRY
        IF @Grupo = '' RETURN;
        SET @Para = SIS.fn_SIS_Emails_Do_Grupo(@Grupo);
        IF @Para = N''
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Grupo', 0, N'Aviso da API do Sicredi não enviado: o grupo de e-mail do parâmetro COBR_API_AVISO_GRUPO está sem destinatário.', 0, SYSDATETIME());
            RETURN;
        END;

        SELECT @Texto = N'<p>' + CASE WHEN @Parou = 1 THEN N'Um pedido ao Sicredi <b>parou</b> e precisa de alguém.'
                                      ELSE N'O sistema <b>não está conseguindo falar com o Sicredi</b>. Ele continua tentando sozinho.' END + N'</p>'
                      + N'<p>Empresa: ' + SIS.fn_SIS_Texto_HTML(b.BENEFICIARIO_NOME) + N'<br>Boleto: ' + b.NOSSO_NUMERO_TEXTO + N'<br>Cliente: ' + SIS.fn_SIS_Texto_HTML(b.PAGADOR_NOME)
                      + N'<br>Vencimento: ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + N'<br>Valor: ' + SIS.fn_SIS_Formatar_Moeda(b.VALOR)
                      + N'<br>Pedido: ' + CASE p.TIPO WHEN 'REGISTRAR' THEN N'registrar o boleto' ELSE N'baixar o boleto' END
                      + N'<br>Tentativas: ' + CONVERT(NVARCHAR(10), p.TENTATIVAS) + N'<br>Motivo: ' + SIS.fn_SIS_Texto_HTML(p.MENSAGEM) + N'</p>'
                      + CASE WHEN p.TIPO = 'REGISTRAR' THEN N'<p>O cliente ainda não pode receber este boleto.</p>' ELSE N'<p>O boleto pode continuar valendo no banco.</p>' END,
               @Assunto = LEFT(@Sistema + CASE WHEN @Parou = 1 THEN N' - Boleto parado no envio ao Sicredi: ' + b.NOSSO_NUMERO_TEXTO ELSE N' - Falha na comunicação com o Sicredi: ' + b.BENEFICIARIO_NOME END, 400),
               @Chave = CONCAT(N'BOLETO_API_', CASE WHEN @Parou = 1 THEN CONCAT(N'P', p.ID_API_PEDIDO) ELSE CONCAT(N'C', b.ID_CONVENIO) END, N'_', CONVERT(CHAR(8), SYSDATETIME(), 112))
        FROM COBR.Api_Pedido p INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO
        WHERE p.ID_API_PEDIDO = @IdPedido;
        IF @Texto IS NULL RETURN;

        IF @Login = 1
            SELECT @Texto = N'<p>O sistema <b>não está conseguindo entrar no Sicredi</b> com a conta desta empresa. Alguém precisa acertar.</p>'
                          + N'<p>Empresa: ' + SIS.fn_SIS_Texto_HTML(b.BENEFICIARIO_NOME) + N'<br>Cooperativa ' + b.COOPERATIVA + N', beneficiário ' + b.BENEFICIARIO
                          + N'<br>Boletos esperando: ' + CONVERT(NVARCHAR(10), (SELECT COUNT(DISTINCT x.ID_BOLETO) FROM COBR.Api_Pedido x INNER JOIN COBR.Boleto y ON y.ID_BOLETO = x.ID_BOLETO WHERE y.ID_CONVENIO = b.ID_CONVENIO AND x.STATUS IN ('PENDENTE', 'PROCESSANDO')))
                          + N'<br>Motivo: ' + SIS.fn_SIS_Texto_HTML(p.MENSAGEM) + N'</p>'
                          + N'<p>Depois do acerto, use o botão Testar conexão em Convênios de cobrança (COB-0002). Os boletos que esperam seguem sozinhos em até 10 minutos.</p>',
                   @Assunto = LEFT(@Sistema + N' - Login no Sicredi não funciona: ' + b.BENEFICIARIO_NOME, 400),
                   @Chave = CONCAT(N'BOLETO_API_L', b.ID_CONVENIO, N'_', CONVERT(CHAR(8), SYSDATETIME(), 112))
            FROM COBR.Api_Pedido p INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO
            WHERE p.ID_API_PEDIDO = @IdPedido;

        SET @Corpo = SIS.fn_SIS_Email_HTML(N'Boletos: comunicação com o Sicredi', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
        EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'BOLETO_API', @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Aviso', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pedido_Capturar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Capturar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Usada só pelo serviço do sistema (B7a). Em ordem:
                1) boleto com baixa pedida que com certeza nunca chegou ao banco: CANCELADO aqui
                   mesmo, sem falar com o banco (funciona também com a API parada);
                2) pedido preso em PROCESSANDO há mais de COBR_API_MINUTOS_PRESO: não se sabe se
                   chegou, então volta para a fila para consultar antes;
                3) com COBR_API_LIGADA = S, pega até @Quantidade pedidos no horário (UPDLOCK +
                   READPAST: dois serviços nunca pegam o mesmo) e marca PROCESSANDO. O boleto
                   que vai ser registrado passa a ENVIADO: daqui em diante só o banco diz se ele
                   existe. A baixa espera o registro terminar.
                Devolve uma linha por pedido: ACAO diz o que fazer (REGISTRAR, BAIXAR ou
                CONSULTAR) e AMBIENTE com qual Sicredi falar. Depois, o serviço chama
                COBR_Api_Pedido_Resultado_Gravar com o mesmo ID_REQUISICAO.
                @ComBaixa = 0: deixa na fila os pedidos de baixa (até o serviço saber baixar, B7d).
                @Agora só para teste.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
    v1.1 (24/12/2026) - @ComBaixa (B7c2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Capturar]
    @Servidor    NVARCHAR(128) = N'',
    @Quantidade  INT           = 20,
    @Agora       DATETIME2(0)  = NULL,
    @ComBaixa    BIT           = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    SET DEADLOCK_PRIORITY LOW;   -- na disputa com a tela, quem espera é a fila

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Capturar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Boletos que não chegaram ao banco';
    DECLARE @Minutos    INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_MINUTOS_PRESO'), 5);
    DECLARE @Pegos      TABLE (ID_API_PEDIDO BIGINT PRIMARY KEY, ID_BOLETO BIGINT, ACAO VARCHAR(10));
    DECLARE @Soltos     TABLE (ID_API_PEDIDO BIGINT PRIMARY KEY, TENTATIVAS INT, ACAO VARCHAR(10));

    BEGIN TRY
        SET @Agora      = ISNULL(@Agora, SYSDATETIME());
        SET @Quantidade = CASE WHEN ISNULL(@Quantidade, 0) NOT BETWEEN 1 AND 100 THEN 20 ELSE @Quantidade END;
        IF @Minutos < 2 SET @Minutos = 2;

        UPDATE b
           SET b.SITUACAO = 'CANCELADO', b.MOTIVO_SITUACAO = LEFT(N'Cancelado antes de chegar ao banco. ' + b.MOTIVO_SITUACAO, 400),
               b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = N'sistema'
        FROM COBR.Boleto b
        WHERE b.CANAL = 'API' AND b.SITUACAO = 'BAIXA_PEDIDA'
          AND EXISTS (SELECT 1 FROM COBR.Api_Pedido p WHERE p.ID_BOLETO = b.ID_BOLETO AND p.TIPO = 'REGISTRAR' AND p.STATUS IN ('PENDENTE', 'ERRO') AND p.TEVE_INCERTO = 0);

        SET @EtapaAtual = 'Pedidos presos';
        BEGIN TRANSACTION;
        UPDATE p
           SET p.STATUS = 'PENDENTE', p.CONSULTAR_ANTES = 1, p.TEVE_INCERTO = CASE WHEN p.ACAO = 'CONSULTAR' THEN p.TEVE_INCERTO ELSE 1 END,
               p.PROXIMA_TENTATIVA = @Agora, p.MENSAGEM = N'O serviço parou no meio do pedido: consultar o banco antes de repetir.', p.DT_ALTERACAO = @Agora
        OUTPUT inserted.ID_API_PEDIDO, inserted.TENTATIVAS, deleted.ACAO INTO @Soltos (ID_API_PEDIDO, TENTATIVAS, ACAO)
        FROM COBR.Api_Pedido p WITH (UPDLOCK, READPAST, ROWLOCK)
        WHERE p.STATUS = 'PROCESSANDO' AND p.DT_CAPTURA < DATEADD(MINUTE, -@Minutos, @Agora);

        INSERT INTO COBR.Api_Pedido_Log (ID_API_PEDIDO, TENTATIVA, ACAO, RESULTADO, MENSAGEM)
        SELECT s.ID_API_PEDIDO, s.TENTATIVAS, s.ACAO, 'PRESO', N'O serviço parou no meio do pedido.' FROM @Soltos s;
        COMMIT TRANSACTION;

        IF SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA') = 1
        BEGIN
            SET @EtapaAtual = 'Captura';
            BEGIN TRANSACTION;
            WITH c AS
            (
                SELECT TOP (@Quantidade) p.*
                FROM COBR.Api_Pedido p WITH (UPDLOCK, READPAST, ROWLOCK)
                INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO
                WHERE p.STATUS = 'PENDENTE' AND p.PROXIMA_TENTATIVA <= @Agora AND (p.TIPO = 'REGISTRAR' OR ISNULL(@ComBaixa, 1) = 1)
                  AND (   (p.TIPO = 'REGISTRAR' AND (p.CONSULTAR_ANTES = 1 OR b.SITUACAO <> 'BAIXA_PEDIDA'))
                       OR (p.TIPO = 'BAIXAR' AND NOT EXISTS (SELECT 1 FROM COBR.Api_Pedido r WHERE r.ID_BOLETO = p.ID_BOLETO AND r.TIPO = 'REGISTRAR' AND r.STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO'))))
                ORDER BY p.PROXIMA_TENTATIVA, p.ID_API_PEDIDO
            )
            UPDATE c
               SET c.STATUS = 'PROCESSANDO', c.TENTATIVAS = c.TENTATIVAS + 1, c.DT_CAPTURA = @Agora, c.SERVIDOR = LEFT(ISNULL(@Servidor, N''), 128),
                   c.ID_REQUISICAO = NEWID(), c.ACAO = CASE WHEN c.CONSULTAR_ANTES = 1 THEN 'CONSULTAR' ELSE c.TIPO END, c.DT_ALTERACAO = @Agora
            OUTPUT inserted.ID_API_PEDIDO, inserted.ID_BOLETO, inserted.ACAO INTO @Pegos (ID_API_PEDIDO, ID_BOLETO, ACAO);

            UPDATE b
               SET b.SITUACAO = 'ENVIADO', b.MOTIVO_SITUACAO = N'Enviado ao Sicredi pela API.', b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = N'sistema'
            FROM COBR.Boleto b INNER JOIN @Pegos g ON g.ID_BOLETO = b.ID_BOLETO
            WHERE g.ACAO = 'REGISTRAR' AND b.SITUACAO = 'EMITIDO';
            COMMIT TRANSACTION;
        END;

        SET @EtapaAtual = 'Retorno';
        SELECT p.ID_API_PEDIDO, p.ID_REQUISICAO, p.TIPO, p.ACAO, p.TENTATIVAS, b.ID_BOLETO, b.ID_CONVENIO, COBR.fn_COBR_Api_Ambiente(b.HOMOLOGACAO) AS AMBIENTE,
               b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.NOSSO_NUMERO, b.SEU_NUMERO
        FROM @Pegos g
        INNER JOIN COBR.Api_Pedido p ON p.ID_API_PEDIDO = g.ID_API_PEDIDO
        INNER JOIN COBR.Boleto b     ON b.ID_BOLETO = p.ID_BOLETO
        ORDER BY p.ID_API_PEDIDO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pedido_Resultado_Gravar.sql
-- =============================================================================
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

PRINT N'Pacote b7c2 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
