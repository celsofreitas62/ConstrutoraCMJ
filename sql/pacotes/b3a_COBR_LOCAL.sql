/*******************************************************************************
  Pacote      : B3a - boleto Sicredi, remessa CNAB 240: tabelas, numeracao por convenio, chave PIX e previa do que vai ao banco (COBR.Remessa); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 22/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b2c ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B3a_Homologacao_Remessa_Previa.sql, B1a, B1b, B1c, B2b e B2c.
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
                CHAVE_PIX: chave aleatória da conta, exigida na remessa do boleto com
                QR Code (HIBRIDO = 1).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
    v1.1 (22/12/2026) - B3a: CHAVE_PIX.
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

IF COL_LENGTH(N'COBR.Convenio', N'CHAVE_PIX') IS NULL
    ALTER TABLE [COBR].[Convenio] ADD CHAVE_PIX VARCHAR(77) NOT NULL CONSTRAINT DF_Convenio_CHAVE_PIX DEFAULT ('');
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Remessa_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Remessa_Numero]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Último número do arquivo de remessa (CNAB 240) por convênio (B3a). O Sicredi
                exige sequência sem falha, começando em 1. A homologação tem a sua numeração:
                arquivo de conferência não gasta número da produção.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Remessa_Numero]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Remessa_Numero]
    (
        ID_REMESSA_NUMERO  INT            IDENTITY(1,1) NOT NULL,
        ID_CONVENIO        INT            NOT NULL,
        HOMOLOGACAO        BIT            NOT NULL,
        ULTIMO_NUMERO      INT            NOT NULL CONSTRAINT DF_Remessa_Numero_ULTIMO DEFAULT (0),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Remessa_Numero_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Remessa_Numero_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Remessa_Numero          PRIMARY KEY CLUSTERED (ID_REMESSA_NUMERO),
        CONSTRAINT UQ_Remessa_Numero_CONVENIO UNIQUE (ID_CONVENIO, HOMOLOGACAO),
        CONSTRAINT FK_Remessa_Numero_Convenio FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT CK_Remessa_Numero_ULTIMO   CHECK (ULTIMO_NUMERO BETWEEN 0 AND 999999)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Remessa.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Remessa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Arquivo de remessa do CNAB 240 (B3a): um por convênio e por ambiente (homologação
                nunca vai junto com produção).
                SITUACAO: GERADA (falta enviar ao banco), ENVIADA (a pessoa confirmou o envio
                pelo Sicredi Internet), DESFEITA (só a última, antes de enviar; o NUMERO volta
                para a sequência). ARQUIVO = nome no padrão do banco, CCCCCMDD.XXX; a extensão
                não se repete no dia nem depois de desfazer, para ninguém enviar o arquivo errado.
                O texto do arquivo fica em COBR.Remessa_Arquivo e os boletos em COBR.Remessa_Item.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Remessa]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Remessa]
    (
        ID_REMESSA         BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONVENIO        INT            NOT NULL,
        HOMOLOGACAO        BIT            NOT NULL CONSTRAINT DF_Remessa_HOMOLOGACAO     DEFAULT (0),
        NUMERO             INT            NOT NULL,
        SITUACAO           VARCHAR(12)    NOT NULL CONSTRAINT DF_Remessa_SITUACAO        DEFAULT ('GERADA'),
        MOTIVO_SITUACAO    NVARCHAR(400)  NOT NULL CONSTRAINT DF_Remessa_MOTIVO_SITUACAO DEFAULT (N''),
        BENEFICIARIO       CHAR(5)        NOT NULL,
        DT_ARQUIVO         DATE           NOT NULL,
        SEQUENCIA_DIA      SMALLINT       NOT NULL,
        ARQUIVO            VARCHAR(12)    NOT NULL,
        QTD_ENTRADAS       INT            NOT NULL CONSTRAINT DF_Remessa_QTD_ENTRADAS    DEFAULT (0),
        QTD_BAIXAS         INT            NOT NULL CONSTRAINT DF_Remessa_QTD_BAIXAS      DEFAULT (0),
        VALOR_ENTRADAS     DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Remessa_VALOR_ENTRADAS  DEFAULT (0),
        DT_ENVIO           DATETIME2(0)   NULL,
        USUARIO_ENVIO      NVARCHAR(100)  NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Remessa_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Remessa_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Remessa            PRIMARY KEY CLUSTERED (ID_REMESSA),
        CONSTRAINT UQ_Remessa_ARQUIVO    UNIQUE (BENEFICIARIO, DT_ARQUIVO, SEQUENCIA_DIA),
        CONSTRAINT FK_Remessa_Convenio   FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT CK_Remessa_SITUACAO   CHECK (SITUACAO IN ('GERADA', 'ENVIADA', 'DESFEITA')),
        CONSTRAINT CK_Remessa_NUMERO     CHECK (NUMERO BETWEEN 1 AND 999999),
        CONSTRAINT CK_Remessa_SEQUENCIA  CHECK (SEQUENCIA_DIA BETWEEN 1 AND 999),
        CONSTRAINT CK_Remessa_QTD        CHECK (QTD_ENTRADAS >= 0 AND QTD_BAIXAS >= 0 AND QTD_ENTRADAS + QTD_BAIXAS > 0),
        CONSTRAINT CK_Remessa_ENVIO      CHECK (SITUACAO <> 'ENVIADA' OR (DT_ENVIO IS NOT NULL AND USUARIO_ENVIO IS NOT NULL))
    );
    CREATE UNIQUE INDEX UX_Remessa_NUMERO ON [COBR].[Remessa] (ID_CONVENIO, HOMOLOGACAO, NUMERO) WHERE SITUACAO IN ('GERADA', 'ENVIADA');
    CREATE INDEX IX_Remessa_SITUACAO ON [COBR].[Remessa] (SITUACAO, ID_CONVENIO);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Remessa_Arquivo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Remessa_Arquivo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Texto do arquivo de remessa, como foi gerado (B3a): baixar de novo entrega
                exatamente o mesmo. Fica no banco de dados, e não em pasta (decisão do Celso,
                22/12/2026): é pequeno, entra no backup e é gravado junto com a remessa.
                Separado de COBR.Remessa para o texto não ir para a auditoria.
                Nada é alterado nem apagado.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Remessa_Arquivo]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Remessa_Arquivo]
    (
        ID_REMESSA         BIGINT         NOT NULL,
        CONTEUDO           VARCHAR(MAX)   NOT NULL,
        QTD_LINHAS         INT            NOT NULL,
        HASH_SHA256        CHAR(64)       NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Remessa_Arquivo_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Remessa_Arquivo_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Remessa_Arquivo         PRIMARY KEY CLUSTERED (ID_REMESSA),
        CONSTRAINT FK_Remessa_Arquivo_Remessa FOREIGN KEY (ID_REMESSA) REFERENCES [COBR].[Remessa] (ID_REMESSA)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.Remessa_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[Remessa_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Boletos de cada remessa (B3a). MOVIMENTO do CNAB 240: 01 = entrada (registrar o
                boleto), 02 = pedido de baixa.
                ATIVO = 1: o pedido está valendo; só pode haver um por boleto e movimento, e é
                isso que impede mandar duas vezes. Vira 0 quando a remessa é desfeita (B3c) ou
                quando o banco recusa o pedido e ele pode ir de novo (B4).
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Remessa_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Remessa_Item]
    (
        ID_REMESSA_ITEM    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_REMESSA         BIGINT         NOT NULL,
        ID_BOLETO          BIGINT         NOT NULL,
        MOVIMENTO          CHAR(2)        NOT NULL,
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Remessa_Item_ATIVO DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Remessa_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Remessa_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Remessa_Item           PRIMARY KEY CLUSTERED (ID_REMESSA_ITEM),
        CONSTRAINT UQ_Remessa_Item_BOLETO    UNIQUE (ID_REMESSA, ID_BOLETO),
        CONSTRAINT FK_Remessa_Item_Remessa   FOREIGN KEY (ID_REMESSA) REFERENCES [COBR].[Remessa] (ID_REMESSA),
        CONSTRAINT FK_Remessa_Item_Boleto    FOREIGN KEY (ID_BOLETO)  REFERENCES [COBR].[Boleto] (ID_BOLETO),
        CONSTRAINT CK_Remessa_Item_MOVIMENTO CHECK (MOVIMENTO IN ('01', '02'))
    );
    CREATE UNIQUE INDEX UX_Remessa_Item_ATIVO ON [COBR].[Remessa_Item] (ID_BOLETO, MOVIMENTO) WHERE ATIVO = 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Texto_Cnab.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Texto_Cnab]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Texto como o Sicredi aceita no CNAB 240 (manual v2.9, item 6.4): maiúsculas, sem
                acento e só com os caracteres da lista do manual. Os símbolos de ordinal e de grau
                somem ("nº 10" vira "N 10"); os outros não aceitos viram espaço. @Tamanho corta no
                tamanho do campo; NULL = sem corte. Nunca devolve NULL.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).

  Homologação:
    -- SELECT COBR.fn_COBR_Texto_Cnab(N'Conceição D''Ávila & Cia – 1º andar', 40);  -- CONCEICAO D AVILA & CIA - 1 ANDAR
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Texto_Cnab]
(
    @Texto    NVARCHAR(400),
    @Tamanho  INT
)
RETURNS VARCHAR(400)
AS
BEGIN
    DECLARE @T NVARCHAR(400) = TRANSLATE(UPPER(ISNULL(@Texto, N'')) COLLATE Latin1_General_BIN2,
                                         N'ÁÀÂÃÄÅÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑÝ–—', N'AAAAAAEEEEIIIIOOOOOUUUUCNY--');
    DECLARE @S NVARCHAR(400);

    WITH D AS (SELECT v.N FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12), (13), (14), (15), (16), (17), (18), (19)) v (N)),
         P AS (SELECT a.N * 20 + b.N + 1 AS POS FROM D a CROSS JOIN D b)
    SELECT @S = STRING_AGG(CAST(CASE WHEN c.L LIKE N'[0-9A-Z]' COLLATE Latin1_General_BIN2 OR CHARINDEX(c.L, N' !*-$()[]{},.;:/\#%&@+=' COLLATE Latin1_General_BIN2) > 0 THEN c.L
                                     WHEN UNICODE(c.L) IN (170, 176, 186) OR UNICODE(c.L) BETWEEN 768 AND 879 THEN N''   -- ordinais, grau e acento solto
                                     ELSE N' ' END AS NVARCHAR(1)), N'') WITHIN GROUP (ORDER BY p.POS)
    FROM P p
    CROSS APPLY (SELECT SUBSTRING(@T, p.POS, 1) COLLATE Latin1_General_BIN2 AS L) c
    WHERE p.POS <= DATALENGTH(@T) / 2;

    SET @S = LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(ISNULL(@S, N''), N' ', N'<>'), N'><', N''), N'<>', N' ')));
    RETURN CAST(RTRIM(LEFT(@S, ISNULL(@Tamanho, 400))) AS VARCHAR(400));
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Remessa_Boletos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Remessa_Boletos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Regra única do que entra na próxima remessa de um convênio (B3a), usada pela
                prévia e pela geração do arquivo (B3b).
                Candidatos (canal CNAB 240): EMITIDO = entrada (01); BAIXA_PEDIDA sem pedido de
                baixa valendo = baixa (02). CODIGO vazio = entra; senão, MENSAGEM diz por quê.
                AVISO = entra, mas convém olhar.
                @Homologacao: 1 = só os de homologação; 0 = só os de verdade.
                NOME, ENDERECO e CIDADE já saem como vão no arquivo (40, 40 e 15 letras).
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Remessa_Boletos]
(
    @IdConvenio   INT,
    @Homologacao  BIT,
    @Hoje         DATE
)
RETURNS TABLE
AS
RETURN
(
    SELECT b.ID_BOLETO, m.MOVIMENTO, k.CODIGO,
           CAST(CASE k.CODIGO
                    WHEN 'OUTRO_AMBIENTE'      THEN CASE WHEN b.HOMOLOGACAO = 1 THEN N'Boleto de homologação: não vai para o banco de verdade. Cancele e emita outro.'
                                                         ELSE N'Boleto de verdade: não vai no arquivo de homologação.' END
                    WHEN 'VENCIDO'             THEN N'Venceu em ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + N' sem ir ao banco: cancele e emita outro com vencimento novo.'
                    WHEN 'SEM_CHAVE_PIX'       THEN N'Boleto com QR Code PIX, mas o convênio está sem a chave PIX (Cobrança › Convênios de cobrança).'
                    WHEN 'ENCARGO_DECIMAIS'    THEN N'Multa ou juros com mais de 2 casas decimais: o Sicredi só aceita 2. Acerte no convênio, cancele e emita outro.'
                    WHEN 'PAGADOR_INVALIDO'    THEN N'Nome, endereço ou cidade do cliente sem nenhuma letra que o banco aceite: acerte o cadastro, cancele e emita outro.'
                    WHEN 'ENTRADA_NAO_ENVIADA' THEN N'O registro deste boleto está na remessa nº ' + CONVERT(NVARCHAR(10), en.NUMERO) + N', que ainda não foi marcada como enviada. A baixa só vai depois.'
                    ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM,
           CAST(CASE WHEN k.CODIGO <> '' OR m.MOVIMENTO <> '01' THEN N''
                     ELSE LTRIM(CASE WHEN b.DT_VENCIMENTO = @Hoje THEN N'Vence hoje. ' ELSE N'' END
                              + CASE WHEN LEN(t.NOME) > 40     THEN N'Nome cortado no banco: ' + RTRIM(LEFT(t.NOME, 40)) + N'. ' ELSE N'' END
                              + CASE WHEN LEN(t.ENDERECO) > 40 THEN N'Endereço cortado no banco: ' + RTRIM(LEFT(t.ENDERECO, 40)) + N'. ' ELSE N'' END
                              + CASE WHEN LEN(t.CIDADE) > 15   THEN N'Cidade cortada no banco: ' + RTRIM(LEFT(t.CIDADE, 15)) + N'. ' ELSE N'' END) END AS NVARCHAR(400)) AS AVISO,
           CAST(RTRIM(LEFT(t.NOME, 40)) AS VARCHAR(40)) AS NOME, CAST(RTRIM(LEFT(t.ENDERECO, 40)) AS VARCHAR(40)) AS ENDERECO, CAST(RTRIM(LEFT(t.CIDADE, 15)) AS VARCHAR(15)) AS CIDADE
    FROM COBR.Boleto b
    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
    CROSS APPLY (SELECT CAST(CASE b.SITUACAO WHEN 'EMITIDO' THEN '01' ELSE '02' END AS CHAR(2)) AS MOVIMENTO) m
    CROSS APPLY (SELECT COBR.fn_COBR_Texto_Cnab(b.PAGADOR_NOME, NULL) AS NOME, COBR.fn_COBR_Texto_Cnab(b.PAGADOR_ENDERECO, NULL) AS ENDERECO,
                        COBR.fn_COBR_Texto_Cnab(b.PAGADOR_CIDADE, NULL) AS CIDADE) t
    OUTER APPLY (SELECT TOP (1) r.NUMERO
                 FROM COBR.Remessa_Item i INNER JOIN COBR.Remessa r ON r.ID_REMESSA = i.ID_REMESSA
                 WHERE i.ID_BOLETO = b.ID_BOLETO AND i.MOVIMENTO = '01' AND i.ATIVO = 1 AND r.SITUACAO = 'GERADA'
                 ORDER BY r.ID_REMESSA DESC) en
    CROSS APPLY (SELECT CAST(CASE WHEN b.HOMOLOGACAO <> @Homologacao THEN 'OUTRO_AMBIENTE'
                                  WHEN m.MOVIMENTO = '02' AND en.NUMERO IS NOT NULL THEN 'ENTRADA_NAO_ENVIADA'
                                  WHEN m.MOVIMENTO = '02' THEN ''
                                  WHEN b.DT_VENCIMENTO < @Hoje THEN 'VENCIDO'
                                  WHEN b.HIBRIDO = 1 AND v.CHAVE_PIX = '' THEN 'SEM_CHAVE_PIX'
                                  WHEN b.MULTA_PERC <> ROUND(b.MULTA_PERC, 2) OR b.JUROS_MES_PERC <> ROUND(b.JUROS_MES_PERC, 2) THEN 'ENCARGO_DECIMAIS'
                                  WHEN t.NOME = '' OR t.ENDERECO = '' OR t.CIDADE = '' THEN 'PAGADOR_INVALIDO'
                                  ELSE '' END AS VARCHAR(40)) AS CODIGO) k
    WHERE b.ID_CONVENIO = @IdConvenio
      AND b.CANAL = 'CNAB240'
      AND (b.SITUACAO = 'EMITIDO'
           OR (b.SITUACAO = 'BAIXA_PEDIDA'
               AND NOT EXISTS (SELECT 1 FROM COBR.Remessa_Item x WHERE x.ID_BOLETO = b.ID_BOLETO AND x.MOVIMENTO = '02' AND x.ATIVO = 1)))
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Remessa_Recusa.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Remessa_Recusa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Por que este usuário não pode gerar remessa neste convênio (B3a); vazio = pode.
                Usada pela prévia e pela geração (B3b). A conta corrente vai no arquivo com o
                dígito separado, por isso os dois são exigidos.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Remessa_Recusa]
(
    @IdUsuario   INT,
    @IdConvenio  INT
)
RETURNS NVARCHAR(400)
AS
BEGIN
    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
        RETURN N'Você não tem permissão para enviar boletos ao banco.';

    RETURN ISNULL((SELECT CASE WHEN v.SITUACAO = 'DESLIGADO' THEN N'O convênio está desligado (Cobrança › Convênios de cobrança).'
                               WHEN v.CANAL <> 'CNAB240'     THEN N'Este convênio usa a API do Sicredi: os boletos não vão por arquivo.'
                               WHEN c.NUMERO = '' OR REPLACE(REPLACE(c.NUMERO, '-', ''), '.', '') LIKE '%[^0-9]%' OR LEN(REPLACE(REPLACE(c.NUMERO, '-', ''), '.', '')) > 12
                                 OR c.NUMERO_DV NOT LIKE '[0-9]'
                                    THEN N'Acerte o número e o dígito da conta corrente, em campos separados (Bancos › Contas).'
                               ELSE N'' END
                   FROM COBR.Convenio v INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA
                   WHERE v.ID_CONVENIO = @IdConvenio), N'Convênio não encontrado.');
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Remessa_Previa_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Previa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Prévia da próxima remessa de um convênio (B3a): boletos novos, pedidos de baixa e
                o que fica de fora, com o motivo. Não grava nada. A regra é a da
                fn_COBR_Remessa_Boletos, a mesma da geração (B3b).
                O ambiente vem do convênio: em HOMOLOGACAO, só os boletos de homologação.
                Recusa: sem permissão, convênio desligado, canal API, conta sem número ou dígito.
                Permissão: ENVIAR em COBR_BOLETO (a mesma da geração).
                Uma linha por boleto (os de fora primeiro), com os totais e a mensagem geral
                repetidos; sem boleto, uma linha com ID_BOLETO vazio.
                AVISO_GERAL: há remessa gerada e ainda não marcada como enviada.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Remessa_Previa_Listar @IdUsuario = 2, @IdConvenio = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Previa_Listar]
    @IdUsuario   INT,
    @IdConvenio  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Previa_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @AvisoGeral NVARCHAR(400) = N'';
    DECLARE @Sucesso    BIT           = 0;
    DECLARE @Homologa   BIT           = 0;
    DECLARE @Proximo    INT           = 0;
    DECLARE @Entradas   INT           = 0;
    DECLARE @Baixas     INT           = 0;
    DECLARE @Fora       INT           = 0;
    DECLARE @Valor      DECIMAL(18,2) = 0;
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());

    DROP TABLE IF EXISTS #P;
    CREATE TABLE #P (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, MOVIMENTO CHAR(2) NOT NULL, CODIGO VARCHAR(40) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, AVISO NVARCHAR(400) NOT NULL);

    BEGIN TRY
        SET @Msg = COBR.fn_COBR_Remessa_Recusa(@IdUsuario, @IdConvenio);

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Montar a prévia';
            SELECT @Homologa = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio;
            SELECT @Proximo = ISNULL(MAX(n.ULTIMO_NUMERO), 0) + 1 FROM COBR.Remessa_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa;

            INSERT INTO #P (ID_BOLETO, MOVIMENTO, CODIGO, MENSAGEM, AVISO)
            SELECT f.ID_BOLETO, f.MOVIMENTO, f.CODIGO, f.MENSAGEM, f.AVISO FROM COBR.fn_COBR_Remessa_Boletos(@IdConvenio, @Homologa, @Hoje) f;

            SELECT @Entradas = ISNULL(SUM(CASE WHEN p.CODIGO = '' AND p.MOVIMENTO = '01' THEN 1 ELSE 0 END), 0),
                   @Baixas   = ISNULL(SUM(CASE WHEN p.CODIGO = '' AND p.MOVIMENTO = '02' THEN 1 ELSE 0 END), 0),
                   @Fora     = ISNULL(SUM(CASE WHEN p.CODIGO <> '' THEN 1 ELSE 0 END), 0),
                   @Valor    = ISNULL(SUM(CASE WHEN p.CODIGO = '' AND p.MOVIMENTO = '01' THEN b.VALOR ELSE 0 END), 0)
            FROM #P p INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO;

            SELECT @AvisoGeral = N'Falta marcar como enviada: ' + STRING_AGG(N'remessa nº ' + CONVERT(NVARCHAR(10), r.NUMERO) + N' (' + r.ARQUIVO + N')', N', ') WITHIN GROUP (ORDER BY r.NUMERO) + N'.'
            FROM (SELECT TOP (5) x.NUMERO, x.ARQUIVO FROM COBR.Remessa x
                  WHERE x.ID_CONVENIO = @IdConvenio AND x.HOMOLOGACAO = @Homologa AND x.SITUACAO = 'GERADA' ORDER BY x.NUMERO) r;
            SET @AvisoGeral = ISNULL(@AvisoGeral, N'');

            SET @Sucesso = CASE WHEN @Entradas + @Baixas > 0 THEN 1 ELSE 0 END;
            SET @Msg = CASE WHEN @Entradas + @Baixas + @Fora = 0 THEN N'Não há nada para enviar ao banco neste convênio.'
                            WHEN @Sucesso = 0 THEN N'Nada pode ir nesta remessa: veja o motivo de cada boleto.'
                            ELSE CONVERT(NVARCHAR(10), @Entradas) + CASE @Entradas WHEN 1 THEN N' boleto novo e ' ELSE N' boletos novos e ' END
                               + CONVERT(NVARCHAR(10), @Baixas) + CASE @Baixas WHEN 1 THEN N' pedido de baixa.' ELSE N' pedidos de baixa.' END
                               + CASE WHEN @Fora > 0 THEN N' ' + CONVERT(NVARCHAR(10), @Fora) + N' de fora: veja o motivo.' ELSE N'' END END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 AND XACT_STATE() = -1 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Entradas = 0, @Baixas = 0, @Fora = 0, @Valor = 0, @AvisoGeral = N'',
               @Msg = N'Não foi possível montar a prévia da remessa. O erro foi registrado para análise.';
        SELECT @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL, @AvisoGeral AS AVISO_GERAL, @Homologa AS HOMOLOGACAO, @Proximo AS PROXIMO_NUMERO,
               @Entradas AS QTD_ENTRADAS, @Baixas AS QTD_BAIXAS, @Fora AS QTD_FORA, @Valor AS VALOR_ENTRADAS,
               CAST(NULL AS BIGINT) AS ID_BOLETO, CAST('' AS CHAR(2)) AS MOVIMENTO, CAST('' AS VARCHAR(40)) AS CODIGO, CAST(N'' AS NVARCHAR(400)) AS MENSAGEM, CAST(N'' AS NVARCHAR(400)) AS AVISO,
               CAST('' AS VARCHAR(11)) AS NOSSO_NUMERO, CAST(N'' AS NVARCHAR(150)) AS CLIENTE, CAST(NULL AS SMALLINT) AS PARCELA, CAST(NULL AS SMALLINT) AS QTD_PARCELAS,
               CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS VALOR;
        RETURN;
    END CATCH;

    SELECT @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL, @AvisoGeral AS AVISO_GERAL, @Homologa AS HOMOLOGACAO, @Proximo AS PROXIMO_NUMERO,
           @Entradas AS QTD_ENTRADAS, @Baixas AS QTD_BAIXAS, @Fora AS QTD_FORA, @Valor AS VALOR_ENTRADAS,
           p.ID_BOLETO, CAST(ISNULL(p.MOVIMENTO, '') AS CHAR(2)) AS MOVIMENTO, CAST(ISNULL(p.CODIGO, '') AS VARCHAR(40)) AS CODIGO,
           CAST(ISNULL(p.MENSAGEM, N'') AS NVARCHAR(400)) AS MENSAGEM, CAST(ISNULL(p.AVISO, N'') AS NVARCHAR(400)) AS AVISO,
           CAST(ISNULL(b.NOSSO_NUMERO_TEXTO, '') AS VARCHAR(11)) AS NOSSO_NUMERO, CAST(ISNULL(b.PAGADOR_NOME, N'') AS NVARCHAR(150)) AS CLIENTE, b.PARCELA, b.QTD_PARCELAS,
           b.DT_VENCIMENTO, b.VALOR
    FROM (SELECT 1 AS UMA) u
    LEFT JOIN #P p          ON 1 = 1
    LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO
    ORDER BY CASE WHEN p.CODIGO <> '' THEN 0 WHEN p.AVISO <> N'' THEN 1 ELSE 2 END, p.MOVIMENTO, b.PAGADOR_NOME, b.DT_VENCIMENTO, p.ID_BOLETO;
    DROP TABLE IF EXISTS #P;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Remessa_Numero_Ajustar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Numero_Ajustar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Informa o número da última remessa já enviada ao Sicredi (resposta da
                cooperativa), para o SisCMJ continuar a sequência. Enquanto não há remessa
                gerada aqui, aceita qualquer número; depois, só anda para a frente.
                Permissão: ALTERAR em COBR_CONVENIO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID (convênio).
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Numero_Ajustar]
    @IdUsuario     INT,
    @IdConvenio    INT,
    @UltimoNumero  INT,
    @Homologacao   BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Remessa_Numero_Ajustar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Atual      INT;

    BEGIN TRY
        SET @Homologacao = ISNULL(@Homologacao, 0);
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para alterar convênios de cobrança.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio)
            SET @Recusa = N'Convênio não encontrado.';
        IF @Recusa = N'' AND ISNULL(@UltimoNumero, -1) NOT BETWEEN 0 AND 999998
            SET @Recusa = N'Informe o número da última remessa enviada ao banco (0 = nenhuma).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            BEGIN TRANSACTION;

            SELECT @Atual = n.ULTIMO_NUMERO FROM COBR.Remessa_Numero n WITH (UPDLOCK, HOLDLOCK)
            WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologacao;

            IF @Atual IS NULL
                INSERT INTO COBR.Remessa_Numero (ID_CONVENIO, HOMOLOGACAO, ULTIMO_NUMERO, USUARIO_CRIACAO) VALUES (@IdConvenio, @Homologacao, @UltimoNumero, @Usuario);
            ELSE IF @UltimoNumero < @Atual AND EXISTS (SELECT 1 FROM COBR.Remessa r WHERE r.ID_CONVENIO = @IdConvenio AND r.HOMOLOGACAO = @Homologacao AND r.SITUACAO <> 'DESFEITA')
                SET @Recusa = N'O SisCMJ já gerou a remessa nº ' + CONVERT(NVARCHAR(10), @Atual) + N': não dá para voltar, porque repetiria número.';
            ELSE
                UPDATE n SET n.ULTIMO_NUMERO = @UltimoNumero, n.DT_ALTERACAO = SYSDATETIME(), n.USUARIO_ALTERACAO = @Usuario
                FROM COBR.Remessa_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologacao;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Gravado: a próxima remessa será a nº ' + CONVERT(NVARCHAR(10), @UltimoNumero + 1) + N'.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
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
    v1.1 (22/12/2026) - B3a: CHAVE_PIX e ULTIMA_REMESSA (do ambiente em uso).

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
           v.INSTRUCAO, v.DT_HOMOLOGACAO, ISNULL(n.ULTIMO_NUMERO, 0) AS ULTIMO_NUMERO,
           v.CHAVE_PIX, ISNULL(rn.ULTIMO_NUMERO, 0) AS ULTIMA_REMESSA
    FROM COBR.Convenio v WITH (NOLOCK)
    INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
    LEFT  JOIN COBR.Nosso_Numero n WITH (NOLOCK) ON n.ID_CONVENIO = v.ID_CONVENIO AND n.ANO = YEAR(SYSDATETIME())
                                                AND n.BYTE_GERACAO = CASE v.CANAL WHEN 'API' THEN v.BYTE_API ELSE v.BYTE_CNAB END
    LEFT  JOIN COBR.Remessa_Numero rn WITH (NOLOCK) ON rn.ID_CONVENIO = v.ID_CONVENIO AND rn.HOMOLOGACAO = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END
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
    v1.1 (22/12/2026) - B3a: @ChavePix (chave aleatória; NULL = não muda).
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
    @DtHomologacao  DATE           = NULL,
    @ChavePix       VARCHAR(100)   = NULL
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
        SET @ChavePix     = LOWER(LTRIM(RTRIM(@ChavePix)));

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
        IF @Recusa = N'' AND @ChavePix <> '' AND (LEN(@ChavePix) <> 36 OR TRY_CONVERT(UNIQUEIDENTIFIER, @ChavePix) IS NULL)
            SET @Recusa = N'Chave PIX: use a chave aleatória da conta no Sicredi (36 letras e números, com os traços).';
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
                                       MULTA_PERC, JUROS_MES_PERC, INSTRUCAO, DT_HOMOLOGACAO, CHAVE_PIX, USUARIO_CRIACAO)
            VALUES (@IdConta, @Cooperativa, @Posto, @Beneficiario, @Canal, @Situacao, @ByteCnab, @ByteApi, ISNULL(@Hibrido, 1), @Especie, ISNULL(@Aceite, 0),
                    @MultaPerc, @JurosMesPerc, @Instrucao, @DtHomologacao, ISNULL(@ChavePix, ''), @Usuario);
            SET @IdConvenio = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE v
               SET v.ID_CONTA = @IdConta, v.COOPERATIVA = @Cooperativa, v.POSTO = @Posto, v.BENEFICIARIO = @Beneficiario, v.CANAL = @Canal,
                   v.SITUACAO = @Situacao, v.BYTE_CNAB = @ByteCnab, v.BYTE_API = @ByteApi, v.HIBRIDO = ISNULL(@Hibrido, 1), v.ESPECIE = @Especie,
                   v.ACEITE = ISNULL(@Aceite, 0), v.MULTA_PERC = @MultaPerc, v.JUROS_MES_PERC = @JurosMesPerc, v.INSTRUCAO = @Instrucao,
                   v.DT_HOMOLOGACAO = @DtHomologacao, v.CHAVE_PIX = ISNULL(@ChavePix, v.CHAVE_PIX), v.DT_ALTERACAO = SYSDATETIME(), v.USUARIO_ALTERACAO = @Usuario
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
    v1.1 (22/12/2026) - B3a: remessa.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Convenio',     @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Nosso_Numero', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Boleto]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Boleto', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Remessa]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Remessa', @Criar = 1;
IF OBJECT_ID(N'[COBR].[Remessa_Numero]', N'U') IS NOT NULL
    EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'COBR.Remessa_Numero', @Criar = 1;
GO

PRINT N'Pacote b3a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
