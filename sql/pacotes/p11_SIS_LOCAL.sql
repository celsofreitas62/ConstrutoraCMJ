/*******************************************************************************
  Pacote      : P11 - contatos da empresa no fim dos e-mails a clientes e terceiros (fn_SIS_Email_Rodape_Contato, fn_SIS_Email_HTML v1.5, SIS_Email_Enfileirar v1.4, SIS_Saida_Gravar v1.1); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 22/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote r1 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/P11_Homologacao_Contato_No_Email.sql, P50b2b, 03d (rodape), 02d, P39a e P33b3.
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
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Email_Rodape_Contato.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Email_Rodape_Contato]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Faixa com os contatos da empresa (P11, CAD.Empresa.RODAPE_EMAIL:
                texto livre, uma informação por linha) para o fim dos e-mails a
                clientes e terceiros, em HTML. E-mails e sites viram links; o
                texto digitado é escapado. Mesmo visual da prévia da ficha da
                empresa (js/cad/empresa.js).
                @IdEmpresa: empresa do e-mail. NULL, ou empresa sem o texto:
                usa o da empresa principal da licença. Sem nenhum, devolve
                vazio (o e-mail sai como antes). Quando os contatos não são da
                empresa principal, o nome da empresa aparece acima deles.
                Usada só pelo SIS_Email_Enfileirar. Nunca NULL.

  Changelog:
    v1.0 (22/12/2026) - Criação (P11).

  Homologação:
    -- SELECT SIS.fn_SIS_Email_Rodape_Contato(NULL);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Email_Rodape_Contato] (@IdEmpresa INT)
RETURNS NVARCHAR(MAX)
AS
BEGIN
    DECLARE @Texto  NVARCHAR(1000);
    DECLARE @Nome   NVARCHAR(200);
    DECLARE @Outra  BIT;
    DECLARE @Linhas NVARCHAR(MAX);
    DECLARE @Cor    VARCHAR(7) = ISNULL(NULLIF(SIS.fn_SIS_Parametro_Cor('EMPRESA_COR_SECUNDARIA'), ''), '#A8A8A8');

    SELECT TOP (1) @Texto = REPLACE(LTRIM(RTRIM(e.RODAPE_EMAIL)), NCHAR(13), N''), @Nome = e.RAZAO_SOCIAL,
           @Outra = CASE WHEN p.CNPJ IS NULL THEN 1 ELSE 0 END
    FROM CAD.Empresa e WITH (NOLOCK)
    LEFT JOIN (SELECT le.CNPJ
               FROM SIS.Licenca l WITH (NOLOCK)
               INNER JOIN SIS.Licenca_Empresa le WITH (NOLOCK) ON le.ID_LICENCA = l.ID_LICENCA AND le.PRINCIPAL = 1
               WHERE l.ATIVA = 1) p ON p.CNPJ = e.CNPJ
    WHERE LTRIM(RTRIM(e.RODAPE_EMAIL)) <> N''
      AND (e.ID_EMPRESA = @IdEmpresa OR p.CNPJ IS NOT NULL)
    ORDER BY CASE WHEN e.ID_EMPRESA = @IdEmpresa THEN 0 ELSE 1 END, e.ID_EMPRESA;

    IF ISNULL(@Texto, N'') = N'' RETURN N'';

    -- linha > palavra: e-mail e site viram link; a pontuação do fim fica fora do link
    WITH palavra AS
    (
        SELECT l.ordinal AS LINHA, w.ordinal AS POS, w.value AS PALAVRA,
               CASE WHEN w.value LIKE N'%[.,;:)]' THEN LEFT(w.value, LEN(w.value) - 1) ELSE w.value END AS NUCLEO
        FROM STRING_SPLIT(REPLACE(@Texto, NCHAR(9), N' '), NCHAR(10), 1) l
        CROSS APPLY STRING_SPLIT(l.value, N' ', 1) w
    ),
    marcada AS
    (
        SELECT p.LINHA, p.POS,
               CASE WHEN SIS.fn_SIS_Email_Valido(p.NUCLEO) = 1
                         THEN N'<a href="mailto:' + SIS.fn_SIS_Texto_HTML(p.NUCLEO) + N'" style="color:#555555;">' + SIS.fn_SIS_Texto_HTML(p.NUCLEO) + N'</a>'
                    WHEN p.NUCLEO LIKE N'www._%._%' OR p.NUCLEO LIKE N'http://_%._%' OR p.NUCLEO LIKE N'https://_%._%'
                         THEN N'<a href="' + CASE WHEN p.NUCLEO LIKE N'www.%' THEN N'https://' ELSE N'' END + SIS.fn_SIS_Texto_HTML(p.NUCLEO)
                              + N'" style="color:#555555;">' + SIS.fn_SIS_Texto_HTML(p.NUCLEO) + N'</a>'
                    ELSE SIS.fn_SIS_Texto_HTML(p.NUCLEO) END
               + CASE WHEN LEN(p.NUCLEO) < LEN(p.PALAVRA) THEN RIGHT(p.PALAVRA, 1) ELSE N'' END AS HTML
        FROM palavra p
    ),
    linha AS
    (
        SELECT m.LINHA, STRING_AGG(CONVERT(NVARCHAR(MAX), m.HTML), N' ') WITHIN GROUP (ORDER BY m.POS) AS HTML
        FROM marcada m
        GROUP BY m.LINHA
    )
    SELECT @Linhas = STRING_AGG(CONVERT(NVARCHAR(MAX), x.HTML), N'<br>') WITHIN GROUP (ORDER BY x.LINHA)
    FROM linha x;

    RETURN N'<div style="margin:0 20px;padding:12px 0 14px;border-top:2px solid ' + @Cor
         + N';font-size:12px;line-height:1.6;color:#555555;text-align:justify;">'
         + CASE WHEN @Outra = 1 THEN N'<b>' + SIS.fn_SIS_Texto_HTML(@Nome) + N'</b><br>' ELSE N'' END
         + ISNULL(@Linhas, N'') + N'</div>';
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
    v1.5 (22/12/2026) - P11: no e-mail externo, marca <!--CONTATO--> antes do
                        rodapé, trocada pelo SIS_Email_Enfileirar pelos
                        contatos da empresa; com eles, o aviso de não
                        responder vira "use os contatos acima" (marcas
                        <!--RESPOSTA-->).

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
                    + N'<div style="margin-top:6px;">Este e-mail foi enviado automaticamente. <!--RESPOSTA-->Por favor, não responda.<!--/RESPOSTA--></div>';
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
         + CASE WHEN ISNULL(@Externo, 0) = 1 THEN N'<!--CONTATO-->' ELSE N'' END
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
    v1.4 (22/12/2026) - P11: e-mail externo com os contatos da empresa
                        (@IdEmpresa; NULL = empresa principal) no fim.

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
    @IdEmpresa    INT           = NULL,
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
    DECLARE @Contato     NVARCHAR(MAX);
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

        -- E-mail a cliente ou terceiro: contatos da empresa (P11)
        SET @EtapaAtual = 'Contatos no rodapé';
        IF @CorpoHTML LIKE N'%<!--CONTATO-->%'
        BEGIN
            SET @Contato   = SIS.fn_SIS_Email_Rodape_Contato(@IdEmpresa);
            SET @CorpoHTML = REPLACE(@CorpoHTML, N'<!--CONTATO-->', @Contato);
            IF @Contato <> N''
                SET @CorpoHTML = REPLACE(@CorpoHTML, N'<!--RESPOSTA-->Por favor, não responda.<!--/RESPOSTA-->', N'Para falar com a empresa, use os contatos acima.');
        END;
        SET @CorpoHTML = REPLACE(REPLACE(@CorpoHTML, N'<!--RESPOSTA-->', N''), N'<!--/RESPOSTA-->', N'');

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
-- Arquivo: sql/objetos/SIS/SIS.SIS_Comunicado_Previa_Gerar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Comunicado_Previa_Gerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Monta a edição da semana (segunda a sexta da data de hoje) com os
                itens ativos e manda a PRÉVIA só para o grupo de aprovação. Prévias
                anteriores ainda pendentes viram DESCARTADA (não acumulam). Semana
                que já teve envio oficial: recusa. Chamada pela rotina (@IdUsuario
                NULL, sem conferir permissão) ou pelo botão "Gerar prévia agora"
                (permissão ENVIAR em SIS_COMUNICADO). Devolve SUCESSO, MENSAGEM, ID
                (ID = ID_COMUNICADO_EDICAO).

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c, boletim semanal da implantação).
    v1.1 (17/11/2026) - Nome do sistema no aviso da prévia pelo parâmetro SISTEMA_NOME.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Comunicado_Previa_Gerar @IdUsuario = 2, @IdComunicado = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Comunicado_Previa_Gerar]
    @IdUsuario     INT = NULL,
    @IdComunicado  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Comunicado_Previa_Gerar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Hoje       DATE          = CAST(SYSDATETIME() AS DATE);
    DECLARE @Inicio     DATE;
    DECLARE @Fim        DATE;
    DECLARE @Titulo     NVARCHAR(150);
    DECLARE @GrupoAprov VARCHAR(30);
    DECLARE @Para       NVARCHAR(MAX);
    DECLARE @Assunto    NVARCHAR(400);
    DECLARE @AssuntoPv  NVARCHAR(400);
    DECLARE @Conteudo   NVARCHAR(MAX);
    DECLARE @Corpo      NVARCHAR(MAX);
    DECLARE @CorpoPv    NVARCHAR(MAX);
    DECLARE @Aviso      NVARCHAR(MAX);
    DECLARE @IdEdicao   BIGINT;
    DECLARE @IdEmail    BIGINT;
    DECLARE @Chave      NVARCHAR(200);
    DECLARE @Usuario    NVARCHAR(100);

    BEGIN TRY
        -- segunda-feira da semana, sem depender de SET DATEFIRST (01/01/1900 foi segunda)
        SET @Inicio = DATEADD(DAY, -(DATEDIFF(DAY, '19000101', @Hoje) % 7), @Hoje);
        SET @Fim    = DATEADD(DAY, 4, @Inicio);

        IF @IdUsuario IS NOT NULL AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_COMUNICADO', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para gerar a prévia do comunicado.';

        SELECT @Titulo = c.TITULO, @GrupoAprov = g.CODIGO
        FROM SIS.Comunicado c
        INNER JOIN SIS.Grupo_Email g ON g.ID_GRUPO_EMAIL = c.ID_GRUPO_EMAIL_APROVACAO
        WHERE c.ID_COMUNICADO = @IdComunicado AND c.ATIVO = 1;

        IF @Recusa = N'' AND @Titulo IS NULL
            SET @Recusa = N'Comunicado não encontrado ou desligado.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM SIS.Comunicado_Edicao e
                                     WHERE e.ID_COMUNICADO = @IdComunicado AND e.DT_INICIO = @Inicio AND e.SITUACAO = 'ENVIADA')
            SET @Recusa = N'O comunicado desta semana já foi enviado.';
        SET @Para = ISNULL(SIS.fn_SIS_Emails_Do_Grupo(@GrupoAprov), N'');
        IF @Recusa = N'' AND @Para = N''
            SET @Recusa = N'O grupo de aprovação do comunicado não tem e-mail ativo.';
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Montagem';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'rotina');
        SET @Assunto   = N'CMJ - ' + @Titulo + N' - semana de ' + LEFT(SIS.fn_SIS_Formatar_Data(@Inicio), 5)
                       + N' a ' + SIS.fn_SIS_Formatar_Data(@Fim);
        SET @Conteudo  = SIS.fn_SIS_Comunicado_Conteudo(@IdComunicado);
        SET @Corpo     = REPLACE(SIS.fn_SIS_Email_HTML(@Titulo, 'INFO', @Conteudo, NULL, NULL, 1), N'<!--CONTATO-->', N'');   -- P11: o comunicado vai para a própria empresa, sem os contatos dela
        SET @AssuntoPv = N'[PRÉVIA] ' + @Assunto;
        SET @Aviso     = N'<div style="background:#FFF3E0;border-left:4px solid #E65100;padding:10px 14px;margin-bottom:16px;">'
                       + N'<b>Prévia para aprovação.</b> Este e-mail ainda não foi enviado aos destinatários. '
                       + N'Para liberar, abra o ' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N''), N'SistemaCMJ')) + N', menu Sistema &gt; E-mails &gt; Comunicados, e clique em "Aprovar e enviar".</div>';
        SET @CorpoPv   = SIS.fn_SIS_Email_HTML(N'Prévia - ' + @Titulo, 'INFO', @Aviso + @Conteudo, @NomeProc, @GrupoAprov, 0);

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        UPDATE e
           SET e.SITUACAO = 'DESCARTADA', e.DT_ALTERACAO = SYSDATETIME(), e.USUARIO_ALTERACAO = @Usuario
        FROM SIS.Comunicado_Edicao e WITH (UPDLOCK, HOLDLOCK)
        WHERE e.ID_COMUNICADO = @IdComunicado AND e.SITUACAO = 'PREVIA';

        INSERT INTO SIS.Comunicado_Edicao (ID_COMUNICADO, DT_INICIO, DT_FIM, ASSUNTO, CORPO_HTML, SITUACAO, USUARIO_CRIACAO)
        VALUES (@IdComunicado, @Inicio, @Fim, @Assunto, @Corpo, 'PREVIA', @Usuario);
        SET @IdEdicao = SCOPE_IDENTITY();

        SET @Chave = N'COMUNICADO_PREVIA:' + CONVERT(NVARCHAR(30), @IdEdicao);
        EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @AssuntoPv, @CorpoHTML = @CorpoPv, @Tipo = 'COMUNICADO_PREVIA',
             @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @GrupoAprov, @Conta = 'INTERNA', @IdEmail = @IdEmail OUTPUT;

        IF @IdEmail IS NULL
            THROW 50001, N'A prévia não entrou na fila de e-mails (veja o log de erros).', 1;

        UPDATE SIS.Comunicado_Edicao SET ID_EMAIL_PREVIA = @IdEmail WHERE ID_COMUNICADO_EDICAO = @IdEdicao;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia gerada e enviada para aprovação.' AS NVARCHAR(400)) AS MENSAGEM, @IdEdicao AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gerar a prévia do comunicado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Saida_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Saida_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Segundo passo de toda saída do menu "Saídas" (P42, conversa
                P39): registra a saída em SIS.Saida e, no envio por e-mail,
                põe o e-mail na fila com o arquivo anexado (o serviço envia).
                Confere de novo VER e a ação na tela (@Tela = caminho do menu).
                Envio por e-mail (@Acao = ENVIAR):
                  - @Para e @Cc com ";" ou "," entre os endereços; todos têm
                    de ser válidos (recusa e diz qual está errado) e no
                    máximo SAIDA_EMAIL_MAX_DESTINATARIOS ao todo;
                  - @CopiaParaMim = 1 põe o e-mail do usuário em cópia;
                  - @Caminho = arquivo já gravado pela API na pasta dos
                    anexos; nome que o destinatário vê = @Arquivo;
                  - corpo na moldura padrão (fn_SIS_Email_HTML, rodapé
                    externo: o e-mail pode ir para fora da empresa), com a
                    mensagem digitada e quem enviou; conta do parâmetro
                    SAIDA_EMAIL_CONTA;
                  - no ambiente de teste a fila desvia para os endereços de
                    teste (SIS_Email_Enfileirar), como todo e-mail.
                Tudo numa transação: sem e-mail na fila, nada é registrado.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_SAIDA, ID_EMAIL.
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).
    v1.1 (22/12/2026) - P11: @IdEmpresa (filtro da tela) para os contatos no
                        fim do e-mail.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Saida_Gravar @IdUsuario = 2, @Tela = 'fin/livro-caixa.html', @Acao = 'EXPORTAR', @Formato = 'XLSX',
    --      @Titulo = N'Teste', @Filtros = N'', @QtdLinhas = 1, @Arquivo = N'Teste.xlsx', @Tamanho = 1, @Hash = '';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Saida_Gravar]
    @IdUsuario     INT,
    @Tela          VARCHAR(200),
    @Acao          VARCHAR(20),
    @Formato       VARCHAR(10),
    @Titulo        NVARCHAR(200),
    @Filtros       NVARCHAR(1000) = N'',
    @QtdLinhas     INT            = 0,
    @Arquivo       NVARCHAR(200)  = N'',
    @Tamanho       BIGINT         = 0,
    @Hash          VARCHAR(64)    = '',
    @Para          NVARCHAR(2000) = N'',
    @Cc            NVARCHAR(2000) = N'',
    @CopiaParaMim  BIT            = 0,
    @Assunto       NVARCHAR(400)  = N'',
    @Mensagem      NVARCHAR(4000) = N'',
    @Caminho       NVARCHAR(400)  = N'',
    @IdEmpresa     INT            = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[SIS].[SIS_Saida_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Msg          NVARCHAR(400) = N'';
    DECLARE @IdItem       INT;
    DECLARE @Item         VARCHAR(40);
    DECLARE @TelaNome     NVARCHAR(80)  = N'';
    DECLARE @Codigo       VARCHAR(10)   = '';
    DECLARE @IdSaida      BIGINT;
    DECLARE @IdEmail      BIGINT;
    DECLARE @Max          INT;
    DECLARE @Invalido     NVARCHAR(256);
    DECLARE @Qtd          INT           = 0;
    DECLARE @UsuNome      NVARCHAR(100) = N'';
    DECLARE @UsuEmail     NVARCHAR(200) = N'';
    DECLARE @Login        NVARCHAR(100);
    DECLARE @Corpo        NVARCHAR(MAX);
    DECLARE @Conteudo     NVARCHAR(MAX);
    DECLARE @Anexos       NVARCHAR(MAX);
    DECLARE @Conta        VARCHAR(10);
    DECLARE @Destinos     NVARCHAR(2000) = N'';
    DECLARE @Origem       NVARCHAR(256);

    BEGIN TRY
        SET @Tela         = LOWER(LTRIM(RTRIM(ISNULL(@Tela, ''))));
        SET @Acao         = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Formato      = UPPER(LTRIM(RTRIM(ISNULL(@Formato, ''))));
        SET @Titulo       = LTRIM(RTRIM(ISNULL(@Titulo, N'')));
        SET @Filtros      = LTRIM(RTRIM(ISNULL(@Filtros, N'')));
        SET @QtdLinhas    = ISNULL(@QtdLinhas, 0);
        SET @Arquivo      = LTRIM(RTRIM(ISNULL(@Arquivo, N'')));
        SET @Tamanho      = ISNULL(@Tamanho, 0);
        SET @Hash         = LTRIM(RTRIM(ISNULL(@Hash, '')));
        SET @Para         = LTRIM(RTRIM(ISNULL(@Para, N'')));
        SET @Cc           = LTRIM(RTRIM(ISNULL(@Cc, N'')));
        SET @CopiaParaMim = ISNULL(@CopiaParaMim, 0);
        SET @Assunto      = LTRIM(RTRIM(ISNULL(@Assunto, N'')));
        SET @Mensagem     = LTRIM(RTRIM(ISNULL(@Mensagem, N'')));
        SET @Caminho      = LTRIM(RTRIM(ISNULL(@Caminho, N'')));

        SELECT TOP (1) @IdItem = i.ID_ITEM, @Item = i.CODIGO, @TelaNome = i.NOME, @Codigo = ISNULL(i.CODIGO_CURTO, '')
        FROM SIS.Item i WITH (NOLOCK)
        WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND LOWER(i.CAMINHO) = @Tela
        ORDER BY i.ID_ITEM;

        SELECT @UsuNome = u.NOME, @UsuEmail = LTRIM(RTRIM(u.EMAIL))
        FROM SIS.Usuario u WITH (NOLOCK)
        WHERE u.ID_USUARIO = @IdUsuario;

        IF @Acao NOT IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR') OR @Formato NOT IN ('PDF', 'XLSX')
            SET @Msg = N'Saída inválida.';
        IF @Msg = N'' AND @IdItem IS NULL
            SET @Msg = N'Esta tela não tem saídas (impressão, Excel, PDF ou e-mail).';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver esta tela.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, @Acao) = 0
            SET @Msg = CASE @Acao
                           WHEN 'IMPRIMIR' THEN N'Você não tem permissão para imprimir nesta tela.'
                           WHEN 'EXPORTAR' THEN N'Você não tem permissão para exportar (Excel ou PDF) nesta tela.'
                           ELSE N'Você não tem permissão para enviar por e-mail nesta tela.'
                       END;

        IF @Msg <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Msg AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
            RETURN;
        END;

        IF @Acao = 'ENVIAR'
        BEGIN
            SET @EtapaAtual = 'Destinatários';
            DROP TABLE IF EXISTS #Destino;
            CREATE TABLE #Destino (TIPO CHAR(2) NOT NULL, EMAIL NVARCHAR(256) NOT NULL);

            INSERT INTO #Destino (TIPO, EMAIL)
            SELECT d.TIPO, d.EMAIL
            FROM (SELECT CAST('TO' AS CHAR(2)) AS TIPO, LTRIM(RTRIM(s.value)) AS EMAIL
                  FROM STRING_SPLIT(REPLACE(@Para, N',', N';'), N';') s
                  UNION ALL
                  SELECT 'CC', LTRIM(RTRIM(s.value))
                  FROM STRING_SPLIT(REPLACE(@Cc, N',', N';'), N';') s
                  UNION ALL
                  SELECT 'CC', @UsuEmail WHERE @CopiaParaMim = 1) d
            WHERE d.EMAIL <> N'';

            -- o mesmo endereço uma vez só (fica no "Para" se estiver nos dois)
            ;WITH r AS (SELECT ROW_NUMBER() OVER (PARTITION BY LOWER(EMAIL) ORDER BY TIPO DESC) AS N FROM #Destino)
            DELETE FROM r WHERE N > 1;

            SET @Max = ISNULL(SIS.fn_SIS_Parametro_Inteiro('SAIDA_EMAIL_MAX_DESTINATARIOS'), 10);
            SELECT @Qtd = COUNT(*) FROM #Destino;
            SELECT TOP (1) @Invalido = d.EMAIL FROM #Destino d WHERE SIS.fn_SIS_Email_Valido(d.EMAIL) = 0 ORDER BY d.EMAIL;

            IF NOT EXISTS (SELECT 1 FROM #Destino WHERE TIPO = 'TO')
                SET @Msg = N'Informe pelo menos um destinatário no campo "Para".';
            IF @Msg = N'' AND @CopiaParaMim = 1 AND SIS.fn_SIS_Email_Valido(@UsuEmail) = 0
                SET @Msg = N'Seu usuário não tem e-mail cadastrado para receber a cópia. Desmarque "Cópia para mim" ou peça ao administrador para cadastrar o e-mail.';
            IF @Msg = N'' AND @Invalido IS NOT NULL
                SET @Msg = N'O endereço "' + LEFT(@Invalido, 120) + N'" não é um e-mail válido. Corrija e envie de novo.';
            IF @Msg = N'' AND @Qtd > @Max
                SET @Msg = N'No máximo ' + CONVERT(NVARCHAR(10), @Max) + N' destinatários por envio (você colocou ' + CONVERT(NVARCHAR(10), @Qtd) + N').';
            IF @Msg = N'' AND (@Caminho = N'' OR @Arquivo = N'')
                SET @Msg = N'O arquivo para anexar não foi gerado.';

            IF @Msg <> N''
            BEGIN
                DROP TABLE IF EXISTS #Destino;
                SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Msg AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
                RETURN;
            END;

            SELECT @Para = STRING_AGG(CONVERT(NVARCHAR(MAX), d.EMAIL), N'; ') FROM #Destino d WHERE d.TIPO = 'TO';
            SELECT @Cc   = ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), d.EMAIL), N'; '), N'') FROM #Destino d WHERE d.TIPO = 'CC';
            SET @Destinos = LEFT(N'Para: ' + @Para + CASE WHEN @Cc <> N'' THEN N' | Cc: ' + @Cc ELSE N'' END, 2000);
            DROP TABLE IF EXISTS #Destino;

            SET @EtapaAtual = 'Montar o e-mail';
            IF @Assunto = N'' SET @Assunto = @Titulo;
            IF @Assunto = N'' SET @Assunto = @TelaNome;
            SET @Conteudo =
                  CASE WHEN @Mensagem <> N''
                       THEN N'<p style="white-space:pre-line">' + SIS.fn_SIS_Texto_HTML(@Mensagem) + N'</p>'
                       ELSE N'' END
                + N'<p>Segue em anexo: <b>' + SIS.fn_SIS_Texto_HTML(@Arquivo) + N'</b>'
                + CASE WHEN @QtdLinhas > 0 THEN N' (' + CONVERT(NVARCHAR(10), @QtdLinhas) + N' linha' + CASE WHEN @QtdLinhas = 1 THEN N'' ELSE N's' END + N')' ELSE N'' END
                + N'.</p>'
                + CASE WHEN @Filtros <> N'' THEN N'<p style="color:#666;font-size:13px">' + SIS.fn_SIS_Texto_HTML(@Filtros) + N'</p>' ELSE N'' END
                + N'<p style="color:#666;font-size:13px">Enviado por ' + SIS.fn_SIS_Texto_HTML(ISNULL(@UsuNome, N''))
                + N' pelo sistema, tela ' + SIS.fn_SIS_Texto_HTML(@TelaNome)
                + CASE WHEN @Codigo <> '' THEN N' (' + CONVERT(NVARCHAR(10), @Codigo) + N')' ELSE N'' END + N'.</p>';
            SET @Corpo  = SIS.fn_SIS_Email_HTML(@Assunto, 'INFO', @Conteudo, @NomeProc, '', 1);
            SET @Anexos = (SELECT @Caminho AS caminho, @Arquivo AS nome, N'' AS cid FOR JSON PATH);
            SET @Conta  = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(SIS.fn_SIS_Parametro('SAIDA_EMAIL_CONTA'), N''), N'INTERNA'))));
            SET @Origem = LEFT(@NomeProc + N' ' + CONVERT(NVARCHAR(200), @Tela), 256);
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Login = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        BEGIN TRANSACTION;

            IF @Acao = 'ENVIAR'
            BEGIN
                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'SAIDA',
                     @Origem = @Origem, @Cc = @Cc, @Conta = @Conta, @Anexos = @Anexos, @IdEmpresa = @IdEmpresa, @IdEmail = @IdEmail OUTPUT;
                IF @IdEmail IS NULL
                BEGIN
                    ROLLBACK TRANSACTION;
                    SELECT CAST(0 AS BIT) AS SUCESSO,
                           CAST(N'Não foi possível colocar o e-mail na fila de envio. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
                           CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
                    RETURN;
                END;
            END;

            INSERT INTO SIS.Saida (ID_USUARIO, ID_ITEM, TELA, ACAO, FORMATO, TITULO, FILTROS, QTD_LINHAS, ARQUIVO, TAMANHO, HASH,
                                   DESTINATARIOS, ASSUNTO, ID_EMAIL, USUARIO_CRIACAO)
            VALUES (@IdUsuario, @IdItem, @Tela, @Acao, @Formato, LEFT(@Titulo, 200), LEFT(@Filtros, 1000), @QtdLinhas, LEFT(@Arquivo, 200),
                    @Tamanho, LEFT(@Hash, 64), @Destinos, CASE WHEN @Acao = 'ENVIAR' THEN @Assunto ELSE N'' END, @IdEmail,
                    ISNULL(@Login, N''));
            SET @IdSaida = SCOPE_IDENTITY();

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Acao = 'ENVIAR' THEN N'E-mail colocado na fila de envio.' ELSE N'Saída registrada.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdSaida AS ID_SAIDA, @IdEmail AS ID_EMAIL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Destino;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(N'Não foi possível concluir a saída. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Entrega_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Entrega_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Registra a entrega do livro caixa contábil à contabilidade
                (P33b2, pedido da Renata): empresa (vazio = todas), período,
                forma (EMAIL = enviado pelo sistema, com @IdEmail da fila;
                MANUAL = entregue por fora: pendrive, e-mail próprio, papel),
                destinatário e/ou e-mail(s) separados por ";", data e hora
                (MANUAL pode informar quando entregou; nunca no futuro),
                observação e o arquivo entregue (@IdAnexo, SIS.Anexo ativo).
                Grava as regras do momento (modo, Caixa contábil, centro e
                "só contábil") e a assinatura/totais da FIN.fn_FIN_Livro_Assinatura,
                para saber depois se a entrega ficou desatualizada.
                Entregar de novo o mesmo período é permitido (fica o
                histórico; a lista mostra todas).
                Permissão: ENVIAR em FIN_LIVRO_CAIXA. Devolve 1 linha:
                SUCESSO, MENSAGEM, ID, QTD_LINHAS, SALDO_FINAL.
                P33b3: @Arquivos = planilha(s) que a API acabou de gravar na
                pasta dos anexos (JSON [{"nomeOriginal","nomeArquivo","pasta",
                "caminho","tamanho","hash"}], hash SHA-256 em hexadecimal):
                viram anexos do tipo LIVRO_CAIXA da entrega (o primeiro fica
                em ID_ANEXO). Forma EMAIL: o e-mail com os anexos vai para o
                grupo FIN_LIVRO_ENTREGA_GRUPO (CONTABILIDADE) mais os e-mails
                de @EmailDestino; sem arquivo ou sem destinatário, recusa.
                Entrega, anexos e e-mail na fila: tudo ou nada (se recusar ou
                falhar, a API apaga os arquivos).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
    v1.1 (06/12/2026) - P33b3: @Arquivos (anexos LIVRO_CAIXA da entrega) e
                        envio pelo sistema (forma EMAIL: grupo da contabilidade
                        + e-mails informados, com a planilha anexada), numa
                        transação só (regra 17: dentro de outra, SAVE TRANSACTION).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Entrega_Gravar @IdUsuario = 2, @IdEmpresa = 29, @DtDe = '2026-10-01', @DtAte = '2026-10-31',
    --      @Forma = 'MANUAL', @Destinatario = N'Escritório do contador';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Entrega_Gravar]
    @IdUsuario      INT,
    @IdEmpresa      INT            = NULL,
    @DtDe           DATE           = NULL,
    @DtAte          DATE           = NULL,
    @Forma          VARCHAR(10)    = 'MANUAL',
    @Destinatario   NVARCHAR(200)  = N'',
    @EmailDestino   NVARCHAR(400)  = N'',
    @Observacao     NVARCHAR(400)  = N'',
    @IdAnexo        BIGINT         = NULL,
    @IdEmail        BIGINT         = NULL,
    @DtHoraEntrega  DATETIME2(0)   = NULL,
    @Arquivos       NVARCHAR(MAX)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Livro_Entrega_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @MaxDias INT, @Modo VARCHAR(10), @Caixa NVARCHAR(60), @SoCentro BIT, @InclSo BIT;
    DECLARE @Assinatura VARBINARY(32), @Qtd INT, @Ent DECIMAL(18,2), @Sai DECIMAL(18,2), @Saldo DECIMAL(18,2), @Id INT;
    DECLARE @TranCountEntrada INT = @@TRANCOUNT, @QtdArq INT = 0, @IdTipoAnexo INT, @PrimeiroAnexo BIGINT;
    DECLARE @Grupo VARCHAR(30), @Para NVARCHAR(MAX) = N'', @Sistema NVARCHAR(100), @NomeEmpresa NVARCHAR(120), @Periodo NVARCHAR(40);
    DECLARE @Assunto NVARCHAR(400), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @AnexosEmail NVARCHAR(MAX), @IdEmailNovo BIGINT, @Chave NVARCHAR(200);

    BEGIN TRY
        SET @Forma        = UPPER(LTRIM(RTRIM(ISNULL(@Forma, ''))));
        SET @Destinatario = LTRIM(RTRIM(ISNULL(@Destinatario, N'')));
        SET @EmailDestino = REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@EmailDestino, N''))), N',', N';'), N' ', N'');
        SET @Observacao   = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @DtAte        = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe         = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @DtHoraEntrega = CASE WHEN @Forma = 'EMAIL' OR @DtHoraEntrega IS NULL THEN CAST(SYSDATETIME() AS DATETIME2(0)) ELSE @DtHoraEntrega END;
        SET @MaxDias      = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_MAX_DIAS'), 400);
        SELECT @Modo = r.MODO, @Caixa = r.CAIXA_CONTABIL, @SoCentro = r.SO_CENTRO_CONTABIL, @InclSo = r.INCLUI_SO_CONTABIL FROM FIN.fn_FIN_Livro_Regras(NULL) r;
        SET @IdTipoAnexo = (SELECT t.ID_ANEXO_TIPO FROM SIS.Anexo_Tipo t WHERE t.CODIGO = 'LIVRO_CAIXA');

        DROP TABLE IF EXISTS #Arq;
        CREATE TABLE #Arq (ORDEM INT IDENTITY(1,1), NOME_ORIGINAL NVARCHAR(260), NOME_ARQUIVO VARCHAR(100), PASTA VARCHAR(50), CAMINHO NVARCHAR(400),
                           TAMANHO BIGINT, HASH VARBINARY(32));
        IF ISJSON(@Arquivos) = 1
            INSERT INTO #Arq (NOME_ORIGINAL, NOME_ARQUIVO, PASTA, CAMINHO, TAMANHO, HASH)
            SELECT LEFT(LTRIM(RTRIM(ISNULL(j.nomeOriginal, N''))), 260), LEFT(LTRIM(RTRIM(ISNULL(j.nomeArquivo, ''))), 100), LEFT(ISNULL(j.pasta, ''), 50),
                   LEFT(ISNULL(j.caminho, N''), 400), ISNULL(j.tamanho, 0), TRY_CONVERT(VARBINARY(32), j.hash, 2)
            FROM OPENJSON(@Arquivos) WITH (nomeOriginal NVARCHAR(260), nomeArquivo VARCHAR(100), pasta VARCHAR(50), caminho NVARCHAR(400),
                                          tamanho BIGINT, hash VARCHAR(64)) j;
        SET @QtdArq = (SELECT COUNT(*) FROM #Arq);

        IF @Forma = 'EMAIL'
        BEGIN
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_ENTREGA_GRUPO'), N''))));
            SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE ISNULL(SIS.fn_SIS_Emails_Do_Grupo(@Grupo), N'') END;
            SET @Para  = CASE WHEN @Para = N'' THEN @EmailDestino WHEN @EmailDestino = N'' THEN @Para ELSE @Para + N';' + @EmailDestino END;
        END;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'ENVIAR') = 0
            SET @Recusa = N'Você não tem permissão para registrar a entrega do livro caixa.';
        ELSE IF @DtDe > @DtAte
            SET @Recusa = N'A data inicial é depois da final.';
        ELSE IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            SET @Recusa = N'Período grande demais para o livro caixa: escolha no máximo o número de dias do parâmetro FIN_LIVRO_MAX_DIAS.';
        ELSE IF @IdEmpresa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            SET @Recusa = N'Empresa não encontrada.';
        ELSE IF @Modo NOT IN ('INTEGRADOS', 'REAL')
            SET @Recusa = N'O parâmetro FIN_LIVRO_MODO está com um valor inválido (use INTEGRADOS ou REAL).';
        ELSE IF @Forma NOT IN ('EMAIL', 'MANUAL')
            SET @Recusa = N'Forma de entrega inválida (EMAIL ou MANUAL).';
        ELSE IF @Forma = 'EMAIL' AND @Para = N''
            SET @Recusa = N'Sem destinatário: cadastre o e-mail do contador no grupo ' + ISNULL(NULLIF(CONVERT(NVARCHAR(30), @Grupo), N''), N'da contabilidade')
                        + N' (Sistema › E-mails › Grupos de e-mail) ou informe o e-mail.';
        ELSE IF @Forma = 'MANUAL' AND @Destinatario = N'' AND @EmailDestino = N''
            SET @Recusa = N'Informe quem recebeu (nome ou e-mail).';
        ELSE IF EXISTS (SELECT 1 FROM STRING_SPLIT(@EmailDestino, N';') s WHERE s.value <> N'' AND SIS.fn_SIS_Email_Valido(s.value) = 0)
            SET @Recusa = N'E-mail inválido: ' + LEFT((SELECT TOP 1 s.value FROM STRING_SPLIT(@EmailDestino, N';') s
                                                      WHERE s.value <> N'' AND SIS.fn_SIS_Email_Valido(s.value) = 0), 200) + N'.';
        ELSE IF @Forma = 'EMAIL' AND @QtdArq = 0 AND @IdAnexo IS NULL
            SET @Recusa = N'Para enviar por e-mail, a planilha do livro precisa ir junto.';
        ELSE IF @DtHoraEntrega > DATEADD(MINUTE, 5, SYSDATETIME())
            SET @Recusa = N'A data e hora da entrega não pode ser no futuro.';
        ELSE IF @IdAnexo IS NOT NULL AND NOT EXISTS (SELECT 1 FROM SIS.Anexo a WHERE a.ID_ANEXO = @IdAnexo AND a.SITUACAO = 'ATIVO')
            SET @Recusa = N'Arquivo da entrega não encontrado.';
        ELSE IF @QtdArq > 0 AND @IdTipoAnexo IS NULL
            SET @Recusa = N'O tipo de anexo LIVRO_CAIXA não está cadastrado: rode a atualização do sistema.';
        ELSE IF EXISTS (SELECT 1 FROM #Arq a WHERE a.NOME_ORIGINAL = N'' OR a.NOME_ARQUIVO NOT LIKE '%_.xlsx' OR a.NOME_ARQUIVO LIKE '%[^a-zA-Z0-9.-]%'
                                                  OR a.TAMANHO <= 0 OR a.HASH IS NULL OR DATALENGTH(a.HASH) <> 32 OR a.CAMINHO = N'')
            SET @Recusa = N'Arquivo da planilha inválido.';

        IF @Recusa <> N''
        BEGIN
            DROP TABLE IF EXISTS #Arq;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS INT) AS ID, 0 AS QTD_LINHAS, CAST(0 AS DECIMAL(18,2)) AS SALDO_FINAL;
            RETURN;
        END;

        SET @EtapaAtual = 'Assinatura';
        SELECT @Assinatura = a.ASSINATURA, @Qtd = a.QTD_LINHAS, @Ent = a.ENTRADAS, @Sai = a.SAIDAS, @Saldo = a.SALDO_FINAL
        FROM FIN.fn_FIN_Livro_Assinatura(@IdEmpresa, @DtDe, @DtAte, @Modo, @Caixa, @SoCentro, @InclSo) a;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
        IF @Forma = 'EMAIL' SET @EmailDestino = LEFT(@Para, 400);
        IF @TranCountEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION LivroEntregaGravar;
        INSERT INTO FIN.Livro_Entrega (ID_EMPRESA, DT_DE, DT_ATE, MODO, CAIXA_CONTABIL, SO_CENTRO_CONTABIL, INCLUI_SO_CONTABIL, ASSINATURA, QTD_LINHAS,
                                       ENTRADAS, SAIDAS, SALDO_FINAL, FORMA, DESTINATARIO, EMAIL_DESTINO, DT_HORA_ENTREGA, ENVIADO_POR, ID_ANEXO, ID_EMAIL,
                                       OBSERVACAO, USUARIO_CRIACAO)
        VALUES (@IdEmpresa, @DtDe, @DtAte, @Modo, ISNULL(@Caixa, N''), ISNULL(@SoCentro, 1), ISNULL(@InclSo, 1), @Assinatura, ISNULL(@Qtd, 0),
                ISNULL(@Ent, 0), ISNULL(@Sai, 0), ISNULL(@Saldo, 0), @Forma, @Destinatario, @EmailDestino, @DtHoraEntrega, @Usuario, @IdAnexo, @IdEmail,
                @Observacao, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        IF @QtdArq > 0
        BEGIN
            SET @EtapaAtual = 'Anexos';
            INSERT INTO SIS.Anexo (TABELA_REFERENCIA, ID_REFERENCIA, ID_ANEXO_TIPO, NOME_ORIGINAL, NOME_ARQUIVO, PASTA_RELATIVA, EXTENSAO, TAMANHO_BYTES,
                                   HASH_SHA256, DESCRICAO, USUARIO_CRIACAO)
            SELECT N'FIN.Livro_Entrega', @Id, @IdTipoAnexo, a.NOME_ORIGINAL, a.NOME_ARQUIVO, a.PASTA, 'xlsx', a.TAMANHO, a.HASH,
                   N'Livro caixa contábil entregue à contabilidade', @Usuario
            FROM #Arq a ORDER BY a.ORDEM;

            SET @PrimeiroAnexo = (SELECT TOP 1 x.ID_ANEXO FROM SIS.Anexo x INNER JOIN #Arq a ON a.NOME_ARQUIVO = x.NOME_ARQUIVO ORDER BY a.ORDEM);
            UPDATE FIN.Livro_Entrega SET ID_ANEXO = @PrimeiroAnexo WHERE ID_LIVRO_ENTREGA = @Id AND ID_ANEXO IS NULL;
        END;

        IF @Forma = 'EMAIL'
        BEGIN
            SET @EtapaAtual = 'E-mail';
            SET @Sistema     = ISNULL(NULLIF(LTRIM(RTRIM(SIS.fn_SIS_Parametro('SISTEMA_NOME'))), N''), N'SisCMJ');
            SET @NomeEmpresa = CASE WHEN @IdEmpresa IS NULL THEN N'todas as empresas'
                                    ELSE (SELECT ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa) END;
            SET @Periodo     = CONVERT(NVARCHAR(10), @DtDe, 103) + N' a ' + CONVERT(NVARCHAR(10), @DtAte, 103);
            SET @Texto = N'<p>Segue em anexo o <b>livro caixa contábil</b> de <b>' + SIS.fn_SIS_Texto_HTML(ISNULL(@NomeEmpresa, N'')) + N'</b>, período de '
                       + @Periodo + N'.</p>'
                       + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse">'
                       + N'<tr><td>Lançamentos</td><td align="right">' + CAST(ISNULL(@Qtd, 0) AS NVARCHAR(10)) + N'</td></tr>'
                       + N'<tr><td>Entradas</td><td align="right">' + FORMAT(ISNULL(@Ent, 0), 'N2', 'pt-BR') + N'</td></tr>'
                       + N'<tr><td>Saídas</td><td align="right">' + FORMAT(ISNULL(@Sai, 0), 'N2', 'pt-BR') + N'</td></tr>'
                       + N'<tr><td>Saldo final</td><td align="right"><b>' + FORMAT(ISNULL(@Saldo, 0), 'N2', 'pt-BR') + N'</b></td></tr></table>'
                       + CASE WHEN @Observacao <> N'' THEN N'<p>' + SIS.fn_SIS_Texto_HTML(@Observacao) + N'</p>' ELSE N'' END
                       + N'<p>Arquivo(s): ' + ISNULL((SELECT STRING_AGG(CAST(SIS.fn_SIS_Texto_HTML(a.NOME_ORIGINAL) AS NVARCHAR(MAX)), N', ') WITHIN GROUP (ORDER BY a.ORDEM) FROM #Arq a), N'')
                       + N'.</p><p>Qualquer dúvida, é só responder este e-mail.</p>';
            SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Livro caixa contábil - ' + @Periodo, 'INFO', @Texto, @NomeProc, '', 1);
            SET @Assunto = LEFT(@Sistema + N' - Livro caixa contábil - ' + ISNULL(@NomeEmpresa, N'') + N' - ' + @Periodo, 400);
            SET @AnexosEmail = (SELECT a.CAMINHO AS caminho, a.NOME_ORIGINAL AS nome, '' AS cid FROM #Arq a ORDER BY a.ORDEM FOR JSON PATH);
            SET @Chave = N'LIVRO_ENTREGA_' + CAST(@Id AS NVARCHAR(20));
            EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'LIVRO_CAIXA',
                 @Origem = @NomeProc, @ChaveOrigem = @Chave, @Anexos = @AnexosEmail, @IdEmpresa = @IdEmpresa, @IdEmail = @IdEmailNovo OUTPUT;
            IF @IdEmailNovo IS NULL
                THROW 50002, N'Nenhum e-mail válido para enviar o livro caixa.', 1;
            UPDATE FIN.Livro_Entrega SET ID_EMAIL = @IdEmailNovo WHERE ID_LIVRO_ENTREGA = @Id;
        END;

        IF @TranCountEntrada = 0 COMMIT TRANSACTION;
        DROP TABLE IF EXISTS #Arq;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Forma = 'EMAIL' THEN N'Livro enviado por e-mail (fila do sistema): ' ELSE N'Entrega registrada: ' END
                    + CAST(ISNULL(@Qtd, 0) AS NVARCHAR(10)) + N' linha(s), saldo final ' + FORMAT(ISNULL(@Saldo, 0), 'N2', 'pt-BR') + N'.' AS NVARCHAR(400)) AS MENSAGEM,
               @Id AS ID, ISNULL(@Qtd, 0) AS QTD_LINHAS, ISNULL(@Saldo, 0) AS SALDO_FINAL;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = -1 OR (@TranCountEntrada = 0 AND @@TRANCOUNT > 0)
            ROLLBACK TRANSACTION;
        ELSE IF XACT_STATE() = 1 AND @TranCountEntrada > 0
            ROLLBACK TRANSACTION LivroEntregaGravar;
        IF XACT_STATE() <> -1
            DROP TABLE IF EXISTS #Arq;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível registrar a entrega. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS INT) AS ID, 0 AS QTD_LINHAS, CAST(0 AS DECIMAL(18,2)) AS SALDO_FINAL;
    END CATCH;
END;
GO

PRINT N'Pacote p11 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
