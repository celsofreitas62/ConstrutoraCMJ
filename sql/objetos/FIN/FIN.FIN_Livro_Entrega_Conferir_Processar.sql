/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Entrega_Conferir_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Rotina agendada LIVRO_ENTREGA_CONFERIR (todo dia; P33b2,
                sugestão aprovada pelo Celso em 06/12/2026): refaz a assinatura
                das entregas ativas do livro caixa dos últimos
                FIN_LIVRO_CONFERIR_MESES meses (com as regras gravadas em cada
                uma) que ainda não foram avisadas; as que mudaram depois de
                entregues vão num e-mail de ALERTA para o grupo
                FIN_LIVRO_AVISO_GRUPO (fábrica SISTEMA_AVISO: administradora e
                administrador geral, regra do Celso de 05/12/2026), com o que
                mudou (linhas e saldo final). Cada entrega é avisada uma vez
                (DT_AVISO_DESATUALIZADA); em modo teste (@bRunLocal = 1)
                avisa mas não marca (regra 36). Sem nada mudado, não manda nada.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
    v1.1 (08/12/2026) - P02f5: aviso do livro do mês anterior ainda não entregue, no dia
                        FIN_LIVRO_ENTREGA_DIA_LIMITE (padrão 7; 0 = não avisa), só empresas com
                        LIVRO_CONTABIL = 1 (entrega ENTREGUE da empresa ou de todas cobrindo o mês).
    v1.2 (21/12/2026) - P50: o e-mail cita o número do parâmetro.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Entrega_Conferir_Processar @bRunLocal = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Entrega_Conferir_Processar]
    @bRunLocal  BIT  = NULL,
    @Hoje       DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);
    SET @Hoje      = ISNULL(@Hoje, CAST(SYSDATETIME() AS DATE));

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Livro_Entrega_Conferir_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Conferência';
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @Meses      INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_CONFERIR_MESES'), 12);
    DECLARE @Grupo VARCHAR(30), @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;
    DECLARE @Qtd INT = 0;

    DROP TABLE IF EXISTS #Mudou;

    BEGIN TRY
        SELECT e.ID_LIVRO_ENTREGA, e.ID_EMPRESA,
               CAST(CASE WHEN e.ID_EMPRESA IS NULL THEN N'Todas as empresas' ELSE ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL) END AS NVARCHAR(120)) AS EMPRESA,
               e.DT_DE, e.DT_ATE, e.DT_HORA_ENTREGA, e.DESTINATARIO, e.EMAIL_DESTINO,
               e.QTD_LINHAS, e.SALDO_FINAL, a.QTD_LINHAS AS QTD_ATUAL, a.SALDO_FINAL AS SALDO_ATUAL
        INTO #Mudou
        FROM FIN.Livro_Entrega e
        LEFT JOIN CAD.Empresa em ON em.ID_EMPRESA = e.ID_EMPRESA
        CROSS APPLY FIN.fn_FIN_Livro_Assinatura(e.ID_EMPRESA, e.DT_DE, e.DT_ATE, e.MODO, e.CAIXA_CONTABIL, e.SO_CENTRO_CONTABIL, e.INCLUI_SO_CONTABIL) a
        WHERE e.SITUACAO = 'ENTREGUE'
          AND e.DT_AVISO_DESATUALIZADA IS NULL
          AND e.DT_ATE >= DATEADD(MONTH, -@Meses, @Hoje)
          AND a.ASSINATURA <> e.ASSINATURA;
        SET @Qtd = @@ROWCOUNT;

        IF @Qtd > 0
        BEGIN
            SET @EtapaAtual = 'Aviso';
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_AVISO_GRUPO'), N''))));
            SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;

            IF @Para = N''
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso de livro caixa desatualizado não enviado: o grupo de e-mail do parâmetro FIN_LIVRO_AVISO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
            ELSE
            BEGIN
                SET @Texto = N'<p><b>' + CAST(@Qtd AS NVARCHAR(10)) + N' entrega(s) do livro caixa contábil</b> tiveram lançamentos alterados depois de entregues '
                           + N'(baixa, estorno, valor, data, conta, plano ou histórico do período, ou de antes dele, que muda o saldo anterior). '
                           + N'A contabilidade está com um livro que não bate mais com o sistema:</p>'
                           + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Empresa</th><th>Período</th><th>Entregue em</th><th>Para</th>'
                           + N'<th>Linhas (entregue / hoje)</th><th>Saldo final (entregue / hoje)</th></tr>'
                           + (SELECT STRING_AGG(CAST(N'<tr><td>' + SIS.fn_SIS_Texto_HTML(m.EMPRESA) + N'</td><td>' + CONVERT(NVARCHAR(10), m.DT_DE, 103) + N' a ' + CONVERT(NVARCHAR(10), m.DT_ATE, 103)
                                                + N'</td><td>' + CONVERT(NVARCHAR(16), m.DT_HORA_ENTREGA, 103) + N' ' + LEFT(CONVERT(NVARCHAR(8), m.DT_HORA_ENTREGA, 108), 5)
                                                + N'</td><td>' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(m.DESTINATARIO, N''), m.EMAIL_DESTINO))
                                                + N'</td><td align="right">' + CAST(m.QTD_LINHAS AS NVARCHAR(10)) + N' / ' + CAST(m.QTD_ATUAL AS NVARCHAR(10))
                                                + N'</td><td align="right">' + FORMAT(m.SALDO_FINAL, 'N2', 'pt-BR') + N' / ' + FORMAT(m.SALDO_ATUAL, 'N2', 'pt-BR') + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                                     WITHIN GROUP (ORDER BY m.DT_ATE, m.EMPRESA)
                              FROM #Mudou m)
                           + N'</table><p>O que fazer: confira em <b>Financeiro › Livro caixa contábil</b> (aba Entregas) e, se for o caso, '
                           + N'gere de novo e reenvie o livro do período ao contador. Cada entrega é avisada uma vez só.</p>';
                SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Livro caixa contábil mudou depois de entregue', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
                SET @Assunto = LEFT(@Sistema + N' - Livro caixa contábil mudou depois de entregue (' + CAST(@Qtd AS NVARCHAR(10)) + N')', 400);
                SET @Chave   = N'LIVRO_ENTREGA_' + CONVERT(NVARCHAR(8), @Hoje, 112)
                             + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'LIVRO_ENTREGA_AVISO',
                     @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;

                IF @bRunLocal = 0
                    UPDATE e SET e.DT_AVISO_DESATUALIZADA = SYSDATETIME()
                    FROM FIN.Livro_Entrega e INNER JOIN #Mudou m ON m.ID_LIVRO_ENTREGA = e.ID_LIVRO_ENTREGA
                    WHERE e.DT_AVISO_DESATUALIZADA IS NULL;
            END;
        END;

        -- P02f5: livro do mês anterior ainda não entregue, no dia limite (uma vez: a rotina roda uma vez por dia)
        SET @EtapaAtual = 'Pendentes';
        DECLARE @DiaLimite INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_ENTREGA_DIA_LIMITE'), 7);
        DECLARE @MesDe DATE = DATEADD(MONTH, -1, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1));
        DECLARE @MesAte DATE = EOMONTH(@MesDe);
        DECLARE @Pendentes NVARCHAR(MAX);
        IF @DiaLimite > 0 AND DAY(@Hoje) = @DiaLimite
        BEGIN
            SELECT @Pendentes = STRING_AGG(CAST(N'<li>' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL)) + N'</li>' AS NVARCHAR(MAX)), N'')
                                WITHIN GROUP (ORDER BY ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL))
            FROM CAD.Empresa em
            WHERE em.ATIVO = 1 AND em.LIVRO_CONTABIL = 1
              AND NOT EXISTS (SELECT 1 FROM FIN.Livro_Entrega e
                              WHERE e.SITUACAO = 'ENTREGUE' AND (e.ID_EMPRESA = em.ID_EMPRESA OR e.ID_EMPRESA IS NULL)
                                AND e.DT_DE <= @MesDe AND e.DT_ATE >= @MesAte);
            IF @Pendentes IS NOT NULL
            BEGIN
                SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_AVISO_GRUPO'), N''))));
                SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;
                IF @Para = N''
                    INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                    VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso de livro caixa não entregue não enviado: o grupo de e-mail do parâmetro FIN_LIVRO_AVISO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
                ELSE
                BEGIN
                    SET @Texto = N'<p>Hoje é dia ' + CAST(@DiaLimite AS NVARCHAR(2)) + N' e o <b>livro caixa contábil de '
                               + RIGHT(CONVERT(NVARCHAR(10), @MesDe, 103), 7) + N'</b> ainda não foi registrado como entregue ao contador para:</p><ul>'
                               + @Pendentes + N'</ul><p>O que fazer: em <b>Financeiro › Livro caixa contábil</b>, mostre o mês, confira e use a aba '
                               + N'<b>Entregas › Registrar / enviar ao contador</b> (em mãos ou por e-mail). O dia do aviso fica no ' + SIS.fn_SIS_Parametro_Numerar(N'parâmetro FIN_LIVRO_ENTREGA_DIA_LIMITE') + N'.</p>';
                    SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Livro caixa contábil ainda não entregue', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
                    SET @Assunto = LEFT(@Sistema + N' - Livro caixa de ' + RIGHT(CONVERT(NVARCHAR(10), @MesDe, 103), 7) + N' ainda não entregue', 400);
                    SET @Chave   = N'LIVRO_PENDENTE_' + CONVERT(NVARCHAR(6), @MesDe, 112)
                                 + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
                    EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'LIVRO_ENTREGA_AVISO',
                         @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
                END;
            END;
        END;

        DROP TABLE IF EXISTS #Mudou;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Mudou;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO
