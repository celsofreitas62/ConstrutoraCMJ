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
