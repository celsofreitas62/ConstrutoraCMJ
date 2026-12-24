/*******************************************************************************
  Pacote      : P52a - tela Rotinas automaticas (SIS-0005), com quem recebe o e-mail de cada uma (P19): SIS.Rotina v1.1 (AVISO_PARAMETRO), SIS_Rotina_Listar v1.1; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b7f ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/P52a_Homologacao_Rotinas_Tela.sql, 02d, V35, P50b2a e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/SIS/SIS.Rotina.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[Rotina]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Agenda das rotinas automáticas (SQL Server Express não tem
                Agent). O serviço do sistema chama SIS_Rotina_Processar a
                cada minuto; ela roda, uma de cada vez, as rotinas vencidas.
                As rotinas são cadastradas só por carga (lista fixa de
                procedures, sem parâmetro): pela tela muda-se apenas a agenda,
                ligar/desligar e "executar agora".
                FREQUENCIA: MINUTOS (INTERVALO_MINUTOS), DIARIA (HORARIO),
                SEMANAL (DIAS_SEMANA '2,3,4,5,6', 1 = domingo, e HORARIO),
                MENSAL (DIA_MES; 31 = último dia do mês, e HORARIO).
                Só roda se o módulo da rotina estiver na licença e
                habilitado.
                Colunas de execução (PROXIMA_EXECUCAO em diante) não entram
                na auditoria (mudam a cada execução); o histórico de cada
                execução fica em SIS.Rotina_Execucao.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (24/12/2026) - P52a: AVISO_PARAMETRO = parâmetro que diz quem recebe o
                        e-mail da rotina (grupo de e-mail ou endereço); vazio =
                        a rotina não manda e-mail. A carga é a dona.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Rotina]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Rotina]
    (
        ID_ROTINA             INT            IDENTITY(1,1) NOT NULL,
        CODIGO                VARCHAR(40)    NOT NULL,
        NOME                  NVARCHAR(80)   NOT NULL,
        DESCRICAO             NVARCHAR(400)  NOT NULL CONSTRAINT DF_Rotina_DESCRICAO       DEFAULT (N''),
        PROCEDIMENTO          NVARCHAR(256)  NOT NULL,
        ID_MODULO             INT            NOT NULL,
        FREQUENCIA            VARCHAR(10)    NOT NULL,
        INTERVALO_MINUTOS     INT            NOT NULL CONSTRAINT DF_Rotina_INTERVALO       DEFAULT (0),
        HORARIO               TIME(0)        NOT NULL CONSTRAINT DF_Rotina_HORARIO         DEFAULT ('00:00'),
        DIAS_SEMANA           VARCHAR(20)    NOT NULL CONSTRAINT DF_Rotina_DIAS_SEMANA     DEFAULT (''),
        DIA_MES               TINYINT        NOT NULL CONSTRAINT DF_Rotina_DIA_MES         DEFAULT (0),
        TEMPO_LIMITE_MINUTOS  INT            NOT NULL CONSTRAINT DF_Rotina_TEMPO_LIMITE    DEFAULT (60),
        ATIVA                 BIT            NOT NULL CONSTRAINT DF_Rotina_ATIVA           DEFAULT (1),
        PROXIMA_EXECUCAO      DATETIME2(0)   NULL,
        SOLICITADA_POR        NVARCHAR(100)  NOT NULL CONSTRAINT DF_Rotina_SOLICITADA_POR  DEFAULT (N''),
        EM_EXECUCAO           BIT            NOT NULL CONSTRAINT DF_Rotina_EM_EXECUCAO     DEFAULT (0),
        DT_INICIO_EXECUCAO    DATETIME2(0)   NULL,
        ULTIMA_EXECUCAO       DATETIME2(0)   NULL,
        ULTIMO_RESULTADO      VARCHAR(10)    NOT NULL CONSTRAINT DF_Rotina_ULTIMO_RESULTADO DEFAULT (''),
        ULTIMA_MENSAGEM       NVARCHAR(1000) NOT NULL CONSTRAINT DF_Rotina_ULTIMA_MENSAGEM  DEFAULT (N''),
        DT_CRIACAO            DATETIME2(0)   NOT NULL CONSTRAINT DF_Rotina_DT_CRIACAO       DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO       NVARCHAR(100)  NOT NULL CONSTRAINT DF_Rotina_USUARIO_CRIACAO  DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO          DATETIME2(0)   NULL,
        USUARIO_ALTERACAO     NVARCHAR(100)  NULL,
        CONSTRAINT PK_Rotina            PRIMARY KEY CLUSTERED (ID_ROTINA),
        CONSTRAINT UQ_Rotina_CODIGO     UNIQUE (CODIGO),
        CONSTRAINT FK_Rotina_Modulo     FOREIGN KEY (ID_MODULO) REFERENCES [SIS].[Modulo] (ID_MODULO),
        CONSTRAINT CK_Rotina_CODIGO     CHECK (CODIGO <> '' AND REPLACE(CODIGO, '_', '') NOT LIKE '%[^A-Z0-9]%' COLLATE Latin1_General_BIN2),
        CONSTRAINT CK_Rotina_FREQUENCIA CHECK (FREQUENCIA IN ('MINUTOS', 'DIARIA', 'SEMANAL', 'MENSAL')),
        CONSTRAINT CK_Rotina_AGENDA     CHECK (   (FREQUENCIA = 'MINUTOS' AND INTERVALO_MINUTOS BETWEEN 1 AND 1440)
                                               OR (FREQUENCIA = 'DIARIA')
                                               OR (FREQUENCIA = 'SEMANAL' AND DIAS_SEMANA <> '' AND DIAS_SEMANA NOT LIKE '%[^1-7,]%')
                                               OR (FREQUENCIA = 'MENSAL'  AND DIA_MES BETWEEN 1 AND 31)),
        CONSTRAINT CK_Rotina_TEMPO_LIMITE CHECK (TEMPO_LIMITE_MINUTOS BETWEEN 1 AND 1440)
    );
END;
GO

IF COL_LENGTH(N'SIS.Rotina', N'AVISO_PARAMETRO') IS NULL
    ALTER TABLE [SIS].[Rotina] ADD AVISO_PARAMETRO VARCHAR(60) NOT NULL CONSTRAINT DF_Rotina_AVISO_PARAMETRO DEFAULT ('');
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Rotina_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Rotina_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Tela "Rotinas automáticas" (exclusiva do administrador
                geral): cada rotina com a agenda em texto ("A cada 10 min",
                "Diária às 03:10", "Semanal (seg, qua) às 08:00", "Mensal
                no dia 5 às 07:00"), situação, última e próxima execução.
                MODULO_DISPONIVEL = 0: o módulo da rotina está fora da
                licença ou desabilitado (a rotina não roda).
                ATRASADA = 1: ligada, com o módulo em uso, e passou mais de 10
                minutos da hora sem rodar (o serviço parou ou está preso).
                Permissão: VER em SIS_ROTINA.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (24/12/2026) - P52a (com o P19): MODULO_NOME, ATRASADA e quem recebe o
                        e-mail (MANDA_EMAIL, AVISO_PARAMETRO, AVISO_GRUPO,
                        AVISO_PARA). O parâmetro pode ter o código de um grupo
                        ou o próprio endereço. A prévia dos comunicados usa o
                        grupo de aprovação de cada comunicado.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Rotina_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Rotina_Listar]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Rotina_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_ROTINA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as rotinas automáticas.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT r.ID_ROTINA, r.CODIGO, r.NOME, r.DESCRICAO, m.CODIGO AS MODULO_CODIGO,
               CAST(CASE WHEN m.ATIVO = 1 AND m.LIBERADO_LICENCA = 1 AND m.HABILITADO = 1 THEN 1 ELSE 0 END AS BIT) AS MODULO_DISPONIVEL,
               r.FREQUENCIA, r.INTERVALO_MINUTOS, CONVERT(VARCHAR(5), r.HORARIO, 108) AS HORARIO, r.DIAS_SEMANA, r.DIA_MES,
               CAST(CASE r.FREQUENCIA
                        WHEN 'MINUTOS' THEN N'A cada ' + CAST(r.INTERVALO_MINUTOS AS NVARCHAR(10)) + N' min'
                        WHEN 'DIARIA'  THEN N'Diária às ' + CONVERT(NVARCHAR(5), r.HORARIO, 108)
                        WHEN 'SEMANAL' THEN N'Semanal (' + ISNULL((SELECT STRING_AGG(CHOOSE(TRY_CAST(s.value AS INT), N'dom', N'seg', N'ter', N'qua', N'qui', N'sex', N'sáb'), N', ')
                                                                          WITHIN GROUP (ORDER BY TRY_CAST(s.value AS INT))
                                                                   FROM STRING_SPLIT(r.DIAS_SEMANA, ',') s WHERE s.value <> ''), N'') + N') às ' + CONVERT(NVARCHAR(5), r.HORARIO, 108)
                        ELSE CASE WHEN r.DIA_MES = 31 THEN N'Mensal no último dia às ' ELSE N'Mensal no dia ' + CAST(r.DIA_MES AS NVARCHAR(3)) + N' às ' END + CONVERT(NVARCHAR(5), r.HORARIO, 108)
                    END AS NVARCHAR(200)) AS AGENDA_TEXTO,
               r.TEMPO_LIMITE_MINUTOS, r.ATIVA, r.EM_EXECUCAO, r.PROXIMA_EXECUCAO, r.SOLICITADA_POR,
               r.ULTIMA_EXECUCAO, r.ULTIMO_RESULTADO, r.ULTIMA_MENSAGEM, r.PROCEDIMENTO,
               m.NOME AS MODULO_NOME,
               CAST(CASE WHEN r.ATIVA = 1 AND r.EM_EXECUCAO = 0 AND m.ATIVO = 1 AND m.LIBERADO_LICENCA = 1 AND m.HABILITADO = 1
                              AND r.PROXIMA_EXECUCAO < DATEADD(MINUTE, -10, SYSDATETIME()) THEN 1 ELSE 0 END AS BIT) AS ATRASADA,
               CAST(CASE WHEN r.AVISO_PARAMETRO <> '' OR r.CODIGO = 'COMUNICADO_PREVIA' THEN 1 ELSE 0 END AS BIT) AS MANDA_EMAIL,
               r.AVISO_PARAMETRO,
               CAST(CASE WHEN r.CODIGO = 'COMUNICADO_PREVIA' THEN ISNULL(c.GRUPOS, N'') ELSE ISNULL(g.CODIGO, '') END AS NVARCHAR(400)) AS AVISO_GRUPO,
               CAST(CASE WHEN r.CODIGO = 'COMUNICADO_PREVIA' THEN ISNULL(c.EMAILS, N'')
                         WHEN g.CODIGO IS NOT NULL THEN SIS.fn_SIS_Emails_Do_Grupo(g.CODIGO)
                         WHEN p.VALOR LIKE N'%@%' THEN p.VALOR
                         ELSE N'' END AS NVARCHAR(4000)) AS AVISO_PARA
        FROM SIS.Rotina r
        INNER JOIN SIS.Modulo m ON m.ID_MODULO = r.ID_MODULO
        OUTER APPLY (SELECT LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro(r.AVISO_PARAMETRO), N''))) AS VALOR WHERE r.AVISO_PARAMETRO <> '') p
        LEFT  JOIN SIS.Grupo_Email g ON g.CODIGO = p.VALOR
        OUTER APPLY (SELECT STRING_AGG(CONVERT(NVARCHAR(MAX), x.CODIGO), N', ') AS GRUPOS,
                            STRING_AGG(CONVERT(NVARCHAR(MAX), NULLIF(SIS.fn_SIS_Emails_Do_Grupo(x.CODIGO), N'')), N'; ') AS EMAILS
                     FROM (SELECT DISTINCT ga.CODIGO
                           FROM SIS.Comunicado co
                           INNER JOIN SIS.Grupo_Email ga ON ga.ID_GRUPO_EMAIL = co.ID_GRUPO_EMAIL_APROVACAO
                           WHERE co.ATIVO = 1 AND r.CODIGO = 'COMUNICADO_PREVIA') x) c
        ORDER BY m.ORDEM_MENU, r.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as rotinas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do SIS
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas de configuração e
                segurança do SIS, gerando cada trigger com
                SIS.SIS_Auditoria_Trigger_Gerar (@Criar = 1). Pode rodar de
                novo: recria as triggers com a estrutura atual das tabelas.
                No MASTER fica na parte 8 (triggers). Cada etapa seguinte
                acrescenta aqui (ou na carga do seu bloco) as suas tabelas.
                Não auditadas (são registros, não cadastros): Log_Erro,
                Log_Passo, Login_Log, Sessao, Lote e a própria Auditoria.
                SIS.Usuario: não registra contador de tentativas nem último
                login (mudam a cada acesso); hash e salt da senha saem "***".

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (16/11/2026) - Etapa 02d: grupos de e-mail, rotinas (sem as colunas
                        de execução) e comandos. Filas e logs não são
                        auditados (têm histórico próprio).
    v1.2 (22/11/2026) - Etapa 04b (P20): SIS.Lixeira e SIS.Tabela_Config.
    v1.3 (05/12/2026) - P30: SIS.Modulo_Dependencia; SIS.Modulo, SIS.Item e
                        SIS.Usuario regeradas com as colunas novas
                        (habilitação, só teste, usuário de teste).
    v1.4 (05/12/2026) - P01: SIS.Feriado (o SIS.Calendario não é auditado:
                        é refeito a partir dos feriados).
    v1.5 (21/12/2026) - P50: SIS.Parametro ignora NUMERO (fixo, dado só pela
                        carga; não é alteração de ninguém).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Parametro',         @Criar = 1,
     @CamposIgnorados = N'NUMERO';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Modulo',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Item',              @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Acao',              @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Item_Acao',         @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Perfil',            @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Perfil_Permissao',  @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Usuario',           @Criar = 1,
     @CamposIgnorados = N'TENTATIVAS_ERRADAS,DT_ULTIMO_LOGIN', @CamposSigilosos = N'SENHA_HASH,SENHA_SALT';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Usuario_Permissao', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Licenca',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Licenca_Empresa',   @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Anexo_Tipo',        @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Anexo',             @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Grupo_Email',       @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Grupo_Email_Destinatario', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Rotina',            @Criar = 1,
     @CamposIgnorados = N'PROXIMA_EXECUCAO,SOLICITADA_POR,EM_EXECUCAO,DT_INICIO_EXECUCAO,ULTIMA_EXECUCAO,ULTIMO_RESULTADO,ULTIMA_MENSAGEM';
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Comando',           @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Lixeira',           @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Tabela_Config',     @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Modulo_Dependencia', @Criar = 1;
GO
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'SIS.Feriado',          @Criar = 1;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Rotina.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Rotina]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Rotinas automáticas da base SIS. Só insere o que falta
                (regra 39): agenda já mudada pela tela não é desfeita.
                Cada etapa seguinte acrescenta aqui as rotinas do seu módulo
                (ex.: avisos de vencimento, retorno do banco), com a
                procedure sem parâmetros que a rotina chama.
                A próxima execução é calculada na inclusão.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d): limpeza do log passo a passo e
                        liberação de e-mails presos.
    v1.1 (22/11/2026) - Etapa 04b (P20): LIXEIRA_LIMPEZA (limpeza e aviso da
                        lixeira, todo dia às 06:40).
    v1.2 (05/12/2026) - P01b: CALENDARIO_ESTENDER (todo dia 1º às 05:20: estende
                        o calendário de dias úteis e avisa se ficar curto).
    v1.3 (06/12/2026) - P02e1: OCORRENCIA_GERAR (todo dia às 05:40: geração
                        automática das ocorrências mensais; só age com
                        FIN_OCORRENCIA_AUTO_ATIVA = S).
    v1.4 (06/12/2026) - P33b2: LIVRO_ENTREGA_CONFERIR (todo dia às 06:15:
                        avisa se alguma entrega do livro caixa contábil ficou
                        desatualizada).
    v1.5 (19/12/2026) - Versão 3.5: SAUDE_DIARIA (todo dia às 07:30: resumo
                        diário por e-mail de erros, rotinas, e-mails e
                        conciliação pendente).
    v1.6 (22/12/2026) - P37 e P38: DOCUMENTO_AVISO (todo dia às 07:20).
    v1.7 (23/12/2026) - B4c: BOLETO_CREDITO_BAIXAR (todo dia às 05:50).
    v1.8 (24/12/2026) - P52a: AVISO_PARAMETRO (quem recebe o e-mail de cada
                        rotina). Rotina nova que manda e-mail entra também na
                        lista do fim. A do backup fica na Carga_SIS_Backup.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Rotina (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, ID_MODULO, FREQUENCIA, INTERVALO_MINUTOS, HORARIO, DIAS_SEMANA, DIA_MES,
                        TEMPO_LIMITE_MINUTOS, ATIVA, PROXIMA_EXECUCAO, USUARIO_CRIACAO)
SELECT v.CODIGO, v.NOME, v.DESCRICAO, v.PROCEDIMENTO, m.ID_MODULO, v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES,
       v.LIMITE, 1, SIS.fn_SIS_Rotina_Proxima(v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES, SYSDATETIME()), N'instalacao'
FROM (VALUES
        (CAST('LOG_LIMPEZA' AS VARCHAR(40)), CAST(N'Limpeza do log passo a passo' AS NVARCHAR(80)),
         CAST(N'Apaga o log passo a passo das rotinas mais antigo que o parâmetro LOG_PASSO_DIAS_RETENCAO. O log de erros não é apagado.' AS NVARCHAR(400)),
         CAST(N'SIS.SIS_Log_Limpar_Processar' AS NVARCHAR(256)), CAST('SIS' AS VARCHAR(10)), CAST('DIARIA' AS VARCHAR(10)),
         CAST(0 AS INT), CAST('03:10' AS TIME(0)), CAST('' AS VARCHAR(20)), CAST(0 AS TINYINT), CAST(60 AS INT)),
        ('EMAIL_PRESOS', N'Liberar e-mails presos',
         N'Devolve para a fila os e-mails que ficaram "processando" (o serviço parou no meio do envio), conforme o parâmetro EMAIL_MINUTOS_PRESO.',
         N'SIS.SIS_Email_Presos_Liberar', 'SIS', 'MINUTOS', 10, '00:00', '', 0, 10),
        ('LIXEIRA_LIMPEZA', N'Lixeira: limpeza e aviso',
         N'Apaga de vez o que passou do prazo da lixeira (LIXEIRA_DIAS_GUARDA ou o prazo da tela) e avisa por e-mail o que será apagado nos próximos LIXEIRA_AVISO_DIAS dia(s).',
         N'SIS.SIS_Lixeira_Processar', 'SIS', 'DIARIA', 0, '06:40', '', 0, 30),
        ('CALENDARIO_ESTENDER', N'Calendário: estender',
         N'Refaz o calendário de dias úteis (anda sozinho um ano a cada virada de ano) e avisa por e-mail (CALENDARIO_AVISO_GRUPO) se falhar ou se ficar com menos de CALENDARIO_AVISO_ANOS anos à frente.',
         N'SIS.SIS_Calendario_Processar', 'SIS', 'MENSAL', 0, '05:20', '', 1, 10),
        ('OCORRENCIA_GERAR', N'Ocorrências mensais: gerar',
         N'Lança sozinha as ocorrências mensais marcadas "geração automática" (FIN_OCORRENCIA_AUTO_DIAS_ANTES dias antes da virada, FIN_OCORRENCIA_AUTO_MESES_FRENTE mês à frente) e avisa por e-mail (FIN_OCORRENCIA_AUTO_GRUPO). Só age com FIN_OCORRENCIA_AUTO_ATIVA = S.',
         N'FIN.FIN_Ocorrencia_Automatica_Processar', 'FIN', 'DIARIA', 0, '05:40', '', 0, 30),
        ('LIVRO_ENTREGA_CONFERIR', N'Livro caixa: conferir entregas',
         N'Confere se alguma entrega do livro caixa contábil dos últimos FIN_LIVRO_CONFERIR_MESES meses ficou desatualizada (lançamento alterado depois de entregue) e avisa por e-mail (FIN_LIVRO_AVISO_GRUPO), uma vez por entrega.',
         N'FIN.FIN_Livro_Entrega_Conferir_Processar', 'FIN', 'DIARIA', 0, '06:15', '', 0, 30),
        ('SAUDE_DIARIA', N'Resumo diário do sistema',
         N'Manda por e-mail (SAUDE_DIARIA_GRUPO) o resumo das últimas 24 horas: erros registrados, rotinas com erro, e-mails que não saíram, baixas automáticas e linhas do extrato pendentes de conciliar.',
         N'SIS.SIS_Saude_Diaria_Processar', 'SIS', 'DIARIA', 0, '07:30', '', 0, 10),
        ('DOCUMENTO_AVISO', N'Documentos: notas que faltam e anexos a vencer',
         N'Avisa por e-mail (FIN_DOCS_AVISO_GRUPO) as contas a pagar perto de vencer sem nota fiscal (FIN_PEND_SEM_NF_DIAS) e os documentos anexados com a validade vencida ou perto de vencer (FIN_DOCS_VALIDADE_DIAS). Só manda quando há algo.',
         N'FIN.FIN_Documento_Aviso_Processar', 'FIN', 'DIARIA', 0, '07:20', '', 0, 10),
        ('BOLETO_CREDITO_BAIXAR', N'Boletos: baixar os pagos na data do crédito',
         N'Baixa no contas a receber os boletos pagos que já vieram no retorno do banco e esperavam a data do crédito. O que não puder ser baixado continua pendente no retorno, com o motivo.',
         N'COBR.COBR_Retorno_Credito_Processar', 'COBR', 'DIARIA', 0, '05:50', '', 0, 10)
     ) v (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, MODULO, FREQUENCIA, INTERVALO, HORARIO, DIAS, DIA_MES, LIMITE)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Rotina r WHERE r.CODIGO = v.CODIGO);
GO

/* Quem recebe o e-mail de cada rotina (P52a). Aqui a carga é a dona: acerta também as linhas que já existem. */
UPDATE r
   SET r.AVISO_PARAMETRO   = v.PARAMETRO,
       r.DT_ALTERACAO      = SYSDATETIME(),
       r.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Rotina r
