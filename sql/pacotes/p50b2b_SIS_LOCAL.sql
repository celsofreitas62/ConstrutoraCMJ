/*******************************************************************************
  Pacote      : P50b-2b - numero dos parametros no rodape dos e-mails internos (Email_Tipo_Dica v1.1 PARAMETROS, fn_SIS_Email_Rodape_Parametros, fn_SIS_Email_HTML v1.4, SIS_Email_Enfileirar v1.3); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 21/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p50b2a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/P50b2b_Homologacao_Parametros_No_Email.sql, 02d, 03d (rodape), P28b e V35.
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
-- Arquivo: sql/objetos/SIS/SIS.Email_Tipo_Dica.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[Email_Tipo_Dica]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026
  Descrição   : Dicas de configuração de cada tipo de e-mail (TIPO da fila),
                mostradas no topo dos e-mails do ambiente de teste
                (AMBIENTE = TESTE e AMBIENTE_TESTE_DICAS = S), para a equipe
                aprender o que pode mudar em cada um. TIPO '*' = dicas que
                valem para todos. DICAS: uma por linha, separadas por "|".
                Preenchida só por carga (Carga_SIS_Email_Tipo_Dica.sql); sem
                auditoria nem lixeira (texto de ajuda, como as preferências).

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28b2).
    v1.1 (21/12/2026) - P50b-2b: PARAMETROS (chaves separadas por espaço) = o que
                        dá para configurar no e-mail, citado pelo número no
                        rodapé. Vazio = sem a linha (todo e-mail a clientes e
                        terceiros fica vazio).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Email_Tipo_Dica]', N'U') IS NULL
    CREATE TABLE [SIS].[Email_Tipo_Dica]
    (
        TIPO              VARCHAR(30)    NOT NULL,
        NOME              NVARCHAR(100)  NOT NULL,
        DICAS             NVARCHAR(4000) NOT NULL,
        ATIVO             BIT            NOT NULL CONSTRAINT DF_Email_Tipo_Dica_ATIVO           DEFAULT (1),
        DT_CRIACAO        DATETIME2(0)   NOT NULL CONSTRAINT DF_Email_Tipo_Dica_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO   NVARCHAR(100)  NOT NULL CONSTRAINT DF_Email_Tipo_Dica_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO      DATETIME2(0)   NULL,
        USUARIO_ALTERACAO NVARCHAR(100)  NULL,
        CONSTRAINT PK_Email_Tipo_Dica PRIMARY KEY CLUSTERED (TIPO)
    );
GO

IF COL_LENGTH(N'SIS.Email_Tipo_Dica', N'PARAMETROS') IS NULL
    ALTER TABLE [SIS].[Email_Tipo_Dica] ADD PARAMETROS VARCHAR(400) NOT NULL CONSTRAINT DF_Email_Tipo_Dica_PARAMETROS DEFAULT ('');
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Email_Rodape_Parametros.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Email_Rodape_Parametros]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Linha do rodapé dos e-mails internos com o número dos parâmetros
                que configuram aquele e-mail (P50b-2b), em HTML. @Chaves: chaves
                separadas por espaço; a que não existe é ignorada. Sem nenhuma
                válida, devolve vazio. Usada só pelo SIS_Email_Enfileirar.
                Nunca NULL.

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2b).

  Homologação:
    -- SELECT SIS.fn_SIS_Email_Rodape_Parametros('LIXEIRA_AVISO_GRUPO LIXEIRA_AVISO_DIAS');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Email_Rodape_Parametros] (@Chaves VARCHAR(400))
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @Lista NVARCHAR(MAX);
    DECLARE @Qtd   INT;

    SELECT @Lista = STRING_AGG(CONVERT(NVARCHAR(MAX), N'nº ' + CONVERT(NVARCHAR(10), x.NUMERO)), N', ') WITHIN GROUP (ORDER BY x.NUMERO),
           @Qtd   = COUNT(*)
    FROM (SELECT DISTINCT p.NUMERO
          FROM STRING_SPLIT(ISNULL(@Chaves, ''), ' ') s
          INNER JOIN SIS.Parametro p WITH (NOLOCK) ON p.CHAVE = LTRIM(RTRIM(s.value))
          WHERE LTRIM(RTRIM(s.value)) <> '' AND p.NUMERO > 0) x;

    IF ISNULL(@Qtd, 0) = 0 RETURN N'';

    RETURN N'<div>Configurável ' + CASE WHEN @Qtd = 1 THEN N'no parâmetro ' ELSE N'nos parâmetros ' END + @Lista
         + N' (busque pelo número na tela de Parâmetros do sistema)</div>';
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Email_HTML.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Email_HTML]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Moldura padrão de todo e-mail do sistema (PADRAO_EMAIL seções
                3 e 4): container branco centralizado, logomarca, cabeçalho
                colorido pela severidade, o conteúdo e o rodapé de rastreio.
                A orquestradora monta só o miolo (@Conteudo, já em HTML, com
                o texto digitado escapado por fn_SIS_Texto_HTML) e chama esta
                function: o visual fica igual em todo o sistema.
                @Severidade: INFO (cor EMPRESA_COR_PRINCIPAL), ALERTA (cor
                EMAIL_COR_ALERTA e a palavra ALERTA no título) ou SUCESSO
                (cor EMAIL_COR_SUCESSO). Cores sempre dos parâmetros.
                @Rotina: nome da procedure que gerou (variável @NomeProc).
                @Grupo : código do grupo (só em e-mail interno).
                @Externo = 1: e-mail a cliente/terceiro; rodapé sem dados
                técnicos (razão social, CNPJ se EMAIL_RODAPE_CNPJ = S, e aviso
                de não responder).
                Logomarca: <img src="cid:logo_empresa">; o serviço embute o
                arquivo do parâmetro EMPRESA_LOGO_EMAIL com esse CID sempre
                que o corpo citar "cid:logo_empresa".

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (17/11/2026) - Nome do sistema no rodapé pelo parâmetro SISTEMA_NOME.
    v1.2 (17/11/2026) - Logomarca conforme EMAIL_LOGO_MODO: EMBUTIDA (cid,
                        anexada pelo serviço), ENDERECO (EMAIL_LOGO_ENDERECO)
                        ou SEM_IMAGEM.
    v1.3 (20/11/2026) - CNPJ no rodapé do e-mail externo só se o parâmetro
                        EMAIL_RODAPE_CNPJ = S (pedido do Celso: tirar o CNPJ
                        do boletim; fábrica = N).
    v1.4 (21/12/2026) - P50b-2b: marca <!--PARAMETROS--> no rodapé interno,
                        trocada pelo SIS_Email_Enfileirar pelo número dos
                        parâmetros que configuram o e-mail.

  Homologação (LOCAL):
    -- SELECT SIS.fn_SIS_Email_HTML(N'Teste', 'INFO', N'<p>Olá</p>', N'[SIS].[Teste]', 'SIS_ALERTA', 0);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Email_HTML]
(
    @Titulo      NVARCHAR(200),
    @Severidade  VARCHAR(10),
    @Conteudo    NVARCHAR(MAX),
    @Rotina      NVARCHAR(256),
    @Grupo       VARCHAR(30),
    @Externo     BIT
)
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @Sev    VARCHAR(10)   = UPPER(ISNULL(@Severidade, 'INFO'));
    DECLARE @Cor    VARCHAR(7);
    DECLARE @Titul  NVARCHAR(300) = UPPER(SIS.fn_SIS_Texto_HTML(ISNULL(@Titulo, N'')));
    DECLARE @Razao  NVARCHAR(400) = SIS.fn_SIS_Texto_HTML(ISNULL(SIS.fn_SIS_Empresa_Razao_Social(), N''));
    DECLARE @Rodape NVARCHAR(MAX);
    DECLARE @Modo   VARCHAR(20)   = UPPER(ISNULL(SIS.fn_SIS_Parametro('EMAIL_LOGO_MODO'), N'EMBUTIDA'));
    DECLARE @Url    NVARCHAR(500) = LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('EMAIL_LOGO_ENDERECO'), N'')));
    DECLARE @Logo   NVARCHAR(MAX);
    DECLARE @Sistema NVARCHAR(400) = SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N''), N'SistemaCMJ'));

    SET @Cor = CASE @Sev WHEN 'ALERTA'  THEN SIS.fn_SIS_Parametro_Cor('EMAIL_COR_ALERTA')
                         WHEN 'SUCESSO' THEN SIS.fn_SIS_Parametro_Cor('EMAIL_COR_SUCESSO')
                         ELSE SIS.fn_SIS_Parametro_Cor('EMPRESA_COR_PRINCIPAL') END;
    SET @Cor = ISNULL(NULLIF(@Cor, ''), '#333333');
    IF @Sev = 'ALERTA' SET @Titul = N'ALERTA - ' + @Titul;

    IF ISNULL(@Externo, 0) = 1
        SET @Rodape = N'<div style="font-weight:bold;">' + @Razao + N'</div>'
                    + CASE WHEN SIS.fn_SIS_Parametro_SN('EMAIL_RODAPE_CNPJ') = 1
                           THEN N'<div>CNPJ ' + ISNULL(SIS.fn_SIS_Mascarar_CPF_CNPJ(SIS.fn_SIS_Empresa_CNPJ(), 0), N'') + N'</div>' ELSE N'' END
                    + N'<div style="margin-top:6px;">Este e-mail foi enviado automaticamente. Por favor, não responda.</div>';
    ELSE
        SET @Rodape = N'<div>Gerado automaticamente pelo sistema ' + @Sistema + N': ' + SIS.fn_SIS_Texto_HTML(ISNULL(@Rotina, N'')) + N'</div>'
                    + N'<div>Emitido em: ' + ISNULL(SIS.fn_SIS_Formatar_Data_Hora(CAST(SYSDATETIME() AS DATETIME2(0))), N'') + N'</div>'
                    + CASE WHEN ISNULL(@Grupo, '') <> '' THEN N'<div>Grupo de Destinatários: ' + SIS.fn_SIS_Texto_HTML(@Grupo) + N'</div>' ELSE N'' END
                    + N'<!--PARAMETROS-->'
                    + N'<div style="margin-top:6px;font-weight:bold;">' + @Razao + N'</div>';

    SET @Logo = CASE WHEN @Modo = 'SEM_IMAGEM' THEN N''
                     WHEN @Modo = 'ENDERECO' AND @Url LIKE N'https://%' AND @Url NOT LIKE N'%"%'
                          THEN N'<div style="padding:16px 20px;"><img src="' + @Url + N'" alt="' + @Razao + N'" style="max-height:60px;"></div>'
                     ELSE N'<div style="padding:16px 20px;"><img src="cid:logo_empresa" alt="' + @Razao + N'" style="max-height:60px;"></div>' END;

    RETURN N'<!DOCTYPE html><html><head><meta charset="UTF-8"></head>'
         + N'<body style="margin:0;padding:20px;background:#eeeeee;font-family:Arial,''Segoe UI'',sans-serif;color:#333333;">'
         + N'<div style="max-width:700px;margin:0 auto;background:#ffffff;box-shadow:0 1px 4px rgba(0,0,0,0.15);">'
         + @Logo
         + N'<div style="background:' + @Cor + N';color:#ffffff;font-weight:bold;padding:12px 20px;font-size:15px;">' + @Titul + N'</div>'
         + N'<div style="padding:20px;font-size:14px;line-height:1.5;">' + ISNULL(@Conteudo, N'') + N'</div>'
         + N'<div style="background:#f9f9f9;padding:12px 20px;font-size:11px;color:#777777;border-top:1px solid #eeeeee;">' + @Rodape + N'</div>'
         + N'</div></body></html>';
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Email_Enfileirar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Email_Enfileirar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Única porta de entrada da fila de e-mails (PADRAO_EMAIL seção
                1). Chamada pelas orquestradoras e rotinas, nunca pela tela.
                Só faz INSERT: quem envia é o serviço.
                - Destinatários: ";" ou "," como separador; endereços
                  inválidos são descartados (e registrados no log); sem
                  nenhum válido, não grava e devolve @IdEmail = NULL.
                - @ChaveOrigem repetida: não grava de novo; devolve o
                  @IdEmail que já existe (o mesmo aviso nunca sai duas
                  vezes).
                - Banco _LOCAL (teste): o e-mail vai só para o parâmetro
                  EMAIL_TESTE, com "[TESTE]" no assunto e o endereço pedido
                  guardado em PARA_ORIGINAL (MODO_TESTE = 1). Proteção
                  extra, além do @bRunLocal das orquestradoras.
                  Exceção: tipo listado em EMAIL_LOCAL_LIBERADOS (separado
                  por vírgula) sai de verdade mesmo no _LOCAL (v1.1).
                - AMBIENTE = TESTE (instalação de teste na CMJ, v1.2): todo
                  e-mail vai para AMBIENTE_TESTE_EMAILS (vazio = EMAIL_TESTE),
                  sem exceção (EMAIL_LOCAL_LIBERADOS não vale aqui).
                - Modo teste (_LOCAL ou TESTE): quadro no topo do corpo com
                  "E-MAIL DE TESTE" e para quem iria (fn_SIS_Email_Aviso_Teste).
                - Assunto sem quebra de linha (texto puro, regra 14).
                - @Anexos: JSON '[{"caminho":"C:\\...\\a.pdf","nome":"a.pdf",
                  "cid":""}]'.
                - ID_LOTE vem do contexto da sessão, se houver.
                Se quem chamou já está numa transação, o INSERT entra nela
                (sai junto com a operação de negócio, ou não sai).
                Erro interno: grava em SIS.Log_Erro e devolve @IdEmail NULL
                (falha de e-mail não desfaz a operação de negócio), salvo se
                a transação de quem chamou ficou condenada (aí repassa o
                erro).

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (17/11/2026) - Exceção controlada à proteção do banco _LOCAL (pedido
                        do Celso, 03c): tipos listados no parâmetro
                        EMAIL_LOCAL_LIBERADOS (ex.: COMUNICADO) saem para os
                        destinatários reais. Vazio = tudo desviado, como antes.
    v1.2 (28/11/2026) - Etapa P28b1 (instalação de teste na CMJ): parâmetro
                        AMBIENTE = TESTE liga o modo teste em qualquer banco,
                        com a lista AMBIENTE_TESTE_EMAILS (vários endereços,
                        cada um conferido); quadro de aviso no topo do corpo.
    v1.3 (21/12/2026) - P50b-2b: rodapé interno com o número dos parâmetros que
                        configuram o e-mail (SIS.Email_Tipo_Dica.PARAMETROS do
                        tipo, ou @Parametros quando quem chama manda a lista).

  Homologação (LOCAL):
    -- DECLARE @Id BIGINT;
    -- EXEC SIS.SIS_Email_Enfileirar @Para = N'x@y.com', @Assunto = N'Teste', @CorpoHTML = N'<p>oi</p>',
    --      @Tipo = 'TESTE', @Origem = N'manual', @IdEmail = @Id OUTPUT; SELECT @Id;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Email_Enfileirar]
    @Para         NVARCHAR(MAX),
    @Assunto      NVARCHAR(400),
    @CorpoHTML    NVARCHAR(MAX),
    @Tipo         VARCHAR(30),
    @Origem       NVARCHAR(256),
    @ChaveOrigem  NVARCHAR(200) = NULL,
    @Cc           NVARCHAR(MAX) = NULL,
    @Cco          NVARCHAR(MAX) = NULL,
    @Grupo        VARCHAR(30)   = NULL,
    @Conta        VARCHAR(10)   = 'INTERNA',
    @Anexos       NVARCHAR(MAX) = NULL,
    @Parametros   VARCHAR(400)  = NULL,
    @IdEmail      BIGINT        OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[SIS].[SIS_Email_Enfileirar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Destinatários';
    DECLARE @ParaOk      NVARCHAR(MAX);
    DECLARE @CcOk        NVARCHAR(MAX);
    DECLARE @CcoOk       NVARCHAR(MAX);
    DECLARE @Invalidos   NVARCHAR(MAX);
    DECLARE @ParaOrig    NVARCHAR(MAX) = N'';
    DECLARE @AmbTeste    BIT           = CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'')))) = N'TESTE' THEN 1 ELSE 0 END;
    DECLARE @Teste       BIT           = CASE WHEN DB_NAME() LIKE N'%[_]LOCAL' OR @AmbTeste = 1 THEN 1 ELSE 0 END;
    DECLARE @Destinos    NVARCHAR(MAX);
    DECLARE @PosCorpo    INT;
    DECLARE @IdLote      BIGINT        = TRY_CONVERT(BIGINT, SESSION_CONTEXT(N'ID_LOTE'));
    DECLARE @MinhaTran   BIT           = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;

    SET @IdEmail = NULL;

    BEGIN TRY
        SET @ChaveOrigem = NULLIF(LTRIM(RTRIM(@ChaveOrigem)), N'');
        SET @Tipo        = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Conta       = UPPER(LTRIM(RTRIM(ISNULL(@Conta, 'INTERNA'))));
        SET @Assunto     = LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(@Assunto, N''), NCHAR(13) + NCHAR(10), N' '), NCHAR(13), N' '), NCHAR(10), N' '), NCHAR(9), N' ')));

        IF @ChaveOrigem IS NOT NULL
        BEGIN
            SELECT @IdEmail = f.ID_EMAIL FROM SIS.Email_Fila f WHERE f.CHAVE_ORIGEM = @ChaveOrigem;
            IF @IdEmail IS NOT NULL RETURN;
        END;

        -- Separa válidos e inválidos (sem repetir, na ordem em que vieram)
        WITH e AS
        (
            SELECT x.LISTA, LTRIM(RTRIM(s.value)) AS EMAIL, MIN(s.ordinal) AS ORDEM
            FROM (VALUES (1, ISNULL(@Para, N'')), (2, ISNULL(@Cc, N'')), (3, ISNULL(@Cco, N''))) x (LISTA, TEXTO)
            CROSS APPLY STRING_SPLIT(REPLACE(x.TEXTO, N',', N';'), N';', 1) s
            WHERE LTRIM(RTRIM(s.value)) <> N''
            GROUP BY x.LISTA, LTRIM(RTRIM(s.value))
        )
        SELECT @ParaOk    = STRING_AGG(CASE WHEN e.LISTA = 1 AND SIS.fn_SIS_Email_Valido(e.EMAIL) = 1 THEN CONVERT(NVARCHAR(MAX), e.EMAIL) END, N'; ') WITHIN GROUP (ORDER BY e.LISTA, e.ORDEM),
               @CcOk      = STRING_AGG(CASE WHEN e.LISTA = 2 AND SIS.fn_SIS_Email_Valido(e.EMAIL) = 1 THEN CONVERT(NVARCHAR(MAX), e.EMAIL) END, N'; ') WITHIN GROUP (ORDER BY e.LISTA, e.ORDEM),
               @CcoOk     = STRING_AGG(CASE WHEN e.LISTA = 3 AND SIS.fn_SIS_Email_Valido(e.EMAIL) = 1 THEN CONVERT(NVARCHAR(MAX), e.EMAIL) END, N'; ') WITHIN GROUP (ORDER BY e.LISTA, e.ORDEM),
               @Invalidos = STRING_AGG(CASE WHEN SIS.fn_SIS_Email_Valido(e.EMAIL) = 0 THEN CONVERT(NVARCHAR(MAX), e.EMAIL) END, N'; ') WITHIN GROUP (ORDER BY e.LISTA, e.ORDEM)
        FROM e;

        SET @ParaOk = ISNULL(@ParaOk, N'');
        SET @CcOk   = ISNULL(@CcOk, N'');
        SET @CcoOk  = ISNULL(@CcoOk, N'');

        IF ISNULL(@Invalidos, N'') <> N''
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, 0,
                    LEFT(N'Endereços inválidos descartados (' + ISNULL(@Origem, N'') + N' / ' + @Tipo + N'): ' + @Invalidos, 4000), 0, SYSDATETIME());

        IF @ParaOk = N''
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, 0,
                    LEFT(N'E-mail não enfileirado: nenhum destinatário válido (' + ISNULL(@Origem, N'') + N' / ' + @Tipo + N' / ' + @Assunto + N').', 4000), 0, SYSDATETIME());
            RETURN;
        END;

        -- Rodapé interno: a marca da fn_SIS_Email_HTML vira o número dos parâmetros (P50b-2b)
        SET @EtapaAtual = 'Parâmetros no rodapé';
        IF @Parametros IS NULL
            SELECT @Parametros = d.PARAMETROS FROM SIS.Email_Tipo_Dica d WITH (NOLOCK) WHERE d.TIPO = @Tipo AND d.ATIVO = 1;
        SET @CorpoHTML = REPLACE(ISNULL(@CorpoHTML, N''), N'<!--PARAMETROS-->', SIS.fn_SIS_Email_Rodape_Parametros(@Parametros));

        SET @EtapaAtual = 'Modo teste';
        IF @Teste = 1 AND @AmbTeste = 0
           AND EXISTS (SELECT 1 FROM STRING_SPLIT(ISNULL(SIS.fn_SIS_Parametro('EMAIL_LOCAL_LIBERADOS'), N''), N',') l
                       WHERE UPPER(LTRIM(RTRIM(l.value))) = UPPER(@Tipo))
            SET @Teste = 0;   -- tipo liberado: sai para os destinatários reais

        IF @Teste = 1
        BEGIN
            SET @ParaOrig = @ParaOk
                          + CASE WHEN @CcOk  <> N'' THEN N' | cc: '  + @CcOk  ELSE N'' END
                          + CASE WHEN @CcoOk <> N'' THEN N' | cco: ' + @CcoOk ELSE N'' END;
            SET @Destinos = CASE WHEN @AmbTeste = 1 THEN ISNULL(SIS.fn_SIS_Parametro('AMBIENTE_TESTE_EMAILS'), N'') ELSE N'' END;
            IF LTRIM(RTRIM(@Destinos)) = N'' SET @Destinos = ISNULL(SIS.fn_SIS_Parametro('EMAIL_TESTE'), N'');

            -- Só os endereços válidos da lista de teste, sem repetir, na ordem
            SELECT @ParaOk = ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), d.EMAIL), N'; ') WITHIN GROUP (ORDER BY d.ORDEM), N'')
            FROM (SELECT LTRIM(RTRIM(s.value)) AS EMAIL, MIN(s.ordinal) AS ORDEM
                  FROM STRING_SPLIT(REPLACE(@Destinos, N',', N';'), N';', 1) s
                  WHERE SIS.fn_SIS_Email_Valido(LTRIM(RTRIM(s.value))) = 1
                  GROUP BY LTRIM(RTRIM(s.value))) d;
            SET @CcOk     = N'';
            SET @CcoOk    = N'';
            SET @Assunto  = N'[TESTE] ' + @Assunto;

            IF @ParaOk = N''
            BEGIN
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, 0, N'E-mail não enfileirado: lista de e-mails de teste (AMBIENTE_TESTE_EMAILS / EMAIL_TESTE) vazia ou inválida.', 0, SYSDATETIME());
                RETURN;
            END;

            -- Quadro "E-MAIL DE TESTE" logo depois do <body>, ou no começo se não houver
            SET @CorpoHTML = ISNULL(@CorpoHTML, N'');
            SET @PosCorpo  = CHARINDEX(N'<body', @CorpoHTML);
            SET @PosCorpo  = CASE WHEN @PosCorpo > 0 THEN CHARINDEX(N'>', @CorpoHTML, @PosCorpo) ELSE 0 END;
            SET @CorpoHTML = STUFF(@CorpoHTML, @PosCorpo + 1, 0, SIS.fn_SIS_Email_Aviso_Teste(LEFT(@ParaOrig, 4000), @Tipo, LTRIM(RTRIM(ISNULL(@Grupo, '')))));
        END;

        SET @EtapaAtual = 'Gravação';
        IF @MinhaTran = 1 BEGIN TRANSACTION;

        INSERT INTO SIS.Email_Fila (CHAVE_ORIGEM, TIPO, CONTA, GRUPO, PARA, CC, CCO, PARA_ORIGINAL, ASSUNTO, CORPO_HTML, ORIGEM, ID_LOTE, MODO_TESTE)
        VALUES (@ChaveOrigem, @Tipo, @Conta, LTRIM(RTRIM(ISNULL(@Grupo, ''))), LEFT(@ParaOk, 2000), LEFT(@CcOk, 2000), LEFT(@CcoOk, 2000),
                LEFT(@ParaOrig, 4000), LEFT(@Assunto, 400), ISNULL(@CorpoHTML, N''), LEFT(ISNULL(@Origem, N''), 256), @IdLote, @Teste);

        SET @IdEmail = SCOPE_IDENTITY();

        IF ISNULL(@Anexos, N'') <> N''
            INSERT INTO SIS.Email_Fila_Anexo (ID_EMAIL, CAMINHO, NOME_EXIBICAO, CID, ORDEM)
            SELECT @IdEmail,
                   LTRIM(RTRIM(j.caminho)),
                   ISNULL(NULLIF(LTRIM(RTRIM(j.nome)), N''), RIGHT(LTRIM(RTRIM(j.caminho)), CHARINDEX(N'\', REVERSE(N'\' + LTRIM(RTRIM(j.caminho)))) - 1)),
                   LTRIM(RTRIM(ISNULL(j.cid, ''))),
                   CAST(k.[key] AS SMALLINT) + 1
            FROM OPENJSON(@Anexos) k
            CROSS APPLY OPENJSON(k.value) WITH (caminho NVARCHAR(1000) '$.caminho', nome NVARCHAR(260) '$.nome', cid VARCHAR(60) '$.cid') j
            WHERE LTRIM(RTRIM(ISNULL(j.caminho, N''))) <> N'';

        IF @MinhaTran = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @MinhaTran = 1 AND @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        -- Mesma chave gravada ao mesmo tempo por outra sessão: devolve a que ficou
        IF ERROR_NUMBER() IN (2601, 2627) AND @ChaveOrigem IS NOT NULL AND XACT_STATE() <> -1
        BEGIN
            SELECT @IdEmail = f.ID_EMAIL FROM SIS.Email_Fila f WHERE f.CHAVE_ORIGEM = @ChaveOrigem;
            RETURN;
        END;

        IF XACT_STATE() = -1 THROW;

        SET @IdEmail = NULL;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Backup_Conferir_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Backup_Conferir_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 20/11/2026
  Descrição   : Rotina agendada (BACKUP_CONFERIR, de hora em hora): avisa por
                e-mail (parâmetro EMAIL_ADMIN_ALERTA) quando o backup ATRASA:
                  - último backup COMPLETO ok há mais de BACKUP_HORAS_ALERTA_COMPLETO;
                  - último backup do LOG ok há mais de BACKUP_HORAS_ALERTA_LOG
                    (só depois do primeiro completo);
                  - último TESTE de restauração ok há mais de BACKUP_DIAS_ALERTA_TESTE.
                Cada aviso sai no máximo uma vez por dia (chave de origem com a
                data). Sem nenhum backup registrado ainda: não avisa (servidor
                recém-instalado).

  Changelog:
    v1.0 (20/11/2026) - Criação (etapa 03d, backup no servidor).
    v1.1 (21/12/2026) - P50b-2b: o rodapé cita o número dos parâmetros do atraso.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Backup_Conferir_Processar]
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Para NVARCHAR(400) = LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('EMAIL_ADMIN_ALERTA'), N'')));
    DECLARE @HorasCompleto INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BACKUP_HORAS_ALERTA_COMPLETO'), 26);
    DECLARE @HorasLog INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BACKUP_HORAS_ALERTA_LOG'), 3);
    DECLARE @DiasTeste INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BACKUP_DIAS_ALERTA_TESTE'), 8);
    DECLARE @UltCompleto DATETIME2(0) = (SELECT MAX(b.DT_INICIO) FROM SIS.Backup_Execucao b WHERE b.TIPO = 'COMPLETO' AND b.SITUACAO = 'OK');
    DECLARE @UltLog DATETIME2(0) = (SELECT MAX(b.DT_INICIO) FROM SIS.Backup_Execucao b WHERE b.TIPO IN ('LOG', 'COMPLETO') AND b.SITUACAO = 'OK');
    DECLARE @UltTeste DATETIME2(0) = (SELECT MAX(b.DT_INICIO) FROM SIS.Backup_Execucao b WHERE b.TIPO = 'TESTE' AND b.SITUACAO = 'OK');
    DECLARE @Agora DATETIME2(0) = SYSDATETIME();
    DECLARE @Problemas NVARCHAR(MAX) = N'';
    DECLARE @Corpo NVARCHAR(MAX), @IdEmail BIGINT, @Chave NVARCHAR(200);

    IF @Para = N'' OR NOT EXISTS (SELECT 1 FROM SIS.Backup_Execucao) RETURN;

    IF @UltCompleto IS NULL OR @UltCompleto < DATEADD(HOUR, -@HorasCompleto, @Agora)
        SET @Problemas += N'<li>Backup completo: o último sem erro foi em ' + ISNULL(SIS.fn_SIS_Formatar_Data_Hora(@UltCompleto), N'(nenhum)') + N'.</li>';
    IF @UltCompleto IS NOT NULL AND @UltLog < DATEADD(HOUR, -@HorasLog, @Agora)
        SET @Problemas += N'<li>Backup do log (de hora em hora): o último sem erro foi em ' + ISNULL(SIS.fn_SIS_Formatar_Data_Hora(@UltLog), N'(nenhum)') + N'.</li>';
    -- teste: só cobra depois que o servidor tem backups há mais de @DiasTeste dias
    IF (SELECT MIN(b.DT_INICIO) FROM SIS.Backup_Execucao b WHERE b.TIPO = 'COMPLETO' AND b.SITUACAO = 'OK') < DATEADD(DAY, -@DiasTeste, @Agora)
       AND (@UltTeste IS NULL OR @UltTeste < DATEADD(DAY, -@DiasTeste, @Agora))
        SET @Problemas += N'<li>Teste de restauração: o último sem erro foi em ' + ISNULL(SIS.fn_SIS_Formatar_Data_Hora(@UltTeste), N'(nenhum)') + N'.</li>';

    IF @Problemas = N'' RETURN;

    SET @Corpo = SIS.fn_SIS_Email_HTML(N'Backup atrasado', 'ALERTA',
        N'<p>O backup do banco <b>' + SIS.fn_SIS_Texto_HTML(DB_NAME()) + N'</b> está atrasado:</p><ul>' + @Problemas + N'</ul>'
        + N'<p>Confira se o servidor ficou desligado, se as tarefas "SisCMJ - Backup" estão ativas no Agendador de Tarefas e o arquivo backup.log na pasta do backup.</p>',
        N'[SIS].[SIS_Backup_Conferir_Processar]', NULL, 0);
    SET @Chave = N'BACKUP_ATRASO_' + CONVERT(NVARCHAR(8), @Agora, 112);
    EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = N'ALERTA: backup do sistema atrasado', @CorpoHTML = @Corpo,
         @Tipo = 'ALERTA', @Origem = N'[SIS].[SIS_Backup_Conferir_Processar]',
         @Parametros = 'EMAIL_ADMIN_ALERTA BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG BACKUP_DIAS_ALERTA_TESTE',
         @ChaveOrigem = @Chave, @IdEmail = @IdEmail OUTPUT;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Email_Tipo_Dica.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Email_Tipo_Dica]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026
  Descrição   : Dicas de configuração dos tipos de e-mail que o sistema manda
                (aparecem nos e-mails do ambiente de teste). Só insere o que
                falta (PADRAO_SQL regra 39). Tipo de e-mail novo: acrescentar
                aqui a linha dele.

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28b2): todos (*), ALERTA, ALERTA_EMAIL,
                        NOTA_VERSAO, LIXEIRA_AVISO, COMUNICADO e COMUNICADO_PREVIA.
    v1.1 (05/12/2026) - P01b: CALENDARIO_AVISO.
    v1.2 (06/12/2026) - P02e1: OCORRENCIA_AUTOMATICA.
    v1.3 (06/12/2026) - P33b2: LIVRO_ENTREGA_AVISO e LIVRO_CAIXA (envio do livro ao contador).
    v1.4 (21/12/2026) - P49: SALDO_INICIAL.
    v1.5 (21/12/2026) - P50b-2b: SAUDE_DIARIA e os parâmetros citados no rodapé
                        de cada tipo (PARAMETROS; aqui a carga é a dona e
                        acerta também as linhas que já existem).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Email_Tipo_Dica (TIPO, NOME, DICAS)
SELECT v.TIPO, v.NOME, v.DICAS
FROM (VALUES
        ('*', N'Todos os e-mails',
         N'Nome do sistema no remetente e nos textos: parâmetro SISTEMA_NOME (Sistema › Configuração › Parâmetros).|Logomarca e cores do e-mail: parâmetros EMPRESA_LOGO_EMAIL, EMPRESA_COR_PRINCIPAL e EMAIL_COR_ALERTA.|CNPJ no rodapé dos e-mails a clientes e terceiros: parâmetro EMAIL_RODAPE_CNPJ.|Ver tudo o que o sistema mandou, reenviar ou cancelar: Sistema › E-mails › E-mails enviados.'),
        ('ALERTA', N'Alerta técnico (backup, atualização, restauração)',
         N'Quem recebe: o endereço do parâmetro EMAIL_ADMIN_ALERTA.|Quando o atraso do backup vira alerta: parâmetros BACKUP_HORAS_ALERTA_COMPLETO, BACKUP_HORAS_ALERTA_LOG e BACKUP_DIAS_ALERTA_TESTE.|Situação dos backups e restauração: Sistema › Backups.'),
        ('ALERTA_EMAIL', N'Aviso de e-mail que não saiu',
         N'Quem recebe: o endereço do parâmetro EMAIL_ADMIN_ALERTA.|Reenviar ou cancelar o e-mail com problema: Sistema › E-mails › E-mails enviados.'),
        ('NOTA_VERSAO', N'Nota de versão nova instalada',
         N'Quem recebe: o grupo de e-mail do parâmetro VERSAO_AVISO_GRUPO (Sistema › E-mails › Grupos de e-mail).|Ligar ou desligar este e-mail: parâmetro VERSAO_AVISO_EMAIL_ATIVO.|Janela "O que há de novo" nas telas: parâmetros NOVIDADES_AVISO_ATIVO e NOVIDADES_VERSOES_MAX. Todas as notas: Sistema › Versões.'),
        ('LIXEIRA_AVISO', N'Aviso do que vai ser apagado da lixeira',
         N'Quem recebe: o grupo de e-mail do parâmetro LIXEIRA_AVISO_GRUPO (Sistema › E-mails › Grupos de e-mail).|Com quantos dias de antecedência avisa: parâmetro LIXEIRA_AVISO_DIAS.|Quanto tempo fica guardado: parâmetro LIXEIRA_DIAS_GUARDA ou o prazo de cada tela (Sistema › Lixeira › aba Prazos).'),
        ('COMUNICADO', N'Comunicado (boletim)',
         N'Quem recebe: os grupos de e-mail do comunicado (Sistema › E-mails › Grupos de e-mail).|Conta de envio: a Externa, quando existir o e-mail do domínio da empresa; até lá sai pela conta interna.'),
        ('COMUNICADO_PREVIA', N'Prévia de comunicado para aprovar',
         N'Quem recebe a prévia: o grupo de aprovação do comunicado (Sistema › E-mails › Grupos de e-mail).|O comunicado só sai para os destinatários depois de aprovado.'),
        ('CALENDARIO_AVISO', N'Aviso do calendário de dias úteis',
         N'Quem recebe: o grupo de e-mail do parâmetro CALENDARIO_AVISO_GRUPO (fábrica: SISTEMA_AVISO; Sistema › E-mails › Grupos de e-mail).|Quando avisa: falha da rotina "Calendário: estender" ou calendário pronto com menos anos à frente que o parâmetro CALENDARIO_AVISO_ANOS.|Situação e botão Refazer calendário: Cadastros › Feriados.'),
        ('OCORRENCIA_AUTOMATICA', N'Geração automática das ocorrências mensais',
         N'Quem recebe: o grupo de e-mail do parâmetro FIN_OCORRENCIA_AUTO_GRUPO (fábrica: SISTEMA_AVISO).|Quando avisa: no dia em que a rotina "Ocorrências mensais: gerar" lança algo (resumo) ou deixa ocorrências de fora (ALERTA, repete a cada dia até serem geradas).|Liga e desliga: parâmetro FIN_OCORRENCIA_AUTO_ATIVA; lotes gerados em Financeiro › Ocorrências mensais › Lotes.'),
        ('LIVRO_ENTREGA_AVISO', N'Livro caixa alterado depois de entregue',
         N'Quem recebe: o grupo de e-mail do parâmetro FIN_LIVRO_AVISO_GRUPO (fábrica: SISTEMA_AVISO).|Quando avisa: a rotina "Livro caixa: conferir entregas" achou lançamentos alterados depois da entrega (cada entrega é avisada uma vez); quantos meses para trás: FIN_LIVRO_CONFERIR_MESES.|Onde ver: Financeiro › Livro caixa contábil, aba Entregas.'),
        ('LIVRO_CAIXA', N'Livro caixa contábil enviado ao contador',
         N'Quem recebe: os e-mails escolhidos na hora do envio (já vêm os do grupo do parâmetro FIN_LIVRO_ENTREGA_GRUPO, fábrica: CONTABILIDADE).|Vai com a planilha do livro em anexo; cada envio fica registrado em Financeiro › Livro caixa contábil, aba Entregas.')
        ,('SALDO_INICIAL', N'Saldo inicial de conta corrigido',
         N'Quem recebe: o grupo de e-mail do parâmetro BANCO_SALDO_INICIAL_AVISO_GRUPO (fábrica: SISTEMA_AVISO; vazio = não avisa).|Quando avisa: a cada correção do saldo inicial (valor ou data) em Bancos › Contas bancárias.|Quem pode corrigir: a ação "Corrigir o saldo inicial da conta" em Sistema › Perfis (os administradores já têm).')
        ,('SAUDE_DIARIA', N'Resumo diário do sistema',
         N'Quem recebe: o grupo de e-mail do parâmetro SAUDE_DIARIA_GRUPO (Sistema › E-mails › Grupos de e-mail).|Mandar todo dia ou só quando houver erro: parâmetro SAUDE_DIARIA_SEM_NOVIDADE.')
     ) v (TIPO, NOME, DICAS)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Email_Tipo_Dica d WHERE d.TIPO = v.TIPO);
GO

/* Parâmetros citados no rodapé (P50b-2b). Só e-mail interno: tipo que vai a cliente ou terceiro (COMUNICADO, LIVRO_CAIXA) fica vazio. */
UPDATE d
   SET d.PARAMETROS        = ISNULL(v.PARAMETROS, ''),
       d.DT_ALTERACAO      = SYSDATETIME(),
       d.USUARIO_ALTERACAO = N'carga P50b'
