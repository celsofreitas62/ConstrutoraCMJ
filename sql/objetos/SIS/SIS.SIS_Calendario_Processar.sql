/*******************************************************************************
  Objeto      : [SIS].[SIS_Calendario_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Rotina agendada CALENDARIO_ESTENDER (todo dia 1º do mês; P01b,
                aprovado pelo Celso em 05/12/2026): (1) refaz o SIS.Calendario,
                que assim anda sozinho um ano a cada virada de ano (faixa = ano
                atual + CALENDARIO_ANOS_FRENTE); (2) se a geração falhar ou a
                faixa ficar com menos de CALENDARIO_AVISO_ANOS anos à frente,
                manda um e-mail de ALERTA para o grupo do parâmetro
                CALENDARIO_AVISO_GRUPO (fábrica: SISTEMA_AVISO = administração
                da CMJ e o Celso), no máximo um por mês. Blocos independentes
                (regra 13): o aviso sai mesmo se a geração falhar; no fim
                relança erro agregado para o agendador marcar a rotina com erro.

  Changelog:
    v1.0 (05/12/2026) - Criação (P01b).
    v1.1 (21/12/2026) - P50: o e-mail cita o número do parâmetro.

  Homologação:
    -- EXEC SIS.SIS_Calendario_Processar @bRunLocal = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Calendario_Processar]
    @bRunLocal  BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    -- Sem XACT_ABORT: blocos independentes (regras 2 e 13).
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Calendario_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Geração';
    DECLARE @Falhou     BIT           = 0;
    DECLARE @Qtd        INT           = 0;
    DECLARE @Fim        DATE;
    DECLARE @Minimo     INT, @Frente INT;
    DECLARE @Grupo      VARCHAR(30), @Para NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;
    DECLARE @Texto      NVARCHAR(MAX);
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');

    -- 1) Geração (estende a faixa)
    BEGIN TRY
        EXEC SIS.SIS_Calendario_Gerar @QtdAlterados = @Qtd OUTPUT;
    END TRY
    BEGIN CATCH
        SET @Falhou = 1;   -- o erro já foi registrado em SIS.Log_Erro pela geração
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    END CATCH;

    -- 2) Aviso
    BEGIN TRY
        SET @EtapaAtual = 'Aviso';
        SET @Minimo = SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_AVISO_ANOS');
        SELECT @Fim = MAX(c.DT) FROM SIS.Calendario c;
        SET @Frente = ISNULL(YEAR(@Fim) - YEAR(SYSDATETIME()), 0);

        IF @Falhou = 1 OR @Fim IS NULL OR (@Minimo > 0 AND @Frente < @Minimo)
        BEGIN
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('CALENDARIO_AVISO_GRUPO'), N''))));
            SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;

            IF @Para = N''
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso do calendário não enviado: o grupo de e-mail do parâmetro CALENDARIO_AVISO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());

            IF @Para <> N''
            BEGIN
                SET @Texto = CASE WHEN @Falhou = 1
                                  THEN N'<p>A rotina mensal <b>Calendário: estender</b> <b>falhou</b> ao refazer o calendário de dias úteis. O erro está em <b>Sistema › Log de erros</b>.</p>'
                                  ELSE N'' END
                           + N'<p>O calendário de dias úteis pronto vai '
                           + CASE WHEN @Fim IS NULL THEN N'<b>vazio</b>' ELSE N'só até <b>' + CONVERT(NVARCHAR(10), @Fim, 103) + N'</b> (' + CAST(@Frente AS NVARCHAR(5)) + N' ano(s) à frente)' END
                           + N'. O mínimo combinado é de ' + CAST(@Minimo AS NVARCHAR(5)) + N' anos (' + SIS.fn_SIS_Parametro_Numerar(N'parâmetro CALENDARIO_AVISO_ANOS') + N').</p>'
                           + N'<p><b>Nada parou:</b> as datas fora do calendário pronto continuam certas, só são calculadas na hora (um pouco mais devagar).</p>'
                           + N'<p>O que fazer: abra <b>Cadastros › Feriados</b> e clique em <b>Refazer calendário</b>. Se o aviso voltar, confira a rotina '
                           + N'<b>Calendário: estender</b> (agenda das rotinas) e o log de erros.</p>';
                SET @Corpo = SIS.fn_SIS_Email_HTML(N'Calendário de dias úteis precisa de atenção', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
                SET @Assunto = LEFT(@Sistema + N' - Calendário de dias úteis precisa de atenção', 400);
                SET @Chave = N'CALENDARIO_AVISO_' + CONVERT(NVARCHAR(6), SYSDATETIME(), 112)
                           + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;

                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'CALENDARIO_AVISO',
                     @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
            END;
        END;
    END TRY
    BEGIN CATCH
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SET @Falhou = 1;
    END CATCH;

    IF @Falhou = 1
        THROW 50002, N'Rotina do calendário terminou com falha (ver o log de erros).', 1;
END;
GO