INNER JOIN (VALUES
        (CAST('LIXEIRA_LIMPEZA' AS VARCHAR(40)), CAST('LIXEIRA_AVISO_GRUPO' AS VARCHAR(60))),
        ('CALENDARIO_ESTENDER',    'CALENDARIO_AVISO_GRUPO'),
        ('OCORRENCIA_GERAR',       'FIN_OCORRENCIA_AUTO_GRUPO'),
        ('LIVRO_ENTREGA_CONFERIR', 'FIN_LIVRO_AVISO_GRUPO'),
        ('SAUDE_DIARIA',           'SAUDE_DIARIA_GRUPO'),
        ('DOCUMENTO_AVISO',        'FIN_DOCS_AVISO_GRUPO')
     ) v (CODIGO, PARAMETRO) ON v.CODIGO = r.CODIGO
WHERE r.AVISO_PARAMETRO <> v.PARAMETRO;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Backup.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do backup do servidor
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 20/11/2026
  Descrição   : Rotina BACKUP_CONFERIR (de hora em hora; avisa atraso de backup
                por e-mail): nasce ATIVA no servidor e DESLIGADA no banco de
                desenvolvimento (_LOCAL), onde o backup é outro (backup\ do
                notebook) e não se registra em SIS.Backup.
                Segurança: o login da API não pode registrar backup (DENY).
                Só insere o que falta (regra 39).

  Changelog:
    v1.0 (20/11/2026) - Criação (etapa 03d, backup no servidor).
    v1.1 (20/11/2026) - Etapa 03d2: menu Backups e tela SIS_BACKUP (ações VER e
                        RESTAURAR); DENY para a API nas rotinas só do script
                        (SIS_Backup_Restauracao_Capturar e _Resultado).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Rotina (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, ID_MODULO, FREQUENCIA, INTERVALO_MINUTOS, HORARIO, DIAS_SEMANA, DIA_MES,
                        TEMPO_LIMITE_MINUTOS, ATIVA, PROXIMA_EXECUCAO, USUARIO_CRIACAO)
