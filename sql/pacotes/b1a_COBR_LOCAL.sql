/*******************************************************************************
  Pacote      : B1a - boleto Sicredi: convenio, nosso numero, codigo de barras e linha digitavel (schema COBR, telas COB-0001 e COB-0002 desligadas); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 22/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p29d ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/local/B1_Convenios_CMJ.sql, sql/testes/COBR/B1a_Homologacao_Convenio.sql, P34a, P30 e 02d.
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
-- Arquivo: sql/objetos/COBR/COBR.Convenio.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Convenio]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Convênio de cobrança do Sicredi, um por conta corrente (a empresa
                vem da conta). Boleto Sicredi, 3.6, módulo B1a.
                CANAL: por onde o boleto vai ao banco (CNAB240 = arquivo, API); o
                boleto, as telas, o PDF e o e-mail são os mesmos.
                SITUACAO: DESLIGADO (não emite), HOMOLOGACAO (emite boleto de
                conferência do banco, sem valor), PRODUCAO (só com DT_HOMOLOGACAO).
                BYTE_CNAB / BYTE_API: byte de geração do nosso número (2 a 9; o 1 é
                da cooperativa), diferente por canal para nunca repetir número.
                MULTA_PERC / JUROS_MES_PERC vazios = parâmetros FIN_BAIXA_MULTA_PERC
                e FIN_BAIXA_JUROS_MES_PERC (nº 44 e nº 41).
                ESPECIE: sigla do Sicredi (DMI, DSI, NP, RC, ND, OS); vazia só com o
                convênio desligado (quem define é o contador).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Convenio]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Convenio]
    (
        ID_CONVENIO          INT            IDENTITY(1,1) NOT NULL,
        ID_CONTA             INT            NOT NULL,
        COOPERATIVA          CHAR(4)        NOT NULL,
        POSTO                CHAR(2)        NOT NULL,
        BENEFICIARIO         CHAR(5)        NOT NULL,
        CANAL                VARCHAR(10)    NOT NULL CONSTRAINT DF_Convenio_CANAL          DEFAULT ('CNAB240'),
        SITUACAO             VARCHAR(12)    NOT NULL CONSTRAINT DF_Convenio_SITUACAO       DEFAULT ('DESLIGADO'),
        BYTE_CNAB            TINYINT        NOT NULL CONSTRAINT DF_Convenio_BYTE_CNAB      DEFAULT (2),
        BYTE_API             TINYINT        NOT NULL CONSTRAINT DF_Convenio_BYTE_API       DEFAULT (3),
        HIBRIDO              BIT            NOT NULL CONSTRAINT DF_Convenio_HIBRIDO        DEFAULT (1),
        ESPECIE              VARCHAR(3)     NOT NULL CONSTRAINT DF_Convenio_ESPECIE        DEFAULT (''),
        ACEITE               BIT            NOT NULL CONSTRAINT DF_Convenio_ACEITE         DEFAULT (0),
        MULTA_PERC           DECIMAL(9,4)   NULL,
        JUROS_MES_PERC       DECIMAL(9,4)   NULL,
        INSTRUCAO            NVARCHAR(400)  NOT NULL CONSTRAINT DF_Convenio_INSTRUCAO      DEFAULT (N''),
        DT_HOMOLOGACAO       DATE           NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Convenio_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Convenio_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Convenio              PRIMARY KEY CLUSTERED (ID_CONVENIO),
        CONSTRAINT UQ_Convenio_CONTA        UNIQUE (ID_CONTA),
        CONSTRAINT UQ_Convenio_BENEFICIARIO UNIQUE (COOPERATIVA, POSTO, BENEFICIARIO),
        CONSTRAINT FK_Convenio_Conta        FOREIGN KEY (ID_CONTA) REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Convenio_CODIGOS      CHECK (COOPERATIVA NOT LIKE '%[^0-9]%' AND POSTO NOT LIKE '%[^0-9]%' AND BENEFICIARIO NOT LIKE '%[^0-9]%'),
        CONSTRAINT CK_Convenio_CANAL        CHECK (CANAL IN ('CNAB240', 'API')),
        CONSTRAINT CK_Convenio_SITUACAO     CHECK (SITUACAO IN ('DESLIGADO', 'HOMOLOGACAO', 'PRODUCAO')),
        CONSTRAINT CK_Convenio_BYTES        CHECK (BYTE_CNAB BETWEEN 2 AND 9 AND BYTE_API BETWEEN 2 AND 9 AND BYTE_CNAB <> BYTE_API),
        CONSTRAINT CK_Convenio_ESPECIE      CHECK (ESPECIE IN ('', 'DMI', 'DSI', 'NP', 'RC', 'ND', 'OS') AND (ESPECIE <> '' OR SITUACAO = 'DESLIGADO')),
        CONSTRAINT CK_Convenio_ENCARGOS     CHECK (ISNULL(MULTA_PERC, 0) BETWEEN 0 AND 20 AND ISNULL(JUROS_MES_PERC, 0) BETWEEN 0 AND 20),
        CONSTRAINT CK_Convenio_PRODUCAO     CHECK (SITUACAO <> 'PRODUCAO' OR DT_HOMOLOGACAO IS NOT NULL)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Nosso_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Nosso_Numero]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Último sequencial do nosso número por convênio, ano e byte de geração
                (boleto Sicredi, B1a). Formato AA/BXXXXX-D: o sequencial vai de 1 a
                99999 e recomeça a cada ano. Só anda para a frente: número cancelado
                não volta. Leitura e incremento atômicos (regra 23).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Nosso_Numero]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Nosso_Numero]
    (
        ID_NOSSO_NUMERO      INT            IDENTITY(1,1) NOT NULL,
        ID_CONVENIO          INT            NOT NULL,
        ANO                  SMALLINT       NOT NULL,
        BYTE_GERACAO         TINYINT        NOT NULL,
        ULTIMO_NUMERO        INT            NOT NULL CONSTRAINT DF_Nosso_Numero_ULTIMO DEFAULT (0),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Nosso_Numero_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Nosso_Numero_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Nosso_Numero          PRIMARY KEY CLUSTERED (ID_NOSSO_NUMERO),
        CONSTRAINT UQ_Nosso_Numero_CONVENIO UNIQUE (ID_CONVENIO, ANO, BYTE_GERACAO),
        CONSTRAINT FK_Nosso_Numero_Convenio FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT CK_Nosso_Numero_BYTE     CHECK (BYTE_GERACAO BETWEEN 2 AND 9),
        CONSTRAINT CK_Nosso_Numero_ULTIMO   CHECK (ULTIMO_NUMERO BETWEEN 0 AND 99999)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Modulo11.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Modulo11]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Dígito verificador módulo 11 do Sicredi (manual CNAB 240 v2.9, itens
                4.5, 10.4 e 10.5): pesos de 2 a 9 da direita para a esquerda; dígito =
                11 - resto. Resultado maior que 9: 0 no nosso número e no campo livre
                (@CodigoBarras = 0) ou 1 no dígito geral do código de barras (= 1).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).

  Homologação (LOCAL):
    -- SELECT COBR.fn_COBR_Modulo11('0165020062307200003', 0);  -- 1 (exemplo do manual)
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Modulo11] (@Digitos VARCHAR(60), @CodigoBarras BIT)
RETURNS CHAR(1)
AS
BEGIN
    DECLARE @Soma INT, @Dv INT;

    IF ISNULL(@Digitos, '') = '' OR @Digitos LIKE '%[^0-9]%' RETURN '';

    SELECT @Soma = SUM((ASCII(SUBSTRING(@Digitos, LEN(@Digitos) + 1 - n.N, 1)) - 48) * (2 + (n.N - 1) % 8))
    FROM (SELECT d.D * 10 + u.U + 1 AS N
          FROM (VALUES (0),(1),(2),(3),(4),(5)) d (D)
          CROSS JOIN (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) u (U)) n
    WHERE n.N <= LEN(@Digitos);

    SET @Dv = 11 - @Soma % 11;
    IF @Dv > 9 SET @Dv = CASE WHEN @CodigoBarras = 1 THEN 1 ELSE 0 END;

    RETURN CONVERT(CHAR(1), @Dv);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Modulo10.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Modulo10]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Dígito verificador módulo 10 dos campos 1, 2 e 3 da linha digitável
                (manual CNAB 240 v2.9, item 10.9.3): pesos 2 e 1 da direita para a
                esquerda, somando os algarismos de cada produto.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).

  Homologação (LOCAL):
    -- SELECT COBR.fn_COBR_Modulo10('0000310165');  -- 6 (exemplo do manual)
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Modulo10] (@Digitos VARCHAR(20))
RETURNS CHAR(1)
AS
BEGIN
    DECLARE @Soma INT;

    IF ISNULL(@Digitos, '') = '' OR @Digitos LIKE '%[^0-9]%' RETURN '';

    SELECT @Soma = SUM(p.P / 10 + p.P % 10)
    FROM (SELECT (ASCII(SUBSTRING(@Digitos, LEN(@Digitos) + 1 - n.N, 1)) - 48) * CASE WHEN n.N % 2 = 1 THEN 2 ELSE 1 END AS P
          FROM (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17),(18),(19),(20)) n (N)
          WHERE n.N <= LEN(@Digitos)) p;

    RETURN CONVERT(CHAR(1), (10 - @Soma % 10) % 10);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Nosso_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Nosso_Numero]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Nosso número do Sicredi com 9 dígitos, AABXXXXXD (sem barra e hífen):
                ano com 2 dígitos, byte de geração, sequencial com 5 e o dígito módulo
                11 de cooperativa + posto + beneficiário + ano + byte + sequencial.
                Vazio quando algum dado é inválido.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).

  Homologação (LOCAL):
    -- SELECT COBR.fn_COBR_Nosso_Numero('0165', '02', '00623', 2007, 2, 3);  -- 072000031 (exemplo do manual)
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Nosso_Numero] (@Cooperativa CHAR(4), @Posto CHAR(2), @Beneficiario CHAR(5), @Ano SMALLINT, @Byte TINYINT, @Sequencial INT)
RETURNS VARCHAR(9)
AS
BEGIN
    DECLARE @Base VARCHAR(8), @Dv CHAR(1);

    IF @Byte NOT BETWEEN 1 AND 9 OR @Sequencial NOT BETWEEN 0 AND 99999 OR @Ano NOT BETWEEN 2000 AND 2099 RETURN '';

    SET @Base = RIGHT(CONVERT(VARCHAR(4), @Ano), 2) + CONVERT(CHAR(1), @Byte) + RIGHT('00000' + CONVERT(VARCHAR(5), @Sequencial), 5);
    SET @Dv   = COBR.fn_COBR_Modulo11(@Cooperativa + @Posto + @Beneficiario + @Base, 0);

    RETURN CASE WHEN @Dv = '' OR @Base IS NULL THEN '' ELSE @Base + @Dv END;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Boleto_Codigo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Codigo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Código de barras (44) e linha digitável (47, só dígitos) do boleto
                Sicredi (manual CNAB 240 v2.9, itens 10.2 a 10.9):
                748 9 DV fator(4) valor(10) campo livre(25); campo livre = 1 (com
                registro) + 1 (carteira simples) + nosso número + cooperativa + posto +
                beneficiário + 1 (há valor) + 0 + dígito módulo 11.
                Fator de vencimento: dias desde 07/10/1997; depois de 9999
                (21/02/2025) volta a 1000 em 22/02/2025.
                O exemplo impresso no item 10.9.3 do manual é de cobrança antiga (tipo
                3, sem registro); a mesma conta reproduz aquele exemplo com o tipo 3.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Boleto_Codigo('072000031', '0165', '02', '00623', 150.35, '2007-12-20');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Codigo] (@NossoNumero VARCHAR(9), @Cooperativa CHAR(4), @Posto CHAR(2), @Beneficiario CHAR(5), @Valor DECIMAL(18,2), @Vencimento DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT CAST(b.CODIGO AS VARCHAR(44)) AS CODIGO_BARRAS,
           CAST('7489' + LEFT(l.CAMPO, 5)          + COBR.fn_COBR_Modulo10('7489' + LEFT(l.CAMPO, 5))
                + SUBSTRING(l.CAMPO, 6, 10)        + COBR.fn_COBR_Modulo10(SUBSTRING(l.CAMPO, 6, 10))
                + SUBSTRING(l.CAMPO, 16, 10)       + COBR.fn_COBR_Modulo10(SUBSTRING(l.CAMPO, 16, 10))
                + SUBSTRING(b.CODIGO, 5, 1) + f.FATOR_VALOR AS VARCHAR(47)) AS LINHA_DIGITAVEL
    FROM (SELECT '11' + @NossoNumero + @Cooperativa + @Posto + @Beneficiario + '10' AS BASE) x
    CROSS APPLY (SELECT x.BASE + COBR.fn_COBR_Modulo11(x.BASE, 0) AS CAMPO) l
    CROSS APPLY (SELECT CONVERT(VARCHAR(4), CASE WHEN DATEDIFF(DAY, '19971007', @Vencimento) <= 9999 THEN DATEDIFF(DAY, '19971007', @Vencimento)
                                                 ELSE (DATEDIFF(DAY, '19971007', @Vencimento) - 1000) % 9000 + 1000 END)
                        + RIGHT('0000000000' + CONVERT(VARCHAR(20), CONVERT(BIGINT, @Valor * 100)), 10) AS FATOR_VALOR) f
    CROSS APPLY (SELECT '7489' + COBR.fn_COBR_Modulo11('7489' + f.FATOR_VALOR + l.CAMPO, 1) + f.FATOR_VALOR + l.CAMPO AS CODIGO) b
    WHERE LEN(@NossoNumero) = 9 AND @Valor > 0 AND @Valor <= 99999999.99 AND @Vencimento >= '20000703'
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Convênios de cobrança com a empresa, a conta e o último nosso número
                do ano (por byte do canal em uso). Um por linha; @IdConvenio limita a um.
                Permissão: VER em COBR_CONVENIO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Listar]
    @IdUsuario   INT,
    @IdConvenio  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SELECT v.ID_CONVENIO, v.ID_CONTA, c.DESCRICAO AS CONTA, c.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, e.CNPJ,
           v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, v.CANAL, v.SITUACAO, v.BYTE_CNAB, v.BYTE_API, v.HIBRIDO, v.ESPECIE, v.ACEITE,
           v.MULTA_PERC, v.JUROS_MES_PERC,
           ISNULL(v.MULTA_PERC, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0))         AS MULTA_EFETIVA,
           ISNULL(v.JUROS_MES_PERC, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0)) AS JUROS_EFETIVO,
           v.INSTRUCAO, v.DT_HOMOLOGACAO, ISNULL(n.ULTIMO_NUMERO, 0) AS ULTIMO_NUMERO
    FROM COBR.Convenio v WITH (NOLOCK)
    INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
    LEFT  JOIN COBR.Nosso_Numero n WITH (NOLOCK) ON n.ID_CONVENIO = v.ID_CONVENIO AND n.ANO = YEAR(SYSDATETIME())
                                                AND n.BYTE_GERACAO = CASE v.CANAL WHEN 'API' THEN v.BYTE_API ELSE v.BYTE_CNAB END
    WHERE SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 1
      AND (@IdConvenio IS NULL OR v.ID_CONVENIO = @IdConvenio)
    ORDER BY EMPRESA, c.DESCRICAO;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Inclui (@IdConvenio NULL) ou altera um convênio de cobrança do Sicredi.
                Recusa: conta que não é corrente ativa do banco 748; códigos fora do
                tamanho; conta ou beneficiário já usados em outro convênio; bytes
                iguais ou fora de 2 a 9; ligar sem espécie, sem CNPJ válido ou sem
                endereço da empresa; PRODUCAO sem a data da homologação; mudar conta,
                cooperativa, posto ou beneficiário de convênio que já tem boleto.
                Permissão: INCLUIR ou ALTERAR em COBR_CONVENIO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Gravar]
    @IdUsuario      INT,
    @IdConvenio     INT            = NULL,
    @IdConta        INT            = NULL,
    @Cooperativa    VARCHAR(10)    = NULL,
    @Posto          VARCHAR(10)    = NULL,
    @Beneficiario   VARCHAR(10)    = NULL,
    @Canal          VARCHAR(10)    = 'CNAB240',
    @Situacao       VARCHAR(12)    = 'DESLIGADO',
    @ByteCnab       TINYINT        = 2,
    @ByteApi        TINYINT        = 3,
    @Hibrido        BIT            = 1,
    @Especie        VARCHAR(3)     = '',
    @Aceite         BIT            = 0,
    @MultaPerc      DECIMAL(9,4)   = NULL,
    @JurosMesPerc   DECIMAL(9,4)   = NULL,
    @Instrucao      NVARCHAR(400)  = N'',
    @DtHomologacao  DATE           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Convenio_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Banco      VARCHAR(10);
    DECLARE @TipoConta  VARCHAR(10);
    DECLARE @EmpresaOk  BIT = 0;

    BEGIN TRY
        SET @Cooperativa  = RIGHT('0000' + LTRIM(RTRIM(ISNULL(@Cooperativa, ''))), CASE WHEN LEN(LTRIM(RTRIM(ISNULL(@Cooperativa, '')))) BETWEEN 1 AND 4 THEN 4 ELSE 10 END);
        SET @Posto        = LTRIM(RTRIM(ISNULL(@Posto, '')));
        SET @Beneficiario = RIGHT('00000' + LTRIM(RTRIM(ISNULL(@Beneficiario, ''))), CASE WHEN LEN(LTRIM(RTRIM(ISNULL(@Beneficiario, '')))) BETWEEN 1 AND 5 THEN 5 ELSE 10 END);
        SET @Canal        = UPPER(LTRIM(RTRIM(ISNULL(@Canal, ''))));
        SET @Situacao     = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Especie      = UPPER(LTRIM(RTRIM(ISNULL(@Especie, ''))));
        SET @Instrucao    = LTRIM(RTRIM(ISNULL(@Instrucao, N'')));

        SELECT @TipoConta = c.TIPO, @Banco = b.CODIGO,
               @EmpresaOk = CASE WHEN d.VALIDO = 1 AND LEN(e.CNPJ) = 14 AND e.LOGRADOURO <> N'' AND e.CIDADE <> N'' AND LEN(e.UF) = 2 THEN 1 ELSE 0 END
        FROM BANCO.Conta c
        INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
        LEFT  JOIN BANCO.Banco b ON b.ID_BANCO = c.ID_BANCO
        CROSS APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) d
        WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', CASE WHEN @IdConvenio IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar convênios de cobrança.';
        IF @Recusa = N'' AND @IdConvenio IS NOT NULL AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio)
            SET @Recusa = N'Convênio não encontrado.';
        IF @Recusa = N'' AND (ISNULL(@TipoConta, '') <> 'CORRENTE' OR ISNULL(@Banco, '') <> '748')
            SET @Recusa = N'Escolha uma conta corrente ativa do Sicredi (banco 748).';
        IF @Recusa = N'' AND (LEN(@Cooperativa) <> 4 OR @Cooperativa LIKE '%[^0-9]%')
            SET @Recusa = N'Cooperativa: informe os 4 números (ex.: 0217).';
        IF @Recusa = N'' AND (LEN(@Posto) <> 2 OR @Posto LIKE '%[^0-9]%')
            SET @Recusa = N'Posto: informe os 2 números (ex.: 55).';
        IF @Recusa = N'' AND (LEN(@Beneficiario) <> 5 OR @Beneficiario LIKE '%[^0-9]%')
            SET @Recusa = N'Código do beneficiário: informe os 5 números, sem o posto e sem o dígito da conta.';
        IF @Recusa = N'' AND @Canal NOT IN ('CNAB240', 'API')
            SET @Recusa = N'Canal inválido: escolha CNAB 240 (arquivo) ou API.';
        IF @Recusa = N'' AND @Situacao NOT IN ('DESLIGADO', 'HOMOLOGACAO', 'PRODUCAO')
            SET @Recusa = N'Situação inválida.';
        IF @Recusa = N'' AND (ISNULL(@ByteCnab, 0) NOT BETWEEN 2 AND 9 OR ISNULL(@ByteApi, 0) NOT BETWEEN 2 AND 9 OR @ByteCnab = @ByteApi)
            SET @Recusa = N'Byte do nosso número: use de 2 a 9, diferente em cada canal.';
        IF @Recusa = N'' AND @Especie NOT IN ('', 'DMI', 'DSI', 'NP', 'RC', 'ND', 'OS')
            SET @Recusa = N'Espécie do documento inválida.';
        IF @Recusa = N'' AND (ISNULL(@MultaPerc, 0) NOT BETWEEN 0 AND 20 OR ISNULL(@JurosMesPerc, 0) NOT BETWEEN 0 AND 20)
            SET @Recusa = N'Multa e juros: informe de 0 a 20%.';
        IF @Recusa = N'' AND @Situacao <> 'DESLIGADO' AND @Especie = ''
            SET @Recusa = N'Antes de ligar o convênio, informe a espécie do documento (confirme com o contador).';
        IF @Recusa = N'' AND @Situacao <> 'DESLIGADO' AND @EmpresaOk = 0
            SET @Recusa = N'Antes de ligar o convênio, preencha CNPJ, endereço, cidade e UF da empresa (Cadastros › Empresas).';
        IF @Recusa = N'' AND @Situacao = 'PRODUCAO' AND @DtHomologacao IS NULL
            SET @Recusa = N'Só passa para produção depois que o Sicredi aprovar a homologação: informe a data.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO <> ISNULL(@IdConvenio, 0)
                                       AND (v.ID_CONTA = @IdConta OR (v.COOPERATIVA = @Cooperativa AND v.POSTO = @Posto AND v.BENEFICIARIO = @Beneficiario)))
            SET @Recusa = N'Já existe um convênio com esta conta ou com este beneficiário.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM COBR.Convenio v
                                     WHERE v.ID_CONVENIO = @IdConvenio
                                       AND (v.ID_CONTA <> @IdConta OR v.COOPERATIVA <> @Cooperativa OR v.POSTO <> @Posto OR v.BENEFICIARIO <> @Beneficiario)
                                       AND EXISTS (SELECT 1 FROM COBR.Nosso_Numero n WHERE n.ID_CONVENIO = v.ID_CONVENIO AND n.ULTIMO_NUMERO > 0))
            SET @Recusa = N'Este convênio já numerou boletos: a conta e os códigos do Sicredi não podem mudar.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        IF @IdConvenio IS NULL
        BEGIN
            INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, SITUACAO, BYTE_CNAB, BYTE_API, HIBRIDO, ESPECIE, ACEITE,
                                       MULTA_PERC, JUROS_MES_PERC, INSTRUCAO, DT_HOMOLOGACAO, USUARIO_CRIACAO)
            VALUES (@IdConta, @Cooperativa, @Posto, @Beneficiario, @Canal, @Situacao, @ByteCnab, @ByteApi, ISNULL(@Hibrido, 1), @Especie, ISNULL(@Aceite, 0),
                    @MultaPerc, @JurosMesPerc, @Instrucao, @DtHomologacao, @Usuario);
            SET @IdConvenio = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE v
               SET v.ID_CONTA = @IdConta, v.COOPERATIVA = @Cooperativa, v.POSTO = @Posto, v.BENEFICIARIO = @Beneficiario, v.CANAL = @Canal,
                   v.SITUACAO = @Situacao, v.BYTE_CNAB = @ByteCnab, v.BYTE_API = @ByteApi, v.HIBRIDO = ISNULL(@Hibrido, 1), v.ESPECIE = @Especie,
                   v.ACEITE = ISNULL(@Aceite, 0), v.MULTA_PERC = @MultaPerc, v.JUROS_MES_PERC = @JurosMesPerc, v.INSTRUCAO = @Instrucao,
                   v.DT_HOMOLOGACAO = @DtHomologacao, v.DT_ALTERACAO = SYSDATETIME(), v.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Convenio v
            WHERE v.ID_CONVENIO = @IdConvenio;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Convênio gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o convênio. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Nosso_Numero_Ajustar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Nosso_Numero_Ajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Informa o último nosso número já usado num ano e byte (resposta da
                cooperativa), para o SisCMJ continuar dali. Só anda para a frente:
                voltar repetiria número. Permissão: ALTERAR em COBR_CONVENIO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (convênio).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Nosso_Numero_Ajustar]
    @IdUsuario     INT,
    @IdConvenio    INT,
    @Ano           SMALLINT,
    @Byte          TINYINT,
    @UltimoNumero  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Nosso_Numero_Ajustar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Atual      INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para alterar convênios de cobrança.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio)
            SET @Recusa = N'Convênio não encontrado.';
        IF @Recusa = N'' AND ISNULL(@Ano, 0) NOT BETWEEN YEAR(SYSDATETIME()) AND YEAR(SYSDATETIME()) + 1
            SET @Recusa = N'Informe o ano atual ou o próximo.';
        IF @Recusa = N'' AND ISNULL(@Byte, 0) NOT BETWEEN 2 AND 9
            SET @Recusa = N'Byte do nosso número: use de 2 a 9.';
        IF @Recusa = N'' AND ISNULL(@UltimoNumero, -1) NOT BETWEEN 0 AND 99999
            SET @Recusa = N'Informe só o sequencial (5 números, sem o ano, o byte e o dígito).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;

            SELECT @Atual = n.ULTIMO_NUMERO FROM COBR.Nosso_Numero n WITH (UPDLOCK, HOLDLOCK)
            WHERE n.ID_CONVENIO = @IdConvenio AND n.ANO = @Ano AND n.BYTE_GERACAO = @Byte;

            IF @Atual IS NULL
                INSERT INTO COBR.Nosso_Numero (ID_CONVENIO, ANO, BYTE_GERACAO, ULTIMO_NUMERO, USUARIO_CRIACAO) VALUES (@IdConvenio, @Ano, @Byte, @UltimoNumero, @Usuario);
            ELSE IF @UltimoNumero < @Atual
                SET @Recusa = N'O último número já é ' + CONVERT(NVARCHAR(10), @Atual) + N': não dá para voltar, porque repetiria nosso número.';
            ELSE
                UPDATE n SET n.ULTIMO_NUMERO = @UltimoNumero, n.DT_ALTERACAO = SYSDATETIME(), n.USUARIO_ALTERACAO = @Usuario
                FROM COBR.Nosso_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.ANO = @Ano AND n.BYTE_GERACAO = @Byte;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Numeração gravada.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a numeração. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/Carga_COBR_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga das telas da Cobrança em [SIS].[Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Telas do módulo COBR e as ações de cada uma. Nascem desligadas; as
                páginas são feitas no módulo B5. Idempotente.
                Em Boletos: INCLUIR = emitir; CANCELAR = cancelar ou pedir a baixa.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'COBR_BOLETO', N'Boletos', 'TELA', 'cob/boletos.html', 10, 0, 0, 'COBR.Boleto'
FROM SIS.Modulo m
WHERE m.CODIGO = 'COBR'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'COBR_BOLETO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('CANCELAR'), ('IMPRIMIR'), ('EXPORTAR'), ('ENVIAR'), ('IMPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'COBR_BOLETO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'COBR_CONVENIO', N'Convênios de cobrança', 'TELA', 'cob/convenios.html', 20, 0, 0, 'COBR.Convenio'
FROM SIS.Modulo m
WHERE m.CODIGO = 'COBR'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'COBR_CONVENIO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'COBR_CONVENIO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Codigo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do código curto das telas (P34)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 07/12/2026
  Descrição   : Fonte ÚNICA do código curto de cada tela e ficha (prefixo do
                módulo + 4 dígitos, ex.: FIN-0036), pedido P34 do Celso, para
                os usuários se referirem a uma tela ("ponha um filtro de data
                na FIN-0008") e abrirem a tela pela busca do topo, como a
                transação do SAP.
                Regras:
                  - o código é FIXO: uma vez dado, nunca muda nem é
                    reaproveitado (tela ou ficha que sair fica desativada e
                    continua com ele); por isso a carga só preenche o que está
                    vazio e PARA com erro se o banco tiver outro código;
                  - numeração por módulo, na ordem do menu, com a ficha logo
                    depois da sua lista; tela nova recebe o próximo número
                    livre do módulo (o teste P34a mostra qual é);
                  - TODA tela nova (SIS.Item TIPO = 'TELA') e toda ficha nova
                    entram AQUI, no mesmo pacote que cria a tela: a
                    conferência do fim para a instalação se faltar código.
                Prefixos (SIS.Modulo.PREFIXO_TELA, só preenche vazio): CAD,
                IMB, VEN, FIN, COM, BCO (BANCO, decisão do Celso 07/12/2026),
                COB, OBR, GER, SIS.
                A tela MIG_CASOS só existe onde a migração roda; o código dela
                também é dado pela Carga_MIG_Tela_Casos (v1.1).
                No MASTER, vai depois de todas as cargas de telas (montar_master,
                ESPECIAL 9.8).

  Changelog:
    v1.0 (07/12/2026) - Criação (P34a).
    v1.1 (13/12/2026) - P39b: FIN_CUSTO = FIN-0011.
    v1.2 (13/12/2026) - P44b: FIN_NOTAS_FISCAIS = FIN-0012.
    v1.3 (13/12/2026) - P44e: ficha Valor atualizado das parcelas = FIN-0013.
    v1.4 (19/12/2026) - R16: FIN_RECEITAS_RECEBIDAS = FIN-0014.
    v1.5 (19/12/2026) - R10: FIN_APLICACOES = FIN-0015.
    v1.6 (22/12/2026) - B1a: COBR_BOLETO = COB-0001 e COBR_CONVENIO = COB-0002.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* 1. Prefixo das telas de cada módulo (só preenche o que está vazio). */
