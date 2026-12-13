/*******************************************************************************
  Pacote      : P39a - menu Saidas (P42): registro das saidas SIS.Saida, preparar, gravar (com envio por e-mail e anexo) e destinatarios; acao IMPRIMIR; IMPRIMIR e ENVIAR nas telas com EXPORTAR; parametros SAIDA_*; banco continua 3.2
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 13/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes anteriores ja rodados (banco 3.2).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : conferir SIS.Item_Acao (IMPRIMIR e ENVIAR nas telas com EXPORTAR) e testar as saidas pela tela.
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
-- Arquivo: sql/objetos/SIS/SIS.Saida.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[Saida]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Registro de toda saída de dados das telas (P42, conversa P39):
                cada impressão, planilha Excel, PDF e envio por e-mail feito
                pelo menu "Saídas" (js/saidas.js). Serve de auditoria (quem
                tirou o quê, de qual tela, quando, quantas linhas, com quais
                filtros e para quem foi) e atende à LGPD, porque os relatórios
                levam dados de clientes e fornecedores.
                ACAO   : IMPRIMIR, EXPORTAR (Excel ou PDF baixado) ou ENVIAR
                         (e-mail com o arquivo anexado);
                FORMATO: PDF ou XLSX;
                ID_EMAIL: o e-mail da fila (SIS.Email_Fila) quando ACAO = ENVIAR.
                Só a procedure SIS_Saida_Gravar escreve aqui; nada é alterado
                nem apagado pela tela.
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Saida]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Saida]
    (
        ID_SAIDA           BIGINT         IDENTITY(1,1) NOT NULL,
        ID_USUARIO         INT            NOT NULL,
        ID_ITEM            INT            NOT NULL,
        TELA               VARCHAR(200)   NOT NULL,
        ACAO               VARCHAR(20)    NOT NULL,
        FORMATO            VARCHAR(10)    NOT NULL,
        TITULO             NVARCHAR(200)  NOT NULL CONSTRAINT DF_Saida_TITULO        DEFAULT (N''),
        FILTROS            NVARCHAR(1000) NOT NULL CONSTRAINT DF_Saida_FILTROS       DEFAULT (N''),
        QTD_LINHAS         INT            NOT NULL CONSTRAINT DF_Saida_QTD_LINHAS    DEFAULT (0),
        ARQUIVO            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Saida_ARQUIVO       DEFAULT (N''),
        TAMANHO            BIGINT         NOT NULL CONSTRAINT DF_Saida_TAMANHO       DEFAULT (0),
        HASH               VARCHAR(64)    NOT NULL CONSTRAINT DF_Saida_HASH          DEFAULT (''),
        DESTINATARIOS      NVARCHAR(2000) NOT NULL CONSTRAINT DF_Saida_DESTINATARIOS DEFAULT (N''),
        ASSUNTO            NVARCHAR(400)  NOT NULL CONSTRAINT DF_Saida_ASSUNTO       DEFAULT (N''),
        ID_EMAIL           BIGINT         NULL,
        DT_HORA            DATETIME2(0)   NOT NULL CONSTRAINT DF_Saida_DT_HORA       DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Saida_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Saida          PRIMARY KEY CLUSTERED (ID_SAIDA),
        CONSTRAINT FK_Saida_Usuario  FOREIGN KEY (ID_USUARIO) REFERENCES [SIS].[Usuario] (ID_USUARIO),
        CONSTRAINT FK_Saida_Item     FOREIGN KEY (ID_ITEM)    REFERENCES [SIS].[Item] (ID_ITEM),
        CONSTRAINT CK_Saida_ACAO     CHECK (ACAO IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR')),
        CONSTRAINT CK_Saida_FORMATO  CHECK (FORMATO IN ('PDF', 'XLSX'))
    );
    CREATE INDEX IX_Saida_ID_USUARIO ON [SIS].[Saida] (ID_USUARIO, DT_HORA);
    CREATE INDEX IX_Saida_ID_ITEM    ON [SIS].[Saida] (ID_ITEM, DT_HORA);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Saida_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Saida_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Primeiro passo de toda saída do menu "Saídas" (P42, conversa
                P39): confere a permissão e devolve o que a API precisa para
                montar o arquivo (cabeçalho e rodapé do padrão de relatórios).
                @Tela  : caminho da tela no menu (SIS.Item.CAMINHO, ex.:
                         fin/lancamentos.html); a ficha manda o caminho da
                         lista que a abre (data-menu).
                @Acao  : IMPRIMIR, EXPORTAR (Excel ou PDF) ou ENVIAR (e-mail).
                Exige VER na tela e a ação pedida. Nada é gravado aqui: o
                registro (SIS.Saida) é feito pelo SIS_Saida_Gravar depois que
                o arquivo fica pronto.
                Devolve 1 linha: SUCESSO, MENSAGEM, ITEM, TELA_NOME,
                CODIGO_CURTO, USUARIO_NOME, USUARIO_EMAIL, RAZAO_SOCIAL, CNPJ,
                SISTEMA_NOME, COR_PRINCIPAL, LOGO_ARQUIVO, IDENTIDADE_PASTA,
                AMBIENTE_TESTE, PDF_MAX_LINHAS, EMAIL_MAX_DESTINATARIOS,
                PASTA_ANEXOS.
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Saida_Obter @IdUsuario = 2, @Tela = 'fin/livro-caixa.html', @Acao = 'EXPORTAR';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Saida_Obter]
    @IdUsuario  INT,
    @Tela       VARCHAR(200),
    @Acao       VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Saida_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Item       VARCHAR(40);
    DECLARE @TelaNome   NVARCHAR(80)  = N'';
    DECLARE @Codigo     VARCHAR(10)   = '';

    BEGIN TRY
        SET @Tela = LOWER(LTRIM(RTRIM(ISNULL(@Tela, ''))));
        SET @Acao = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));

        SELECT TOP (1) @Item = i.CODIGO, @TelaNome = i.NOME, @Codigo = ISNULL(i.CODIGO_CURTO, '')
        FROM SIS.Item i WITH (NOLOCK)
        WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND LOWER(i.CAMINHO) = @Tela
        ORDER BY i.ID_ITEM;

        IF @Acao NOT IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR')
            SET @Msg = N'Saída inválida.';
        IF @Msg = N'' AND @Item IS NULL
            SET @Msg = N'Esta tela não tem saídas (impressão, Excel, PDF ou e-mail).';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver esta tela.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, @Acao) = 0
            SET @Msg = CASE @Acao
                           WHEN 'IMPRIMIR' THEN N'Você não tem permissão para imprimir nesta tela.'
                           WHEN 'EXPORTAR' THEN N'Você não tem permissão para exportar (Excel ou PDF) nesta tela.'
                           ELSE N'Você não tem permissão para enviar por e-mail nesta tela.'
                       END;

        SET @EtapaAtual = 'Resultado';
        SELECT CAST(CASE WHEN @Msg = N'' THEN 1 ELSE 0 END AS BIT)                         AS SUCESSO,
               CAST(@Msg AS NVARCHAR(400))                                               AS MENSAGEM,
               CAST(ISNULL(@Item, '') AS VARCHAR(40))                                    AS ITEM,
               CAST(ISNULL(@TelaNome, N'') AS NVARCHAR(80))                              AS TELA_NOME,
               CAST(ISNULL(@Codigo, '') AS VARCHAR(10))                                  AS CODIGO_CURTO,
               CAST(ISNULL(u.NOME, N'') AS NVARCHAR(100))                                AS USUARIO_NOME,
               CAST(ISNULL(u.EMAIL, N'') AS NVARCHAR(200))                               AS USUARIO_EMAIL,
               CAST(ISNULL(SIS.fn_SIS_Empresa_Razao_Social(), N'') AS NVARCHAR(200))     AS RAZAO_SOCIAL,
               CAST(SIS.fn_SIS_Mascarar_CPF_CNPJ(SIS.fn_SIS_Empresa_CNPJ(), 0) AS VARCHAR(20)) AS CNPJ,
               CAST(ISNULL(NULLIF(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N''), N'SisCMJ') AS NVARCHAR(100)) AS SISTEMA_NOME,
               CAST(ISNULL(SIS.fn_SIS_Parametro('EMPRESA_COR_PRINCIPAL'), N'') AS VARCHAR(10)) AS COR_PRINCIPAL,
               CAST(ISNULL(SIS.fn_SIS_Parametro('EMPRESA_LOGO_HORIZONTAL'), N'') AS NVARCHAR(200)) AS LOGO_ARQUIVO,
               CAST(ISNULL(SIS.fn_SIS_Parametro('IDENTIDADE_PASTA'), N'') AS NVARCHAR(400)) AS IDENTIDADE_PASTA,
               CAST(CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'')))) = N'TESTE'
                           OR DB_NAME() LIKE N'%[_]LOCAL' THEN 1 ELSE 0 END AS BIT)       AS AMBIENTE_TESTE,
               CAST(ISNULL(SIS.fn_SIS_Parametro_Inteiro('SAIDA_PDF_MAX_LINHAS'), 3000) AS INT)        AS PDF_MAX_LINHAS,
               CAST(ISNULL(SIS.fn_SIS_Parametro_Inteiro('SAIDA_EMAIL_MAX_DESTINATARIOS'), 10) AS INT) AS EMAIL_MAX_DESTINATARIOS,
               CAST(ISNULL(SIS.fn_SIS_Parametro('ANEXO_PASTA_RAIZ'), N'') AS NVARCHAR(400)) AS PASTA_ANEXOS
        FROM (SELECT 1 AS X) x
        LEFT JOIN SIS.Usuario u WITH (NOLOCK) ON u.ID_USUARIO = @IdUsuario;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(N'Não foi possível preparar a saída. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST('' AS VARCHAR(40)) AS ITEM, CAST(N'' AS NVARCHAR(80)) AS TELA_NOME, CAST('' AS VARCHAR(10)) AS CODIGO_CURTO,
               CAST(N'' AS NVARCHAR(100)) AS USUARIO_NOME, CAST(N'' AS NVARCHAR(200)) AS USUARIO_EMAIL,
               CAST(N'' AS NVARCHAR(200)) AS RAZAO_SOCIAL, CAST('' AS VARCHAR(20)) AS CNPJ, CAST(N'' AS NVARCHAR(100)) AS SISTEMA_NOME,
               CAST('' AS VARCHAR(10)) AS COR_PRINCIPAL, CAST(N'' AS NVARCHAR(200)) AS LOGO_ARQUIVO, CAST(N'' AS NVARCHAR(400)) AS IDENTIDADE_PASTA,
               CAST(0 AS BIT) AS AMBIENTE_TESTE, CAST(0 AS INT) AS PDF_MAX_LINHAS, CAST(0 AS INT) AS EMAIL_MAX_DESTINATARIOS,
               CAST(N'' AS NVARCHAR(400)) AS PASTA_ANEXOS;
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
    @Caminho       NVARCHAR(400)  = N''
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
                     @Origem = @Origem, @Cc = @Cc, @Conta = @Conta, @Anexos = @Anexos, @IdEmail = @IdEmail OUTPUT;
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
-- Arquivo: sql/objetos/SIS/SIS.SIS_Saida_Destinatarios_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Saida_Destinatarios_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Sugestões de destinatários da janela "Enviar por e-mail" do
                menu "Saídas" (P42, conversa P39). O usuário escolhe na lista
                ou digita qualquer endereço; a lista só ajuda:
                  - USUARIO : usuários ativos do sistema com e-mail;
                  - GRUPO   : grupos de e-mail ativos (vai o endereço de todos
                              os destinatários ativos do grupo);
                  - CONTATO : e-mails ativos do parceiro aberto na tela
                              (@IdPessoa; ex.: extrato do fornecedor).
                Exige VER e ENVIAR na tela (@Tela = caminho do menu).
                Devolve: TIPO, NOME, EMAIL, DETALHE (lista vazia se não pode).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Saida_Destinatarios_Listar @IdUsuario = 2, @Tela = 'fin/livro-caixa.html', @IdPessoa = NULL;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Saida_Destinatarios_Listar]
    @IdUsuario  INT,
    @Tela       VARCHAR(200),
    @IdPessoa   INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Saida_Destinatarios_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Item       VARCHAR(40);
    DECLARE @Pode       BIT = 0;

    BEGIN TRY
        SET @Tela = LOWER(LTRIM(RTRIM(ISNULL(@Tela, ''))));

        SELECT TOP (1) @Item = i.CODIGO
        FROM SIS.Item i WITH (NOLOCK)
        WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND LOWER(i.CAMINHO) = @Tela
        ORDER BY i.ID_ITEM;

        IF @Item IS NOT NULL
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 1
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'ENVIAR') = 1
            SET @Pode = 1;

        SET @EtapaAtual = 'Lista';
        SELECT CAST(t.TIPO AS VARCHAR(10)) AS TIPO, CAST(t.NOME AS NVARCHAR(120)) AS NOME,
               CAST(t.EMAIL AS NVARCHAR(2000)) AS EMAIL, CAST(t.DETALHE AS NVARCHAR(200)) AS DETALHE
        FROM (
            SELECT 'CONTATO' AS TIPO, 1 AS ORDEM,
                   CASE WHEN c.NOME_CONTATO <> N'' THEN c.NOME_CONTATO + N' (' + p.NOME + N')' ELSE p.NOME END AS NOME,
                   LTRIM(RTRIM(c.VALOR)) AS EMAIL,
                   CASE WHEN c.RECEBE_COBRANCA = 1 THEN N'Contato do parceiro (cobrança)' WHEN c.PRINCIPAL = 1 THEN N'Contato principal do parceiro'
                        ELSE N'Contato do parceiro' END AS DETALHE
            FROM CAD.Pessoa_Contato c WITH (NOLOCK)
            INNER JOIN CAD.Pessoa p WITH (NOLOCK) ON p.ID_PESSOA = c.ID_PESSOA
            WHERE @Pode = 1 AND @IdPessoa IS NOT NULL AND c.ID_PESSOA = @IdPessoa
              AND c.ATIVO = 1 AND c.TIPO = 'EMAIL' AND SIS.fn_SIS_Email_Valido(c.VALOR) = 1
            UNION ALL
            SELECT 'USUARIO', 2, u.NOME, LTRIM(RTRIM(u.EMAIL)), N'Usuário do sistema'
            FROM SIS.Usuario u WITH (NOLOCK)
            WHERE @Pode = 1 AND u.ATIVO = 1 AND u.INTERNO = 0 AND SIS.fn_SIS_Email_Valido(u.EMAIL) = 1
            UNION ALL
            SELECT 'GRUPO', 3, N'Grupo: ' + g.NOME, ISNULL(SIS.fn_SIS_Emails_Do_Grupo(g.CODIGO), N''), LEFT(g.DESCRICAO, 200)
            FROM SIS.Grupo_Email g WITH (NOLOCK)
            WHERE @Pode = 1 AND g.ATIVO = 1
        ) t
        WHERE t.EMAIL <> N''
        ORDER BY t.ORDEM, t.NOME;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Parâmetros de fábrica da base SIS. Só insere o que falta
                (PADRAO_SQL regra 39): valor já alterado pelo administrador
                nunca é sobrescrito. VALOR_PADRAO recebe o mesmo valor de
                fábrica. Cada etapa seguinte acrescenta os seus parâmetros
                (multa, juros, régua de cobrança...) neste arquivo.
                EDITAVEL_ADMIN = 0: só o instalador muda, por script.
                Depende de Carga_SIS_Modulo.sql.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (15/11/2026) - Etapa 02b: SENHA_PBKDF2_ITERACOES.
    v1.2 (15/11/2026) - Identidade visual por cliente: pasta, logomarcas e
                        cores (valores de fábrica = CMJ).
    v1.3 (16/11/2026) - Etapa 02d: e-mail (domínio interno, minutos preso),
                        pastas de backup e de atualizações.
    v1.4 (17/11/2026) - Etapa 03c: EMAIL_LOCAL_LIBERADOS (exceção controlada do
                        banco de teste, pedido do Celso) e SISTEMA_NOME
                        (nome do sistema por cliente, pedido do Celso: SisCMJ);
                        EMAIL_LOGO_MODO, EMAIL_LOGO_ENDERECO e
                        EMAIL_LOGO_NOME_ARQUIVO (como a logomarca vai no e-mail).
    v1.5 (20/11/2026) - Etapa 03d: EMAIL_RODAPE_CNPJ (CNPJ no rodapé dos e-mails
                        a clientes e terceiros; fábrica N, pedido do Celso).
    v1.6 (20/11/2026) - Etapa 03d: LOGIN_COMPUTADOR_TENTATIVAS e
                        LOGIN_COMPUTADOR_MINUTOS (limite de tentativas por computador).
    v1.7 (20/11/2026) - Etapa 03d: BACKUP_DIAS_MANTER, BACKUP_NUVEM_MANTER e os
                        avisos de atraso (BACKUP_HORAS_ALERTA_COMPLETO/_LOG,
                        BACKUP_DIAS_ALERTA_TESTE).
    v1.8 (20/11/2026) - Etapa 03d2: BACKUP_RESTAURACAO_MOTIVO_MINIMO (restauração
                        pela tela).
    v1.9 (22/11/2026) - Etapa 04a: SENHA_PROVISORIA_PADRAO e SENHA_PROVISORIA_HORAS
                        (botão Reiniciar senha da tela de Usuários; decisão do
                        Celso de 16/11/2026, PADRAO_TELAS regra 13).
    v2.0 (22/11/2026) - Etapa 04b (P20): LIXEIRA_ATIVA, LIXEIRA_DIAS_GUARDA (90),
                        LIXEIRA_AVISO_DIAS, LIXEIRA_AVISO_GRUPO e
                        LIXEIRA_LIMPEZA_ATIVA.
    v2.1 (23/11/2026) - Etapa 04c (P22): NOVIDADES_AVISO_ATIVO,
                        NOVIDADES_VERSOES_MAX (3), VERSAO_AVISO_EMAIL_ATIVO e
                        VERSAO_AVISO_GRUPO.
    v2.2 (25/11/2026) - Etapa 04d (P12, P10): PARCEIRO_ROTULO, PARCEIRO_ROTULO_PLURAL,
                        CEP_CONSULTA_ATIVA, CEP_URL_PRINCIPAL, CEP_URL_RESERVA,
                        CEP_CACHE_DIAS, CNPJ_CONSULTA_ATIVA, CNPJ_URL,
                        CONSULTA_TEMPO_LIMITE_SEG e COBRANCA_APTO_EXIGE_*.
    v2.3 (25/11/2026) - Etapa 04e: CENTRO_ENCERRADO_BLOQUEIA (lançamento novo em
                        centro de custo encerrado: S = bloqueia, N = só avisa) e
                        SELETOR_LIMITE (máximo de linhas nas escolhas com busca).
    v2.4 (25/11/2026) - Etapa 04f2a: FILTRO_SALVO_MAX (filtros salvos por
                        usuário em cada lista).
    v2.5 (28/11/2026) - Etapa P28b (instalação de teste na CMJ): AMBIENTE
                        (PRODUCAO ou TESTE; só o instalador muda),
                        AMBIENTE_TESTE_EMAILS (para onde vão todos os e-mails
                        no ambiente de teste) e AMBIENTE_TESTE_DICAS (dicas de
                        configuração nos e-mails do teste).
    v2.6 (05/12/2026) - P30 (Sistema › Módulos e telas): MODULOS_MOTIVO_OBRIGATORIO
                        e MODULOS_AVISO_TELAS_NOVAS.
    v2.7 (05/12/2026) - P01 (feriados e dias úteis): CALENDARIO_ANO_INICIAL,
                        CALENDARIO_ANOS_FRENTE e CALENDARIO_SABADO_EMPRESA;
                        P01b: CALENDARIO_AVISO_ANOS e CALENDARIO_AVISO_GRUPO.
    v2.8 (07/12/2026) - P02f6a (backup na CMJ): BACKUP_NUVEM_SUBPASTA (subpasta por
                        período na BACKUP_PASTA_EXTERNA, padrão AAAA_MM) e
                        BACKUP_NUVEM_LOGS (copia também os logs, padrão N: o
                        completo das 23h basta para voltar; decisão do Celso);
                        retenção com a empresa: BACKUP_DIAS_MANTER, BACKUP_NUVEM_MANTER
                        e BACKUP_NUVEM_LOGS editáveis pelo administrador;
                        BACKUP_NUVEM_MANTER com padrão 31 (o último mês), conta
                        todas as subpastas (só metadados nos bancos já
                        instalados; o valor nunca é mexido).
    v2.9 (13/12/2026) - P39a (P42, menu "Saídas"): SAIDA_PDF_MAX_LINHAS,
                        SAIDA_EMAIL_MAX_DESTINATARIOS e SAIDA_EMAIL_CONTA.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN)
SELECT v.CHAVE, v.VALOR, v.VALOR, v.TIPO, v.DESCRICAO, m.ID_MODULO, v.EDITAVEL_ADMIN
FROM (VALUES
        (CAST('EMAIL_TESTE' AS VARCHAR(60)), CAST(N'celsofreitas62@gmail.com' AS NVARCHAR(4000)), CAST('EMAIL' AS VARCHAR(10)),
         CAST(N'Endereço que recebe TODOS os e-mails quando o sistema roda em modo teste (banco _LOCAL).' AS NVARCHAR(400)), CAST('SIS' AS VARCHAR(10)), CAST(0 AS BIT)),
        ('EMAIL_ADMIN_ALERTA', N'', 'EMAIL',
         N'Endereço que recebe os alertas técnicos (falha no envio de e-mail, rotina com erro). Vazio = sem alerta.', 'SIS', 1),
        ('EMAIL_TENTATIVAS_MAX', N'5', 'INTEIRO',
         N'Quantas vezes o serviço tenta reenviar um e-mail com falha temporária antes de desistir.', 'SIS', 1),
        ('SENHA_TAMANHO_MINIMO', N'8', 'INTEIRO',
         N'Quantidade mínima de caracteres da senha dos usuários.', 'SIS', 1),
        ('SENHA_TENTATIVAS_BLOQUEIO', N'5', 'INTEIRO',
         N'Tentativas de senha errada seguidas até o usuário ser bloqueado.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_TENTATIVAS', N'10', 'INTEIRO',
         N'Tentativas de login erradas seguidas, de um mesmo computador (com qualquer usuário), até ele ficar em espera. Mínimo 5.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_MINUTOS', N'15', 'INTEIRO',
         N'Minutos que o computador fica em espera depois de errar o login demais, e janela de contagem das tentativas.', 'SIS', 1),
        ('SESSAO_MINUTOS_INATIVIDADE', N'30', 'INTEIRO',
         N'Minutos sem uso até a sessão expirar e pedir login de novo.', 'SIS', 1),
        ('ANEXO_PASTA_RAIZ', N'C:\SistemaCMJ_Arquivos\Anexos', 'TEXTO',
         N'Pasta do servidor onde os anexos são gravados (o banco guarda só a referência).', 'SIS', 0),
        ('ANEXO_TAMANHO_MAX_MB', N'20', 'INTEIRO',
         N'Tamanho máximo de cada anexo, em MB.', 'SIS', 1),
        ('LOG_PASSO_DIAS_RETENCAO', N'90', 'INTEIRO',
         N'Dias que o log passo a passo das rotinas é guardado (mínimo 7). O log de erros não é apagado.', 'SIS', 1),
        ('SENHA_PBKDF2_ITERACOES', N'600000', 'INTEIRO',
         N'Iterações do PBKDF2-SHA256 usadas pela API ao gravar senha (mínimo aceito: 100000).', 'SIS', 0),
        ('IDENTIDADE_PASTA', N'C:\SistemaCMJ_Arquivos\Identidade', 'TEXTO',
         N'Pasta do servidor com os arquivos de identidade visual do cliente (logomarcas).', 'SIS', 0),
        ('EMPRESA_LOGO', N'logo.png', 'ARQUIVO',
         N'Logomarca vertical completa (documentos, contratos, telas grandes). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_HORIZONTAL', N'logo_horizontal.png', 'ARQUIVO',
         N'Logomarca horizontal (cabeçalho do sistema e dos relatórios). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_EMAIL', N'logo_email.png', 'ARQUIVO',
         N'Logomarca pequena do cabeçalho dos e-mails. Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_SIMBOLO', N'logo_simbolo.png', 'ARQUIVO',
         N'Só o símbolo da logomarca (menu recolhido, ícone). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_COR_PRINCIPAL', N'#D43414', 'COR',
         N'Cor principal do cliente: cabeçalhos do sistema, dos relatórios e dos e-mails informativos.', 'SIS', 1),
        ('EMPRESA_COR_SECUNDARIA', N'#A8A8A8', 'COR',
         N'Cor secundária do cliente (detalhes, linhas, textos de apoio).', 'SIS', 1),
        ('EMAIL_COR_ALERTA', N'#E65100', 'COR',
         N'Cor dos avisos de alerta (vencido, falha, divergência). Diferente da cor principal.', 'SIS', 1),
        ('EMAIL_COR_SUCESSO', N'#2E7D32', 'COR',
         N'Cor das confirmações (pagamento recebido, envio concluído).', 'SIS', 1),
        ('EMAIL_DOMINIO_INTERNO', N'', 'TEXTO',
         N'Domínio(s) do e-mail da empresa (ex.: cmj.com.br), separados por vírgula. Esses endereços saem pela conta interna; os demais pela externa. Vazio = todos pela interna.', 'SIS', 1),
        ('SISTEMA_NOME', N'SisCMJ', 'TEXTO',
         N'Nome do sistema mostrado nas telas, nos e-mails (rodapé e remetente) e nos relatórios. Só o administrador geral altera.', 'SIS', 0),
        ('EMAIL_LOGO_MODO', N'EMBUTIDA', 'TEXTO',
         N'Logomarca nos e-mails: EMBUTIDA (vai dentro do e-mail), ENDERECO (puxada do endereço público EMAIL_LOGO_ENDERECO, não aparece como anexo) ou SEM_IMAGEM (só a faixa colorida).', 'SIS', 0),
        ('EMAIL_LOGO_ENDERECO', N'', 'TEXTO',
         N'Endereço público (https://...) da logomarca, usado quando EMAIL_LOGO_MODO = ENDERECO.', 'SIS', 0),
        ('EMAIL_LOGO_NOME_ARQUIVO', N'CMJ.png', 'TEXTO',
         N'Nome com que a logomarca embutida aparece para quem recebe o e-mail (ex.: CMJ.png).', 'SIS', 0),
        ('EMAIL_LOCAL_LIBERADOS', N'', 'TEXTO',
         N'Só no banco de teste (_LOCAL): tipos de e-mail que saem para os destinatários reais em vez de irem para o EMAIL_TESTE, separados por vírgula (ex.: COMUNICADO). Vazio = todos desviados. Não tem efeito em produção.', 'SIS', 0),
        ('EMAIL_MINUTOS_PRESO', N'15', 'INTEIRO',
         N'Minutos que um e-mail pode ficar "processando" antes de voltar para a fila (serviço parou no meio). Mínimo 5.', 'SIS', 1),
        ('BACKUP_PASTA', N'C:\SistemaCMJ_Arquivos\Backup', 'TEXTO',
         N'Pasta do servidor onde ficam os backups do banco.', 'SIS', 0),
        ('BACKUP_PASTA_EXTERNA', N'', 'TEXTO',
         N'Pasta fora do servidor (disco externo ou pasta sincronizada com a nuvem) para onde os backups são copiados. Vazio = não copia.', 'SIS', 0),
        ('BACKUP_DIAS_MANTER', N'7', 'INTEIRO',
         N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados (nunca o último completo nem os logs depois dele). Decisão da empresa, conforme o espaço do disco.', 'SIS', 1),
        ('BACKUP_NUVEM_MANTER', N'31', 'INTEIRO',
         N'Quantos backups completos (um por dia) ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA), contando todas as subpastas: 31 = o último mês (padrão), 62 = dois meses. As subpastas que ficarem vazias são apagadas. Decisão da empresa, conforme o espaço da nuvem. 0 = não copia.', 'SIS', 1),
        ('BACKUP_NUVEM_SUBPASTA', N'AAAA_MM', 'TEXTO',
         N'Subpasta criada pelo sistema dentro da BACKUP_PASTA_EXTERNA para separar os backups por período: AAAA = ano, MM = mês, DD = dia (ex.: AAAA_MM = 2027_01). Vazio = tudo direto na pasta, sem subpasta.', 'SIS', 0),
        ('BACKUP_NUVEM_LOGS', N'N', 'SN',
         N'Copia também os backups do log (de hora em hora) para a BACKUP_PASTA_EXTERNA, na subpasta do período, para dar para restaurar até a última hora a partir da cópia da nuvem. N (padrão) = só o completo diário, que sozinho já volta o banco como estava naquele horário.', 'SIS', 1),
        ('BACKUP_HORAS_ALERTA_COMPLETO', N'26', 'INTEIRO',
         N'Avisa por e-mail se o último backup completo sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_HORAS_ALERTA_LOG', N'3', 'INTEIRO',
         N'Avisa por e-mail se o último backup do log (de hora em hora) sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_DIAS_ALERTA_TESTE', N'8', 'INTEIRO',
         N'Avisa por e-mail se o último teste de restauração sem erro tiver mais dias que isto.', 'SIS', 0),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', N'10', 'INTEIRO',
         N'Quantidade mínima de letras do motivo obrigatório ao pedir uma restauração de backup pela tela.', 'SIS', 0),
        ('ATUALIZACAO_PASTA', N'C:\SistemaCMJ_Arquivos\Atualizacoes', 'TEXTO',
         N'Pasta do servidor onde ficam os pacotes de atualização e o certificado usados pela tela Instalação e manutenção.', 'SIS', 0),
        ('EMAIL_RODAPE_CNPJ', N'N', 'SN',
         N'Mostrar o CNPJ da empresa no rodapé dos e-mails enviados a clientes e terceiros (S/N).', 'SIS', 1),
        ('CIDADE_PADRAO', N'Poços de Caldas', 'TEXTO',
         N'Cidade sugerida nos cadastros e nos documentos.', 'CAD', 1),
        ('SENHA_PROVISORIA_PADRAO', N'@12345', 'TEXTO',
         N'Senha provisória dada pelo botão Reiniciar senha da tela de Usuários. O usuário é obrigado a trocá-la no primeiro acesso.', 'SIS', 0),
        ('SENHA_PROVISORIA_HORAS', N'24', 'INTEIRO',
         N'Horas que a senha provisória vale. Passado esse tempo sem o usuário trocar, o login recusa e é preciso reiniciar a senha de novo. 0 = não vence. Não vale para o administrador geral.', 'SIS', 1),
        ('LIXEIRA_ATIVA', N'S', 'SN',
         N'S = o botão Excluir das telas manda o registro para a lixeira (recuperável). N = a lixeira fica desligada e só é possível desativar.', 'SIS', 1),
        ('LIXEIRA_DIAS_GUARDA', N'90', 'INTEIRO',
         N'Dias que um registro excluído fica na lixeira antes de ser apagado de vez (mínimo 1). Cada tela pode ter prazo próprio na configuração das tabelas; vazio = vale este.', 'SIS', 1),
        ('LIXEIRA_AVISO_DIAS', N'1', 'INTEIRO',
         N'Com quantos dias de antecedência o e-mail avisa o que será apagado de vez da lixeira. 0 = sem aviso.', 'SIS', 1),
        ('LIXEIRA_AVISO_GRUPO', N'LIXEIRA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do que será apagado da lixeira (tela Grupos de e-mail).', 'SIS', 1),
        ('LIXEIRA_LIMPEZA_ATIVA', N'S', 'SN',
         N'S = a rotina diária apaga de vez o que passou do prazo da lixeira. N = nada é apagado (o aviso continua saindo).', 'SIS', 1),
        ('NOVIDADES_AVISO_ATIVO', N'S', 'SN',
         N'S = depois de cada atualização, cada usuário vê uma vez a janela "O que há de novo" com as notas da versão. N = não mostra (as notas continuam em Sistema › Versões).', 'SIS', 1),
        ('NOVIDADES_VERSOES_MAX', N'3', 'INTEIRO',
         N'Quantas versões, no máximo, a janela "O que há de novo" mostra de uma vez (as mais novas); as outras ficam em Sistema › Versões.', 'SIS', 1),
        ('VERSAO_AVISO_EMAIL_ATIVO', N'S', 'SN',
         N'S = cada atualização concluída manda a nota da versão por e-mail ao grupo do parâmetro VERSAO_AVISO_GRUPO. N = não manda.', 'SIS', 1),
        ('VERSAO_AVISO_GRUPO', N'VERSAO_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe a nota da versão depois de cada atualização (tela Grupos de e-mail).', 'SIS', 1),
        ('PARCEIRO_ROTULO', N'Parceiro', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (singular). Ex.: Parceiro.', 'CAD', 0),
        ('PARCEIRO_ROTULO_PLURAL', N'Parceiros', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (plural). Ex.: Parceiros.', 'CAD', 0),
        ('CEP_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CEP, o servidor consulta o endereço na internet (ViaCEP; reserva BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CEP_URL_PRINCIPAL', N'https://viacep.com.br/ws/{cep}/json/', 'TEXTO',
         N'Endereço da consulta principal de CEP ({cep} = 8 dígitos). Formato de resposta do ViaCEP.', 'CAD', 0),
        ('CEP_URL_RESERVA', N'https://brasilapi.com.br/api/cep/v1/{cep}', 'TEXTO',
         N'Endereço da consulta de CEP usada quando a principal falha ({cep} = 8 dígitos). Formato da BrasilAPI. Vazio = sem reserva.', 'CAD', 0),
        ('CEP_CACHE_DIAS', N'180', 'INTEIRO',
         N'Dias que um endereço consultado fica guardado antes de consultar de novo na internet.', 'CAD', 1),
        ('CNPJ_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CNPJ, o servidor consulta razão social, nome fantasia, endereço e situação na Receita (BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CNPJ_URL', N'https://brasilapi.com.br/api/cnpj/v1/{cnpj}', 'TEXTO',
         N'Endereço da consulta de CNPJ ({cnpj} = 14 caracteres). Formato da BrasilAPI.', 'CAD', 0),
        ('CONSULTA_TEMPO_LIMITE_SEG', N'8', 'INTEIRO',
         N'Segundos de espera de cada consulta na internet (CEP, CNPJ) antes de desistir e deixar digitar à mão.', 'CAD', 0),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CPF ou CNPJ válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_ENDERECO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CEP, logradouro, número, bairro, cidade e UF.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_EMAIL', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige e-mail principal (ou de cobrança) válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_TELEFONE', N'N', 'SN',
         N'Cadastro apto para cobrança (boleto): exige celular ou telefone.', 'CAD', 1),
        ('CENTRO_ENCERRADO_BLOQUEIA', N'S', 'SN',
         N'Lançamento novo com data depois do encerramento do centro de custo (obra entregue): S = bloqueia; N = só avisa.', 'CAD', 1),
        ('SELETOR_LIMITE', N'50', 'INTEIRO',
         N'Máximo de linhas mostradas nas escolhas com busca (conta do plano, centro de custo, conta bancária).', 'CAD', 0),
        ('FILTRO_SALVO_MAX', N'20', 'INTEIRO',
         N'Quantos filtros salvos cada usuário pode ter em cada lista (ex.: "Vencidos da CMJ" em Contas a receber).', 'SIS', 1),
        ('AMBIENTE', N'PRODUCAO', 'TEXTO',
         N'PRODUCAO = sistema oficial. TESTE = instalação de teste (homologação): faixa "AMBIENTE DE TESTE" em todas as telas e todos os e-mails desviados para AMBIENTE_TESTE_EMAILS, com "[TESTE]" no assunto. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_EMAILS', N'', 'TEXTO',
         N'Só no AMBIENTE = TESTE: endereços que recebem TODOS os e-mails do sistema, no lugar dos destinatários reais (separados por ponto e vírgula). Vazio = vale o EMAIL_TESTE. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_DICAS', N'S', 'SN',
         N'Só no AMBIENTE = TESTE: S = cada e-mail traz no topo para quem iria em produção e as dicas do que pode ser configurado nele. N = só o aviso de teste.', 'SIS', 1),
        ('MODULOS_MOTIVO_OBRIGATORIO', N'S', 'SN',
         N'Tela Sistema › Módulos e telas: S = ligar, desligar ou deixar só para teste exige o motivo (fica no histórico). N = motivo opcional.', 'SIS', 0),
        ('MODULOS_AVISO_TELAS_NOVAS', N'S', 'SN',
         N'S = o administrador geral vê o aviso "telas novas esperando liberação" (telas que chegaram desligadas numa versão nova). N = sem aviso.', 'SIS', 0),
        ('CALENDARIO_ANO_INICIAL', N'2000', 'INTEIRO',
         N'Calendário de dias úteis: primeiro ano guardado pronto (datas antes dele são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_ANOS_FRENTE', N'15', 'INTEIRO',
         N'Calendário de dias úteis: quantos anos depois do atual ficam guardados prontos (datas depois são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_SABADO_EMPRESA', N'N', 'SN',
         N'S = a empresa tem expediente no sábado (calendário EMPRESA). N = sábado não é dia útil. O calendário BANCO nunca considera o sábado útil.', 'SIS', 1),
        ('CALENDARIO_AVISO_ANOS', N'5', 'INTEIRO',
         N'Calendário de dias úteis: avisa por e-mail (rotina mensal) e na tela de Feriados quando o calendário pronto tiver menos que estes anos à frente. 0 = não avisa.', 'SIS', 1),
        ('CALENDARIO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do calendário de dias úteis (falha da rotina ou calendário curto).', 'SIS', 1),
        ('SAIDA_PDF_MAX_LINHAS', N'3000', 'INTEIRO',
         N'Menu Saídas: máximo de linhas num PDF ou numa impressão. Acima disso o sistema pede para usar o Excel ou filtrar mais (PDF muito grande demora e ninguém lê).', 'SIS', 1),
        ('SAIDA_EMAIL_MAX_DESTINATARIOS', N'10', 'INTEIRO',
         N'Menu Saídas: máximo de destinatários (Para + Cópia) num envio por e-mail.', 'SIS', 1),
        ('SAIDA_EMAIL_CONTA', N'INTERNA', 'TEXTO',
         N'Menu Saídas: conta de e-mail que envia os arquivos (INTERNA ou EXTERNA, as contas da configuração do e-mail).', 'SIS', 0)
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, MODULO, EDITAVEL_ADMIN)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = v.CHAVE);
GO

-- v2.8: nos bancos já instalados, retenção do backup fica com a empresa (editável pelo administrador)
-- e o padrão da nuvem passa a 31 (o último mês). O VALOR nunca é mexido (regra 39): só metadados.
UPDATE SIS.Parametro
   SET EDITAVEL_ADMIN = 1
 WHERE CHAVE IN ('BACKUP_DIAS_MANTER', 'BACKUP_NUVEM_MANTER', 'BACKUP_NUVEM_LOGS')
   AND EDITAVEL_ADMIN = 0;
UPDATE SIS.Parametro
   SET DESCRICAO = N'Quantos backups completos (um por dia) ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA), contando todas as subpastas: 31 = o último mês (padrão), 62 = dois meses. As subpastas que ficarem vazias são apagadas. Decisão da empresa, conforme o espaço da nuvem. 0 = não copia.', VALOR_PADRAO = N'31'
 WHERE CHAVE = 'BACKUP_NUVEM_MANTER'
   AND (VALOR_PADRAO <> N'31' OR DESCRICAO <> N'Quantos backups completos (um por dia) ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA), contando todas as subpastas: 31 = o último mês (padrão), 62 = dois meses. As subpastas que ficarem vazias são apagadas. Decisão da empresa, conforme o espaço da nuvem. 0 = não copia.');
UPDATE SIS.Parametro
   SET DESCRICAO = N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados (nunca o último completo nem os logs depois dele). Decisão da empresa, conforme o espaço do disco.'
 WHERE CHAVE = 'BACKUP_DIAS_MANTER'
   AND DESCRICAO = N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados.';
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Acao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Acao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Ações que as telas podem ter. Só insere o que falta
                (regra 39). Ação nova de um módulo futuro entra aqui.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02b).
    v1.1 (16/11/2026) - Ação EXECUTAR (rotinas e comandos; etapa 02d).
    v1.2 (20/11/2026) - Ação RESTAURAR (restauração de backup pela tela; etapa 03d2).
    v1.3 (22/11/2026) - Etapa 04b (P20): DESATIVAR (o antigo "Excluir", que só
                        desativava), DESFAZER (pelo histórico), RECUPERAR e
                        ESVAZIAR (lixeira); EXCLUIR passa a mandar para a
                        lixeira (nome acertado).
    v1.4 (25/11/2026) - Etapa 04f: LANCAR_RETROATIVO (lançar fora da trava de
                        datas do financeiro, com motivo; decisão de 18/11/2026).
    v1.5 (26/11/2026) - Etapa 04f2c (P27): PENDENCIA (incluir, resolver e
                        reabrir pendências dos lançamentos).
    v1.6 (26/11/2026) - Etapa 04g: LIBERAR_PENDENCIA (baixar parcela com
                        pendência que bloqueia, com justificativa) e
                        DESCONTO_LIMITE (desconto na baixa acima do
                        limite do parâmetro, com motivo).
    v1.7 (27/11/2026) - Etapa 04g2: AJUSTE_CAIXA (gerar o movimento de
                        ajuste da diferença no fechamento de caixa).
    v1.8 (27/11/2026) - Etapa 04h1 (P04): VER_TOTAIS (ver os totais D/C/Saldo
                        e o saldo previsto na tela inicial).
    v1.9 (05/12/2026) - P02b: GERAR (gerar e desfazer os lotes das ocorrências
                        mensais).
    v2.0 (13/12/2026) - P39a (P42, menu "Saídas"): IMPRIMIR (imprimir pelo
                        menu Saídas); EXPORTAR passa a se chamar "Exportar
                        (Excel ou PDF)" (só o nome, nos bancos já instalados
                        também). IMPRIMIR e ENVIAR entram nas telas com
                        EXPORTAR pela Carga_SIS_Saida_Acoes.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Acao (CODIGO, NOME, ORDEM)
SELECT v.CODIGO, v.NOME, v.ORDEM
FROM (VALUES
        (CAST('VER' AS VARCHAR(20)), CAST(N'Ver / consultar' AS NVARCHAR(60)), CAST(10 AS SMALLINT)),
        ('INCLUIR',          N'Incluir',                     20),
        ('ALTERAR',          N'Alterar',                     30),
        ('EXCLUIR',          N'Excluir / cancelar registro', 40),
        ('EXPORTAR',         N'Exportar (Excel ou PDF)',     50),
        ('IMPORTAR',         N'Importar arquivo',            60),
        ('BAIXAR',           N'Baixar (pagar/receber)',      70),
        ('ESTORNAR',         N'Estornar',                    80),
        ('CANCELAR',         N'Cancelar (contrato, boleto)', 90),
        ('REABRIR',          N'Reabrir (mês, contrato)',    100),
        ('APROVAR',          N'Aprovar',                    110),
        ('ENVIAR',           N'Enviar (e-mail, remessa)',   120),
        ('DESBLOQUEAR',      N'Desbloquear usuário',        130),
        ('REDEFINIR_SENHA',  N'Definir senha provisória',   140),
        ('EXECUTAR',         N'Executar (rotina, comando)', 150),
        ('RESTAURAR',        N'Restaurar backup do banco',  160),
        ('DESATIVAR',        N'Desativar / reativar',        45),
        ('DESFAZER',         N'Desfazer pelo histórico',    170),
        ('RECUPERAR',        N'Recuperar da lixeira',       180),
        ('ESVAZIAR',         N'Esvaziar a lixeira (apagar de vez)', 190),
        ('LANCAR_RETROATIVO', N'Lançar fora da trava de datas (com motivo)', 200),
        ('PENDENCIA',        N'Pendências (incluir, resolver, reabrir)', 210),
        ('LIBERAR_PENDENCIA', N'Baixar com pendência que bloqueia (com justificativa)', 220),
        ('DESCONTO_LIMITE', N'Desconto na baixa acima do limite (com motivo)', 230),
        ('AJUSTE_CAIXA',     N'Ajustar a diferença no fechamento de caixa', 240),
        ('VER_TOTAIS',       N'Ver totais e saldos (tela inicial)', 250),
        ('GERAR',            N'Gerar (ocorrências mensais, lotes)', 260),
        ('IMPRIMIR',         N'Imprimir',                    55)
     ) v (CODIGO, NOME, ORDEM)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Acao a WHERE a.CODIGO = v.CODIGO);
GO

UPDATE a
   SET a.NOME = N'Excluir (vai para a lixeira) / cancelar', a.DT_ALTERACAO = SYSDATETIME(), a.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Acao a
WHERE a.CODIGO = 'EXCLUIR' AND a.NOME = N'Excluir / cancelar registro';
GO

-- v2.0: nome novo do EXPORTAR também nos bancos já instalados (só o nome; regra 39)
UPDATE SIS.Acao SET NOME = N'Exportar (Excel ou PDF)' WHERE CODIGO = 'EXPORTAR' AND NOME = N'Exportar para Excel';
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Saida_Acoes.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga das ações de saída das telas (P42, conversa P39)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Menu "Saídas" em toda tela de consulta e relatório: toda tela
                que tem EXPORTAR passa a ter também IMPRIMIR e ENVIAR (e-mail
                com o arquivo anexado). Ações separadas para a empresa poder
                tirar uma sem tirar as outras (tela Perfis e Usuários).
                Quem já tinha EXPORTAR numa tela (perfil ou permissão própria
                do usuário) recebe IMPRIMIR e ENVIAR nessa tela, mas SÓ quando
                a ação acaba de nascer nela: rodar de novo (todo MASTER) não
                devolve uma permissão que o administrador tirou depois.
                Tela nova com EXPORTAR ganha as duas na próxima atualização.
                No MASTER, vai depois de todas as cargas de telas
                (montar_master, ESPECIAL 9.7).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @Novas TABLE (ID_ITEM_ACAO INT NOT NULL PRIMARY KEY, ID_ITEM INT NOT NULL);

BEGIN TRANSACTION;

    INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
    OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM INTO @Novas (ID_ITEM_ACAO, ID_ITEM)
    SELECT ia.ID_ITEM, n.ID_ACAO
    FROM SIS.Item_Acao ia
    INNER JOIN SIS.Acao e ON e.ID_ACAO = ia.ID_ACAO AND e.CODIGO = 'EXPORTAR'
    CROSS JOIN SIS.Acao n
    WHERE n.CODIGO IN ('IMPRIMIR', 'ENVIAR')
      AND ia.ATIVO = 1
      AND NOT EXISTS (SELECT 1 FROM SIS.Item_Acao x WHERE x.ID_ITEM = ia.ID_ITEM AND x.ID_ACAO = n.ID_ACAO);

    -- perfis que têm EXPORTAR na tela recebem as ações novas dela
    INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
    SELECT pp.ID_PERFIL, nv.ID_ITEM_ACAO
    FROM @Novas nv
    INNER JOIN SIS.Item_Acao ie ON ie.ID_ITEM = nv.ID_ITEM
    INNER JOIN SIS.Acao e ON e.ID_ACAO = ie.ID_ACAO AND e.CODIGO = 'EXPORTAR'
    INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ie.ID_ITEM_ACAO
    WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = nv.ID_ITEM_ACAO);

    -- usuário com EXPORTAR concedido (C) ou retirado (R) na tela fica igual nas ações novas
    INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
    SELECT up.ID_USUARIO, nv.ID_ITEM_ACAO, up.TIPO
    FROM @Novas nv
    INNER JOIN SIS.Item_Acao ie ON ie.ID_ITEM = nv.ID_ITEM
    INNER JOIN SIS.Acao e ON e.ID_ACAO = ie.ID_ACAO AND e.CODIGO = 'EXPORTAR'
    INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ie.ID_ITEM_ACAO
    WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = nv.ID_ITEM_ACAO);

COMMIT TRANSACTION;

DECLARE @Qtd INT = (SELECT COUNT(*) FROM @Novas);
PRINT N'Ações de saída (IMPRIMIR/ENVIAR) criadas agora: ' + CONVERT(NVARCHAR(10), @Qtd) + N'.';
GO

PRINT N'Pacote p39a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
