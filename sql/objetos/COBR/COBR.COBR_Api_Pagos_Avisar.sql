/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Avisar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Aviso por e-mail quando o sistema não consegue perguntar ao Sicredi o que foi pago (B7e,
                regra 7 aprovada pelo Celso em 23/12/2026), ao grupo do parâmetro COBR_API_AVISO_GRUPO.
                Interna: chamada pela COBR_Api_Pagos_Concluir. Um por empresa e dia.
                @Login = 1: o login não entrou (mesma chave do aviso dos pedidos: sai um só por dia).
                Notificação não desfaz nada: erro registra e não relança.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Avisar]
    @IdConvenio  INT,
    @Login       BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Avisar]';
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

        SELECT @Texto = CASE WHEN @Login = 1 THEN N'<p>O sistema <b>não está conseguindo entrar no Sicredi</b> com a conta desta empresa. Alguém precisa acertar.</p>'
                             ELSE N'<p>O sistema <b>não está conseguindo ver no Sicredi quais boletos foram pagos</b>. Ele continua tentando sozinho.</p>' END
                      + N'<p>Empresa: ' + SIS.fn_SIS_Texto_HTML(e.RAZAO_SOCIAL) + N'<br>Cooperativa ' + v.COOPERATIVA + N', beneficiário ' + v.BENEFICIARIO
                      + N'<br>Última consulta certa: ' + ISNULL(CONVERT(NVARCHAR(10), a.DT_ULTIMA_CERTA, 103) + N' às ' + CONVERT(NVARCHAR(5), a.DT_ULTIMA_CERTA, 108), N'nenhuma')
                      + N'<br>Motivo: ' + SIS.fn_SIS_Texto_HTML(a.MENSAGEM) + N'</p>'
                      + CASE WHEN @Login = 1 THEN N'<p>Depois do acerto, use o botão Testar conexão em Convênios de cobrança (COB-0002). O sistema volta sozinho em até 10 minutos.</p>' ELSE N'' END
                      + N'<p>Enquanto isso, os boletos pagos continuam em aberto no contas a receber. Nenhum pagamento se perde: eles entram quando a consulta voltar.</p>',
               @Assunto = LEFT(@Sistema + CASE WHEN @Login = 1 THEN N' - Login no Sicredi não funciona: ' ELSE N' - Falha ao consultar boletos pagos no Sicredi: ' END + e.RAZAO_SOCIAL, 400),
               @Chave = CONCAT(CASE WHEN @Login = 1 THEN N'BOLETO_API_L' ELSE N'BOLETO_API_G' END, v.ID_CONVENIO, N'_', CONVERT(CHAR(8), SYSDATETIME(), 112))
        FROM COBR.Api_Pagos a
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = a.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE a.ID_CONVENIO = @IdConvenio;
        IF @Texto IS NULL RETURN;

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