UPDATE m
   SET m.PREFIXO_TELA      = v.PREFIXO,
       m.DT_ALTERACAO      = SYSDATETIME(),
       m.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Modulo m
INNER JOIN (VALUES (CAST('CAD' AS VARCHAR(10)), CAST('CAD' AS VARCHAR(5))),
                   ('IMOB', 'IMB'), ('VENDA', 'VEN'), ('FIN', 'FIN'), ('COMP', 'COM'),
                   ('BANCO', 'BCO'), ('COBR', 'COB'), ('OBRA', 'OBR'), ('GER', 'GER'), ('SIS', 'SIS')
           ) v (MODULO, PREFIXO) ON v.MODULO = m.CODIGO
WHERE m.PREFIXO_TELA = '';
GO

/* 2. Telas do menu. */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Tela;
SELECT v.CODIGO, v.CODIGO_CURTO
INTO #Tela
FROM (VALUES
        -- Cadastros
        (CAST('CAD_EMPRESA' AS VARCHAR(40)), CAST('CAD-0001' AS VARCHAR(10))),
        ('CAD_PESSOA',          'CAD-0003'),
        ('CAD_PARCEIRO_TIPO',   'CAD-0005'),
        ('CAD_CENTRO_CUSTO',    'CAD-0006'),
        ('CAD_PLANO_CONTA',     'CAD-0008'),
        ('CAD_FERIADO',         'CAD-0009'),
        ('CAD_INDICE',          'CAD-0010'),
        -- Financeiro
        ('FIN_AGENDA',          'FIN-0001'),
        ('FIN_PAGAR',           'FIN-0002'),
        ('FIN_RECEBER',         'FIN-0003'),
        ('FIN_OCORRENCIA',      'FIN-0005'),
        ('FIN_REAJUSTE',        'FIN-0007'),
        ('FIN_LIVRO_CAIXA',     'FIN-0008'),
        ('FIN_PENDENCIA_TIPO',  'FIN-0009'),
        ('FIN_ARQUIVO_MORTO',   'FIN-0010'),
        ('FIN_CUSTO',           'FIN-0011'),
        ('FIN_NOTAS_FISCAIS',   'FIN-0012'),
        ('FIN_RECEITAS_RECEBIDAS', 'FIN-0014'),
        ('FIN_APLICACOES',      'FIN-0015'),
        -- Bancos
        ('BANCO_CONTA',         'BCO-0001'),
        ('BANCO_BANCO',         'BCO-0003'),
        ('BANCO_TRANSFERENCIA', 'BCO-0004'),
        ('BANCO_EXTRATO',       'BCO-0005'),
        ('BANCO_CAIXA',         'BCO-0006'),
        ('BANCO_CONCILIACAO',   'BCO-0007'),
        -- Cobrança
        ('COBR_BOLETO',         'COB-0001'),
        ('COBR_CONVENIO',       'COB-0002'),
        -- Sistema
        ('SIS_LICENCA',         'SIS-0001'),
        ('SIS_PARAMETRO',       'SIS-0002'),
        ('SIS_PARAMETRO_USO',   'SIS-0003'),
        ('SIS_MODULO',          'SIS-0004'),
        ('SIS_ROTINA',          'SIS-0005'),
        ('SIS_INSTALACAO',      'SIS-0006'),
        ('SIS_AJUDA_GERAL',     'SIS-0007'),
        ('SIS_USUARIO',         'SIS-0008'),
        ('SIS_PERFIL',          'SIS-0010'),
        ('SIS_GRUPO_EMAIL',     'SIS-0012'),
        ('SIS_EMAIL_FILA',      'SIS-0013'),
        ('SIS_COMUNICADO',      'SIS-0014'),
        ('SIS_LOG_ERRO',        'SIS-0015'),
        ('SIS_AUDITORIA',       'SIS-0016'),
        ('SIS_LOTE',            'SIS-0017'),
        ('SIS_LIXEIRA',         'SIS-0018'),
        ('SIS_VERSOES',         'SIS-0019'),
        ('SIS_BACKUP',          'SIS-0020'),
        ('MIG_CASOS',           'SIS-0021')
     ) v (CODIGO, CODIGO_CURTO);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), i.CODIGO + ' (' + i.CODIGO_CURTO + ' no banco, ' + t.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Tela t