FROM SIS.Email_Tipo_Dica d
LEFT JOIN (VALUES
        (CAST('ALERTA' AS VARCHAR(30)), CAST('EMAIL_ADMIN_ALERTA' AS VARCHAR(400))),   -- o backup atrasado manda a lista dele
        ('ALERTA_EMAIL',          'EMAIL_ADMIN_ALERTA EMAIL_TENTATIVAS_MAX'),
        ('NOTA_VERSAO',           'VERSAO_AVISO_GRUPO VERSAO_AVISO_EMAIL_ATIVO'),
        ('LIXEIRA_AVISO',         'LIXEIRA_AVISO_GRUPO LIXEIRA_AVISO_DIAS LIXEIRA_DIAS_GUARDA'),
        ('CALENDARIO_AVISO',      'CALENDARIO_AVISO_GRUPO CALENDARIO_AVISO_ANOS'),
        ('OCORRENCIA_AUTOMATICA', 'FIN_OCORRENCIA_AUTO_GRUPO FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_MESES_FRENTE'),
        ('LIVRO_ENTREGA_AVISO',   'FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CONFERIR_MESES FIN_LIVRO_ENTREGA_DIA_LIMITE'),
        ('SALDO_INICIAL',         'BANCO_SALDO_INICIAL_AVISO_GRUPO'),
        ('SAUDE_DIARIA',          'SAUDE_DIARIA_GRUPO SAUDE_DIARIA_SEM_NOVIDADE')
     ) v (TIPO, PARAMETROS) ON v.TIPO = d.TIPO
WHERE d.PARAMETROS <> ISNULL(v.PARAMETROS, '');
GO

PRINT N'Pacote p50b2b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
