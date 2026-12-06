/*******************************************************************************
  Pacote      : P33b3 - entrega do livro com a planilha como anexo e envio por e-mail ao contador (FIN_Livro_Entrega_Gravar v1.1, tipo de anexo LIVRO_CAIXA, parametro FIN_LIVRO_PLANILHA_ARQUIVO); saldos de abertura do livro (listar, gravar; acao ALTERAR em FIN_LIVRO_CAIXA) e regra 19: DROP das #temp no CATCH so com XACT_STATE() <> -1 em 17 procedures (transacao condenada nao aceita escrita); banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p33b já rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar os testes 04f, 04f2a, 04g, 04g2, 04i2, 04i4, P02b, P33a2, P30 e P33b.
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
                 @Origem = @NomeProc, @ChaveOrigem = @Chave, @Anexos = @AnexosEmail, @IdEmail = @IdEmailNovo OUTPUT;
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

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Anexo_Tipo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Anexo_Tipo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Tipos de anexo e extensões aceitas. Só insere o que falta
                (regra 39). LOGOMARCA: logomarca de cada obra (pedido do Celso,
                15/11/2026), anexada no cadastro da obra (etapa 03).

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (25/11/2026) - Etapa 04e: CERTIDAO (certidões negativas, com validade).
    v1.2 (06/12/2026) - P33b3: LIVRO_CAIXA (planilha do livro caixa contábil
                        guardada em cada entrega à contabilidade).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Anexo_Tipo (CODIGO, NOME, EXTENSOES)
SELECT v.CODIGO, v.NOME, v.EXTENSOES
FROM (VALUES
        (CAST('CONTRATO' AS VARCHAR(30)), CAST(N'Contrato' AS NVARCHAR(60)), CAST('pdf,doc,docx,jpg,jpeg,png' AS VARCHAR(200))),
        ('NOTA_FISCAL',  N'Nota fiscal',                'pdf,xml,jpg,jpeg,png'),
        ('COMPROVANTE',  N'Comprovante de pagamento',   'pdf,jpg,jpeg,png'),
        ('ACORDO',       N'Acordo / renegociação',      'pdf,doc,docx,jpg,jpeg,png'),
        ('BOLETO',       N'Boleto',                     'pdf'),
        ('MEDICAO',      N'Boletim de medição',         'pdf,xlsx,xls,jpg,jpeg,png'),
        ('DOCUMENTO',    N'Documento pessoal / da empresa', 'pdf,jpg,jpeg,png'),
        ('CERTIDAO',     N'Certidão',                   'pdf,jpg,jpeg,png'),
        ('LOGOMARCA',    N'Logomarca',                  'png,jpg,jpeg,svg'),
        ('LIVRO_CAIXA',  N'Livro caixa contábil',       'xlsx'),
        ('OUTRO',        N'Outro',                      'pdf,doc,docx,xls,xlsx,jpg,jpeg,png,txt,zip')
     ) v (CODIGO, NOME, EXTENSOES)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Anexo_Tipo t WHERE t.CODIGO = v.CODIGO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros do financeiro em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Trava de datas (aprovada em 18/11/2026) e proteções contra
                erro de digitação nos lançamentos (P17, aprovado em 25/11/2026).
                Regras FIN_REGRA_*: AVISO (pede confirmação, que fica
                registrada), BLOQUEIO (não deixa gravar) ou NAO (desligada).
                Só insere o que falta (regra 39): nunca sobrescreve o valor
                que a CMJ já alterou. NIVEL_MINIMO e OPCOES são da instalação
                e são acertados sempre. Os parâmetros de uso têm NIVEL_MINIMO
                1 (os dois administradores alteram em "Parâmetros de uso").
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (25/11/2026) - Etapa 04f2a: parâmetros da lista (dias "a vencer",
                        situação e visão ao abrir, canceladas em "todas").
    v1.2 (26/11/2026) - Etapa 04f2c (P27): regras das pendências automáticas
                        FIN_PEND_* (todas só para lançamentos em aberto;
                        data de corte e valor do anexo alteráveis pela
                        administradora, pedido do Celso em 26/11/2026).
    v1.3 (26/11/2026) - Etapa 04g: baixa (juros, multa, carência, cálculo
                        no a pagar, limite de desconto) e fechamento de caixa
                        (tipos de conta, aviso na transferência entre
                        empresas). Aprovado pelo Celso em 26/11/2026.
    v1.4 (27/11/2026) - Etapa 04g2: BANCO_EXTRATO_MAX_DIAS (período máximo do
                        extrato) e FIN_CAIXA_FECHAMENTO_ATRASO_DIAS (dias sem
                        fechar o caixa até a conta aparecer como atrasada).
    v1.5 (27/11/2026) - Etapa 04g3: FIN_BAIXA_FORMA_PADRAO (forma de pagamento
                        que a janela de baixa já traz escolhida). Aprovado
                        pelo Celso em 27/11/2026.
    v1.6 (30/11/2026) - Etapa 04i1 (conciliação pelo OFX, aprovada pelo
                        Celso em 30/11/2026): BANCO_OFX_TAMANHO_MAX_KB,
                        BANCO_CONCILIA_DIAS_TOLERANCIA,
                        BANCO_CONCILIA_AUTOMATICA e
                        BANCO_CONCILIA_ATRASO_DIAS (aviso de conta sem
                        conciliar, sugestão 3 aprovada).
    v1.7 (02/12/2026) - Etapa 04i4 (lançar pela linha e regras, aprovado pelo
                        Celso em 02/12/2026): BANCO_LIQUIDACAO_TEXTOS (aviso
                        de liquidação de cobrança ao lançar pela linha) e
                        BANCO_REGRA_LANCAR_AUTOMATICO (regras marcadas lançam
                        sozinhas; nasce N).
    v1.8 (05/12/2026) - P01 (feriados e dias úteis, aprovado pelo Celso em
                        05/12/2026): FIN_VENC_NAO_UTIL_PAGAR e
                        FIN_VENC_NAO_UTIL_RECEBER (vencimento em dia sem
                        expediente bancário vai para o próximo dia útil).
    v1.9 (06/12/2026) - P02e1 (geração automática das ocorrências mensais,
                        decisões do Celso de 06/12/2026):
                        FIN_OCORRENCIA_AUTO_ATIVA (nasce N), _DIAS_ANTES (5),
                        _MESES_FRENTE (1) e _GRUPO (SISTEMA_AVISO).
    v2.0 (06/12/2026) - P33a2 (reajuste das parcelas de venda; padrões até a
                        Renata responder o questionário P33a):
                        FIN_REAJUSTE_MESES_APOS_INDICE (2),
                        FIN_REAJUSTE_VENCIDAS (N), FIN_REAJUSTE_CASAS_FATOR (8)
                        e FIN_REAJUSTE_TIPO_PARCELA (ACCESS).
    v2.1 (06/12/2026) - P33b1 (livro caixa contábil; padrões como o Access até
                        a Renata responder o questionário P33b): FIN_LIVRO_MODO
                        (INTEGRADOS; REAL = movimento real das contas, escolha
                        do Celso 06/12/2026), FIN_LIVRO_CAIXA_CONTABIL (Caixa
                        contábil), FIN_LIVRO_SO_CENTRO_CONTABIL (S),
                        FIN_LIVRO_INCLUI_SO_CONTABIL (S) e FIN_LIVRO_MAX_DIAS
                        (400).
    v2.2 (06/12/2026) - P33b2 (entregas do livro caixa): FIN_LIVRO_ENTREGA_GRUPO
                        (CONTABILIDADE), FIN_LIVRO_AVISO_GRUPO (SISTEMA_AVISO)
                        e FIN_LIVRO_CONFERIR_MESES (12).
    v2.3 (06/12/2026) - P33b3: FIN_LIVRO_PLANILHA_ARQUIVO (UNICO = um arquivo com
                        o resumo e uma aba por empresa; POR_EMPRESA = um arquivo
                        por empresa).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;

SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('FIN_TRAVA_DATAS_ATIVA' AS VARCHAR(60)), CAST(N'S' AS NVARCHAR(4000)), CAST('SN' AS VARCHAR(10)),
         CAST(N'Liga a trava de datas dos lançamentos (datas muito antigas ou futuras são recusadas; quem tem a permissão "Lançar fora da trava de datas" grava informando o motivo).' AS NVARCHAR(400)),
         CAST(1 AS TINYINT), CAST(N'' AS NVARCHAR(200))),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', N'5', 'INTEIRO',
         N'Data anterior ao 1º dia do mês atual é recusada, menos até este dia do mês, quando o mês anterior ainda é aceito.', 1, N''),
        ('FIN_EMISSAO_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de emissão do documento pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_BAIXA_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de pagamento, recebimento, transferência ou movimento bancário pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_VENCIMENTO_ANOS_FUTURO', N'35', 'INTEIRO',
         N'Até quantos anos à frente um vencimento pode ser lançado.', 1, N''),
        ('FIN_DATA_AVISO_DIAS', N'3', 'INTEIRO',
         N'Data de emissão (ou vencimento no passado) a mais destes dias de hoje, mesmo dentro do permitido: a tela pede para confirmar a data.', 1, N''),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', N'BLOQUEIO', 'TEXTO',
         N'Mesmo parceiro e mesmo número de documento já lançado (no mesmo tipo, a pagar ou a receber). Vale para documento com número.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_DUPLIC_VALOR', N'AVISO', 'TEXTO',
         N'Possível duplicidade: mesmo parceiro, mesmo valor de parcela e vencimento próximo (dias em FIN_DUPLIC_VALOR_DIAS).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_DUPLIC_VALOR_DIAS', N'5', 'INTEIRO',
         N'Diferença de dias no vencimento para considerar possível duplicidade.', 1, N''),
        ('FIN_REGRA_VALOR_FORA_PADRAO', N'AVISO', 'TEXTO',
         N'Valor fora do padrão: maior que FIN_VALOR_FORA_PADRAO_VEZES vezes a média dos lançamentos do mesmo parceiro e conta do plano.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_VALOR_FORA_PADRAO_VEZES', N'3', 'DECIMAL',
         N'Quantas vezes acima da média o valor precisa estar para o aviso de valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', N'3', 'INTEIRO',
         N'Quantos lançamentos anteriores (mesmo parceiro e conta) são necessários para calcular a média do valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MESES', N'12', 'INTEIRO',
         N'Quantos meses para trás entram na média do valor fora do padrão.', 1, N''),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', N'AVISO', 'TEXTO',
         N'Vencimento de alguma parcela antes da data de emissão do documento.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', N'AVISO', 'TEXTO',
         N'Mês de competência distante do mês de emissão (mais que FIN_COMPETENCIA_MESES meses).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_COMPETENCIA_MESES', N'3', 'INTEIRO',
         N'Diferença máxima, em meses, entre a competência e a emissão antes do aviso.', 1, N''),
        ('FIN_REGRA_TIPO_PARCEIRO', N'AVISO', 'TEXTO',
         N'Parceiro sem o tipo Fornecedor (contas a pagar) ou Cliente (contas a receber); o aviso oferece marcar o tipo.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_TIPO_CONTA', N'AVISO', 'TEXTO',
         N'Conta do plano de receita usada em contas a pagar, ou de despesa em contas a receber.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_LISTA_POR_PAGINA', N'100', 'INTEIRO',
         N'Quantas linhas por página nas listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_DIAS_A_VENCER', N'7', 'INTEIRO',
         N'Quantos dias à frente contam como "a vencer" no contador e no filtro das listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_SITUACAO_INICIAL', N'EM_ABERTO', 'TEXTO',
         N'Situação já escolhida ao abrir as listas de contas a pagar e a receber (TODAS = sem filtro).', 1, N'EM_ABERTO;VENCIDA;HOJE;A_VENCER;TODAS'),
        ('FIN_LISTA_VISAO_INICIAL', N'PARCELA', 'TEXTO',
         N'Visão ao abrir as listas: PARCELA (uma linha por vencimento) ou LANCAMENTO (uma linha por lançamento).', 1, N'PARCELA;LANCAMENTO'),
        ('FIN_LISTA_OCULTA_CANCELADAS', N'S', 'SN',
         N'S = a situação "Todas" não mostra as parcelas canceladas (aparecem só escolhendo "Cancelada").', 1, N''),
        ('FIN_PEND_SEM_CENTRO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem centro de custo.', 1, N''),
        ('FIN_PEND_SEM_PLANO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem conta do plano de contas.', 1, N''),
        ('FIN_PEND_SEM_DOCUMENTO', N'P', 'TEXTO',
         N'Pendência automática: lançamento em aberto sem número de documento. P = só contas a pagar, R = só a receber, A = ambos, N = desligada.', 1, N'P;R;A;N'),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', N'1000.00', 'DECIMAL',
         N'Pendência automática: conta a pagar em aberto com valor total acima deste, sem nenhum anexo (nota, boleto, contrato). 0 = desligada.', 1, N''),
        ('FIN_PEND_RECEBER_NAO_APTO', N'S', 'SN',
         N'Pendência automática: conta a receber em aberto de parceiro com o cadastro não apto para cobrança (falta CPF/CNPJ, endereço completo ou e-mail de cobrança).', 1, N''),
        ('FIN_PEND_VENCIDA_DIAS', N'30', 'INTEIRO',
         N'Pendência automática: parcela em aberto vencida há mais destes dias. 0 = desligada.', 1, N''),
        ('FIN_PEND_A_PARTIR_DE', N'2022-01-01', 'DATA',
         N'As pendências automáticas só olham os lançamentos em aberto com emissão a partir desta data. 01/01/2022 (início dos dados migrados) = todos.', 1, N''),
        ('FIN_BAIXA_MULTA_PERC', N'2.00', 'DECIMAL',
         N'Baixa com atraso: multa sugerida, em % do saldo da parcela (uma vez). 0 = sem multa.', 1, N''),
        ('FIN_BAIXA_JUROS_MES_PERC', N'1.00', 'DECIMAL',
         N'Baixa com atraso: juros sugeridos, em % ao mês, proporcionais aos dias de atraso (pro rata). 0 = sem juros.', 1, N''),
        ('FIN_BAIXA_CARENCIA_DIAS', N'0', 'INTEIRO',
         N'Baixa: dias depois do vencimento sem multa nem juros. Passou da carência, conta desde o vencimento.', 1, N''),
        ('FIN_BAIXA_CALCULA_PAGAR', N'N', 'SN',
         N'Calcular juros e multa também nas contas a pagar (N = o valor informado pelo fornecedor é digitado).', 1, N''),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', N'5.00', 'DECIMAL',
         N'Desconto máximo na baixa a receber, em % do saldo da parcela. Acima disso, só com a ação "Desconto acima do limite" e motivo. 0 = sem limite.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', N'CAIXA', 'TEXTO',
         N'Tipos de conta que usam o fechamento de caixa, separados por vírgula (CAIXA, CORRENTE, POUPANCA, APLICACAO, PERMUTA). Vazio = nenhum.', 1, N''),
        ('FIN_TRANSF_ENTRE_EMPRESAS', N'AVISO', 'TEXTO',
         N'Transferência entre contas de empresas diferentes do grupo: AVISO (pede confirmação), BLOQUEIO (não deixa) ou NAO (sem aviso).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
        ('BANCO_OFX_TAMANHO_MAX_KB', N'5120', 'INTEIRO',
         N'Conciliação: tamanho máximo de cada arquivo OFX importado, em KB.', 1, N''),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', N'3', 'INTEIRO',
         N'Conciliação: diferença máxima de dias entre a data do extrato e a do movimento do sistema para formar um par (mesmo valor).', 1, N''),
        ('BANCO_CONCILIA_AUTOMATICA', N'S', 'SN',
         N'Conciliação: conciliar sozinho na importação quando houver um único par possível (N = tudo vira sugestão para o usuário confirmar).', 1, N''),
        ('BANCO_CONCILIA_ATRASO_DIAS', N'7', 'INTEIRO',
         N'Conciliação: dias com movimento sem conciliar até a conta aparecer como "conciliação atrasada" na tela de saldos. 0 = não avisa.', 1, N''),
        ('BANCO_LIQUIDACAO_TEXTOS', N'LIQ.COBRANCA,RECEB. COB', 'TEXTO',
         N'Conciliação: trechos do histórico do extrato (separados por vírgula) que indicam liquidação de cobrança (crédito agrupado das parcelas). Ao lançar uma linha assim, o sistema avisa para usar "Procurar outros movimentos" e não duplicar a receita.', 1, N''),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', N'N', 'SN',
         N'Conciliação: S = as regras de classificação marcadas "lançar sozinho" criam o lançamento já baixado e conciliado na importação (só quando não há aviso). N = as regras só sugerem.', 1, N''),
        ('FIN_VENC_NAO_UTIL_PAGAR', N'PROXIMO', 'TEXTO',
         N'Contas a pagar: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_VENC_NAO_UTIL_RECEBER', N'PROXIMO', 'TEXTO',
         N'Contas a receber: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_OCORRENCIA_AUTO_ATIVA', N'N', 'SN',
         N'Ocorrências mensais: S = a rotina diária "Ocorrências mensais: gerar" lança sozinha as ocorrências marcadas "geração automática". Nasce N: ligue na virada do Access, para não lançar em dobro.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', N'5', 'INTEIRO',
         N'Ocorrências mensais: quantos dias antes da virada do mês a geração automática já lança o(s) mês(es) seguinte(s).', 1, N''),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', N'1', 'INTEIRO',
         N'Ocorrências mensais: quantos meses à frente a geração automática lança (1 = só o mês seguinte; máximo 12). Os meses mais distantes aparecem na agenda como previsão.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Ocorrências mensais: grupo de e-mail que recebe o resumo da geração automática e o alerta das ocorrências recusadas (Sistema › E-mails › Grupos de e-mail).', 1, N''),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', N'2', 'INTEIRO',
         N'Reajuste das parcelas de venda: o índice de um mês reajusta as parcelas que vencem a partir de quantos meses depois (2 = o INCC-M de novembro, aplicado em dezembro, vale para os vencimentos a partir de janeiro).', 1, N''),
        ('FIN_REAJUSTE_VENCIDAS', N'N', 'SN',
         N'Reajuste das parcelas de venda: S = reajusta também as parcelas vencidas e não pagas (como o Access fazia); N = vencida fica com o valor do mês do vencimento (contrato, cláusula 7ª).', 1, N''),
        ('FIN_REAJUSTE_CASAS_FATOR', N'8', 'INTEIRO',
         N'Reajuste das parcelas de venda: casas decimais do fator (número-índice do mês ÷ número-índice da data-base). O valor da parcela fica sempre com 2 casas.', 1, N''),
        ('FIN_REAJUSTE_TIPO_PARCELA', N'ACCESS', 'TEXTO',
         N'Planilha das parcelas: ACCESS = tipo de parcela como veio do Access; ARRUMADO = nome padrão (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva) com o número.', 1, N'ACCESS;ARRUMADO'),
        ('FIN_LIVRO_MODO', N'INTEGRADOS', 'TEXTO',
         N'Livro caixa contábil: INTEGRADOS = como o "Extrato Movimento Contábil" do Access (só lançamentos com integração, empresa do lançamento, transferências só do lado do Caixa contábil); REAL = tudo o que passou nas contas da empresa (bate com o extrato do banco).', 1, N'INTEGRADOS;REAL'),
        ('FIN_LIVRO_CAIXA_CONTABIL', N'Caixa contábil', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): nome das contas que fazem o papel do caixa contábil (os antigos créditos e débitos soltos do Access); as transferências entram só do lado dessas contas.', 1, N''),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = só lançamentos de centros de custo marcados como contábeis (como as obras "Contábil" do Access); N = todos os centros.', 1, N''),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = os lançamentos "só contábil" também entram (como no Access); N = só os de integração completa.', 1, N''),
        ('FIN_LIVRO_MAX_DIAS', N'400', 'INTEIRO',
         N'Livro caixa contábil: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_LIVRO_ENTREGA_GRUPO', N'CONTABILIDADE', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail da contabilidade (Sistema › E-mails › Grupos de e-mail); quem já vem como destinatário no envio do livro pelo sistema.', 1, N''),
        ('FIN_LIVRO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail que recebe o aviso de livro alterado depois de entregue à contabilidade.', 1, N''),
        ('FIN_LIVRO_CONFERIR_MESES', N'12', 'INTEIRO',
         N'Livro caixa contábil: quantos meses para trás a rotina diária confere se alguma entrega ficou desatualizada.', 1, N''),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', N'UNICO', 'TEXTO',
         N'Livro caixa contábil, planilha de todas as empresas: UNICO = um arquivo .xlsx com a aba Resumo e uma aba por empresa; POR_EMPRESA = um arquivo .xlsx por empresa (no download vêm juntos num .zip; no e-mail, um anexo por empresa).', 1, N'UNICO;POR_EMPRESA')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Abertura_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Abertura_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Saldos de abertura do livro caixa contábil (P33b3; aba Saldos
                de abertura da tela FIN_LIVRO_CAIXA): um por empresa (conta
                vazia) e/ou um por conta da empresa (FIN.Livro_Abertura).
                Valem no modo INTEGRADOS; no modo REAL o livro usa o saldo
                inicial das contas bancárias (MODO_ATUAL avisa a tela).
                @IdEmpresa vazio = todas.
                Permissão: VER em FIN_LIVRO_CAIXA. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b3).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Abertura_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Abertura_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[FIN].[FIN_Livro_Abertura_Listar]';
    DECLARE @Modo     VARCHAR(10);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os saldos de abertura do livro caixa.', 1;

        SELECT @Modo = r.MODO FROM FIN.fn_FIN_Livro_Regras(NULL) r;

        SELECT a.ID_LIVRO_ABERTURA, a.ID_EMPRESA,
               CAST(ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL) AS NVARCHAR(120)) AS EMPRESA,
               ISNULL(a.ID_CONTA, 0) AS ID_CONTA,
               CAST(ISNULL(k.DESCRICAO, N'(empresa toda)') AS NVARCHAR(60)) AS CONTA,
               a.DT_ABERTURA, a.VALOR, a.ORIGEM, a.OBSERVACAO,
               a.DT_CRIACAO, a.USUARIO_CRIACAO,
               ISNULL(a.DT_ALTERACAO, a.DT_CRIACAO) AS DT_ULTIMA_ALTERACAO,
               ISNULL(a.USUARIO_ALTERACAO, a.USUARIO_CRIACAO) AS USUARIO_ULTIMA_ALTERACAO,
               CAST(ISNULL(@Modo, 'INTEGRADOS') AS VARCHAR(10)) AS MODO_ATUAL,
               CAST(SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'ALTERAR') AS BIT) AS PODE_ALTERAR
        FROM FIN.Livro_Abertura a WITH (NOLOCK)
        INNER JOIN CAD.Empresa em WITH (NOLOCK) ON em.ID_EMPRESA = a.ID_EMPRESA
        LEFT JOIN BANCO.Conta k   WITH (NOLOCK) ON k.ID_CONTA = a.ID_CONTA
        WHERE (@IdEmpresa IS NULL OR a.ID_EMPRESA = @IdEmpresa)
        ORDER BY EMPRESA, CASE WHEN a.ID_CONTA IS NULL THEN 0 ELSE 1 END, CONTA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Listar', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os saldos de abertura. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Abertura_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Abertura_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Inclui, altera ou exclui (@Excluir = 1) um saldo de abertura do
                livro caixa contábil (P33b3): empresa, conta (vazia = a
                empresa toda), data e valor (pode ser negativo) e observação.
                Um por empresa e um por conta (índices únicos da tabela).
                A conta tem de ser da empresa. A exclusão é física: o antes
                fica na auditoria da tabela (aba Histórico, com desfazer),
                porque é configuração do livro e não movimento.
                Mudar um saldo de abertura deixa desatualizadas as entregas
                que o usam: a rotina LIVRO_ENTREGA_CONFERIR avisa; a mensagem
                diz quantas entregas ativas são afetadas.
                Permissão: ALTERAR em FIN_LIVRO_CAIXA. Devolve 1 linha:
                SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b3).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = 2, @IdEmpresa = 29, @DtAbertura = '2021-12-31', @Valor = 1000;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Abertura_Gravar]
    @IdUsuario   INT,
    @IdAbertura  INT            = NULL,
    @IdEmpresa   INT            = NULL,
    @IdConta     INT            = NULL,
    @DtAbertura  DATE           = NULL,
    @Valor       DECIMAL(18,2)  = NULL,
    @Observacao  NVARCHAR(400)  = N'',
    @Excluir     BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Livro_Abertura_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Id INT, @Linhas INT, @QtdEntregas INT, @Msg NVARCHAR(400), @Origem VARCHAR(10);
    DECLARE @EmpresaAtual INT, @ContaAtual INT, @DataAtual DATE;

    BEGIN TRY
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Excluir    = ISNULL(@Excluir, 0);
        IF @IdConta = 0 SET @IdConta = NULL;
        IF @IdAbertura = 0 SET @IdAbertura = NULL;

        IF @IdAbertura IS NOT NULL
            SELECT @Id = a.ID_LIVRO_ABERTURA, @EmpresaAtual = a.ID_EMPRESA, @ContaAtual = a.ID_CONTA, @DataAtual = a.DT_ABERTURA, @Origem = a.ORIGEM
            FROM FIN.Livro_Abertura a WHERE a.ID_LIVRO_ABERTURA = @IdAbertura;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para alterar os saldos de abertura do livro caixa.';
        ELSE IF @IdAbertura IS NOT NULL AND @Id IS NULL
            SET @Recusa = N'Saldo de abertura não encontrado (pode ter sido excluído por outro usuário).';
        ELSE IF @Excluir = 0 AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            SET @Recusa = N'Escolha a empresa.';
        ELSE IF @Excluir = 0 AND @IdConta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM BANCO.Conta k WHERE k.ID_CONTA = @IdConta AND k.ID_EMPRESA = @IdEmpresa)
            SET @Recusa = N'A conta escolhida não é desta empresa.';
        ELSE IF @Excluir = 0 AND @DtAbertura IS NULL
            SET @Recusa = N'Informe a data do saldo de abertura.';
        ELSE IF @Excluir = 0 AND @DtAbertura > CAST(SYSDATETIME() AS DATE)
            SET @Recusa = N'A data do saldo de abertura não pode ser no futuro.';
        ELSE IF @Excluir = 0 AND @Valor IS NULL
            SET @Recusa = N'Informe o valor do saldo de abertura (pode ser zero ou negativo).';
        ELSE IF @Excluir = 0 AND EXISTS (SELECT 1 FROM FIN.Livro_Abertura a
                                         WHERE a.ID_EMPRESA = @IdEmpresa
                                           AND ((@IdConta IS NULL AND a.ID_CONTA IS NULL) OR a.ID_CONTA = @IdConta)
                                           AND (@Id IS NULL OR a.ID_LIVRO_ABERTURA <> @Id))
            SET @Recusa = CASE WHEN @IdConta IS NULL THEN N'Esta empresa já tem saldo de abertura: altere o que existe.'
                               ELSE N'Esta conta já tem saldo de abertura: altere o que existe.' END;
        ELSE IF @Excluir = 1 AND @Id IS NULL
            SET @Recusa = N'Escolha o saldo de abertura a excluir.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS INT) AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;

        IF @Excluir = 1
        BEGIN
            DELETE FROM FIN.Livro_Abertura WHERE ID_LIVRO_ABERTURA = @Id;
            SET @Linhas = @@ROWCOUNT;
        END
        ELSE IF @Id IS NULL
        BEGIN
            INSERT INTO FIN.Livro_Abertura (ID_EMPRESA, ID_CONTA, DT_ABERTURA, VALOR, ORIGEM, OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdEmpresa, @IdConta, @DtAbertura, ISNULL(@Valor, 0), 'INFORMADO', ISNULL(@Observacao, N''), @Usuario);
            SET @Linhas = @@ROWCOUNT;
            SET @Id = CAST(SCOPE_IDENTITY() AS INT);
        END
        ELSE
        BEGIN
            UPDATE FIN.Livro_Abertura
               SET ID_EMPRESA = @IdEmpresa, ID_CONTA = @IdConta, DT_ABERTURA = @DtAbertura, VALOR = ISNULL(@Valor, 0),
                   OBSERVACAO = ISNULL(@Observacao, N''), DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
            WHERE ID_LIVRO_ABERTURA = @Id;
            SET @Linhas = @@ROWCOUNT;
        END;

        SET @EtapaAtual = 'Entregas afetadas';
        SELECT @QtdEntregas = COUNT(*)
        FROM FIN.Livro_Entrega e WITH (NOLOCK)
        WHERE e.SITUACAO = 'ENTREGUE' AND e.MODO = 'INTEGRADOS'
          AND (e.ID_EMPRESA IS NULL OR e.ID_EMPRESA IN (ISNULL(@IdEmpresa, @EmpresaAtual), @EmpresaAtual))
          AND e.DT_ATE >= CASE WHEN @DataAtual IS NOT NULL AND (@DtAbertura IS NULL OR @DataAtual < @DtAbertura) THEN @DataAtual ELSE ISNULL(@DtAbertura, @DataAtual) END;

        SET @Msg = CASE WHEN @Excluir = 1 THEN N'Saldo de abertura excluído.'
                        WHEN @IdAbertura IS NULL THEN N'Saldo de abertura incluído.'
                        ELSE N'Saldo de abertura alterado.' END
                 + CASE WHEN ISNULL(@QtdEntregas, 0) > 0
                        THEN N' Atenção: ' + CAST(@QtdEntregas AS NVARCHAR(10))
                             + CASE WHEN @QtdEntregas = 1 THEN N' entrega já feita à contabilidade ficou desatualizada.'
                                    ELSE N' entregas já feitas à contabilidade ficaram desatualizadas.' END
                        ELSE N'' END;

        SELECT CAST(CASE WHEN @Linhas = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 1 THEN @Msg ELSE N'Nada foi gravado: o saldo de abertura mudou enquanto você editava.' END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@Id AS INT) AS ID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o saldo de abertura. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS INT) AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Item] e [SIS].[Item_Acao] do módulo FIN
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Tela "Arquivo morto" (só consulta: VER e EXPORTAR, sem incluir,
                alterar ou excluir). Nasce DESABILITADA, como toda tela de módulo
                novo. As telas de lançamento, baixa e conciliação entram na fase 4.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (25/11/2026) - Etapa 04f: telas "Contas a pagar" (FIN_PAGAR) e
                        "Contas a receber" (FIN_RECEBER), mesma tela com o tipo
                        no endereço, permissões separadas; nascem desabilitadas.
    v1.2 (26/11/2026) - Etapa 04f2c (P27): tela "Tipos de pendência"
                        (FIN_PENDENCIA_TIPO, nasce desabilitada); ação PENDENCIA
                        nas telas de pagar e receber, dada (só quando nasce) a
                        quem já tinha ALTERAR; FIN.Lancamento_Pendencia nas
                        tabelas das duas telas.
    v1.3 (26/11/2026) - Etapa 04g: ações BAIXAR e ESTORNAR nas telas de
                        pagar e receber, dadas (só quando nascem) a quem já
                        tinha ALTERAR; LIBERAR_PENDENCIA e
                        DESCONTO_LIMITE nascem sem ninguém (os
                        administradores dão pela tela Perfis e permissões);
                        FIN.Baixa nas tabelas das duas telas.
    v1.4 (27/11/2026) - Etapa 04g2: telas do módulo Bancos "Transferências"
                        (BANCO_TRANSFERENCIA), "Extrato e saldos"
                        (BANCO_EXTRATO) e "Fechamento de caixa"
                        (BANCO_CAIXA), nascem desabilitadas. Ações do dia a
                        dia (ver, incluir, estornar, exportar, fechar o
                        caixa) dadas, só quando nascem, a quem já tinha
                        ALTERAR em Contas a pagar; LANCAR_RETROATIVO,
                        REABRIR e AJUSTE_CAIXA nascem sem ninguém.
    v1.5 (27/11/2026) - Etapa 04h1 (P03, P04): tela "Agenda financeira"
                        (FIN_AGENDA = a tela inicial, index.html), nasce
                        desabilitada, com VER, EXPORTAR e VER_TOTAIS. Só
                        quando nascem: VER para quem já via Contas a pagar
                        ou a receber e EXPORTAR para quem já exportava
                        numa delas (perfil e permissão individual);
                        VER_TOTAIS nasce sem ninguém (P04: dada pelos
                        administradores).
    v1.6 (30/11/2026) - Etapa 04i1: tela do módulo Bancos "Conciliação"
                        (BANCO_CONCILIACAO, banco/conciliacao.html), nasce
                        desabilitada, com VER, IMPORTAR (importar o OFX),
                        ALTERAR (conciliar, desfazer, ignorar), INCLUIR
                        (lançamento a partir da linha do extrato), EXCLUIR
                        (desfazer a importação) e EXPORTAR. Só quando
                        nascem: todas para quem já tinha ALTERAR em Contas
                        a pagar (perfil e permissão individual), como as
                        outras telas do Bancos.
    v1.7 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao entra nas
                        tabelas da tela BANCO_CONCILIACAO (histórico).
    v1.8 (05/12/2026) - P02a: tela FIN_OCORRENCIA (Ocorrências mensais, tabela
                        FIN.Ocorrencia; nasce desligada). P02b: ação GERAR.
    v1.9 (06/12/2026) - P33a2: tela FIN_REAJUSTE (Reajuste das parcelas de
                        venda; nasce desligada): VER, GERAR (aplicar),
                        DESFAZER e EXPORTAR (planilha do mês).
    v2.0 (06/12/2026) - P33b1: tela FIN_LIVRO_CAIXA (Livro caixa contábil;
                        nasce desligada): VER e EXPORTAR (planilha); a entrega
                        à contabilidade entra no P33b2.
    v2.1 (06/12/2026) - P33b2: ações ENVIAR (registrar/enviar a entrega) e
                        CANCELAR (cancelar registro de entrega) em
                        FIN_LIVRO_CAIXA; FIN.Livro_Entrega nas tabelas da tela.
    v2.2 (06/12/2026) - P33b3: ação ALTERAR em FIN_LIVRO_CAIXA (saldos de
                        abertura do livro).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_ARQUIVO_MORTO', N'Arquivo morto', 'TELA', 'fin/arquivo-morto.html', 90, 0, 0, 'FIN.Arquivo_Morto'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_ARQUIVO_MORTO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_ARQUIVO_MORTO' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('FIN_ARQUIVO_MORTO', 'EXPORTAR')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, 'FIN.Lancamento,FIN.Parcela'
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40)), CAST(N'Contas a pagar' AS NVARCHAR(80)), CAST('fin/lancamentos.html?tipo=P' AS VARCHAR(200)), CAST(10 AS SMALLINT)),
             ('FIN_RECEBER', N'Contas a receber', 'fin/lancamentos.html?tipo=R', 20)) v (CODIGO, NOME, CAMINHO, ORDEM)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('CANCELAR'), ('EXCLUIR'), ('EXPORTAR'), ('DESFAZER'), ('LANCAR_RETROATIVO')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Etapa 04f2c (P27): tabelas das telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia';
GO

-- Tela Financeiro › Tipos de pendência
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_PENDENCIA_TIPO', N'Tipos de pendência', 'TELA', 'fin/pendencia-tipos.html', 80, 0, 0, 'FIN.Pendencia_Tipo'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_PENDENCIA_TIPO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('EXCLUIR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_PENDENCIA_TIPO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Ação PENDENCIA nas telas de pagar e receber: quem tinha ALTERAR recebe, só quando a ação nasce
DECLARE @NovosPendencia TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM INTO @NovosPendencia (ID_ITEM_ACAO, ID_ITEM)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) v (ITEM)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = 'PENDENCIA'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- Etapa 04g: baixa e estorno nas telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa';
GO

-- BAIXAR e ESTORNAR: quem tinha ALTERAR recebe, só quando a ação nasce na tela
DECLARE @NovosBaixa TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL, ACAO VARCHAR(20) NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM, '' INTO @NovosBaixa (ID_ITEM_ACAO, ID_ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('BAIXAR' AS VARCHAR(20))), ('ESTORNAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT DISTINCT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- LIBERAR_PENDENCIA e DESCONTO_LIMITE: nascem sem ninguém
INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('LIBERAR_PENDENCIA' AS VARCHAR(20))), ('DESCONTO_LIMITE')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- 04g2: telas do módulo Bancos
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, v.TABELAS
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST(N'Transferências' AS NVARCHAR(80)), CAST('banco/transferencias.html' AS VARCHAR(200)), CAST(30 AS SMALLINT), CAST('FIN.Transferencia,BANCO.Movimento' AS VARCHAR(400))),
             ('BANCO_EXTRATO', N'Extrato e saldos',    'banco/extrato.html', 40, 'BANCO.Movimento'),
             ('BANCO_CAIXA',   N'Fechamento de caixa', 'banco/caixa.html',   50, 'BANCO.Caixa_Fechamento')) v (CODIGO, NOME, CAMINHO, ORDEM, TABELAS)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'BANCO'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

DECLARE @NovosBanco TABLE (ID_ITEM_ACAO INT NOT NULL, ITEM VARCHAR(40) NULL, ACAO VARCHAR(20) NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL, NULL INTO @NovosBanco (ID_ITEM_ACAO, ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('BANCO_TRANSFERENCIA', 'INCLUIR'),
             ('BANCO_TRANSFERENCIA', 'ESTORNAR'), ('BANCO_TRANSFERENCIA', 'EXPORTAR'), ('BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO'),
             ('BANCO_EXTRATO', 'VER'), ('BANCO_EXTRATO', 'EXPORTAR'),
             ('BANCO_CAIXA', 'VER'), ('BANCO_CAIXA', 'INCLUIR'), ('BANCO_CAIXA', 'EXPORTAR'), ('BANCO_CAIXA', 'REABRIR'),
             ('BANCO_CAIXA', 'AJUSTE_CAIXA')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ITEM = i.CODIGO, n.ACAO = a.CODIGO
FROM @NovosBanco n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

DELETE FROM @NovosBanco WHERE ACAO IN ('LANCAR_RETROATIVO', 'REABRIR', 'AJUSTE_CAIXA');

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04h1: tela inicial = Agenda financeira (P03, P04)
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_AGENDA', N'Agenda financeira', 'TELA', 'index.html', 5, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_AGENDA');
GO

DECLARE @NovosAgenda TABLE (ID_ITEM_ACAO INT NOT NULL, ACAO VARCHAR(20) NULL);

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL INTO @NovosAgenda (ID_ITEM_ACAO, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR'), ('VER_TOTAIS')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_AGENDA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ACAO = a.CODIGO
FROM @NovosAgenda n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

-- VER e EXPORTAR: para quem já tinha a mesma ação em Contas a pagar ou a receber (só quando nascem)
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, 'C', N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO AND up.TIPO = 'C'
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO)
GROUP BY up.ID_USUARIO, n.ID_ITEM_ACAO;
GO

-- 04i1: conciliação pelo OFX
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'BANCO_CONCILIACAO', N'Conciliação', 'TELA', 'banco/conciliacao.html', 60, 0, 0,
       'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento'
FROM SIS.Modulo m
WHERE m.CODIGO = 'BANCO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'BANCO_CONCILIACAO');
GO

DECLARE @NovosConc TABLE (ID_ITEM_ACAO INT NOT NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO INTO @NovosConc (ID_ITEM_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('IMPORTAR'), ('ALTERAR'), ('INCLUIR'), ('EXCLUIR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'BANCO_CONCILIACAO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04i4b: regras de classificação na tela da conciliação
UPDATE SIS.Item
   SET TABELAS_DA_TELA = 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao'
WHERE CODIGO = 'BANCO_CONCILIACAO'
  AND TABELAS_DA_TELA <> 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao';
GO

-- P02a: Ocorrências mensais
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_OCORRENCIA', N'Ocorrências mensais', 'TELA', 'fin/ocorrencias.html', 30, 0, 0, 'FIN.Ocorrencia'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_OCORRENCIA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER'), ('GERAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_OCORRENCIA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P33a2: Reajuste das parcelas de venda
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_REAJUSTE', N'Reajuste das parcelas de venda', 'TELA', 'fin/reajuste.html', 35, 0, 0, 'FIN.Reajuste,FIN.Parcela_Reajuste'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_REAJUSTE');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('GERAR'), ('DESFAZER'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_REAJUSTE'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- P33b1: Livro caixa contábil
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_LIVRO_CAIXA', N'Livro caixa contábil', 'TELA', 'fin/livro-caixa.html', 36, 0, 0, 'FIN.Livro_Abertura,FIN.Livro_Entrega'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_LIVRO_CAIXA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR'), ('ENVIAR'), ('CANCELAR'), ('ALTERAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_LIVRO_CAIXA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

UPDATE SIS.Item SET TABELAS_DA_TELA = 'FIN.Livro_Abertura,FIN.Livro_Entrega'
WHERE CODIGO = 'FIN_LIVRO_CAIXA' AND TABELAS_DA_TELA = 'FIN.Livro_Abertura';
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Caixa_Fechar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Caixa_Fechar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Fechamento de caixa de uma conta até uma data (etapa 04g2,
                desenho aprovado em 26/11/2026). Compara o saldo do sistema
                no fim do dia (BANCO.fn_BANCO_Conta_Saldo) com o saldo
                contado. Diferença exige motivo; com @GerarAjuste = 1 (ação
                AJUSTE_CAIXA) grava um movimento AJUSTE pela diferença na
                data do fechamento, e o saldo do sistema passa a ser o
                contado. Fechado, a conta não aceita baixa, estorno,
                transferência nem ajuste com data até a do fechamento
                (BANCO.fn_BANCO_Caixa_Recusa).
                Regras: só os tipos de conta de FIN_CAIXA_FECHAMENTO_TIPOS;
                conta ativa; data até hoje, depois do último fechamento e não
                anterior ao saldo inicial; o ajuste segue a trava de datas.
                Mesmo contrato da baixa (BLOQUEIO, MOTIVO; @SomenteConferir = 1
                é a prévia: com @SaldoContado vazio devolve só o saldo do
                sistema e o movimento desde o último fechamento).
                Motivo e ajuste em SIS.Aviso_Confirmado (TABELA
                BANCO.Caixa_Fechamento, código DIFERENCA_CAIXA).
                Permissão: INCLUIR em BANCO_CAIXA (+ AJUSTE_CAIXA para o
                ajuste).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, SALDO_SISTEMA,
                SALDO_CONTADO, DIFERENCA, DT_ULTIMO_FECHAMENTO, ENTRADAS,
                SAIDAS, QTD_MOVIMENTOS (desde o último fechamento), PODE_AJUSTE,
                ID_MOVIMENTO_AJUSTE, PENDENTE, AVISOS.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Caixa_Fechar @IdUsuario = 2, @IdConta = 1, @DtFechamento = '2026-11-26', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Caixa_Fechar]
    @IdUsuario        INT,
    @IdConta          INT,
    @DtFechamento     DATE            = NULL,
    @SaldoContado     DECIMAL(18,2)   = NULL,
    @Motivo           NVARCHAR(400)   = NULL,
    @GerarAjuste      BIT             = 0,
    @Observacao       NVARCHAR(400)   = NULL,
    @SomenteConferir  BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Caixa_Fechar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Hoje        DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Tipos       NVARCHAR(400);
    DECLARE @TipoConta   VARCHAR(10);
    DECLARE @Ativa       BIT;
    DECLARE @NaLixeira   BIT;
    DECLARE @NomeConta   NVARCHAR(60);
    DECLARE @Ultimo      DATE;
    DECLARE @Sistema     DECIMAL(18,2);
    DECLARE @TemSaldo    BIT;
    DECLARE @Diferenca   DECIMAL(18,2) = 0;
    DECLARE @Entradas    DECIMAL(18,2) = 0;
    DECLARE @Saidas      DECIMAL(18,2) = 0;
    DECLARE @QtdMov      INT = 0;
    DECLARE @PodeAjuste  BIT;
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente    BIT = 0;
    DECLARE @IdLote      BIGINT;
    DECLARE @IdAjuste    BIGINT;
    DECLARE @Id          BIGINT;
    DECLARE @Hist        NVARCHAR(200);

    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Motivo      = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Observacao  = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @GerarAjuste = ISNULL(@GerarAjuste, 0);
        SET @Tipos       = N',' + REPLACE(UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_CAIXA_FECHAMENTO_TIPOS'), N'')), N' ', N'') + N',';
        SET @PodeAjuste  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CAIXA', 'AJUSTE_CAIXA');

        SELECT @TipoConta = c.TIPO, @Ativa = c.ATIVO, @NomeConta = c.DESCRICAO, @NaLixeira = CAST(CASE WHEN c.DT_EXCLUSAO IS NULL THEN 0 ELSE 1 END AS BIT)
        FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta;
        SELECT @Ultimo = MAX(f.DT_FECHAMENTO) FROM BANCO.Caixa_Fechamento f WHERE f.ID_CONTA = @IdConta AND f.SITUACAO = 'FECHADO';

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CAIXA', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para fechar o caixa.';
        IF @Recusa = N'' AND @TipoConta IS NULL
            SET @Recusa = N'Escolha a conta.';
        IF @Recusa = N'' AND CHARINDEX(N',' + @TipoConta + N',', @Tipos) = 0
            SET @Recusa = N'Esta conta não usa o fechamento de caixa (tipos no parâmetro FIN_CAIXA_FECHAMENTO_TIPOS).';
        IF @Recusa = N'' AND (@Ativa = 0 OR @NaLixeira = 1)
            SET @Recusa = N'A conta ' + @NomeConta + N' está desativada.';
        IF @Recusa = N'' AND @DtFechamento IS NULL
            SET @Recusa = N'Informe a data do fechamento.';
        IF @Recusa = N'' AND @DtFechamento > @Hoje
            SET @Recusa = N'Não dá para fechar o caixa de um dia que ainda não chegou.';
        IF @Recusa = N'' AND @Ultimo IS NOT NULL AND @DtFechamento <= @Ultimo
            SET @Recusa = N'O caixa da conta ' + @NomeConta + N' já está fechado até ' + CONVERT(NVARCHAR(10), @Ultimo, 103) + N'.';

        IF @Recusa = N''
        BEGIN
            SELECT @Sistema = s.SALDO, @TemSaldo = s.TEM_SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@IdConta, @DtFechamento) s;
            IF @TemSaldo = 0
                SET @Recusa = N'A data é anterior ao saldo inicial da conta: não há saldo oficial para fechar.';
        END;

        IF @Recusa = N'' AND @SomenteConferir = 0 AND @SaldoContado IS NULL
            SET @Recusa = N'Informe o saldo contado.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID,
                   CAST(ISNULL(@Sistema, 0) AS DECIMAL(18,2)) AS SALDO_SISTEMA, CAST(ISNULL(@SaldoContado, 0) AS DECIMAL(18,2)) AS SALDO_CONTADO,
                   CAST(0 AS DECIMAL(18,2)) AS DIFERENCA, ISNULL(CONVERT(VARCHAR(10), @Ultimo, 23), '') AS DT_ULTIMO_FECHAMENTO,
                   CAST(0 AS DECIMAL(18,2)) AS ENTRADAS, CAST(0 AS DECIMAL(18,2)) AS SAIDAS, 0 AS QTD_MOVIMENTOS, ISNULL(@PodeAjuste, CAST(0 AS BIT)) AS PODE_AJUSTE,
                   CAST(NULL AS BIGINT) AS ID_MOVIMENTO_AJUSTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        -- movimento desde o último fechamento (ou do saldo inicial)
        SELECT @Entradas = ISNULL(SUM(CASE WHEN m.VALOR > 0 THEN m.VALOR ELSE 0 END), 0),
               @Saidas   = ISNULL(SUM(CASE WHEN m.VALOR < 0 THEN -m.VALOR ELSE 0 END), 0),
               @QtdMov   = COUNT(*)
        FROM BANCO.Movimento m
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA
        WHERE m.ID_CONTA = @IdConta AND m.DT_MOVIMENTO <= @DtFechamento
          AND (@Ultimo IS NULL OR m.DT_MOVIMENTO > @Ultimo)
          AND (c.DT_SALDO_INICIAL IS NULL OR m.DT_MOVIMENTO >= c.DT_SALDO_INICIAL);

        SET @Diferenca = CAST(ISNULL(@SaldoContado, @Sistema) - @Sistema AS DECIMAL(18,2));
        IF @Diferenca = 0 SET @GerarAjuste = 0;

        ---------------------------------------------------------------------
        -- Regras
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';
        IF @Diferenca <> 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DIFERENCA_CAIXA', 'MOTIVO',
                    N'Diferença de ' + FORMAT(@Diferenca, 'N2', 'pt-BR') + N' entre o saldo contado (' + FORMAT(@SaldoContado, 'N2', 'pt-BR')
                    + N') e o do sistema (' + FORMAT(@Sistema, 'N2', 'pt-BR') + N'): informe o motivo.', 'saldoContado');

        IF @GerarAjuste = 1 AND @PodeAjuste = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('AJUSTE_SEM_PERMISSAO', 'BLOQUEIO', N'Você não tem permissão para ajustar a diferença do caixa: feche sem o ajuste ou peça a um administrador.', 'gerarAjuste');

        IF @GerarAjuste = 1 AND FIN.fn_FIN_Data_Recusa('BAIXA', @DtFechamento) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_AJUSTE', 'BLOQUEIO', REPLACE(FIN.fn_FIN_Data_Recusa('BAIXA', @DtFechamento), N'de pagamento', N'do ajuste'), 'dtFechamento');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5
            SET @Pendente = 1;

        IF @Recusa <> N'' OR @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @Recusa = N'' AND @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Recusa <> N'' THEN @Recusa
                             WHEN @Pendente = 1 THEN N'Informe o motivo da diferença para fechar o caixa.'
                             ELSE N'Prévia do fechamento.' END AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(NULL AS BIGINT) AS ID, @Sistema AS SALDO_SISTEMA, CAST(ISNULL(@SaldoContado, @Sistema) AS DECIMAL(18,2)) AS SALDO_CONTADO,
                   @Diferenca AS DIFERENCA, ISNULL(CONVERT(VARCHAR(10), @Ultimo, 23), '') AS DT_ULTIMO_FECHAMENTO,
                   CAST(@Entradas AS DECIMAL(18,2)) AS ENTRADAS, CAST(@Saidas AS DECIMAL(18,2)) AS SAIDAS, @QtdMov AS QTD_MOVIMENTOS, @PodeAjuste AS PODE_AJUSTE,
                   CAST(NULL AS BIGINT) AS ID_MOVIMENTO_AJUSTE, @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @Hist    = LEFT(N'Ajuste do fechamento de caixa de ' + CONVERT(NVARCHAR(10), @DtFechamento, 103) + N': ' + @Motivo, 200);

        BEGIN TRANSACTION;

        -- concorrência: outro fechamento da mesma conta no meio
        IF EXISTS (SELECT 1 FROM BANCO.Caixa_Fechamento f WITH (UPDLOCK, HOLDLOCK)
                   WHERE f.ID_CONTA = @IdConta AND f.SITUACAO = 'FECHADO' AND f.DT_FECHAMENTO >= @DtFechamento)
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'O caixa desta conta acabou de ser fechado por outra pessoa. Abra a tela de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(NULL AS BIGINT) AS ID, @Sistema AS SALDO_SISTEMA, @SaldoContado AS SALDO_CONTADO, @Diferenca AS DIFERENCA,
                   ISNULL(CONVERT(VARCHAR(10), @Ultimo, 23), '') AS DT_ULTIMO_FECHAMENTO, CAST(@Entradas AS DECIMAL(18,2)) AS ENTRADAS,
                   CAST(@Saidas AS DECIMAL(18,2)) AS SAIDAS, @QtdMov AS QTD_MOVIMENTOS, @PodeAjuste AS PODE_AJUSTE,
                   CAST(NULL AS BIGINT) AS ID_MOVIMENTO_AJUSTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'CAIXA_FECHAMENTO', @Descricao = @NomeConta,
             @TabelaReferencia = N'BANCO.Caixa_Fechamento', @IdReferencia = NULL, @IdLote = @IdLote OUTPUT;

        IF @GerarAjuste = 1
        BEGIN
            INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, SITUACAO, ID_LOTE, USUARIO_CRIACAO)
            VALUES (@IdConta, @DtFechamento, @Diferenca, 'AJUSTE', @Hist, 'ATIVO', @IdLote, @Usuario);
            SET @IdAjuste = SCOPE_IDENTITY();
        END;

        INSERT INTO BANCO.Caixa_Fechamento (ID_CONTA, DT_FECHAMENTO, SALDO_SISTEMA, SALDO_CONTADO, MOTIVO_DIFERENCA, ID_MOVIMENTO_AJUSTE, OBSERVACAO, SITUACAO, USUARIO_CRIACAO)
        VALUES (@IdConta, @DtFechamento, @Sistema, @SaldoContado, CASE WHEN @Diferenca <> 0 THEN @Motivo ELSE N'' END, @IdAjuste, @Observacao, 'FECHADO', @Usuario);
        SET @Id = SCOPE_IDENTITY();

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Caixa_Fechamento', @Id, r.CODIGO, r.NIVEL,
               LEFT(r.MENSAGEM + CASE WHEN @IdAjuste IS NOT NULL THEN N' Ajuste gravado.' ELSE N' Sem ajuste.' END, 400),
               @Motivo, @IdAjuste, @IdUsuario, @Usuario
        FROM #Regra r WHERE r.NIVEL = 'MOTIVO';

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = 1;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Caixa da conta ' + @NomeConta + N' fechado até ' + CONVERT(NVARCHAR(10), @DtFechamento, 103)
                    + CASE WHEN @IdAjuste IS NOT NULL THEN N', com ajuste de ' + FORMAT(@Diferenca, 'N2', 'pt-BR') ELSE N'' END + N'.' AS NVARCHAR(400)) AS MENSAGEM,
               @Id AS ID, @Sistema AS SALDO_SISTEMA, @SaldoContado AS SALDO_CONTADO, @Diferenca AS DIFERENCA,
               ISNULL(CONVERT(VARCHAR(10), @Ultimo, 23), '') AS DT_ULTIMO_FECHAMENTO, CAST(@Entradas AS DECIMAL(18,2)) AS ENTRADAS,
               CAST(@Saidas AS DECIMAL(18,2)) AS SAIDAS, @QtdMov AS QTD_MOVIMENTOS, @PodeAjuste AS PODE_AJUSTE,
               @IdAjuste AS ID_MOVIMENTO_AJUSTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível fechar o caixa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(0 AS DECIMAL(18,2)) AS SALDO_SISTEMA, CAST(0 AS DECIMAL(18,2)) AS SALDO_CONTADO,
               CAST(0 AS DECIMAL(18,2)) AS DIFERENCA, CAST('' AS VARCHAR(10)) AS DT_ULTIMO_FECHAMENTO, CAST(0 AS DECIMAL(18,2)) AS ENTRADAS,
               CAST(0 AS DECIMAL(18,2)) AS SAIDAS, 0 AS QTD_MOVIMENTOS, CAST(0 AS BIT) AS PODE_AJUSTE,
               CAST(NULL AS BIGINT) AS ID_MOVIMENTO_AJUSTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Aceitar_Altas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Aceitar_Altas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : "Aceitar todas as sugestões de alta confiança" da tela Bancos ›
                Conciliação (etapa 04i2b, sugestão aprovada em 30/11/2026).
                Par aceito: candidato de CONFIANCA ALTA (mesma data ou mesmo
                documento, BANCO.fn_BANCO_Conciliacao_Candidatos) e único
                entre os de alta confiança dos dois lados (a linha só tem
                esse movimento ALTA e o movimento só é ALTA dessa linha).
                @SomenteConferir = 1: devolve os pares em PARES (JSON), para a
                pessoa conferir. Ao gravar, @Pares ("linha:movimento" separados
                por vírgula) limita aos pares que a pessoa deixou marcados;
                vazio = todos. Cada par é conferido de novo na hora de
                gravar; o que deixou de valer fica de fora. Tudo-ou-nada.
                Uma conciliação por conta de cada vez (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_CONTA, QTD, PARES (JSON:
                idExtratoLinha, idMovimento, data, valor, historico,
                documento, dtMovimento, historicoMovimento, dias, docIgual).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Aceitar_Altas]
    @IdUsuario          INT,
    @IdConta            INT,
    @Pares              NVARCHAR(MAX)   = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Aceitar_Altas]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Qtd         INT = 0;
    DECLARE @Json        NVARCHAR(MAX) = N'[]';
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();

    CREATE TABLE #AA_Cand (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL,
                           PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
    CREATE TABLE #AA_Par  (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY, ID_MOVIMENTO BIGINT NOT NULL UNIQUE, DIAS INT NOT NULL, DOC_IGUAL BIT NOT NULL);
    CREATE TABLE #AA_Esc  (ID_EXTRATO_LINHA BIGINT NOT NULL, ID_MOVIMENTO BIGINT NOT NULL, PRIMARY KEY (ID_EXTRATO_LINHA, ID_MOVIMENTO));
    CREATE TABLE #AA_Feito (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL UNIQUE);

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c
                                            WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND c.ID_BANCO IS NOT NULL)
            SET @Mensagem = N'Conta não encontrada, desativada ou sem banco (caixa e permuta não têm extrato).';
        IF @Mensagem <> N''
            GOTO Fim;

        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        -- pares escolhidos pela pessoa ("linha:movimento")
        INSERT INTO #AA_Esc (ID_EXTRATO_LINHA, ID_MOVIMENTO)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LEFT(v.P, CHARINDEX(':', v.P) - 1)), TRY_CONVERT(BIGINT, SUBSTRING(v.P, CHARINDEX(':', v.P) + 1, 30))
        FROM (SELECT P = LTRIM(RTRIM(s.value)) FROM STRING_SPLIT(ISNULL(@Pares, N''), N',') s) v
        WHERE CHARINDEX(':', v.P) > 1
          AND TRY_CONVERT(BIGINT, LEFT(v.P, CHARINDEX(':', v.P) - 1)) IS NOT NULL
          AND TRY_CONVERT(BIGINT, SUBSTRING(v.P, CHARINDEX(':', v.P) + 1, 30)) IS NOT NULL;

        IF ISNULL(@SomenteConferir, 0) = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
                GOTO Fim;
            END;
        END;

        INSERT INTO #AA_Cand (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
        FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c
        WHERE c.CONFIANCA = 'ALTA';

        INSERT INTO #AA_Par (ID_EXTRATO_LINHA, ID_MOVIMENTO, DIAS, DOC_IGUAL)
        SELECT c.ID_EXTRATO_LINHA, c.ID_MOVIMENTO, c.DIAS, c.DOC_IGUAL
        FROM #AA_Cand c
        WHERE NOT EXISTS (SELECT 1 FROM #AA_Cand x WHERE x.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA AND x.ID_MOVIMENTO <> c.ID_MOVIMENTO)
          AND NOT EXISTS (SELECT 1 FROM #AA_Cand y WHERE y.ID_MOVIMENTO = c.ID_MOVIMENTO AND y.ID_EXTRATO_LINHA <> c.ID_EXTRATO_LINHA)
          AND (NOT EXISTS (SELECT 1 FROM #AA_Esc)
               OR EXISTS (SELECT 1 FROM #AA_Esc e WHERE e.ID_EXTRATO_LINHA = c.ID_EXTRATO_LINHA AND e.ID_MOVIMENTO = c.ID_MOVIMENTO));

        IF ISNULL(@SomenteConferir, 0) = 1
        BEGIN
            SET @Qtd  = (SELECT COUNT(*) FROM #AA_Par);
            SET @Json = ISNULL((SELECT p.ID_EXTRATO_LINHA AS idExtratoLinha, p.ID_MOVIMENTO AS idMovimento, l.DT_LANCAMENTO AS data, l.VALOR AS valor,
                                       l.HISTORICO AS historico, l.DOCUMENTO AS documento, m.DT_MOVIMENTO AS dtMovimento, m.HISTORICO AS historicoMovimento,
                                       p.DIAS AS dias, p.DOC_IGUAL AS docIgual
                                FROM #AA_Par p
                                INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA
                                INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = p.ID_MOVIMENTO
                                ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA
                                FOR JSON PATH), N'[]');
            SET @Sucesso  = 1;
            SET @Mensagem = CASE WHEN @Qtd = 0 THEN N'Nenhuma sugestão de alta confiança para aceitar.'
                                 ELSE CONVERT(NVARCHAR(10), @Qtd) + N' sugestões de alta confiança para conferir.' END;
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM #AA_Par)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Nenhuma sugestão de alta confiança para aceitar (pode ter sido conciliada por outra pessoa). Atualize a tela.';
            GOTO Fim;
        END;

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = p.ID_EXTRATO_LINHA, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        OUTPUT inserted.ID_MOVIMENTO, inserted.ID_EXTRATO_LINHA INTO #AA_Feito (ID_MOVIMENTO, ID_EXTRATO_LINHA)
        FROM BANCO.Movimento m
        INNER JOIN #AA_Par p ON p.ID_MOVIMENTO = m.ID_MOVIMENTO
        WHERE m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO';

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Sugestão de alta confiança aceita (valor igual'
                       + CASE WHEN p.DIAS = 0 THEN N', mesma data' ELSE N', ' + CONVERT(NVARCHAR(5), p.DIAS) + N' dia(s) de diferença' END
                       + CASE WHEN p.DOC_IGUAL = 1 THEN N', mesmo documento' ELSE N'' END + N').',
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        INNER JOIN #AA_Feito f ON f.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        INNER JOIN #AA_Par p ON p.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        WHERE l.SITUACAO = 'PENDENTE';

        IF @@ROWCOUNT <> (SELECT COUNT(*) FROM #AA_Feito)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Alguma linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @Qtd = (SELECT COUNT(*) FROM #AA_Feito);
        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CONVERT(NVARCHAR(10), @Qtd) + N' linhas conciliadas pelas sugestões de alta confiança.';

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdConta AS INT) AS ID_CONTA,
               CAST(@Qtd AS INT) AS QTD, CAST(@Json AS NVARCHAR(MAX)) AS PARES;
        DROP TABLE IF EXISTS #AA_Cand; DROP TABLE IF EXISTS #AA_Par; DROP TABLE IF EXISTS #AA_Esc; DROP TABLE IF EXISTS #AA_Feito;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #AA_Cand; DROP TABLE IF EXISTS #AA_Par; DROP TABLE IF EXISTS #AA_Esc; DROP TABLE IF EXISTS #AA_Feito;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível conciliar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdConta AS INT) AS ID_CONTA, CAST(0 AS INT) AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS PARES;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Confirmar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Confirmar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Conciliação manual de uma linha do extrato com um ou mais
                movimentos do sistema (etapa 04i2b, aprovado em 30/11/2026):
                ex.: um depósito do banco = vários cheques recebidos.
                @Movimentos: IDs separados por vírgula. Tudo-ou-nada.
                Regras (mesmo contrato da baixa: BLOQUEIO, AVISO;
                @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO); movimento
                            de outra conta (OUTRA_CONTA), estornado
                            (ESTORNADO), já conciliado (JA_CONCILIADO),
                            saldo inicial ou anterior ao saldo inicial da
                            conta (ANTES_SALDO_INICIAL); soma dos movimentos
                            diferente do valor da linha (SOMA_DIFERENTE);
                  AVISO     movimento com data além da tolerância
                            (DATA_DISTANTE, parâmetro
                            BANCO_CONCILIA_DIAS_TOLERANCIA).
                Avisos confirmados em SIS.Aviso_Confirmado (TABELA
                BANCO.Extrato_Linha). Uma conciliação por conta de cada vez
                (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), QTD_MOVIMENTOS,
                SOMA, VALOR_LINHA, PENDENTE, AVISOS (JSON: codigo, nivel,
                mensagem, idReferencia, campo).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Confirmar]
    @IdUsuario          INT,
    @IdExtratoLinha     BIGINT,
    @Movimentos         NVARCHAR(MAX)   = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Confirmar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente    BIT = 0;
    DECLARE @IdConta     INT;
    DECLARE @Situacao    VARCHAR(10);
    DECLARE @DtLinha     DATE;
    DECLARE @ValorLinha  DECIMAL(18,2);
    DECLARE @Soma        DECIMAL(18,2) = 0;
    DECLARE @Qtd         INT = 0;
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();

    CREATE TABLE #CM (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR
        FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';

        IF @Mensagem = N''
            INSERT INTO #CM (ID_MOVIMENTO)
            SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
            FROM STRING_SPLIT(ISNULL(@Movimentos, N''), N',') s
            WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) IS NOT NULL;
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM #CM)
            SET @Mensagem = N'Escolha pelo menos um movimento do sistema.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #CM c WHERE NOT EXISTS (SELECT 1 FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = c.ID_MOVIMENTO))
            SET @Mensagem = N'Movimento do sistema não encontrado.';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT @Qtd = COUNT(*), @Soma = ISNULL(SUM(m.VALOR), 0)
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO;

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'OUTRA_CONTA', 'BLOQUEIO', N'Há movimento de outra conta na escolha.', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.ID_CONTA <> @IdConta;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'ESTORNADO', 'BLOQUEIO', N'Há movimento estornado na escolha (' + m.HISTORICO + N').', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.SITUACAO <> 'ATIVO';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'JA_CONCILIADO', 'BLOQUEIO', N'Há movimento que já foi conciliado com outra linha do extrato (' + m.HISTORICO + N').', m.ID_MOVIMENTO
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO WHERE m.CONCILIADO = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
        SELECT TOP 1 'ANTES_SALDO_INICIAL', 'BLOQUEIO', N'Há movimento de saldo inicial ou anterior ao saldo inicial da conta (só histórico).', m.ID_MOVIMENTO
        FROM #CM c
        INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO
        INNER JOIN BANCO.Conta k ON k.ID_CONTA = m.ID_CONTA
        WHERE m.TIPO = 'SALDO_INICIAL' OR m.DT_MOVIMENTO < k.DT_SALDO_INICIAL;

        IF @Soma <> @ValorLinha
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('SOMA_DIFERENTE', 'BLOQUEIO', N'A soma dos movimentos escolhidos (' + FORMAT(@Soma, 'N2', 'pt-BR') + N') é diferente do valor da linha do extrato ('
                    + FORMAT(@ValorLinha, 'N2', 'pt-BR') + N'). Diferença: ' + FORMAT(@ValorLinha - @Soma, 'N2', 'pt-BR') + N'.');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
        SELECT TOP 1 'DATA_DISTANTE', 'AVISO',
               N'Há movimento com ' + CONVERT(NVARCHAR(10), MAX(ABS(DATEDIFF(DAY, @DtLinha, m.DT_MOVIMENTO))) OVER ()) + N' dias de diferença da data do extrato (tolerância: '
               + CONVERT(NVARCHAR(10), @Tolerancia) + N' dias). Confira se é o mesmo lançamento.'
        FROM #CM c INNER JOIN BANCO.Movimento m ON m.ID_MOVIMENTO = c.ID_MOVIMENTO
        WHERE ABS(DATEDIFF(DAY, @DtLinha, m.DT_MOVIMENTO)) > @Tolerancia;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                     AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de conciliar.' ELSE N'Pronto para conciliar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        UPDATE l
        SET l.SITUACAO = 'CONCILIADA',
            l.MOTIVO = N'Conciliada manualmente com ' + CONVERT(NVARCHAR(10), @Qtd) + CASE WHEN @Qtd = 1 THEN N' movimento.' ELSE N' movimentos.' END,
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        IF @@ROWCOUNT = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        INNER JOIN #CM c ON c.ID_MOVIMENTO = m.ID_MOVIMENTO
        WHERE m.CONCILIADO = 0 AND m.SITUACAO = 'ATIVO' AND m.ID_CONTA = @IdConta;

        IF @@ROWCOUNT <> @Qtd
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Algum movimento acabou de ser alterado por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Linha', @IdExtratoLinha, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r WHERE r.NIVEL = 'AVISO';

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Linha conciliada.';

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@Qtd AS INT) AS QTD_MOVIMENTOS, CAST(@Soma AS DECIMAL(18,2)) AS SOMA, CAST(@ValorLinha AS DECIMAL(18,2)) AS VALOR_LINHA,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #CM; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #CM; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível conciliar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(0 AS INT) AS QTD_MOVIMENTOS, CAST(NULL AS DECIMAL(18,2)) AS SOMA,
               CAST(NULL AS DECIMAL(18,2)) AS VALOR_LINHA, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Lancar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Lancar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Lança uma linha do extrato que não tem par no sistema (etapa
                04i4a, aprovado pelo Celso em 02/12/2026): tarifa, IOF, PIX
                avulso, rendimento. Numa só transação (tudo-ou-nada):
                  1) cria o lançamento a pagar (débito) ou a receber
                     (crédito), parcela única, emissão e vencimento na data
                     da linha, valor da linha (FIN.FIN_Lancamento_Gravar);
                  2) baixa a parcela na conta e na data da linha
                     (FIN.FIN_Baixa_Gravar), que gera o BANCO.Movimento;
                  3) concilia a linha com esse movimento.
                As regras do lançamento e da baixa são as das próprias
                procedures (nada repetido aqui): os avisos e o motivo valem
                para as duas (mesmos @AvisosConfirmados e @Motivo).
                Regras desta procedure:
                  BLOQUEIO  linha não pendente (LINHA_SITUACAO), anterior ao
                            saldo inicial (ANTES_SALDO_INICIAL);
                  AVISO     crédito com cara de liquidação de cobrança
                            (LIQUIDACAO_COBRANCA, parâmetro
                            BANCO_LIQUIDACAO_TEXTOS: o normal é "Procurar
                            outros movimentos", para não duplicar a receita);
                            centro de custo de outra empresa
                            (CONTA_OUTRA_EMPRESA, o mesmo código da baixa).
                @SomenteConferir = 1: prévia (regras daqui + prévia do
                lançamento); as regras da baixa aparecem na gravação: se ela
                pedir confirmação, nada fica gravado e a resposta volta
                PENDENTE com os avisos dela.
                Chama as procedures do FIN por INSERT ... EXEC (o resultado
                delas não vai para a API); tabelas temporárias com nomes
                próprios (#Lc*) para não cruzar com as delas. Por isso quem
                chama de dentro de outra rotina (ou de um teste) não pode
                usar INSERT ... EXEC nesta: usa @SemResultado = 1 e as
                saídas @SucessoSaida, @PendenteSaida, @MensagemSaida e
                @IdLancamentoSaida. Dentro de transação aberta por quem
                chama, desfaz só o que fez (SAVE TRANSACTION, regra 17).
                Permissão: ALTERAR em BANCO_CONCILIACAO (e as do FIN: INCLUIR
                e BAIXAR em Contas a pagar ou a receber).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (linha), ID_LANCAMENTO,
                ID_MOVIMENTO, PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4a).
    v1.1 (02/12/2026) - Etapa 04i4b: regras de classificação. Campos não
                        informados (parceiro, centro, conta do plano,
                        histórico, forma) vêm da regra que vale para a linha
                        (BANCO.fn_BANCO_Regra_Escolher; parceiro também do
                        padrão da conta). Ao gravar, @LembrarRegra = 1 aprende:
                        a regra usada sem mudança só soma um uso; com outra
                        classificação (ou sem regra), grava/atualiza a regra
                        IGUAL da conta para o texto-chave do histórico
                        (ORIGEM APRENDIDA). @LancarAutomatico (NULL = não
                        muda) marca a regra para lançar sozinha. O aviso
                        DUPLIC_VALOR do lançamento (mesmo parceiro e valor em
                        poucos dias) vale como confirmado: a linha do extrato
                        prova que houve as duas saídas (ex.: tarifas de saque).
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Lancar]
    @IdUsuario           INT,
    @IdExtratoLinha      BIGINT,
    @IdPessoa            INT             = NULL,
    @IdCentroCusto       INT             = NULL,
    @IdPlanoConta        INT             = NULL,
    @IdHistoricoPadrao   INT             = NULL,
    @Historico           NVARCHAR(200)   = NULL,
    @Documento           NVARCHAR(40)    = NULL,
    @Forma               VARCHAR(12)     = NULL,
    @Observacao          NVARCHAR(400)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @Motivo              NVARCHAR(400)   = NULL,
    @MarcarTipoParceiro  BIT             = 0,
    @LembrarRegra        BIT             = 1,
    @LancarAutomatico    BIT             = NULL,
    @SomenteConferir     BIT             = 0,
    @SemResultado        BIT             = 0,
    @SucessoSaida        BIT             = NULL OUTPUT,
    @PendenteSaida       BIT             = NULL OUTPUT,
    @MensagemSaida       NVARCHAR(400)   = NULL OUTPUT,
    @IdLancamentoSaida   BIGINT          = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Lancar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso      BIT           = 0;
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @IdConta      INT;
    DECLARE @IdEmpresaConta INT;
    DECLARE @Situacao     VARCHAR(10);
    DECLARE @DtLinha      DATE;
    DECLARE @ValorLinha   DECIMAL(18,2);
    DECLARE @Valor        DECIMAL(18,2);
    DECLARE @DtSaldoIni   DATE;
    DECLARE @Tipo         CHAR(1);
    DECLARE @FormaSug     VARCHAR(12);
    DECLARE @Liquidacao   BIT = 0;
    DECLARE @HistLinha    NVARCHAR(255);
    DECLARE @DocLinha     NVARCHAR(40);
    DECLARE @Parcelas     NVARCHAR(400);
    DECLARE @Itens        NVARCHAR(400);
    DECLARE @IdLancamento BIGINT;
    DECLARE @IdParcela    BIGINT;
    DECLARE @IdMovimento  BIGINT;
    DECLARE @Trava        INT;
    DECLARE @NomeTrava    NVARCHAR(255);
    DECLARE @Agora        DATETIME2(0) = SYSDATETIME();
    DECLARE @TranEntrada  INT = @@TRANCOUNT;
    DECLARE @PessoaConta  INT;
    DECLARE @RgId INT, @RgPessoa INT, @RgCentro INT, @RgPlano INT, @RgHist NVARCHAR(200), @RgForma VARCHAR(12), @RgCondicao VARCHAR(10);
    DECLARE @Chave        NVARCHAR(200);
    DECLARE @Sinal        CHAR(1);

    DROP TABLE IF EXISTS #LcRegra; DROP TABLE IF EXISTS #LcLanc; DROP TABLE IF EXISTS #LcBaixa;
    CREATE TABLE #LcRegra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                           MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));
    CREATE TABLE #LcLanc  (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);
    CREATE TABLE #LcBaixa (SUCESSO BIT NULL, MENSAGEM NVARCHAR(400) NULL, ID BIGINT NULL, ID_MOVIMENTO BIGINT NULL, ID_LOTE BIGINT NULL,
                           PENDENTE BIT NULL, AVISOS NVARCHAR(MAX) NULL);

    BEGIN TRY
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'') + N',DUPLIC_VALOR';
        SET @Motivo            = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Observacao        = LTRIM(RTRIM(ISNULL(@Observacao, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';

        SELECT @IdConta = l.ID_CONTA, @Situacao = l.SITUACAO, @DtLinha = l.DT_LANCAMENTO, @ValorLinha = l.VALOR,
               @HistLinha = l.HISTORICO, @DocLinha = LEFT(l.DOCUMENTO, 40),
               @IdEmpresaConta = c.ID_EMPRESA, @DtSaldoIni = c.DT_SALDO_INICIAL, @PessoaConta = c.ID_PESSOA_PADRAO,
               @Tipo = s.TIPO, @FormaSug = s.FORMA, @Liquidacao = s.LIQUIDACAO
        FROM BANCO.Extrato_Linha l
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha;
        IF @Mensagem = N'' AND @IdConta IS NULL
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem = N'' AND ISNULL(@ValorLinha, 0) = 0
            SET @Mensagem = N'Linha do extrato com valor zero: ignore-a em vez de lançar.';
        IF @Mensagem <> N''
            GOTO Fim;

        -- campos não informados vêm da regra (04i4b) e do padrão da conta
        SELECT @RgId = g.ID_REGRA, @RgPessoa = g.ID_PESSOA, @RgCentro = g.ID_CENTRO_CUSTO, @RgPlano = g.ID_PLANO_CONTA,
               @RgHist = NULLIF(g.HISTORICO, N''), @RgForma = NULLIF(g.FORMA, ''), @RgCondicao = g.CONDICAO
        FROM BANCO.fn_BANCO_Regra_Escolher(@IdExtratoLinha) g;
        SET @IdPessoa      = ISNULL(@IdPessoa, ISNULL(@RgPessoa, @PessoaConta));
        SET @IdCentroCusto = ISNULL(@IdCentroCusto, @RgCentro);
        SET @IdPlanoConta  = ISNULL(@IdPlanoConta, @RgPlano);
        SET @Historico     = ISNULL(@Historico, @RgHist);
        SET @Forma         = ISNULL(NULLIF(LTRIM(RTRIM(@Forma)), ''), @RgForma);
        SET @Chave         = BANCO.fn_BANCO_Texto_Chave(@HistLinha);
        SET @Sinal         = CASE @Tipo WHEN 'P' THEN 'D' ELSE 'C' END;

        SET @Valor     = ABS(@ValorLinha);
        SET @Historico = LEFT(ISNULL(NULLIF(LTRIM(RTRIM(@Historico)), N''), @HistLinha), 200);
        SET @Documento = LTRIM(RTRIM(ISNULL(@Documento, @DocLinha)));
        SET @Forma     = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(@Forma)), ''), @FormaSug));
        SET @Parcelas  = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), @DtLinha, 23) + N'","valor":' + CONVERT(NVARCHAR(30), @Valor) + N'}]';

        IF @Situacao <> 'PENDENTE'
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LINHA_SITUACAO', 'BLOQUEIO', N'Esta linha do extrato não está pendente (' + LOWER(@Situacao) + N').');
        IF @DtSaldoIni IS NOT NULL AND @DtLinha < @DtSaldoIni
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('ANTES_SALDO_INICIAL', 'BLOQUEIO', N'A linha é anterior ao saldo inicial da conta (só histórico): não pode ser lançada.');
        IF @Liquidacao = 1
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
            VALUES ('LIQUIDACAO_COBRANCA', 'AVISO', N'Esta linha parece liquidação de cobrança (o banco credita junto as parcelas recebidas no dia). '
                    + N'O normal é usar "Procurar outros movimentos" e marcar as baixas das parcelas; lançar aqui pode duplicar a receita.');
        INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT 'CONTA_OUTRA_EMPRESA', 'AVISO', N'O centro de custo é de outra empresa (' + ISNULL(e.NOME_FANTASIA, N'') + N') e a conta é de '
               + ISNULL(ec.NOME_FANTASIA, N'') + N'. Confira se é isso mesmo.', 'idCentroCusto'
        FROM CAD.Centro_Custo cc
        INNER JOIN CAD.Empresa e  ON e.ID_EMPRESA = cc.ID_EMPRESA
        INNER JOIN CAD.Empresa ec ON ec.ID_EMPRESA = @IdEmpresaConta
        WHERE cc.ID_CENTRO_CUSTO = @IdCentroCusto AND cc.ID_EMPRESA <> @IdEmpresaConta;

        IF NOT EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            -- prévia do lançamento (as regras dele)
            SET @EtapaAtual = 'Prévia do lançamento';
            INSERT INTO #LcLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
            EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @Tipo, @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
                 @IdPlanoConta = @IdPlanoConta, @IdHistoricoPadrao = @IdHistoricoPadrao, @Documento = @Documento,
                 @DtEmissao = @DtLinha, @DtCompetencia = @DtLinha, @Historico = @Historico, @Observacao = @Observacao,
                 @ValorTotal = @Valor, @Parcelas = @Parcelas, @AvisosConfirmados = @AvisosConfirmados,
                 @MotivoRetroativo = @Motivo, @MarcarTipoParceiro = @MarcarTipoParceiro, @SomenteConferir = 1;

            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, ISNULL(j.campo, '')
            FROM #LcLanc x
            CROSS APPLY OPENJSON(ISNULL(x.AVISOS, N'[]')) WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem',
                                                              idReferencia BIGINT '$.idReferencia', campo VARCHAR(40) '$.campo') j
            WHERE NOT EXISTS (SELECT 1 FROM #LcRegra r WHERE r.CODIGO = j.codigo);

            -- recusa sem aviso (campo obrigatório etc.)
            IF EXISTS (SELECT 1 FROM #LcLanc x WHERE x.SUCESSO = 0 AND x.PENDENTE = 0)
               AND NOT EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'BLOQUEIO')
                INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM)
                SELECT TOP 1 'LANCAMENTO', 'BLOQUEIO', ISNULL(x.MENSAGEM, N'O lançamento foi recusado.') FROM #LcLanc x;
        END;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #LcRegra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #LcRegra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF (EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM #LcRegra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 0 THEN N'Pronto para lançar.'
                                 WHEN EXISTS (SELECT 1 FROM #LcRegra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5
                                      THEN N'Data fora da trava de datas: informe o motivo para gravar.'
                                 ELSE N'Confira os avisos antes de lançar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);
        DELETE FROM #LcLanc;

        IF @TranEntrada = 0 BEGIN TRANSACTION; ELSE SAVE TRANSACTION LcLancar;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WITH (UPDLOCK, HOLDLOCK) WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE')
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SET @Mensagem = N'Esta linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Gravação do lançamento';
        INSERT INTO #LcLanc (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
        EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @Tipo, @IdCentroCusto = @IdCentroCusto, @IdPessoa = @IdPessoa,
             @IdPlanoConta = @IdPlanoConta, @IdHistoricoPadrao = @IdHistoricoPadrao, @Documento = @Documento,
             @DtEmissao = @DtLinha, @DtCompetencia = @DtLinha, @Historico = @Historico, @Observacao = @Observacao,
             @ValorTotal = @Valor, @Parcelas = @Parcelas, @AvisosConfirmados = @AvisosConfirmados,
             @MotivoRetroativo = @Motivo, @MarcarTipoParceiro = @MarcarTipoParceiro, @SomenteConferir = 0;

        SELECT TOP 1 @IdLancamento = x.ID FROM #LcLanc x WHERE x.SUCESSO = 1;
        IF @IdLancamento IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'O lançamento foi recusado.'), @Pendente = ISNULL(x.PENDENTE, 0),
                         @Avisos = ISNULL(NULLIF(x.AVISOS, N'[]'), @Avisos)
            FROM #LcLanc x;
            GOTO Fim;
        END;

        SELECT @IdParcela = p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento;
        SET @Itens = N'[{"idParcela":' + CONVERT(NVARCHAR(20), @IdParcela) + N',"principal":' + CONVERT(NVARCHAR(30), @Valor) + N'}]';

        SET @EtapaAtual = 'Gravação da baixa';
        INSERT INTO #LcBaixa (SUCESSO, MENSAGEM, ID, ID_MOVIMENTO, ID_LOTE, PENDENTE, AVISOS)
        EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @IdUsuario, @DtPagamento = @DtLinha, @IdConta = @IdConta, @Forma = @Forma,
             @Itens = @Itens, @Documento = @Documento, @Observacao = N'Lançado pela conciliação do extrato.',
             @AvisosConfirmados = @AvisosConfirmados, @Motivo = @Motivo, @SomenteConferir = 0;

        SELECT TOP 1 @IdMovimento = x.ID_MOVIMENTO FROM #LcBaixa x WHERE x.SUCESSO = 1;
        IF @IdMovimento IS NULL
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SELECT TOP 1 @Mensagem = ISNULL(x.MENSAGEM, N'A baixa foi recusada.'), @Pendente = ISNULL(x.PENDENTE, 0)
            FROM #LcBaixa x;
            -- junta os avisos da baixa aos daqui, para a tela pedir a confirmação de todos
            INSERT INTO #LcRegra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT j.codigo, j.nivel, j.mensagem, j.idReferencia, ISNULL(j.campo, '')
            FROM #LcBaixa x
            CROSS APPLY OPENJSON(ISNULL(x.AVISOS, N'[]')) WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem',
                                                              idReferencia BIGINT '$.idReferencia', campo VARCHAR(40) '$.campo') j
            WHERE NOT EXISTS (SELECT 1 FROM #LcRegra r WHERE r.CODIGO = j.codigo);
            SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                                  FROM #LcRegra r
                                  ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                                  FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
            SET @IdLancamento = NULL;
            GOTO Fim;
        END;

        SET @EtapaAtual = 'Conciliação';
        UPDATE l
        SET l.SITUACAO = 'CONCILIADA', l.MOTIVO = N'Lançada pela conciliação (lançamento ' + CONVERT(NVARCHAR(20), @IdLancamento) + N').',
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha AND l.SITUACAO = 'PENDENTE';

        UPDATE m
        SET m.CONCILIADO = 1, m.ID_EXTRATO_LINHA = @IdExtratoLinha, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m
        WHERE m.ID_MOVIMENTO = @IdMovimento AND m.CONCILIADO = 0;

        IF @@ROWCOUNT <> 1 OR (SELECT m.VALOR FROM BANCO.Movimento m WHERE m.ID_MOVIMENTO = @IdMovimento) <> @ValorLinha
        BEGIN
            IF @TranEntrada = 0 ROLLBACK TRANSACTION; ELSE ROLLBACK TRANSACTION LcLancar;
            SET @Mensagem = N'O movimento gerado não bate com a linha do extrato. Nada foi gravado.';
            SET @IdLancamento = NULL;
            GOTO Fim;
        END;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Linha', @IdExtratoLinha, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #LcRegra r WHERE r.CODIGO IN ('LIQUIDACAO_COBRANCA');

        -- regra de classificação (04i4b)
        SET @EtapaAtual = 'Regra';
        IF @RgId IS NOT NULL AND ISNULL(@RgPessoa, -1) = ISNULL(@IdPessoa, -1) AND @RgCentro = @IdCentroCusto AND @RgPlano = @IdPlanoConta
            UPDATE r
               SET r.QTD_USOS = r.QTD_USOS + 1, r.DT_ULTIMO_USO = @Agora,
                   r.LANCAR_AUTOMATICO = CASE WHEN @LembrarRegra = 1 THEN ISNULL(@LancarAutomatico, r.LANCAR_AUTOMATICO) ELSE r.LANCAR_AUTOMATICO END
            FROM BANCO.Regra_Classificacao r WHERE r.ID_REGRA = @RgId;
        ELSE IF @LembrarRegra = 1 AND @Chave <> N''
        BEGIN
            UPDATE r
               SET r.ID_PESSOA = @IdPessoa, r.ID_CENTRO_CUSTO = @IdCentroCusto, r.ID_PLANO_CONTA = @IdPlanoConta,
                   r.HISTORICO = CASE WHEN @Historico = LEFT(@HistLinha, 200) THEN N'' ELSE @Historico END,
                   r.FORMA = CASE WHEN @Forma = @FormaSug THEN '' ELSE @Forma END,
                   r.LANCAR_AUTOMATICO = ISNULL(@LancarAutomatico, r.LANCAR_AUTOMATICO), r.ORIGEM = 'APRENDIDA', r.ATIVO = 1,
                   r.QTD_USOS = r.QTD_USOS + 1, r.DT_ULTIMO_USO = @Agora, r.DT_ALTERACAO = @Agora, r.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Regra_Classificacao r
            WHERE r.DT_EXCLUSAO IS NULL AND r.ID_CONTA = @IdConta AND r.SINAL = @Sinal AND r.CONDICAO = 'IGUAL' AND r.TEXTO = @Chave;

            IF @@ROWCOUNT = 0
                INSERT INTO BANCO.Regra_Classificacao (ID_CONTA, SINAL, CONDICAO, TEXTO, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, HISTORICO, FORMA,
                                                       LANCAR_AUTOMATICO, ORIGEM, QTD_USOS, DT_ULTIMO_USO, USUARIO_CRIACAO)
                VALUES (@IdConta, @Sinal, 'IGUAL', @Chave, @IdPessoa, @IdCentroCusto, @IdPlanoConta,
                        CASE WHEN @Historico = LEFT(@HistLinha, 200) THEN N'' ELSE @Historico END,
                        CASE WHEN @Forma = @FormaSug THEN '' ELSE @Forma END,
                        ISNULL(@LancarAutomatico, 0), 'APRENDIDA', 1, @Agora, @Usuario);
        END;

        IF @TranEntrada = 0 COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Linha lançada e conciliada.';

Fim:
        SELECT @SucessoSaida = @Sucesso, @PendenteSaida = @Pendente, @MensagemSaida = @Mensagem, @IdLancamentoSaida = @IdLancamento;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@IdExtratoLinha AS BIGINT) AS ID,
               CAST(@IdLancamento AS BIGINT) AS ID_LANCAMENTO, CAST(@IdMovimento AS BIGINT) AS ID_MOVIMENTO,
               @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #LcRegra; DROP TABLE IF EXISTS #LcLanc; DROP TABLE IF EXISTS #LcBaixa;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SELECT @SucessoSaida = 0, @PendenteSaida = 0, @MensagemSaida = N'Não foi possível lançar a linha. O erro foi registrado para análise.', @IdLancamentoSaida = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #LcRegra; DROP TABLE IF EXISTS #LcLanc; DROP TABLE IF EXISTS #LcBaixa;
        END;

        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar a linha. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(@IdExtratoLinha AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_LANCAMENTO, CAST(NULL AS BIGINT) AS ID_MOVIMENTO,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Regras_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Lança de uma vez as linhas pendentes do extrato que têm regra
                de classificação (etapa 04i4b, aprovado em 02/12/2026), cada
                uma pela BANCO_Conciliacao_Lancar (mesmas regras do lançamento
                e da baixa; cada linha é tudo-ou-nada: as outras seguem).
                Dois usos:
                  - "Lançar as selecionadas" (@Linhas = IDs separados por
                    vírgula; NULL = todas as pendentes da conta com regra);
                  - lançamento automático depois da importação
                    (@SoAutomaticas = 1): só com o parâmetro
                    BANCO_REGRA_LANCAR_AUTOMATICO = S e só regras marcadas
                    "lançar sozinho"; ficam de fora as linhas com par possível
                    no sistema e as que parecem liquidação de cobrança.
                Linha com aviso ou motivo a confirmar não é lançada em lote
                (fica PENDENTE para lançar uma a uma, com a confirmação).
                @SomenteConferir = 1: prévia de cada linha, nada gravado.
                Laço por linha (exceção à regra 6: cada linha passa por todas
                as regras do FIN; volume pequeno, dezenas por mês).
                Quem chama de dentro de outra rotina ou de um teste usa
                @SemResultado = 1 e as saídas (a Lancar usa INSERT ... EXEC).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD (linhas com regra),
                QTD_OK (lançadas, ou prontas na prévia), QTD_PENDENTES,
                QTD_RECUSADAS, LINHAS (JSON: idLinha, data, valor, historico,
                idRegra, regra, resultado OK/PENDENTE/RECUSADA, mensagem,
                idLancamento).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
  Homologação (LOCAL): ver sql/testes/BANCO/04i4_Homologacao_Lancar_Regras.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Regras_Aplicar]
    @IdUsuario         INT,
    @IdConta           INT,
    @Linhas            NVARCHAR(MAX)  = NULL,
    @SoAutomaticas     BIT            = 0,
    @SomenteConferir   BIT            = 1,
    @SemResultado      BIT            = 0,
    @QtdSaida          INT            = NULL OUTPUT,
    @QtdOkSaida        INT            = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Regras_Aplicar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Tolerancia  INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_CONCILIA_DIAS_TOLERANCIA'), 3);
    DECLARE @Ordem       INT = 0;
    DECLARE @IdLinha     BIGINT;
    DECLARE @Suc BIT, @Pen BIT, @Msg NVARCHAR(400), @IdLanc BIGINT;
    DECLARE @Qtd INT = 0, @QtdOk INT = 0, @QtdPen INT = 0, @QtdRec INT = 0;

    DROP TABLE IF EXISTS #RaLinha;
    CREATE TABLE #RaLinha (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_EXTRATO_LINHA BIGINT NOT NULL, ID_REGRA INT NOT NULL,
                           RESULTADO VARCHAR(10) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), ID_LANCAMENTO BIGINT NULL);

    BEGIN TRY
        IF @Tolerancia < 0 SET @Tolerancia = 0;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta)
            SET @Mensagem = N'Conta não encontrada.';
        IF @Mensagem = N'' AND @SoAutomaticas = 1 AND ISNULL(SIS.fn_SIS_Parametro('BANCO_REGRA_LANCAR_AUTOMATICO'), N'N') <> N'S'
        BEGIN
            SET @Sucesso = 1;
            SET @Mensagem = N'Lançamento automático pelas regras desligado (parâmetro BANCO_REGRA_LANCAR_AUTOMATICO).';
        END;
        IF @Mensagem <> N''
            GOTO Fim;

        INSERT INTO #RaLinha (ID_EXTRATO_LINHA, ID_REGRA)
        SELECT l.ID_EXTRATO_LINHA, g.ID_REGRA
        FROM BANCO.Extrato_Linha l
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA
        CROSS APPLY BANCO.fn_BANCO_Regra_Escolher(l.ID_EXTRATO_LINHA) g
        CROSS APPLY BANCO.fn_BANCO_Linha_Sugestao(l.ID_EXTRATO_LINHA) s
        WHERE l.ID_CONTA = @IdConta AND l.SITUACAO = 'PENDENTE'
          AND (c.DT_SALDO_INICIAL IS NULL OR l.DT_LANCAMENTO >= c.DT_SALDO_INICIAL)
          AND (@Linhas IS NULL OR l.ID_EXTRATO_LINHA IN (SELECT TRY_CONVERT(BIGINT, LTRIM(RTRIM(x.value))) FROM STRING_SPLIT(@Linhas, N',') x))
          AND (@SoAutomaticas = 0
               OR (g.LANCAR_AUTOMATICO = 1 AND s.LIQUIDACAO = 0
                   AND NOT EXISTS (SELECT 1 FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) k WHERE k.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)))
        ORDER BY l.DT_LANCAMENTO, l.ID_EXTRATO_LINHA;
        SET @Qtd = @@ROWCOUNT;

        SET @EtapaAtual = CASE WHEN @SomenteConferir = 1 THEN 'Prévia' ELSE 'Lançamento' END;
        WHILE 1 = 1
        BEGIN
            SELECT TOP 1 @Ordem = r.ORDEM, @IdLinha = r.ID_EXTRATO_LINHA FROM #RaLinha r WHERE r.ORDEM > @Ordem ORDER BY r.ORDEM;
            IF @@ROWCOUNT = 0 BREAK;
            SELECT @Suc = NULL, @Pen = NULL, @Msg = NULL, @IdLanc = NULL;
            EXEC BANCO.BANCO_Conciliacao_Lancar @IdUsuario = @IdUsuario, @IdExtratoLinha = @IdLinha, @LembrarRegra = 1,
                 @SomenteConferir = @SomenteConferir, @SemResultado = 1,
                 @SucessoSaida = @Suc OUTPUT, @PendenteSaida = @Pen OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdLancamentoSaida = @IdLanc OUTPUT;
            UPDATE #RaLinha
               SET RESULTADO = CASE WHEN ISNULL(@Pen, 0) = 1 THEN 'PENDENTE' WHEN ISNULL(@Suc, 0) = 1 THEN 'OK' ELSE 'RECUSADA' END,
                   MENSAGEM = ISNULL(@Msg, N''), ID_LANCAMENTO = @IdLanc
            WHERE ORDEM = @Ordem;
        END;

        SELECT @QtdOk = SUM(CASE WHEN RESULTADO = 'OK' THEN 1 ELSE 0 END), @QtdPen = SUM(CASE WHEN RESULTADO = 'PENDENTE' THEN 1 ELSE 0 END),
               @QtdRec = SUM(CASE WHEN RESULTADO = 'RECUSADA' THEN 1 ELSE 0 END)
        FROM #RaLinha;
        SELECT @QtdOk = ISNULL(@QtdOk, 0), @QtdPen = ISNULL(@QtdPen, 0), @QtdRec = ISNULL(@QtdRec, 0);

        SET @Sucesso  = 1;
        SET @Mensagem = CASE WHEN @Qtd = 0 THEN N'Nenhuma linha pendente com regra para lançar.'
                             WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) prontas para lançar.'
                             ELSE CONVERT(NVARCHAR(10), @QtdOk) + N' de ' + CONVERT(NVARCHAR(10), @Qtd) + N' linha(s) lançadas e conciliadas.' END
                        + CASE WHEN @QtdPen > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdPen) + N' pedem confirmação: lance uma a uma.' ELSE N'' END
                        + CASE WHEN @QtdRec > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdRec) + N' recusadas (veja o motivo).' ELSE N'' END;

Fim:
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, @QtdOk AS QTD_OK, @QtdPen AS QTD_PENDENTES,
               @QtdRec AS QTD_RECUSADAS,
               CAST(ISNULL((SELECT r.ID_EXTRATO_LINHA AS idLinha, CONVERT(VARCHAR(10), l.DT_LANCAMENTO, 23) AS data, l.VALOR AS valor,
                                   l.HISTORICO AS historico, r.ID_REGRA AS idRegra,
                                   ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) + N' · ', N'') + pc.DESCRICAO + N' · ' + cc.DESCRICAO AS regra,
                                   r.RESULTADO AS resultado, r.MENSAGEM AS mensagem, r.ID_LANCAMENTO AS idLancamento
                            FROM #RaLinha r
                            INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = r.ID_EXTRATO_LINHA
                            INNER JOIN BANCO.Regra_Classificacao g ON g.ID_REGRA = r.ID_REGRA
                            LEFT  JOIN CAD.Pessoa pe ON pe.ID_PESSOA = g.ID_PESSOA
                            INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = g.ID_PLANO_CONTA
                            INNER JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = g.ID_CENTRO_CUSTO
                            ORDER BY r.ORDEM
                            FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS LINHAS;

        DROP TABLE IF EXISTS #RaLinha;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #RaLinha;
        END;
        SELECT @QtdSaida = @Qtd, @QtdOkSaida = @QtdOk;
        IF @SemResultado = 0
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível lançar pelas regras. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD, @QtdOk AS QTD_OK, 0 AS QTD_PENDENTES, 0 AS QTD_RECUSADAS, CAST(N'[]' AS NVARCHAR(MAX)) AS LINHAS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Conciliacao_Situacao_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Conciliacao_Situacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Muda a situação de uma ou mais linhas do extrato da mesma conta
                (etapa 04i2b, aprovado em 30/11/2026). Tudo-ou-nada: se uma
                linha não puder, nenhuma muda.
                @Acao:
                  DESFAZER  CONCILIADA › PENDENTE; os movimentos ligados ficam
                            livres (CONCILIADO 0, sem linha); motivo
                            obrigatório. Depois disso o movimento pode ser
                            estornado ou alterado.
                  IGNORAR   PENDENTE › IGNORADA; motivo obrigatório (também
                            a devolução do banco em par: as duas linhas
                            juntas, fn_BANCO_Conciliacao_Devolucoes).
                  REABRIR   IGNORADA › PENDENTE ("voltar a pendente"); motivo
                            opcional; linha anterior ao saldo inicial da conta
                            não volta (é só histórico).
                @Linhas: IDs separados por vírgula. O motivo fica em MOTIVO,
                com quem e quando (DT_SITUACAO, USUARIO_SITUACAO); a mudança
                dos movimentos fica na auditoria do BANCO.Movimento.
                Uma conciliação por conta de cada vez (sp_getapplock).
                Permissão: ALTERAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_LINHAS,
                QTD_MOVIMENTOS (liberados no DESFAZER).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Conciliacao_Situacao_Gravar]
    @IdUsuario  INT,
    @Acao       VARCHAR(10),
    @Linhas     NVARCHAR(MAX)  = NULL,
    @Motivo     NVARCHAR(300)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[BANCO].[BANCO_Conciliacao_Situacao_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso     BIT           = 0;
    DECLARE @Mensagem    NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @De          VARCHAR(10);
    DECLARE @Para        VARCHAR(10);
    DECLARE @Qtd         INT = 0;
    DECLARE @QtdMov      INT = 0;
    DECLARE @IdConta     INT;
    DECLARE @Trava       INT;
    DECLARE @NomeTrava   NVARCHAR(255);
    DECLARE @Agora       DATETIME2(0) = SYSDATETIME();
    DECLARE @Texto       NVARCHAR(400);

    CREATE TABLE #SL (ID_EXTRATO_LINHA BIGINT NOT NULL PRIMARY KEY);

    BEGIN TRY
        SET @Acao   = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SELECT @De = CASE @Acao WHEN 'DESFAZER' THEN 'CONCILIADA' WHEN 'IGNORAR' THEN 'PENDENTE' WHEN 'REABRIR' THEN 'IGNORADA' END,
               @Para = CASE @Acao WHEN 'DESFAZER' THEN 'PENDENTE' WHEN 'IGNORAR' THEN 'IGNORADA' WHEN 'REABRIR' THEN 'PENDENTE' END;

        INSERT INTO #SL (ID_EXTRATO_LINHA)
        SELECT DISTINCT TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value)))
        FROM STRING_SPLIT(ISNULL(@Linhas, N''), N',') s
        WHERE TRY_CONVERT(BIGINT, LTRIM(RTRIM(s.value))) IS NOT NULL;
        SET @Qtd = (SELECT COUNT(*) FROM #SL);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'ALTERAR') = 0
            SET @Mensagem = N'Você não tem permissão para conciliar extratos.';
        IF @Mensagem = N'' AND @De IS NULL
            SET @Mensagem = N'Ação inválida.';
        IF @Mensagem = N'' AND @Qtd = 0
            SET @Mensagem = N'Escolha pelo menos uma linha do extrato.';
        IF @Mensagem = N'' AND @Acao IN ('DESFAZER', 'IGNORAR') AND LEN(@Motivo) < 3
            SET @Mensagem = N'Informe o motivo.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #SL s WHERE NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha l WHERE l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA))
            SET @Mensagem = N'Linha do extrato não encontrada.';
        IF @Mensagem = N'' AND (SELECT COUNT(DISTINCT l.ID_CONTA) FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA) > 1
            SET @Mensagem = N'Escolha linhas de uma conta só.';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA WHERE l.SITUACAO <> @De)
            SET @Mensagem = CASE @Acao WHEN 'DESFAZER' THEN N'Só linhas conciliadas podem ter a conciliação desfeita.'
                                       WHEN 'IGNORAR'  THEN N'Só linhas pendentes podem ser ignoradas.'
                                       ELSE N'Só linhas ignoradas podem voltar a pendente.' END;
        IF @Mensagem = N'' AND @Acao = 'REABRIR'
           AND EXISTS (SELECT 1 FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA
                       INNER JOIN BANCO.Conta c ON c.ID_CONTA = l.ID_CONTA WHERE l.DT_LANCAMENTO < c.DT_SALDO_INICIAL)
            SET @Mensagem = N'Linha anterior ao saldo inicial da conta não volta a pendente (é só histórico).';
        IF @Mensagem <> N''
            GOTO Fim;

        SELECT TOP 1 @IdConta = l.ID_CONTA FROM #SL s INNER JOIN BANCO.Extrato_Linha l ON l.ID_EXTRATO_LINHA = s.ID_EXTRATO_LINHA;
        SET @Texto = CASE @Acao WHEN 'DESFAZER' THEN N'Conciliação desfeita: ' + @Motivo
                                WHEN 'IGNORAR'  THEN @Motivo
                                ELSE N'Voltou a pendente' + CASE WHEN @Motivo <> N'' THEN N': ' + @Motivo ELSE N'.' END END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario   = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdConta);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF @Acao = 'DESFAZER'
        BEGIN
            UPDATE m
            SET m.CONCILIADO = 0, m.ID_EXTRATO_LINHA = NULL, m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            FROM BANCO.Movimento m
            INNER JOIN #SL s ON s.ID_EXTRATO_LINHA = m.ID_EXTRATO_LINHA;
            SET @QtdMov = @@ROWCOUNT;
        END;

        UPDATE l
        SET l.SITUACAO = @Para, l.MOTIVO = LEFT(@Texto, 400),
            l.DT_SITUACAO = @Agora, l.USUARIO_SITUACAO = @Usuario, l.DT_ALTERACAO = @Agora, l.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Extrato_Linha l
        INNER JOIN #SL s ON s.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA
        WHERE l.SITUACAO = @De;

        IF @@ROWCOUNT <> @Qtd
        BEGIN
            ROLLBACK TRANSACTION;
            SET @QtdMov   = 0;
            SET @Mensagem = N'Alguma linha acabou de ser alterada por outra pessoa. Atualize a tela.';
            GOTO Fim;
        END;

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = CASE @Acao WHEN 'DESFAZER' THEN N'Conciliação desfeita.' WHEN 'IGNORAR' THEN N'Linha(s) ignorada(s).' ELSE N'Linha(s) de volta a pendente.' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@Qtd AS INT) AS QTD_LINHAS, CAST(@QtdMov AS INT) AS QTD_MOVIMENTOS;
        DROP TABLE IF EXISTS #SL;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #SL;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS INT) AS QTD_LINHAS, CAST(0 AS INT) AS QTD_MOVIMENTOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Extrato_Importar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Extrato_Importar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Importa um extrato OFX já lido pelo programa (etapa 04i1,
                desenho aprovado em 30/11/2026). O programa lê o arquivo,
                calcula o hash SHA-256 e manda o cabeçalho e as linhas em
                JSON: [{fitid, data, valor, tipo, documento, historico}].
                Grava BANCO.Extrato_Arquivo e as linhas novas em
                BANCO.Extrato_Linha (situação PENDENTE). Tudo-ou-nada.
                Conta: pela BANCO.fn_BANCO_Conta_Identificar (banco/agência/
                conta de dentro do arquivo); @IdConta = conta escolhida pelo
                usuário quando o sistema não achou ou achou mais de uma.
                FITID: vazio vira "SEM_ID-aaaammdd-valor"; repetido dentro
                do mesmo arquivo ganha "#2", "#3"... (cada linha do arquivo
                é um lançamento do banco); já importado por outro arquivo da
                mesma conta (períodos que se cruzam) é pulado.
                Regras (mesmo contrato da baixa: BLOQUEIO, AVISO;
                @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  arquivo já importado (hash); conta não achada ou
                            achada mais de uma (CONTAS traz as candidatas);
                            conta inativa, na lixeira ou sem banco; todas as
                            linhas já importadas;
                  AVISO     linhas já importadas puladas (LINHAS_REPETIDAS);
                            linhas antes do saldo inicial da conta, que
                            entram IGNORADAS (ANTES_SALDO_INICIAL); conta
                            marcada para não conciliar (CONTA_NAO_CONCILIA);
                            conta escolhida diferente da do arquivo
                            (CONTA_DIFERENTE).
                Saldo: devolve o saldo do banco (LEDGERBAL) e o do sistema na
                mesma data (BANCO.fn_BANCO_Conta_Saldo), só para conferência
                (diferença antes de conciliar é normal).
                Avisos confirmados em SIS.Aviso_Confirmado (TABELA
                BANCO.Extrato_Arquivo).
                Permissão: IMPORTAR em BANCO_CONCILIACAO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, ID_CONTA,
                CONTA_DESCRICAO, QTD_LINHAS, QTD_NOVAS, QTD_REPETIDAS,
                QTD_ANTES_SALDO, SALDO_BANCO, DT_SALDO, SALDO_SISTEMA,
                PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia, campo), CONTAS (JSON: idConta, descricao),
                QTD_CONCILIADAS, QTD_SUGESTOES, QTD_SEM_PAR.
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i1).
    v1.1 (30/11/2026) - Etapa 04i2a: com BANCO_CONCILIA_AUTOMATICA = S, as
                        linhas novas passam pela conciliação automática na
                        mesma transação (BANCO_Conciliacao_Auto_Aplicar:
                        só o par único dos dois lados); trava por conta
                        (sp_getapplock); devolve também QTD_CONCILIADAS,
                        QTD_SUGESTOES e QTD_SEM_PAR.
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL): ver sql/testes/BANCO/04i1_Homologacao_Importar_OFX.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Extrato_Importar]
    @IdUsuario          INT,
    @NomeArquivo        NVARCHAR(260)   = NULL,
    @Hash               VARCHAR(64)     = NULL,
    @Origem             VARCHAR(10)     = 'ENVIO',
    @BancoOfx           VARCHAR(10)     = NULL,
    @AgenciaOfx         VARCHAR(20)     = NULL,
    @ContaOfx           VARCHAR(30)     = NULL,
    @DtInicio           DATE            = NULL,
    @DtFim              DATE            = NULL,
    @SaldoFinal         DECIMAL(18,2)   = NULL,
    @DtSaldoFinal       DATE            = NULL,
    @Linhas             NVARCHAR(MAX)   = NULL,
    @IdConta            INT             = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc      NVARCHAR(128) = N'[BANCO].[BANCO_Extrato_Importar]';
    DECLARE @EtapaAtual    VARCHAR(100)  = 'Validação';
    DECLARE @Sucesso       BIT           = 0;
    DECLARE @Mensagem      NVARCHAR(400) = N'';
    DECLARE @Usuario       NVARCHAR(100);
    DECLARE @Avisos        NVARCHAR(MAX) = N'[]';
    DECLARE @Contas        NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente      BIT = 0;
    DECLARE @Id            BIGINT;
    DECLARE @IdContaUsada  INT;
    DECLARE @Descricao     NVARCHAR(60)  = N'';
    DECLARE @Concilia      BIT;
    DECLARE @DtSaldoIni    DATE;
    DECLARE @TemBanco      BIT;
    DECLARE @Ativa         BIT;
    DECLARE @QtdLinhas     INT = 0;
    DECLARE @QtdNovas      INT = 0;
    DECLARE @QtdRepetidas  INT = 0;
    DECLARE @QtdAntes      INT = 0;
    DECLARE @SaldoSistema  DECIMAL(18,2);
    DECLARE @TemSaldo      BIT;
    DECLARE @Prioridade    TINYINT;
    DECLARE @QtdCand       INT;
    DECLARE @DadosArquivo  NVARCHAR(200);
    DECLARE @Quando        NVARCHAR(200);
    DECLARE @QtdConciliadas INT = 0;
    DECLARE @QtdSugestoes  INT = 0;
    DECLARE @QtdSemPar     INT = 0;
    DECLARE @Trava         INT;
    DECLARE @NomeTrava     NVARCHAR(255);

    CREATE TABLE #L (SEQ INT IDENTITY(1,1) PRIMARY KEY, FITID VARCHAR(100) NOT NULL, DT DATE NULL, VALOR DECIMAL(18,2) NULL,
                     TIPO_OFX VARCHAR(20) NOT NULL, DOCUMENTO NVARCHAR(40) NOT NULL, HISTORICO NVARCHAR(255) NOT NULL,
                     REPETIDA BIT NOT NULL DEFAULT (0), ANTES BIT NOT NULL DEFAULT (0));
    CREATE TABLE #Cand (ID_CONTA INT NOT NULL PRIMARY KEY, DESCRICAO NVARCHAR(60) NOT NULL, PRIORIDADE TINYINT NOT NULL);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @NomeArquivo       = LTRIM(RTRIM(ISNULL(@NomeArquivo, N'')));
        SET @Hash              = LOWER(LTRIM(RTRIM(ISNULL(@Hash, ''))));
        SET @Origem            = CASE WHEN UPPER(ISNULL(@Origem, '')) = 'PASTA' THEN 'PASTA' ELSE 'ENVIO' END;
        SET @BancoOfx          = LTRIM(RTRIM(ISNULL(@BancoOfx, '')));
        SET @AgenciaOfx        = LTRIM(RTRIM(ISNULL(@AgenciaOfx, '')));
        SET @ContaOfx          = LTRIM(RTRIM(ISNULL(@ContaOfx, '')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @DadosArquivo      = N'banco ' + CASE WHEN @BancoOfx = '' THEN N'(vazio)' ELSE CONVERT(NVARCHAR(10), @BancoOfx) END
                                 + N', agência ' + CASE WHEN @AgenciaOfx = '' THEN N'(vazia)' ELSE CONVERT(NVARCHAR(20), @AgenciaOfx) END
                                 + N', conta ' + CASE WHEN @ContaOfx = '' THEN N'(vazia)' ELSE CONVERT(NVARCHAR(30), @ContaOfx) END;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CONCILIACAO', 'IMPORTAR') = 0
            SET @Mensagem = N'Você não tem permissão para importar extratos.';
        IF @Mensagem = N'' AND (@NomeArquivo = N'' OR LEN(@Hash) <> 64)
            SET @Mensagem = N'Arquivo inválido (sem nome ou sem a identificação do conteúdo).';
        IF @Mensagem = N'' AND ISJSON(ISNULL(@Linhas, N'')) = 0
            SET @Mensagem = N'Não foi possível ler os lançamentos do arquivo.';
        IF @Mensagem <> N'' GOTO Fim;

        ---------------------------------------------------------------------
        -- Linhas do arquivo
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Leitura das linhas';
        INSERT INTO #L (FITID, DT, VALOR, TIPO_OFX, DOCUMENTO, HISTORICO)
        SELECT LEFT(LTRIM(RTRIM(ISNULL(j.fitid, ''))), 90), TRY_CONVERT(DATE, j.data, 23), TRY_CONVERT(DECIMAL(18,2), j.valor),
               LEFT(UPPER(LTRIM(RTRIM(ISNULL(j.tipo, '')))), 20), LEFT(LTRIM(RTRIM(ISNULL(j.documento, N''))), 40),
               LEFT(LTRIM(RTRIM(ISNULL(j.historico, N''))), 255)
        FROM OPENJSON(@Linhas) WITH (fitid VARCHAR(200) '$.fitid', data VARCHAR(30) '$.data', valor VARCHAR(40) '$.valor',
                                     tipo VARCHAR(40) '$.tipo', documento NVARCHAR(100) '$.documento', historico NVARCHAR(400) '$.historico') j;
        SET @QtdLinhas = @@ROWCOUNT;

        IF @QtdLinhas = 0
            SET @Mensagem = N'O arquivo não tem lançamentos (mês sem movimento não gera extrato; nada a importar).';
        IF @Mensagem = N'' AND EXISTS (SELECT 1 FROM #L WHERE DT IS NULL OR VALOR IS NULL)
            SET @Mensagem = N'O arquivo tem lançamento sem data ou sem valor válido. Confira se é um extrato OFX do banco.';
        IF @Mensagem <> N'' GOTO Fim;

        -- FITID vazio: identificação montada pela data e valor; repetido no mesmo arquivo ganha #2, #3...
        UPDATE #L SET FITID = 'SEM_ID-' + CONVERT(VARCHAR(8), DT, 112) + '-' + CONVERT(VARCHAR(30), VALOR) WHERE FITID = '';
        WITH r AS (SELECT FITID, ROW_NUMBER() OVER (PARTITION BY FITID ORDER BY SEQ) AS RN FROM #L)
        UPDATE r SET FITID = FITID + '#' + CONVERT(VARCHAR(10), RN) WHERE RN > 1;

        IF @DtInicio IS NULL SELECT @DtInicio = MIN(DT) FROM #L;
        IF @DtFim    IS NULL SELECT @DtFim    = MAX(DT) FROM #L;

        ---------------------------------------------------------------------
        -- Arquivo repetido e conta
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Conta';
        SELECT TOP 1 @Quando = N'Este arquivo já foi importado em ' + CONVERT(NVARCHAR(10), a.DT_CRIACAO, 103) + N' por '
                               + a.USUARIO_CRIACAO + N' (conta ' + c.DESCRICAO + N').'
        FROM BANCO.Extrato_Arquivo a WITH (NOLOCK)
        INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = a.ID_CONTA
        WHERE a.HASH_SHA256 = @Hash
        ORDER BY a.ID_EXTRATO_ARQUIVO;
        IF @Quando IS NOT NULL
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM) VALUES ('ARQUIVO_REPETIDO', 'BLOQUEIO', @Quando);

        INSERT INTO #Cand (ID_CONTA, DESCRICAO, PRIORIDADE)
        SELECT f.ID_CONTA, f.DESCRICAO, MIN(f.PRIORIDADE)
        FROM BANCO.fn_BANCO_Conta_Identificar(@BancoOfx, @AgenciaOfx, @ContaOfx) f
        GROUP BY f.ID_CONTA, f.DESCRICAO;

        SELECT @Prioridade = MIN(PRIORIDADE) FROM #Cand;
        SELECT @QtdCand = COUNT(*) FROM #Cand WHERE PRIORIDADE = @Prioridade;
        SET @Contas = ISNULL((SELECT c.ID_CONTA AS idConta, c.DESCRICAO AS descricao FROM #Cand c ORDER BY c.PRIORIDADE, c.DESCRICAO FOR JSON PATH), N'[]');

        IF @IdConta IS NULL AND ISNULL(@QtdCand, 0) = 1
            SELECT @IdContaUsada = ID_CONTA FROM #Cand WHERE PRIORIDADE = @Prioridade;
        IF @IdConta IS NOT NULL
            SET @IdContaUsada = @IdConta;

        IF @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONTA_NAO_ENCONTRADA', 'BLOQUEIO',
                    N'Nenhuma conta do sistema confere com o arquivo (' + @DadosArquivo + N'). Confira o cadastro da conta ou escolha a conta.', 'idConta');
        IF @IdContaUsada IS NULL AND ISNULL(@QtdCand, 0) > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONTA_AMBIGUA', 'BLOQUEIO',
                    N'Mais de uma conta do sistema confere com o arquivo (' + @DadosArquivo + N'). Escolha a conta.', 'idConta');

        IF @IdContaUsada IS NOT NULL
        BEGIN
            SELECT @Descricao = c.DESCRICAO, @Concilia = c.CONCILIA, @DtSaldoIni = c.DT_SALDO_INICIAL,
                   @TemBanco = CAST(CASE WHEN c.ID_BANCO IS NULL THEN 0 ELSE 1 END AS BIT),
                   @Ativa = CAST(CASE WHEN c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL THEN 1 ELSE 0 END AS BIT)
            FROM BANCO.Conta c
            WHERE c.ID_CONTA = @IdContaUsada;

            IF @Ativa IS NULL
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INVALIDA', 'BLOQUEIO', N'Conta não encontrada.', 'idConta');
            IF @Ativa = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta ' + @Descricao + N' está desativada ou na lixeira.', @IdContaUsada, 'idConta');
            IF @TemBanco = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_SEM_BANCO', 'BLOQUEIO', N'A conta ' + @Descricao + N' não é de banco (caixa ou permuta não têm extrato).', @IdContaUsada, 'idConta');
            IF @IdConta IS NOT NULL AND EXISTS (SELECT 1 FROM #Cand) AND NOT EXISTS (SELECT 1 FROM #Cand WHERE ID_CONTA = @IdConta)
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
                VALUES ('CONTA_DIFERENTE', 'AVISO',
                        N'O arquivo é de outra conta (' + @DadosArquivo + N'), diferente de ' + @Descricao + N'. Confirme que é a conta certa.', @IdContaUsada, 'idConta');
            IF @Concilia = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA)
                VALUES ('CONTA_NAO_CONCILIA', 'AVISO',
                        N'A conta ' + @Descricao + N' está marcada para não conciliar. O extrato será importado mesmo assim.', @IdContaUsada);

            -- Linhas já importadas (outro arquivo da mesma conta) e anteriores ao saldo inicial
            UPDATE l SET REPETIDA = 1
            FROM #L l
            WHERE EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (NOLOCK) WHERE e.ID_CONTA = @IdContaUsada AND e.FITID = l.FITID);
            SET @QtdRepetidas = @@ROWCOUNT;

            IF @DtSaldoIni IS NOT NULL
                UPDATE #L SET ANTES = 1 WHERE REPETIDA = 0 AND DT < @DtSaldoIni;
            SELECT @QtdAntes = COUNT(*) FROM #L WHERE ANTES = 1;
            SET @QtdNovas = @QtdLinhas - @QtdRepetidas;

            IF @QtdNovas = 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('NADA_NOVO', 'BLOQUEIO', N'Todas as ' + CONVERT(NVARCHAR(10), @QtdLinhas) + N' linhas deste arquivo já foram importadas antes (conta ' + @Descricao + N').');
            IF @QtdNovas > 0 AND @QtdRepetidas > 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('LINHAS_REPETIDAS', 'AVISO',
                        CONVERT(NVARCHAR(10), @QtdRepetidas) + N' das ' + CONVERT(NVARCHAR(10), @QtdLinhas)
                        + N' linhas já foram importadas por outro arquivo da mesma conta e serão puladas.');
            IF @QtdAntes > 0
                INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM)
                VALUES ('ANTES_SALDO_INICIAL', 'AVISO',
                        CONVERT(NVARCHAR(10), @QtdAntes) + N' linhas são anteriores ao saldo inicial da conta ('
                        + CONVERT(NVARCHAR(10), @DtSaldoIni, 103) + N') e entram como ignoradas.');

            IF @DtSaldoFinal IS NOT NULL
                SELECT @SaldoSistema = CASE WHEN s.TEM_SALDO = 1 THEN s.SALDO END
                FROM BANCO.fn_BANCO_Conta_Saldo(@IdContaUsada, @DtSaldoFinal) s;
        END;

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 ELSE 1 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Mensagem = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                     AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SET @Sucesso  = @SomenteConferir;
            SET @Mensagem = CASE WHEN @Pendente = 1 THEN N'Confira os avisos antes de importar.' ELSE N'Pronto para importar.' END;
            GOTO Fim;
        END;

        ---------------------------------------------------------------------
        -- Gravação (tudo-ou-nada)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');

        SET @NomeTrava = N'BANCO_CONCILIACAO_' + CONVERT(NVARCHAR(12), @IdContaUsada);

        BEGIN TRANSACTION;

        EXEC @Trava = sys.sp_getapplock @Resource = @NomeTrava, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000;
        IF @Trava < 0
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Outra pessoa está importando ou conciliando esta conta agora. Tente de novo em alguns segundos.';
            GOTO Fim;
        END;

        IF EXISTS (SELECT 1 FROM BANCO.Extrato_Arquivo a WITH (UPDLOCK, HOLDLOCK) WHERE a.HASH_SHA256 = @Hash)
        BEGIN
            ROLLBACK TRANSACTION;
            SET @Mensagem = N'Este arquivo acabou de ser importado por outra pessoa.';
            GOTO Fim;
        END;

        INSERT INTO BANCO.Extrato_Arquivo (ID_CONTA, NOME_ARQUIVO, HASH_SHA256, DT_INICIO, DT_FIM, SALDO_FINAL, QTD_LINHAS,
                                           BANCO_OFX, AGENCIA_OFX, CONTA_OFX, DT_SALDO_FINAL, SALDO_SISTEMA, ORIGEM, USUARIO_CRIACAO)
        VALUES (@IdContaUsada, LEFT(@NomeArquivo, 260), @Hash, @DtInicio, @DtFim, @SaldoFinal, 0,
                ISNULL(@BancoOfx, ''), ISNULL(@AgenciaOfx, ''), ISNULL(@ContaOfx, ''), @DtSaldoFinal, @SaldoSistema, @Origem, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        INSERT INTO BANCO.Extrato_Linha (ID_EXTRATO_ARQUIVO, ID_CONTA, FITID, DT_LANCAMENTO, VALOR, TIPO_OFX, DOCUMENTO, HISTORICO,
                                         SITUACAO, MOTIVO, DT_SITUACAO, USUARIO_SITUACAO, USUARIO_CRIACAO)
        SELECT @Id, @IdContaUsada, l.FITID, l.DT, l.VALOR, ISNULL(l.TIPO_OFX, ''), ISNULL(l.DOCUMENTO, N''), ISNULL(l.HISTORICO, N''),
               CASE WHEN l.ANTES = 1 THEN 'IGNORADA' ELSE 'PENDENTE' END,
               CASE WHEN l.ANTES = 1 THEN N'Anterior ao saldo inicial da conta (' + CONVERT(NVARCHAR(10), @DtSaldoIni, 103) + N').' ELSE N'' END,
               CASE WHEN l.ANTES = 1 THEN SYSDATETIME() END,
               CASE WHEN l.ANTES = 1 THEN @Usuario END,
               @Usuario
        FROM #L l
        WHERE l.REPETIDA = 0
          AND NOT EXISTS (SELECT 1 FROM BANCO.Extrato_Linha e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_CONTA = @IdContaUsada AND e.FITID = l.FITID)
        ORDER BY l.SEQ;
        SET @QtdNovas = @@ROWCOUNT;

        UPDATE BANCO.Extrato_Arquivo SET QTD_LINHAS = @QtdNovas WHERE ID_EXTRATO_ARQUIVO = @Id;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'BANCO.Extrato_Arquivo', @Id, r.CODIGO, r.NIVEL, r.MENSAGEM, N'', r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r
        WHERE r.NIVEL = 'AVISO';

        -- conciliação automática das linhas novas (04i2a)
        IF UPPER(ISNULL(SIS.fn_SIS_Parametro('BANCO_CONCILIA_AUTOMATICA'), N'S')) = N'S' AND @QtdNovas > 0
            EXEC BANCO.BANCO_Conciliacao_Auto_Aplicar @IdConta = @IdContaUsada, @IdExtratoArquivo = @Id, @Usuario = @Usuario, @Gravar = 1,
                 @QtdConciliadas = @QtdConciliadas OUTPUT, @QtdSugestoes = @QtdSugestoes OUTPUT, @QtdSemPar = @QtdSemPar OUTPUT;

        COMMIT TRANSACTION;

        SET @Sucesso  = 1;
        SET @Mensagem = N'Extrato importado: ' + CONVERT(NVARCHAR(10), @QtdNovas) + N' linhas na conta ' + @Descricao + N'.'
                        + CASE WHEN @QtdConciliadas > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdConciliadas) + N' conciliadas automaticamente.' ELSE N'' END;

Fim:
        SELECT @Sucesso AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(@Id AS BIGINT) AS ID,
               CAST(@IdContaUsada AS INT) AS ID_CONTA, CAST(ISNULL(@Descricao, N'') AS NVARCHAR(60)) AS CONTA_DESCRICAO,
               CAST(@QtdLinhas AS INT) AS QTD_LINHAS, CAST(@QtdNovas AS INT) AS QTD_NOVAS, CAST(@QtdRepetidas AS INT) AS QTD_REPETIDAS,
               CAST(@QtdAntes AS INT) AS QTD_ANTES_SALDO, CAST(@SaldoFinal AS DECIMAL(18,2)) AS SALDO_BANCO, CAST(@DtSaldoFinal AS DATE) AS DT_SALDO,
               CAST(@SaldoSistema AS DECIMAL(18,2)) AS SALDO_SISTEMA, @Pendente AS PENDENTE,
               CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS, CAST(@Contas AS NVARCHAR(MAX)) AS CONTAS,
               CAST(@QtdConciliadas AS INT) AS QTD_CONCILIADAS, CAST(@QtdSugestoes AS INT) AS QTD_SUGESTOES, CAST(@QtdSemPar AS INT) AS QTD_SEM_PAR;

        DROP TABLE IF EXISTS #L; DROP TABLE IF EXISTS #Cand; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L; DROP TABLE IF EXISTS #Cand; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível importar o extrato. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS INT) AS ID_CONTA, CAST(N'' AS NVARCHAR(60)) AS CONTA_DESCRICAO,
               CAST(0 AS INT) AS QTD_LINHAS, CAST(0 AS INT) AS QTD_NOVAS, CAST(0 AS INT) AS QTD_REPETIDAS, CAST(0 AS INT) AS QTD_ANTES_SALDO,
               CAST(NULL AS DECIMAL(18,2)) AS SALDO_BANCO, CAST(NULL AS DATE) AS DT_SALDO, CAST(NULL AS DECIMAL(18,2)) AS SALDO_SISTEMA,
               CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS, CAST(N'[]' AS NVARCHAR(MAX)) AS CONTAS,
               CAST(0 AS INT) AS QTD_CONCILIADAS, CAST(0 AS INT) AS QTD_SUGESTOES, CAST(0 AS INT) AS QTD_SEM_PAR;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/BANCO/BANCO.BANCO_Extrato_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [BANCO].[BANCO_Extrato_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Extrato de uma conta no período (tela Bancos › Extrato e
                saldos, etapa 04g2). A 1ª linha é sempre o SALDO ANTERIOR
                (fim do dia anterior a @DtDe); se o saldo inicial da conta cai
                dentro do período, entra uma linha SALDO_INICIAL nessa data.
                Depois cada movimento, em ordem de data e de inclusão, com o
                SALDO_ACUMULADO. Regra de 19/11/2026: movimento com data
                anterior ao saldo inicial aparece como histórico
                (CONTA_SALDO = 0) e não mexe no saldo. Estornos entram (o par
                original + inverso zera); @OcultarEstornados = 1 só esconde
                as linhas (o saldo continua contando tudo).
                Origem de cada linha: baixa (lançamento, parceiro, quantas
                parcelas no pagamento em lote), transferência (a outra conta)
                ou o tipo do movimento.
                ENTRADA/SAIDA e os totais só contam os movimentos (o saldo
                inicial não é entrada). Todas as linhas trazem SALDO_ANTERIOR, TOTAL_ENTRADAS,
                TOTAL_SAIDAS e SALDO_FINAL do período.
                Período obrigatório, até BANCO_EXTRATO_MAX_DIAS dias.
                Permissão: VER em BANCO_EXTRATO (recusa por THROW 50001).
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC BANCO.BANCO_Extrato_Listar @IdUsuario = 2, @IdConta = 1, @DtDe = '2026-11-01', @DtAte = '2026-11-30';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [BANCO].[BANCO_Extrato_Listar]
    @IdUsuario          INT,
    @IdConta            INT,
    @DtDe               DATE           = NULL,
    @DtAte              DATE           = NULL,
    @OcultarEstornados  BIT            = 0,
    @Texto              NVARCHAR(100)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[BANCO].[BANCO_Extrato_Listar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Permissão';
    DECLARE @MaxDias      INT;
    DECLARE @DtSaldoIni   DATE;
    DECLARE @SaldoIni     DECIMAL(18,2);
    DECLARE @SaldoAnt     DECIMAL(18,2);
    DECLARE @DtAnterior   DATE;

    DROP TABLE IF EXISTS #L;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_EXTRATO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o extrato das contas.', 1;

        SELECT @DtSaldoIni = c.DT_SALDO_INICIAL, @SaldoIni = c.SALDO_INICIAL FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta;
        IF @SaldoIni IS NULL
            THROW 50001, N'Escolha a conta.', 1;

        SET @DtAte   = ISNULL(@DtAte, CONVERT(DATE, SYSDATETIME()));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('BANCO_EXTRATO_MAX_DIAS'), 400);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período grande demais para o extrato: escolha no máximo o número de dias do parâmetro BANCO_EXTRATO_MAX_DIAS.', 1;

        SET @Texto      = NULLIF(LTRIM(RTRIM(ISNULL(@Texto, N''))), N'');
        SET @DtAnterior = DATEADD(DAY, -1, @DtDe);

        SET @EtapaAtual = 'Saldo anterior';
        SELECT @SaldoAnt = s.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(@IdConta, @DtAnterior) s;
        SET @SaldoAnt = ISNULL(@SaldoAnt, 0);

        SET @EtapaAtual = 'Linhas';
        CREATE TABLE #L
        (
            SEQ               INT            NOT NULL,
            DT_MOVIMENTO      DATE           NOT NULL,
            ID_MOVIMENTO      BIGINT         NULL,
            TIPO              VARCHAR(15)    NOT NULL,
            HISTORICO         NVARCHAR(200)  NOT NULL,
            DOCUMENTO         NVARCHAR(40)   NOT NULL,
            VALOR             DECIMAL(18,2)  NOT NULL,
            CONTA_SALDO       BIT            NOT NULL,
            SITUACAO          VARCHAR(10)    NOT NULL,
            CONCILIADO        BIT            NOT NULL,
            ID_TRANSFERENCIA  BIGINT         NULL,
            ID_LOTE           BIGINT         NULL,
            USUARIO_CRIACAO   NVARCHAR(100)  NOT NULL
        );

        INSERT INTO #L (SEQ, DT_MOVIMENTO, ID_MOVIMENTO, TIPO, HISTORICO, DOCUMENTO, VALOR, CONTA_SALDO, SITUACAO, CONCILIADO, ID_TRANSFERENCIA, ID_LOTE, USUARIO_CRIACAO)
        SELECT 0, @DtAnterior, NULL, 'SALDO_ANTERIOR', N'Saldo anterior', N'', @SaldoAnt, 0, 'ATIVO', 0, NULL, NULL, N''
        UNION ALL
        SELECT 1, @DtSaldoIni, NULL, 'SALDO_INICIAL', N'Saldo inicial da conta', N'', @SaldoIni, 1, 'ATIVO', 0, NULL, NULL, N''
        WHERE @DtSaldoIni BETWEEN @DtDe AND @DtAte
        UNION ALL
        SELECT 2, m.DT_MOVIMENTO, m.ID_MOVIMENTO, m.TIPO, m.HISTORICO, m.DOCUMENTO, m.VALOR,
               CAST(CASE WHEN @DtSaldoIni IS NULL OR m.DT_MOVIMENTO >= @DtSaldoIni THEN 1 ELSE 0 END AS BIT),
               m.SITUACAO, m.CONCILIADO, m.ID_TRANSFERENCIA, m.ID_LOTE, m.USUARIO_CRIACAO
        FROM BANCO.Movimento m WITH (NOLOCK)
        WHERE m.ID_CONTA = @IdConta AND m.DT_MOVIMENTO BETWEEN @DtDe AND @DtAte;

        SET @EtapaAtual = 'Consulta';
        ;WITH a AS
        (
            SELECT l.*,
                   CAST(@SaldoAnt + SUM(CASE WHEN l.SEQ > 0 AND l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END)
                        OVER (ORDER BY l.DT_MOVIMENTO, l.SEQ, l.ID_MOVIMENTO ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS SALDO_ACUMULADO,
                   CAST(SUM(CASE WHEN l.SEQ = 2 AND l.CONTA_SALDO = 1 AND l.VALOR > 0 THEN l.VALOR ELSE 0 END) OVER () AS DECIMAL(18,2)) AS TOTAL_ENTRADAS,
                   CAST(SUM(CASE WHEN l.SEQ = 2 AND l.CONTA_SALDO = 1 AND l.VALOR < 0 THEN -l.VALOR ELSE 0 END) OVER () AS DECIMAL(18,2)) AS TOTAL_SAIDAS,
                   CAST(@SaldoAnt + SUM(CASE WHEN l.SEQ > 0 AND l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END) OVER () AS DECIMAL(18,2)) AS SALDO_FINAL
            FROM #L l
        )
        SELECT a.DT_MOVIMENTO, a.ID_MOVIMENTO, a.TIPO, a.HISTORICO, a.DOCUMENTO, a.VALOR,
               CAST(CASE WHEN a.SEQ = 2 AND a.VALOR > 0 THEN a.VALOR ELSE 0 END AS DECIMAL(18,2)) AS ENTRADA,
               CAST(CASE WHEN a.SEQ = 2 AND a.VALOR < 0 THEN -a.VALOR ELSE 0 END AS DECIMAL(18,2)) AS SAIDA,
               a.SALDO_ACUMULADO, a.CONTA_SALDO, a.SITUACAO, a.CONCILIADO, a.ID_TRANSFERENCIA, a.ID_LOTE, a.USUARIO_CRIACAO,
               ISNULL(b.ID_LANCAMENTO, 0) AS ID_LANCAMENTO, ISNULL(b.LANC_TIPO, '') AS LANCAMENTO_TIPO, ISNULL(b.PESSOA, N'') AS PESSOA,
               ISNULL(b.QTD, 0) AS QTD_BAIXAS, ISNULL(oc.DESCRICAO, N'') AS OUTRA_CONTA,
               CAST(@SaldoAnt AS DECIMAL(18,2)) AS SALDO_ANTERIOR, a.TOTAL_ENTRADAS, a.TOTAL_SAIDAS, a.SALDO_FINAL
        FROM a
        OUTER APPLY (SELECT TOP 1 l.ID_LANCAMENTO, l.TIPO AS LANC_TIPO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME) AS PESSOA,
                            COUNT(*) OVER () AS QTD
                     FROM FIN.Baixa bx WITH (NOLOCK)
                     INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.ID_PARCELA = bx.ID_PARCELA
                     INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
                     LEFT  JOIN CAD.Pessoa pe    WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
                     WHERE a.ID_MOVIMENTO IS NOT NULL AND bx.ID_MOVIMENTO = a.ID_MOVIMENTO
                     ORDER BY bx.ID_BAIXA) b
        OUTER APPLY (SELECT TOP 1 c.DESCRICAO
                     FROM FIN.Transferencia t WITH (NOLOCK)
                     INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = CASE WHEN t.ID_CONTA_ORIGEM = @IdConta THEN t.ID_CONTA_DESTINO ELSE t.ID_CONTA_ORIGEM END
                     WHERE a.ID_TRANSFERENCIA IS NOT NULL AND t.ID_TRANSFERENCIA = a.ID_TRANSFERENCIA
                     ORDER BY t.ID_TRANSFERENCIA) oc
        WHERE a.SEQ < 2
           OR ((ISNULL(@OcultarEstornados, 0) = 0 OR a.SITUACAO = 'ATIVO')
               AND (@Texto IS NULL OR a.HISTORICO LIKE N'%' + @Texto + N'%' OR a.DOCUMENTO LIKE N'%' + @Texto + N'%'
                    OR ISNULL(b.PESSOA, N'') LIKE N'%' + @Texto + N'%'))
        ORDER BY a.DT_MOVIMENTO, a.SEQ, a.ID_MOVIMENTO;

        DROP TABLE IF EXISTS #L;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível montar o extrato. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Baixa_Estornar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Baixa_Estornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/11/2026
  Descrição   : Estorna uma baixa (etapa 04g, aprovado em 26/11/2026). Nada é
                apagado: cada baixa estornada ganha uma baixa com os valores
                negativos (ID_BAIXA_ESTORNADA) e o movimento bancário ganha um
                movimento inverso; original e inverso ficam com SITUACAO
                ESTORNADO (o saldo soma os dois e zera). Pagamento em lote (um
                movimento para várias baixas) estorna inteiro, com a tarifa do
                mesmo lote. A parcela volta ao saldo anterior (gatilho do saldo).
                @DtEstorno (padrão hoje): data do estorno no banco/caixa;
                confere trava de datas (motivo com LANCAR_RETROATIVO), mês
                fechado (conta contábil) e caixa fechado nessa data.
                Motivo obrigatório (vai em OBSERVACAO das baixas de estorno e
                em SIS.Aviso_Confirmado, código ESTORNO).
                @SomenteConferir = 1: devolve, sem gravar, quantas baixas e o
                valor que serão estornados (prévia da tela).
                Permissão: ESTORNAR em FIN_PAGAR / FIN_RECEBER.
                Devolve SUCESSO, MENSAGEM, ID (baixa informada), QTD_BAIXAS,
                VALOR (líquido estornado), PENDENTE, AVISOS.
  Changelog:
    v1.0 (26/11/2026) - Criação (etapa 04g).
    v1.1 (30/11/2026) - Etapa 04i2b: BLOQUEIO CONCILIADO quando o movimento
                        da baixa (ou a tarifa do mesmo lote) já foi
                        conciliado com o extrato do banco: desfazer a
                        conciliação antes (sugestão aprovada na 04i).
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Baixa_Estornar @IdUsuario = 2, @IdBaixa = 1, @Motivo = N'Baixa em dobro', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Baixa_Estornar]
    @IdUsuario        INT,
    @IdBaixa          BIGINT,
    @Motivo           NVARCHAR(400)  = NULL,
    @DtEstorno        DATE           = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Baixa_Estornar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Tipo         CHAR(1);
    DECLARE @Item         VARCHAR(40);
    DECLARE @IdMovimento  BIGINT;
    DECLARE @IdLoteOrig   BIGINT;
    DECLARE @OrigemLote   VARCHAR(30);
    DECLARE @IdConta      INT;
    DECLARE @Estornada    BIGINT;
    DECLARE @IdLote       BIGINT;
    DECLARE @Qtd          INT;
    DECLARE @Valor        DECIMAL(18,2);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @PodeRetro    BIT;

    CREATE TABLE #B (ID_BAIXA BIGINT NOT NULL PRIMARY KEY, ID_EMPRESA INT NULL, ID_PLANO_CONTA INT NULL, LIQUIDO DECIMAL(18,2) NOT NULL);
    CREATE TABLE #M (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Motivo    = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @DtEstorno = ISNULL(@DtEstorno, CONVERT(DATE, SYSDATETIME()));

        SELECT @Tipo = l.TIPO, @IdMovimento = b.ID_MOVIMENTO, @IdLoteOrig = b.ID_LOTE, @IdConta = b.ID_CONTA, @Estornada = b.ID_BAIXA_ESTORNADA
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE b.ID_BAIXA = @IdBaixa;
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END;
        SELECT @OrigemLote = x.ORIGEM FROM SIS.Lote x WHERE x.ID_LOTE = @IdLoteOrig;

        IF @Tipo IS NULL
            SET @Recusa = N'Baixa não encontrada.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'ESTORNAR') = 0
            SET @Recusa = N'Você não tem permissão para estornar baixas.';
        IF @Recusa = N'' AND @Estornada IS NOT NULL
            SET @Recusa = N'Este registro já é um estorno.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = @IdBaixa)
            SET @Recusa = N'Esta baixa já foi estornada.';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do estorno.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, 0 AS QTD_BAIXAS,
                   CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        -- o que vai junto: as baixas do mesmo movimento (pagamento em lote) ainda não estornadas
        INSERT INTO #B (ID_BAIXA, ID_EMPRESA, ID_PLANO_CONTA, LIQUIDO)
        SELECT b.ID_BAIXA, l.ID_EMPRESA, l.ID_PLANO_CONTA, b.VALOR_LIQUIDO
        FROM FIN.Baixa b
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        WHERE (b.ID_BAIXA = @IdBaixa OR (@IdMovimento IS NOT NULL AND b.ID_MOVIMENTO = @IdMovimento))
          AND b.ID_BAIXA_ESTORNADA IS NULL
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa x WHERE x.ID_BAIXA_ESTORNADA = b.ID_BAIXA);

        -- movimentos: o da baixa e a tarifa do mesmo lote de baixa
        INSERT INTO #M (ID_MOVIMENTO)
        SELECT m.ID_MOVIMENTO
        FROM BANCO.Movimento m
        WHERE m.SITUACAO = 'ATIVO'
          AND (m.ID_MOVIMENTO = @IdMovimento
               OR (@OrigemLote = 'BAIXA' AND m.ID_LOTE = @IdLoteOrig AND m.TIPO = 'TARIFA'));

        SELECT @Qtd = COUNT(*), @Valor = SUM(LIQUIDO) FROM #B;

        -- regras na data do estorno
        SET @PodeRetro = SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO');
        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_BAIXA', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END, FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno), 'dtEstorno');

        IF BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtEstorno), 'dtEstorno');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES)) + N' está fechado (conta contábil).', 'dtEstorno'
        FROM #B b
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = b.ID_EMPRESA AND m.MES = DATEFROMPARTS(YEAR(@DtEstorno), MONTH(@DtEstorno), 1) AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = b.ID_PLANO_CONTA AND pc.CONTABIL = 1;

        IF EXISTS (SELECT 1 FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO WHERE m.CONCILIADO = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('CONCILIADO', 'BLOQUEIO', N'O movimento desta baixa já foi conciliado com o extrato do banco: desfaça a conciliação (Bancos › Conciliação) antes de estornar.', '');

        IF @Qtd > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('ESTORNO_LOTE', 'INFO', N'Esta baixa faz parte de um pagamento em lote: as ' + CONVERT(NVARCHAR(10), @Qtd)
                    + N' baixas do mesmo movimento serão estornadas juntas (' + FORMAT(@Valor, 'N2', 'pt-BR') + N').', '');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, @Qtd AS QTD_BAIXAS,
                   @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia do estorno.' AS NVARCHAR(400)) AS MENSAGEM, @IdBaixa AS ID, @Qtd AS QTD_BAIXAS,
                   @Valor AS VALOR, CAST(CASE WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') THEN 1 ELSE 0 END AS BIT) AS PENDENTE,
                   CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'ESTORNO_BAIXA', @Descricao = @Motivo,
             @TabelaReferencia = N'FIN.Baixa', @IdReferencia = @IdBaixa, @IdLote = @IdLote OUTPUT;

        -- concorrência: alguém estornou no meio
        IF EXISTS (SELECT 1 FROM #B b INNER JOIN FIN.Baixa x WITH (UPDLOCK, HOLDLOCK) ON x.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'A baixa foi estornada por outra pessoa. Abra a ficha de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        DECLARE @Mov TABLE (ID_ORIGINAL BIGINT NOT NULL, ID_INVERSO BIGINT NOT NULL);

        MERGE BANCO.Movimento AS t
        USING (SELECT m.ID_MOVIMENTO, m.ID_CONTA, m.VALOR, m.TIPO, m.HISTORICO, m.DOCUMENTO
               FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO) AS s
        ON 1 = 0
        WHEN NOT MATCHED THEN
            INSERT (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, SITUACAO, ID_LOTE, USUARIO_CRIACAO)
            VALUES (s.ID_CONTA, @DtEstorno, -s.VALOR, s.TIPO, LEFT(N'Estorno: ' + s.HISTORICO, 200), s.DOCUMENTO, 'ESTORNADO', @IdLote, ISNULL(@Usuario, N'sistema'))
        OUTPUT s.ID_MOVIMENTO, inserted.ID_MOVIMENTO INTO @Mov (ID_ORIGINAL, ID_INVERSO);

        UPDATE m
           SET m.SITUACAO = 'ESTORNADO', m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, JUROS, MULTA, CORRECAO, DESCONTO, ABATIMENTO,
                               TARIFA, RETENCAO, ID_MOVIMENTO, COMPENSADO, DT_COMPENSACAO, ID_BAIXA_ESTORNADA, OBSERVACAO, ID_LOTE, USUARIO_CRIACAO)
        SELECT b.ID_PARCELA, @DtEstorno, b.ID_CONTA, b.FORMA, -b.VALOR_PRINCIPAL, -b.JUROS, -b.MULTA, -b.CORRECAO, -b.DESCONTO, -b.ABATIMENTO,
               -b.TARIFA, -b.RETENCAO, mv.ID_INVERSO, b.COMPENSADO, b.DT_COMPENSACAO, b.ID_BAIXA, LEFT(N'Estorno: ' + @Motivo, 400), @IdLote, ISNULL(@Usuario, N'sistema')
        FROM FIN.Baixa b
        INNER JOIN #B x ON x.ID_BAIXA = b.ID_BAIXA
        LEFT  JOIN @Mov mv ON mv.ID_ORIGINAL = b.ID_MOVIMENTO;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Baixa', b.ID_BAIXA, 'ESTORNO', 'MOTIVO', N'Baixa estornada em ' + CONVERT(NVARCHAR(10), @DtEstorno, 103) + N'.', @Motivo, NULL, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #B b
        UNION ALL
        SELECT N'FIN.Baixa', @IdBaixa, r.CODIGO, r.NIVEL, r.MENSAGEM, @Motivo, NULL, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r WHERE r.NIVEL = 'MOTIVO';

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Qtd = 1 THEN N'Baixa estornada.' ELSE CONVERT(NVARCHAR(10), @Qtd) + N' baixas estornadas.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdBaixa AS ID, @Qtd AS QTD_BAIXAS, @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #B; DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível estornar a baixa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdBaixa AS ID, 0 AS QTD_BAIXAS, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Baixa_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Baixa_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/11/2026
  Descrição   : Baixa (pagamento ou recebimento) de uma ou várias parcelas, total
                ou parcial (etapa 04g, desenho aprovado em 26/11/2026). Todas as
                parcelas do mesmo tipo (pagar ou receber). Tudo-ou-nada.
                @Itens: JSON [{"idParcela":1,"principal":100.00,"juros":0,
                "multa":0,"correcao":0,"desconto":0,"abatimento":0,
                "retencao":0,"tarifa":0}]. principal = quanto da parcela fica
                quitado (abate o saldo; o abatimento faz parte dele, sem
                dinheiro). Gera um lote (origem BAIXA), UM BANCO.Movimento pelo
                total líquido (entra no receber, sai no pagar; sem movimento
                quando o líquido é zero, ex.: só abatimento) e um movimento
                TARIFA pela soma das tarifas. Cheque nasce não compensado (a
                compensação entra com a conciliação).
                Regras (mesmo contrato do FIN_Lancamento_Gravar: BLOQUEIO,
                MOTIVO, AVISO; @SomenteConferir = 1 é a prévia):
                  BLOQUEIO  parcela inexistente/repetida/cancelada/sem saldo,
                            lançamento cancelado/na lixeira/de previsão, tipos
                            misturados, valor acima do saldo ou negativo,
                            conta inativa, forma inválida, mês fechado (conta
                            contábil, mês do pagamento), caixa fechado
                            (BANCO.fn_BANCO_Caixa_Recusa); trava de datas,
                            pendência que bloqueia e desconto acima do limite
                            para quem não tem a permissão;
                  MOTIVO    trava de datas com LANCAR_RETROATIVO, pendência
                            que bloqueia com LIBERAR_PENDENCIA (justificativa)
                            e desconto acima do limite com DESCONTO_LIMITE:
                            grava só com @Motivo;
                  AVISO     encargo diferente do calculado (ENCARGO_AJUSTADO),
                            conta de outra empresa (CONTA_OUTRA_EMPRESA),
                            pagamento antes da emissão (PAGTO_ANTES_EMISSAO):
                            grava só com o código em @AvisosConfirmados.
                Avisos e motivos ficam em SIS.Aviso_Confirmado (TABELA
                FIN.Baixa).
                Permissão: BAIXAR em FIN_PAGAR / FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (1ª baixa), ID_MOVIMENTO,
                ID_LOTE, PENDENTE, AVISOS (JSON: codigo, nivel, mensagem,
                idReferencia = ID_PARCELA, campo).
  Changelog:
    v1.0 (26/11/2026) - Criação (etapa 04g).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Baixa_Gravar @IdUsuario = 2, @DtPagamento = '2026-11-26', @IdConta = 1, @Forma = 'PIX',
    --      @Itens = N'[{"idParcela":1,"principal":100}]', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Baixa_Gravar]
    @IdUsuario          INT,
    @DtPagamento        DATE            = NULL,
    @IdConta            INT             = NULL,
    @Forma              VARCHAR(12)     = NULL,
    @Itens              NVARCHAR(MAX)   = NULL,
    @Documento          NVARCHAR(40)    = NULL,
    @Observacao         NVARCHAR(400)   = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @Motivo             NVARCHAR(400)   = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Baixa_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Tipo        CHAR(1);
    DECLARE @Item        VARCHAR(40);
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente    BIT = 0;
    DECLARE @IdEmpresaConta INT;
    DECLARE @ContaAtiva  BIT;
    DECLARE @Liquido     DECIMAL(18,2);
    DECLARE @Tarifa      DECIMAL(18,2);
    DECLARE @IdLote      BIGINT;
    DECLARE @IdMovimento BIGINT;
    DECLARE @IdPrimeira  BIGINT;
    DECLARE @N           INT;
    DECLARE @Historico   NVARCHAR(200);

    CREATE TABLE #I (ORDEM INT NOT NULL, ID_PARCELA BIGINT NULL, PRINCIPAL DECIMAL(18,2) NULL, JUROS DECIMAL(18,2) NULL, MULTA DECIMAL(18,2) NULL,
                     CORRECAO DECIMAL(18,2) NULL, DESCONTO DECIMAL(18,2) NULL, ABATIMENTO DECIMAL(18,2) NULL, RETENCAO DECIMAL(18,2) NULL,
                     TARIFA DECIMAL(18,2) NULL, ID_LANCAMENTO BIGINT NULL, TIPO CHAR(1) NULL, ID_EMPRESA INT NULL, ID_PLANO_CONTA INT NULL,
                     NUMERO SMALLINT NULL, QTD SMALLINT NULL, SALDO DECIMAL(18,2) NULL, SITUACAO VARCHAR(10) NULL, SITUACAO_LANC VARCHAR(10) NULL,
                     PREVISAO BIT NULL, DT_EMISSAO DATE NULL, PESSOA NVARCHAR(150) NULL, DOCUMENTO NVARCHAR(40) NULL,
                     SUG_JUROS DECIMAL(18,2) NULL, SUG_MULTA DECIMAL(18,2) NULL, CALCULA BIT NULL, DESC_LIMITE DECIMAL(18,2) NULL,
                     ID_BAIXA BIGINT NULL);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Forma             = UPPER(LTRIM(RTRIM(ISNULL(@Forma, ''))));
        SET @Documento         = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Observacao        = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Motivo            = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        ---------------------------------------------------------------------
        -- 1) Itens
        ---------------------------------------------------------------------
        IF ISJSON(ISNULL(@Itens, N'')) = 1
            INSERT INTO #I (ORDEM, ID_PARCELA, PRINCIPAL, JUROS, MULTA, CORRECAO, DESCONTO, ABATIMENTO, RETENCAO, TARIFA)
            SELECT CONVERT(INT, j.[key]) + 1, x.idParcela, x.principal, ISNULL(x.juros, 0), ISNULL(x.multa, 0), ISNULL(x.correcao, 0),
                   ISNULL(x.desconto, 0), ISNULL(x.abatimento, 0), ISNULL(x.retencao, 0), ISNULL(x.tarifa, 0)
            FROM OPENJSON(@Itens) j
            CROSS APPLY OPENJSON(j.[value]) WITH (idParcela BIGINT '$.idParcela', principal DECIMAL(18,2) '$.principal', juros DECIMAL(18,2) '$.juros',
                                                  multa DECIMAL(18,2) '$.multa', correcao DECIMAL(18,2) '$.correcao', desconto DECIMAL(18,2) '$.desconto',
                                                  abatimento DECIMAL(18,2) '$.abatimento', retencao DECIMAL(18,2) '$.retencao', tarifa DECIMAL(18,2) '$.tarifa') x;

        UPDATE i
           SET i.ID_LANCAMENTO = l.ID_LANCAMENTO, i.TIPO = l.TIPO, i.ID_EMPRESA = l.ID_EMPRESA, i.ID_PLANO_CONTA = l.ID_PLANO_CONTA,
               i.NUMERO = p.NUMERO, i.QTD = p.QTD_PARCELAS, i.SALDO = p.SALDO, i.SITUACAO = p.SITUACAO, i.SITUACAO_LANC = l.SITUACAO,
               i.PREVISAO = l.PREVISAO, i.DT_EMISSAO = l.DT_EMISSAO, i.DOCUMENTO = l.DOCUMENTO,
               i.PESSOA = ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME)
        FROM #I i
        INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = i.ID_PARCELA
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN CAD.Pessoa pe    ON pe.ID_PESSOA = l.ID_PESSOA;

        SELECT TOP 1 @Tipo = i.TIPO FROM #I i WHERE i.TIPO IS NOT NULL ORDER BY i.ORDEM;
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END;

        IF NOT EXISTS (SELECT 1 FROM #I)
            SET @Recusa = N'Escolha pelo menos uma parcela para baixar.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #I WHERE ID_LANCAMENTO IS NULL)
            SET @Recusa = N'Parcela não encontrada.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'BAIXAR') = 0
            SET @Recusa = CASE @Tipo WHEN 'P' THEN N'Você não tem permissão para baixar contas a pagar.' ELSE N'Você não tem permissão para baixar contas a receber.' END;
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #I WHERE TIPO <> @Tipo)
            SET @Recusa = N'Baixe as contas a pagar e as contas a receber separadamente.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #I GROUP BY ID_PARCELA HAVING COUNT(*) > 1)
            SET @Recusa = N'A mesma parcela foi escolhida mais de uma vez.';
        IF @Recusa = N'' AND @DtPagamento IS NULL
            SET @Recusa = CASE @Tipo WHEN 'P' THEN N'Informe a data do pagamento.' ELSE N'Informe a data do recebimento.' END;

        SELECT @IdEmpresaConta = c.ID_EMPRESA, @ContaAtiva = c.ATIVO FROM BANCO.Conta c WHERE c.ID_CONTA = @IdConta;
        IF @Recusa = N'' AND @ContaAtiva IS NULL
            SET @Recusa = N'Escolha a conta (banco ou caixa).';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID,
                   CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        UPDATE i
           SET i.SUG_JUROS = s.JUROS, i.SUG_MULTA = s.MULTA, i.CALCULA = s.CALCULA, i.DESC_LIMITE = s.DESCONTO_LIMITE
        FROM #I i
        CROSS APPLY FIN.fn_FIN_Baixa_Sugerir(i.ID_PARCELA, @DtPagamento, i.PRINCIPAL) s;

        ---------------------------------------------------------------------
        -- 2) Regras
        ---------------------------------------------------------------------
        IF @ContaAtiva = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta escolhida está desativada.', 'idConta');

        IF @Forma NOT IN ('PIX', 'BOLETO', 'TED', 'DOC', 'DEBITO', 'DINHEIRO', 'CHEQUE', 'PERMUTA', 'CARTAO', 'OUTRA')
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('FORMA', 'BLOQUEIO', N'Escolha a forma de pagamento.', 'forma');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'PARCELA_SITUACAO', 'BLOQUEIO',
               N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N' de ' + ISNULL(i.PESSOA, N'')
               + CASE WHEN i.SITUACAO_LANC = 'CANCELADO' OR i.SITUACAO = 'CANCELADA' THEN N': está cancelada.'
                      WHEN SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', i.ID_LANCAMENTO) = 1 THEN N': o lançamento está na lixeira.'
                      WHEN i.PREVISAO = 1 THEN N': é uma previsão (tire a marca de previsão no lançamento antes de baixar).'
                      ELSE N': não tem saldo em aberto.' END,
               i.ID_PARCELA, 'itens'
        FROM #I i
        WHERE i.SITUACAO_LANC = 'CANCELADO' OR i.SITUACAO = 'CANCELADA' OR i.PREVISAO = 1 OR i.SALDO <= 0
           OR SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', i.ID_LANCAMENTO) = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'VALOR', 'BLOQUEIO',
               N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N' de ' + ISNULL(i.PESSOA, N'')
               + CASE WHEN ISNULL(i.PRINCIPAL, 0) <= 0 THEN N': informe o valor a baixar.'
                      WHEN i.PRINCIPAL > i.SALDO THEN N': o valor ' + FORMAT(i.PRINCIPAL, 'N2', 'pt-BR') + N' passa do saldo em aberto ' + FORMAT(i.SALDO, 'N2', 'pt-BR') + N'.'
                      WHEN i.ABATIMENTO > i.PRINCIPAL THEN N': o abatimento passa do valor baixado.'
                      ELSE N': juros, multa, correção, desconto, abatimento, retenção e tarifa não podem ser negativos, e o valor líquido não pode ficar negativo.' END,
               i.ID_PARCELA, 'itens'
        FROM #I i
        WHERE i.SALDO > 0
          AND (ISNULL(i.PRINCIPAL, 0) <= 0 OR i.PRINCIPAL > i.SALDO OR i.ABATIMENTO > i.PRINCIPAL
               OR i.JUROS < 0 OR i.MULTA < 0 OR i.CORRECAO < 0 OR i.DESCONTO < 0 OR i.ABATIMENTO < 0 OR i.RETENCAO < 0 OR i.TARIFA < 0
               OR i.PRINCIPAL + i.JUROS + i.MULTA + i.CORRECAO - i.DESCONTO - i.ABATIMENTO - i.RETENCAO < 0);

        -- mês fechado (conta contábil; regime de caixa: mês do pagamento)
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES))
               + N' está fechado para a empresa ' + ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) + N' (conta contábil).', 'dtPagamento'
        FROM #I i
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = i.ID_EMPRESA AND m.MES = DATEFROMPARTS(YEAR(@DtPagamento), MONTH(@DtPagamento), 1) AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = i.ID_PLANO_CONTA AND pc.CONTABIL = 1
        INNER JOIN CAD.Empresa e      ON e.ID_EMPRESA = i.ID_EMPRESA;

        -- caixa fechado
        IF BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtPagamento) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(@IdConta, @DtPagamento), 'dtPagamento');

        -- trava de datas
        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtPagamento) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_BAIXA', CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
                    FIN.fn_FIN_Data_Recusa('BAIXA', @DtPagamento), 'dtPagamento');

        -- pendência que bloqueia a baixa (P27): liberação com justificativa
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'PENDENCIA_BLOQUEIA',
               CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LIBERAR_PENDENCIA') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
               LEFT(N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N' de ' + ISNULL(i.PESSOA, N'')
                    + N': pendência que bloqueia a baixa (' + b.MOTIVO + N')'
                    + CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LIBERAR_PENDENCIA') = 1 THEN N'. Para liberar, informe a justificativa.'
                           ELSE N'. Resolva a pendência ou peça a quem pode liberar.' END, 400),
               i.ID_PARCELA, 'itens'
        FROM #I i
        CROSS APPLY FIN.fn_FIN_Pendencia_Bloqueia(i.ID_LANCAMENTO, i.ID_PARCELA) b
        WHERE b.BLOQUEIA = 1;

        -- desconto acima do limite (só a receber)
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'DESCONTO_LIMITE',
               CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'DESCONTO_LIMITE') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
               N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N': desconto de ' + FORMAT(i.DESCONTO, 'N2', 'pt-BR')
               + N' passa do limite de ' + FORMAT(i.DESC_LIMITE, 'N2', 'pt-BR')
               + CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'DESCONTO_LIMITE') = 1 THEN N'. Informe o motivo.' ELSE N'. Peça a quem pode dar desconto maior.' END,
               i.ID_PARCELA, 'itens'
        FROM #I i
        WHERE i.DESC_LIMITE IS NOT NULL AND i.DESCONTO > i.DESC_LIMITE;

        -- avisos
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'ENCARGO_AJUSTADO', 'AVISO',
               N'Parcela ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD) + N': juros e multa informados ('
               + FORMAT(i.JUROS + i.MULTA, 'N2', 'pt-BR') + N') diferentes do calculado (' + FORMAT(i.SUG_JUROS + i.SUG_MULTA, 'N2', 'pt-BR') + N').',
               i.ID_PARCELA, 'itens'
        FROM #I i
        WHERE i.CALCULA = 1 AND i.JUROS + i.MULTA <> i.SUG_JUROS + i.SUG_MULTA;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'CONTA_OUTRA_EMPRESA', 'AVISO', N'A conta escolhida é de outra empresa do grupo que não a do lançamento.', 'idConta'
        FROM #I i WHERE i.ID_EMPRESA <> @IdEmpresaConta;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT TOP 1 'PAGTO_ANTES_EMISSAO', 'AVISO',
               N'A data ' + CASE @Tipo WHEN 'P' THEN N'do pagamento' ELSE N'do recebimento' END + N' é anterior à emissão do lançamento ('
               + CONVERT(NVARCHAR(10), i.DT_EMISSAO, 103) + N').', i.ID_PARCELA, 'dtPagamento'
        FROM #I i WHERE @DtPagamento < i.DT_EMISSAO ORDER BY i.ORDEM;

        ---------------------------------------------------------------------
        -- 3) Resultado das regras
        ---------------------------------------------------------------------
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID,
                   CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF (EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Pendente = 0 THEN N'Nada a confirmar.'
                             WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5
                                  THEN N'Informe o motivo (justificativa) para gravar a baixa.'
                             ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE,
                   @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- 4) Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @N       = (SELECT COUNT(*) FROM #I);
        SELECT @Liquido = SUM(i.PRINCIPAL + i.JUROS + i.MULTA + i.CORRECAO - i.DESCONTO - i.ABATIMENTO - i.RETENCAO), @Tarifa = SUM(i.TARIFA) FROM #I i;
        SET @Historico = LEFT(CASE @Tipo WHEN 'P' THEN N'Pagamento' ELSE N'Recebimento' END
                         + CASE WHEN @N = 1 THEN (SELECT N' - ' + ISNULL(i.PESSOA, N'') + N' - parc. ' + CONVERT(NVARCHAR(5), i.NUMERO) + N'/' + CONVERT(NVARCHAR(5), i.QTD)
                                                  + CASE WHEN i.DOCUMENTO <> N'' THEN N' - doc. ' + i.DOCUMENTO ELSE N'' END FROM #I i)
                                ELSE N' de ' + CONVERT(NVARCHAR(10), @N) + N' parcelas' END, 200);

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'BAIXA', @Descricao = @Historico,
             @TabelaReferencia = N'FIN.Baixa', @IdLote = @IdLote OUTPUT;

        -- trava as parcelas e confere o saldo de novo (concorrência)
        IF EXISTS (SELECT 1 FROM #I i INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = i.ID_PARCELA
                   WHERE p.SALDO < i.PRINCIPAL OR p.SITUACAO = 'CANCELADA')
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Uma das parcelas foi alterada por outra pessoa. Abra a baixa de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @Liquido <> 0
        BEGIN
            INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_LOTE, USUARIO_CRIACAO)
            VALUES (@IdConta, @DtPagamento, CASE @Tipo WHEN 'P' THEN -@Liquido ELSE @Liquido END, 'BAIXA', @Historico, @Documento, @IdLote, ISNULL(@Usuario, N'sistema'));
            SET @IdMovimento = SCOPE_IDENTITY();
        END;

        IF @Tarifa > 0
            INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_LOTE, USUARIO_CRIACAO)
            VALUES (@IdConta, @DtPagamento, -@Tarifa, 'TARIFA', LEFT(N'Tarifa - ' + @Historico, 200), @Documento, @IdLote, ISNULL(@Usuario, N'sistema'));

        DECLARE @Ids TABLE (ID_BAIXA BIGINT NOT NULL, ID_PARCELA BIGINT NOT NULL);

        INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL, JUROS, MULTA, CORRECAO, DESCONTO, ABATIMENTO,
                               TARIFA, RETENCAO, ID_MOVIMENTO, COMPENSADO, OBSERVACAO, ID_LOTE, USUARIO_CRIACAO)
        OUTPUT inserted.ID_BAIXA, inserted.ID_PARCELA INTO @Ids (ID_BAIXA, ID_PARCELA)
        SELECT i.ID_PARCELA, @DtPagamento, @IdConta, @Forma, i.PRINCIPAL, i.JUROS, i.MULTA, i.CORRECAO, i.DESCONTO, i.ABATIMENTO,
               i.TARIFA, i.RETENCAO, @IdMovimento, CASE WHEN @Forma = 'CHEQUE' THEN 0 ELSE 1 END, @Observacao, @IdLote, ISNULL(@Usuario, N'sistema')
        FROM #I i
        ORDER BY i.ORDEM;

        UPDATE i SET i.ID_BAIXA = d.ID_BAIXA FROM #I i INNER JOIN @Ids d ON d.ID_PARCELA = i.ID_PARCELA;
        SELECT TOP 1 @IdPrimeira = i.ID_BAIXA FROM #I i ORDER BY i.ORDEM;

        -- avisos confirmados e motivos (na baixa da parcela citada; os gerais na primeira)
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Baixa', ISNULL(i.ID_BAIXA, @IdPrimeira), r.CODIGO, r.NIVEL, r.MENSAGEM,
               CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END, r.ID_REFERENCIA, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r
        LEFT JOIN #I i ON i.ID_PARCELA = r.ID_REFERENCIA
        WHERE r.NIVEL IN ('AVISO', 'MOTIVO');

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @N;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @N = 1 THEN CASE @Tipo WHEN 'P' THEN N'Pagamento gravado.' ELSE N'Recebimento gravado.' END
                         ELSE CONVERT(NVARCHAR(10), @N) + CASE @Tipo WHEN 'P' THEN N' pagamentos gravados.' ELSE N' recebimentos gravados.' END END AS NVARCHAR(400)) AS MENSAGEM,
               @IdPrimeira AS ID, @IdMovimento AS ID_MOVIMENTO, @IdLote AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #I;
        DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #I;
            DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a baixa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_MOVIMENTO, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Inclui (@IdLancamento NULL) ou altera um lançamento a pagar (P)
                ou a receber (R) com as suas parcelas (telas Contas a pagar e
                Contas a receber, etapa 04f). Tudo-ou-nada.
                @Parcelas: JSON [{"id":null|ID_PARCELA,"vencimento":"aaaa-mm-dd",
                "valor":100.00,"idContaPrevista":null}]; a numeração é refeita
                pela ordem de vencimento. Parcela existente fora da lista é
                retirada (só sem nenhuma baixa, nem estornada). Empresa vem do centro de custo.
                Proteções contra erro de digitação (P17), conferidas aqui e na
                prévia (@SomenteConferir = 1, usada por FIN_Lancamento_Conferir):
                  BLOQUEIO  não grava (fixos: parceiro/centro/conta inativos,
                            mês fechado de conta contábil, trava de datas sem a
                            permissão LANCAR_RETROATIVO; e as regras FIN_REGRA_*
                            com BLOQUEIO, CENTRO_ENCERRADO_BLOQUEIA = S);
                  MOTIVO    trava de datas para quem tem LANCAR_RETROATIVO:
                            grava só com @MotivoRetroativo;
                  AVISO     grava só se o código vier em @AvisosConfirmados
                            (lista separada por vírgula).
                Avisos confirmados e motivos ficam em SIS.Aviso_Confirmado.
                Em alteração, cada regra só olha o que mudou. Com baixa, ficam
                travados o parceiro, o valor total e as parcelas com baixa.
                Duplicidade de documento: só documento com número (no Access o
                campo também guardava textos como "Pis, Cofins e CSLL").
                @MarcarTipoParceiro = 1: marca o tipo Fornecedor (P) ou Cliente
                (R) no parceiro (resposta ao aviso TIPO_PARCEIRO).
                Permissão: INCLUIR ou ALTERAR em FIN_PAGAR / FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, PENDENTE (há avisos a
                confirmar ou motivo a informar) e AVISOS (JSON: codigo, nivel,
                mensagem, idReferencia, campo).
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (26/11/2026) - Etapa 04f2b: integração em branco vale COMPLETA (a API
                        manda texto vazio quando a ficha não informa).

    v1.2 (27/11/2026) - Etapa 04g4: só a baixa viva (não estornada) trava
                        parceiro, valor total e parcela (fn_FIN_Parcela_Baixa_Viva);
                        parcela só com baixa estornada muda, mas não sai.
    v1.3 (05/12/2026) - P02b2: lançamento gerado pelas ocorrências mensais
                        (ORIGEM = RECORRENTE) pode ser alterado na ficha; valor ou
                        vencimento mudado à mão marca o mês (ALTERADO_MANUAL em
                        FIN.Ocorrencia_Geracao) para o "Atualiza valor" não mexer.
    v1.4 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = 2, @Tipo = 'P', @IdCentroCusto = 1, @IdPessoa = 1, @IdPlanoConta = 1,
    --      @DtEmissao = '2026-11-25', @ValorTotal = 100, @Parcelas = N'[{"vencimento":"2026-12-10","valor":100}]', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Gravar]
    @IdUsuario           INT,
    @IdLancamento        BIGINT          = NULL,
    @Tipo                CHAR(1)         = NULL,
    @IdCentroCusto       INT             = NULL,
    @IdPessoa            INT             = NULL,
    @IdPlanoConta        INT             = NULL,
    @IdHistoricoPadrao   INT             = NULL,
    @Documento           NVARCHAR(40)    = NULL,
    @DtEmissao           DATE            = NULL,
    @DtCompetencia       DATE            = NULL,
    @Historico           NVARCHAR(200)   = NULL,
    @Observacao          NVARCHAR(2000)  = NULL,
    @ValorTotal          DECIMAL(18,2)   = NULL,
    @Previsao            BIT             = 0,
    @Integracao          VARCHAR(12)     = NULL,
    @Parcelas            NVARCHAR(MAX)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @MotivoRetroativo    NVARCHAR(400)   = NULL,
    @MarcarTipoParceiro  BIT             = 0,
    @SomenteConferir     BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Item         VARCHAR(40);
    DECLARE @Hoje         DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Novo         BIT;
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @Nivel        VARCHAR(12);
    DECLARE @N            INT;
    DECLARE @Meses        INT;
    DECLARE @V            DECIMAL(18,6);
    DECLARE @Soma         DECIMAL(18,2);
    DECLARE @IdEmpresa    INT;
    DECLARE @TemBaixa     BIT = 0;
    DECLARE @PodeRetro    BIT = 0;
    DECLARE @IdTipoMarcar INT;
    DECLARE @IdTipoNA     INT;

    -- valores atuais (alteração)
    DECLARE @aTipo CHAR(1), @aCentro INT, @aPessoa INT, @aPlano INT, @aDocumento NVARCHAR(40), @aEmissao DATE,
            @aCompetencia DATE, @aValor DECIMAL(18,2), @aOrigem VARCHAR(15), @aSituacao VARCHAR(10), @aEmpresa INT;
    DECLARE @MudouPessoa BIT = 1, @MudouPlano BIT = 1, @MudouCentro BIT = 1, @MudouEmissao BIT = 1,
            @MudouCompetencia BIT = 1, @MudouValor BIT = 1, @MudouDocumento BIT = 1;

    DROP TABLE IF EXISTS #P;
    DROP TABLE IF EXISTS #Regra;
    CREATE TABLE #P (CHAVE INT NOT NULL, ID_PARCELA BIGINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL,
                     ID_CONTA_PREVISTA INT NULL, NUMERO SMALLINT NULL, MUDOU BIT NOT NULL DEFAULT (1));
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Novo               = CASE WHEN @IdLancamento IS NULL THEN 1 ELSE 0 END;
        SET @Documento          = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Historico          = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Observacao         = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Integracao         = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(LTRIM(RTRIM(@Integracao)), ''), 'COMPLETA'))));
        SET @Previsao           = ISNULL(@Previsao, 0);
        SET @MotivoRetroativo   = LTRIM(RTRIM(ISNULL(@MotivoRetroativo, N'')));
        SET @AvisosConfirmados  = UPPER(ISNULL(@AvisosConfirmados, N''));
        SET @MarcarTipoParceiro = ISNULL(@MarcarTipoParceiro, 0);
        SET @SomenteConferir    = ISNULL(@SomenteConferir, 0);

        ---------------------------------------------------------------------
        -- 1) Situação atual (alteração) e permissão
        ---------------------------------------------------------------------
        IF @Novo = 0
        BEGIN
            SELECT @aTipo = l.TIPO, @aCentro = l.ID_CENTRO_CUSTO, @aPessoa = l.ID_PESSOA, @aPlano = l.ID_PLANO_CONTA,
                   @aDocumento = l.DOCUMENTO, @aEmissao = l.DT_EMISSAO, @aCompetencia = l.DT_COMPETENCIA, @aValor = l.VALOR_TOTAL,
                   @aOrigem = l.ORIGEM, @aSituacao = l.SITUACAO, @aEmpresa = l.ID_EMPRESA
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento;

            IF @aTipo IS NULL
                SET @Recusa = N'Lançamento não encontrado.';
            ELSE
                SET @Tipo = @aTipo;

            -- só baixa viva (não estornada) trava o lançamento (04g4)
            IF EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
                SET @TemBaixa = 1;
        END;

        SET @Tipo = UPPER(ISNULL(@Tipo, ''));
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' WHEN 'R' THEN 'FIN_RECEBER' ELSE '' END;

        IF @Recusa = N'' AND @Item = ''
            SET @Recusa = N'Informe se o lançamento é a pagar ou a receber.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, CASE WHEN @Novo = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para ' + CASE WHEN @Novo = 1 THEN N'incluir' ELSE N'alterar' END
                        + N' contas a ' + CASE @Tipo WHEN 'P' THEN N'pagar.' ELSE N'receber.' END;
        IF @Recusa = N'' AND @Novo = 0 AND SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', @IdLancamento) = 1
            SET @Recusa = N'O lançamento está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).';
        IF @Recusa = N'' AND @Novo = 0 AND @aSituacao = 'CANCELADO'
            SET @Recusa = N'O lançamento está cancelado e não pode ser alterado.';
        IF @Recusa = N'' AND @Novo = 0 AND @aOrigem NOT IN ('MANUAL', 'MIGRACAO', 'RECORRENTE')
            SET @Recusa = N'Este lançamento foi gerado por outra rotina (' + CONVERT(NVARCHAR(15), @aOrigem) + N'): altere pela tela de origem.';

        ---------------------------------------------------------------------
        -- 2) Campos do documento
        ---------------------------------------------------------------------
        IF @Recusa = N'' AND @IdCentroCusto IS NULL AND (@Novo = 1 OR @aCentro IS NOT NULL)
            SET @Recusa = N'Escolha o centro de custo (obra ou setor).';
        IF @Recusa = N'' AND @IdPessoa IS NULL AND (@Novo = 1 OR @aPessoa IS NOT NULL)
            SET @Recusa = N'Escolha o parceiro (' + CASE @Tipo WHEN 'P' THEN N'fornecedor' ELSE N'cliente' END + N').';
        IF @Recusa = N'' AND @IdPlanoConta IS NULL AND (@Novo = 1 OR @aPlano IS NOT NULL)
            SET @Recusa = N'Escolha a conta do plano de contas.';
        IF @Recusa = N'' AND @DtEmissao IS NULL
            SET @Recusa = N'Informe a data de emissão do documento.';
        IF @Recusa = N'' AND @DtEmissao NOT BETWEEN '1990-01-01' AND '2099-12-31'
            SET @Recusa = N'Data de emissão inválida: confira o ano.';
        IF @Recusa = N'' AND ISNULL(@ValorTotal, 0) <= 0
            SET @Recusa = N'Informe o valor total (maior que zero).';
        IF @Recusa = N'' AND @Integracao NOT IN ('COMPLETA', 'SO_CONTABIL', 'NENHUMA')
            SET @Recusa = N'Integração inválida.';
        IF @Recusa = N'' AND @IdHistoricoPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM FIN.Historico_Padrao h WHERE h.ID_HISTORICO_PADRAO = @IdHistoricoPadrao AND h.ATIVO = 1)
            SET @Recusa = N'O histórico padrão escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdCentroCusto IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto)
            SET @Recusa = N'Centro de custo não encontrado.';
        IF @Recusa = N'' AND @IdPessoa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa)
            SET @Recusa = N'Parceiro não encontrado.';
        IF @Recusa = N'' AND @IdPlanoConta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta c WHERE c.ID_PLANO_CONTA = @IdPlanoConta)
            SET @Recusa = N'Conta do plano não encontrada.';

        IF @DtEmissao IS NOT NULL
            SET @DtCompetencia = DATEFROMPARTS(YEAR(ISNULL(@DtCompetencia, @DtEmissao)), MONTH(ISNULL(@DtCompetencia, @DtEmissao)), 1);
        SELECT @IdEmpresa = c.ID_EMPRESA FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto;
        SET @IdEmpresa = ISNULL(@IdEmpresa, @aEmpresa);
        IF @Recusa = N'' AND @IdEmpresa IS NULL
            SET @Recusa = N'Escolha o centro de custo (a empresa vem dele).';

        IF @Novo = 0
        BEGIN
            SET @MudouPessoa      = CASE WHEN ISNULL(@IdPessoa, 0)      = ISNULL(@aPessoa, 0)  THEN 0 ELSE 1 END;
            SET @MudouPlano       = CASE WHEN ISNULL(@IdPlanoConta, 0)  = ISNULL(@aPlano, 0)   THEN 0 ELSE 1 END;
            SET @MudouCentro      = CASE WHEN ISNULL(@IdCentroCusto, 0) = ISNULL(@aCentro, 0)  THEN 0 ELSE 1 END;
            SET @MudouEmissao     = CASE WHEN @DtEmissao = @aEmissao         THEN 0 ELSE 1 END;
            SET @MudouCompetencia = CASE WHEN @DtCompetencia = @aCompetencia THEN 0 ELSE 1 END;
            SET @MudouValor       = CASE WHEN @ValorTotal = @aValor          THEN 0 ELSE 1 END;
            SET @MudouDocumento   = CASE WHEN @Documento = ISNULL(@aDocumento, N'') COLLATE Latin1_General_CI_AI THEN 0 ELSE 1 END;
        END;

        IF @Recusa = N'' AND @TemBaixa = 1 AND @MudouPessoa = 1
            SET @Recusa = N'O lançamento já tem pagamento ou recebimento: o parceiro não pode mudar.';
        IF @Recusa = N'' AND @TemBaixa = 1 AND @MudouValor = 1
            SET @Recusa = N'O lançamento já tem pagamento ou recebimento: o valor total não pode mudar (ajuste só as parcelas em aberto).';

        ---------------------------------------------------------------------
        -- 3) Parcelas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Parcelas';
        IF @Recusa = N'' AND (ISNULL(@Parcelas, N'') = N'' OR ISJSON(@Parcelas) = 0)
            SET @Recusa = N'Informe ao menos uma parcela (use "Gerar parcelas").';

        IF @Recusa = N''
        BEGIN
            INSERT INTO #P (CHAVE, ID_PARCELA, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA)
            SELECT CONVERT(INT, k.[key]), j.id, TRY_CONVERT(DATE, j.vencimento, 23), j.valor, j.idContaPrevista
            FROM OPENJSON(@Parcelas) k
            CROSS APPLY OPENJSON(k.value) WITH (id BIGINT '$.id', vencimento VARCHAR(10) '$.vencimento',
                                                valor DECIMAL(18,2) '$.valor', idContaPrevista INT '$.idContaPrevista') j
            WHERE k.[type] = 5;

            SET @N    = (SELECT COUNT(*) FROM #P);
            SET @Soma = (SELECT ISNULL(SUM(x.VALOR), 0) FROM #P x);

            IF @N = 0
                SET @Recusa = N'Informe ao menos uma parcela (use "Gerar parcelas").';
            ELSE IF @N > 480
                SET @Recusa = N'No máximo 480 parcelas por lançamento.';
            ELSE IF EXISTS (SELECT 1 FROM #P WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO NOT BETWEEN '1990-01-01' AND '2099-12-31')
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), CHAVE + 1) FROM #P
                                              WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO NOT BETWEEN '1990-01-01' AND '2099-12-31' ORDER BY CHAVE)
                            + N': informe um vencimento válido.';
            ELSE IF EXISTS (SELECT 1 FROM #P WHERE ISNULL(VALOR, 0) <= 0)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), CHAVE + 1) FROM #P WHERE ISNULL(VALOR, 0) <= 0 ORDER BY CHAVE)
                            + N': informe um valor maior que zero.';
            ELSE IF @Soma <> @ValorTotal
                SET @Recusa = N'A soma das parcelas (' + SIS.fn_SIS_Formatar_Moeda(@Soma)
                            + N') é diferente do valor total (' + SIS.fn_SIS_Formatar_Moeda(@ValorTotal) + N').';
            ELSE IF EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA IS NOT NULL
                              AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = x.ID_PARCELA AND p.ID_LANCAMENTO = ISNULL(@IdLancamento, 0)))
                SET @Recusa = N'Parcela de outro lançamento na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT x.ID_PARCELA FROM #P x WHERE x.ID_PARCELA IS NOT NULL GROUP BY x.ID_PARCELA HAVING COUNT(*) > 1)
                SET @Recusa = N'Parcela repetida na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT 1 FROM #P x WHERE x.ID_CONTA_PREVISTA IS NOT NULL
                              AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = x.ID_CONTA_PREVISTA AND c.DT_EXCLUSAO IS NULL
                                                AND (c.ATIVO = 1 OR EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = x.ID_PARCELA AND p.ID_CONTA_PREVISTA = c.ID_CONTA))))
                SET @Recusa = N'A conta bancária prevista de uma parcela não existe ou está desativada.';
        END;

        IF @Recusa = N'' AND @Novo = 0
        BEGIN
            UPDATE x
               SET x.MUDOU = CASE WHEN p.DT_VENCIMENTO = x.DT_VENCIMENTO AND p.VALOR = x.VALOR THEN 0 ELSE 1 END
            FROM #P x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = x.ID_PARCELA;

            -- parcelas com baixa viva: não mudam e não saem
            IF EXISTS (SELECT 1 FROM FIN.Parcela p
                       WHERE p.ID_LANCAMENTO = @IdLancamento
                         AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA))
                         AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA AND x.MUDOU = 0))
                SET @Recusa = N'Parcela com pagamento ou recebimento não pode mudar de vencimento ou valor, nem ser retirada.';
            -- parcela só com baixa estornada: pode mudar, mas não sai (guarda o histórico)
            ELSE IF EXISTS (SELECT 1 FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO = @IdLancamento
                              AND EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA)
                              AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA))
                SET @Recusa = N'Parcela com baixa estornada não pode ser retirada (guarda o histórico); mude o vencimento ou o valor dela.';
        END;

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
                   CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        WITH n AS (SELECT x.NUMERO, ROW_NUMBER() OVER (ORDER BY x.DT_VENCIMENTO, x.CHAVE) AS NOVO FROM #P x)
        UPDATE n SET n.NUMERO = n.NOVO;

        ---------------------------------------------------------------------
        -- 4) Regras (P17)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';
        SET @PodeRetro = SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO');

        -- cadastros inativos (bloqueio fixo)
        IF @MudouPessoa = 1 AND @IdPessoa IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND (p.ATIVO = 0 OR p.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('PARCEIRO_INATIVO', 'BLOQUEIO', N'O parceiro escolhido está desativado ou na lixeira.', 'idPessoa');
        IF @MudouCentro = 1 AND @IdCentroCusto IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND (c.ATIVO = 0 OR c.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CENTRO_INATIVO', 'BLOQUEIO', N'O centro de custo escolhido está desativado ou na lixeira.', 'idCentroCusto');
        IF @MudouPlano = 1 AND @IdPlanoConta IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta c ON c.ID_PLANO_CONTA = v.ID_PLANO_CONTA
                       WHERE v.ID_PLANO_CONTA = @IdPlanoConta AND (v.ATIVO_EFETIVO = 0 OR c.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta do plano escolhida está desativada ou na lixeira.', 'idPlanoConta');

        -- centro de custo encerrado
        IF (@MudouCentro = 1 OR @MudouEmissao = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'CENTRO_ENCERRADO', CASE WHEN ISNULL(SIS.fn_SIS_Parametro_SN('CENTRO_ENCERRADO_BLOQUEIA'), 1) = 1 THEN 'BLOQUEIO' ELSE 'AVISO' END,
                   N'O centro de custo ' + CONVERT(NVARCHAR(20), c.CODIGO) + N' foi encerrado em ' + CONVERT(NVARCHAR(10), c.DT_ENCERRAMENTO, 103) + N'.', 'idCentroCusto'
            FROM CAD.Centro_Custo c
            WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND c.DT_ENCERRAMENTO <= @DtEmissao;

        -- mês fechado (só conta contábil; olha o mês novo e, na alteração, o atual)
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES))
               + N' está fechado para a empresa ' + ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) + N' (conta contábil).', 'dtCompetencia'
        FROM (SELECT @IdEmpresa AS EMP, @DtCompetencia AS MES, @IdPlanoConta AS PLANO
              UNION ALL SELECT @aEmpresa, @aCompetencia, @aPlano WHERE @Novo = 0) x
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = x.EMP AND m.MES = x.MES AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = x.PLANO AND pc.CONTABIL = 1
        INNER JOIN CAD.Empresa e      ON e.ID_EMPRESA = x.EMP
        ORDER BY m.MES;

        -- trava de datas (bloqueio, ou motivo para quem tem LANCAR_RETROATIVO)
        IF @MudouEmissao = 1 AND FIN.fn_FIN_Data_Recusa('EMISSAO', @DtEmissao) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_EMISSAO', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END, FIN.fn_FIN_Data_Recusa('EMISSAO', @DtEmissao), 'dtEmissao');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'DATA_VENCIMENTO', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
               N'Parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N': ' + FIN.fn_FIN_Data_Recusa('VENCIMENTO', x.DT_VENCIMENTO), 'parcelas'
        FROM #P x
        WHERE x.MUDOU = 1 AND FIN.fn_FIN_Data_Recusa('VENCIMENTO', x.DT_VENCIMENTO) <> N''
        ORDER BY x.NUMERO;

        -- data a confirmar (dentro do permitido, mas distante de hoje)
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_DATA_AVISO_DIAS'), 3);
        IF @MudouEmissao = 1 AND ABS(DATEDIFF(DAY, @Hoje, @DtEmissao)) > @N AND NOT EXISTS (SELECT 1 FROM #Regra WHERE CODIGO = 'DATA_EMISSAO')
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_CONFIRMAR', 'AVISO', N'Confirma a data de emissão ' + CONVERT(NVARCHAR(10), @DtEmissao, 103) + N'?', 'dtEmissao');
        IF NOT EXISTS (SELECT 1 FROM #Regra WHERE CODIGO IN ('DATA_VENCIMENTO', 'DATA_CONFIRMAR'))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'DATA_CONFIRMAR', 'AVISO',
                   N'Confirma o vencimento ' + CONVERT(NVARCHAR(10), x.DT_VENCIMENTO, 103) + N' (parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N', já passado)?', 'parcelas'
            FROM #P x
            WHERE x.MUDOU = 1 AND x.DT_VENCIMENTO < DATEADD(DAY, -@N, @Hoje)
            ORDER BY x.NUMERO;

        -- vencimento antes da emissão
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_VENC_ANTES_EMISSAO');
        IF @Nivel <> 'NAO'
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'VENC_ANTES_EMISSAO', @Nivel,
                   N'A parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N' vence em ' + CONVERT(NVARCHAR(10), x.DT_VENCIMENTO, 103)
                   + N', antes da emissão (' + CONVERT(NVARCHAR(10), @DtEmissao, 103) + N').', 'parcelas'
            FROM #P x
            WHERE (x.MUDOU = 1 OR @MudouEmissao = 1) AND x.DT_VENCIMENTO < @DtEmissao
            ORDER BY x.NUMERO;

        -- competência distante da emissão
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_COMPETENCIA_DISTANTE');
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_COMPETENCIA_MESES'), 3);
        SET @Meses = ABS(DATEDIFF(MONTH, @DtEmissao, @DtCompetencia));
        IF @Nivel <> 'NAO' AND (@MudouEmissao = 1 OR @MudouCompetencia = 1) AND @Meses > @N
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('COMPETENCIA_DISTANTE', @Nivel,
                    N'A competência ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(@DtCompetencia)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(@DtCompetencia))
                    + N' está a ' + CONVERT(NVARCHAR(5), @Meses) + N' meses da emissão.', 'dtCompetencia');

        -- mesmo parceiro e mesmo documento (só documento com número)
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO');
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL AND @Documento LIKE N'%[0-9]%' AND (@MudouDocumento = 1 OR @MudouPessoa = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT TOP 1 'DUPLIC_DOCUMENTO', @Nivel,
                   N'O documento ' + l.DOCUMENTO + N' deste parceiro já foi lançado (nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO)
                   + N', emissão ' + CONVERT(NVARCHAR(10), l.DT_EMISSAO, 103) + N', ' + SIS.fn_SIS_Formatar_Moeda(l.VALOR_TOTAL) + N').',
                   l.ID_LANCAMENTO, 'documento'
            FROM FIN.Lancamento l WITH (NOLOCK)
            WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
              AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
            ORDER BY l.DT_EMISSAO DESC, l.ID_LANCAMENTO DESC;

        -- possível duplicidade: mesmo parceiro, mesmo valor de parcela, vencimento próximo
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_VALOR');
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_DUPLIC_VALOR_DIAS'), 5);
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT TOP 1 'DUPLIC_VALOR', @Nivel,
                   N'Possível duplicidade: o lançamento nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO) + N' deste parceiro tem parcela de '
                   + SIS.fn_SIS_Formatar_Moeda(p.VALOR) + N' com vencimento em ' + CONVERT(NVARCHAR(10), p.DT_VENCIMENTO, 103) + N'.',
                   l.ID_LANCAMENTO, 'parcelas'
            FROM #P x
            INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.VALOR = x.VALOR AND p.SITUACAO <> 'CANCELADA'
                                                     AND p.DT_VENCIMENTO BETWEEN DATEADD(DAY, -@N, x.DT_VENCIMENTO) AND DATEADD(DAY, @N, x.DT_VENCIMENTO)
            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE (x.MUDOU = 1 OR @MudouPessoa = 1)
              AND l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
              AND NOT EXISTS (SELECT 1 FROM #Regra r WHERE r.CODIGO = 'DUPLIC_DOCUMENTO' AND r.ID_REFERENCIA = l.ID_LANCAMENTO)
            ORDER BY ABS(DATEDIFF(DAY, x.DT_VENCIMENTO, p.DT_VENCIMENTO)), l.ID_LANCAMENTO DESC;

        -- valor fora do padrão (média do mesmo parceiro e conta do plano)
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_VALOR_FORA_PADRAO');
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL AND @IdPlanoConta IS NOT NULL AND (@MudouValor = 1 OR @MudouPessoa = 1 OR @MudouPlano = 1)
        BEGIN
            SET @V     = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_VALOR_FORA_PADRAO_VEZES'), 3);
            SET @N     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_VALOR_FORA_PADRAO_MIN_HIST'), 3);
            SET @Meses = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_VALOR_FORA_PADRAO_MESES'), 12);
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'VALOR_FORA_PADRAO', @Nivel,
                   N'O valor ' + SIS.fn_SIS_Formatar_Moeda(@ValorTotal) + N' é ' + CONVERT(NVARCHAR(20), CAST(ROUND(@ValorTotal / NULLIF(h.MEDIA, 0), 1) AS DECIMAL(18,1)))
                   + N' vezes a média (' + SIS.fn_SIS_Formatar_Moeda(CAST(h.MEDIA AS DECIMAL(18,2))) + N') dos últimos ' + CONVERT(NVARCHAR(10), h.QTD)
                   + N' lançamentos deste parceiro nesta conta.', 'valorTotal'
            FROM (SELECT COUNT(*) AS QTD, AVG(l.VALOR_TOTAL) AS MEDIA
                  FROM FIN.Lancamento l WITH (NOLOCK)
                  WHERE l.ID_PESSOA = @IdPessoa AND l.ID_PLANO_CONTA = @IdPlanoConta AND l.TIPO = @Tipo
                    AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
                    AND l.DT_EMISSAO >= DATEADD(MONTH, -@Meses, @DtEmissao)
                    AND l.DT_EMISSAO <= @DtEmissao) h
            WHERE h.QTD >= @N AND h.MEDIA > 0 AND @ValorTotal > h.MEDIA * @V;
        END;

        -- parceiro sem o tipo Fornecedor / Cliente
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_PARCEIRO');
        IF @Nivel <> 'NAO' AND @MudouPessoa = 1 AND @MarcarTipoParceiro = 0
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0)))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('TIPO_PARCEIRO', @Nivel, N'O parceiro não está marcado como ' + CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END + N'.', 'idPessoa');

        -- conta de receita no a pagar, ou de despesa no a receber
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_CONTA');
        IF @Nivel <> 'NAO' AND @MudouPlano = 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'TIPO_CONTA', @Nivel,
                   N'A conta ' + CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO + N' é de ' + CASE v.TIPO WHEN 'RECEITA' THEN N'receita' ELSE N'despesa' END
                   + N' e o lançamento é a ' + CASE @Tipo WHEN 'P' THEN N'pagar.' ELSE N'receber.' END, 'idPlanoConta'
            FROM CAD.vw_CAD_Plano_Conta v
            WHERE v.ID_PLANO_CONTA = @IdPlanoConta AND ((@Tipo = 'P' AND v.TIPO = 'RECEITA') OR (@Tipo = 'R' AND v.TIPO = 'DESPESA'));

        ---------------------------------------------------------------------
        -- 5) Resultado das regras
        ---------------------------------------------------------------------
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
                   CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF (EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@MotivoRetroativo) < 5)
           OR EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Pendente = 0 THEN N'Nada a confirmar.'
                             WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@MotivoRetroativo) < 5
                                  THEN N'Data fora da trava de datas: informe o motivo para gravar.'
                             ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM,
                   @IdLancamento AS ID, @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- 6) Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @N = (SELECT COUNT(*) FROM #P);
        SELECT @IdTipoMarcar = t.ID_PARCEIRO_TIPO FROM CAD.Parceiro_Tipo t WHERE t.CODIGO = CASE @Tipo WHEN 'P' THEN 'FORNECEDOR' ELSE 'CLIENTE' END;
        SELECT @IdTipoNA = t.ID_PARCEIRO_TIPO FROM CAD.Parceiro_Tipo t WHERE t.CODIGO = 'NA';

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        -- duplicidade de documento conferida de novo com trava (regra 22)
        IF FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO') = 'BLOQUEIO' AND @IdPessoa IS NOT NULL AND @Documento LIKE N'%[0-9]%'
           AND (@MudouDocumento = 1 OR @MudouPessoa = 1)
           AND EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (UPDLOCK, HOLDLOCK)
                       WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
                         AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0))
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este documento deste parceiro acabou de ser lançado por outra pessoa.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @Novo = 1
        BEGIN
            INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, DOCUMENTO,
                                        DT_EMISSAO, DT_COMPETENCIA, HISTORICO, OBSERVACAO, VALOR_TOTAL, ORIGEM, SITUACAO, PREVISAO,
                                        INTEGRACAO, USUARIO_CRIACAO)
            VALUES (@Tipo, @IdEmpresa, @IdCentroCusto, @IdPessoa, @IdPlanoConta, @IdHistoricoPadrao, ISNULL(@Documento, N''),
                    @DtEmissao, @DtCompetencia, ISNULL(@Historico, N''), ISNULL(@Observacao, N''), ISNULL(@ValorTotal, 0), 'MANUAL', 'ATIVO',
                    ISNULL(@Previsao, 0), ISNULL(@Integracao, 'COMPLETA'), ISNULL(@Usuario, N'sistema'));
            SET @IdLancamento = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE l
               SET l.ID_EMPRESA = @IdEmpresa, l.ID_CENTRO_CUSTO = @IdCentroCusto, l.ID_PESSOA = @IdPessoa, l.ID_PLANO_CONTA = @IdPlanoConta,
                   l.ID_HISTORICO_PADRAO = @IdHistoricoPadrao, l.DOCUMENTO = ISNULL(@Documento, N''), l.DT_EMISSAO = @DtEmissao,
                   l.DT_COMPETENCIA = @DtCompetencia, l.HISTORICO = ISNULL(@Historico, N''), l.OBSERVACAO = ISNULL(@Observacao, N''),
                   l.VALOR_TOTAL = ISNULL(@ValorTotal, 0), l.PREVISAO = ISNULL(@Previsao, 0), l.INTEGRACAO = ISNULL(@Integracao, 'COMPLETA'),
                   l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento;

        -- parcelas: retira as que saíram (sem baixa), acerta as que ficaram, inclui as novas
        DELETE p
        FROM FIN.Parcela p
        WHERE p.ID_LANCAMENTO = @IdLancamento
          AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA)
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA);

        UPDATE p
           SET p.NUMERO = x.NUMERO, p.QTD_PARCELAS = @N, p.DT_VENCIMENTO = x.DT_VENCIMENTO, p.VALOR = x.VALOR,
               p.ID_CONTA_PREVISTA = x.ID_CONTA_PREVISTA,
               p.SITUACAO = CASE WHEN p.SITUACAO = 'CANCELADA' THEN p.SITUACAO
                                 WHEN p.VALOR_BAIXADO = 0 THEN 'ABERTA'
                                 WHEN p.VALOR_BAIXADO >= x.VALOR THEN 'PAGA' ELSE 'PARCIAL' END,
               p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela p
        INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA
        WHERE p.NUMERO <> x.NUMERO OR p.QTD_PARCELAS <> @N OR p.DT_VENCIMENTO <> x.DT_VENCIMENTO OR p.VALOR <> x.VALOR
           OR ISNULL(p.ID_CONTA_PREVISTA, 0) <> ISNULL(x.ID_CONTA_PREVISTA, 0);

        INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR, SITUACAO, ID_CONTA_PREVISTA, USUARIO_CRIACAO)
        SELECT @IdLancamento, ISNULL(x.NUMERO, 1), @N, x.DT_VENCIMENTO, ISNULL(x.VALOR, 0), 'ABERTA', x.ID_CONTA_PREVISTA, ISNULL(@Usuario, N'sistema')
        FROM #P x
        WHERE x.ID_PARCELA IS NULL;

        -- marcar o tipo Fornecedor / Cliente no parceiro (resposta ao aviso)
        IF @MarcarTipoParceiro = 1 AND @IdPessoa IS NOT NULL AND @IdTipoMarcar IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0)))
        BEGIN
            UPDATE pt SET pt.ATIVO = 1, pt.DT_ALTERACAO = SYSDATETIME(), pt.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa_Tipo pt
            WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoMarcar AND pt.ATIVO = 0;

            INSERT INTO CAD.Pessoa_Tipo (ID_PESSOA, ID_PARCEIRO_TIPO, ATIVO, USUARIO_CRIACAO)
            SELECT @IdPessoa, @IdTipoMarcar, 1, ISNULL(@Usuario, N'sistema')
            WHERE NOT EXISTS (SELECT 1 FROM CAD.Pessoa_Tipo pt WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoMarcar);

            UPDATE pt SET pt.ATIVO = 0, pt.DT_ALTERACAO = SYSDATETIME(), pt.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa_Tipo pt
            WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoNA AND pt.ATIVO = 1;

            UPDATE p
               SET p.FORNECEDOR = CASE WHEN @Tipo = 'P' THEN 1 ELSE p.FORNECEDOR END,
                   p.CLIENTE    = CASE WHEN @Tipo = 'R' THEN 1 ELSE p.CLIENTE END,
                   p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa p
            WHERE p.ID_PESSOA = @IdPessoa;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            VALUES (N'FIN.Lancamento', @IdLancamento, 'TIPO_PARCEIRO', 'AVISO',
                    N'Tipo ' + CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END + N' marcado no parceiro.', N'', @IdUsuario, ISNULL(@Usuario, N'sistema'));
        END;

        -- avisos confirmados e motivo da trava de datas
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Lancamento', @IdLancamento, r.CODIGO, r.NIVEL, r.MENSAGEM,
               CASE WHEN r.NIVEL = 'MOTIVO' THEN ISNULL(@MotivoRetroativo, N'') ELSE N'' END, r.ID_REFERENCIA, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r
        WHERE r.NIVEL IN ('AVISO', 'MOTIVO');

        -- P02b2: mês gerado por ocorrência mensal com valor ou vencimento mudado à mão
        -- deixa de ser atualizado pelo "Atualiza valor" (decisão do Celso, 05/12/2026)
        IF @Novo = 0
            UPDATE g
               SET g.ALTERADO_MANUAL = 1, g.DT_ALTERACAO = SYSDATETIME(), g.USUARIO_ALTERACAO = ISNULL(@Usuario, N'sistema')
            FROM FIN.Ocorrencia_Geracao g
            WHERE g.ID_LANCAMENTO = @IdLancamento
              AND g.SITUACAO = 'ATIVA'
              AND g.ALTERADO_MANUAL = 0
              AND (   (SELECT COUNT(*) FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA') <> 1
                   OR EXISTS (SELECT 1 FROM FIN.Parcela p
                              WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA'
                                AND (p.VALOR <> g.VALOR_GERADO OR p.DT_VENCIMENTO <> g.DT_VENCIMENTO_GERADO)));

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Lançamento gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
               CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #P;
        DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o lançamento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Lista das telas Contas a pagar (@Tipo P) e Contas a receber
                (@Tipo R) e da aba Movimentação do Parceiro (@Tipo NULL com
                @IdPessoa: os dois tipos que o usuário pode ver).
                @Visao PARCELA (padrão): uma linha por vencimento.
                @Visao LANCAMENTO: uma linha por lançamento (vencimento = o
                primeiro das parcelas filtradas; valores = todas as parcelas).
                @Situacao: EM_ABERTO (aberta + parcial), ABERTA, PARCIAL, PAGA,
                CANCELADA, VENCIDA (em aberto e vencida), HOJE (em aberto
                vencendo hoje), A_VENCER (em aberto, de amanhã até
                FIN_LISTA_DIAS_A_VENCER dias) ou vazio (todas; sem as
                canceladas quando FIN_LISTA_OCULTA_CANCELADAS = S).
                @CampoData escolhe a data do período (@VencDe/@VencAte):
                VENCIMENTO (padrão), EMISSAO ou COMPETENCIA (mês).
                Filtros opcionais por período, empresa, centro,
                parceiro, conta do plano, lote, documento, texto e valor.
                Paginação (@Pagina, @PorPagina; padrão FIN_LISTA_POR_PAGINA:
                a página é escolhida antes de buscar os detalhes) e
                totais do filtro inteiro em cada linha (TOTAL_*). Não lista o
                que está na lixeira. Permissão: VER em FIN_PAGAR / FIN_RECEBER.
                Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (25/11/2026) - Etapa 04f2a: situações HOJE e A_VENCER, período por
                        emissão ou competência (@CampoData) e canceladas fora
                        de "todas" pelo parâmetro FIN_LISTA_OCULTA_CANCELADAS.
    v1.2 (26/11/2026) - Etapa 04f2c (P27): filtro de pendências (@Pendencia
                        COM, AUTOMATICA, MANUAL, MINHAS, ATRASADA ou BLOQUEIA;
                        @PendenciaCodigo = tipo manual ou regra automática) e
                        colunas QTD_PENDENCIAS, PENDENCIAS (texto), PENDENCIA_
                        BLOQUEIA e PENDENCIA_ATRASADA, calculadas só para as
                        linhas da página (FIN.fn_FIN_Lancamento_Pendencias).
    v1.3 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Listar @IdUsuario = 2, @Tipo = 'R', @Situacao = 'EM_ABERTO';
    -- EXEC FIN.FIN_Lancamento_Listar @IdUsuario = 2, @Tipo = 'P', @Visao = 'LANCAMENTO', @Texto = N'cimento';
    -- EXEC FIN.FIN_Lancamento_Listar @IdUsuario = 2, @Tipo = 'R', @Situacao = 'A_VENCER', @CampoData = 'EMISSAO', @VencDe = '2026-01-01';
    -- EXEC FIN.FIN_Lancamento_Listar @IdUsuario = 2, @Tipo = 'P', @Pendencia = 'COM', @Visao = 'LANCAMENTO';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Listar]
    @IdUsuario      INT,
    @Tipo           CHAR(1)        = NULL,
    @Visao          VARCHAR(12)    = 'PARCELA',
    @Situacao       VARCHAR(12)    = NULL,
    @VencDe         DATE           = NULL,
    @VencAte        DATE           = NULL,
    @CampoData      VARCHAR(12)    = 'VENCIMENTO',
    @IdEmpresa      INT            = NULL,
    @IdCentroCusto  INT            = NULL,
    @IdPessoa       INT            = NULL,
    @IdPlanoConta   INT            = NULL,
    @IdLote         BIGINT         = NULL,
    @IdLancamento   BIGINT         = NULL,
    @Documento      NVARCHAR(40)   = NULL,
    @Texto          NVARCHAR(100)  = NULL,
    @ValorDe        DECIMAL(18,2)  = NULL,
    @ValorAte       DECIMAL(18,2)  = NULL,
    @Ordem          VARCHAR(12)    = 'VENCIMENTO',
    @Pagina         INT            = 1,
    @PorPagina      INT            = NULL,
    @Pendencia      VARCHAR(12)    = NULL,
    @PendenciaCodigo VARCHAR(20)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @VeP        BIT;
    DECLARE @VeR        BIT;
    DECLARE @Hoje       DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Termo      NVARCHAR(102);
    DECLARE @Digitos    VARCHAR(100);
    DECLARE @Linhas     INT = 0;
    DECLARE @TotValor   DECIMAL(18,2) = 0;
    DECLARE @TotBaixado DECIMAL(18,2) = 0;
    DECLARE @TotSaldo   DECIMAL(18,2) = 0;
    DECLARE @DiasAVencer INT;
    DECLARE @OcultaCanc  BIT;

    DROP TABLE IF EXISTS #F;
    DROP TABLE IF EXISTS #G;
    DROP TABLE IF EXISTS #T;
    DROP TABLE IF EXISTS #Pg;
    DROP TABLE IF EXISTS #PendL;

    BEGIN TRY
        SET @Tipo = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Tipo, '')))), '');
        SET @VeP  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @VeR  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        IF (@Tipo = 'P' AND @VeP = 0) OR (@Tipo = 'R' AND @VeR = 0) OR (@Tipo IS NULL AND @VeP = 0 AND @VeR = 0)
            THROW 50001, N'Você não tem permissão para ver estes lançamentos.', 1;
        IF @Tipo IS NOT NULL AND @Tipo NOT IN ('P', 'R')
            THROW 50001, N'Tipo inválido.', 1;

        SET @Visao     = CASE WHEN UPPER(ISNULL(@Visao, '')) = 'LANCAMENTO' THEN 'LANCAMENTO' ELSE 'PARCELA' END;
        SET @Situacao  = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Situacao, '')))), '');
        SET @Ordem     = UPPER(ISNULL(@Ordem, 'VENCIMENTO'));
        SET @CampoData = CASE UPPER(ISNULL(@CampoData, '')) WHEN 'EMISSAO' THEN 'EMISSAO' WHEN 'COMPETENCIA' THEN 'COMPETENCIA' ELSE 'VENCIMENTO' END;
        SET @DiasAVencer = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_DIAS_A_VENCER'), 7);
        IF @DiasAVencer NOT BETWEEN 1 AND 365 SET @DiasAVencer = 7;
        SET @OcultaCanc  = ISNULL(SIS.fn_SIS_Parametro_SN('FIN_LISTA_OCULTA_CANCELADAS'), 1);
        SET @Pagina    = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE @Pagina END;
        SET @PorPagina = ISNULL(@PorPagina, ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 100));
        IF @PorPagina NOT BETWEEN 10 AND 1000 SET @PorPagina = 100;
        SET @Documento = NULLIF(LTRIM(RTRIM(ISNULL(@Documento, N''))), N'');
        SET @Texto     = NULLIF(LTRIM(RTRIM(ISNULL(@Texto, N''))), N'');
        SET @Termo     = N'%' + REPLACE(REPLACE(REPLACE(ISNULL(@Texto, N''), N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @Digitos   = NULLIF(CONVERT(VARCHAR(100), CAD.fn_CAD_Somente_Digitos(ISNULL(@Texto, N''))), '');
        SET @Pendencia       = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Pendencia, '')))), '');
        SET @PendenciaCodigo = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@PendenciaCodigo, '')))), '');
        IF @PendenciaCodigo IS NOT NULL AND @Pendencia IS NULL SET @Pendencia = 'COM';

        SET @EtapaAtual = 'Filtro';
        SELECT p.ID_PARCELA, p.ID_LANCAMENTO, p.NUMERO, p.DT_VENCIMENTO, p.VALOR, p.VALOR_BAIXADO, p.SALDO, l.DT_EMISSAO,
               ISNULL(pe.NOME, N'') AS PESSOA_NOME
        INTO #F
        FROM FIN.Parcela p WITH (NOLOCK)
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN CAD.Pessoa pe    WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        WHERE l.DT_EXCLUSAO IS NULL
          AND ((l.TIPO = 'P' AND @VeP = 1) OR (l.TIPO = 'R' AND @VeR = 1))
          AND (@Tipo IS NULL OR l.TIPO = @Tipo)
          AND ((@Situacao IS NULL AND (@OcultaCanc = 0 OR p.SITUACAO <> 'CANCELADA'))
               OR (@Situacao = 'EM_ABERTO' AND p.SITUACAO IN ('ABERTA', 'PARCIAL'))
               OR (@Situacao = 'VENCIDA'   AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO < @Hoje)
               OR (@Situacao = 'HOJE'      AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO = @Hoje)
               OR (@Situacao = 'A_VENCER'  AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO > @Hoje AND p.DT_VENCIMENTO <= DATEADD(DAY, @DiasAVencer, @Hoje))
               OR p.SITUACAO = @Situacao)
          AND (@VencDe IS NULL
               OR (@CampoData = 'VENCIMENTO'  AND p.DT_VENCIMENTO >= @VencDe)
               OR (@CampoData = 'EMISSAO'     AND l.DT_EMISSAO >= @VencDe)
               OR (@CampoData = 'COMPETENCIA' AND l.DT_COMPETENCIA >= DATEFROMPARTS(YEAR(@VencDe), MONTH(@VencDe), 1)))
          AND (@VencAte IS NULL
               OR (@CampoData = 'VENCIMENTO'  AND p.DT_VENCIMENTO <= @VencAte)
               OR (@CampoData = 'EMISSAO'     AND l.DT_EMISSAO <= @VencAte)
               OR (@CampoData = 'COMPETENCIA' AND l.DT_COMPETENCIA <= @VencAte))
          AND (@IdEmpresa     IS NULL OR l.ID_EMPRESA = @IdEmpresa)
          AND (@IdCentroCusto IS NULL OR l.ID_CENTRO_CUSTO = @IdCentroCusto)
          AND (@IdPessoa      IS NULL OR l.ID_PESSOA = @IdPessoa)
          AND (@IdPlanoConta  IS NULL OR l.ID_PLANO_CONTA = @IdPlanoConta)
          AND (@IdLote        IS NULL OR l.ID_LOTE = @IdLote OR p.ID_LOTE = @IdLote)
          AND (@IdLancamento  IS NULL OR l.ID_LANCAMENTO = @IdLancamento)
          AND (@Documento     IS NULL OR l.DOCUMENTO LIKE @Documento + N'%')
          AND (@ValorDe       IS NULL OR p.VALOR >= @ValorDe)
          AND (@ValorAte      IS NULL OR p.VALOR <= @ValorAte)
          AND (@Texto IS NULL
               OR l.HISTORICO  COLLATE Latin1_General_CI_AI LIKE @Termo
               OR l.DOCUMENTO  COLLATE Latin1_General_CI_AI LIKE @Termo
               OR l.OBSERVACAO COLLATE Latin1_General_CI_AI LIKE @Termo
               OR pe.NOME      COLLATE Latin1_General_CI_AI LIKE @Termo
               OR pe.NOME_FANTASIA COLLATE Latin1_General_CI_AI LIKE @Termo
               OR (@Digitos IS NOT NULL AND LEN(@Digitos) >= 5 AND pe.CPF_CNPJ LIKE @Digitos + '%')
               OR CONVERT(NVARCHAR(20), l.ID_LANCAMENTO) = @Texto)
        OPTION (RECOMPILE);

        -- P27: filtro de pendências (calcula só para os lançamentos que já passaram pelo filtro)
        IF @Pendencia IS NOT NULL
        BEGIN
            SET @EtapaAtual = 'Pendências';
            SELECT DISTINCT l.ID_LANCAMENTO
            INTO #PendL
            FROM (SELECT DISTINCT ID_LANCAMENTO FROM #F) l
            CROSS APPLY FIN.fn_FIN_Lancamento_Pendencias(l.ID_LANCAMENTO) pd
            WHERE (@Pendencia = 'COM'
                   OR (@Pendencia = 'AUTOMATICA' AND pd.ORIGEM = 'AUTOMATICA')
                   OR (@Pendencia = 'MANUAL'     AND pd.ORIGEM = 'MANUAL')
                   OR (@Pendencia = 'MINHAS'     AND pd.ORIGEM = 'MANUAL' AND pd.ID_USUARIO_RESPONSAVEL = @IdUsuario)
                   OR (@Pendencia = 'ATRASADA'   AND pd.ATRASADA = 1)
                   OR (@Pendencia = 'BLOQUEIA'   AND pd.BLOQUEIA_BAIXA = 1))
              AND (@PendenciaCodigo IS NULL OR pd.CODIGO = @PendenciaCodigo)
              -- só os candidatos: em aberto (automáticas) ou com pendência manual aberta
              AND (EXISTS (SELECT 1 FROM FIN.Parcela p2 WITH (NOLOCK) WHERE p2.ID_LANCAMENTO = l.ID_LANCAMENTO AND p2.SITUACAO IN ('ABERTA', 'PARCIAL'))
                   OR EXISTS (SELECT 1 FROM FIN.Lancamento_Pendencia x WITH (NOLOCK) WHERE x.ID_LANCAMENTO = l.ID_LANCAMENTO AND x.SITUACAO = 'ABERTA' AND x.ATIVO = 1));

            DELETE f FROM #F f WHERE NOT EXISTS (SELECT 1 FROM #PendL x WHERE x.ID_LANCAMENTO = f.ID_LANCAMENTO);
        END;

        -- linhas da página primeiro (só com o que já está em #F); detalhes depois, só para elas
        SET @EtapaAtual = 'Página';
        CREATE TABLE #Pg (ORDEM INT NOT NULL, ID_LANCAMENTO BIGINT NOT NULL, ID_PARCELA BIGINT NULL, DT_VENCIMENTO DATE NULL,
                          QTD INT NULL, VALOR DECIMAL(18,2) NULL, BAIXADO DECIMAL(18,2) NULL, SALDO DECIMAL(18,2) NULL,
                          EM_ABERTO INT NULL, CANCELADAS INT NULL, PRIMEIRA_VENCIDA DATE NULL);

        IF @Visao = 'PARCELA'
        BEGIN
            SELECT @Linhas = COUNT(*), @TotValor = ISNULL(SUM(f.VALOR), 0), @TotBaixado = ISNULL(SUM(f.VALOR_BAIXADO), 0), @TotSaldo = ISNULL(SUM(f.SALDO), 0) FROM #F f;

            INSERT INTO #Pg (ORDEM, ID_LANCAMENTO, ID_PARCELA, DT_VENCIMENTO)
            SELECT ROW_NUMBER() OVER (ORDER BY (SELECT 1)), x.ID_LANCAMENTO, x.ID_PARCELA, x.DT_VENCIMENTO
            FROM (SELECT f.ID_LANCAMENTO, f.ID_PARCELA, f.DT_VENCIMENTO, f.VALOR, f.PESSOA_NOME, f.DT_EMISSAO, f.NUMERO
                  FROM #F f
                  ORDER BY CASE WHEN @Ordem = 'VALOR'    THEN f.VALOR END DESC,
                           CASE WHEN @Ordem = 'PARCEIRO' THEN f.PESSOA_NOME END,
                           CASE WHEN @Ordem = 'EMISSAO'  THEN f.DT_EMISSAO END DESC,
                           f.DT_VENCIMENTO, f.ID_LANCAMENTO, f.NUMERO
                  OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY) x;
        END
        ELSE
        BEGIN
            SELECT g.ID_LANCAMENTO, MIN(g.DT_VENCIMENTO) AS DT_VENCIMENTO, MAX(g.PESSOA_NOME) AS PESSOA_NOME, MAX(g.DT_EMISSAO) AS DT_EMISSAO
            INTO #G
            FROM #F g
            GROUP BY g.ID_LANCAMENTO;

            SELECT p.ID_LANCAMENTO, COUNT(*) AS QTD, SUM(p.VALOR) AS VALOR, SUM(p.VALOR_BAIXADO) AS BAIXADO, SUM(p.SALDO) AS SALDO,
                   SUM(CASE WHEN p.SITUACAO IN ('ABERTA', 'PARCIAL') THEN 1 ELSE 0 END) AS EM_ABERTO,
                   SUM(CASE WHEN p.SITUACAO = 'CANCELADA' THEN 1 ELSE 0 END) AS CANCELADAS,
                   MIN(CASE WHEN p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO < @Hoje THEN p.DT_VENCIMENTO END) AS PRIMEIRA_VENCIDA
            INTO #T
            FROM FIN.Parcela p WITH (NOLOCK)
            INNER JOIN #G g ON g.ID_LANCAMENTO = p.ID_LANCAMENTO
            GROUP BY p.ID_LANCAMENTO;

            SELECT @Linhas = COUNT(*), @TotValor = ISNULL(SUM(t.VALOR), 0), @TotBaixado = ISNULL(SUM(t.BAIXADO), 0), @TotSaldo = ISNULL(SUM(t.SALDO), 0) FROM #T t;

            INSERT INTO #Pg (ORDEM, ID_LANCAMENTO, DT_VENCIMENTO, QTD, VALOR, BAIXADO, SALDO, EM_ABERTO, CANCELADAS, PRIMEIRA_VENCIDA)
            SELECT ROW_NUMBER() OVER (ORDER BY (SELECT 1)), x.ID_LANCAMENTO, x.DT_VENCIMENTO, x.QTD, x.VALOR, x.BAIXADO, x.SALDO, x.EM_ABERTO, x.CANCELADAS, x.PRIMEIRA_VENCIDA
            FROM (SELECT g.ID_LANCAMENTO, g.DT_VENCIMENTO, t.QTD, t.VALOR, t.BAIXADO, t.SALDO, t.EM_ABERTO, t.CANCELADAS, t.PRIMEIRA_VENCIDA
                  FROM #G g
                  INNER JOIN #T t ON t.ID_LANCAMENTO = g.ID_LANCAMENTO
                  ORDER BY CASE WHEN @Ordem = 'VALOR'    THEN t.VALOR END DESC,
                           CASE WHEN @Ordem = 'PARCEIRO' THEN g.PESSOA_NOME END,
                           CASE WHEN @Ordem = 'EMISSAO'  THEN g.DT_EMISSAO END DESC,
                           g.DT_VENCIMENTO, g.ID_LANCAMENTO
                  OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY) x;
        END;

        SET @EtapaAtual = 'Consulta';
        SELECT l.ID_LANCAMENTO, pg.ID_PARCELA, l.TIPO,
               CAST(p.NUMERO AS SMALLINT) AS NUMERO,
               CAST(ISNULL(p.QTD_PARCELAS, pg.QTD) AS SMALLINT) AS QTD_PARCELAS,
               pg.DT_VENCIMENTO,
               CAST(ISNULL(p.VALOR, pg.VALOR) AS DECIMAL(18,2)) AS VALOR,
               CAST(ISNULL(p.VALOR_BAIXADO, pg.BAIXADO) AS DECIMAL(18,2)) AS VALOR_BAIXADO,
               CAST(ISNULL(p.SALDO, pg.SALDO) AS DECIMAL(18,2)) AS SALDO,
               CAST(CASE WHEN p.ID_PARCELA IS NOT NULL THEN p.SITUACAO
                         WHEN pg.CANCELADAS = pg.QTD THEN 'CANCELADA'
                         WHEN pg.EM_ABERTO = 0 THEN 'PAGA'
                         WHEN pg.BAIXADO > 0 THEN 'PARCIAL'
                         ELSE 'ABERTA' END AS VARCHAR(10)) AS SITUACAO,
               CAST(CASE WHEN p.ID_PARCELA IS NOT NULL AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO < @Hoje THEN 1
                         WHEN p.ID_PARCELA IS NULL AND pg.PRIMEIRA_VENCIDA IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS VENCIDA,
               CASE WHEN p.ID_PARCELA IS NOT NULL AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO < @Hoje THEN DATEDIFF(DAY, p.DT_VENCIMENTO, @Hoje)
                    WHEN p.ID_PARCELA IS NULL AND pg.PRIMEIRA_VENCIDA IS NOT NULL THEN DATEDIFF(DAY, pg.PRIMEIRA_VENCIDA, @Hoje) ELSE 0 END AS DIAS_ATRASO,
               l.DT_EMISSAO, l.DT_COMPETENCIA, l.DOCUMENTO, l.HISTORICO,
               l.ID_PESSOA, ISNULL(pe.NOME, N'') AS PESSOA_NOME,
               l.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA_NOME,
               l.ID_CENTRO_CUSTO, ISNULL(CONVERT(NVARCHAR(20), cc.CODIGO), N'') AS CENTRO_CODIGO, ISNULL(cc.DESCRICAO, N'') AS CENTRO_DESCRICAO,
               l.ID_PLANO_CONTA, ISNULL(CONVERT(NVARCHAR(12), v.CODIGO), N'') AS PLANO_CODIGO, ISNULL(v.DESCRICAO, N'') AS PLANO_DESCRICAO,
               ISNULL(p.ID_LOTE, l.ID_LOTE) AS ID_LOTE, l.ORIGEM, l.PREVISAO, l.SITUACAO AS LANCAMENTO_SITUACAO,
               @Linhas AS TOTAL_LINHAS, @TotValor AS TOTAL_VALOR, @TotBaixado AS TOTAL_BAIXADO, @TotSaldo AS TOTAL_SALDO,
               ISNULL(pd.QTD, 0) AS QTD_PENDENCIAS, CAST(ISNULL(pd.TEXTO, N'') AS NVARCHAR(1000)) AS PENDENCIAS,
               CAST(ISNULL(pd.BLOQUEIA, 0) AS BIT) AS PENDENCIA_BLOQUEIA, CAST(ISNULL(pd.ATRASADA, 0) AS BIT) AS PENDENCIA_ATRASADA
        FROM #Pg pg
        INNER JOIN FIN.Lancamento l         WITH (NOLOCK) ON l.ID_LANCAMENTO = pg.ID_LANCAMENTO
        INNER JOIN CAD.Empresa e            WITH (NOLOCK) ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN FIN.Parcela p            WITH (NOLOCK) ON p.ID_PARCELA = pg.ID_PARCELA
        LEFT  JOIN CAD.Pessoa pe            WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc      WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = l.ID_PLANO_CONTA
        OUTER APPLY (SELECT COUNT(*) AS QTD,
                            STRING_AGG(CONVERT(NVARCHAR(MAX), f.DESCRICAO), N'; ') AS TEXTO,
                            MAX(CAST(f.BLOQUEIA_BAIXA AS INT)) AS BLOQUEIA, MAX(CAST(f.ATRASADA AS INT)) AS ATRASADA
                     FROM FIN.fn_FIN_Lancamento_Pendencias(l.ID_LANCAMENTO) f) pd
        ORDER BY pg.ORDEM;

        DROP TABLE IF EXISTS #F;
        DROP TABLE IF EXISTS #G;
        DROP TABLE IF EXISTS #T;
        DROP TABLE IF EXISTS #Pg;
        DROP TABLE IF EXISTS #PendL;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #F;
            DROP TABLE IF EXISTS #G;
            DROP TABLE IF EXISTS #T;
            DROP TABLE IF EXISTS #Pg;
            DROP TABLE IF EXISTS #PendL;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os lançamentos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Gerar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Gerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Gera os lançamentos das ocorrências mensais (P02b; decisões do
                Celso de 05/12/2026) de @CompetenciaDe a @CompetenciaAte (padrão:
                o mês atual), só o que ainda não foi gerado, de ocorrências não
                encerradas e não pausadas no mês (@IdOcorrencia = só uma;
                @Automatica = 1 só as marcadas "geração automática").
                  - Cada lançamento passa pela FIN.FIN_Lancamento_Gravar (as
                    mesmas regras da ficha: trava de datas, mês fechado,
                    centro encerrado, duplicidade...). Avisos são confirmados
                    pela própria geração; bloqueio ou trava de datas recusam.
                  - Emissão = dia da geração (a trava não aceita emissão no
                    futuro); competência = mês da ocorrência; 1 parcela no
                    vencimento calculado (dia útil, P01), conta prevista da
                    ocorrência; documento e histórico com "MM/AAAA" no fim.
                  - ORIGEM = RECORRENTE, ID_ORIGEM = ocorrência; um LOTE por
                    mês gerado ("lote do mês"); FIN.Ocorrencia_Geracao liga
                    ocorrência + mês + lançamento.
                  - @SomenteConferir = 1 (padrão): só a prévia, nada é gravado.
                  - Gravação TUDO-OU-NADA (regra 16): um item recusado =
                    nada é gerado; a lista mostra qual e por quê.
                Permissão: GERAR na tela FIN_OCORRENCIA e INCLUIR em Contas a
                pagar / a receber conforme o tipo.
                Devolve a lista (uma linha por ocorrência e mês) com
                SITUACAO: OK, AVISO (avisos que a geração confirma), RECUSADO,
                GERADO; sem nada na lista, uma linha de resumo (ID_OCORRENCIA
                nulo, SITUACAO NADA ou RECUSADO) com a mensagem; e @Sucesso, @Mensagem, @QtdGerados em OUTPUT.
                @SemResultado = 1: sem a lista (rotina automática).
                @IgnorarRecusados = 1 (só a geração automática, decisão do
                Celso de 06/12/2026, P02e): gera as que passaram e deixa de
                fora as recusadas (a mensagem diz quantas). Quem chama pode
                criar #Ocorrencia_Gerar_Excluir (ID_OCORRENCIA, COMPETENCIA,
                MENSAGEM) para recusar itens de antemão e
                #Ocorrencia_Gerar_Resultado (mesmas colunas da lista) para
                receber a lista sem INSERT...EXEC.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b).
    v1.1 (06/12/2026) - P02e1: @IgnorarRecusados, #Ocorrencia_Gerar_Excluir
                        e #Ocorrencia_Gerar_Resultado (geração automática);
                        o item recusado na gravação continua marcado na lista
                        depois do ROLLBACK (antes a marca se perdia).
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = 1, @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Gerar]
    @IdUsuario         INT,
    @CompetenciaDe     DATE          = NULL,
    @CompetenciaAte    DATE          = NULL,
    @IdOcorrencia      INT           = NULL,
    @SomenteConferir   BIT           = 1,
    @Automatica        BIT           = 0,
    @SemResultado      BIT           = 0,
    @IgnorarRecusados  BIT           = 0,
    @Sucesso           BIT           = NULL OUTPUT,
    @Mensagem          NVARCHAR(400) = NULL OUTPUT,
    @QtdGerados        INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Gerar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MesAtual   DATE          = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
    DECLARE @Hoje       DATE          = CAST(SYSDATETIME() AS DATE);
    DECLARE @i INT, @Total INT, @Trava INT, @IdLote BIGINT, @Comp DATE, @CompAnterior DATE, @IdLanc BIGINT, @QtdLote INT;
    DECLARE @pIdOc INT, @pTipo CHAR(1), @pCentro INT, @pPessoa INT, @pPlano INT, @pHist INT, @pDoc NVARCHAR(40), @pHistorico NVARCHAR(200),
            @pObs NVARCHAR(2000), @pValor DECIMAL(18,2), @pIntegracao VARCHAR(12), @pParcelas NVARCHAR(400), @pAvisos NVARCHAR(1000), @pVenc DATE;
    DECLARE @DescLote NVARCHAR(400), @Nulo BIGINT, @MsgRecusa NVARCHAR(400);
    DECLARE @R TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));

    SET @Sucesso = 0; SET @Mensagem = N''; SET @QtdGerados = 0;
    DROP TABLE IF EXISTS #Item;
    CREATE TABLE #Item (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_OCORRENCIA INT, DESCRICAO NVARCHAR(80), TIPO CHAR(1), COMPETENCIA DATE, NUMERO INT,
                        DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), ID_CONTA_PREVISTA INT, SITUACAO VARCHAR(10) NOT NULL DEFAULT (''),
                        MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), CONFIRMAR NVARCHAR(1000) NOT NULL DEFAULT (N''),
                        ID_LANCAMENTO BIGINT NULL, ID_LOTE BIGINT NULL);

    BEGIN TRY
        SET @CompetenciaDe  = ISNULL(DATEADD(DAY, 1 - DAY(@CompetenciaDe), @CompetenciaDe), @MesAtual);
        SET @CompetenciaAte = ISNULL(DATEADD(DAY, 1 - DAY(@CompetenciaAte), @CompetenciaAte), @CompetenciaDe);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'GERAR') = 0
            SET @Mensagem = N'Você não tem permissão para gerar as ocorrências mensais.';
        ELSE IF @CompetenciaAte < @CompetenciaDe
            SET @Mensagem = N'O mês final não pode ser antes do mês inicial.';
        ELSE IF DATEDIFF(MONTH, @CompetenciaDe, @CompetenciaAte) > 24
            SET @Mensagem = N'Gere no máximo 25 meses de uma vez.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Seleção';
            INSERT INTO #Item (ID_OCORRENCIA, DESCRICAO, TIPO, COMPETENCIA, NUMERO, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA)
            SELECT o.ID_OCORRENCIA, o.DESCRICAO, o.TIPO, d.COMPETENCIA, d.NUMERO, d.DT_VENCIMENTO, o.VALOR, o.ID_CONTA_PREVISTA
            FROM FIN.fn_FIN_Ocorrencia_Datas(@CompetenciaDe, @CompetenciaAte) d
            INNER JOIN FIN.Ocorrencia o ON o.ID_OCORRENCIA = d.ID_OCORRENCIA
            WHERE d.GERADA = 0
              AND d.PAUSADA = 0
              AND o.SITUACAO <> 'ENCERRADA'
              AND (@IdOcorrencia IS NULL OR o.ID_OCORRENCIA = @IdOcorrencia)
              AND (ISNULL(@Automatica, 0) = 0 OR o.GERACAO_AUTOMATICA = 1)
            ORDER BY d.COMPETENCIA, o.TIPO, o.DESCRICAO, o.ID_OCORRENCIA;
            SET @Total = @@ROWCOUNT;

            UPDATE #Item
               SET SITUACAO = 'RECUSADO',
                   MENSAGEM = N'Sem permissão para incluir em Contas a ' + CASE TIPO WHEN 'P' THEN N'pagar' ELSE N'receber' END + N'.'
            WHERE SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE TIPO WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'INCLUIR') = 0;

            -- Itens que quem chamou já sabe que serão recusados (geração automática, nova tentativa)
            IF OBJECT_ID('tempdb..#Ocorrencia_Gerar_Excluir') IS NOT NULL
                EXEC sys.sp_executesql N'UPDATE it SET SITUACAO = ''RECUSADO'', MENSAGEM = LEFT(ISNULL(e.MENSAGEM, N''Recusado.''), 400)
                                         FROM #Item it INNER JOIN #Ocorrencia_Gerar_Excluir e
                                           ON e.ID_OCORRENCIA = it.ID_OCORRENCIA AND e.COMPETENCIA = it.COMPETENCIA
                                         WHERE it.SITUACAO = '''';';

            -- 1) Prévia de cada lançamento pelas regras da ficha
            SET @EtapaAtual = 'Prévia';
            SET @i = 1;
            WHILE @i <= @Total
            BEGIN
                IF EXISTS (SELECT 1 FROM #Item WHERE ORDEM = @i AND SITUACAO = '')
                BEGIN
                    SELECT @pIdOc = o.ID_OCORRENCIA, @pTipo = o.TIPO, @pCentro = o.ID_CENTRO_CUSTO, @pPessoa = o.ID_PESSOA, @pPlano = o.ID_PLANO_CONTA,
                           @pHist = o.ID_HISTORICO_PADRAO, @pObs = o.OBSERVACAO, @pValor = o.VALOR, @pIntegracao = o.INTEGRACAO,
                           @pDoc = CASE WHEN o.DOCUMENTO = N'' THEN N'' ELSE LEFT(o.DOCUMENTO, 32) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7) END,
                           @pHistorico = LEFT(ISNULL(NULLIF(o.HISTORICO, N''), o.DESCRICAO), 190) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7),
                           @Comp = it.COMPETENCIA, @pVenc = it.DT_VENCIMENTO,
                           @pParcelas = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), it.DT_VENCIMENTO, 23) + N'","valor":' + CONVERT(NVARCHAR(30), o.VALOR)
                                      + CASE WHEN o.ID_CONTA_PREVISTA IS NULL THEN N'' ELSE N',"idContaPrevista":' + CONVERT(NVARCHAR(12), o.ID_CONTA_PREVISTA) END + N'}]'
                    FROM #Item it INNER JOIN FIN.Ocorrencia o ON o.ID_OCORRENCIA = it.ID_OCORRENCIA
                    WHERE it.ORDEM = @i;

                    DELETE FROM @R;
                    INSERT INTO @R (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                    EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @pTipo, @IdCentroCusto = @pCentro, @IdPessoa = @pPessoa,
                         @IdPlanoConta = @pPlano, @IdHistoricoPadrao = @pHist, @Documento = @pDoc, @DtEmissao = @Hoje, @DtCompetencia = @Comp,
                         @Historico = @pHistorico, @Observacao = @pObs, @ValorTotal = @pValor, @Integracao = @pIntegracao,
                         @Parcelas = @pParcelas, @SomenteConferir = 1;

                    UPDATE it
                       SET SITUACAO  = CASE WHEN r.SUCESSO = 0 THEN 'RECUSADO'
                                            WHEN EXISTS (SELECT 1 FROM OPENJSON(ISNULL(r.AVISOS, N'[]')) WITH (nivel VARCHAR(12) '$.nivel') j WHERE j.nivel = 'MOTIVO') THEN 'RECUSADO'
                                            WHEN EXISTS (SELECT 1 FROM OPENJSON(ISNULL(r.AVISOS, N'[]')) WITH (nivel VARCHAR(12) '$.nivel') j WHERE j.nivel = 'AVISO') THEN 'AVISO'
                                            ELSE 'OK' END,
                           MENSAGEM  = LEFT(CASE WHEN r.SUCESSO = 0 THEN ISNULL(r.MENSAGEM, N'Recusado.')
                                                 ELSE ISNULL((SELECT STRING_AGG(CAST(j.mensagem AS NVARCHAR(MAX)), N' ') FROM OPENJSON(ISNULL(r.AVISOS, N'[]'))
                                                              WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                              WHERE j.nivel IN ('MOTIVO', 'AVISO')), N'') END, 400),
                           CONFIRMAR = ISNULL((SELECT STRING_AGG(CAST(j.codigo AS NVARCHAR(MAX)), N',') FROM OPENJSON(ISNULL(r.AVISOS, N'[]'))
                                               WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel') j WHERE j.nivel = 'AVISO'), N'')
                    FROM #Item it CROSS JOIN (SELECT TOP 1 * FROM @R) r
                    WHERE it.ORDEM = @i;

                    UPDATE #Item SET SITUACAO = 'RECUSADO', MENSAGEM = N'A prévia do lançamento não respondeu.' WHERE ORDEM = @i AND SITUACAO = '';
                    UPDATE #Item SET MENSAGEM = N'Data fora da trava de datas: a geração não lança fora da trava. ' + MENSAGEM
                    WHERE ORDEM = @i AND SITUACAO = 'RECUSADO' AND MENSAGEM NOT LIKE N'Sem permissão%'
                      AND EXISTS (SELECT 1 FROM @R r CROSS APPLY OPENJSON(ISNULL(r.AVISOS, N'[]')) WITH (nivel VARCHAR(12) '$.nivel') j WHERE r.SUCESSO = 1 AND j.nivel = 'MOTIVO');
                END;
                SET @i += 1;
            END;

            IF @Total = 0
                SELECT @Sucesso = 1, @Mensagem = N'Nada a gerar: todas as ocorrências do período já foram geradas (ou estão pausadas ou encerradas).';
            ELSE IF EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'RECUSADO')
                    AND (ISNULL(@IgnorarRecusados, 0) = 0 OR NOT EXISTS (SELECT 1 FROM #Item WHERE SITUACAO <> 'RECUSADO'))
                SELECT @Sucesso = 0,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #Item WHERE SITUACAO = 'RECUSADO') AS NVARCHAR(10))
                                 + N' lançamento(s) recusado(s): ' + CASE WHEN @SomenteConferir = 1 THEN N'corrija antes de gerar' ELSE N'nada foi gerado' END
                                 + CASE WHEN ISNULL(@IgnorarRecusados, 0) = 1 THEN N'.' ELSE N' (a geração é tudo ou nada).' END;
            ELSE IF @SomenteConferir = 1
                SELECT @Sucesso = 1,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #Item WHERE SITUACAO <> 'RECUSADO') AS NVARCHAR(10)) + N' lançamento(s) prontos para gerar'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'AVISO') THEN N' (alguns com aviso, que a geração confirma)' ELSE N'' END
                                 + CASE WHEN EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'RECUSADO')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #Item WHERE SITUACAO = 'RECUSADO') AS NVARCHAR(10)) + N' recusado(s) ficam de fora'
                                        ELSE N'' END + N'.';
        END;

        -- 2) Gravação (tudo-ou-nada)
        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;

            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_OCORRENCIA_GERAR', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Outra geração das ocorrências mensais está em andamento. Tente de novo em alguns segundos.';
            END;

            IF @Mensagem = N''
               AND EXISTS (SELECT 1 FROM #Item it INNER JOIN FIN.Ocorrencia_Geracao g WITH (UPDLOCK, HOLDLOCK)
                           ON g.ID_OCORRENCIA = it.ID_OCORRENCIA AND g.COMPETENCIA = it.COMPETENCIA AND g.SITUACAO = 'ATIVA')
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Algum mês acabou de ser gerado por outra pessoa. Abra a prévia de novo.';
            END;

            SET @i = 1; SET @CompAnterior = NULL; SET @QtdLote = 0;
            WHILE @Mensagem = N'' AND @i <= @Total
            BEGIN
                IF EXISTS (SELECT 1 FROM #Item WHERE ORDEM = @i AND SITUACAO = 'RECUSADO')
                BEGIN
                    SET @i += 1;   -- só chega aqui com @IgnorarRecusados = 1
                    CONTINUE;
                END;

                SELECT @Comp = COMPETENCIA FROM #Item WHERE ORDEM = @i;
                IF @CompAnterior IS NULL OR @Comp <> @CompAnterior
                BEGIN
                    IF @IdLote IS NOT NULL EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdLote;
                    SET @DescLote = N'Ocorrências mensais ' + RIGHT(CONVERT(NVARCHAR(10), @Comp, 103), 7)
                                                    + CASE WHEN ISNULL(@Automatica, 0) = 1 THEN N' (geração automática)' ELSE N'' END;
                    EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'RECORRENTE', @Descricao = @DescLote,
                         @TabelaReferencia = N'FIN.Ocorrencia', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;
                    SET @CompAnterior = @Comp; SET @QtdLote = 0;
                END;

                SELECT @pIdOc = o.ID_OCORRENCIA, @pTipo = o.TIPO, @pCentro = o.ID_CENTRO_CUSTO, @pPessoa = o.ID_PESSOA, @pPlano = o.ID_PLANO_CONTA,
                       @pHist = o.ID_HISTORICO_PADRAO, @pObs = o.OBSERVACAO, @pValor = o.VALOR, @pIntegracao = o.INTEGRACAO, @pVenc = it.DT_VENCIMENTO,
                       @pDoc = CASE WHEN o.DOCUMENTO = N'' THEN N'' ELSE LEFT(o.DOCUMENTO, 32) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7) END,
                       @pHistorico = LEFT(ISNULL(NULLIF(o.HISTORICO, N''), o.DESCRICAO), 190) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7),
                       @pAvisos = it.CONFIRMAR,
                       @pParcelas = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), it.DT_VENCIMENTO, 23) + N'","valor":' + CONVERT(NVARCHAR(30), o.VALOR)
                                  + CASE WHEN o.ID_CONTA_PREVISTA IS NULL THEN N'' ELSE N',"idContaPrevista":' + CONVERT(NVARCHAR(12), o.ID_CONTA_PREVISTA) END + N'}]'
                FROM #Item it INNER JOIN FIN.Ocorrencia o ON o.ID_OCORRENCIA = it.ID_OCORRENCIA
                WHERE it.ORDEM = @i;

                DELETE FROM @R;
                INSERT INTO @R (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @pTipo, @IdCentroCusto = @pCentro, @IdPessoa = @pPessoa,
                     @IdPlanoConta = @pPlano, @IdHistoricoPadrao = @pHist, @Documento = @pDoc, @DtEmissao = @Hoje, @DtCompetencia = @Comp,
                     @Historico = @pHistorico, @Observacao = @pObs, @ValorTotal = @pValor, @Integracao = @pIntegracao,
                     @Parcelas = @pParcelas, @AvisosConfirmados = @pAvisos, @SomenteConferir = 0;

                SET @IdLanc = (SELECT TOP 1 r.ID FROM @R r WHERE r.SUCESSO = 1);
                IF @@TRANCOUNT = 0 OR XACT_STATE() <> 1 OR @IdLanc IS NULL
                BEGIN
                    SET @MsgRecusa = LEFT(ISNULL((SELECT TOP 1 r.MENSAGEM FROM @R r), N'O lançamento foi recusado.'), 400);
                    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
                    UPDATE #Item SET SITUACAO = 'RECUSADO', MENSAGEM = @MsgRecusa WHERE ORDEM = @i;   -- depois do ROLLBACK, senão a marca se perde
                    EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
                    SELECT @Sucesso = 0, @Mensagem = N'Um lançamento foi recusado na gravação: nada foi gerado (a geração é tudo ou nada).';
                    BREAK;
                END;

                UPDATE l SET l.ORIGEM = 'RECORRENTE', l.ID_ORIGEM = @pIdOc, l.ID_LOTE = @IdLote
                FROM FIN.Lancamento l WHERE l.ID_LANCAMENTO = @IdLanc;
                UPDATE p SET p.ID_LOTE = @IdLote
                FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLanc AND ISNULL(p.ID_LOTE, 0) <> @IdLote;

                INSERT INTO FIN.Ocorrencia_Geracao (ID_OCORRENCIA, COMPETENCIA, NUMERO, ID_LANCAMENTO, ID_LOTE, VALOR_GERADO, DT_VENCIMENTO_GERADO, USUARIO_CRIACAO)
                SELECT it.ID_OCORRENCIA, it.COMPETENCIA, it.NUMERO, @IdLanc, @IdLote, @pValor, @pVenc, ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema')
                FROM #Item it WHERE it.ORDEM = @i;

                UPDATE #Item SET SITUACAO = 'GERADO', ID_LANCAMENTO = @IdLanc, ID_LOTE = @IdLote WHERE ORDEM = @i;
                SET @QtdLote += 1; SET @QtdGerados += 1;
                SET @i += 1;
            END;

            IF @Mensagem = N''
            BEGIN
                EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdLote;

                UPDATE o
                   SET o.ULTIMA_COMPETENCIA = CASE WHEN o.COMPETENCIA_ACCESS_ATE > x.ULTIMA THEN o.COMPETENCIA_ACCESS_ATE ELSE x.ULTIMA END,
                       o.QTD_GERADAS        = x.QTD
                FROM FIN.Ocorrencia o
                INNER JOIN (SELECT g.ID_OCORRENCIA, MAX(g.COMPETENCIA) AS ULTIMA, COUNT(*) AS QTD
                            FROM FIN.Ocorrencia_Geracao g
                            WHERE g.SITUACAO = 'ATIVA' AND g.ID_OCORRENCIA IN (SELECT ID_OCORRENCIA FROM #Item)
                            GROUP BY g.ID_OCORRENCIA) x ON x.ID_OCORRENCIA = o.ID_OCORRENCIA;

                COMMIT TRANSACTION;
                SELECT @Sucesso = 1,
                       @Mensagem = CAST(@QtdGerados AS NVARCHAR(10)) + N' lançamento(s) gerado(s) em '
                                 + CAST((SELECT COUNT(DISTINCT COMPETENCIA) FROM #Item WHERE SITUACAO = 'GERADO') AS NVARCHAR(5)) + N' lote(s) do mês'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'RECUSADO')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #Item WHERE SITUACAO = 'RECUSADO') AS NVARCHAR(10)) + N' recusado(s) ficaram de fora'
                                        ELSE N'' END + N'.';
            END
            ELSE
                SET @QtdGerados = 0;
        END;

        -- Lista para quem chamou (geração automática), sem INSERT...EXEC
        IF OBJECT_ID('tempdb..#Ocorrencia_Gerar_Resultado') IS NOT NULL
            EXEC sys.sp_executesql N'INSERT INTO #Ocorrencia_Gerar_Resultado (ID_OCORRENCIA, DESCRICAO, TIPO, COMPETENCIA, DT_VENCIMENTO, VALOR, SITUACAO, MENSAGEM, ID_LANCAMENTO, ID_LOTE)
                                     SELECT it.ID_OCORRENCIA, it.DESCRICAO, it.TIPO, it.COMPETENCIA, it.DT_VENCIMENTO, it.VALOR,
                                            CASE WHEN it.SITUACAO = '''' THEN ''OK'' ELSE it.SITUACAO END, it.MENSAGEM, it.ID_LANCAMENTO, it.ID_LOTE
                                     FROM #Item it ORDER BY it.ORDEM;';

        IF ISNULL(@SemResultado, 0) = 0 AND NOT EXISTS (SELECT 1 FROM #Item)
            INSERT INTO #Item (ID_OCORRENCIA, DESCRICAO, SITUACAO, MENSAGEM)
            VALUES (NULL, N'', CASE WHEN @Sucesso = 1 THEN 'NADA' ELSE 'RECUSADO' END, @Mensagem);

        IF ISNULL(@SemResultado, 0) = 0
            SELECT it.ID_OCORRENCIA, it.DESCRICAO, it.TIPO, it.COMPETENCIA, it.NUMERO, it.DT_VENCIMENTO, it.VALOR,
                   CAST(CASE WHEN it.SITUACAO = '' THEN 'OK' ELSE it.SITUACAO END AS VARCHAR(10)) AS SITUACAO,
                   it.MENSAGEM, it.ID_LANCAMENTO, it.ID_LOTE,
                   @Sucesso AS SUCESSO_GERAL, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM_GERAL
            FROM #Item it
            ORDER BY it.ORDEM;

        DROP TABLE IF EXISTS #Item;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        SELECT @Sucesso = 0, @Mensagem = N'Não foi possível gerar as ocorrências mensais. O erro foi registrado para análise.', @QtdGerados = 0;
        IF ISNULL(@SemResultado, 0) = 0
            SELECT CAST(NULL AS INT) AS ID_OCORRENCIA, CAST(N'' AS NVARCHAR(80)) AS DESCRICAO, CAST('' AS CHAR(1)) AS TIPO, CAST(NULL AS DATE) AS COMPETENCIA,
                   CAST(NULL AS INT) AS NUMERO, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS VALOR,
                   CAST('ERRO' AS VARCHAR(10)) AS SITUACAO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_LANCAMENTO,
                   CAST(NULL AS BIGINT) AS ID_LOTE, @Sucesso AS SUCESSO_GERAL, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM_GERAL;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Item;
        END;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Reajuste das parcelas de venda pelo índice de um mês (P33a2,
                pedido da Renata de 06/12/2026; contrato, cláusula 7ª):
                  valor novo = VALOR_BASE × fator, fator = número-índice do mês
                  (CAD.Indice_Valor) ÷ número-índice da data-base da parcela
                  (FIN.Parcela_Reajuste), com FIN_REAJUSTE_CASAS_FATOR casas
                  (fábrica 8) e o valor em 2 casas.
                Quais parcelas: as de FIN.Parcela_Reajuste do índice, que
                sofrem reajuste, ABERTAS, de lançamento ativo, que vencem a
                partir de VENCIMENTO_DE = 1º dia do mês do índice +
                FIN_REAJUSTE_MESES_APOS_INDICE meses (fábrica 2: o INCC-M de
                novembro, aplicado em dezembro, reajusta a partir de janeiro);
                com FIN_REAJUSTE_VENCIDAS = S também as vencidas antes disso
                (como o Access faz; pergunta 4 do questionário). @IdEmpresa
                limita a uma empresa.
                Ficam de fora, com o motivo (SITUACAO FORA): parcela com baixa
                parcial, mês do lançamento fechado (conta contábil), data-base
                depois do mês do índice. IGUAL: o valor não muda.
                Recusa: mês do índice sem número cadastrado; o mesmo índice e
                mês já aplicado (desfaça antes); índice de um mês anterior a
                outro já aplicado; nada a reajustar.
                @SomenteConferir = 1 (padrão): só a prévia. Gravação: as OK de
                uma vez (tudo ou nada), num lote REAJUSTE; grava FIN.Reajuste e
                os itens, muda o valor da parcela e do lançamento e o último mês
                e fator da FIN.Parcela_Reajuste.
                Permissão: GERAR na tela FIN_REAJUSTE.
                Devolve a lista (uma linha por parcela; sem @SemResultado) e
                @Sucesso, @Mensagem, @IdReajuste, @QtdReajustadas em OUTPUT.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
  Homologação (LOCAL):
    -- EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = 2, @MesIndice = '2026-11-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Aplicar]
    @IdUsuario        INT,
    @MesIndice        DATE,
    @IdIndice         INT           = NULL,
    @IdEmpresa        INT           = NULL,
    @SomenteConferir  BIT           = 1,
    @SemResultado     BIT           = 0,
    @Sucesso          BIT           = NULL OUTPUT,
    @Mensagem         NVARCHAR(400) = NULL OUTPUT,
    @IdReajuste       INT           = NULL OUTPUT,
    @QtdReajustadas   INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Aplicar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Numero DECIMAL(18,6), @CodIndice VARCHAR(20), @VencDe DATE, @Vencidas BIT, @Casas INT, @MesesApos INT, @IdLote BIGINT, @Nulo BIGINT, @Trava INT;
    DECLARE @DescLote NVARCHAR(400);

    SELECT @Sucesso = 0, @Mensagem = N'', @IdReajuste = NULL, @QtdReajustadas = 0;
    DROP TABLE IF EXISTS #P;
    CREATE TABLE #P (ID_PARCELA BIGINT PRIMARY KEY, ID_LANCAMENTO BIGINT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), OBRA NVARCHAR(200), UNIDADE NVARCHAR(200),
                     CLIENTE NVARCHAR(200), TIPO_PARCELA NVARCHAR(30), NUMERO SMALLINT, QTD SMALLINT, DT_VENCIMENTO DATE, VALOR_BASE DECIMAL(18,2),
                     MES_BASE DATE, NUMERO_BASE DECIMAL(18,6), FATOR DECIMAL(18,8), VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2),
                     SITUACAO VARCHAR(6) NOT NULL DEFAULT ('OK'), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), SIT_PARCELA VARCHAR(10),
                     ULTIMO_MES DATE, ULTIMO_FATOR DECIMAL(18,8), DT_ULTIMO DATETIME2(0));

    BEGIN TRY
        SET @MesIndice = DATEFROMPARTS(YEAR(@MesIndice), MONTH(@MesIndice), 1);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @IdIndice = ISNULL(@IdIndice, (SELECT i.ID_INDICE FROM CAD.Indice i WHERE i.CODIGO = 'INCC-M'));
        SELECT @CodIndice = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice;
        SELECT @Numero = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesIndice;
        SET @Casas     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        SET @MesesApos = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 2);
        SET @Vencidas  = CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_REAJUSTE_VENCIDAS'), N'N')))) = N'S' THEN 1 ELSE 0 END;
        IF @Casas NOT BETWEEN 4 AND 10 SET @Casas = 8;
        IF @MesesApos NOT BETWEEN 0 AND 6 SET @MesesApos = 2;
        SET @VencDe = DATEADD(MONTH, @MesesApos, @MesIndice);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'GERAR') = 0
            SET @Mensagem = N'Você não tem permissão para reajustar as parcelas.';
        ELSE IF @CodIndice IS NULL
            SET @Mensagem = N'Índice não encontrado.';
        ELSE IF @Numero IS NULL
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' ainda não foi cadastrado (Cadastros › Índices de reajuste).';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE = @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' já foi aplicado. Para refazer, desfaça o reajuste antes.';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE > @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'Já existe reajuste com um mês mais novo do ' + @CodIndice + N'. Não dá para aplicar um índice mais antigo por cima.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Seleção';
            INSERT INTO #P (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, EMPRESA, OBRA, UNIDADE, CLIENTE, TIPO_PARCELA, NUMERO, QTD, DT_VENCIMENTO,
                            VALOR_BASE, MES_BASE, NUMERO_BASE, VALOR_ANTES, SIT_PARCELA, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO)
            SELECT p.ID_PARCELA, l.ID_LANCAMENTO, l.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL),
                   ISNULL(NULLIF(va.OBRA, N''), ISNULL(CONVERT(NVARCHAR(20), c.CODIGO) + N' - ' + c.DESCRICAO, N'')),
                   ISNULL(va.IMOVEL, N''), ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N'')),
                   r.TIPO_PARCELA, ISNULL(r.NUMERO_PARCELA, p.NUMERO), ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS), p.DT_VENCIMENTO,
                   r.VALOR_BASE, r.MES_BASE, r.NUMERO_INDICE_BASE, p.VALOR, p.SITUACAO, r.ULTIMO_MES_INDICE, r.ULTIMO_FATOR, r.DT_ULTIMO_REAJUSTE
            FROM FIN.Parcela_Reajuste r
            INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = r.ID_PARCELA
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            INNER JOIN CAD.Empresa e    ON e.ID_EMPRESA = l.ID_EMPRESA
            LEFT JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            LEFT JOIN CAD.Pessoa pe     ON pe.ID_PESSOA = l.ID_PESSOA
            LEFT JOIN FIN.Lancamento_Venda_Access va ON va.ID_LANCAMENTO = l.ID_LANCAMENTO
            WHERE r.SOFRE_REAJUSTE = 1
              AND r.ID_INDICE = @IdIndice
              AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
              AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND (p.DT_VENCIMENTO >= @VencDe OR @Vencidas = 1)
              AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa);

            UPDATE #P
               SET FATOR = CAST(ROUND(@Numero / NUMERO_BASE, @Casas) AS DECIMAL(18,8));
            UPDATE #P
               SET VALOR_DEPOIS = CAST(ROUND(VALOR_BASE * FATOR, 2) AS DECIMAL(18,2));

            UPDATE #P SET SITUACAO = 'FORA', MENSAGEM = N'Parcela com baixa parcial: o valor não muda.' WHERE SIT_PARCELA = 'PARCIAL';
            UPDATE #P SET SITUACAO = 'FORA', MENSAGEM = N'Data-base (' + RIGHT(CONVERT(NVARCHAR(10), MES_BASE, 103), 7) + N') depois do mês do índice.'
            WHERE SITUACAO = 'OK' AND MES_BASE > @MesIndice;
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Mês ' + RIGHT(CONVERT(NVARCHAR(10), l.DT_COMPETENCIA, 103), 7) + N' fechado para a empresa (conta contábil).'
            FROM #P x
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = x.ID_LANCAMENTO
            INNER JOIN FIN.Mes_Fechado m ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
            INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
            WHERE x.SITUACAO = 'OK';
            UPDATE #P SET SITUACAO = 'IGUAL', MENSAGEM = N'O valor não muda.' WHERE SITUACAO = 'OK' AND VALOR_DEPOIS = VALOR_ANTES;

            IF NOT EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'OK')
                SELECT @Sucesso = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN 1 ELSE 0 END,
                       @Mensagem = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN N'Nenhuma parcela muda de valor com este índice.'
                                        ELSE N'Nenhuma parcela de venda em aberto para reajustar a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N'.' END;
            ELSE IF @SomenteConferir = 1
                SELECT @Sucesso = 1,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK') AS NVARCHAR(10)) + N' parcela(s) prontas para reajustar ('
                                 + FORMAT((SELECT SUM(VALOR_ANTES) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N' passam a '
                                 + FORMAT((SELECT SUM(VALOR_DEPOIS) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficam de fora' ELSE N'' END + N'.';
        END;

        -- Gravação
        IF @Mensagem = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Outro reajuste está em andamento. Tente de novo em alguns segundos.';
            END
            ELSE IF EXISTS (SELECT 1 FROM #P x INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = x.ID_PARCELA
                            WHERE x.SITUACAO = 'OK' AND (p.VALOR <> x.VALOR_ANTES OR p.SITUACAO <> 'ABERTA'))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Alguma parcela mudou enquanto a prévia estava aberta. Abra a prévia de novo.';
            END
            ELSE
            BEGIN
                SET @DescLote = N'Reajuste ' + @CodIndice + N' ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7)
                              + N' (vencimentos a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N')';
                EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE', @Descricao = @DescLote,
                     @TabelaReferencia = N'FIN.Reajuste', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

                INSERT INTO FIN.Reajuste (ID_INDICE, MES_INDICE, NUMERO_INDICE, VENCIMENTO_DE, INCLUI_VENCIDAS, ID_EMPRESA, QTD_PARCELAS, VALOR_ANTES, VALOR_DEPOIS, ID_LOTE, USUARIO_CRIACAO)
                SELECT @IdIndice, @MesIndice, @Numero, @VencDe, @Vencidas, @IdEmpresa, COUNT(*), SUM(VALOR_ANTES), SUM(VALOR_DEPOIS), @IdLote, @Usuario
                FROM #P WHERE SITUACAO = 'OK';
                SET @IdReajuste = SCOPE_IDENTITY();

                INSERT INTO FIN.Reajuste_Item (ID_REAJUSTE, ID_PARCELA, ID_LANCAMENTO, NUMERO_INDICE_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES_ANTES, ULTIMO_FATOR_ANTES, DT_ULTIMO_ANTES)
                SELECT @IdReajuste, ID_PARCELA, ID_LANCAMENTO, NUMERO_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO
                FROM #P WHERE SITUACAO = 'OK';

                UPDATE p SET p.VALOR = x.VALOR_DEPOIS, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela p INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA WHERE x.SITUACAO = 'OK';

                UPDATE l SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento l
                INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO IN (SELECT ID_LANCAMENTO FROM #P WHERE SITUACAO = 'OK') AND p.SITUACAO <> 'CANCELADA'
                            GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
                WHERE l.VALOR_TOTAL <> s.TOTAL;

                UPDATE r SET r.ULTIMO_MES_INDICE = @MesIndice, r.ULTIMO_FATOR = x.FATOR, r.DT_ULTIMO_REAJUSTE = SYSDATETIME(),
                             r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela_Reajuste r INNER JOIN #P x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.SITUACAO = 'OK';

                SET @QtdReajustadas = (SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK');
                EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdReajustadas;
                COMMIT TRANSACTION;

                SELECT @Sucesso = 1,
                       @Mensagem = CAST(@QtdReajustadas AS NVARCHAR(10)) + N' parcela(s) reajustada(s) com o ' + @CodIndice + N' de '
                                 + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' (reajuste nº ' + CAST(@IdReajuste AS NVARCHAR(10)) + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficaram de fora' ELSE N'' END + N'.';
            END;
        END;

        IF ISNULL(@SemResultado, 0) = 0
            SELECT x.ID_PARCELA, x.ID_LANCAMENTO, x.ID_EMPRESA, x.EMPRESA, x.OBRA, x.UNIDADE, x.CLIENTE, x.TIPO_PARCELA, x.NUMERO, x.QTD, x.DT_VENCIMENTO,
                   x.VALOR_BASE, x.MES_BASE, x.NUMERO_BASE, x.FATOR, x.VALOR_ANTES, x.VALOR_DEPOIS, CAST(x.VALOR_DEPOIS - x.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
                   x.SITUACAO, x.MENSAGEM, @Numero AS NUMERO_INDICE, @VencDe AS VENCIMENTO_DE, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @IdReajuste AS ID_REAJUSTE
            FROM #P x
            ORDER BY CASE x.SITUACAO WHEN 'FORA' THEN 0 WHEN 'OK' THEN 1 ELSE 2 END, x.EMPRESA, x.OBRA, x.CLIENTE, x.DT_VENCIMENTO;
        DROP TABLE IF EXISTS #P;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Mensagem = N'Não foi possível reajustar as parcelas. O erro foi registrado para análise.', @IdReajuste = NULL, @QtdReajustadas = 0;
        IF ISNULL(@SemResultado, 0) = 0
            SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
        END;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Transferencia_Estornar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Transferencia_Estornar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Estorna uma transferência (etapa 04g2). Nada é apagado: os
                dois movimentos ganham um movimento inverso na data do estorno
                (lote ESTORNO_TRANSFERENCIA); originais e inversos ficam
                ESTORNADO (o saldo soma os quatro e zera) e a transferência
                fica ESTORNADA com data, motivo e quem estornou.
                @DtEstorno (padrão hoje): nas duas contas valem a trava de
                datas (motivo com LANCAR_RETROATIVO), o caixa fechado e o mês
                fechado da empresa. Movimento já conciliado bloqueia (desfazer
                a conciliação antes). Motivo obrigatório.
                @SomenteConferir = 1: prévia, sem gravar.
                Permissão: ESTORNAR em BANCO_TRANSFERENCIA.
                Devolve SUCESSO, MENSAGEM, ID, VALOR, PENDENTE, AVISOS.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Transferencia_Estornar @IdUsuario = 2, @IdTransferencia = 1, @Motivo = N'Conta errada', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Transferencia_Estornar]
    @IdUsuario        INT,
    @IdTransferencia  BIGINT,
    @Motivo           NVARCHAR(400)  = NULL,
    @DtEstorno        DATE           = NULL,
    @SomenteConferir  BIT            = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[FIN].[FIN_Transferencia_Estornar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @Situacao    VARCHAR(10);
    DECLARE @Valor       DECIMAL(18,2);
    DECLARE @IdLote      BIGINT;
    DECLARE @Avisos      NVARCHAR(MAX) = N'[]';
    DECLARE @Linhas      INT;

    CREATE TABLE #M (ID_MOVIMENTO BIGINT NOT NULL PRIMARY KEY, ID_CONTA INT NOT NULL, ID_EMPRESA INT NOT NULL, DESCRICAO NVARCHAR(60) NOT NULL, CONCILIADO BIT NOT NULL);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Motivo    = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @DtEstorno = ISNULL(@DtEstorno, CONVERT(DATE, SYSDATETIME()));

        SELECT @Situacao = t.SITUACAO, @Valor = t.VALOR FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @IdTransferencia;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'ESTORNAR') = 0
            SET @Recusa = N'Você não tem permissão para estornar transferências.';
        IF @Recusa = N'' AND @Situacao IS NULL
            SET @Recusa = N'Transferência não encontrada.';
        IF @Recusa = N'' AND @Situacao = 'ESTORNADA'
            SET @Recusa = N'Esta transferência já foi estornada.';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do estorno.';

        IF @Recusa = N''
            INSERT INTO #M (ID_MOVIMENTO, ID_CONTA, ID_EMPRESA, DESCRICAO, CONCILIADO)
            SELECT m.ID_MOVIMENTO, m.ID_CONTA, c.ID_EMPRESA, c.DESCRICAO, m.CONCILIADO
            FROM BANCO.Movimento m
            INNER JOIN BANCO.Conta c ON c.ID_CONTA = m.ID_CONTA
            WHERE m.ID_TRANSFERENCIA = @IdTransferencia AND m.SITUACAO = 'ATIVO';

        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM #M)
            SET @Recusa = N'A transferência não tem movimentos ativos para estornar.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID,
                   CAST(ISNULL(@Valor, 0) AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Regras na data do estorno, nas duas contas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CONCILIADO', 'BLOQUEIO', N'O movimento na conta ' + m.DESCRICAO + N' já foi conciliado com o extrato do banco: desfaça a conciliação antes de estornar.',
               m.ID_CONTA, ''
        FROM #M m WHERE m.CONCILIADO = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(m.ID_CONTA, @DtEstorno), m.ID_CONTA, 'dtEstorno'
        FROM #M m WHERE BANCO.fn_BANCO_Caixa_Recusa(m.ID_CONTA, @DtEstorno) <> N'';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(f.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(f.MES))
               + N' está fechado na empresa da conta ' + m.DESCRICAO + N'.', m.ID_CONTA, 'dtEstorno'
        FROM #M m
        INNER JOIN FIN.Mes_Fechado f ON f.ID_EMPRESA = m.ID_EMPRESA AND f.FECHADO = 1
                                    AND f.MES = DATEFROMPARTS(YEAR(@DtEstorno), MONTH(@DtEstorno), 1);

        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_ESTORNO',
                    CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
                    REPLACE(FIN.fn_FIN_Data_Recusa('BAIXA', @DtEstorno), N'de pagamento', N'do estorno'), 'dtEstorno');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID,
                   @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @SomenteConferir = 1
        BEGIN
            SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Prévia do estorno.' AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID, @Valor AS VALOR,
                   CAST(CASE WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') THEN 1 ELSE 0 END AS BIT) AS PENDENTE,
                   CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        BEGIN TRANSACTION;

        -- concorrência: alguém estornou no meio
        UPDATE t
           SET t.SITUACAO = 'ESTORNADA', t.DT_ESTORNO = @DtEstorno, t.MOTIVO_ESTORNO = @Motivo, t.USUARIO_ESTORNO = @Usuario,
               t.DT_HORA_ESTORNO = SYSDATETIME(), t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Transferencia t WITH (UPDLOCK, HOLDLOCK)
        WHERE t.ID_TRANSFERENCIA = @IdTransferencia AND t.SITUACAO = 'ATIVA';
        SET @Linhas = @@ROWCOUNT;

        IF @Linhas = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'A transferência foi estornada por outra pessoa. Abra a lista de novo.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdTransferencia AS ID, @Valor AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'ESTORNO_TRANSFERENCIA', @Descricao = @Motivo,
             @TabelaReferencia = N'FIN.Transferencia', @IdReferencia = @IdTransferencia, @IdLote = @IdLote OUTPUT;

        UPDATE t SET t.ID_LOTE_ESTORNO = @IdLote FROM FIN.Transferencia t WHERE t.ID_TRANSFERENCIA = @IdTransferencia;

        INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_TRANSFERENCIA, SITUACAO, ID_LOTE, USUARIO_CRIACAO)
        SELECT m.ID_CONTA, @DtEstorno, -m.VALOR, m.TIPO, LEFT(N'Estorno: ' + m.HISTORICO, 200), m.DOCUMENTO, m.ID_TRANSFERENCIA, 'ESTORNADO', @IdLote, @Usuario
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        UPDATE m
           SET m.SITUACAO = 'ESTORNADO', m.DT_ALTERACAO = SYSDATETIME(), m.USUARIO_ALTERACAO = @Usuario
        FROM BANCO.Movimento m INNER JOIN #M x ON x.ID_MOVIMENTO = m.ID_MOVIMENTO;

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Transferencia', @IdTransferencia, 'ESTORNO', 'MOTIVO', N'Transferência estornada em ' + CONVERT(NVARCHAR(10), @DtEstorno, 103) + N'.',
               @Motivo, NULL, @IdUsuario, @Usuario
        UNION ALL
        SELECT N'FIN.Transferencia', @IdTransferencia, r.CODIGO, r.NIVEL, r.MENSAGEM, @Motivo, r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r WHERE r.NIVEL = 'MOTIVO';

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = 1;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Transferência estornada.' AS NVARCHAR(400)) AS MENSAGEM, @IdTransferencia AS ID, @Valor AS VALOR,
               CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #M; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível estornar a transferência. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdTransferencia AS ID, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Transferencia_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Transferencia_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Transferência entre duas contas (etapa 04g2, desenho aprovado
                em 26/11/2026). Gera um lote (origem TRANSFERENCIA), a
                FIN.Transferencia e dois BANCO.Movimento TIPO TRANSFERENCIA
                (saída na origem, entrada no destino). Tudo-ou-nada.
                Regras (mesmo contrato da baixa: BLOQUEIO, MOTIVO, AVISO;
                @SomenteConferir = 1 é a prévia), sempre nas duas pontas:
                  BLOQUEIO  conta inexistente, desativada ou na lixeira;
                            caixa fechado (BANCO.fn_BANCO_Caixa_Recusa); mês
                            fechado da empresa da conta; trava de datas para
                            quem não tem LANCAR_RETROATIVO; entre empresas
                            com FIN_TRANSF_ENTRE_EMPRESAS = BLOQUEIO;
                  MOTIVO    trava de datas com LANCAR_RETROATIVO;
                  AVISO     entre empresas do grupo (ENTRE_EMPRESAS, com
                            FIN_TRANSF_ENTRE_EMPRESAS = AVISO); saldo da
                            origem na data, mais o limite, menor que o valor
                            (SALDO_INSUFICIENTE).
                Avisos e motivos em SIS.Aviso_Confirmado (TABELA
                FIN.Transferencia).
                Permissão: INCLUIR em BANCO_TRANSFERENCIA.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, ID_LOTE, PENDENTE,
                AVISOS (JSON: codigo, nivel, mensagem, idReferencia, campo).
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04g2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = 2, @DtTransferencia = '2026-11-27', @IdContaOrigem = 1,
    --      @IdContaDestino = 2, @Valor = 100, @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Transferencia_Gravar]
    @IdUsuario          INT,
    @DtTransferencia    DATE            = NULL,
    @IdContaOrigem      INT             = NULL,
    @IdContaDestino     INT             = NULL,
    @Valor              DECIMAL(18,2)   = NULL,
    @Historico          NVARCHAR(200)   = NULL,
    @Documento          NVARCHAR(40)    = NULL,
    @AvisosConfirmados  NVARCHAR(1000)  = NULL,
    @Motivo             NVARCHAR(400)   = NULL,
    @SomenteConferir    BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Transferencia_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @EntreEmp     VARCHAR(10);
    DECLARE @IdLote       BIGINT;
    DECLARE @Id           BIGINT;
    DECLARE @NomeOrigem   NVARCHAR(60);
    DECLARE @NomeDestino  NVARCHAR(60);
    DECLARE @HistOrigem   NVARCHAR(200);
    DECLARE @HistDestino  NVARCHAR(200);
    DECLARE @Saldo        DECIMAL(18,2);
    DECLARE @Limite       DECIMAL(18,2);
    DECLARE @TemSaldo     BIT;

    CREATE TABLE #C (PONTA VARCHAR(7) NOT NULL PRIMARY KEY, ID_CONTA INT NULL, ID_EMPRESA INT NULL, DESCRICAO NVARCHAR(60) NULL,
                     ATIVO BIT NULL, NA_LIXEIRA BIT NULL);
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Historico         = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Documento         = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Motivo            = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');

        INSERT INTO #C (PONTA, ID_CONTA, ID_EMPRESA, DESCRICAO, ATIVO, NA_LIXEIRA)
        SELECT v.PONTA, c.ID_CONTA, c.ID_EMPRESA, c.DESCRICAO, c.ATIVO, CAST(CASE WHEN c.DT_EXCLUSAO IS NULL THEN 0 ELSE 1 END AS BIT)
        FROM (VALUES (CAST('ORIGEM' AS VARCHAR(7)), @IdContaOrigem), ('DESTINO', @IdContaDestino)) v (PONTA, ID)
        LEFT JOIN BANCO.Conta c ON c.ID_CONTA = v.ID;

        SELECT @NomeOrigem  = ISNULL(DESCRICAO, N'') FROM #C WHERE PONTA = 'ORIGEM';
        SELECT @NomeDestino = ISNULL(DESCRICAO, N'') FROM #C WHERE PONTA = 'DESTINO';

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para incluir transferências.';
        IF @Recusa = N'' AND @DtTransferencia IS NULL
            SET @Recusa = N'Informe a data da transferência.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #C WHERE PONTA = 'ORIGEM' AND ID_CONTA IS NULL)
            SET @Recusa = N'Escolha a conta de origem (de onde sai o dinheiro).';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM #C WHERE PONTA = 'DESTINO' AND ID_CONTA IS NULL)
            SET @Recusa = N'Escolha a conta de destino (para onde vai o dinheiro).';
        IF @Recusa = N'' AND @IdContaOrigem = @IdContaDestino
            SET @Recusa = N'A conta de origem e a de destino precisam ser diferentes.';
        IF @Recusa = N'' AND ISNULL(@Valor, 0) <= 0
            SET @Recusa = N'Informe o valor da transferência.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID,
                   CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Regras (nas duas pontas)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CONTA_INATIVA', 'BLOQUEIO',
               N'A conta ' + c.DESCRICAO + CASE WHEN c.NA_LIXEIRA = 1 THEN N' está na lixeira.' ELSE N' está desativada.' END,
               c.ID_CONTA, CASE c.PONTA WHEN 'ORIGEM' THEN 'idContaOrigem' ELSE 'idContaDestino' END
        FROM #C c WHERE c.ATIVO = 0 OR c.NA_LIXEIRA = 1;

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'CAIXA_FECHADO', 'BLOQUEIO', BANCO.fn_BANCO_Caixa_Recusa(c.ID_CONTA, @DtTransferencia), c.ID_CONTA, 'dtTransferencia'
        FROM #C c WHERE BANCO.fn_BANCO_Caixa_Recusa(c.ID_CONTA, @DtTransferencia) <> N'';

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
        SELECT 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES))
               + N' está fechado na empresa da conta ' + c.DESCRICAO + N'.', c.ID_CONTA, 'dtTransferencia'
        FROM #C c
        INNER JOIN FIN.Mes_Fechado m ON m.ID_EMPRESA = c.ID_EMPRESA AND m.FECHADO = 1
                                    AND m.MES = DATEFROMPARTS(YEAR(@DtTransferencia), MONTH(@DtTransferencia), 1);

        IF FIN.fn_FIN_Data_Recusa('BAIXA', @DtTransferencia) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_TRANSFERENCIA',
                    CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO') = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
                    REPLACE(FIN.fn_FIN_Data_Recusa('BAIXA', @DtTransferencia), N'de pagamento', N'da transferência'), 'dtTransferencia');

        SET @EntreEmp = UPPER(ISNULL(NULLIF(LTRIM(RTRIM(SIS.fn_SIS_Parametro('FIN_TRANSF_ENTRE_EMPRESAS'))), N''), N'AVISO'));
        IF @EntreEmp IN ('AVISO', 'BLOQUEIO')
           AND (SELECT COUNT(DISTINCT ID_EMPRESA) FROM #C) > 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'ENTRE_EMPRESAS', @EntreEmp,
                   CASE WHEN @EntreEmp = 'BLOQUEIO'
                        THEN N'Transferência entre contas de empresas diferentes não é permitida (parâmetro FIN_TRANSF_ENTRE_EMPRESAS).'
                        ELSE N'As contas são de empresas diferentes do grupo (' + ISNULL(NULLIF(eo.NOME_FANTASIA, N''), eo.RAZAO_SOCIAL) + N' → ' + ISNULL(NULLIF(ed.NOME_FANTASIA, N''), ed.RAZAO_SOCIAL)
                             + N'). Confira com a contabilidade (empréstimo entre empresas).' END,
                   'idContaDestino'
            FROM #C o
            INNER JOIN #C d ON d.PONTA = 'DESTINO'
            LEFT  JOIN CAD.Empresa eo ON eo.ID_EMPRESA = o.ID_EMPRESA
            LEFT  JOIN CAD.Empresa ed ON ed.ID_EMPRESA = d.ID_EMPRESA
            WHERE o.PONTA = 'ORIGEM';

        SELECT @Saldo = s.SALDO, @Limite = s.LIMITE_CREDITO, @TemSaldo = s.TEM_SALDO
        FROM BANCO.fn_BANCO_Conta_Saldo(@IdContaOrigem, @DtTransferencia) s;
        IF @TemSaldo = 1 AND @Saldo + ISNULL(@Limite, 0) < @Valor
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            VALUES ('SALDO_INSUFICIENTE', 'AVISO',
                    N'O saldo da conta ' + @NomeOrigem + N' em ' + CONVERT(NVARCHAR(10), @DtTransferencia, 103) + N' é de '
                    + FORMAT(@Saldo, 'N2', 'pt-BR') + CASE WHEN ISNULL(@Limite, 0) > 0 THEN N' (limite ' + FORMAT(@Limite, 'N2', 'pt-BR') + N')' ELSE N'' END
                    + N', menor que o valor transferido. A conta ficará negativa.', @IdContaOrigem, 'valor');

        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID,
                   CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF (EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Pendente = 0 THEN N'Nada a confirmar.'
                             WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5
                                  THEN N'Informe o motivo (justificativa) para gravar a transferência.'
                             ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_LOTE, @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- Gravação
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Gravação';
        SET @Usuario     = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @HistOrigem  = LEFT(N'Transferência para ' + @NomeDestino + CASE WHEN @Historico <> N'' THEN N': ' + @Historico ELSE N'' END, 200);
        SET @HistDestino = LEFT(N'Transferência de ' + @NomeOrigem + CASE WHEN @Historico <> N'' THEN N': ' + @Historico ELSE N'' END, 200);

        BEGIN TRANSACTION;

        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'TRANSFERENCIA', @Descricao = @HistOrigem,
             @TabelaReferencia = N'FIN.Transferencia', @IdReferencia = NULL, @IdLote = @IdLote OUTPUT;

        INSERT INTO FIN.Transferencia (DT_TRANSFERENCIA, ID_CONTA_ORIGEM, ID_CONTA_DESTINO, VALOR, HISTORICO, DOCUMENTO, SITUACAO, ID_LOTE, USUARIO_CRIACAO)
        VALUES (@DtTransferencia, @IdContaOrigem, @IdContaDestino, @Valor, @Historico, @Documento, 'ATIVA', @IdLote, @Usuario);
        SET @Id = SCOPE_IDENTITY();

        INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO, DOCUMENTO, ID_TRANSFERENCIA, SITUACAO, ID_LOTE, USUARIO_CRIACAO)
        VALUES (@IdContaOrigem,  @DtTransferencia, -@Valor, 'TRANSFERENCIA', @HistOrigem,  @Documento, @Id, 'ATIVO', @IdLote, @Usuario),
               (@IdContaDestino, @DtTransferencia,  @Valor, 'TRANSFERENCIA', @HistDestino, @Documento, @Id, 'ATIVO', @IdLote, @Usuario);

        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Transferencia', @Id, r.CODIGO, r.NIVEL, r.MENSAGEM, CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END,
               r.ID_REFERENCIA, @IdUsuario, @Usuario
        FROM #Regra r
        WHERE r.NIVEL IN ('AVISO', 'MOTIVO');

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = 1;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Transferência gravada.' AS NVARCHAR(400)) AS MENSAGEM, @Id AS ID, @IdLote AS ID_LOTE,
               CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #C; DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a transferência. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS BIGINT) AS ID_LOTE, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Habilitacao_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Habilitacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Liga ou desliga um módulo ou uma tela para uso (pedido 5 do
                Celso; tela Sistema › Módulos e telas, P30): @Tipo 'MODULO'
                (código do módulo, ex.: FIN) ou 'TELA' (código do item, ex.:
                BANCO_CONCILIACAO).
                Regras:
                  - não desliga o que é protegido (módulo SIS e a tela
                    "Módulos e telas"), para o administrador geral nunca se
                    trancar fora;
                  - a licença manda: não liga módulo nem tela de módulo fora
                    da licença;
                  - dependências (SIS.Modulo_Dependencia): ligar um módulo
                    exige os módulos de que ele precisa; desligar um módulo de
                    que outro ligado precisa é recusado. Com @Cascata = 1 liga
                    (ou desliga) os outros junto;
                  - @SoTeste = 1 (só tela ligada): aparece só para os usuários
                    de teste (SIS.Usuario.TESTADOR) e para o nível 2;
                  - motivo obrigatório (parâmetro MODULOS_MOTIVO_OBRIGATORIO);
                    fica na linha (MOTIVO_HABILITACAO) e na auditoria;
                  - desligar só esconde: nenhum dado é apagado;
                  - cada mudança vai para SIS.Habilitacao_Historico (aba
                    Histórico), além da auditoria;
                  - tela nova ainda não revisada (DT_HABILITACAO vazia) pode
                    ser "mantida desligada": grava o motivo e sai do aviso de
                    telas novas.
                @Conferir = 1: não grava; devolve o que vai acontecer
                (AFETADOS em JSON, QTD_USUARIOS que perdem acesso) para a tela
                pedir a confirmação.
                Permissão: SIS_MODULO / ALTERAR (só o administrador geral).
                Devolve 1 linha: SUCESSO, MENSAGEM, PRECISA_CONFIRMAR,
                QTD_USUARIOS, AFETADOS (JSON: TIPO, CODIGO, NOME, EFEITO).

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (05/12/2026) - P30: licença conferida ao ligar, dependências entre
                        módulos (com cascata), só para teste, motivo
                        obrigatório, prévia (@Conferir), revisão de tela nova
                        ("manter desligada") e usuários afetados.
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL): ver sql/testes/SIS/P30_Homologacao_Modulos.sql.
    -- EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = 2, @Tipo = 'MODULO', @Codigo = 'BANCO', @Habilitado = 0, @Conferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Habilitacao_Gravar]
    @IdUsuario   INT,
    @Tipo        VARCHAR(10),
    @Codigo      VARCHAR(40),
    @Habilitado  BIT,
    @SoTeste     BIT           = 0,
    @Motivo      NVARCHAR(400) = N'',
    @Cascata     BIT           = 0,
    @Conferir    BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[SIS].[SIS_Habilitacao_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @IdModulo     INT;
    DECLARE @IdItem       INT;
    DECLARE @NomeAlvo     NVARCHAR(80)  = N'';
    DECLARE @ModuloLic    BIT           = 0;
    DECLARE @ModuloHab    BIT           = 0;
    DECLARE @ModuloNome   NVARCHAR(60)  = N'';
    DECLARE @HabAtual     BIT           = 0;
    DECLARE @SoTesteAtual BIT           = 0;
    DECLARE @Revisado     BIT           = 1;
    DECLARE @QtdCascata   INT           = 0;
    DECLARE @ListaCascata NVARCHAR(400) = N'';
    DECLARE @QtdUsuarios  INT           = 0;
    DECLARE @Afetados     NVARCHAR(MAX) = N'[]';
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Linhas       INT           = 0;
    DECLARE @MotivoJunto  NVARCHAR(400);
    DECLARE @Saida TABLE (TIPO VARCHAR(10), CODIGO VARCHAR(40), NOME NVARCHAR(100), HAB_ANTES BIT, HAB_DEPOIS BIT,
                          TESTE_ANTES BIT, TESTE_DEPOIS BIT, MOTIVO NVARCHAR(400));

    BEGIN TRY
        DROP TABLE IF EXISTS #Mudanca;
        CREATE TABLE #Mudanca
        (
            TIPO       VARCHAR(10)   NOT NULL,
            ID         INT           NOT NULL,
            CODIGO     VARCHAR(40)   NOT NULL,
            NOME       NVARCHAR(80)  NOT NULL,
            HABILITADO BIT           NOT NULL,
            SO_TESTE   BIT           NOT NULL,
            PRINCIPAL  BIT           NOT NULL,
            EFEITO     NVARCHAR(200) NOT NULL
        );

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para ligar ou desligar módulos e telas.';

        SET @Usuario    = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @Tipo       = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Codigo     = UPPER(LTRIM(RTRIM(ISNULL(@Codigo, ''))));
        SET @Habilitado = ISNULL(@Habilitado, 0);
        SET @SoTeste    = CASE WHEN @Tipo = 'TELA' AND @Habilitado = 1 THEN ISNULL(@SoTeste, 0) ELSE 0 END;
        SET @Motivo     = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Cascata    = ISNULL(@Cascata, 0);
        SET @Conferir   = ISNULL(@Conferir, 0);

        IF @Recusa = N'' AND @Tipo NOT IN ('MODULO', 'TELA')
            SET @Recusa = N'Informe se é módulo ou tela.';

        IF @Recusa = N'' AND @Tipo = 'MODULO'
            SELECT @IdModulo = m.ID_MODULO, @NomeAlvo = m.NOME, @ModuloLic = m.LIBERADO_LICENCA, @ModuloHab = m.HABILITADO,
                   @ModuloNome = m.NOME, @HabAtual = m.HABILITADO, @Revisado = CASE WHEN m.DT_HABILITACAO IS NULL THEN 0 ELSE 1 END
            FROM SIS.Modulo m
            WHERE m.CODIGO = @Codigo AND m.ATIVO = 1;

        IF @Recusa = N'' AND @Tipo = 'TELA'
            SELECT @IdItem = i.ID_ITEM, @IdModulo = m.ID_MODULO, @NomeAlvo = i.NOME, @ModuloLic = m.LIBERADO_LICENCA,
                   @ModuloHab = m.HABILITADO, @ModuloNome = m.NOME, @HabAtual = i.HABILITADO, @SoTesteAtual = i.SO_TESTE,
                   @Revisado = CASE WHEN i.DT_HABILITACAO IS NULL THEN 0 ELSE 1 END
            FROM SIS.Item i
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
            WHERE i.CODIGO = @Codigo AND i.TIPO = 'TELA' AND i.ATIVO = 1;

        IF @Recusa = N'' AND @IdModulo IS NULL
            SET @Recusa = CASE WHEN @Tipo = 'MODULO' THEN N'Módulo não encontrado.' ELSE N'Tela não encontrada.' END;

        IF @Recusa = N'' AND ((@Tipo = 'MODULO' AND @Codigo = 'SIS') OR (@Tipo = 'TELA' AND @Codigo = 'SIS_MODULO'))
           AND (@Habilitado = 0 OR @SoTeste = 1)
            SET @Recusa = N'Este item é protegido: não pode ser desligado nem ficar só para teste.';

        IF @Recusa = N'' AND @Habilitado = 1 AND @ModuloLic = 0
            SET @Recusa = N'O módulo ' + @ModuloNome + N' não está na licença: não pode ser ligado.';

        IF @Recusa = N'' AND @Conferir = 0 AND @Motivo = N'' AND SIS.fn_SIS_Parametro_SN('MODULOS_MOTIVO_OBRIGATORIO') = 1
            SET @Recusa = N'Informe o motivo (fica no histórico).';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS BIT) AS PRECISA_CONFIRMAR,
                   CAST(0 AS INT) AS QTD_USUARIOS, CAST(N'[]' AS NVARCHAR(MAX)) AS AFETADOS;
            DROP TABLE IF EXISTS #Mudanca;
            RETURN;
        END;

        SET @EtapaAtual = 'Montagem das mudanças';
        INSERT INTO #Mudanca (TIPO, ID, CODIGO, NOME, HABILITADO, SO_TESTE, PRINCIPAL, EFEITO)
        VALUES (@Tipo, ISNULL(@IdItem, @IdModulo), @Codigo, @NomeAlvo, @Habilitado, @SoTeste, 1,
                CASE WHEN @Habilitado = @HabAtual AND @SoTeste = @SoTesteAtual THEN N'Continua como está'
                     WHEN @Habilitado = 0 THEN N'Desligado'
                     WHEN @SoTeste = 1 THEN N'Ligado só para teste'
                     ELSE N'Ligado para todos' END);

        -- Ligar módulo: módulos de que ele precisa (em cadeia) e que estão desligados
        IF @Tipo = 'MODULO' AND @Habilitado = 1
        BEGIN
            WITH Req AS
            (
                SELECT d.ID_MODULO_REQUERIDO AS ID_MODULO, 1 AS NIVEL
                FROM SIS.Modulo_Dependencia d WHERE d.ID_MODULO = @IdModulo AND d.ATIVO = 1
                UNION ALL
                SELECT d.ID_MODULO_REQUERIDO, r.NIVEL + 1
                FROM Req r INNER JOIN SIS.Modulo_Dependencia d ON d.ID_MODULO = r.ID_MODULO AND d.ATIVO = 1
                WHERE r.NIVEL < 10
            )
            INSERT INTO #Mudanca (TIPO, ID, CODIGO, NOME, HABILITADO, SO_TESTE, PRINCIPAL, EFEITO)
            SELECT DISTINCT 'MODULO', m.ID_MODULO, m.CODIGO, m.NOME, CAST(1 AS BIT), CAST(0 AS BIT), CAST(0 AS BIT),
                   CASE WHEN m.LIBERADO_LICENCA = 0 THEN N'Fora da licença' ELSE N'Ligado junto (é necessário)' END
            FROM Req r
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = r.ID_MODULO
            WHERE m.HABILITADO = 0 AND m.ATIVO = 1;

            IF EXISTS (SELECT 1 FROM #Mudanca x WHERE x.EFEITO = N'Fora da licença')
            BEGIN
                SELECT CAST(0 AS BIT) AS SUCESSO,
                       CAST(N'Não dá para ligar: precisa de módulo fora da licença (' +
                            ISNULL(STUFF((SELECT N', ' + x.NOME FROM #Mudanca x WHERE x.EFEITO = N'Fora da licença' FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'') + N').' AS NVARCHAR(400)) AS MENSAGEM,
                       CAST(0 AS BIT) AS PRECISA_CONFIRMAR, CAST(0 AS INT) AS QTD_USUARIOS, CAST(N'[]' AS NVARCHAR(MAX)) AS AFETADOS;
                DROP TABLE IF EXISTS #Mudanca;
                RETURN;
            END;
        END;

        -- Desligar módulo: módulos ligados que precisam dele (em cadeia)
        IF @Tipo = 'MODULO' AND @Habilitado = 0
        BEGIN
            WITH Dep AS
            (
                SELECT d.ID_MODULO, 1 AS NIVEL
                FROM SIS.Modulo_Dependencia d WHERE d.ID_MODULO_REQUERIDO = @IdModulo AND d.ATIVO = 1
                UNION ALL
                SELECT d.ID_MODULO, r.NIVEL + 1
                FROM Dep r INNER JOIN SIS.Modulo_Dependencia d ON d.ID_MODULO_REQUERIDO = r.ID_MODULO AND d.ATIVO = 1
                WHERE r.NIVEL < 10
            )
            INSERT INTO #Mudanca (TIPO, ID, CODIGO, NOME, HABILITADO, SO_TESTE, PRINCIPAL, EFEITO)
            SELECT DISTINCT 'MODULO', m.ID_MODULO, m.CODIGO, m.NOME, CAST(0 AS BIT), CAST(0 AS BIT), CAST(0 AS BIT), N'Desligado junto (precisa deste)'
            FROM Dep r
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = r.ID_MODULO
            WHERE m.HABILITADO = 1 AND m.ATIVO = 1 AND m.CODIGO <> 'SIS';
        END;

        SELECT @QtdCascata = COUNT(*) FROM #Mudanca x WHERE x.PRINCIPAL = 0;
        SET @ListaCascata = ISNULL(STUFF((SELECT N', ' + x.NOME FROM #Mudanca x WHERE x.PRINCIPAL = 0 ORDER BY x.NOME
                                          FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'');

        -- Usuários que perdem o acesso (hoje veem alguma tela que vai sumir para eles)
        SET @EtapaAtual = 'Usuários afetados';
        SELECT @QtdUsuarios = COUNT(DISTINCT v.ID_USUARIO)
        FROM SIS.vw_SIS_Permissao_Efetiva v
        INNER JOIN SIS.Usuario u ON u.ID_USUARIO = v.ID_USUARIO
        INNER JOIN SIS.Perfil  p ON p.ID_PERFIL  = u.ID_PERFIL
        WHERE v.ACAO_CODIGO = 'VER'
          AND (   v.ID_MODULO IN (SELECT x.ID FROM #Mudanca x WHERE x.TIPO = 'MODULO' AND x.HABILITADO = 0)
               OR (@Tipo = 'TELA' AND v.ID_ITEM = @IdItem AND (@Habilitado = 0 OR (@SoTeste = 1 AND u.TESTADOR = 0 AND p.NIVEL_ADMIN < 2))));

        SET @Afetados = ISNULL((SELECT x.TIPO, x.CODIGO, x.NOME, x.EFEITO, x.PRINCIPAL
                                FROM #Mudanca x ORDER BY x.PRINCIPAL DESC, x.NOME
                                FOR JSON PATH), N'[]');

        SET @Mensagem =
            CASE WHEN @Habilitado = @HabAtual AND @SoTeste = @SoTesteAtual AND @QtdCascata = 0
                 THEN CASE WHEN @Revisado = 0 THEN N'Fica como está; a tela sai do aviso de telas novas.' ELSE N'Nenhuma alteração.' END
                 WHEN @Habilitado = 1 AND @QtdCascata > 0 THEN N'Para ligar ' + @NomeAlvo + N' é preciso ligar junto: ' + @ListaCascata + N'.'
                 WHEN @Habilitado = 0 AND @QtdCascata > 0 THEN N'Desligar ' + @NomeAlvo + N' desliga junto: ' + @ListaCascata + N'.'
                 WHEN @Habilitado = 0 THEN @NomeAlvo + N' deixa de aparecer no menu. Nenhum dado é apagado.'
                 WHEN @SoTeste = 1 THEN @NomeAlvo + N' aparece só para os usuários de teste e o administrador geral.'
                 ELSE @NomeAlvo + N' aparece para quem tem permissão no perfil.' END
            + CASE WHEN @Habilitado = 1 AND @Tipo = 'TELA' AND @ModuloHab = 0
                   THEN N' Atenção: o módulo ' + @ModuloNome + N' está desligado; a tela só aparece quando ele for ligado.' ELSE N'' END
            + CASE WHEN @QtdUsuarios > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdUsuarios) + N' usuário(s) perdem o acesso.' ELSE N'' END;

        -- Prévia, ou cascata sem a confirmação
        IF @Conferir = 1 OR (@QtdCascata > 0 AND @Cascata = 0)
        BEGIN
            SELECT CAST(CASE WHEN @Conferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(LEFT(@Mensagem, 400) AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(CASE WHEN @QtdCascata > 0 OR @QtdUsuarios > 0 THEN 1 ELSE 0 END AS BIT) AS PRECISA_CONFIRMAR,
                   CAST(@QtdUsuarios AS INT) AS QTD_USUARIOS,
                   CAST(@Afetados AS NVARCHAR(MAX)) AS AFETADOS;
            DROP TABLE IF EXISTS #Mudanca;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @MotivoJunto = LEFT(N'Junto com ' + @NomeAlvo + N': ' + @Motivo, 400);

        BEGIN TRANSACTION;

            UPDATE m
               SET m.HABILITADO = x.HABILITADO,
                   m.MOTIVO_HABILITACAO = CASE WHEN x.PRINCIPAL = 1 THEN @Motivo ELSE @MotivoJunto END,
                   m.DT_HABILITACAO = @Agora, m.USUARIO_HABILITACAO = @Usuario,
                   m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            OUTPUT 'MODULO', inserted.CODIGO, inserted.NOME, deleted.HABILITADO, inserted.HABILITADO, CAST(0 AS BIT), CAST(0 AS BIT), inserted.MOTIVO_HABILITACAO
              INTO @Saida (TIPO, CODIGO, NOME, HAB_ANTES, HAB_DEPOIS, TESTE_ANTES, TESTE_DEPOIS, MOTIVO)
            FROM SIS.Modulo m
            INNER JOIN #Mudanca x ON x.TIPO = 'MODULO' AND x.ID = m.ID_MODULO
            WHERE m.HABILITADO <> x.HABILITADO OR m.DT_HABILITACAO IS NULL;
            SET @Linhas = @@ROWCOUNT;

            UPDATE i
               SET i.HABILITADO = x.HABILITADO, i.SO_TESTE = x.SO_TESTE,
                   i.MOTIVO_HABILITACAO = @Motivo,
                   i.DT_HABILITACAO = @Agora, i.USUARIO_HABILITACAO = @Usuario,
                   i.DT_ALTERACAO = @Agora, i.USUARIO_ALTERACAO = @Usuario
            OUTPUT 'TELA', inserted.CODIGO, inserted.NOME, deleted.HABILITADO, inserted.HABILITADO, deleted.SO_TESTE, inserted.SO_TESTE, inserted.MOTIVO_HABILITACAO
              INTO @Saida (TIPO, CODIGO, NOME, HAB_ANTES, HAB_DEPOIS, TESTE_ANTES, TESTE_DEPOIS, MOTIVO)
            FROM SIS.Item i
            INNER JOIN #Mudanca x ON x.TIPO = 'TELA' AND x.ID = i.ID_ITEM
            WHERE i.HABILITADO <> x.HABILITADO OR i.SO_TESTE <> x.SO_TESTE OR i.DT_HABILITACAO IS NULL;
            SET @Linhas = @Linhas + @@ROWCOUNT;

            INSERT INTO SIS.Habilitacao_Historico (DT_OPERACAO, USUARIO, TIPO, CODIGO, NOME, ACAO, MOTIVO, JUNTO_COM)
            SELECT @Agora, ISNULL(@Usuario, N''), s.TIPO, s.CODIGO, s.NOME,
                   CASE WHEN s.HAB_ANTES = 1 AND s.HAB_DEPOIS = 0 THEN 'DESLIGOU'
                        WHEN s.HAB_ANTES = 0 AND s.HAB_DEPOIS = 1 THEN CASE WHEN s.TESTE_DEPOIS = 1 THEN 'LIGOU_TESTE' ELSE 'LIGOU' END
                        WHEN s.TESTE_ANTES = 0 AND s.TESTE_DEPOIS = 1 THEN 'SO_TESTE'
                        WHEN s.TESTE_ANTES = 1 AND s.TESTE_DEPOIS = 0 THEN 'LIBEROU_TODOS'
                        ELSE 'REVISOU' END,
                   @Motivo,
                   CASE WHEN s.CODIGO = @Codigo AND s.TIPO = @Tipo THEN N'' ELSE LEFT(@NomeAlvo, 80) END
            FROM @Saida s;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 0 THEN N'Nenhuma alteração.'
                         ELSE LEFT(N'Gravado. ' + @Mensagem, 400) END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS BIT) AS PRECISA_CONFIRMAR,
               CAST(@QtdUsuarios AS INT) AS QTD_USUARIOS,
               CAST(@Afetados AS NVARCHAR(MAX)) AS AFETADOS;

        DROP TABLE IF EXISTS #Mudanca;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Mudanca;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a habilitação. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS BIT) AS PRECISA_CONFIRMAR, CAST(0 AS INT) AS QTD_USUARIOS, CAST(N'[]' AS NVARCHAR(MAX)) AS AFETADOS;
    END CATCH;
END;
GO

PRINT N'Pacote p33b3 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
