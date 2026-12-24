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
