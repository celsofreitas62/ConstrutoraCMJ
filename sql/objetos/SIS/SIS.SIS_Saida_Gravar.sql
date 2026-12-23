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
                Chamada por outra procedure: @SemResultado = 1 e as saídas (...Saida).
                Dentro da transação de quem chama, a recusa desfaz só o que esta
                fez, e o erro técnico é repassado (quem chamou desfaz e registra).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).
    v1.1 (22/12/2026) - P11: @IdEmpresa (filtro da tela) para os contatos no
                        fim do e-mail.
    v1.2 (22/12/2026) - P29d: @AoCliente = 1 (documento a cliente, ex.: recibo):
                        corpo só com a mensagem e o anexo, sem tela, filtros e
                        quem enviou; @Severidade (cor do título do e-mail);
                        @SomenteConferir = 1 valida permissão e destinatários
                        sem gravar nada (antes de emitir o documento).
    v1.3 (23/12/2026) - B6a: @Mensagem sem o limite de 4000 (vários boletos num e-mail);
                        mudança de linha com <br> (o Outlook ignora pre-line) e quebra
                        do código PIX comprido.
    v1.4 (23/12/2026) - B6b: @SemResultado e saídas, e respeita a transação de quem
                        chama (o e-mail do boleto é gravado junto com o registro
                        de cada boleto, COBR_Boleto_Email_Enviar).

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
    @Mensagem      NVARCHAR(MAX)  = N'',
    @Caminho       NVARCHAR(400)  = N'',
    @IdEmpresa     INT            = NULL,
    @AoCliente     BIT            = 0,
    @Severidade    VARCHAR(10)    = 'INFO',
    @SomenteConferir BIT          = 0,
    @SemResultado  BIT            = 0,
    @SucessoSaida  BIT            = NULL OUTPUT,
    @MensagemSaida NVARCHAR(400)  = NULL OUTPUT,
    @IdSaidaSaida  BIGINT         = NULL OUTPUT,
    @IdEmailSaida  BIGINT         = NULL OUTPUT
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
    DECLARE @TranEntrada  INT           = @@TRANCOUNT;

    SELECT @SemResultado = ISNULL(@SemResultado, 0), @SucessoSaida = 0, @MensagemSaida = N'', @IdSaidaSaida = NULL, @IdEmailSaida = NULL;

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
        SET @AoCliente    = ISNULL(@AoCliente, 0);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 0);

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
            SET @MensagemSaida = @Msg;
            IF @SemResultado = 0 SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Msg AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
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
            IF @Msg = N'' AND @SomenteConferir = 0 AND (@Caminho = N'' OR @Arquivo = N'')
                SET @Msg = N'O arquivo para anexar não foi gerado.';

            IF @Msg <> N''
            BEGIN
                DROP TABLE IF EXISTS #Destino;
                SET @MensagemSaida = @Msg;
            IF @SemResultado = 0 SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Msg AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
                RETURN;
            END;

            SELECT @Para = STRING_AGG(CONVERT(NVARCHAR(MAX), d.EMAIL), N'; ') FROM #Destino d WHERE d.TIPO = 'TO';
            SELECT @Cc   = ISNULL(STRING_AGG(CONVERT(NVARCHAR(MAX), d.EMAIL), N'; '), N'') FROM #Destino d WHERE d.TIPO = 'CC';
            SET @Destinos = LEFT(N'Para: ' + @Para + CASE WHEN @Cc <> N'' THEN N' | Cc: ' + @Cc ELSE N'' END, 2000);
            DROP TABLE IF EXISTS #Destino;

            IF @SomenteConferir = 1
            BEGIN
                SELECT @SucessoSaida = 1, @MensagemSaida = N'Conferido.';
            IF @SemResultado = 0 SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Conferido.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
                RETURN;
            END;

            SET @EtapaAtual = 'Montar o e-mail';
            IF @Assunto = N'' SET @Assunto = @Titulo;
            IF @Assunto = N'' SET @Assunto = @TelaNome;
            SET @Conteudo =
                  CASE WHEN @Mensagem <> N''
                       THEN N'<p style="word-break:break-word;overflow-wrap:anywhere">' + REPLACE(REPLACE(SIS.fn_SIS_Texto_HTML(@Mensagem), NCHAR(13), N''), NCHAR(10), N'<br>') + N'</p>'
                       ELSE N'' END
                + N'<p>Segue em anexo: <b>' + SIS.fn_SIS_Texto_HTML(@Arquivo) + N'</b>'
                + CASE WHEN @QtdLinhas > 0 AND @AoCliente = 0 THEN N' (' + CONVERT(NVARCHAR(10), @QtdLinhas) + N' linha' + CASE WHEN @QtdLinhas = 1 THEN N'' ELSE N's' END + N')' ELSE N'' END
                + N'.</p>'
                + CASE WHEN @Filtros <> N'' AND @AoCliente = 0 THEN N'<p style="color:#666;font-size:13px">' + SIS.fn_SIS_Texto_HTML(@Filtros) + N'</p>' ELSE N'' END
                + CASE WHEN @AoCliente = 1 THEN N'' ELSE
                  N'<p style="color:#666;font-size:13px">Enviado por ' + SIS.fn_SIS_Texto_HTML(ISNULL(@UsuNome, N''))
                + N' pelo sistema, tela ' + SIS.fn_SIS_Texto_HTML(@TelaNome)
                + CASE WHEN @Codigo <> '' THEN N' (' + CONVERT(NVARCHAR(10), @Codigo) + N')' ELSE N'' END + N'.</p>' END;
            SET @Corpo  = SIS.fn_SIS_Email_HTML(@Assunto, @Severidade, @Conteudo, @NomeProc, '', 1);
            SET @Anexos = (SELECT @Caminho AS caminho, @Arquivo AS nome, N'' AS cid FOR JSON PATH);
            SET @Conta  = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(SIS.fn_SIS_Parametro('SAIDA_EMAIL_CONTA'), N''), N'INTERNA'))));
            SET @Origem = LEFT(@NomeProc + N' ' + CONVERT(NVARCHAR(200), @Tela), 256);
        END;

        IF @SomenteConferir = 1
        BEGIN
            SELECT @SucessoSaida = 1, @MensagemSaida = N'Conferido.';
            IF @SemResultado = 0 SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Conferido.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Login = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION SisSaida;

            IF @Acao = 'ENVIAR'
            BEGIN
                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'SAIDA',
                     @Origem = @Origem, @Cc = @Cc, @Conta = @Conta, @Anexos = @Anexos, @IdEmpresa = @IdEmpresa, @IdEmail = @IdEmail OUTPUT;
                IF @IdEmail IS NULL
                BEGIN
                    IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION SisSaida;
                    SET @MensagemSaida = N'Não foi possível colocar o e-mail na fila de envio. O erro foi registrado para análise.';
                    IF @SemResultado = 0
                    SELECT CAST(0 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM,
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

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SELECT @SucessoSaida = 1, @MensagemSaida = CASE WHEN @Acao = 'ENVIAR' THEN N'E-mail colocado na fila de envio.' ELSE N'Saída registrada.' END,
               @IdSaidaSaida = @IdSaida, @IdEmailSaida = @IdEmail;
        IF @SemResultado = 0
        SELECT CAST(1 AS BIT) AS SUCESSO, @MensagemSaida AS MENSAGEM,
               @IdSaida AS ID_SAIDA, @IdEmail AS ID_EMAIL;
    END TRY
    BEGIN CATCH
        IF @TranEntrada > 0 THROW;   -- a transação é de quem chamou: ele desfaz e registra o erro
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Destino;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;

        SELECT @SucessoSaida = 0, @MensagemSaida = N'Não foi possível concluir a saída. O erro foi registrado para análise.', @IdSaidaSaida = NULL, @IdEmailSaida = NULL;
        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(N'Não foi possível concluir a saída. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_SAIDA, CAST(NULL AS BIGINT) AS ID_EMAIL;
    END CATCH;
END;
GO