SELECT 'BACKUP_CONFERIR', N'Conferir o backup',
       N'Avisa por e-mail (EMAIL_ADMIN_ALERTA) quando o backup completo, o do log ou o teste de restauração atrasam (parâmetros BACKUP_*_ALERTA_*).',
       N'SIS.SIS_Backup_Conferir_Processar', m.ID_MODULO, 'MINUTOS', 60, '00:00', '', 0, 10,
       CASE WHEN DB_NAME() LIKE N'%[_]LOCAL' THEN 0 ELSE 1 END,
       SIS.fn_SIS_Rotina_Proxima('MINUTOS', 60, '00:00', '', 0, SYSDATETIME()), N'instalacao'
FROM SIS.Modulo m
WHERE m.CODIGO = 'SIS'
  AND NOT EXISTS (SELECT 1 FROM SIS.Rotina r WHERE r.CODIGO = 'BACKUP_CONFERIR');
GO

-- P52a (24/12/2026): quem recebe o aviso, mostrado na tela Rotinas automáticas
UPDATE SIS.Rotina
   SET AVISO_PARAMETRO = 'EMAIL_ADMIN_ALERTA', DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO = 'BACKUP_CONFERIR' AND AVISO_PARAMETRO <> 'EMAIL_ADMIN_ALERTA';
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'SIS_BACKUPS', N'Backups', 'MENU', '', 35, 0, 1, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'SIS'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'SIS_BACKUPS');
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, p.ID_ITEM, 'SIS_BACKUP', N'Backups e restauração', 'TELA', 'sis/backups.html', 10, 0, 1, 'SIS.Backup_Restauracao'
FROM SIS.Modulo m
INNER JOIN SIS.Item p ON p.CODIGO = 'SIS_BACKUPS'
WHERE m.CODIGO = 'SIS'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'SIS_BACKUP');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('RESTAURAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'SIS_BACKUP'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

IF DATABASE_PRINCIPAL_ID(N'rl_sistemacmj_api') IS NOT NULL
BEGIN
    DENY EXECUTE ON [SIS].[SIS_Backup_Registrar] TO [rl_sistemacmj_api];
    DENY EXECUTE ON [SIS].[SIS_Backup_Restauracao_Capturar] TO [rl_sistemacmj_api];
    DENY EXECUTE ON [SIS].[SIS_Backup_Restauracao_Resultado] TO [rl_sistemacmj_api];
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros que cada tela usa (P50b-2a)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do quadro "Parâmetros que esta tela usa" da ajuda
                (SIS.Tela_Parametro). Uma linha por tela ou ficha: o código
                curto e as chaves dos parâmetros, separadas por espaço.
                Regras:
                  - tela, ficha ou parâmetro novo: acrescentar AQUI, no mesmo
                    pacote. O teste das telas acusa a chave que está num campo
                    (data-parametro) e falta no quadro da tela;
                  - entram também os parâmetros sem campo próprio e os das
                    rotinas ligadas à tela (ex.: aviso do livro caixa);
                  - o número não é escrito aqui: vem de SIS.Parametro.NUMERO;
                  - a carga deixa a tabela igual à lista (inclui o que falta e
                    tira o que saiu) e PARA com erro se houver código de tela
                    ou parâmetro que não existe.
                No MASTER, vai depois das cargas do código das telas e do
                número dos parâmetros (montar_master, ESPECIAL 9.87).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).
    v1.1 (21/12/2026) - AM-a: FIN-0010 (Arquivo morto).
    v1.2 (21/12/2026) - AM-b: FIN-0010 com os parâmetros do menu Saídas.
    v1.3 (21/12/2026) - AM-c1: FIN-0010 com FIN_ARQ_MORTO_MAX_RETORNAR.
    v1.4 (22/12/2026) - B2b: COB-0001 (Boletos).
    v1.5 (22/12/2026) - B2c: COB-0001 com COBR_BOLETO_PDF_MAX.
    v1.6 (23/12/2026) - B3c: COB-0001 com COBR_REMESSA_HORA_LIMITE.
    v1.7 (23/12/2026) - B4d2a: BCO-0007 com BANCO_CONCILIA_SOMA_MAX.
    v1.8 (23/12/2026) - R27c: FIN-0004 e FIN-0007 com FIN_REAJUSTE_CONTAS_VENDA.
    v1.9 (23/12/2026) - B5b: COB-0002 (Convênios de cobrança).
    v1.10 (23/12/2026) - B5c1: COB-0001 com os parâmetros do menu Saídas.
    v1.11 (23/12/2026) - B5e: COB-0001 com os parâmetros do retorno.
    v1.12 (23/12/2026) - B6a: COB-0001 com os textos do e-mail e a instrução; COB-0002 com a instrução.
    v1.13 (23/12/2026) - B7a: COB-0001 e COB-0002 com os parâmetros da API do Sicredi.
    v1.14 (24/12/2026) - B7e: COB-0001 com COBR_API_PAGOS_*.
    v1.15 (24/12/2026) - P52a: SIS-0005 (Rotinas automáticas).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Uso;
