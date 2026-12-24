/*******************************************************************************
  Objeto      : [FIN].[FIN_Conferencia_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Rotina CONFERENCIA_DIARIA (P25; todo dia às 07:10):
                roda a conferência e manda um e-mail ao grupo FIN_CONF_AVISO_GRUPO
                só com os casos ABERTOS que ainda não saíram em e-mail (até 50 na
                lista) e o total pendente. Sem caso novo, ou com o parâmetro
                vazio, não manda. Se a conferência falhar, a rotina termina com
                erro e aparece no resumo diário do sistema.
                @Hoje e @bRunLocal só para teste (regra 36: no LOCAL não marca o
                caso como avisado).
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Conferencia_Processar]
    @bRunLocal  BIT  = NULL,
    @Hoje       DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);
    SET @Hoje      = ISNULL(@Hoje, CAST(SYSDATETIME() AS DATE));

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Conferencia_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Conferência';
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @Grupo      VARCHAR(30)   = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_CONF_AVISO_GRUPO'), N''))));
    DECLARE @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT, @Tab NVARCHAR(MAX);
    DECLARE @Qtd INT, @Erros INT, @Abertos INT, @Max INT = 50;
    DECLARE @d TABLE (ID BIGINT NOT NULL PRIMARY KEY, ORDEM INT NOT NULL, NOME NVARCHAR(100), GRAVIDADE VARCHAR(10), DATA DATE, DESCRICAO NVARCHAR(400), VALOR DECIMAL(18,2));

    BEGIN TRY
        EXEC FIN.FIN_Conferencia_Executar @Origem = 'AGENDA', @Usuario = N'sistema', @Hoje = @Hoje, @QtdAbertos = @Abertos OUTPUT;
        IF @Grupo = '' RETURN;

        SET @EtapaAtual = 'Casos novos';
        INSERT INTO @d (ID, ORDEM, NOME, GRAVIDADE, DATA, DESCRICAO, VALOR)
        SELECT c.ID_CONFERENCIA_CASO, ROW_NUMBER() OVER (ORDER BY CASE r.GRAVIDADE WHEN 'ERRO' THEN 0 ELSE 1 END, r.ORDEM, c.DATA, c.ID_CONFERENCIA_CASO), r.NOME, r.GRAVIDADE, c.DATA, c.DESCRICAO, c.VALOR
        FROM FIN.Conferencia_Caso c
        INNER JOIN FIN.fn_FIN_Conferencia_Regras() r ON r.CODIGO = c.REGRA
        WHERE c.SITUACAO = 'ABERTO' AND c.DT_AVISO IS NULL;
        SELECT @Qtd = COUNT(*), @Erros = ISNULL(SUM(CASE WHEN GRAVIDADE = 'ERRO' THEN 1 ELSE 0 END), 0) FROM @d;
        IF @Qtd = 0 RETURN;

        SET @Para = SIS.fn_SIS_Emails_Do_Grupo(@Grupo);
        IF @Para = N''
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, 0, N'Conferência diária não enviada: o grupo de e-mail do parâmetro FIN_CONF_AVISO_GRUPO está sem destinatário.', 0, SYSDATETIME());
            RETURN;
        END;

        SET @EtapaAtual = 'E-mail';
        SELECT @Tab = STRING_AGG(CAST(N'<tr' + CASE WHEN d.ORDEM % 2 = 0 THEN N' style="background:#f5f5f5"' ELSE N'' END + N'><td><b>' + SIS.fn_SIS_Texto_HTML(d.NOME) + N'</b><br>' + SIS.fn_SIS_Texto_HTML(d.DESCRICAO)
                                      + N'</td><td align="center">' + ISNULL(CONVERT(NVARCHAR(10), d.DATA, 103), N'') + N'</td><td align="right">' + ISNULL(SIS.fn_SIS_Formatar_Moeda(d.VALOR), N'') + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                      WITHIN GROUP (ORDER BY d.ORDEM)
        FROM @d d WHERE d.ORDEM <= @Max;
        SET @Texto = N'<p>A conferência dos lançamentos achou <b>' + CONVERT(NVARCHAR(10), @Qtd) + N' caso(s) novo(s)</b>. Nada foi mudado: confira cada um.</p>'
                   + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>O que conferir</th><th>Data</th><th>Valor</th></tr>' + ISNULL(@Tab, N'') + N'</table>'
                   + CASE WHEN @Qtd > @Max THEN N'<p>E mais ' + CONVERT(NVARCHAR(10), @Qtd - @Max) + N' na tela.</p>' ELSE N'' END
                   + N'<p>Para resolver: abra <b>Financeiro › Conferência diária</b> (FIN-0017). O que for corrigido sai sozinho; se o caso for normal, marque <b>Ignorar</b> e ele não volta.</p>'
                   + N'<p>Total em aberto: ' + CONVERT(NVARCHAR(10), @Abertos) + N'. Cada caso sai no e-mail uma vez só.</p>';
        SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Conferência diária dos lançamentos', CASE WHEN @Erros > 0 THEN 'ALERTA' ELSE 'INFO' END, @Texto, @NomeProc, @Grupo, 0);
        SET @Assunto = LEFT(@Sistema + N' - Conferência diária de ' + CONVERT(NVARCHAR(10), @Hoje, 103) + N': ' + CONVERT(NVARCHAR(10), @Qtd) + N' caso(s) novo(s)', 400);
        SET @Chave   = N'CONFERENCIA_DIARIA_' + CONVERT(NVARCHAR(8), @Hoje, 112) + N'_' + CONVERT(NVARCHAR(20), (SELECT MAX(ID) FROM @d))
                     + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
        EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'CONFERENCIA_DIARIA',
             @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;

        IF @bRunLocal = 0 AND @IdEmail IS NOT NULL
            UPDATE c SET c.DT_AVISO = SYSDATETIME() FROM FIN.Conferencia_Caso c INNER JOIN @d d ON d.ID = c.ID_CONFERENCIA_CASO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
