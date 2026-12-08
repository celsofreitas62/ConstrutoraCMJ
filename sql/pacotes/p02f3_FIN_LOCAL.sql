/*******************************************************************************
  Pacote      : P02f3 - respostas da Renata: CAD.Empresa v1.4 (LIVRO_CONTABIL) com Gravar e Obter, CAD_Indice_Gravar (casas do indice pela tela), fn_FIN_Livro_Aberturas v1.1, fn_FIN_Livro_Linhas v1.1 (contrapartida e suprimento automaticos), FIN_Livro_Caixa_Listar v1.1 (HISTORICO_PADRAO), Carga_CAD_Indice v1.1, Carga_FIN_Parametro v2.6; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 08/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes anteriores ja rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : testes das telas (indices e livro caixa).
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
-- Arquivo: sql/objetos/CAD/CAD.Empresa.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[Empresa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Empresas do grupo (Construtora, SPEs, Holding), cadastro livre do
                administrador (decisão do Celso, 16/11/2026). O CNPJ da licença só
                registra o software; documentos de uma empresa/obra usam a razão social
                e o CNPJ daqui. CNPJ: só dígitos/letras (aceita o alfanumérico), único
                quando preenchido (a migração pode trazer empresa sem CNPJ).
                ID_CONTA_BANCARIA_PADRAO: FK para BANCO.Conta criada em
                CAD.FK_Conta_Padrao.sql (a conta é criada depois desta tabela).
                Logomarca: anexo do tipo LOGOMARCA (SIS.Anexo).
                CNPJ_COMPRAS: segundo CNPJ, opcional, para notas de compra e DDA
                (ex.: SPE no RET, em que a Receita cria um CNPJ só para isso;
                decisão da CMJ, 17/11/2026). Cobrança e relatórios usam o CNPJ.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 03a).
    v1.1 (17/11/2026) - CNPJ_COMPRAS (CNPJ para notas de compra e DDA), etapa 03c2.
    v1.2 (22/11/2026) - Etapa 04b (P20): DT_EXCLUSAO e USUARIO_EXCLUSAO
                        (lixeira: preenchidas = registro na lixeira).
    v1.4 (08/12/2026) - P02f3e: LIVRO_CONTABIL (a empresa vai para a contabilidade e
                        controla saldo contábil: entra no livro caixa contábil; padrão 1).
    v1.3 (25/11/2026) - Etapa 04e (P11): RODAPE_EMAIL, texto livre com os
                        contatos da empresa para o rodapé dos e-mails.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[CAD].[Empresa]', N'U') IS NULL
BEGIN
    CREATE TABLE [CAD].[Empresa]
    (
        ID_EMPRESA                 INT            IDENTITY(1,1) NOT NULL,
        RAZAO_SOCIAL               NVARCHAR(150)  NOT NULL,
        NOME_FANTASIA              NVARCHAR(100)  NOT NULL CONSTRAINT DF_Empresa_NOME_FANTASIA       DEFAULT (N''),
        CNPJ                       VARCHAR(14)    NOT NULL CONSTRAINT DF_Empresa_CNPJ                DEFAULT (''),
        CNPJ_COMPRAS               VARCHAR(14)    NOT NULL CONSTRAINT DF_Empresa_CNPJ_COMPRAS        DEFAULT (''),
        TIPO                       VARCHAR(12)    NOT NULL CONSTRAINT DF_Empresa_TIPO                DEFAULT ('OUTRA'),
        INSCRICAO_ESTADUAL         VARCHAR(20)    NOT NULL CONSTRAINT DF_Empresa_INSCRICAO_ESTADUAL  DEFAULT (''),
        INSCRICAO_MUNICIPAL        VARCHAR(20)    NOT NULL CONSTRAINT DF_Empresa_INSCRICAO_MUNICIPAL DEFAULT (''),
        REGIME_TRIBUTARIO          VARCHAR(20)    NOT NULL CONSTRAINT DF_Empresa_REGIME_TRIBUTARIO   DEFAULT (''),
        CEP                        VARCHAR(8)     NOT NULL CONSTRAINT DF_Empresa_CEP                 DEFAULT (''),
        LOGRADOURO                 NVARCHAR(150)  NOT NULL CONSTRAINT DF_Empresa_LOGRADOURO          DEFAULT (N''),
        NUMERO                     NVARCHAR(20)   NOT NULL CONSTRAINT DF_Empresa_NUMERO              DEFAULT (N''),
        COMPLEMENTO                NVARCHAR(60)   NOT NULL CONSTRAINT DF_Empresa_COMPLEMENTO         DEFAULT (N''),
        BAIRRO                     NVARCHAR(60)   NOT NULL CONSTRAINT DF_Empresa_BAIRRO              DEFAULT (N''),
        CIDADE                     NVARCHAR(60)   NOT NULL CONSTRAINT DF_Empresa_CIDADE              DEFAULT (N''),
        UF                         CHAR(2)        NOT NULL CONSTRAINT DF_Empresa_UF                  DEFAULT (''),
        EMAIL                      NVARCHAR(256)  NOT NULL CONSTRAINT DF_Empresa_EMAIL               DEFAULT (N''),
        TELEFONE                   VARCHAR(20)    NOT NULL CONSTRAINT DF_Empresa_TELEFONE            DEFAULT (''),
        ID_CONTA_BANCARIA_PADRAO   INT            NULL,
        ATIVO                      BIT            NOT NULL CONSTRAINT DF_Empresa_ATIVO               DEFAULT (1),
        CODIGO_ACCESS              INT            NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Empresa_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Empresa_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Empresa                   PRIMARY KEY CLUSTERED (ID_EMPRESA),
        CONSTRAINT CK_Empresa_TIPO              CHECK (TIPO IN ('CONSTRUTORA', 'SPE', 'HOLDING', 'OUTRA')),
        CONSTRAINT CK_Empresa_REGIME_TRIBUTARIO CHECK (REGIME_TRIBUTARIO IN ('', 'SIMPLES', 'LUCRO_PRESUMIDO', 'LUCRO_REAL', 'RET')),
        CONSTRAINT CK_Empresa_CNPJ              CHECK (CNPJ = '' OR (LEN(CNPJ) = 14 AND CNPJ NOT LIKE '%[^0-9A-Z]%' COLLATE Latin1_General_BIN2)),
        CONSTRAINT CK_Empresa_CNPJ_COMPRAS      CHECK (CNPJ_COMPRAS = '' OR (LEN(CNPJ_COMPRAS) = 14 AND CNPJ_COMPRAS NOT LIKE '%[^0-9A-Z]%' COLLATE Latin1_General_BIN2)),
        CONSTRAINT CK_Empresa_CEP               CHECK (CEP = '' OR (LEN(CEP) = 8 AND CEP NOT LIKE '%[^0-9]%')),
        CONSTRAINT CK_Empresa_UF                CHECK (UF = '' OR UF NOT LIKE '%[^A-Z]%' COLLATE Latin1_General_BIN2)
    );
END;
GO

-- v1.1: coluna nova em tabela já existente (regra 59)
IF COL_LENGTH(N'CAD.Empresa', N'CNPJ_COMPRAS') IS NULL
    ALTER TABLE [CAD].[Empresa] ADD CNPJ_COMPRAS VARCHAR(14) NOT NULL CONSTRAINT DF_Empresa_CNPJ_COMPRAS DEFAULT ('');
GO
IF OBJECT_ID(N'CAD.CK_Empresa_CNPJ_COMPRAS', N'C') IS NULL
    ALTER TABLE [CAD].[Empresa] ADD CONSTRAINT CK_Empresa_CNPJ_COMPRAS
        CHECK (CNPJ_COMPRAS = '' OR (LEN(CNPJ_COMPRAS) = 14 AND CNPJ_COMPRAS NOT LIKE '%[^0-9A-Z]%' COLLATE Latin1_General_BIN2));
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UQ_Empresa_CNPJ' AND object_id = OBJECT_ID(N'[CAD].[Empresa]'))
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Empresa_CNPJ ON [CAD].[Empresa] (CNPJ) WHERE CNPJ <> '';
GO

IF COL_LENGTH(N'CAD.Empresa', N'DT_EXCLUSAO') IS NULL
    ALTER TABLE [CAD].[Empresa] ADD DT_EXCLUSAO DATETIME2(0) NULL;
GO
IF COL_LENGTH(N'CAD.Empresa', N'USUARIO_EXCLUSAO') IS NULL
    ALTER TABLE [CAD].[Empresa] ADD USUARIO_EXCLUSAO NVARCHAR(100) NULL;
GO

-- v1.3: rodapé dos e-mails da empresa (P11)
IF COL_LENGTH(N'CAD.Empresa', N'RODAPE_EMAIL') IS NULL
    ALTER TABLE [CAD].[Empresa] ADD RODAPE_EMAIL NVARCHAR(1000) NOT NULL CONSTRAINT DF_Empresa_RODAPE_EMAIL DEFAULT (N'');
GO

-- v1.4: empresa no livro caixa contábil (P02f3e)
IF COL_LENGTH(N'CAD.Empresa', N'LIVRO_CONTABIL') IS NULL
    ALTER TABLE [CAD].[Empresa] ADD LIVRO_CONTABIL BIT NOT NULL CONSTRAINT DF_Empresa_LIVRO_CONTABIL DEFAULT (1);
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.CAD_Empresa_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[CAD_Empresa_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Inclui (@IdEmpresa NULL) ou altera uma empresa do grupo. Pela tela o
                CNPJ é obrigatório e conferido (dígitos verificadores, aceita o
                alfanumérico); não pode repetir. CEP com 8 dígitos, UF com 2 letras,
                e-mail válido. Conta padrão: qualquer conta ativa (escolha no cadastro,
                decisão do Celso).
                CNPJ para notas de compra e DDA (@CnpjCompras): opcional; NULL
                mantém o que está gravado (na inclusão, fica vazio); '' apaga.
                Permissão: INCLUIR ou ALTERAR em CAD_EMPRESA. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 03a).
    v1.1 (17/11/2026) - @CnpjCompras (CNPJ para notas de compra e DDA), etapa 03c2.
    v1.2 (22/11/2026) - Etapa 04b (P20): recusa alterar registro que está na lixeira.
    v1.3 (25/11/2026) - Etapa 04e: @RodapeEmail (P11) e @PastaOfx (só
                        administrador); NULL nos dois = não mexe. Conta padrão
                        precisa ser da própria empresa.
    v1.4 (08/12/2026) - P02f3e: @LivroContabil (vai para a contabilidade / livro
                        caixa contábil; só administrador; NULL = não mexe; nova = 1).

  Homologação (LOCAL):
    -- EXEC CAD.CAD_Empresa_Gravar @IdUsuario = 2, @RazaoSocial = N'Construtora Teste Ltda', @Cnpj = '11.222.333/0001-81', @Tipo = 'CONSTRUTORA';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Empresa_Gravar]
    @IdUsuario               INT,
    @IdEmpresa               INT           = NULL,
    @RazaoSocial             NVARCHAR(150),
    @NomeFantasia            NVARCHAR(100) = NULL,
    @Cnpj                    VARCHAR(20),
    @Tipo                    VARCHAR(12)   = 'OUTRA',
    @InscricaoEstadual       VARCHAR(20)   = NULL,
    @InscricaoMunicipal      VARCHAR(20)   = NULL,
    @RegimeTributario        VARCHAR(20)   = NULL,
    @Cep                     VARCHAR(10)   = NULL,
    @Logradouro              NVARCHAR(150) = NULL,
    @Numero                  NVARCHAR(20)  = NULL,
    @Complemento             NVARCHAR(60)  = NULL,
    @Bairro                  NVARCHAR(60)  = NULL,
    @Cidade                  NVARCHAR(60)  = NULL,
    @Uf                      CHAR(2)       = NULL,
    @Email                   NVARCHAR(256) = NULL,
    @Telefone                VARCHAR(30)   = NULL,
    @IdContaBancariaPadrao   INT           = NULL,
    @CnpjCompras             VARCHAR(20)   = NULL,
    @RodapeEmail             NVARCHAR(1000) = NULL,
    @PastaOfx                NVARCHAR(260) = NULL,
    @LivroContabil           BIT           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[CAD].[CAD_Empresa_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);

    BEGIN TRY
        SET @RazaoSocial        = LTRIM(RTRIM(ISNULL(@RazaoSocial, N'')));
        SET @NomeFantasia       = LTRIM(RTRIM(ISNULL(@NomeFantasia, N'')));
        SET @Cnpj               = CAD.fn_CAD_Documento_Limpo(@Cnpj);
        SET @Tipo               = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, 'OUTRA'))));
        SET @InscricaoEstadual  = LTRIM(RTRIM(ISNULL(@InscricaoEstadual, '')));
        SET @InscricaoMunicipal = LTRIM(RTRIM(ISNULL(@InscricaoMunicipal, '')));
        SET @RegimeTributario   = UPPER(LTRIM(RTRIM(ISNULL(@RegimeTributario, ''))));
        SET @Cep                = CAD.fn_CAD_Somente_Digitos(@Cep);
        SET @Logradouro         = LTRIM(RTRIM(ISNULL(@Logradouro, N'')));
        SET @Numero             = LTRIM(RTRIM(ISNULL(@Numero, N'')));
        SET @Complemento        = LTRIM(RTRIM(ISNULL(@Complemento, N'')));
        SET @Bairro             = LTRIM(RTRIM(ISNULL(@Bairro, N'')));
        SET @Cidade             = LTRIM(RTRIM(ISNULL(@Cidade, N'')));
        SET @Uf                 = UPPER(LTRIM(RTRIM(ISNULL(@Uf, ''))));
        SET @Email              = LOWER(LTRIM(RTRIM(ISNULL(@Email, N''))));
        SET @Telefone           = CAD.fn_CAD_Somente_Digitos(@Telefone);
        IF @CnpjCompras IS NOT NULL SET @CnpjCompras = CAD.fn_CAD_Documento_Limpo(@CnpjCompras);
        IF @RodapeEmail IS NOT NULL SET @RodapeEmail = LTRIM(RTRIM(@RodapeEmail));
        IF @PastaOfx IS NOT NULL SET @PastaOfx = LTRIM(RTRIM(@PastaOfx));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_EMPRESA', CASE WHEN @IdEmpresa IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar empresas.';
        IF @Recusa = N'' AND @IdEmpresa IS NOT NULL AND SIS.fn_SIS_Na_Lixeira(N'CAD.Empresa', @IdEmpresa) = 1
            SET @Recusa = N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).';
        IF @Recusa = N'' AND @IdEmpresa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            SET @Recusa = N'Empresa não encontrada.';
        IF @Recusa = N'' AND @RazaoSocial = N''
            SET @Recusa = N'Informe a razão social.';
        IF @Recusa = N'' AND (LEN(@Cnpj) <> 14 OR CAD.fn_CAD_Documento_Valido(@Cnpj) = 0)
            SET @Recusa = N'CNPJ inválido. Confira os números (o CNPJ alfanumérico também é aceito).';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.CNPJ = @Cnpj AND e.ID_EMPRESA <> ISNULL(@IdEmpresa, 0))
            SET @Recusa = N'Já existe uma empresa cadastrada com este CNPJ.';
        IF @Recusa = N'' AND ISNULL(@CnpjCompras, '') <> '' AND (LEN(@CnpjCompras) <> 14 OR CAD.fn_CAD_Documento_Valido(@CnpjCompras) = 0)
            SET @Recusa = N'CNPJ para notas de compra e DDA inválido. Confira os números.';
        IF @Recusa = N'' AND ISNULL(@CnpjCompras, '') <> '' AND @CnpjCompras = @Cnpj
            SET @Recusa = N'O CNPJ para notas de compra e DDA é igual ao CNPJ da empresa: deixe em branco.';
        IF @Recusa = N'' AND @Tipo NOT IN ('CONSTRUTORA', 'SPE', 'HOLDING', 'OUTRA')
            SET @Recusa = N'Tipo de empresa inválido.';
        IF @Recusa = N'' AND @RegimeTributario NOT IN ('', 'SIMPLES', 'LUCRO_PRESUMIDO', 'LUCRO_REAL', 'RET')
            SET @Recusa = N'Regime tributário inválido.';
        IF @Recusa = N'' AND @Cep <> '' AND LEN(@Cep) <> 8
            SET @Recusa = N'CEP inválido: são 8 dígitos.';
        IF @Recusa = N'' AND @Uf <> '' AND (LEN(@Uf) <> 2 OR @Uf LIKE '%[^A-Z]%' COLLATE Latin1_General_BIN2)
            SET @Recusa = N'UF inválida: use a sigla com 2 letras (ex.: PR).';
        IF @Recusa = N'' AND @Email <> N'' AND SIS.fn_SIS_Email_Valido(@Email) = 0
            SET @Recusa = N'E-mail inválido.';
        IF @Recusa = N'' AND @IdContaBancariaPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdContaBancariaPadrao AND c.ATIVO = 1)
            SET @Recusa = N'A conta padrão escolhida não existe ou está desativada.';
        IF @Recusa = N'' AND @IdContaBancariaPadrao IS NOT NULL AND @IdEmpresa IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdContaBancariaPadrao AND c.ID_EMPRESA = @IdEmpresa)
            SET @Recusa = N'A conta padrão precisa ser uma conta desta empresa.';
        IF @Recusa = N'' AND @IdContaBancariaPadrao IS NOT NULL AND @IdEmpresa IS NULL
            SET @Recusa = N'Grave a empresa primeiro; a conta padrão é escolhida depois de cadastrar as contas dela.';
        IF @Recusa = N'' AND @PastaOfx IS NOT NULL AND SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1
            SET @PastaOfx = NULL; -- só o administrador mexe na pasta do OFX: dos demais, ignora
        IF @Recusa = N'' AND @LivroContabil IS NOT NULL AND SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) < 1
            SET @LivroContabil = NULL; -- só o administrador decide se a empresa vai para a contabilidade
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdEmpresa AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        SET @EtapaAtual = 'Gravação';
        IF @IdEmpresa IS NULL
        BEGIN
            INSERT INTO CAD.Empresa (RAZAO_SOCIAL, NOME_FANTASIA, CNPJ, CNPJ_COMPRAS, TIPO, INSCRICAO_ESTADUAL, INSCRICAO_MUNICIPAL, REGIME_TRIBUTARIO,
                                     CEP, LOGRADOURO, NUMERO, COMPLEMENTO, BAIRRO, CIDADE, UF, EMAIL, TELEFONE, ID_CONTA_BANCARIA_PADRAO,
                                     RODAPE_EMAIL, PASTA_OFX, LIVRO_CONTABIL, USUARIO_CRIACAO)
            VALUES (@RazaoSocial, @NomeFantasia, @Cnpj, ISNULL(@CnpjCompras, ''), @Tipo, @InscricaoEstadual, @InscricaoMunicipal, @RegimeTributario,
                    @Cep, @Logradouro, @Numero, @Complemento, @Bairro, @Cidade, @Uf, @Email, @Telefone, @IdContaBancariaPadrao,
                    ISNULL(@RodapeEmail, N''), ISNULL(@PastaOfx, N''), ISNULL(@LivroContabil, 1), @Usuario);
            SET @IdEmpresa = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE e
               SET e.RAZAO_SOCIAL = @RazaoSocial, e.NOME_FANTASIA = @NomeFantasia, e.CNPJ = @Cnpj, e.CNPJ_COMPRAS = ISNULL(@CnpjCompras, e.CNPJ_COMPRAS), e.TIPO = @Tipo,
                   e.INSCRICAO_ESTADUAL = @InscricaoEstadual, e.INSCRICAO_MUNICIPAL = @InscricaoMunicipal, e.REGIME_TRIBUTARIO = @RegimeTributario,
                   e.CEP = @Cep, e.LOGRADOURO = @Logradouro, e.NUMERO = @Numero, e.COMPLEMENTO = @Complemento, e.BAIRRO = @Bairro,
                   e.CIDADE = @Cidade, e.UF = @Uf, e.EMAIL = @Email, e.TELEFONE = @Telefone, e.ID_CONTA_BANCARIA_PADRAO = @IdContaBancariaPadrao,
                   e.RODAPE_EMAIL = ISNULL(@RodapeEmail, e.RODAPE_EMAIL), e.PASTA_OFX = ISNULL(@PastaOfx, e.PASTA_OFX),
                   e.LIVRO_CONTABIL = ISNULL(@LivroContabil, e.LIVRO_CONTABIL),
                   e.DT_ALTERACAO = SYSDATETIME(), e.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Empresa e
            WHERE e.ID_EMPRESA = @IdEmpresa;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Empresa gravada.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpresa AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a empresa. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpresa AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.CAD_Empresa_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[CAD_Empresa_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Ficha de uma empresa (tela CAD_EMPRESA): todos os campos, o
                rodapé dos e-mails (P11), a pasta do OFX (PODE_PASTA_OFX = 1 só
                para administrador), a conta padrão, quantas contas e centros de
                custo ativos ela tem e NA_LIXEIRA (ficha só para consulta).
                Permissão: VER em CAD_EMPRESA. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04e).
    v1.1 (08/12/2026) - P02f3e: LIVRO_CONTABIL.

  Homologação (LOCAL):
    -- EXEC CAD.CAD_Empresa_Obter @IdUsuario = 2, @IdEmpresa = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Empresa_Obter]
    @IdUsuario  INT,
    @IdEmpresa  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[CAD].[CAD_Empresa_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_EMPRESA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as empresas.', 1;
        IF NOT EXISTS (SELECT 1 FROM CAD.Empresa e WITH (NOLOCK) WHERE e.ID_EMPRESA = @IdEmpresa)
            THROW 50001, N'Empresa não encontrada.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT e.ID_EMPRESA, e.RAZAO_SOCIAL, e.NOME_FANTASIA, e.CNPJ,
               SIS.fn_SIS_Mascarar_CPF_CNPJ(e.CNPJ, 0) AS CNPJ_FORMATADO,
               e.CNPJ_COMPRAS, SIS.fn_SIS_Mascarar_CPF_CNPJ(e.CNPJ_COMPRAS, 0) AS CNPJ_COMPRAS_FORMATADO,
               e.TIPO, e.INSCRICAO_ESTADUAL, e.INSCRICAO_MUNICIPAL, e.REGIME_TRIBUTARIO,
               e.CEP, e.LOGRADOURO, e.NUMERO, e.COMPLEMENTO, e.BAIRRO, e.CIDADE, e.UF, e.EMAIL, e.TELEFONE,
               e.RODAPE_EMAIL,
               CASE WHEN SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) >= 1 THEN e.PASTA_OFX ELSE N'' END AS PASTA_OFX,
               CAST(CASE WHEN SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) >= 1 THEN 1 ELSE 0 END AS BIT) AS PODE_PASTA_OFX,
               e.LIVRO_CONTABIL,
               e.ID_CONTA_BANCARIA_PADRAO, ISNULL(c.DESCRICAO, N'') AS CONTA_PADRAO_DESCRICAO,
               (SELECT COUNT(*) FROM BANCO.Conta x WITH (NOLOCK) WHERE x.ID_EMPRESA = e.ID_EMPRESA AND x.ATIVO = 1 AND x.DT_EXCLUSAO IS NULL) AS QTD_CONTAS,
               (SELECT COUNT(*) FROM CAD.Centro_Custo x WITH (NOLOCK) WHERE x.ID_EMPRESA = e.ID_EMPRESA AND x.ATIVO = 1 AND x.DT_EXCLUSAO IS NULL) AS QTD_CENTROS,
               e.ATIVO, CAST(CASE WHEN e.DT_EXCLUSAO IS NULL THEN 0 ELSE 1 END AS BIT) AS NA_LIXEIRA,
               e.CODIGO_ACCESS, e.DT_CRIACAO, e.USUARIO_CRIACAO, e.DT_ALTERACAO, ISNULL(e.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM CAD.Empresa e WITH (NOLOCK)
        LEFT JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = e.ID_CONTA_BANCARIA_PADRAO
        WHERE e.ID_EMPRESA = @IdEmpresa;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a empresa. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Livro_Aberturas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Livro_Aberturas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Saldos de abertura do livro caixa contábil (P33b) até @DtAte,
                no mesmo formato de conta/data/valor das linhas
                (FIN.fn_FIN_Livro_Linhas): INTEGRADOS = FIN.Livro_Abertura
                (ID_CONTA vazio = abertura da empresa); REAL = saldo inicial de
                cada conta da empresa (BANCO.Conta, com data). Não é entrada nem
                saída: só compõe o saldo.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).
    v1.1 (08/12/2026) - P02f3e: só empresas com CAD.Empresa.LIVRO_CONTABIL = 1.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Livro_Aberturas]
(
    @IdEmpresa  INT,
    @DtAte      DATE,
    @Modo       VARCHAR(10)
)
RETURNS TABLE
AS
RETURN
    SELECT a.ID_EMPRESA, a.ID_CONTA, a.DT_ABERTURA AS DATA, a.VALOR,
           CAST(CASE WHEN a.ORIGEM = 'MIGRACAO' THEN N'Saldo de abertura (migração)' ELSE N'Saldo de abertura' END
                + CASE WHEN a.OBSERVACAO <> N'' THEN N' - ' + a.OBSERVACAO ELSE N'' END AS NVARCHAR(400)) AS HISTORICO
    FROM FIN.Livro_Abertura a WITH (NOLOCK)
    INNER JOIN CAD.Empresa le WITH (NOLOCK) ON le.ID_EMPRESA = a.ID_EMPRESA AND le.LIVRO_CONTABIL = 1
    WHERE @Modo <> 'REAL'
      AND a.DT_ABERTURA <= @DtAte
      AND (@IdEmpresa IS NULL OR a.ID_EMPRESA = @IdEmpresa)
    UNION ALL
    SELECT k.ID_EMPRESA, k.ID_CONTA, k.DT_SALDO_INICIAL, k.SALDO_INICIAL, CAST(N'Saldo inicial da conta' AS NVARCHAR(400))
    FROM BANCO.Conta k WITH (NOLOCK)
    INNER JOIN CAD.Empresa le WITH (NOLOCK) ON le.ID_EMPRESA = k.ID_EMPRESA AND le.LIVRO_CONTABIL = 1
    WHERE @Modo = 'REAL'
      AND k.DT_SALDO_INICIAL IS NOT NULL
      AND k.DT_SALDO_INICIAL <= @DtAte
      AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa);
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.CAD_Indice_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[CAD_Indice_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 08/12/2026
  Descrição   : Configuração de um índice de reajuste pela tela (P02f3f, pedido
                do Celso: a administradora escolhe por índice). Hoje grava
                CASAS_CALCULO = casas do número-índice que o sistema calcula
                pela variação (0 a 6). Vale para os próximos meses calculados;
                os meses já gravados não mudam. Histórico pela auditoria de
                CAD.Indice. Permissão: ALTERAR em CAD_INDICE.
                Devolve 1 linha: SUCESSO, MENSAGEM.
  Changelog:
    v1.0 (08/12/2026) - Criação (P02f3f).
  Homologação (LOCAL):
    -- EXEC CAD.CAD_Indice_Gravar @IdUsuario = 2, @IdIndice = 1, @CasasCalculo = 4;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Indice_Gravar]
    @IdUsuario     INT,
    @IdIndice      INT,
    @CasasCalculo  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[CAD].[CAD_Indice_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Atual      TINYINT, @Codigo VARCHAR(20);

    BEGIN TRY
        SELECT @Atual = i.CASAS_CALCULO, @Codigo = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice AND i.ATIVO = 1;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_INDICE', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para alterar a configuração dos índices.';
        ELSE IF @Atual IS NULL
            SET @Recusa = N'Índice não encontrado ou desativado.';
        ELSE IF @CasasCalculo IS NULL OR @CasasCalculo < 0 OR @CasasCalculo > 6
            SET @Recusa = N'Casas no cálculo: escolha de 0 a 6.';
        ELSE IF @CasasCalculo = @Atual
            SET @Recusa = N'O ' + @Codigo + N' já calcula com ' + CAST(@Atual AS NVARCHAR(2)) + N' casa(s): nada mudou.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, @Recusa AS MENSAGEM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
        UPDATE CAD.Indice
           SET CASAS_CALCULO = @CasasCalculo, DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = @Usuario
         WHERE ID_INDICE = @IdIndice;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'O ' + @Codigo + N' passa a calcular o número-índice com ' + CAST(@CasasCalculo AS NVARCHAR(2))
                    + N' casa(s) (era ' + CAST(@Atual AS NVARCHAR(2)) + N'). Vale para os próximos meses calculados; os já gravados não mudam.' AS NVARCHAR(400)) AS MENSAGEM;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, N'Não foi possível gravar a configuração do índice. O erro foi registrado para análise.' AS MENSAGEM;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Livro_Linhas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Livro_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Fonte única das linhas do livro caixa contábil (P33b), até
                @DtAte (todo o histórico; quem chama separa saldo anterior e
                período). VALOR positivo = entrada, negativo = saída.
                @Modo (parâmetro FIN_LIVRO_MODO, escolha do Celso 06/12/2026):
                  INTEGRADOS (padrão, como o "Extrato Movimento Contábil" do
                    Access): baixas dos lançamentos COMPLETA (e SO_CONTABIL com
                    @IncluiSoContabil = 1), da empresa DO LANÇAMENTO, só em
                    centro contábil com @SoCentroContabil = 1 (sem centro =
                    entra), em qualquer conta (as "só contábil" nem passam no
                    banco); transferências só do lado das contas "Caixa
                    contábil" (@CaixaContabil = descrição da conta: os antigos
                    créditos e débitos soltos); tarifas bancárias.
                  REAL: tudo o que passou nas contas da empresa (empresa DA
                    CONTA): baixas que geraram movimento (detalhadas: o
                    pagamento em lote vira uma linha por baixa), transferências
                    (as duas pontas), tarifas e ajustes. Soma igual à do
                    BANCO.Movimento (o saldo inicial da conta fica de fora).
                CONTA_SALDO = 0: linha antes do início do saldo (REAL: antes do
                DT_SALDO_INICIAL da conta; INTEGRADOS: antes da abertura em
                FIN.Livro_Abertura da conta, senão da empresa): aparece como
                histórico e não mexe no saldo.
                ESTORNADO = 1: faz parte de um par de estorno (o original e o
                inverso; o par soma zero).
                ORDEM: desempate dentro do dia (baixa, depois movimento).
                Linhas automáticas (só INTEGRADOS, a partir de FIN_LIVRO_AUTO_DESDE;
                vazio = desligadas; P02f3c, respostas da Renata 07/12/2026), na
                conta do banco que pagou, uma por baixa de pagamento:
                  CONTRAPARTIDA (FIN_LIVRO_CONTRAPARTIDA = S): pagamento que
                    entra no livro, feito por conta de banco: entrada do mesmo
                    valor (o livro é o caixa da empresa; o dinheiro saiu do banco).
                  SUPRIMENTO (FIN_LIVRO_SUPRIMENTO = S): pagamento não integrado
                    (sem documento fiscal) feito por conta de banco nas formas de
                    FIN_LIVRO_SUPRIMENTO_FORMAS (cheque, saque com cartão): entrada
                    "Suprimento de caixa" (com o nº do cheque, se houver).
                  Antes da data, valem os lançamentos manuais da migração (os
                  créditos e débitos soltos = transferências do "Caixa contábil").
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).
    v1.1 (08/12/2026) - P02f3c: linhas automáticas CONTRAPARTIDA e SUPRIMENTO
                        (parâmetros lidos aqui; a assinatura da função não muda);
                        P02f3e: só empresas com CAD.Empresa.LIVRO_CONTABIL = 1.

  Homologação (LOCAL):
    -- SELECT TOP 50 * FROM FIN.fn_FIN_Livro_Linhas(29, '2026-10-31', 'INTEGRADOS', N'Caixa contábil', 1, 1) ORDER BY DATA DESC;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Livro_Linhas]
(
    @IdEmpresa         INT,
    @DtAte             DATE,
    @Modo              VARCHAR(10),
    @CaixaContabil     NVARCHAR(60),
    @SoCentroContabil  BIT,
    @IncluiSoContabil  BIT
)
RETURNS TABLE
AS
RETURN
    WITH Regras AS
    (
        SELECT TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(SIS.fn_SIS_Parametro('FIN_LIVRO_AUTO_DESDE'))), N''), 23) AS DESDE,
               CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_CONTRAPARTIDA'), N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS CONTRAPARTIDA,
               CAST(CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_SUPRIMENTO'), N'S')) = N'S' THEN 1 ELSE 0 END AS BIT) AS SUPRIMENTO,
               CAST(N',' + REPLACE(UPPER(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_SUPRIMENTO_FORMAS'), N'CHEQUE,CARTAO')), N' ', N'') + N',' AS NVARCHAR(200)) AS FORMAS,
               CAST(ISNULL(NULLIF(SIS.fn_SIS_Parametro('FIN_LIVRO_CONTRAPARTIDA_TEXTO'), N''), N'Pagamento pelo banco') AS NVARCHAR(100)) AS TEXTO_CONTRAPARTIDA,
               CAST(ISNULL(NULLIF(SIS.fn_SIS_Parametro('FIN_LIVRO_SUPRIMENTO_TEXTO'), N''), N'Suprimento de caixa') AS NVARCHAR(100)) AS TEXTO_SUPRIMENTO
    ),
    Base AS
    (
        -- Baixas (os dois modos)
        SELECT CASE WHEN @Modo = 'REAL' THEN k.ID_EMPRESA ELSE l.ID_EMPRESA END AS ID_EMPRESA,
               b.ID_CONTA,
               b.DT_PAGAMENTO                                               AS DATA,
               CAST('BAIXA' AS VARCHAR(15))                                 AS ORIGEM,
               b.ID_BAIXA, l.ID_LANCAMENTO, b.ID_PARCELA,
               CAST(NULL AS BIGINT)                                         AS ID_TRANSFERENCIA,
               b.ID_MOVIMENTO,
               CAST(l.TIPO AS CHAR(1))                                      AS TIPO_LANCAMENTO,
               l.ID_PESSOA, l.ID_PLANO_CONTA, l.ID_CENTRO_CUSTO,
               CAST(ISNULL(NULLIF(l.DOCUMENTO, N''), ISNULL(m.DOCUMENTO, N'')) AS NVARCHAR(40)) AS DOCUMENTO,
               CAST(ISNULL(l.HISTORICO, N'') AS NVARCHAR(400))              AS HISTORICO,
               CAST(CASE WHEN l.TIPO = 'R' THEN b.VALOR_LIQUIDO ELSE -b.VALOR_LIQUIDO END AS DECIMAL(18,2)) AS VALOR,
               CAST(CASE WHEN b.ID_BAIXA_ESTORNADA IS NOT NULL
                           OR EXISTS (SELECT 1 FROM FIN.Baixa e WITH (NOLOCK) WHERE e.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
                         THEN 1 ELSE 0 END AS BIT)                          AS ESTORNADO,
               CAST(l.INTEGRACAO AS VARCHAR(12))                            AS INTEGRACAO,
               CAST(NULL AS INT)                                            AS ID_CONTA_OUTRA,
               b.ID_LOTE,
               CAST(1 AS TINYINT)                                           AS ORDEM,
               b.ID_BAIXA                                                   AS ID_ORDEM
        FROM FIN.Baixa b WITH (NOLOCK)
        INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l  WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN BANCO.Conta k     WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        WHERE b.DT_PAGAMENTO <= @DtAte
          AND (   (@Modo = 'REAL' AND b.ID_MOVIMENTO IS NOT NULL AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa))
               OR (@Modo <> 'REAL'
                   AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
                   AND (l.INTEGRACAO = 'COMPLETA' OR (l.INTEGRACAO = 'SO_CONTABIL' AND ISNULL(@IncluiSoContabil, 1) = 1))
                   AND (ISNULL(@SoCentroContabil, 1) = 0 OR ISNULL(cc.CONTABIL, 1) = 1)))

        UNION ALL

        -- Linhas automáticas (P02f3c): contrapartida e suprimento de caixa
        SELECT l.ID_EMPRESA, b.ID_CONTA, b.DT_PAGAMENTO,
               CAST(CASE WHEN l.INTEGRACAO = 'NENHUMA' THEN 'SUPRIMENTO' ELSE 'CONTRAPARTIDA' END AS VARCHAR(15)),
               b.ID_BAIXA, l.ID_LANCAMENTO, b.ID_PARCELA,
               CAST(NULL AS BIGINT), b.ID_MOVIMENTO,
               CAST(l.TIPO AS CHAR(1)),
               l.ID_PESSOA, l.ID_PLANO_CONTA, l.ID_CENTRO_CUSTO,
               CAST(ISNULL(NULLIF(m.DOCUMENTO, N''), ISNULL(l.DOCUMENTO, N'')) AS NVARCHAR(40)),
               CAST(CASE WHEN l.INTEGRACAO = 'NENHUMA'
                         THEN r.TEXTO_SUPRIMENTO + N' – ' + k.DESCRICAO
                              + CASE WHEN b.FORMA = 'CHEQUE' AND ISNULL(m.DOCUMENTO, N'') <> N'' THEN N' – cheque nº ' + m.DOCUMENTO ELSE N'' END
                         ELSE r.TEXTO_CONTRAPARTIDA + N' – ' + k.DESCRICAO END AS NVARCHAR(400)),
               CAST(b.VALOR_LIQUIDO AS DECIMAL(18,2)),
               CAST(CASE WHEN b.ID_BAIXA_ESTORNADA IS NOT NULL
                           OR EXISTS (SELECT 1 FROM FIN.Baixa e WITH (NOLOCK) WHERE e.ID_BAIXA_ESTORNADA = b.ID_BAIXA)
                         THEN 1 ELSE 0 END AS BIT),
               CAST(l.INTEGRACAO AS VARCHAR(12)),
               CAST(NULL AS INT),
               b.ID_LOTE,
               CAST(3 AS TINYINT),
               b.ID_BAIXA
        FROM FIN.Baixa b WITH (NOLOCK)
        CROSS JOIN Regras r
        INNER JOIN FIN.Parcela p     WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        INNER JOIN FIN.Lancamento l  WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        INNER JOIN BANCO.Conta k     WITH (NOLOCK) ON k.ID_CONTA = b.ID_CONTA
        LEFT  JOIN BANCO.Movimento m WITH (NOLOCK) ON m.ID_MOVIMENTO = b.ID_MOVIMENTO
        LEFT  JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        WHERE @Modo <> 'REAL'
          AND r.DESDE IS NOT NULL
          AND b.DT_PAGAMENTO >= r.DESDE
          AND b.DT_PAGAMENTO <= @DtAte
          AND l.TIPO = 'P'
          AND k.TIPO IN ('CORRENTE', 'POUPANCA', 'APLICACAO')
          AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)
          AND (   (r.CONTRAPARTIDA = 1
                   AND (l.INTEGRACAO = 'COMPLETA' OR (l.INTEGRACAO = 'SO_CONTABIL' AND ISNULL(@IncluiSoContabil, 1) = 1))
                   AND (ISNULL(@SoCentroContabil, 1) = 0 OR ISNULL(cc.CONTABIL, 1) = 1))
               OR (r.SUPRIMENTO = 1
                   AND l.INTEGRACAO = 'NENHUMA'
                   AND CHARINDEX(N',' + b.FORMA + N',', r.FORMAS) > 0))

        UNION ALL

        -- Movimentos que não são baixa
        SELECT k.ID_EMPRESA, m.ID_CONTA, m.DT_MOVIMENTO,
               CAST(m.TIPO AS VARCHAR(15)),
               CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), CAST(NULL AS BIGINT),
               m.ID_TRANSFERENCIA, m.ID_MOVIMENTO,
               CAST('' AS CHAR(1)),
               CAST(NULL AS INT), CAST(NULL AS INT), CAST(NULL AS INT),
               CAST(ISNULL(m.DOCUMENTO, N'') AS NVARCHAR(40)),
               CAST(ISNULL(m.HISTORICO, N'') AS NVARCHAR(400)),
               m.VALOR,
               CAST(CASE WHEN m.SITUACAO = 'ESTORNADO' THEN 1 ELSE 0 END AS BIT),
               CAST('' AS VARCHAR(12)),
               CASE WHEN t.ID_CONTA_ORIGEM = m.ID_CONTA THEN t.ID_CONTA_DESTINO ELSE t.ID_CONTA_ORIGEM END,
               m.ID_LOTE,
               CAST(2 AS TINYINT),
               m.ID_MOVIMENTO
        FROM BANCO.Movimento m WITH (NOLOCK)
        INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = m.ID_CONTA
        LEFT  JOIN FIN.Transferencia t WITH (NOLOCK) ON t.ID_TRANSFERENCIA = m.ID_TRANSFERENCIA
        WHERE m.DT_MOVIMENTO <= @DtAte
          AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa)
          AND (   (@Modo = 'REAL' AND m.TIPO IN ('TRANSFERENCIA', 'TARIFA', 'AJUSTE'))
               OR (@Modo <> 'REAL' AND (m.TIPO = 'TARIFA'
                                        OR (m.TIPO = 'TRANSFERENCIA' AND k.DESCRICAO = ISNULL(@CaixaContabil, N'')))))
    )
    SELECT x.ID_EMPRESA, x.ID_CONTA, x.DATA, x.ORIGEM, x.ID_BAIXA, x.ID_LANCAMENTO, x.ID_PARCELA, x.ID_TRANSFERENCIA,
           x.ID_MOVIMENTO, x.TIPO_LANCAMENTO, x.ID_PESSOA, x.ID_PLANO_CONTA, x.ID_CENTRO_CUSTO, x.DOCUMENTO, x.HISTORICO,
           x.VALOR, x.ESTORNADO, x.INTEGRACAO, x.ID_CONTA_OUTRA, x.ID_LOTE, x.ORDEM, x.ID_ORDEM,
           CAST(CASE WHEN @Modo = 'REAL'
                     THEN CASE WHEN k.DT_SALDO_INICIAL IS NULL OR x.DATA >= k.DT_SALDO_INICIAL THEN 1 ELSE 0 END
                     ELSE CASE WHEN ab.DT_ABERTURA IS NULL OR x.DATA >= ab.DT_ABERTURA THEN 1 ELSE 0 END
                END AS BIT) AS CONTA_SALDO
    FROM Base x

    INNER JOIN CAD.Empresa le WITH (NOLOCK) ON le.ID_EMPRESA = x.ID_EMPRESA AND le.LIVRO_CONTABIL = 1
    INNER JOIN BANCO.Conta k WITH (NOLOCK) ON k.ID_CONTA = x.ID_CONTA
    OUTER APPLY (SELECT TOP 1 a.DT_ABERTURA
                 FROM FIN.Livro_Abertura a WITH (NOLOCK)
                 WHERE a.ID_EMPRESA = x.ID_EMPRESA AND (a.ID_CONTA = x.ID_CONTA OR a.ID_CONTA IS NULL)
                 ORDER BY CASE WHEN a.ID_CONTA IS NULL THEN 1 ELSE 0 END) ab;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Caixa_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Caixa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Linhas do livro caixa contábil no período (P33b, pedido da
                Renata): por empresa (@IdEmpresa vazio = todas), em ordem de
                data, com conta, documento, parceiro, plano de contas, centro,
                histórico, ENTRADA, SAIDA, SALDO_CONTA e SALDO_EMPRESA
                acumulados (a partir do saldo anterior). Linhas pela fonte
                única FIN.fn_FIN_Livro_Linhas + aberturas
                (FIN.fn_FIN_Livro_Aberturas); modo pelo parâmetro
                FIN_LIVRO_MODO (INTEGRADOS = como o Access; REAL = movimento
                real das contas), @Modo só para conferência.
                ORIGEM: BAIXA, TRANSFERENCIA, TARIFA, AJUSTE ou ABERTURA (saldo
                de abertura dentro do período: não é entrada nem saída).
                CONTA_SALDO = 0: histórico antes da abertura (não mexe no
                saldo). @OcultarEstornados e @Texto só escondem linhas (os
                saldos contam tudo). Todas as linhas trazem o MODO.
                Período padrão: mês anterior; no máximo FIN_LIVRO_MAX_DIAS.
                Permissão: VER em FIN_LIVRO_CAIXA (recusa por THROW 50001).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1); regras pela FIN.fn_FIN_Livro_Regras (P33b2).
    v1.1 (07/12/2026) - P02f3b: coluna HISTORICO_PADRAO (histórico padrão do
                        lançamento, o "Histórico" do Access; o HISTORICO é o complemento);
                        nas linhas automáticas (P02f3c), o texto da contrapartida/suprimento.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = 2, @IdEmpresa = 29, @DtDe = '2026-10-01', @DtAte = '2026-10-31';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Caixa_Listar]
    @IdUsuario          INT,
    @IdEmpresa          INT            = NULL,
    @DtDe               DATE           = NULL,
    @DtAte              DATE           = NULL,
    @IdConta            INT            = NULL,
    @OcultarEstornados  BIT            = 0,
    @Texto              NVARCHAR(100)  = NULL,
    @Modo               VARCHAR(10)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc          NVARCHAR(128) = N'[FIN].[FIN_Livro_Caixa_Listar]';
    DECLARE @EtapaAtual        VARCHAR(100)  = 'Permissão';
    DECLARE @MaxDias           INT;
    DECLARE @CaixaContabil     NVARCHAR(60);
    DECLARE @SoCentroContabil  BIT;
    DECLARE @IncluiSoContabil  BIT;

    DROP TABLE IF EXISTS #L;
    DROP TABLE IF EXISTS #SA;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o livro caixa contábil.', 1;

        SET @EtapaAtual = 'Período';
        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_MAX_DIAS'), 400);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período grande demais para o livro caixa: escolha no máximo o número de dias do parâmetro FIN_LIVRO_MAX_DIAS.', 1;
        IF @IdEmpresa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            THROW 50001, N'Empresa não encontrada.', 1;

        SELECT @Modo = r.MODO, @CaixaContabil = r.CAIXA_CONTABIL, @SoCentroContabil = r.SO_CENTRO_CONTABIL, @IncluiSoContabil = r.INCLUI_SO_CONTABIL
        FROM FIN.fn_FIN_Livro_Regras(@Modo) r;
        IF @Modo NOT IN ('INTEGRADOS', 'REAL')
            THROW 50001, N'Modo do livro caixa inválido (use INTEGRADOS ou REAL).', 1;

        SET @EtapaAtual = 'Linhas';
        CREATE TABLE #L
        (
            SEQ               INT IDENTITY(1,1) NOT NULL,
            ID_EMPRESA        INT            NOT NULL,
            ID_CONTA          INT            NULL,
            DATA              DATE           NOT NULL,
            ORIGEM            VARCHAR(15)    NOT NULL,
            ID_BAIXA          BIGINT         NULL,
            ID_LANCAMENTO     BIGINT         NULL,
            ID_PARCELA        BIGINT         NULL,
            ID_TRANSFERENCIA  BIGINT         NULL,
            ID_MOVIMENTO      BIGINT         NULL,
            TIPO_LANCAMENTO   CHAR(1)        NOT NULL,
            ID_PESSOA         INT            NULL,
            ID_PLANO_CONTA    INT            NULL,
            ID_CENTRO_CUSTO   INT            NULL,
            DOCUMENTO         NVARCHAR(40)   NOT NULL,
            HISTORICO         NVARCHAR(400)  NOT NULL,
            VALOR             DECIMAL(18,2)  NOT NULL,
            ESTORNADO         BIT            NOT NULL,
            INTEGRACAO        VARCHAR(12)    NOT NULL,
            ID_CONTA_OUTRA    INT            NULL,
            ORDEM             TINYINT        NOT NULL,
            ID_ORDEM          BIGINT         NOT NULL,
            CONTA_SALDO       BIT            NOT NULL
        );

        INSERT INTO #L (ID_EMPRESA, ID_CONTA, DATA, ORIGEM, ID_BAIXA, ID_LANCAMENTO, ID_PARCELA, ID_TRANSFERENCIA, ID_MOVIMENTO, TIPO_LANCAMENTO,
                        ID_PESSOA, ID_PLANO_CONTA, ID_CENTRO_CUSTO, DOCUMENTO, HISTORICO, VALOR, ESTORNADO, INTEGRACAO, ID_CONTA_OUTRA, ORDEM, ID_ORDEM, CONTA_SALDO)
        SELECT f.ID_EMPRESA, f.ID_CONTA, f.DATA, f.ORIGEM, f.ID_BAIXA, f.ID_LANCAMENTO, f.ID_PARCELA, f.ID_TRANSFERENCIA, f.ID_MOVIMENTO, ISNULL(f.TIPO_LANCAMENTO, ''),
               f.ID_PESSOA, f.ID_PLANO_CONTA, f.ID_CENTRO_CUSTO, ISNULL(f.DOCUMENTO, N''), ISNULL(f.HISTORICO, N''), ISNULL(f.VALOR, 0), ISNULL(f.ESTORNADO, 0),
               ISNULL(f.INTEGRACAO, ''), f.ID_CONTA_OUTRA, f.ORDEM, f.ID_ORDEM, f.CONTA_SALDO
        FROM FIN.fn_FIN_Livro_Linhas(@IdEmpresa, @DtAte, @Modo, @CaixaContabil, @SoCentroContabil, @IncluiSoContabil) f
        WHERE (@IdConta IS NULL OR f.ID_CONTA = @IdConta)
        UNION ALL
        SELECT a.ID_EMPRESA, a.ID_CONTA, a.DATA, 'ABERTURA', NULL, NULL, NULL, NULL, NULL, '', NULL, NULL, NULL, N'', ISNULL(a.HISTORICO, N''),
               ISNULL(a.VALOR, 0), 0, '', NULL, 0, 0, 1
        FROM FIN.fn_FIN_Livro_Aberturas(@IdEmpresa, @DtAte, @Modo) a
        WHERE (@IdConta IS NULL OR a.ID_CONTA = @IdConta);

        SET @EtapaAtual = 'Saldo anterior';
        SELECT l.ID_EMPRESA, l.ID_CONTA, CAST(SUM(l.VALOR) AS DECIMAL(18,2)) AS SALDO
        INTO #SA
        FROM #L l
        WHERE l.DATA < @DtDe AND l.CONTA_SALDO = 1
        GROUP BY l.ID_EMPRESA, l.ID_CONTA;

        SET @Texto = NULLIF(LTRIM(RTRIM(ISNULL(@Texto, N''))), N'');

        SET @EtapaAtual = 'Consulta';
        ;WITH p AS
        (
            SELECT l.*,
                   CAST(ISNULL((SELECT s.SALDO FROM #SA s WHERE s.ID_EMPRESA = l.ID_EMPRESA AND ISNULL(s.ID_CONTA, -1) = ISNULL(l.ID_CONTA, -1)), 0)
                        + SUM(CASE WHEN l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END)
                          OVER (PARTITION BY l.ID_EMPRESA, l.ID_CONTA ORDER BY l.DATA, l.ORDEM, l.ID_ORDEM, l.SEQ ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS SALDO_CONTA,
                   CAST(ISNULL((SELECT SUM(s.SALDO) FROM #SA s WHERE s.ID_EMPRESA = l.ID_EMPRESA), 0)
                        + SUM(CASE WHEN l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END)
                          OVER (PARTITION BY l.ID_EMPRESA ORDER BY l.DATA, l.ORDEM, l.ID_ORDEM, l.SEQ ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS SALDO_EMPRESA
            FROM #L l
            WHERE l.DATA BETWEEN @DtDe AND @DtAte
        )
        SELECT CAST(@Modo AS VARCHAR(10)) AS MODO,
               p.ID_EMPRESA, CAST(ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS NVARCHAR(120)) AS EMPRESA,
               ISNULL(p.ID_CONTA, 0) AS ID_CONTA,
               CAST(CASE WHEN p.ID_CONTA IS NULL THEN N'(saldo da empresa)'
                         ELSE k.DESCRICAO + CASE WHEN k.ID_EMPRESA <> p.ID_EMPRESA THEN N' (' + ISNULL(NULLIF(ek.NOME_FANTASIA, N''), ek.RAZAO_SOCIAL) + N')' ELSE N'' END
                    END AS NVARCHAR(200)) AS CONTA,
               p.DATA, p.ORIGEM,
               ISNULL(p.ID_LANCAMENTO, 0) AS ID_LANCAMENTO, ISNULL(p.ID_BAIXA, 0) AS ID_BAIXA, ISNULL(p.ID_TRANSFERENCIA, 0) AS ID_TRANSFERENCIA,
               p.TIPO_LANCAMENTO, p.DOCUMENTO,
               CAST(ISNULL(CONVERT(NVARCHAR(10), pa.NUMERO) + N'/' + CONVERT(NVARCHAR(10), pa.QTD_PARCELAS), N'') AS NVARCHAR(30)) AS PARCELA,
               CAST(ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'') AS NVARCHAR(200)) AS PARCEIRO,
               CAST(ISNULL(CONVERT(NVARCHAR(12), pc.CODIGO) + N' ' + pc.DESCRICAO, N'') AS NVARCHAR(200)) AS PLANO,
               CAST(ISNULL(pc.CONTA_CONTABIL_REF, '') AS VARCHAR(30)) AS CONTA_CONTABIL_REF,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(200)) AS CENTRO,
               CAST(CASE WHEN p.ORIGEM = 'TRANSFERENCIA' AND p.HISTORICO = N'' THEN N'Transferência' ELSE p.HISTORICO END AS NVARCHAR(400)) AS HISTORICO,
               CAST(CASE WHEN p.ORIGEM IN ('CONTRAPARTIDA', 'SUPRIMENTO') THEN LEFT(p.HISTORICO, CHARINDEX(N' – ', p.HISTORICO + N' – ') - 1)
                         ELSE ISNULL(hp.DESCRICAO, N'') END AS NVARCHAR(80)) AS HISTORICO_PADRAO,
               CAST(ISNULL(ko.DESCRICAO, N'') AS NVARCHAR(60)) AS OUTRA_CONTA,
               CAST(CASE WHEN p.ORIGEM <> 'ABERTURA' AND p.VALOR > 0 THEN p.VALOR ELSE 0 END AS DECIMAL(18,2)) AS ENTRADA,
               CAST(CASE WHEN p.ORIGEM <> 'ABERTURA' AND p.VALOR < 0 THEN -p.VALOR ELSE 0 END AS DECIMAL(18,2)) AS SAIDA,
               p.VALOR, p.SALDO_CONTA, p.SALDO_EMPRESA, p.ESTORNADO, p.CONTA_SALDO, p.INTEGRACAO
        FROM p
        INNER JOIN CAD.Empresa e        WITH (NOLOCK) ON e.ID_EMPRESA = p.ID_EMPRESA
        LEFT  JOIN BANCO.Conta k        WITH (NOLOCK) ON k.ID_CONTA = p.ID_CONTA
        LEFT  JOIN CAD.Empresa ek       WITH (NOLOCK) ON ek.ID_EMPRESA = k.ID_EMPRESA
        LEFT  JOIN BANCO.Conta ko       WITH (NOLOCK) ON ko.ID_CONTA = p.ID_CONTA_OUTRA
        LEFT  JOIN FIN.Parcela pa       WITH (NOLOCK) ON pa.ID_PARCELA = p.ID_PARCELA
        LEFT  JOIN CAD.Pessoa pe        WITH (NOLOCK) ON pe.ID_PESSOA = p.ID_PESSOA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta pc WITH (NOLOCK) ON pc.ID_PLANO_CONTA = p.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo cc  WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = p.ID_CENTRO_CUSTO
        LEFT  JOIN FIN.Lancamento lh    WITH (NOLOCK) ON lh.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN FIN.Historico_Padrao hp WITH (NOLOCK) ON hp.ID_HISTORICO_PADRAO = lh.ID_HISTORICO_PADRAO
        WHERE (ISNULL(@OcultarEstornados, 0) = 0 OR p.ESTORNADO = 0)
          AND (@Texto IS NULL OR p.HISTORICO LIKE N'%' + @Texto + N'%' OR p.DOCUMENTO LIKE N'%' + @Texto + N'%'
               OR ISNULL(pe.NOME, N'') LIKE N'%' + @Texto + N'%' OR ISNULL(pe.NOME_FANTASIA, N'') LIKE N'%' + @Texto + N'%')
        ORDER BY EMPRESA, p.ID_EMPRESA, p.DATA, p.ORDEM, p.ID_ORDEM, p.SEQ;

        DROP TABLE IF EXISTS #L;
        DROP TABLE IF EXISTS #SA;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L;
            DROP TABLE IF EXISTS #SA;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível montar o livro caixa. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Entrega_Conferir_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Entrega_Conferir_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Rotina agendada LIVRO_ENTREGA_CONFERIR (todo dia; P33b2,
                sugestão aprovada pelo Celso em 06/12/2026): refaz a assinatura
                das entregas ativas do livro caixa dos últimos
                FIN_LIVRO_CONFERIR_MESES meses (com as regras gravadas em cada
                uma) que ainda não foram avisadas; as que mudaram depois de
                entregues vão num e-mail de ALERTA para o grupo
                FIN_LIVRO_AVISO_GRUPO (fábrica SISTEMA_AVISO: administradora e
                administrador geral, regra do Celso de 05/12/2026), com o que
                mudou (linhas e saldo final). Cada entrega é avisada uma vez
                (DT_AVISO_DESATUALIZADA); em modo teste (@bRunLocal = 1)
                avisa mas não marca (regra 36). Sem nada mudado, não manda nada.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
    v1.1 (08/12/2026) - P02f5: aviso do livro do mês anterior ainda não entregue, no dia
                        FIN_LIVRO_ENTREGA_DIA_LIMITE (padrão 7; 0 = não avisa), só empresas com
                        LIVRO_CONTABIL = 1 (entrega ENTREGUE da empresa ou de todas cobrindo o mês).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Entrega_Conferir_Processar @bRunLocal = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Entrega_Conferir_Processar]
    @bRunLocal  BIT  = NULL,
    @Hoje       DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);
    SET @Hoje      = ISNULL(@Hoje, CAST(SYSDATETIME() AS DATE));

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Livro_Entrega_Conferir_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Conferência';
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @Meses      INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_CONFERIR_MESES'), 12);
    DECLARE @Grupo VARCHAR(30), @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;
    DECLARE @Qtd INT = 0;

    DROP TABLE IF EXISTS #Mudou;

    BEGIN TRY
        SELECT e.ID_LIVRO_ENTREGA, e.ID_EMPRESA,
               CAST(CASE WHEN e.ID_EMPRESA IS NULL THEN N'Todas as empresas' ELSE ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL) END AS NVARCHAR(120)) AS EMPRESA,
               e.DT_DE, e.DT_ATE, e.DT_HORA_ENTREGA, e.DESTINATARIO, e.EMAIL_DESTINO,
               e.QTD_LINHAS, e.SALDO_FINAL, a.QTD_LINHAS AS QTD_ATUAL, a.SALDO_FINAL AS SALDO_ATUAL
        INTO #Mudou
        FROM FIN.Livro_Entrega e
        LEFT JOIN CAD.Empresa em ON em.ID_EMPRESA = e.ID_EMPRESA
        CROSS APPLY FIN.fn_FIN_Livro_Assinatura(e.ID_EMPRESA, e.DT_DE, e.DT_ATE, e.MODO, e.CAIXA_CONTABIL, e.SO_CENTRO_CONTABIL, e.INCLUI_SO_CONTABIL) a
        WHERE e.SITUACAO = 'ENTREGUE'
          AND e.DT_AVISO_DESATUALIZADA IS NULL
          AND e.DT_ATE >= DATEADD(MONTH, -@Meses, @Hoje)
          AND a.ASSINATURA <> e.ASSINATURA;
        SET @Qtd = @@ROWCOUNT;

        IF @Qtd > 0
        BEGIN
            SET @EtapaAtual = 'Aviso';
            SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_AVISO_GRUPO'), N''))));
            SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;

            IF @Para = N''
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso de livro caixa desatualizado não enviado: o grupo de e-mail do parâmetro FIN_LIVRO_AVISO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
            ELSE
            BEGIN
                SET @Texto = N'<p><b>' + CAST(@Qtd AS NVARCHAR(10)) + N' entrega(s) do livro caixa contábil</b> tiveram lançamentos alterados depois de entregues '
                           + N'(baixa, estorno, valor, data, conta, plano ou histórico do período, ou de antes dele, que muda o saldo anterior). '
                           + N'A contabilidade está com um livro que não bate mais com o sistema:</p>'
                           + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Empresa</th><th>Período</th><th>Entregue em</th><th>Para</th>'
                           + N'<th>Linhas (entregue / hoje)</th><th>Saldo final (entregue / hoje)</th></tr>'
                           + (SELECT STRING_AGG(CAST(N'<tr><td>' + SIS.fn_SIS_Texto_HTML(m.EMPRESA) + N'</td><td>' + CONVERT(NVARCHAR(10), m.DT_DE, 103) + N' a ' + CONVERT(NVARCHAR(10), m.DT_ATE, 103)
                                                + N'</td><td>' + CONVERT(NVARCHAR(16), m.DT_HORA_ENTREGA, 103) + N' ' + LEFT(CONVERT(NVARCHAR(8), m.DT_HORA_ENTREGA, 108), 5)
                                                + N'</td><td>' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(m.DESTINATARIO, N''), m.EMAIL_DESTINO))
                                                + N'</td><td align="right">' + CAST(m.QTD_LINHAS AS NVARCHAR(10)) + N' / ' + CAST(m.QTD_ATUAL AS NVARCHAR(10))
                                                + N'</td><td align="right">' + FORMAT(m.SALDO_FINAL, 'N2', 'pt-BR') + N' / ' + FORMAT(m.SALDO_ATUAL, 'N2', 'pt-BR') + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                                     WITHIN GROUP (ORDER BY m.DT_ATE, m.EMPRESA)
                              FROM #Mudou m)
                           + N'</table><p>O que fazer: confira em <b>Financeiro › Livro caixa contábil</b> (aba Entregas) e, se for o caso, '
                           + N'gere de novo e reenvie o livro do período ao contador. Cada entrega é avisada uma vez só.</p>';
                SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Livro caixa contábil mudou depois de entregue', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
                SET @Assunto = LEFT(@Sistema + N' - Livro caixa contábil mudou depois de entregue (' + CAST(@Qtd AS NVARCHAR(10)) + N')', 400);
                SET @Chave   = N'LIVRO_ENTREGA_' + CONVERT(NVARCHAR(8), @Hoje, 112)
                             + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
                EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'LIVRO_ENTREGA_AVISO',
                     @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;

                IF @bRunLocal = 0
                    UPDATE e SET e.DT_AVISO_DESATUALIZADA = SYSDATETIME()
                    FROM FIN.Livro_Entrega e INNER JOIN #Mudou m ON m.ID_LIVRO_ENTREGA = e.ID_LIVRO_ENTREGA
                    WHERE e.DT_AVISO_DESATUALIZADA IS NULL;
            END;
        END;

        -- P02f5: livro do mês anterior ainda não entregue, no dia limite (uma vez: a rotina roda uma vez por dia)
        SET @EtapaAtual = 'Pendentes';
        DECLARE @DiaLimite INT = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_ENTREGA_DIA_LIMITE'), 7);
        DECLARE @MesDe DATE = DATEADD(MONTH, -1, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1));
        DECLARE @MesAte DATE = EOMONTH(@MesDe);
        DECLARE @Pendentes NVARCHAR(MAX);
        IF @DiaLimite > 0 AND DAY(@Hoje) = @DiaLimite
        BEGIN
            SELECT @Pendentes = STRING_AGG(CAST(N'<li>' + SIS.fn_SIS_Texto_HTML(ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL)) + N'</li>' AS NVARCHAR(MAX)), N'')
                                WITHIN GROUP (ORDER BY ISNULL(NULLIF(em.NOME_FANTASIA, N''), em.RAZAO_SOCIAL))
            FROM CAD.Empresa em
            WHERE em.ATIVO = 1 AND em.LIVRO_CONTABIL = 1
              AND NOT EXISTS (SELECT 1 FROM FIN.Livro_Entrega e
                              WHERE e.SITUACAO = 'ENTREGUE' AND (e.ID_EMPRESA = em.ID_EMPRESA OR e.ID_EMPRESA IS NULL)
                                AND e.DT_DE <= @MesDe AND e.DT_ATE >= @MesAte);
            IF @Pendentes IS NOT NULL
            BEGIN
                SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_AVISO_GRUPO'), N''))));
                SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;
                IF @Para = N''
                    INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                    VALUES (@NomeProc, @EtapaAtual, 0, N'Aviso de livro caixa não entregue não enviado: o grupo de e-mail do parâmetro FIN_LIVRO_AVISO_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
                ELSE
                BEGIN
                    SET @Texto = N'<p>Hoje é dia ' + CAST(@DiaLimite AS NVARCHAR(2)) + N' e o <b>livro caixa contábil de '
                               + RIGHT(CONVERT(NVARCHAR(10), @MesDe, 103), 7) + N'</b> ainda não foi registrado como entregue ao contador para:</p><ul>'
                               + @Pendentes + N'</ul><p>O que fazer: em <b>Financeiro › Livro caixa contábil</b>, mostre o mês, confira e use a aba '
                               + N'<b>Entregas › Registrar / enviar ao contador</b> (em mãos ou por e-mail). O dia do aviso fica no parâmetro FIN_LIVRO_ENTREGA_DIA_LIMITE.</p>';
                    SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Livro caixa contábil ainda não entregue', 'ALERTA', @Texto, @NomeProc, @Grupo, 0);
                    SET @Assunto = LEFT(@Sistema + N' - Livro caixa de ' + RIGHT(CONVERT(NVARCHAR(10), @MesDe, 103), 7) + N' ainda não entregue', 400);
                    SET @Chave   = N'LIVRO_PENDENTE_' + CONVERT(NVARCHAR(6), @MesDe, 112)
                                 + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
                    EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'LIVRO_ENTREGA_AVISO',
                         @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
                END;
            END;
        END;

        DROP TABLE IF EXISTS #Mudou;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Mudou;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/Carga_CAD_Indice.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [CAD].[Indice] e [CAD].[Indice_Valor]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Índices de fábrica (P33a1): INCC-M (FGV, Dez/1992 = 1; reajuste
                durante a obra) e IGP-M (FGV; depois do habite-se, contrato,
                cláusula 7ª b). CASAS_CALCULO = 4 nos dois (v1.1; Renata, pergunta 2 do
                questionário P33a: o índice calculado leva 4 casas).
                Valores: a tabela do INCC-M 2026 enviada pela Renata em
                06/12/2026 (jan a nov, variação e número-índice, INFORMADO) e
                dez/2025 = 4.253,55 (deduzido do acumulado no ano e do grupo
                "Orion Dez2025" do Access, a confirmar). Só insere o que falta
                (regra 39): nunca sobrescreve o que a CMJ gravou.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
    v1.1 (07/12/2026) - P02f3a: CASAS_CALCULO = 4 (o número-índice que o sistema calcula,
                        como a Renata calcula à mão; questionário P33a, pergunta 2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO CAD.Indice (CODIGO, NOME, FONTE, CASAS_CALCULO, OBSERVACAO, SISTEMA, USUARIO_CRIACAO)
SELECT v.CODIGO, v.NOME, v.FONTE, v.CASAS, v.OBS, 1, N'instalacao'
FROM (VALUES
        ('INCC-M', N'INCC-M (Índice Nacional de Custo da Construção - Mercado)', N'FGV - IBRE', CAST(4 AS TINYINT),
         N'Número-índice Dez/1992 = 1. Reajuste das parcelas durante a obra (contrato, cláusula 7ª a).'),
        ('IGP-M', N'IGP-M (Índice Geral de Preços - Mercado)', N'FGV - IBRE', CAST(4 AS TINYINT),
         N'Reajuste depois da certidão de construção (habite-se), continuando o reajuste anterior (contrato, cláusula 7ª b).')
     ) v (CODIGO, NOME, FONTE, CASAS, OBS)
WHERE NOT EXISTS (SELECT 1 FROM CAD.Indice i WHERE i.CODIGO = v.CODIGO);

INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, VARIACAO_PERC, NUMERO_INDICE, ORIGEM, OBSERVACAO, USUARIO_CRIACAO)
SELECT i.ID_INDICE, v.MES, v.VAR, v.NUM, 'INFORMADO', v.OBS, N'instalacao'
FROM CAD.Indice i
CROSS JOIN (VALUES
        (CAST('2025-12-01' AS DATE), CAST(NULL AS DECIMAL(9,4)), CAST(4253.55 AS DECIMAL(18,6)), N'Deduzido (acumulado no ano de 2026 e grupo "Orion Dez2025" do Access); confirmar com a tabela da FGV.'),
        ('2026-01-01', 0.63, 4280.34, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-02-01', 0.34, 4294.90, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-03-01', 0.36, 4310.36, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-04-01', 1.04, 4355.18, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-05-01', 0.77, 4388.72, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-06-01', 0.85, 4426.02, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-07-01', 0.62, 4453.47, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-08-01', 0.85, 4491.32, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-09-01', 0.25, 4502.55, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-10-01', 0.35, 4518.31, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-11-01', 0.30, 4531.86, N'Tabela INCC-M 2026 da Renata (06/12/2026).')
     ) v (MES, VAR, NUM, OBS)
WHERE i.CODIGO = 'INCC-M'
  AND NOT EXISTS (SELECT 1 FROM CAD.Indice_Valor x WHERE x.ID_INDICE = i.ID_INDICE AND x.MES = v.MES);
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
    v2.7 (08/12/2026) - P02f5: FIN_LIVRO_ENTREGA_DIA_LIMITE (7).
    v2.6 (08/12/2026) - P02f3c (respostas da Renata, P33b e P35): FIN_LIVRO_AUTO_DESDE,
                        FIN_LIVRO_CONTRAPARTIDA(_TEXTO), FIN_LIVRO_SUPRIMENTO(_FORMAS,
                        _TEXTO): contrapartida e suprimento de caixa automáticos.
    v2.5 (07/12/2026) - P02f3b (respostas da Renata, questionário P33b):
                        FIN_LIVRO_INCLUI_SO_CONTABIL = N, FIN_LIVRO_PLANILHA_ARQUIVO
                        = POR_EMPRESA e FIN_LIVRO_PLANILHA_COLUNAS (as do Access).
    v2.4 (07/12/2026) - P02f3a (respostas da Renata, questionário P33a):
                        FIN_REAJUSTE_VENCIDAS = S (vencidas não pagas também
                        reajustam) e FIN_REAJUSTE_TIPO_PARCELA = ARRUMADO.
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
        ('FIN_REAJUSTE_VENCIDAS', N'S', 'SN',
         N'Reajuste das parcelas de venda: S = reajusta também as parcelas vencidas e não pagas (como o Access fazia); N = vencida fica com o valor do mês do vencimento (contrato, cláusula 7ª).', 1, N''),
        ('FIN_REAJUSTE_CASAS_FATOR', N'8', 'INTEIRO',
         N'Reajuste das parcelas de venda: casas decimais do fator (número-índice do mês ÷ número-índice da data-base). O valor da parcela fica sempre com 2 casas.', 1, N''),
        ('FIN_REAJUSTE_TIPO_PARCELA', N'ARRUMADO', 'TEXTO',
         N'Planilha das parcelas: ACCESS = tipo de parcela como veio do Access; ARRUMADO = nome padrão (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva) com o número.', 1, N'ACCESS;ARRUMADO'),
        ('FIN_LIVRO_MODO', N'INTEGRADOS', 'TEXTO',
         N'Livro caixa contábil: INTEGRADOS = como o "Extrato Movimento Contábil" do Access (só lançamentos com integração, empresa do lançamento, transferências só do lado do Caixa contábil); REAL = tudo o que passou nas contas da empresa (bate com o extrato do banco).', 1, N'INTEGRADOS;REAL'),
        ('FIN_LIVRO_CAIXA_CONTABIL', N'Caixa contábil', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): nome das contas que fazem o papel do caixa contábil (os antigos créditos e débitos soltos do Access); as transferências entram só do lado dessas contas.', 1, N''),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = só lançamentos de centros de custo marcados como contábeis (como as obras "Contábil" do Access); N = todos os centros.', 1, N''),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', N'N', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): N = só os de integração completa (os "só contábil" servem à relação das notas fiscais pelo valor integral; o livro mostra as parcelas quando pagas); S = os "só contábil" também entram.', 1, N''),
        ('FIN_LIVRO_MAX_DIAS', N'400', 'INTEIRO',
         N'Livro caixa contábil: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_LIVRO_ENTREGA_GRUPO', N'CONTABILIDADE', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail da contabilidade (Sistema › E-mails › Grupos de e-mail); quem já vem como destinatário no envio do livro pelo sistema.', 1, N''),
        ('FIN_LIVRO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail que recebe o aviso de livro alterado depois de entregue à contabilidade.', 1, N''),
        ('FIN_LIVRO_CONFERIR_MESES', N'12', 'INTEIRO',
         N'Livro caixa contábil: quantos meses para trás a rotina diária confere se alguma entrega ficou desatualizada.', 1, N''),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', N'POR_EMPRESA', 'TEXTO',
         N'Livro caixa contábil, planilha de todas as empresas: UNICO = um arquivo .xlsx com a aba Resumo e uma aba por empresa; POR_EMPRESA = um arquivo .xlsx por empresa (no download vêm juntos num .zip; no e-mail, um anexo por empresa).', 1, N'UNICO;POR_EMPRESA'),
        ('FIN_LIVRO_PLANILHA_COLUNAS', N'DATA,HISTORICO_PADRAO,DOCUMENTO,COMPLEMENTO,PARCEIRO,DEBITO,CREDITO', 'TEXTO',
         N'Livro caixa contábil: colunas da planilha de cada empresa, na ordem, separadas por vírgula. Podem ser: DATA (data do pagamento), CONTA, HISTORICO_PADRAO (histórico), DOCUMENTO, COMPLEMENTO (texto do lançamento), PARCELA, PARCEIRO, PLANO, CODIGO_CONTABIL, CENTRO, DEBITO (saída), CREDITO (entrada), SALDO. Padrão = as do Access.', 1, N''),
        ('FIN_LIVRO_AUTO_DESDE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): a partir desta data (AAAA-MM-DD; na CMJ, o dia da virada) o sistema gera sozinho a contrapartida dos pagamentos feitos pelo banco e o suprimento de caixa dos pagamentos sem nota fiscal. Antes dela valem os lançamentos manuais da migração. Vazio = não gera.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA', N'S', 'SN',
         N'Livro caixa contábil: S = cada pagamento que entra no livro, feito por conta de banco, ganha uma entrada do mesmo valor (contrapartida: o dinheiro saiu do banco, não do caixa). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', N'Pagamento pelo banco', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de contrapartida (o sistema acrescenta a conta do banco).', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO', N'S', 'SN',
         N'Livro caixa contábil: S = pagamento sem integração contábil (sem nota fiscal) feito por conta de banco nas formas de FIN_LIVRO_SUPRIMENTO_FORMAS entra no livro como suprimento de caixa (uma linha por pagamento, com o nº do cheque). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', N'CHEQUE,CARTAO', 'TEXTO',
         N'Livro caixa contábil: formas de pagamento que viram suprimento de caixa, separadas por vírgula (CHEQUE, CARTAO = saque com cartão, DINHEIRO, PIX, TED, DOC, DEBITO, BOLETO, OUTRA).', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', N'Suprimento de caixa', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de suprimento de caixa (o sistema acrescenta a conta do banco e o nº do cheque).', 1, N''),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', N'7', 'INTEIRO',
         N'Livro caixa contábil: neste dia do mês, se o livro do mês anterior de alguma empresa que vai para a contabilidade ainda não foi registrado como entregue, sai um e-mail de aviso (grupo FIN_LIVRO_AVISO_GRUPO). 0 = não avisa.', 1, N'')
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

PRINT N'Pacote p02f3 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