INNER JOIN SIS.Item i ON i.CODIGO = t.CODIGO
WHERE i.CODIGO_CURTO <> '' AND i.CODIGO_CURTO <> t.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Tela;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

UPDATE i
   SET i.CODIGO_CURTO      = t.CODIGO_CURTO,
       i.DT_ALTERACAO      = SYSDATETIME(),
       i.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item i
INNER JOIN #Tela t ON t.CODIGO = i.CODIGO
WHERE i.CODIGO_CURTO = ''
  AND i.TIPO = 'TELA';

DROP TABLE IF EXISTS #Tela;
GO

/* 3. Fichas (abertas pela lista; não estão no menu). */
SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Ficha;
SELECT v.MODULO, v.CODIGO_CURTO, v.NOME, v.CAMINHO, v.ITENS_LISTA
INTO #Ficha
FROM (VALUES
        (CAST('CAD' AS VARCHAR(10)), CAST('CAD-0002' AS VARCHAR(10)), CAST(N'Ficha da empresa' AS NVARCHAR(80)), CAST('cad/empresa.html' AS VARCHAR(200)), CAST('CAD_EMPRESA' AS VARCHAR(400))),
        ('CAD',   'CAD-0004', N'Ficha do parceiro',          'cad/pessoa.html',       'CAD_PESSOA'),
        ('CAD',   'CAD-0007', N'Ficha do centro de custo',   'cad/centro-custo.html', 'CAD_CENTRO_CUSTO'),
        ('FIN',   'FIN-0004', N'Ficha do lançamento',        'fin/lancamento.html',   'FIN_PAGAR,FIN_RECEBER'),
        ('FIN',   'FIN-0013', N'Valor atualizado das parcelas', 'fin/valor-atualizado.html', 'FIN_RECEBER'),
        ('FIN',   'FIN-0006', N'Ficha da ocorrência mensal', 'fin/ocorrencia.html',   'FIN_OCORRENCIA'),
        ('BANCO', 'BCO-0002', N'Ficha da conta bancária',    'banco/conta.html',      'BANCO_CONTA'),
        ('SIS',   'SIS-0009', N'Ficha do usuário',           'sis/usuario.html',      'SIS_USUARIO'),
        ('SIS',   'SIS-0011', N'Ficha do perfil',            'sis/perfil.html',       'SIS_PERFIL'),
        ('SIS',   'SIS-0022', N'Minhas preferências',        'sis/preferencias.html', '')
     ) v (MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA);

