/*******************************************************************************
  Pacote      : PF3 - permissoes: anexo, historico, desfazer e exclusao de lancamento so pela tela dele (contas a pagar ou a receber), fn_SIS_Item_Tem_Registro; banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote pf2 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/PF3_Homologacao_Permissoes.sql, 02c, 04b, 04b2, 03d_Registro_Existe, 04f e B5c2.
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
-- Arquivo: sql/objetos/SIS/SIS.fn_SIS_Item_Tem_Registro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[fn_SIS_Item_Tem_Registro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : 1 se a tela (@Item) mantém este registro; 0 caso contrário.
                Nunca NULL. É a fn_SIS_Item_Tem_Tabela mais a conferência do
                registro quando duas telas dividem a mesma tabela: um
                lançamento a pagar só vale pela tela Contas a pagar e um a
                receber só pela Contas a receber (quem só tem permissão numa
                delas não vê nem exclui o anexo ou o histórico da outra).
                Registro inexistente: vale a conferência da tabela (quem chama
                já trata "não encontrado").

  Changelog:
    v1.0 (24/12/2026) - Criação (PF3, pente fino da 3.6).

  Homologação:
    -- SELECT SIS.fn_SIS_Item_Tem_Registro('FIN_PAGAR', 'FIN.Lancamento', 1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [SIS].[fn_SIS_Item_Tem_Registro] (@Item VARCHAR(40), @Tabela NVARCHAR(256), @IdRegistro BIGINT)
RETURNS BIT
AS
BEGIN
    IF SIS.fn_SIS_Item_Tem_Tabela(@Item, @Tabela) = 0 RETURN 0;

    IF LTRIM(RTRIM(@Tabela)) = N'FIN.Lancamento' AND @Item IN ('FIN_PAGAR', 'FIN_RECEBER')
       AND EXISTS (SELECT 1 FROM FIN.Lancamento l
                   WHERE l.ID_LANCAMENTO = @IdRegistro AND l.TIPO <> CASE @Item WHEN 'FIN_PAGAR' THEN 'P' ELSE 'R' END)
        RETURN 0;

    RETURN 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Anexo_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Anexo_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Anexos de um registro (aba "Anexos" das telas), mais recente
                primeiro. @IncluirExcluidos = 1 mostra também os excluídos
                (com quem excluiu, quando e o motivo).
                Permissão: VER na tela (@Item), que precisa manter a tabela.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (25/11/2026) - Etapa 04d (P12): DT_VALIDADE e VENCIDO (validade antes de hoje).
    v1.2 (24/12/2026) - PF3: a tela só vale para o registro dela (contas a pagar ou
                        a receber; fn_SIS_Item_Tem_Registro).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Anexo_Listar @IdUsuario = 2, @Item = 'SIS_USUARIO', @Tabela = N'SIS.Usuario', @IdRegistro = 3;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Anexo_Listar]
    @IdUsuario         INT,
    @Item              VARCHAR(40),
    @Tabela            NVARCHAR(256),
    @IdRegistro        BIGINT,
    @IncluirExcluidos  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Anexo_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        SET @Tabela = LTRIM(RTRIM(ISNULL(@Tabela, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver estes anexos.', 1;
        IF SIS.fn_SIS_Item_Tem_Registro(@Item, @Tabela, @IdRegistro) = 0
            THROW 50001, N'Esta tela não mostra anexos desse tipo de registro.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT a.ID_ANEXO,
               t.CODIGO                              AS TIPO_CODIGO,
               t.NOME                                AS TIPO_NOME,
               a.NOME_ORIGINAL,
               a.EXTENSAO,
               a.TAMANHO_BYTES,
               a.DESCRICAO,
               a.DT_VALIDADE,
               CAST(CASE WHEN a.DT_VALIDADE < CONVERT(DATE, SYSDATETIME()) THEN 1 ELSE 0 END AS BIT) AS VENCIDO,
               a.SITUACAO,
               a.DT_CRIACAO,
               a.USUARIO_CRIACAO,
               a.DT_EXCLUSAO,
               ISNULL(a.USUARIO_EXCLUSAO, N'')       AS USUARIO_EXCLUSAO,
               ISNULL(a.MOTIVO_EXCLUSAO, N'')        AS MOTIVO_EXCLUSAO
        FROM SIS.Anexo a WITH (NOLOCK)
        INNER JOIN SIS.Anexo_Tipo t WITH (NOLOCK) ON t.ID_ANEXO_TIPO = a.ID_ANEXO_TIPO
        WHERE a.TABELA_REFERENCIA = @Tabela
          AND a.ID_REFERENCIA = @IdRegistro
          AND (ISNULL(@IncluirExcluidos, 0) = 1 OR a.SITUACAO = 'ATIVO')
        ORDER BY a.ID_ANEXO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os anexos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Anexo_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Anexo_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Dados para a API entregar o arquivo de um anexo (download):
                caminho completo (ANEXO_PASTA_RAIZ + PASTA_RELATIVA +
                NOME_ARQUIVO), nome original e hash para conferir o arquivo.
                Só anexo ativo, de tabela mantida pela tela (@Item).
                Permissão: VER na tela.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (24/12/2026) - PF3: a tela só vale para o registro dela (contas a pagar ou
                        a receber; fn_SIS_Item_Tem_Registro).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Anexo_Obter @IdUsuario = 2, @Item = 'SIS_USUARIO', @IdAnexo = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Anexo_Obter]
    @IdUsuario  INT,
    @Item       VARCHAR(40),
    @IdAnexo    BIGINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Anexo_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Tabela     NVARCHAR(256);
    DECLARE @IdRegistro BIGINT;
    DECLARE @Raiz       NVARCHAR(4000);

    BEGIN TRY
        SELECT @Tabela = a.TABELA_REFERENCIA, @IdRegistro = a.ID_REFERENCIA
        FROM SIS.Anexo a WITH (NOLOCK)
        WHERE a.ID_ANEXO = @IdAnexo AND a.SITUACAO = 'ATIVO';

        IF @Tabela IS NULL
            THROW 50001, N'Anexo não encontrado.', 1;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 0 OR SIS.fn_SIS_Item_Tem_Registro(@Item, @Tabela, @IdRegistro) = 0
            THROW 50001, N'Você não tem permissão para abrir este anexo.', 1;

        SET @Raiz = SIS.fn_SIS_Parametro('ANEXO_PASTA_RAIZ');
        IF RIGHT(@Raiz, 1) <> N'\' SET @Raiz = @Raiz + N'\';

        SET @EtapaAtual = 'Consulta';
        SELECT a.ID_ANEXO,
               a.NOME_ORIGINAL,
               a.EXTENSAO,
               a.TAMANHO_BYTES,
               a.HASH_SHA256,
               CAST(@Raiz + CASE WHEN a.PASTA_RELATIVA = '' THEN N'' ELSE CONVERT(NVARCHAR(50), a.PASTA_RELATIVA) + N'\' END
                    + CONVERT(NVARCHAR(100), a.NOME_ARQUIVO) AS NVARCHAR(4000)) AS CAMINHO_COMPLETO
        FROM SIS.Anexo a WITH (NOLOCK)
        WHERE a.ID_ANEXO = @IdAnexo;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível abrir o anexo. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Anexo_Excluir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Anexo_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Exclui um anexo sem apagar (regra 56): marca SITUACAO =
                'EXCLUIDO' com quem, quando e o motivo (obrigatório). O arquivo
                continua em disco e o anexo continua visível com "mostrar
                excluídos".
                Permissão: ALTERAR na tela (@Item), que precisa manter a tabela.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_ANEXO.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (24/12/2026) - PF3: a tela só vale para o registro dela (contas a pagar ou
                        a receber; fn_SIS_Item_Tem_Registro).

  Homologação (LOCAL): ver sql/testes/SIS/02c_Homologacao_SIS.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Anexo_Excluir]
    @IdUsuario  INT,
    @Item       VARCHAR(40),
    @IdAnexo    BIGINT,
    @Motivo     NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Anexo_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Tabela     NVARCHAR(256);
    DECLARE @IdRegistro BIGINT;
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Linhas     INT           = 0;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        SELECT @Tabela = a.TABELA_REFERENCIA, @IdRegistro = a.ID_REFERENCIA FROM SIS.Anexo a WHERE a.ID_ANEXO = @IdAnexo AND a.SITUACAO = 'ATIVO';

        IF @Tabela IS NULL
            SET @Recusa = N'Anexo não encontrado ou já excluído.';
        IF @Recusa = N'' AND (SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'ALTERAR') = 0 OR SIS.fn_SIS_Item_Tem_Registro(@Item, @Tabela, @IdRegistro) = 0)
            SET @Recusa = N'Você não tem permissão para excluir este anexo.';
        IF @Recusa = N'' AND @Motivo = N''
            SET @Recusa = N'Informe o motivo da exclusão.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdAnexo AS ID_ANEXO;
            RETURN;
        END;

        SET @Usuario    = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';

        UPDATE a
           SET a.SITUACAO          = 'EXCLUIDO',
               a.DT_EXCLUSAO       = SYSDATETIME(),
               a.USUARIO_EXCLUSAO  = @Usuario,
               a.MOTIVO_EXCLUSAO   = @Motivo,
               a.DT_ALTERACAO      = SYSDATETIME(),
               a.USUARIO_ALTERACAO = @Usuario
        FROM SIS.Anexo a
        WHERE a.ID_ANEXO = @IdAnexo
          AND a.SITUACAO = 'ATIVO';
        SET @Linhas = @@ROWCOUNT;

        SELECT CAST(CASE WHEN @Linhas = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 1 THEN N'Anexo excluído.' ELSE N'O anexo já tinha sido excluído por outra pessoa.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdAnexo AS ID_ANEXO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(N'Não foi possível excluir o anexo. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdAnexo AS ID_ANEXO;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Anexo_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Anexo_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Registra um anexo. A API recebe o arquivo, grava em disco com
                nome gerado (GUID + extensão) em ANEXO_PASTA_RAIZ\ano\mês,
                calcula o SHA-256 e então chama esta procedure. Se a procedure
                recusar, a API apaga o arquivo que acabou de gravar.
                Confere:
                  - permissão ALTERAR na tela (@Item) e que a tela mantém a
                    tabela (TABELAS_DA_TELA);
                  - que o registro existe (pela chave primária da tabela);
                  - tipo ativo e extensão aceita pelo tipo;
                  - tamanho até ANEXO_TAMANHO_MAX_MB;
                  - nome do arquivo gerado (só letras, números, "-" e ".");
                  - o mesmo arquivo (hash) ainda não anexado ao registro.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_ANEXO.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (20/11/2026) - Etapa 03d: conferência do registro pelo SIS_Registro_Existe
                        (o SELECT dinâmico falhava com o login da API no servidor).
    v1.2 (25/11/2026) - Etapa 04d (P12): @DtValidade opcional (certidões, contratos).
    v1.3 (24/12/2026) - PF3: a tela só vale para o registro dela (contas a pagar ou
                        a receber; fn_SIS_Item_Tem_Registro).

  Homologação (LOCAL): ver sql/testes/SIS/02c_Homologacao_SIS.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Anexo_Gravar]
    @IdUsuario      INT,
    @Item           VARCHAR(40),
    @Tabela         NVARCHAR(256),
    @IdRegistro     BIGINT,
    @CodigoTipo     VARCHAR(30),
    @NomeOriginal   NVARCHAR(260),
    @NomeArquivo    VARCHAR(100),
    @PastaRelativa  VARCHAR(50),
    @TamanhoBytes   BIGINT,
    @HashSha256     VARBINARY(32),
    @Descricao      NVARCHAR(400) = NULL,
    @DtValidade     DATE          = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[SIS].[SIS_Anexo_Gravar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Validação';
    DECLARE @Recusa      NVARCHAR(400) = N'';
    DECLARE @Usuario     NVARCHAR(100);
    DECLARE @IdTipo      INT;
    DECLARE @Extensoes   VARCHAR(200);
    DECLARE @Extensao    VARCHAR(10);
    DECLARE @MaxMb       INT;
    DECLARE @Existe      BIT           = 0;
    DECLARE @IdAnexo     BIGINT;

    BEGIN TRY
        SET @Tabela        = LTRIM(RTRIM(ISNULL(@Tabela, N'')));
        SET @CodigoTipo    = UPPER(LTRIM(RTRIM(ISNULL(@CodigoTipo, ''))));
        SET @NomeOriginal  = LTRIM(RTRIM(ISNULL(@NomeOriginal, N'')));
        SET @NomeArquivo   = LTRIM(RTRIM(ISNULL(@NomeArquivo, '')));
        SET @PastaRelativa = LTRIM(RTRIM(ISNULL(@PastaRelativa, '')));
        SET @Extensao      = LOWER(CASE WHEN CHARINDEX('.', REVERSE(@NomeArquivo)) > 1
                                        THEN RIGHT(@NomeArquivo, CHARINDEX('.', REVERSE(@NomeArquivo)) - 1) ELSE '' END);
        SET @MaxMb         = SIS.fn_SIS_Parametro_Inteiro('ANEXO_TAMANHO_MAX_MB');
        IF @MaxMb < 1 SET @MaxMb = 1;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para anexar arquivos nesta tela.';
        IF @Recusa = N'' AND SIS.fn_SIS_Item_Tem_Registro(@Item, @Tabela, @IdRegistro) = 0
            SET @Recusa = N'Esta tela não aceita anexos desse tipo de registro.';

        SELECT @IdTipo = t.ID_ANEXO_TIPO, @Extensoes = t.EXTENSOES
        FROM SIS.Anexo_Tipo t
        WHERE t.CODIGO = @CodigoTipo AND t.ATIVO = 1;

        IF @Recusa = N'' AND @IdTipo IS NULL
            SET @Recusa = N'Escolha um tipo de anexo válido.';
        IF @Recusa = N'' AND (@Extensao = '' OR NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@Extensoes, ',') s WHERE LTRIM(RTRIM(s.value)) = @Extensao))
            SET @Recusa = N'Este tipo de anexo aceita só: ' + CONVERT(NVARCHAR(200), REPLACE(@Extensoes, ',', ', ')) + N'.';
        IF @Recusa = N'' AND (ISNULL(@TamanhoBytes, 0) <= 0 OR @TamanhoBytes > CAST(@MaxMb AS BIGINT) * 1048576)
            SET @Recusa = N'O arquivo precisa ter até ' + CONVERT(NVARCHAR(10), @MaxMb) + N' MB.';
        IF @Recusa = N'' AND (@NomeOriginal = N''
                              OR @NomeArquivo = ''
                              OR REPLACE(REPLACE(@NomeArquivo, '-', ''), '.', '') LIKE '%[^A-Za-z0-9]%' COLLATE Latin1_General_BIN2
                              OR REPLACE(@PastaRelativa, '\', '') LIKE '%[^0-9]%' COLLATE Latin1_General_BIN2
                              OR DATALENGTH(ISNULL(@HashSha256, 0x)) <> 32)
            SET @Recusa = N'Falha técnica no envio do arquivo (nome, pasta ou hash inválido).';

        IF @Recusa = N''
        BEGIN
            -- v1.1: conferência pelo SIS_Registro_Existe (SQL dinâmico com a permissão do dono:
            -- no servidor o login da API só executa procedures)
            SET @EtapaAtual = 'Registro de referência';
            EXEC SIS.SIS_Registro_Existe @Item = @Item, @Tabela = @Tabela, @Id = @IdRegistro, @Existe = @Existe OUTPUT;
            IF ISNULL(@Existe, 0) = 0
                SET @Recusa = N'Registro não encontrado.';
        END;

        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM SIS.Anexo a
                                     WHERE a.TABELA_REFERENCIA = @Tabela AND a.ID_REFERENCIA = @IdRegistro
                                       AND a.HASH_SHA256 = @HashSha256 AND a.SITUACAO = 'ATIVO')
            SET @Recusa = N'Este arquivo já está anexado a este registro.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_ANEXO;
            RETURN;
        END;

        SET @Usuario    = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';

        INSERT INTO SIS.Anexo (TABELA_REFERENCIA, ID_REFERENCIA, ID_ANEXO_TIPO, NOME_ORIGINAL, NOME_ARQUIVO, PASTA_RELATIVA,
                               EXTENSAO, TAMANHO_BYTES, HASH_SHA256, DESCRICAO, DT_VALIDADE, USUARIO_CRIACAO)
        VALUES (@Tabela, @IdRegistro, @IdTipo, @NomeOriginal, @NomeArquivo, @PastaRelativa,
                @Extensao, @TamanhoBytes, @HashSha256, LTRIM(RTRIM(ISNULL(@Descricao, N''))), @DtValidade, ISNULL(@Usuario, N''));
        SET @IdAnexo = CAST(SCOPE_IDENTITY() AS BIGINT);

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Arquivo anexado.' AS NVARCHAR(400)) AS MENSAGEM, @IdAnexo AS ID_ANEXO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(N'Não foi possível registrar o anexo. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_ANEXO;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Historico_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Historico_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/11/2026
  Descrição   : Aba Histórico padrão de todas as fichas (P20, etapa 04b2): o
                histórico do registro e das filhas que "vão junto"
                (SIS.Tabela_Config.TABELAS_FILHAS), inclusive as já apagadas
                (achadas pela foto da auditoria), mais recente primeiro.
                TRANSACAO agrupa o que foi gravado junto (uma operação).
                PRINCIPAL = 1 nas linhas do próprio registro.
                DESCRICAO: nas permissões (tabelas com ID_ITEM_ACAO), o nome
                da tela e da ação; nas outras, vazia.
                Permissão: VER na tela (@Item), que precisa mostrar @Tabela.
                Padrão "Listar": THROW 50001 com mensagem amigável.
  Changelog:
    v1.0 (23/11/2026) - Criação (etapa 04b2).
    v1.1 (24/12/2026) - PF3: a tela só vale para o registro dela (contas a pagar ou
                        a receber; fn_SIS_Item_Tem_Registro).
  Homologação (LOCAL):
    -- EXEC SIS.SIS_Historico_Listar @IdUsuario = 2, @Item = 'CAD_PESSOA', @Tabela = N'CAD.Pessoa', @IdRegistro = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Historico_Listar]
    @IdUsuario   INT,
    @Item        VARCHAR(40),
    @Tabela      NVARCHAR(256),
    @IdRegistro  BIGINT,
    @MaxLinhas   INT = NULL
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Historico_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Sql NVARCHAR(MAX) = N'';

    DROP TABLE IF EXISTS #Reg;

    BEGIN TRY
        SET @Tabela    = LTRIM(RTRIM(ISNULL(@Tabela, N'')));
        SET @MaxLinhas = ISNULL(@MaxLinhas, 1000);
        IF @MaxLinhas < 1 OR @MaxLinhas > 10000 SET @MaxLinhas = 1000;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver esta tela.', 1;
        IF SIS.fn_SIS_Item_Tem_Registro(@Item, @Tabela, @IdRegistro) = 0
            THROW 50001, N'Esta tela não mostra histórico desse tipo de registro.', 1;
        IF @IdRegistro IS NULL
            THROW 50001, N'Escolha o registro.', 1;

        SET @EtapaAtual = 'Registros';
        CREATE TABLE #Reg (TABELA NVARCHAR(256) COLLATE DATABASE_DEFAULT NOT NULL, ID_REGISTRO BIGINT NOT NULL, PRIMARY KEY (TABELA, ID_REGISTRO));
        INSERT INTO #Reg (TABELA, ID_REGISTRO) VALUES (@Tabela, @IdRegistro);

        -- filhas que vão junto: as que existem hoje e as que já existiram (foto da auditoria)
        SELECT @Sql = @Sql
                    + N'INSERT INTO #Reg (TABELA, ID_REGISTRO) SELECT DISTINCT N''' + REPLACE(f.TABELA, N'''', N'''''') + N''', CAST(f.'
                    + QUOTENAME(SIS.fn_SIS_Tabela_PK(f.TABELA)) + N' AS BIGINT) FROM ' + QUOTENAME(OBJECT_SCHEMA_NAME(OBJECT_ID(f.TABELA, N'U'))) + N'.'
                    + QUOTENAME(OBJECT_NAME(OBJECT_ID(f.TABELA, N'U'))) + N' f WITH (NOLOCK) WHERE f.' + QUOTENAME(f.COLUNA) + N' = @Id'
                    + N' AND NOT EXISTS (SELECT 1 FROM #Reg r WHERE r.TABELA = N''' + REPLACE(f.TABELA, N'''', N'''''') + N''' AND r.ID_REGISTRO = f.'
                    + QUOTENAME(SIS.fn_SIS_Tabela_PK(f.TABELA)) + N');' + NCHAR(13) + NCHAR(10)
                    + N'INSERT INTO #Reg (TABELA, ID_REGISTRO) SELECT DISTINCT a.TABELA, a.ID_REGISTRO FROM SIS.Auditoria a WITH (NOLOCK)'
                    + N' WHERE a.TABELA = N''' + REPLACE(f.TABELA, N'''', N'''''') + N''' AND a.OPERACAO IN (''I'', ''E'')'
                    + N' AND JSON_VALUE(COALESCE(a.VALOR_DEPOIS, a.VALOR_ANTES), N''$.' + REPLACE(f.COLUNA, N'''', N'''''') + N''') = CAST(@Id AS NVARCHAR(30))'
                    + N' AND NOT EXISTS (SELECT 1 FROM #Reg r WHERE r.TABELA = a.TABELA AND r.ID_REGISTRO = a.ID_REGISTRO);' + NCHAR(13) + NCHAR(10)
        FROM (SELECT LEFT(x.v, LEN(x.v) - CHARINDEX(N'.', REVERSE(x.v))) AS TABELA, RIGHT(x.v, CHARINDEX(N'.', REVERSE(x.v)) - 1) AS COLUNA
              FROM SIS.Tabela_Config c WITH (NOLOCK)
              CROSS APPLY (SELECT LTRIM(RTRIM(s.value)) AS v FROM STRING_SPLIT(c.TABELAS_FILHAS, N',') s) x
              WHERE c.TABELA = @Tabela AND c.ATIVO = 1 AND x.v LIKE N'%_._%._%') f
        WHERE OBJECT_ID(f.TABELA, N'U') IS NOT NULL AND COL_LENGTH(f.TABELA, f.COLUNA) IS NOT NULL AND SIS.fn_SIS_Tabela_PK(f.TABELA) <> N'';
        IF @Sql <> N'' EXEC sys.sp_executesql @Sql, N'@Id BIGINT', @Id = @IdRegistro;

        SET @EtapaAtual = 'Consulta';
        SELECT TOP (@MaxLinhas)
               a.ID_AUDITORIA,
               a.DT_OPERACAO,
               CAST(a.TABELA AS NVARCHAR(256)) AS TABELA,
               a.ID_REGISTRO,
               CAST(CASE WHEN a.TABELA = @Tabela AND a.ID_REGISTRO = @IdRegistro THEN 1 ELSE 0 END AS BIT) AS PRINCIPAL,
               a.OPERACAO,
               CAST(CASE a.OPERACAO WHEN 'I' THEN N'Inclusão' WHEN 'A' THEN N'Alteração' ELSE N'Exclusão' END AS NVARCHAR(20)) AS OPERACAO_NOME,
               a.CAMPO,
               ISNULL(CAST(a.VALOR_ANTES  AS NVARCHAR(4000)), N'') AS VALOR_ANTES,
               ISNULL(CAST(a.VALOR_DEPOIS AS NVARCHAR(4000)), N'') AS VALOR_DEPOIS,
               a.USUARIO,
               a.ESTACAO,
               a.ORIGEM,
               a.ID_LOTE,
               a.TRANSACAO,
               CAST(ISNULL(it.NOME + N' › ' + ac.NOME, N'') AS NVARCHAR(200)) AS DESCRICAO
        FROM SIS.Auditoria a WITH (NOLOCK)
        INNER JOIN #Reg r ON r.TABELA = a.TABELA AND r.ID_REGISTRO = a.ID_REGISTRO
        OUTER APPLY (SELECT TRY_CONVERT(INT, CASE WHEN ISNULL(a.CAMPO, N'') = N'' THEN JSON_VALUE(COALESCE(a.VALOR_DEPOIS, a.VALOR_ANTES), N'$.ID_ITEM_ACAO') END) AS ID_ITEM_ACAO) j
        LEFT JOIN SIS.Item_Acao ia WITH (NOLOCK) ON ia.ID_ITEM_ACAO = j.ID_ITEM_ACAO
        LEFT JOIN SIS.Item      it WITH (NOLOCK) ON it.ID_ITEM = ia.ID_ITEM
        LEFT JOIN SIS.Acao      ac WITH (NOLOCK) ON ac.ID_ACAO = ia.ID_ACAO
        ORDER BY a.ID_AUDITORIA DESC;

        DROP TABLE IF EXISTS #Reg;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1 DROP TABLE IF EXISTS #Reg;
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar o histórico. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Historico_Desfazer_Previa.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Historico_Desfazer_Previa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Prévia do desfazer pelo histórico (P20), sem gravar nada: o
                que vai mudar, campo a campo (como está agora e como vai
                ficar), o que vai para a lixeira e o que impede (CONFLITO,
                BLOQUEADO). Usada pela aba Histórico das fichas e pela tela de
                Auditoria antes de confirmar. Modos e regras: ver
                SIS_Historico_Desfazer_Montar.
                Permissão: DESFAZER na tela (@Item); no modo REGISTRO a tela
                precisa mostrar a tabela; no modo LOTE, a tela é
                SIS_AUDITORIA.
                Devolve as linhas do plano, com TELA_NOME e as colunas
                PODE_DESFAZER (1 = tudo certo) e RESUMO iguais em todas.
  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04b).
    v1.1 (24/12/2026) - PF3: a tela só vale para o registro dela (contas a pagar ou
                        a receber; fn_SIS_Item_Tem_Registro).
  Homologação (LOCAL):
    -- EXEC SIS.SIS_Historico_Desfazer_Previa @IdUsuario = 2, @Item = 'CAD_PESSOA', @Modo = 'REGISTRO', @Tabela = N'CAD.Pessoa', @IdRegistro = 1, @IdAuditoria = 10;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Historico_Desfazer_Previa]
    @IdUsuario    INT,
    @Item         VARCHAR(40),
    @Modo         VARCHAR(10),
    @Tabela       NVARCHAR(256) = NULL,
    @IdRegistro   BIGINT        = NULL,
    @IdAuditoria  BIGINT        = NULL,
    @DataHora     DATETIME2(0)  = NULL,
    @IdLote       BIGINT        = NULL
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Historico_Desfazer_Previa]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Pode BIT, @Resumo NVARCHAR(400), @Muda INT, @Impede INT;

    DROP TABLE IF EXISTS #Desfazer_Plano;

    BEGIN TRY
        SET @Modo   = UPPER(LTRIM(RTRIM(ISNULL(@Modo, ''))));
        SET @Tabela = LTRIM(RTRIM(ISNULL(@Tabela, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'DESFAZER') = 0
            THROW 50001, N'Você não tem permissão para desfazer nesta tela.', 1;
        IF @Modo NOT IN ('REGISTRO', 'OPERACAO', 'LOTE')
            THROW 50001, N'Modo de desfazer inválido.', 1;
        IF @Modo = 'REGISTRO' AND (SIS.fn_SIS_Item_Tem_Registro(@Item, @Tabela, @IdRegistro) = 0 OR @IdRegistro IS NULL OR (@IdAuditoria IS NULL AND @DataHora IS NULL))
            THROW 50001, N'Escolha o registro e o ponto do histórico para onde voltar.', 1;
        IF @Modo = 'OPERACAO' AND @IdAuditoria IS NULL
            THROW 50001, N'Escolha a operação a desfazer.', 1;
        IF @Modo = 'LOTE' AND (@Item <> 'SIS_AUDITORIA' OR @IdLote IS NULL)
            THROW 50001, N'Escolha o lote a desfazer (tela de Auditoria).', 1;

        SET @EtapaAtual = 'Montagem';
        CREATE TABLE #Desfazer_Plano
        (
            ORDEM             INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
            TABELA            NVARCHAR(256) COLLATE DATABASE_DEFAULT NOT NULL,
            ID_REGISTRO       BIGINT        NOT NULL,
            DESCRICAO         NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
            CAMPO             NVARCHAR(128) COLLATE DATABASE_DEFAULT NOT NULL,
            VALOR_ATUAL       NVARCHAR(MAX) COLLATE DATABASE_DEFAULT NULL,
            VALOR_NOVO        NVARCHAR(MAX) COLLATE DATABASE_DEFAULT NULL,
            ACAO              VARCHAR(10)   COLLATE DATABASE_DEFAULT NOT NULL,
            SITUACAO          VARCHAR(10)   COLLATE DATABASE_DEFAULT NOT NULL,
            MENSAGEM          NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
            ULTIMA_AUDITORIA  BIGINT        NULL
        );

        EXEC SIS.SIS_Historico_Desfazer_Montar @Modo = @Modo, @Tabela = @Tabela, @IdRegistro = @IdRegistro,
             @IdAuditoria = @IdAuditoria, @DataHora = @DataHora, @IdLote = @IdLote;

        SELECT @Muda = COUNT(*) FROM #Desfazer_Plano WHERE ACAO IN ('ALTERAR', 'LIXEIRA', 'APAGAR', 'REINSERIR');
        SELECT @Impede = COUNT(*) FROM #Desfazer_Plano WHERE SITUACAO IN ('CONFLITO', 'BLOQUEADO');
        SET @Pode = CASE WHEN @Muda > 0 AND @Impede = 0 THEN 1 ELSE 0 END;
        SET @Resumo = CASE WHEN @Impede > 0 THEN CAST(@Impede AS NVARCHAR(10)) + N' ponto(s) impedem desfazer: veja as linhas em vermelho.'
                           WHEN @Muda = 0 THEN N'Nada a desfazer: já está tudo como estava.'
                           ELSE CAST(@Muda AS NVARCHAR(10)) + N' mudança(s) a fazer. Confira e informe o motivo.' END;

        SELECT p.ORDEM,
               p.TABELA,
               ISNULL(i.NOME, p.TABELA) AS TELA_NOME,
               p.ID_REGISTRO,
               ISNULL(p.DESCRICAO, N'') AS DESCRICAO,
               p.CAMPO,
               ISNULL(CAST(p.VALOR_ATUAL AS NVARCHAR(4000)), N'') AS VALOR_ATUAL,
               ISNULL(CAST(p.VALOR_NOVO  AS NVARCHAR(4000)), N'') AS VALOR_NOVO,
               p.ACAO,
               p.SITUACAO,
               ISNULL(p.MENSAGEM, N'') AS MENSAGEM,
               p.ULTIMA_AUDITORIA,
               @Pode AS PODE_DESFAZER,
               @Resumo AS RESUMO
        FROM #Desfazer_Plano p
        LEFT JOIN SIS.Item i ON i.CODIGO = SIS.fn_SIS_Item_Da_Tabela(p.TABELA)
        ORDER BY CASE p.SITUACAO WHEN 'BLOQUEADO' THEN 0 WHEN 'CONFLITO' THEN 1 ELSE 2 END, p.TABELA, p.ID_REGISTRO, p.ORDEM;

        DROP TABLE IF EXISTS #Desfazer_Plano;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1 DROP TABLE IF EXISTS #Desfazer_Plano;
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível montar a prévia. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Historico_Desfazer.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Historico_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Desfaz pelo histórico (P20), depois da prévia
                (SIS_Historico_Desfazer_Previa): voltar um registro a um ponto
                do histórico (REGISTRO), desfazer uma operação (OPERACAO) ou
                um lote inteiro (LOTE, tela de Auditoria).
                Tudo-ou-nada: se houver qualquer CONFLITO ou BLOQUEADO, não
                faz nada. Grava como alteração nova (a auditoria registra
                tudo, com a origem "desfazer"), as inclusões desfeitas vão para
                a lixeira, são desativadas ou retiradas (tabelas de ligação),
                as exclusões de tabelas de ligação voltam com a foto da
                auditoria (código novo), e o pedido fica em SIS.Desfazer
                com o motivo (obrigatório).
                Permissão: DESFAZER na tela (@Item) e, para cada tipo de
                registro que vai mudar, DESFAZER numa tela que o mostra.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_DESFAZER, QTD_REGISTROS,
                QTD_CAMPOS, QTD_LIXEIRA.
  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04b).
    v1.1 (24/12/2026) - PF3: a tela só vale para o registro dela (contas a pagar ou
                        a receber; fn_SIS_Item_Tem_Registro).
  Homologação (LOCAL):
    -- EXEC SIS.SIS_Historico_Desfazer @IdUsuario = 2, @Item = 'CAD_PESSOA', @Modo = 'OPERACAO', @IdAuditoria = 10, @Motivo = N'alterado por engano';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Historico_Desfazer]
    @IdUsuario    INT,
    @Item         VARCHAR(40),
    @Modo         VARCHAR(10),
    @Tabela       NVARCHAR(256) = NULL,
    @IdRegistro   BIGINT        = NULL,
    @IdAuditoria  BIGINT        = NULL,
    @DataHora     DATETIME2(0)  = NULL,
    @IdLote       BIGINT        = NULL,
    @Motivo       NVARCHAR(400) = NULL
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Historico_Desfazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @TranCountEntrada INT = @@TRANCOUNT;
    DECLARE @Recusa NVARCHAR(400) = N'', @Usuario NVARCHAR(100), @OrigemAntes NVARCHAR(256), @OrigemNova NVARCHAR(256);
    DECLARE @Muda INT, @Impede INT, @QtdReg INT, @QtdCampos INT, @QtdLixeira INT, @IdDesfazer BIGINT, @Transacao BIGINT;
    DECLARE @Alt TABLE (ORDEM INT IDENTITY(1,1), TABELA NVARCHAR(256), CAMPO NVARCHAR(128), QTD INT);
    DECLARE @Lix TABLE (ORDEM INT IDENTITY(1,1), TABELA NVARCHAR(256), ID_REGISTRO BIGINT);
    DECLARE @Apg TABLE (ORDEM INT IDENTITY(1,1), TABELA NVARCHAR(256), QTD INT);
    DECLARE @Rei TABLE (ORDEM INT IDENTITY(1,1), TABELA NVARCHAR(256), FOTO NVARCHAR(MAX));
    DECLARE @Foto NVARCHAR(MAX), @Cols NVARCHAR(MAX), @With NVARCHAR(MAX);
    DECLARE @i INT, @Total INT, @T NVARCHAR(256), @C NVARCHAR(128), @Qtd INT, @Feitos INT, @Id BIGINT;
    DECLARE @ObjId INT, @Pk NVARCHAR(128), @Nome NVARCHAR(300), @Tipo NVARCHAR(128), @EData BIT, @Expr NVARCHAR(400), @Sql NVARCHAR(MAX), @IdLixeira BIGINT, @Msg NVARCHAR(400);
    DECLARE @TelaSemPermissao NVARCHAR(256);

    DROP TABLE IF EXISTS #Desfazer_Plano;

    BEGIN TRY
        SET @Modo   = UPPER(LTRIM(RTRIM(ISNULL(@Modo, ''))));
        SET @Tabela = LTRIM(RTRIM(ISNULL(@Tabela, N'')));
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'DESFAZER') = 0
            SET @Recusa = N'Você não tem permissão para desfazer nesta tela.';
        ELSE IF @Modo NOT IN ('REGISTRO', 'OPERACAO', 'LOTE')
            SET @Recusa = N'Modo de desfazer inválido.';
        ELSE IF @Modo = 'REGISTRO' AND (SIS.fn_SIS_Item_Tem_Registro(@Item, @Tabela, @IdRegistro) = 0 OR @IdRegistro IS NULL OR (@IdAuditoria IS NULL AND @DataHora IS NULL))
            SET @Recusa = N'Escolha o registro e o ponto do histórico para onde voltar.';
        ELSE IF @Modo = 'OPERACAO' AND @IdAuditoria IS NULL
            SET @Recusa = N'Escolha a operação a desfazer.';
        ELSE IF @Modo = 'LOTE' AND (@Item <> 'SIS_AUDITORIA' OR @IdLote IS NULL)
            SET @Recusa = N'Escolha o lote a desfazer (tela de Auditoria).';
        ELSE IF LEN(@Motivo) < 3
            SET @Recusa = N'Informe o motivo do desfazer.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_DESFAZER, 0 AS QTD_REGISTROS, 0 AS QTD_CAMPOS, 0 AS QTD_LIXEIRA;
            RETURN;
        END;

        SET @EtapaAtual = 'Montagem';
        CREATE TABLE #Desfazer_Plano
        (
            ORDEM             INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
            TABELA            NVARCHAR(256) COLLATE DATABASE_DEFAULT NOT NULL,
            ID_REGISTRO       BIGINT        NOT NULL,
            DESCRICAO         NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
            CAMPO             NVARCHAR(128) COLLATE DATABASE_DEFAULT NOT NULL,
            VALOR_ATUAL       NVARCHAR(MAX) COLLATE DATABASE_DEFAULT NULL,
            VALOR_NOVO        NVARCHAR(MAX) COLLATE DATABASE_DEFAULT NULL,
            ACAO              VARCHAR(10)   COLLATE DATABASE_DEFAULT NOT NULL,
            SITUACAO          VARCHAR(10)   COLLATE DATABASE_DEFAULT NOT NULL,
            MENSAGEM          NVARCHAR(400) COLLATE DATABASE_DEFAULT NULL,
            ULTIMA_AUDITORIA  BIGINT        NULL
        );

        EXEC SIS.SIS_Historico_Desfazer_Montar @Modo = @Modo, @Tabela = @Tabela, @IdRegistro = @IdRegistro,
             @IdAuditoria = @IdAuditoria, @DataHora = @DataHora, @IdLote = @IdLote;

        SELECT @Muda = COUNT(*) FROM #Desfazer_Plano WHERE ACAO IN ('ALTERAR', 'LIXEIRA', 'APAGAR', 'REINSERIR');
        SELECT @Impede = COUNT(*) FROM #Desfazer_Plano WHERE SITUACAO IN ('CONFLITO', 'BLOQUEADO');

        IF @Impede > 0
            SET @Recusa = LEFT(N'Nada foi desfeito: ' + CAST(@Impede AS NVARCHAR(10)) + N' ponto(s) impedem. '
                        + ISNULL((SELECT TOP 1 p.MENSAGEM FROM #Desfazer_Plano p WHERE p.SITUACAO IN ('CONFLITO', 'BLOQUEADO')
                                  ORDER BY CASE p.SITUACAO WHEN 'BLOQUEADO' THEN 0 ELSE 1 END, p.ORDEM), N''), 400);
        ELSE IF @Muda = 0
            SET @Recusa = N'Nada a desfazer: já está tudo como estava.';

        -- Permissão para cada tipo de registro que vai mudar
        IF @Recusa = N''
        BEGIN
            SELECT TOP 1 @TelaSemPermissao = p.TABELA
            FROM (SELECT DISTINCT TABELA FROM #Desfazer_Plano WHERE ACAO IN ('ALTERAR', 'LIXEIRA', 'APAGAR', 'REINSERIR')) p
            WHERE NOT EXISTS (SELECT 1 FROM SIS.Item it
                              CROSS APPLY STRING_SPLIT(it.TABELAS_DA_TELA, ',') s
                              WHERE LTRIM(RTRIM(s.value)) = p.TABELA AND it.TIPO = 'TELA'
                                AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, it.CODIGO, 'DESFAZER') = 1)
            ORDER BY p.TABELA;
            IF @TelaSemPermissao IS NOT NULL
                SET @Recusa = LEFT(N'Você não tem permissão para desfazer em ' + ISNULL((SELECT i.NOME FROM SIS.Item i WHERE i.CODIGO = SIS.fn_SIS_Item_Da_Tabela(@TelaSemPermissao)), @TelaSemPermissao) + N'.', 400);
        END;

        IF @Recusa <> N''
        BEGIN
            DROP TABLE IF EXISTS #Desfazer_Plano;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_DESFAZER, 0 AS QTD_REGISTROS, 0 AS QTD_CAMPOS, 0 AS QTD_LIXEIRA;
            RETURN;
        END;

        INSERT INTO @Alt (TABELA, CAMPO, QTD)
        SELECT p.TABELA, p.CAMPO, COUNT(*) FROM #Desfazer_Plano p WHERE p.ACAO = 'ALTERAR' GROUP BY p.TABELA, p.CAMPO ORDER BY p.TABELA, p.CAMPO;
        INSERT INTO @Lix (TABELA, ID_REGISTRO)
        SELECT p.TABELA, p.ID_REGISTRO FROM #Desfazer_Plano p WHERE p.ACAO = 'LIXEIRA' ORDER BY p.ORDEM DESC;
        INSERT INTO @Apg (TABELA, QTD)
        SELECT p.TABELA, COUNT(*) FROM #Desfazer_Plano p WHERE p.ACAO = 'APAGAR' GROUP BY p.TABELA ORDER BY p.TABELA;
        INSERT INTO @Rei (TABELA, FOTO)
        SELECT p.TABELA, p.VALOR_NOVO FROM #Desfazer_Plano p WHERE p.ACAO = 'REINSERIR' ORDER BY p.ORDEM;

        SELECT @QtdReg = COUNT(*) FROM (SELECT DISTINCT TABELA, ID_REGISTRO FROM #Desfazer_Plano WHERE ACAO IN ('ALTERAR', 'LIXEIRA', 'APAGAR', 'REINSERIR')) x;
        SELECT @QtdCampos = COUNT(*) FROM #Desfazer_Plano WHERE ACAO = 'ALTERAR';
        SELECT @QtdLixeira = COUNT(*) FROM @Lix;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @OrigemAntes = ISNULL(CONVERT(NVARCHAR(256), SESSION_CONTEXT(N'ORIGEM')), N'');
        SET @OrigemNova = LEFT(CASE WHEN @OrigemAntes = N'' THEN N'' ELSE @OrigemAntes + N' › ' END + N'desfazer', 256);

        SET @EtapaAtual = 'Gravação';
        IF @TranCountEntrada = 0 BEGIN TRANSACTION;

            EXEC sys.sp_set_session_context @key = N'ORIGEM', @value = @OrigemNova;
            SET @Transacao = CURRENT_TRANSACTION_ID();

            -- Inclusões de tabelas de ligação: retiradas
            SELECT @i = 1, @Total = COUNT(*) FROM @Apg;
            WHILE @i <= @Total
            BEGIN
                SELECT @T = a.TABELA, @Qtd = a.QTD FROM @Apg a WHERE a.ORDEM = @i;
                SET @ObjId = OBJECT_ID(@T, N'U');
                SET @Pk = SIS.fn_SIS_Tabela_PK(@T);
                SET @Sql = N'DELETE t FROM ' + QUOTENAME(OBJECT_SCHEMA_NAME(@ObjId)) + N'.' + QUOTENAME(OBJECT_NAME(@ObjId)) + N' t'
                         + N' INNER JOIN #Desfazer_Plano p ON p.ID_REGISTRO = t.' + QUOTENAME(@Pk) + N' WHERE p.TABELA = @T AND p.ACAO = ''APAGAR''; SET @n = @@ROWCOUNT;';
                SET @Feitos = 0;
                EXEC sys.sp_executesql @Sql, N'@T NVARCHAR(256), @n INT OUTPUT', @T = @T, @n = @Feitos OUTPUT;
                IF ISNULL(@Feitos, 0) <> @Qtd
                    THROW 50003, N'Nada foi desfeito: alguém mudou estes registros enquanto a prévia estava aberta. Abra a prévia de novo.', 1;
                SET @i = @i + 1;
            END;

            -- Campos: um UPDATE por tabela e campo, só onde o valor de hoje ainda é o da prévia
            SELECT @i = 1, @Total = COUNT(*) FROM @Alt;
            WHILE @i <= @Total
            BEGIN
                SELECT @T = a.TABELA, @C = a.CAMPO, @Qtd = a.QTD FROM @Alt a WHERE a.ORDEM = @i;
                SET @ObjId = OBJECT_ID(@T, N'U');
                SET @Pk = SIS.fn_SIS_Tabela_PK(@T);
                SET @Nome = QUOTENAME(OBJECT_SCHEMA_NAME(@ObjId)) + N'.' + QUOTENAME(OBJECT_NAME(@ObjId));
                SET @Tipo = SIS.fn_SIS_Coluna_Tipo(@T, @C);
                SET @EData = CASE WHEN @Tipo LIKE N'DATE%' OR @Tipo LIKE N'TIME%' OR @Tipo LIKE N'SMALLDATETIME%' THEN 1 ELSE 0 END;
                SET @Expr = CASE WHEN @EData = 1 THEN N'CONVERT(NVARCHAR(MAX), t.' + QUOTENAME(@C) + N', 121)' ELSE N'CONVERT(NVARCHAR(MAX), t.' + QUOTENAME(@C) + N')' END;

                SET @Sql = N'UPDATE t SET t.' + QUOTENAME(@C) + N' = CONVERT(' + @Tipo + N', p.VALOR_NOVO' + CASE WHEN @EData = 1 THEN N', 121' ELSE N'' END + N')'
                         + CASE WHEN COL_LENGTH(@T, N'DT_ALTERACAO') IS NOT NULL AND COL_LENGTH(@T, N'USUARIO_ALTERACAO') IS NOT NULL AND @C NOT IN (N'DT_ALTERACAO', N'USUARIO_ALTERACAO')
                                THEN N', t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario' ELSE N'' END
                         + N' FROM ' + @Nome + N' t INNER JOIN #Desfazer_Plano p ON p.ID_REGISTRO = t.' + QUOTENAME(@Pk)
                         + N' WHERE p.TABELA = @T AND p.CAMPO = @C AND p.ACAO = ''ALTERAR'''
                         + N' AND ((' + @Expr + N' IS NULL AND p.VALOR_ATUAL IS NULL) OR (' + @Expr + N' COLLATE Latin1_General_BIN2 = p.VALOR_ATUAL COLLATE Latin1_General_BIN2));'
                         + N' SET @n = @@ROWCOUNT;';
                SET @Feitos = 0;
                EXEC sys.sp_executesql @Sql, N'@T NVARCHAR(256), @C NVARCHAR(128), @Usuario NVARCHAR(100), @n INT OUTPUT', @T = @T, @C = @C, @Usuario = @Usuario, @n = @Feitos OUTPUT;
                IF ISNULL(@Feitos, 0) <> @Qtd
                    THROW 50003, N'Nada foi desfeito: alguém mudou estes registros enquanto a prévia estava aberta. Abra a prévia de novo.', 1;
                SET @i = @i + 1;
            END;

            -- Exclusões de tabelas de ligação: voltam com a foto da auditoria (código novo)
            SELECT @i = 1, @Total = COUNT(*) FROM @Rei;
            WHILE @i <= @Total
            BEGIN
                SELECT @T = r.TABELA, @Foto = r.FOTO FROM @Rei r WHERE r.ORDEM = @i;
                SET @ObjId = OBJECT_ID(@T, N'U');
                SELECT @Cols = STRING_AGG(CONVERT(NVARCHAR(MAX), QUOTENAME(c.name)), N', ') WITHIN GROUP (ORDER BY c.column_id),
                       @With = STRING_AGG(CONVERT(NVARCHAR(MAX), QUOTENAME(c.name) + N' ' + SIS.fn_SIS_Coluna_Tipo(@T, c.name) + N' ''$.' + REPLACE(c.name, N'''', N'''''') + N''''), N', ')
                                 WITHIN GROUP (ORDER BY c.column_id)
                FROM sys.columns c
                INNER JOIN sys.types ty ON ty.system_type_id = c.system_type_id AND ty.user_type_id = c.system_type_id
                WHERE c.object_id = @ObjId AND c.is_identity = 0 AND c.is_computed = 0
                  AND c.name NOT IN (N'DT_CRIACAO', N'USUARIO_CRIACAO', N'DT_ALTERACAO', N'USUARIO_ALTERACAO')
                  AND ty.name NOT IN ('varbinary', 'binary', 'image', 'timestamp', 'text', 'ntext', 'geography', 'geometry');
                SET @Sql = N'INSERT INTO ' + QUOTENAME(OBJECT_SCHEMA_NAME(@ObjId)) + N'.' + QUOTENAME(OBJECT_NAME(@ObjId)) + N' (' + @Cols + N')'
                         + N' SELECT ' + @Cols + N' FROM OPENJSON(@Foto) WITH (' + @With + N');';
                BEGIN TRY
                    EXEC sys.sp_executesql @Sql, N'@Foto NVARCHAR(MAX)', @Foto = @Foto;
                END TRY
                BEGIN CATCH
                    IF ERROR_NUMBER() IN (2601, 2627)
                        THROW 50003, N'Nada foi desfeito: um registro apagado não pode voltar porque já existe outro igual.', 1;
                    THROW;
                END CATCH;
                SET @i = @i + 1;
            END;

            -- Inclusões desfeitas: para a lixeira (das filhas para o principal)
            SELECT @i = 1, @Total = COUNT(*) FROM @Lix;
            WHILE @i <= @Total
            BEGIN
                SELECT @T = l.TABELA, @Id = l.ID_REGISTRO FROM @Lix l WHERE l.ORDEM = @i;
                SET @Msg = N'';
                EXEC SIS.SIS_Lixeira_Marcar @IdUsuario = @IdUsuario, @Tabela = @T, @IdRegistro = @Id, @Item = NULL,
                     @Motivo = @Motivo, @IdLixeira = @IdLixeira OUTPUT, @Mensagem = @Msg OUTPUT;
                IF ISNULL(@Msg, N'') <> N''
                BEGIN
                    SET @Msg = LEFT(N'Nada foi desfeito: um registro incluído não pôde ir para a lixeira. ' + @Msg, 400);
                    THROW 50003, @Msg, 1;
                END;
                SET @i = @i + 1;
            END;

            INSERT INTO SIS.Desfazer (TIPO, ITEM_CODIGO, TABELA, ID_REGISTRO, ID_AUDITORIA, DT_ALVO, TRANSACAO_ALVO, ID_LOTE_ALVO, MOTIVO,
                                      QTD_REGISTROS, QTD_CAMPOS, QTD_LIXEIRA, TRANSACAO, ID_USUARIO, USUARIO)
            VALUES (@Modo, ISNULL(@Item, ''), @Tabela, @IdRegistro, @IdAuditoria, @DataHora,
                    CASE WHEN @Modo = 'OPERACAO' THEN (SELECT a.TRANSACAO FROM SIS.Auditoria a WHERE a.ID_AUDITORIA = @IdAuditoria) END,
                    @IdLote, @Motivo, ISNULL(@QtdReg, 0), ISNULL(@QtdCampos, 0), ISNULL(@QtdLixeira, 0), @Transacao, @IdUsuario, ISNULL(@Usuario, N''));
            SET @IdDesfazer = SCOPE_IDENTITY();

            EXEC sys.sp_set_session_context @key = N'ORIGEM', @value = @OrigemAntes;
        IF @TranCountEntrada = 0 COMMIT TRANSACTION;

        DROP TABLE IF EXISTS #Desfazer_Plano;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Desfeito: ' + CAST(ISNULL(@QtdCampos, 0) AS NVARCHAR(10)) + N' campo(s) em ' + CAST(ISNULL(@QtdReg, 0) AS NVARCHAR(10)) + N' registro(s)'
                    + CASE WHEN @QtdLixeira > 0 THEN N'; ' + CAST(@QtdLixeira AS NVARCHAR(10)) + N' registro(s) incluído(s) foram para a lixeira' ELSE N'' END
                    + CASE WHEN (SELECT ISNULL(SUM(a.QTD), 0) FROM @Apg a) > 0 THEN N'; ' + CAST((SELECT SUM(a.QTD) FROM @Apg a) AS NVARCHAR(10)) + N' retirado(s)' ELSE N'' END
                    + CASE WHEN (SELECT COUNT(*) FROM @Rei) > 0 THEN N'; ' + CAST((SELECT COUNT(*) FROM @Rei) AS NVARCHAR(10)) + N' devolvido(s)' ELSE N'' END
                    + N'. Tudo ficou no histórico.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdDesfazer AS ID_DESFAZER, ISNULL(@QtdReg, 0) AS QTD_REGISTROS, ISNULL(@QtdCampos, 0) AS QTD_CAMPOS, ISNULL(@QtdLixeira, 0) AS QTD_LIXEIRA;
    END TRY
    BEGIN CATCH
        IF @TranCountEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
        BEGIN
            EXEC sys.sp_set_session_context @key = N'ORIGEM', @value = @OrigemAntes;
            DROP TABLE IF EXISTS #Desfazer_Plano;
            IF ERROR_NUMBER() <> 50003
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(CASE WHEN ERROR_NUMBER() = 50003 THEN ERROR_MESSAGE() ELSE N'Não foi possível desfazer. Nada foi alterado; o erro foi registrado para análise.' END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_DESFAZER, 0 AS QTD_REGISTROS, 0 AS QTD_CAMPOS, 0 AS QTD_LIXEIRA;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Lixeira_Excluir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Lixeira_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Botão Excluir das telas (P20): manda o registro para a
                lixeira, de onde pode ser recuperado até o fim do prazo
                (LIXEIRA_DIAS_GUARDA ou o prazo próprio da tela). Só exclui o
                que nada usa; senão recusa e sugere Desativar.
                Permissão: EXCLUIR na tela (@Item), e a tela precisa mostrar
                a tabela (SIS.Item.TABELAS_DA_TELA).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_LIXEIRA, DT_APAGAR.
  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04b).
    v1.1 (23/12/2026) - B5c2 (regra 7, decisão do Celso): lançamento com boleto
                        feito no site do Sicredi vai para a lixeira normalmente,
                        mas a MENSAGEM avisa e o aviso fica registrado
                        (BOLETO_SITE_EXCLUIDO).
    v1.2 (24/12/2026) - PF3: a tela só vale para o registro dela (contas a pagar ou
                        a receber; fn_SIS_Item_Tem_Registro).
  Homologação (LOCAL):
    -- EXEC SIS.SIS_Lixeira_Excluir @IdUsuario = 2, @Item = 'CAD_PESSOA', @Tabela = N'CAD.Pessoa', @IdRegistro = 1, @Motivo = N'cadastro em dobro';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Lixeira_Excluir]
    @IdUsuario   INT,
    @Item        VARCHAR(40),
    @Tabela      NVARCHAR(256),
    @IdRegistro  BIGINT,
    @Motivo      NVARCHAR(400) = NULL
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Lixeira_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @TranCountEntrada INT = @@TRANCOUNT;
    DECLARE @Recusa NVARCHAR(400) = N'', @IdLixeira BIGINT, @DtApagar DATE, @AvisoSite NVARCHAR(400) = N'';

    BEGIN TRY
        SET @Tabela = LTRIM(RTRIM(ISNULL(@Tabela, N'')));
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'EXCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para excluir nesta tela.';
        ELSE IF SIS.fn_SIS_Item_Tem_Registro(@Item, @Tabela, @IdRegistro) = 0
            SET @Recusa = N'Esta tela não exclui esse tipo de registro.';
        ELSE IF @IdRegistro IS NULL
            SET @Recusa = N'Escolha o registro a excluir.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_LIXEIRA, CAST(NULL AS DATE) AS DT_APAGAR;
            RETURN;
        END;

        SET @EtapaAtual = 'Lixeira';
        IF @TranCountEntrada = 0 BEGIN TRANSACTION;
            EXEC SIS.SIS_Lixeira_Marcar @IdUsuario = @IdUsuario, @Tabela = @Tabela, @IdRegistro = @IdRegistro, @Item = @Item,
                 @Motivo = @Motivo, @IdLixeira = @IdLixeira OUTPUT, @Mensagem = @Recusa OUTPUT;
            IF ISNULL(@Recusa, N'') = N'' AND @Tabela = N'FIN.Lancamento'
                SELECT @AvisoSite = s.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos_Site(@IdRegistro) s;
            IF @AvisoSite <> N''
                INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
                VALUES (N'FIN.Lancamento', @IdRegistro, 'BOLETO_SITE_EXCLUIDO', 'AVISO', @AvisoSite, @Motivo, @IdUsuario, ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema'));
        IF @TranCountEntrada = 0 COMMIT TRANSACTION;

        IF ISNULL(@Recusa, N'') <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_LIXEIRA, CAST(NULL AS DATE) AS DT_APAGAR;
            RETURN;
        END;

        SELECT @DtApagar = l.DT_APAGAR FROM SIS.Lixeira l WHERE l.ID_LIXEIRA = @IdLixeira;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Registro enviado para a lixeira. Pode ser recuperado até ' + ISNULL(SIS.fn_SIS_Formatar_Data(@DtApagar), N'') + N' (Sistema › Lixeira).' + CASE WHEN @AvisoSite <> N'' THEN N' Atenção: ' + @AvisoSite ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdLixeira AS ID_LIXEIRA, @DtApagar AS DT_APAGAR;
    END TRY
    BEGIN CATCH
        IF @TranCountEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível excluir o registro. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_LIXEIRA, CAST(NULL AS DATE) AS DT_APAGAR;
    END CATCH;
END;
GO

PRINT N'Pacote pf3 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