SELECT DISTINCT v.CODIGO_CURTO, CAST(LTRIM(RTRIM(s.value)) AS VARCHAR(60)) AS CHAVE
INTO #Uso
FROM (VALUES
        -- Cadastros
        (CAST('CAD-0001' AS VARCHAR(10)), CAST('SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS' AS VARCHAR(MAX))),   -- Empresas
        ('CAD-0002', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da empresa
        ('CAD-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE PARCEIRO_ROTULO_PLURAL SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Parceiros
        ('CAD-0004', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE CONSULTA_TEMPO_LIMITE_SEG PARCEIRO_ROTULO SELETOR_LIMITE '
            + 'FIN_LISTA_OCULTA_SO_CONTABIL ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ficha do parceiro
        ('CAD-0006', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Centros de custo
        ('CAD-0007', 'CENTRO_ENCERRADO_BLOQUEIA SELETOR_LIMITE ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do centro de custo
        ('CAD-0008', 'FIN_PEND_SEM_NF_DIAS LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Plano de contas
        ('CAD-0009', 'CALENDARIO_ANO_INICIAL CALENDARIO_ANOS_FRENTE CALENDARIO_AVISO_ANOS CALENDARIO_AVISO_GRUPO '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Feriados
        ('CAD-0010', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Índices
        -- Cobrança
        ('COB-0001', 'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_LIGADA COBR_API_MINUTOS_PRESO COBR_API_PAGOS_DIAS COBR_API_PAGOS_FIM COBR_API_PAGOS_INICIO COBR_API_PAGOS_MINUTOS COBR_API_QRCODE_DIAS COBR_API_TENTATIVAS_MAX BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_INSTRUCAO COBR_BOLETO_PDF_MAX COBR_EMAIL_ASSUNTO COBR_EMAIL_TEXTO '
            + 'COBR_EMAIL_VENCIDO_ASSUNTO COBR_EMAIL_VENCIDO_TEXTO COBR_REMESSA_HORA_LIMITE FIN_BAIXA_MULTA_PERC FIN_LISTA_POR_PAGINA '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Boletos
        ('COB-0002', 'COBR_API_LIGADA COBR_BOLETO_INSTRUCAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC'),   -- Convênios de cobrança
        -- Financeiro
        ('FIN-0001', 'AGENDA_ATUALIZAR_MIN AGENDA_PERIODO_MAX_DIAS FIN_DOCS_AVISO_GRUPO FIN_DOCS_VALIDADE_DIAS FIN_PEND_SEM_NF_DIAS FIN_LISTA_POR_PAGINA INICIO_ANOS_PADRAO '
            + 'INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Agenda (tela inicial)
        ('FIN-0002', 'SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DIAS_FUTURO '
            + 'FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a pagar
        ('FIN-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CONTAS_VENDA FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_CONTAS_VENDA FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
        ('FIN-0008', 'FIN_LIVRO_AUTO_DESDE FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CAIXA_CONTABIL FIN_LIVRO_CONFERIR_MESES '
            + 'FIN_LIVRO_CONTRAPARTIDA FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO FIN_LIVRO_CONTRAPARTIDA_TEXTO '
            + 'FIN_LIVRO_ENTREGA_DIA_LIMITE FIN_LIVRO_ENTREGA_GRUPO FIN_LIVRO_INCLUI_SO_CONTABIL FIN_LIVRO_MAX_DIAS '
            + 'FIN_LIVRO_MIGRADO_ATE FIN_LIVRO_MODO FIN_LIVRO_PLANILHA_ARQUIVO FIN_LIVRO_PLANILHA_COLUNAS '
            + 'FIN_LIVRO_SO_CENTRO_CONTABIL FIN_LIVRO_SUPRIMENTO FIN_LIVRO_SUPRIMENTO_FORMAS FIN_LIVRO_SUPRIMENTO_TEXTO'),   -- Livro caixa contábil
        ('FIN-0009', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tipos de pendência
        ('FIN-0010', 'FIN_ARQ_MORTO_MAX_EXPORTAR FIN_ARQ_MORTO_MAX_RETORNAR FIN_LISTA_POR_PAGINA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Arquivo morto
        ('FIN-0011', 'FIN_CUSTO_MAX_DIAS FIN_CUSTO_MIGRADO_ATE FIN_CUSTO_PERMUTA_CONTAS SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Custo por empresa/obra
        ('FIN-0012', 'FIN_NF_MAX_DIAS FIN_NF_MIGRADO_ATE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Notas fiscais recebidas
        ('FIN-0013', 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CASAS_FATOR '
            + 'FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Valor atualizado
        ('FIN-0014', 'FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Receitas recebidas
        ('FIN-0015', 'SELETOR_LIMITE FIN_APLIC_INTEGRACAO FIN_APLIC_PLANO_IRRF FIN_APLIC_PLANO_RENDIMENTO SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Aplicações financeiras
        -- Bancos
        ('BCO-0001', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas bancárias
        ('BCO-0002', 'SELETOR_LIMITE BANCO_SALDO_INICIAL_AVISO_GRUPO ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da conta
        ('BCO-0003', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Bancos
        ('BCO-0004', 'SELETOR_LIMITE FIN_BAIXA_DIAS_FUTURO FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_LISTA_POR_PAGINA '
            + 'FIN_TRANSF_ENTRE_EMPRESAS FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Transferências
        ('BCO-0005', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_EXTRATO_MAX_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS '
            + 'FIN_CAIXA_FECHAMENTO_TIPOS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Extrato e saldos
        ('BCO-0006', 'BANCO_CONCILIA_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_TIPOS '
            + 'FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Fechamento de caixa
        ('BCO-0007', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_CONCILIA_AUTOMATICA BANCO_CONCILIA_BAIXA_AUTO '
            + 'BANCO_CONCILIA_BAIXA_AUTO_DIAS BANCO_CONCILIA_BAIXA_AUTO_TIPOS BANCO_CONCILIA_BAIXA_DIAS '
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_CONCILIA_SOMA_MAX BANCO_EXTRATO_MAX_DIAS '
            + 'BANCO_LIQUIDACAO_TEXTOS BANCO_OFX_PREFERE_CORRENTE BANCO_OFX_TAMANHO_MAX_KB BANCO_REGRA_LANCAR_AUTOMATICO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conciliação
        -- Sistema
        ('SIS-0004', 'MODULOS_AVISO_TELAS_NOVAS MODULOS_MOTIVO_OBRIGATORIO'),   -- Módulos e telas
        ('SIS-0005', 'CALENDARIO_AVISO_GRUPO EMAIL_ADMIN_ALERTA FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO SAUDE_DIARIA_GRUPO'),   -- Rotinas automáticas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0014', 'EMAIL_RODAPE_CNPJ EMPRESA_COR_PRINCIPAL EMPRESA_LOGO_EMAIL SISTEMA_NOME'),   -- Comunicados
        ('SIS-0018', 'LIXEIRA_ATIVA LIXEIRA_AVISO_DIAS LIXEIRA_AVISO_GRUPO LIXEIRA_DIAS_GUARDA LIXEIRA_LIMPEZA_ATIVA'),   -- Lixeira
        ('SIS-0019', 'NOVIDADES_AVISO_ATIVO NOVIDADES_VERSOES_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS VERSAO_AVISO_EMAIL_ATIVO VERSAO_AVISO_GRUPO'),   -- Versões
        ('SIS-0020', 'BACKUP_DIAS_ALERTA_TESTE BACKUP_DIAS_MANTER BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG '
            + 'BACKUP_NUVEM_LOGS BACKUP_NUVEM_MANTER BACKUP_NUVEM_SUBPASTA BACKUP_PASTA BACKUP_PASTA_EXTERNA '
            + 'BACKUP_RESTAURACAO_MOTIVO_MINIMO EMAIL_ADMIN_ALERTA'),   -- Backups
        ('SIS-0022', 'INICIO_ANOS_PADRAO INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO ENTER_PROXIMO_CAMPO_PADRAO FONTE_TAMANHO_PADRAO '
            + 'TEMA_PADRAO')    -- Minhas preferências
     ) v (CODIGO_CURTO, CHAVES)
CROSS APPLY STRING_SPLIT(v.CHAVES, ' ') s
WHERE LTRIM(RTRIM(s.value)) <> '';

DECLARE @Erro NVARCHAR(2000) = N'';

SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), x.NOME), N', '), N'')
FROM (SELECT DISTINCT u.CODIGO_CURTO AS NOME FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO_CURTO = u.CODIGO_CURTO)
        AND NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CODIGO_CURTO = u.CODIGO_CURTO)
      UNION
      SELECT DISTINCT u.CHAVE FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = u.CHAVE)) x;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Uso;
    SET @Erro = N'Carga_SIS_Tela_Parametro: tela ou parâmetro que não existe: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

BEGIN TRANSACTION;

DELETE t
FROM SIS.Tela_Parametro t
INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO
WHERE NOT EXISTS (SELECT 1 FROM #Uso u WHERE u.CODIGO_CURTO = t.CODIGO_CURTO AND u.CHAVE = p.CHAVE);

INSERT INTO SIS.Tela_Parametro (CODIGO_CURTO, ID_PARAMETRO, USUARIO_CRIACAO)
SELECT u.CODIGO_CURTO, p.ID_PARAMETRO, N'carga P50b'
FROM #Uso u
INNER JOIN SIS.Parametro p ON p.CHAVE = u.CHAVE
WHERE NOT EXISTS (SELECT 1 FROM SIS.Tela_Parametro t WHERE t.CODIGO_CURTO = u.CODIGO_CURTO AND t.ID_PARAMETRO = p.ID_PARAMETRO);

COMMIT TRANSACTION;

DROP TABLE IF EXISTS #Uso;
GO

PRINT N'Pacote p52a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