DECLARE @Conflito NVARCHAR(2000) = N'';
SELECT @Conflito = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), f.CAMINHO + ' (' + f.CODIGO_CURTO + ' no banco, ' + x.CODIGO_CURTO + ' na carga)'), N', '), N'')
FROM #Ficha x
INNER JOIN SIS.Item_Ficha f ON f.CAMINHO = x.CAMINHO
WHERE f.CODIGO_CURTO <> x.CODIGO_CURTO;

IF @Conflito <> N''
BEGIN
    DROP TABLE IF EXISTS #Ficha;
    SET @Conflito = N'Carga_SIS_Tela_Codigo: código curto já dado é fixo e não pode mudar: ' + @Conflito;
    THROW 50001, @Conflito, 1;
END;

INSERT INTO SIS.Item_Ficha (ID_MODULO, CODIGO_CURTO, NOME, CAMINHO, ITENS_LISTA, USUARIO_CRIACAO)
SELECT m.ID_MODULO, x.CODIGO_CURTO, x.NOME, x.CAMINHO, x.ITENS_LISTA, N'carga P34'
FROM #Ficha x
INNER JOIN SIS.Modulo m ON m.CODIGO = x.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CAMINHO = x.CAMINHO);

UPDATE f
   SET f.NOME              = x.NOME,
       f.ITENS_LISTA       = x.ITENS_LISTA,
       f.ATIVO             = 1,
       f.DT_ALTERACAO      = SYSDATETIME(),
       f.USUARIO_ALTERACAO = N'carga P34'
