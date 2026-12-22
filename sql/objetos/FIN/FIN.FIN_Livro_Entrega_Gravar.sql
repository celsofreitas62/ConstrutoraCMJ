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
