/*******************************************************************************
  Pacote      : P52b - tela Rotinas automaticas: Executar agora e historico das execucoes (SIS_Rotina_Gravar v1.1, SIS_Rotina_Execucao_Listar v1.1); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p52a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/P52b_Homologacao_Rotinas_Executar.sql, P52a, 02d e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/SIS/SIS.SIS_Rotina_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Rotina_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Tela "Rotinas automáticas": muda a agenda de uma rotina e
                liga/desliga. A rotina em si (qual procedure roda) só muda
                por carga: pela tela não se cadastra rotina nova.
                @Frequencia MINUTOS usa @IntervaloMinutos (1 a 1440);
                DIARIA usa @Horario ('HH:MM'); SEMANAL usa @DiasSemana
                ('2,4', 1 = domingo) e @Horario; MENSAL usa @DiaMes (1 a 31;
                31 = último dia) e @Horario. Os campos que a frequência não
                usa são zerados.
                Recalcula a próxima execução (desligada = sem próxima).
                Pedido de "Executar agora" ainda não atendido: mudar a agenda
                não o perde; desligar cancela.
                Permissão: ALTERAR em SIS_ROTINA (tela exclusiva do
                administrador geral). Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (24/12/2026) - P52b: gravar com um "Executar agora" esperando deixava
                        o pedido preso (ficava "Pedida por" sem rodar, ou a
                        próxima da agenda saía como MANUAL).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Rotina_Gravar @IdUsuario = 2, @Codigo = 'LOG_LIMPEZA', @Ativa = 1, @Frequencia = 'DIARIA', @Horario = '03:10';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Rotina_Gravar]
    @IdUsuario           INT,
    @Codigo              VARCHAR(40),
    @Ativa               BIT,
    @Frequencia          VARCHAR(10),
    @IntervaloMinutos    INT         = NULL,
    @Horario             VARCHAR(5)  = NULL,
    @DiasSemana          VARCHAR(20) = NULL,
    @DiaMes              TINYINT     = NULL,
    @TempoLimiteMinutos  INT         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Rotina_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @IdRotina   INT;
    DECLARE @Hora       TIME(0);
    DECLARE @Dias       VARCHAR(20)   = '';
    DECLARE @Proxima    DATETIME2(0);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_ROTINA', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para alterar as rotinas automáticas.';

        SET @Codigo     = UPPER(LTRIM(RTRIM(ISNULL(@Codigo, ''))));
        SET @Frequencia = UPPER(LTRIM(RTRIM(ISNULL(@Frequencia, ''))));
        SET @Ativa      = ISNULL(@Ativa, 0);

        IF @Recusa = N''
        BEGIN
            SELECT @IdRotina = r.ID_ROTINA, @TempoLimiteMinutos = ISNULL(@TempoLimiteMinutos, r.TEMPO_LIMITE_MINUTOS)
            FROM SIS.Rotina r WHERE r.CODIGO = @Codigo;
            IF @IdRotina IS NULL SET @Recusa = N'Rotina não encontrada.';
        END;

        IF @Recusa = N'' AND @Frequencia NOT IN ('MINUTOS', 'DIARIA', 'SEMANAL', 'MENSAL')
            SET @Recusa = N'Escolha a frequência: a cada X minutos, diária, semanal ou mensal.';

        IF @Recusa = N'' AND @Frequencia = 'MINUTOS' AND ISNULL(@IntervaloMinutos, 0) NOT BETWEEN 1 AND 1440
            SET @Recusa = N'Informe o intervalo em minutos (de 1 a 1440).';

        IF @Recusa = N'' AND @Frequencia <> 'MINUTOS'
        BEGIN
            SET @Hora = TRY_CONVERT(TIME(0), LTRIM(RTRIM(ISNULL(@Horario, ''))));
            IF @Hora IS NULL OR LEN(LTRIM(RTRIM(@Horario))) <> 5 SET @Recusa = N'Informe o horário no formato HH:MM (ex.: 03:10).';
        END;

        IF @Recusa = N'' AND @Frequencia = 'SEMANAL'
        BEGIN
            IF EXISTS (SELECT 1 FROM STRING_SPLIT(REPLACE(ISNULL(@DiasSemana, ''), ' ', ''), ',') s
                       WHERE s.value <> '' AND ISNULL(TRY_CAST(s.value AS INT), 0) NOT BETWEEN 1 AND 7)
                SET @Recusa = N'Dias da semana inválidos (1 = domingo ... 7 = sábado).';
            ELSE
                SELECT @Dias = ISNULL(STRING_AGG(CAST(d.N AS VARCHAR(1)), ',') WITHIN GROUP (ORDER BY d.N), '')
                FROM (SELECT DISTINCT TRY_CAST(s.value AS INT) AS N
                      FROM STRING_SPLIT(REPLACE(ISNULL(@DiasSemana, ''), ' ', ''), ',') s WHERE s.value <> '') d;
            IF @Recusa = N'' AND @Dias = '' SET @Recusa = N'Escolha ao menos um dia da semana.';
        END;

        IF @Recusa = N'' AND @Frequencia = 'MENSAL' AND ISNULL(@DiaMes, 0) NOT BETWEEN 1 AND 31
            SET @Recusa = N'Informe o dia do mês (1 a 31; 31 = último dia).';

        IF @Recusa = N'' AND ISNULL(@TempoLimiteMinutos, 0) NOT BETWEEN 1 AND 1440
            SET @Recusa = N'Tempo limite inválido (de 1 a 1440 minutos).';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdRotina AS ID;
            RETURN;
        END;

        IF @Frequencia <> 'MINUTOS' SET @IntervaloMinutos = 0;
        IF @Frequencia = 'MINUTOS'  SET @Hora = '00:00';
        IF @Frequencia <> 'MENSAL'  SET @DiaMes = 0;

        SET @Proxima = CASE WHEN @Ativa = 1 THEN SIS.fn_SIS_Rotina_Proxima(@Frequencia, @IntervaloMinutos, @Hora, @Dias, @DiaMes, SYSDATETIME()) END;
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        SET @EtapaAtual = 'Gravação';
        UPDATE r
           SET r.ATIVA                = @Ativa,
               r.FREQUENCIA           = @Frequencia,
               r.INTERVALO_MINUTOS    = @IntervaloMinutos,
               r.HORARIO              = @Hora,
               r.DIAS_SEMANA          = @Dias,
               r.DIA_MES              = @DiaMes,
               r.TEMPO_LIMITE_MINUTOS = @TempoLimiteMinutos,
               r.PROXIMA_EXECUCAO     = CASE WHEN r.EM_EXECUCAO = 1 OR (@Ativa = 1 AND r.SOLICITADA_POR <> N'') THEN r.PROXIMA_EXECUCAO ELSE @Proxima END,
               r.SOLICITADA_POR       = CASE WHEN r.EM_EXECUCAO = 0 AND @Ativa = 0 THEN N'' ELSE r.SOLICITADA_POR END,
               r.DT_ALTERACAO         = SYSDATETIME(),
               r.USUARIO_ALTERACAO    = @Usuario
        FROM SIS.Rotina r
        WHERE r.ID_ROTINA = @IdRotina;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Ativa = 0 THEN N'Rotina desligada: não roda mais pela agenda.'
                         ELSE N'Agenda gravada. Próxima execução: ' + ISNULL(SIS.fn_SIS_Formatar_Data_Hora(@Proxima), N'-') + N'.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRotina AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a rotina. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdRotina AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Rotina_Execucao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Rotina_Execucao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Histórico das execuções das rotinas automáticas (todas ou de
                uma rotina), mais recente primeiro, com a duração em
                segundos. @SoErro = 1: só as que deram erro.
                Permissão: VER em SIS_ROTINA.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (24/12/2026) - P52b: @SoErro (o limite de linhas conta só as que
                        deram erro; filtrar na tela perderia as antigas).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Rotina_Execucao_Listar @IdUsuario = 2, @Codigo = 'LOG_LIMPEZA';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Rotina_Execucao_Listar]
    @IdUsuario  INT,
    @Codigo     VARCHAR(40) = NULL,
    @MaxLinhas  INT         = NULL,
    @SoErro     BIT         = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Rotina_Execucao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_ROTINA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as rotinas automáticas.', 1;

        SET @Codigo    = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Codigo, '')))), '');
        SET @MaxLinhas = CASE WHEN ISNULL(@MaxLinhas, 0) < 1 OR @MaxLinhas > 5000 THEN 500 ELSE @MaxLinhas END;

        SET @EtapaAtual = 'Consulta';
        SELECT TOP (@MaxLinhas)
               e.ID_EXECUCAO, r.CODIGO, r.NOME, e.ORIGEM, e.SOLICITANTE, e.SERVIDOR, e.DT_INICIO, e.DT_FIM,
               DATEDIFF(SECOND, e.DT_INICIO, ISNULL(e.DT_FIM, SYSDATETIME())) AS DURACAO_SEGUNDOS,
               e.RESULTADO, e.MENSAGEM
        FROM SIS.Rotina_Execucao e WITH (NOLOCK)
        INNER JOIN SIS.Rotina r ON r.ID_ROTINA = e.ID_ROTINA
        WHERE (@Codigo IS NULL OR r.CODIGO = @Codigo)
          AND (ISNULL(@SoErro, 0) = 0 OR e.RESULTADO = 'ERRO')
        ORDER BY e.ID_EXECUCAO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o histórico das rotinas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

PRINT N'Pacote p52b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