FROM SIS.Item_Ficha f
INNER JOIN #Ficha x ON x.CAMINHO = f.CAMINHO
WHERE f.NOME <> x.NOME OR f.ITENS_LISTA <> x.ITENS_LISTA OR f.ATIVO = 0;

DROP TABLE IF EXISTS #Ficha;
GO

/* 4. Conferência: toda tela com código, prefixo certo, nenhum código repetido. */
DECLARE @Falta NVARCHAR(2000) = N'';

SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), i.CODIGO), N', '), N'')
FROM SIS.Item i
WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND i.CODIGO_CURTO = '';
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: tela sem código curto (incluir na carga): ' + @Falta;
    THROW 50001, @Falta, 1;
END;

WITH Codigos AS
(
    SELECT i.ID_MODULO, i.CODIGO_CURTO, CAST(i.CODIGO AS VARCHAR(200)) AS ORIGEM FROM SIS.Item i WHERE i.CODIGO_CURTO <> ''
    UNION ALL
    SELECT f.ID_MODULO, f.CODIGO_CURTO, f.CAMINHO FROM SIS.Item_Ficha f
)
SELECT @Falta = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), c.ORIGEM + ' = ' + c.CODIGO_CURTO), N', '), N'')
FROM Codigos c
INNER JOIN SIS.Modulo m ON m.ID_MODULO = c.ID_MODULO
WHERE m.PREFIXO_TELA = ''
   OR c.CODIGO_CURTO NOT LIKE m.PREFIXO_TELA + '-[0-9][0-9][0-9][0-9]'
   OR (SELECT COUNT(*) FROM Codigos d WHERE d.CODIGO_CURTO = c.CODIGO_CURTO) > 1;
IF @Falta <> N''
BEGIN
    SET @Falta = N'Carga_SIS_Tela_Codigo: código curto repetido ou fora do prefixo do módulo: ' + @Falta;
    THROW 50001, @Falta, 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/Carga_COBR_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do COBR
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas da cobrança.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Convenio',     @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Nosso_Numero', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Boleto]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Boleto', @Criar = 1;
GO

PRINT N'Pacote b1a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
