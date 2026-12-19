/*******************************************************************************
  Objeto      : [SIS].[SIS_Saude_Diaria_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Rotina agendada SAUDE_DIARIA (todo dia às 07:30; sugestão do
                Claude aprovada pelo Celso para a virada de 21/12/2026): um
                e-mail por dia para o grupo SAUDE_DIARIA_GRUPO (padrão
                SISTEMA_AVISO: o administrador geral e a administradora do
                sistema) com o que aconteceu nas últimas 24 horas:
                  - erros registrados (SIS.Log_Erro), por rotina/tela;
                  - rotinas que terminaram com erro;
                  - e-mails que não saíram (ERRO);
                  - conciliação: linhas do extrato pendentes por conta que
                    concilia (só depois do saldo inicial) e as baixas
                    automáticas do dia anterior.
                Assunto com "tudo certo" ou "atenção". SAUDE_DIARIA_SEM_NOVIDADE
                = N: sem erro nenhum, não manda. @Hoje e @bRunLocal só para
                teste (regra 36; no LOCAL a chave do e-mail não se repete).
  Changelog:
    v1.0 (19/12/2026) - Criação (antes da versão 3.5).
  Homologação (LOCAL): ver sql/testes/SIS/V35_Homologacao_Saude_Diaria.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Saude_Diaria_Processar]
    @bRunLocal  BIT  = NULL,
    @Hoje       DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);
    SET @Hoje      = ISNULL(@Hoje, CAST(SYSDATETIME() AS DATE));

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Saude_Diaria_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Levantamento';
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @SemNovidade BIT = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('SAUDE_DIARIA_SEM_NOVIDADE'), N'S')) = N'N' THEN 0 ELSE 1 END;
    DECLARE @Ate        DATETIME2(0)  = CASE WHEN @Hoje = CAST(SYSDATETIME() AS DATE) THEN SYSDATETIME() ELSE DATEADD(DAY, 1, CAST(@Hoje AS DATETIME2(0))) END;
    DECLARE @De         DATETIME2(0)  = DATEADD(HOUR, -24, @Ate);
    DECLARE @Grupo VARCHAR(30), @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;
    DECLARE @QtdErros INT = 0, @QtdRotinas INT = 0, @QtdEmails INT = 0, @QtdPend INT = 0, @QtdAuto INT = 0;
    DECLARE @TabErros NVARCHAR(MAX), @TabRotinas NVARCHAR(MAX), @TabPend NVARCHAR(MAX);

    BEGIN TRY
        SELECT @QtdErros = COUNT(*) FROM SIS.Log_Erro WITH (NOLOCK) WHERE DT_ERRO >= @De AND DT_ERRO < @Ate;
        SELECT @TabErros = STRING_AGG(CAST(N'<tr><td>' + SIS.fn_SIS_Texto_HTML(x.ROTINA) + N'</td><td align="right">' + CAST(x.QTD AS NVARCHAR(10))
                                           + N'</td><td>' + SIS.fn_SIS_Texto_HTML(LEFT(x.MSG, 200)) + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                           WITHIN GROUP (ORDER BY x.QTD DESC, x.ROTINA)
        FROM (SELECT TOP 10 LEFT(ISNULL(e.ROTINA, N''), 150) AS ROTINA, COUNT(*) AS QTD,
                     (SELECT TOP 1 e2.MENSAGEM FROM SIS.Log_Erro e2 WITH (NOLOCK)
                      WHERE ISNULL(e2.ROTINA, N'') = ISNULL(e.ROTINA, N'') AND e2.DT_ERRO >= @De AND e2.DT_ERRO < @Ate ORDER BY e2.DT_ERRO DESC) AS MSG
              FROM SIS.Log_Erro e WITH (NOLOCK)
              WHERE e.DT_ERRO >= @De AND e.DT_ERRO < @Ate
              GROUP BY e.ROTINA
              ORDER BY COUNT(*) DESC) x;

        SELECT @QtdRotinas = COUNT(*) FROM SIS.Rotina_Execucao x WITH (NOLOCK) WHERE x.RESULTADO = 'ERRO' AND x.DT_INICIO >= @De AND x.DT_INICIO < @Ate;
        SELECT @TabRotinas = STRING_AGG(CAST(N'<li>' + SIS.fn_SIS_Texto_HTML(r.NOME) + N': ' + CAST(z.QTD AS NVARCHAR(10)) + N' vez(es)</li>' AS NVARCHAR(MAX)), N'')
        FROM (SELECT x.ID_ROTINA, COUNT(*) AS QTD FROM SIS.Rotina_Execucao x WITH (NOLOCK)
              WHERE x.RESULTADO = 'ERRO' AND x.DT_INICIO >= @De AND x.DT_INICIO < @Ate GROUP BY x.ID_ROTINA) z
        INNER JOIN SIS.Rotina r WITH (NOLOCK) ON r.ID_ROTINA = z.ID_ROTINA;

        SELECT @QtdEmails = COUNT(*) FROM SIS.Email_Fila f WITH (NOLOCK) WHERE f.STATUS = 'ERRO' AND f.DT_CRIACAO >= @De AND f.DT_CRIACAO < @Ate;

        SET @EtapaAtual = 'Conciliação';
        SELECT @QtdPend = ISNULL(SUM(z.QTD), 0),
               @TabPend = STRING_AGG(CAST(N'<tr><td>' + SIS.fn_SIS_Texto_HTML(z.CONTA) + N'</td><td align="right">' + CAST(z.QTD AS NVARCHAR(10))
                                          + N'</td><td>' + CONVERT(NVARCHAR(10), z.MAIS_ANTIGA, 103) + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                          WITHIN GROUP (ORDER BY z.QTD DESC)
        FROM (SELECT c.DESCRICAO AS CONTA, COUNT(*) AS QTD, MIN(l.DT_LANCAMENTO) AS MAIS_ANTIGA
              FROM BANCO.Extrato_Linha l WITH (NOLOCK)
              INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
              WHERE l.SITUACAO = 'PENDENTE' AND c.CONCILIA = 1 AND c.ATIVO = 1
                AND (c.DT_SALDO_INICIAL IS NULL OR l.DT_LANCAMENTO >= c.DT_SALDO_INICIAL)
              GROUP BY c.DESCRICAO) z;
        SELECT @QtdAuto = COUNT(*) FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        WHERE l.BAIXA_AUTO = 1 AND l.SITUACAO = 'CONCILIADA' AND l.DT_SITUACAO >= @De AND l.DT_SITUACAO < @Ate;

        IF @SemNovidade = 0 AND @QtdErros + @QtdRotinas + @QtdEmails = 0
            RETURN;

        SET @EtapaAtual = 'E-mail';
        SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('SAUDE_DIARIA_GRUPO'), N''))));
        SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;
        IF @Para = N''
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, 0, N'Resumo diário não enviado: o grupo de e-mail do parâmetro SAUDE_DIARIA_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
            RETURN;
        END;

        SET @Texto = N'<p>Resumo das últimas 24 horas (de ' + CONVERT(NVARCHAR(10), @De, 103) + N' ' + LEFT(CONVERT(NVARCHAR(8), @De, 108), 5)
                   + N' a ' + CONVERT(NVARCHAR(10), @Ate, 103) + N' ' + LEFT(CONVERT(NVARCHAR(8), @Ate, 108), 5) + N').</p>'
                   + N'<ul><li><b>Erros registrados:</b> ' + CAST(@QtdErros AS NVARCHAR(10)) + N'</li>'
                   + N'<li><b>Rotinas com erro:</b> ' + CAST(@QtdRotinas AS NVARCHAR(10)) + N'</li>'
                   + N'<li><b>E-mails que não saíram:</b> ' + CAST(@QtdEmails AS NVARCHAR(10)) + N'</li>'
                   + N'<li><b>Baixas automáticas na conciliação:</b> ' + CAST(@QtdAuto AS NVARCHAR(10)) + N'</li>'
                   + N'<li><b>Linhas do extrato pendentes de conciliar:</b> ' + CAST(@QtdPend AS NVARCHAR(10)) + N'</li></ul>'
                   + CASE WHEN @QtdErros > 0 THEN N'<p><b>Erros por rotina ou tela</b> (os 10 mais frequentes; detalhe em Sistema › Log de erros):</p>'
                          + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Onde</th><th>Vezes</th><th>Último erro</th></tr>'
                          + ISNULL(@TabErros, N'') + N'</table>' ELSE N'' END
                   + CASE WHEN @QtdRotinas > 0 THEN N'<p><b>Rotinas com erro</b> (Sistema › Rotinas):</p><ul>' + ISNULL(@TabRotinas, N'') + N'</ul>' ELSE N'' END
                   + CASE WHEN @QtdEmails > 0 THEN N'<p><b>E-mails com erro</b>: confira em Sistema › E-mails enviados e reenvie.</p>' ELSE N'' END
                   + CASE WHEN @QtdPend > 0 THEN N'<p><b>Conciliação pendente por conta</b> (Bancos › Conciliação):</p>'
                          + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Conta</th><th>Linhas</th><th>Mais antiga</th></tr>'
                          + ISNULL(@TabPend, N'') + N'</table>' ELSE N'' END
                   + N'<p>Este resumo sai todo dia às 07:30 (rotina SAUDE_DIARIA). Para mandar só quando houver erro, use SAUDE_DIARIA_SEM_NOVIDADE = N.</p>';
        SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Resumo diário do sistema', CASE WHEN @QtdErros + @QtdRotinas + @QtdEmails > 0 THEN 'ALERTA' ELSE 'SUCESSO' END,
                                             @Texto, @NomeProc, @Grupo, 0);
        SET @Assunto = LEFT(@Sistema + N' - Resumo diário de ' + CONVERT(NVARCHAR(10), @Hoje, 103) + N': '
                            + CASE WHEN @QtdErros + @QtdRotinas + @QtdEmails > 0
                                   THEN N'atenção (' + CAST(@QtdErros AS NVARCHAR(10)) + N' erro(s))' ELSE N'tudo certo' END, 400);
        SET @Chave   = N'SAUDE_DIARIA_' + CONVERT(NVARCHAR(8), @Hoje, 112)
                     + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
        EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'SAUDE_DIARIA',
             @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
