/*******************************************************************************
  Pacote      : I2 - modulo Imoveis, banco: empreendimentos, blocos, unidades e vagas (schema IMOB, telas IMB-0001 e IMB-0003 desligadas, parametros 234 a 237); banco continua 3.6
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 25/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote v36v ja rodado (banco 3.6).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/IMOB/I2_Homologacao_Imoveis.sql, 02a, 02b, 02c, 02d, 03a, 04b, P34a, P50, P50b2a, PF2 e PF3.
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
-- Arquivo: sql/objetos/IMOB/IMOB.Empreendimento.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[Empreendimento]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : A obra à venda (módulo Imóveis, desenho I1): uma linha por centro de custo do
                tipo OBRA. A empresa vem do centro de custo (não se repete aqui).
                Fonte única dos dados gerais da obra: o módulo Custos de obra lê daqui.
                SITUACAO: PREPARACAO (cadastro em andamento), A_VENDA ou ENCERRADO.
                DT_HABITE_SE = certidão de construção; DT_ENTREGA = entrega das chaves. As
                duas ficam guardadas porque a troca do índice (ID_INDICE_OBRA para
                ID_INDICE_APOS) ainda depende da resposta da CMJ (pergunta D1).
                CARENCIA_DIAS, COMISSAO_PERC e QTD_UNIDADES_PREVISTA vazios = não informado.
                REGIME_TRIBUTACAO vazio = não informado; DT_REGIME_INICIO: desde quando.
                A logomarca é anexo (SIS.Anexo, tipo LOGOMARCA).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Empreendimento]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Empreendimento]
    (
        ID_EMPREENDIMENTO       INT             IDENTITY(1,1) NOT NULL,
        ID_CENTRO_CUSTO         INT             NOT NULL,
        NOME                    NVARCHAR(100)   NOT NULL,
        TIPO                    VARCHAR(12)     NOT NULL CONSTRAINT DF_Empreendimento_TIPO         DEFAULT ('RESIDENCIAL'),
        SITUACAO                VARCHAR(12)     NOT NULL CONSTRAINT DF_Empreendimento_SITUACAO     DEFAULT ('PREPARACAO'),
        CEP                     VARCHAR(8)      NOT NULL CONSTRAINT DF_Empreendimento_CEP          DEFAULT (''),
        LOGRADOURO              NVARCHAR(150)   NOT NULL CONSTRAINT DF_Empreendimento_LOGRADOURO   DEFAULT (N''),
        NUMERO                  NVARCHAR(20)    NOT NULL CONSTRAINT DF_Empreendimento_NUMERO       DEFAULT (N''),
        COMPLEMENTO             NVARCHAR(60)    NOT NULL CONSTRAINT DF_Empreendimento_COMPLEMENTO  DEFAULT (N''),
        BAIRRO                  NVARCHAR(60)    NOT NULL CONSTRAINT DF_Empreendimento_BAIRRO       DEFAULT (N''),
        CIDADE                  NVARCHAR(60)    NOT NULL CONSTRAINT DF_Empreendimento_CIDADE       DEFAULT (N''),
        UF                      CHAR(2)         NOT NULL CONSTRAINT DF_Empreendimento_UF           DEFAULT (''),
        MATRICULA               NVARCHAR(40)    NOT NULL CONSTRAINT DF_Empreendimento_MATRICULA    DEFAULT (N''),
        CARTORIO                NVARCHAR(100)   NOT NULL CONSTRAINT DF_Empreendimento_CARTORIO     DEFAULT (N''),
        REGISTRO_INCORPORACAO   NVARCHAR(40)    NOT NULL CONSTRAINT DF_Empreendimento_REGISTRO     DEFAULT (N''),
        DT_REGISTRO             DATE            NULL,
        CNO                     VARCHAR(12)     NOT NULL CONSTRAINT DF_Empreendimento_CNO          DEFAULT (''),
        DT_INICIO               DATE            NULL,
        DT_ENTREGA_PREVISTA     DATE            NULL,
        CARENCIA_DIAS           SMALLINT        NULL,
        DT_HABITE_SE            DATE            NULL,
        DT_ENTREGA              DATE            NULL,
        ID_INDICE_OBRA          INT             NULL,
        ID_INDICE_APOS          INT             NULL,
        COMISSAO_PERC           DECIMAL(5,2)    NULL,
        REGIME_TRIBUTACAO       VARCHAR(20)     NOT NULL CONSTRAINT DF_Empreendimento_REGIME       DEFAULT (''),
        DT_REGIME_INICIO        DATE            NULL,
        QTD_UNIDADES_PREVISTA   SMALLINT        NULL,
        AREA_TERRENO            DECIMAL(12,4)   NULL,
        AREA_CONSTRUIDA         DECIMAL(12,4)   NULL,
        DESCRICAO_CONTRATO      NVARCHAR(4000)  NOT NULL CONSTRAINT DF_Empreendimento_DESCRICAO    DEFAULT (N''),
        OBSERVACAO              NVARCHAR(1000)  NOT NULL CONSTRAINT DF_Empreendimento_OBSERVACAO   DEFAULT (N''),
        ATIVO                   BIT             NOT NULL CONSTRAINT DF_Empreendimento_ATIVO        DEFAULT (1),
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Empreendimento_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Empreendimento_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        DT_EXCLUSAO             DATETIME2(0)    NULL,
        USUARIO_EXCLUSAO        NVARCHAR(100)   NULL,
        CONSTRAINT PK_Empreendimento              PRIMARY KEY CLUSTERED (ID_EMPREENDIMENTO),
        CONSTRAINT UQ_Empreendimento_CENTRO       UNIQUE (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Empreendimento_Centro_Custo FOREIGN KEY (ID_CENTRO_CUSTO) REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Empreendimento_Indice_Obra  FOREIGN KEY (ID_INDICE_OBRA)  REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT FK_Empreendimento_Indice_Apos  FOREIGN KEY (ID_INDICE_APOS)  REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT CK_Empreendimento_NOME         CHECK (NOME <> N''),
        CONSTRAINT CK_Empreendimento_TIPO         CHECK (TIPO IN ('RESIDENCIAL', 'COMERCIAL', 'MISTO', 'LOTEAMENTO')),
        CONSTRAINT CK_Empreendimento_SITUACAO     CHECK (SITUACAO IN ('PREPARACAO', 'A_VENDA', 'ENCERRADO')),
        CONSTRAINT CK_Empreendimento_REGIME       CHECK (REGIME_TRIBUTACAO IN ('', 'RET', 'LUCRO_PRESUMIDO')),
        CONSTRAINT CK_Empreendimento_CEP          CHECK (CEP = '' OR (LEN(CEP) = 8 AND CEP NOT LIKE '%[^0-9]%')),
        CONSTRAINT CK_Empreendimento_CNO          CHECK (CNO = '' OR (LEN(CNO) = 12 AND CNO NOT LIKE '%[^0-9]%')),
        CONSTRAINT CK_Empreendimento_NUMEROS      CHECK (ISNULL(CARENCIA_DIAS, 0) >= 0 AND ISNULL(COMISSAO_PERC, 0) BETWEEN 0 AND 100
                                                         AND ISNULL(QTD_UNIDADES_PREVISTA, 1) > 0 AND ISNULL(AREA_TERRENO, 1) > 0 AND ISNULL(AREA_CONSTRUIDA, 1) > 0)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.Bloco.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[Bloco]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Bloco ou torre de um empreendimento. Obra de um prédio só não precisa de bloco
                (a unidade fica com ID_BLOCO vazio).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Bloco]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Bloco]
    (
        ID_BLOCO                INT             IDENTITY(1,1) NOT NULL,
        ID_EMPREENDIMENTO       INT             NOT NULL,
        NOME                    NVARCHAR(40)    NOT NULL,
        ORDEM                   SMALLINT        NOT NULL CONSTRAINT DF_Bloco_ORDEM DEFAULT (0),
        ATIVO                   BIT             NOT NULL CONSTRAINT DF_Bloco_ATIVO DEFAULT (1),
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Bloco_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Bloco_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        DT_EXCLUSAO             DATETIME2(0)    NULL,
        USUARIO_EXCLUSAO        NVARCHAR(100)   NULL,
        CONSTRAINT PK_Bloco                PRIMARY KEY CLUSTERED (ID_BLOCO),
        CONSTRAINT UQ_Bloco_NOME           UNIQUE (ID_EMPREENDIMENTO, NOME),
        CONSTRAINT FK_Bloco_Empreendimento FOREIGN KEY (ID_EMPREENDIMENTO) REFERENCES [IMOB].[Empreendimento] (ID_EMPREENDIMENTO),
        CONSTRAINT CK_Bloco_NOME           CHECK (NOME <> N'')
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.Unidade.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[Unidade]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Unidade do empreendimento: apartamento, sala, loja, casa ou lote. Cadastrada
                uma vez só (regra 1 do desenho): renegociação e distrato são da venda.
                NUMERO: o do apartamento ou da sala (105). NUMERO_UNIDADE: o da unidade no
                registro da incorporação ("Unidade 4 - Apartamento 5"); vazio = não informado.
                PAVIMENTO: 0 = térreo, negativo = subsolo, NULL = não informado ou não tem.
                Áreas em m²: PRIVATIVA = PADRAO + DIFERENTE (varanda e garagem estão dentro da
                DIFERENTE); TOTAL = PRIVATIVA + COMUM; DESCOBERTA fica fora do total.
                FRACAO_IDEAL em % (a obra soma 100); FRACAO_TERRENO em m².
                SITUACAO: só muda pela IMOB_Unidade_Situacao_Gravar, com motivo; o histórico
                fica em IMOB.Unidade_Situacao. FORA_VENDA: ex. unidade dos sócios.
                CODIGO_ACCESS: CodImovel da venda original no Access (carga I6).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Unidade]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Unidade]
    (
        ID_UNIDADE              INT             IDENTITY(1,1) NOT NULL,
        ID_EMPREENDIMENTO       INT             NOT NULL,
        ID_BLOCO                INT             NULL,
        TIPO                    VARCHAR(12)     NOT NULL,
        NUMERO                  VARCHAR(20)     NOT NULL,
        NUMERO_UNIDADE          VARCHAR(10)     NOT NULL CONSTRAINT DF_Unidade_NUMERO_UNIDADE DEFAULT (''),
        PAVIMENTO               SMALLINT        NULL,
        SITUACAO                VARCHAR(12)     NOT NULL CONSTRAINT DF_Unidade_SITUACAO       DEFAULT ('DISPONIVEL'),
        DORMITORIOS             TINYINT         NULL,
        SUITES                  TINYINT         NULL,
        BANHEIROS               TINYINT         NULL,
        COMODOS                 NVARCHAR(1000)  NOT NULL CONSTRAINT DF_Unidade_COMODOS        DEFAULT (N''),
        AREA_PRIVATIVA          DECIMAL(12,4)   NULL,
        AREA_PRIVATIVA_PADRAO   DECIMAL(12,4)   NULL,
        AREA_PRIVATIVA_DIFERENTE DECIMAL(12,4)  NULL,
        AREA_VARANDA            DECIMAL(12,4)   NULL,
        AREA_GARAGEM            DECIMAL(12,4)   NULL,
        AREA_COMUM              DECIMAL(12,4)   NULL,
        AREA_TOTAL              DECIMAL(12,4)   NULL,
        AREA_DESCOBERTA         DECIMAL(12,4)   NULL,
        FRACAO_IDEAL            DECIMAL(9,6)    NULL,
        FRACAO_TERRENO          DECIMAL(12,4)   NULL,
        MATRICULA               NVARCHAR(40)    NOT NULL CONSTRAINT DF_Unidade_MATRICULA      DEFAULT (N''),
        CONFRONTACOES           NVARCHAR(1000)  NOT NULL CONSTRAINT DF_Unidade_CONFRONTACOES  DEFAULT (N''),
        DESCRICAO_CONTRATO      NVARCHAR(4000)  NOT NULL CONSTRAINT DF_Unidade_DESCRICAO      DEFAULT (N''),
        OBSERVACAO              NVARCHAR(1000)  NOT NULL CONSTRAINT DF_Unidade_OBSERVACAO     DEFAULT (N''),
        ID_LOTE                 BIGINT          NULL,
        CODIGO_ACCESS           INT             NULL,
        ATIVO                   BIT             NOT NULL CONSTRAINT DF_Unidade_ATIVO          DEFAULT (1),
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Unidade_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Unidade_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        DT_EXCLUSAO             DATETIME2(0)    NULL,
        USUARIO_EXCLUSAO        NVARCHAR(100)   NULL,
        CONSTRAINT PK_Unidade                PRIMARY KEY CLUSTERED (ID_UNIDADE),
        CONSTRAINT UQ_Unidade_NUMERO         UNIQUE (ID_EMPREENDIMENTO, ID_BLOCO, TIPO, NUMERO),
        CONSTRAINT FK_Unidade_Empreendimento FOREIGN KEY (ID_EMPREENDIMENTO) REFERENCES [IMOB].[Empreendimento] (ID_EMPREENDIMENTO),
        CONSTRAINT FK_Unidade_Bloco          FOREIGN KEY (ID_BLOCO)          REFERENCES [IMOB].[Bloco] (ID_BLOCO),
        CONSTRAINT FK_Unidade_Lote           FOREIGN KEY (ID_LOTE)           REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Unidade_TIPO           CHECK (TIPO IN ('APARTAMENTO', 'SALA', 'LOJA', 'CASA', 'LOTE')),
        CONSTRAINT CK_Unidade_NUMERO         CHECK (NUMERO <> ''),
        CONSTRAINT CK_Unidade_SITUACAO       CHECK (SITUACAO IN ('DISPONIVEL', 'RESERVADA', 'VENDIDA', 'PERMUTADA', 'FORA_VENDA')),
        CONSTRAINT CK_Unidade_FRACAO         CHECK (ISNULL(FRACAO_IDEAL, 1) > 0 AND ISNULL(FRACAO_IDEAL, 1) <= 100),
        CONSTRAINT CK_Unidade_AREAS          CHECK (ISNULL(AREA_PRIVATIVA, 0) >= 0 AND ISNULL(AREA_PRIVATIVA_PADRAO, 0) >= 0 AND ISNULL(AREA_PRIVATIVA_DIFERENTE, 0) >= 0
                                                    AND ISNULL(AREA_VARANDA, 0) >= 0 AND ISNULL(AREA_GARAGEM, 0) >= 0 AND ISNULL(AREA_COMUM, 0) >= 0
                                                    AND ISNULL(AREA_TOTAL, 0) >= 0 AND ISNULL(AREA_DESCOBERTA, 0) >= 0 AND ISNULL(FRACAO_TERRENO, 0) >= 0)
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UQ_Unidade_NUMERO_UNIDADE' AND object_id = OBJECT_ID(N'[IMOB].[Unidade]'))
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Unidade_NUMERO_UNIDADE ON [IMOB].[Unidade] (ID_EMPREENDIMENTO, ID_BLOCO, NUMERO_UNIDADE) WHERE NUMERO_UNIDADE <> '';
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.Vaga.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[Vaga]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Vaga de garagem do empreendimento. ID_UNIDADE vazio = vaga livre. Uma vaga é de
                uma unidade só; para trocar de unidade, primeiro fica livre.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Vaga]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Vaga]
    (
        ID_VAGA                 INT             IDENTITY(1,1) NOT NULL,
        ID_EMPREENDIMENTO       INT             NOT NULL,
        ID_BLOCO                INT             NULL,
        NUMERO                  VARCHAR(10)     NOT NULL,
        LOCAL_VAGA              NVARCHAR(60)    NOT NULL CONSTRAINT DF_Vaga_LOCAL_VAGA DEFAULT (N''),
        COBERTA                 BIT             NOT NULL CONSTRAINT DF_Vaga_COBERTA    DEFAULT (1),
        AREA                    DECIMAL(12,4)   NULL,
        ID_UNIDADE              INT             NULL,
        OBSERVACAO              NVARCHAR(400)   NOT NULL CONSTRAINT DF_Vaga_OBSERVACAO DEFAULT (N''),
        ID_LOTE                 BIGINT          NULL,
        ATIVO                   BIT             NOT NULL CONSTRAINT DF_Vaga_ATIVO      DEFAULT (1),
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Vaga_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Vaga_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        DT_EXCLUSAO             DATETIME2(0)    NULL,
        USUARIO_EXCLUSAO        NVARCHAR(100)   NULL,
        CONSTRAINT PK_Vaga                PRIMARY KEY CLUSTERED (ID_VAGA),
        CONSTRAINT UQ_Vaga_NUMERO         UNIQUE (ID_EMPREENDIMENTO, ID_BLOCO, NUMERO),
        CONSTRAINT FK_Vaga_Empreendimento FOREIGN KEY (ID_EMPREENDIMENTO) REFERENCES [IMOB].[Empreendimento] (ID_EMPREENDIMENTO),
        CONSTRAINT FK_Vaga_Bloco          FOREIGN KEY (ID_BLOCO)          REFERENCES [IMOB].[Bloco] (ID_BLOCO),
        CONSTRAINT FK_Vaga_Unidade        FOREIGN KEY (ID_UNIDADE)        REFERENCES [IMOB].[Unidade] (ID_UNIDADE),
        CONSTRAINT FK_Vaga_Lote           FOREIGN KEY (ID_LOTE)           REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Vaga_NUMERO         CHECK (NUMERO <> ''),
        CONSTRAINT CK_Vaga_AREA           CHECK (ISNULL(AREA, 1) > 0)
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Vaga_UNIDADE' AND object_id = OBJECT_ID(N'[IMOB].[Vaga]'))
    CREATE NONCLUSTERED INDEX IX_Vaga_UNIDADE ON [IMOB].[Vaga] (ID_UNIDADE) WHERE ID_UNIDADE IS NOT NULL;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.Unidade_Situacao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[Unidade_Situacao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Histórico da situação de cada unidade: uma linha por mudança (a primeira é a do
                cadastro, com SITUACAO_ANTES vazia). Só recebe inclusão.
                ORIGEM: CADASTRO, MANUAL (administradora, com motivo), CARGA ou VENDA (módulo de
                Vendas).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Unidade_Situacao]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Unidade_Situacao]
    (
        ID_UNIDADE_SITUACAO     INT             IDENTITY(1,1) NOT NULL,
        ID_UNIDADE              INT             NOT NULL,
        SITUACAO_ANTES          VARCHAR(12)     NOT NULL CONSTRAINT DF_Unidade_Situacao_ANTES  DEFAULT (''),
        SITUACAO                VARCHAR(12)     NOT NULL,
        MOTIVO                  NVARCHAR(400)   NOT NULL CONSTRAINT DF_Unidade_Situacao_MOTIVO DEFAULT (N''),
        ORIGEM                  VARCHAR(10)     NOT NULL,
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Unidade_Situacao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Unidade_Situacao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Unidade_Situacao          PRIMARY KEY CLUSTERED (ID_UNIDADE_SITUACAO),
        CONSTRAINT FK_Unidade_Situacao_Unidade  FOREIGN KEY (ID_UNIDADE) REFERENCES [IMOB].[Unidade] (ID_UNIDADE),
        CONSTRAINT CK_Unidade_Situacao_SITUACAO CHECK (SITUACAO IN ('DISPONIVEL', 'RESERVADA', 'VENDIDA', 'PERMUTADA', 'FORA_VENDA') AND SITUACAO <> SITUACAO_ANTES),
        CONSTRAINT CK_Unidade_Situacao_ORIGEM   CHECK (ORIGEM IN ('CADASTRO', 'MANUAL', 'CARGA', 'VENDA'))
    );
    CREATE NONCLUSTERED INDEX IX_Unidade_Situacao_UNIDADE ON [IMOB].[Unidade_Situacao] (ID_UNIDADE, ID_UNIDADE_SITUACAO);
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.fn_IMOB_Unidade_Nome.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Unidade_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Nome curto da unidade para telas, avisos e relatórios: "Apto. 5", "Sala 105",
                "Loja 1". Nunca NULL.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Unidade_Nome('SALA', '105');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Unidade_Nome] (@Tipo VARCHAR(12), @Numero VARCHAR(20))
RETURNS NVARCHAR(40)
AS
BEGIN
    RETURN LTRIM(RTRIM(CASE @Tipo WHEN 'APARTAMENTO' THEN N'Apto. ' WHEN 'SALA' THEN N'Sala ' WHEN 'LOJA' THEN N'Loja ' WHEN 'CASA' THEN N'Casa ' WHEN 'LOTE' THEN N'Lote ' ELSE N'' END
           + CONVERT(NVARCHAR(20), ISNULL(@Numero, ''))));
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.fn_IMOB_Pavimento_Nome.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Pavimento_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Nome do pavimento: 0 = "Térreo", 2 = "2º pavimento", -1 = "Subsolo 1".
                NULL = vazio. Nunca NULL.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Pavimento_Nome(-1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Pavimento_Nome] (@Pavimento SMALLINT)
RETURNS NVARCHAR(30)
AS
BEGIN
    RETURN CASE WHEN @Pavimento IS NULL THEN N''
                WHEN @Pavimento = 0 THEN N'Térreo'
                WHEN @Pavimento < 0 THEN N'Subsolo ' + CONVERT(NVARCHAR(6), -CONVERT(INT, @Pavimento))
                ELSE CONVERT(NVARCHAR(6), @Pavimento) + N'º pavimento' END;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.fn_IMOB_Situacao_Nome.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Situacao_Nome]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Nome da situação da unidade como aparece nas telas. Nunca NULL.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT IMOB.fn_IMOB_Situacao_Nome('FORA_VENDA');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Situacao_Nome] (@Situacao VARCHAR(12))
RETURNS NVARCHAR(20)
AS
BEGIN
    RETURN CASE @Situacao WHEN 'DISPONIVEL' THEN N'Disponível' WHEN 'RESERVADA' THEN N'Reservada' WHEN 'VENDIDA' THEN N'Vendida'
                          WHEN 'PERMUTADA' THEN N'Permutada' WHEN 'FORA_VENDA' THEN N'Fora de venda' ELSE N'' END;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.fn_IMOB_Empreendimento_Conferencia.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Empreendimento_Conferencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Regra 7 do desenho: o que não fecha no cadastro da obra. Uma linha por achado;
                nenhuma linha = tudo certo. NIVEL: PENDENCIA (acertar) ou INFORMA.
                Só unidades e vagas ativas, fora da lixeira. Tolerâncias em parâmetro:
                IMOB_FRACAO_TOLERANCIA (soma das frações) e IMOB_AREA_TOLERANCIA (m²).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.fn_IMOB_Empreendimento_Conferencia(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Empreendimento_Conferencia] (@IdEmpreendimento INT)
RETURNS TABLE
AS
RETURN
WITH U AS
(
    SELECT u.* FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL
),
V AS
(
    SELECT v.* FROM IMOB.Vaga v WHERE v.ID_EMPREENDIMENTO = @IdEmpreendimento AND v.ATIVO = 1 AND v.DT_EXCLUSAO IS NULL
),
T AS
(
    SELECT COUNT(*) AS QTD, SUM(u.FRACAO_IDEAL) AS FRACAO, SUM(CASE WHEN u.FRACAO_IDEAL IS NULL THEN 1 ELSE 0 END) AS SEM_FRACAO,
           SUM(CASE WHEN u.NUMERO_UNIDADE = '' THEN 1 ELSE 0 END) AS SEM_NUMERO
    FROM U u
),
P AS
(
    SELECT SIS.fn_SIS_Parametro_Decimal('IMOB_FRACAO_TOLERANCIA') AS TOL_FRACAO, SIS.fn_SIS_Parametro_Decimal('IMOB_AREA_TOLERANCIA') AS TOL_AREA
)
SELECT CAST(x.CODIGO AS VARCHAR(20)) AS CODIGO, CAST(x.NIVEL AS VARCHAR(10)) AS NIVEL, CAST(x.MENSAGEM AS NVARCHAR(400)) AS MENSAGEM, x.QTD, x.ORDEM
FROM (
    SELECT 'SEM_REGISTRO' AS CODIGO, 'PENDENCIA' AS NIVEL, N'Obra à venda sem o número do registro da incorporação no cartório.' AS MENSAGEM, 1 AS QTD, 10 AS ORDEM
    FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.SITUACAO = 'A_VENDA' AND e.REGISTRO_INCORPORACAO = N''
    UNION ALL
    SELECT 'QTD_UNIDADES', 'PENDENCIA', N'A obra tem ' + CONVERT(NVARCHAR(6), e.QTD_UNIDADES_PREVISTA) + N' unidades e o cadastro tem ' + CONVERT(NVARCHAR(6), t.QTD) + N'.',
           ABS(e.QTD_UNIDADES_PREVISTA - t.QTD), 20
    FROM IMOB.Empreendimento e CROSS JOIN T t WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.QTD_UNIDADES_PREVISTA <> t.QTD
    UNION ALL
    SELECT 'FRACAO_SOMA', 'PENDENCIA', N'As frações ideais somam ' + REPLACE(CONVERT(NVARCHAR(20), CAST(t.FRACAO AS DECIMAL(12,4))), N'.', N',') + N'%, e não 100%.', 1, 30
    FROM T t CROSS JOIN P p WHERE (t.SEM_FRACAO = 0 AND ABS(t.FRACAO - 100) > p.TOL_FRACAO) OR t.FRACAO - 100 > p.TOL_FRACAO
    UNION ALL
    SELECT 'FRACAO_FALTA', 'PENDENCIA', N'Unidades sem a fração ideal: ' + CONVERT(NVARCHAR(6), t.SEM_FRACAO) + N'.', t.SEM_FRACAO, 40
    FROM T t WHERE t.SEM_FRACAO > 0
    UNION ALL
    SELECT 'AREA_SOMA', 'PENDENCIA', LEFT(N'As áreas não fecham em: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO)), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 50
    FROM U u CROSS JOIN P p
    WHERE ABS(u.AREA_PRIVATIVA + u.AREA_COMUM - u.AREA_TOTAL) > p.TOL_AREA OR ABS(u.AREA_PRIVATIVA_PADRAO + u.AREA_PRIVATIVA_DIFERENTE - u.AREA_PRIVATIVA) > p.TOL_AREA
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'UNIDADE_REPETIDA', 'PENDENCIA', LEFT(N'Unidade com e sem o bloco, talvez repetida: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO)), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 60
    FROM U u WHERE u.ID_BLOCO IS NULL AND EXISTS (SELECT 1 FROM U x WHERE x.ID_BLOCO IS NOT NULL AND x.TIPO = u.TIPO AND x.NUMERO = u.NUMERO)
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'VAGA_REPETIDA', 'PENDENCIA', LEFT(N'Vaga com e sem o bloco, talvez repetida: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), v.NUMERO), N', ') WITHIN GROUP (ORDER BY v.ID_VAGA) + N'.', 400), COUNT(*), 70
    FROM V v WHERE v.ID_BLOCO IS NULL AND EXISTS (SELECT 1 FROM V x WHERE x.ID_BLOCO IS NOT NULL AND x.NUMERO = v.NUMERO)
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'SEM_NUMERO_UNIDADE', 'INFORMA', N'Unidades sem o número da unidade no registro: ' + CONVERT(NVARCHAR(6), t.SEM_NUMERO) + N'.', t.SEM_NUMERO, 80
    FROM T t WHERE t.SEM_NUMERO > 0
    UNION ALL
    SELECT 'VAGA_LIVRE', 'INFORMA', N'Vagas livres: ' + CONVERT(NVARCHAR(6), COUNT(*)) + N'.', COUNT(*), 90
    FROM V v WHERE v.ID_UNIDADE IS NULL
    HAVING COUNT(*) > 0
) x;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.vw_IMOB_Unidade.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[vw_IMOB_Unidade]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Unidade com os nomes da obra, do bloco, do pavimento e da situação e as vagas
                dela. Fonte única das listas, da ficha e do espelho de vendas. Inclui as
                desativadas e as da lixeira (quem chama filtra).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.vw_IMOB_Unidade;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [IMOB].[vw_IMOB_Unidade]
AS
SELECT u.ID_UNIDADE, u.ID_EMPREENDIMENTO, e.NOME AS EMPREENDIMENTO, e.ID_CENTRO_CUSTO, cc.CODIGO AS CENTRO_CODIGO, cc.ID_EMPRESA,
       u.ID_BLOCO, ISNULL(b.NOME, N'') AS BLOCO, ISNULL(b.ORDEM, 0) AS BLOCO_ORDEM,
       u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) AS NOME,
       u.PAVIMENTO, IMOB.fn_IMOB_Pavimento_Nome(u.PAVIMENTO) AS PAVIMENTO_NOME,
       u.SITUACAO, IMOB.fn_IMOB_Situacao_Nome(u.SITUACAO) AS SITUACAO_NOME,
       u.DORMITORIOS, u.SUITES, u.BANHEIROS, u.COMODOS,
       u.AREA_PRIVATIVA, u.AREA_PRIVATIVA_PADRAO, u.AREA_PRIVATIVA_DIFERENTE, u.AREA_VARANDA, u.AREA_GARAGEM, u.AREA_COMUM, u.AREA_TOTAL, u.AREA_DESCOBERTA,
       u.FRACAO_IDEAL, u.FRACAO_TERRENO, u.MATRICULA, u.CONFRONTACOES, u.DESCRICAO_CONTRATO, u.OBSERVACAO,
       ISNULL(v.QTD, 0) AS QTD_VAGAS, ISNULL(v.VAGAS, N'') AS VAGAS,
       u.ID_LOTE, u.CODIGO_ACCESS, u.ATIVO, CAST(CASE WHEN u.DT_EXCLUSAO IS NULL THEN 0 ELSE 1 END AS BIT) AS NA_LIXEIRA,
       u.DT_CRIACAO, u.USUARIO_CRIACAO, u.DT_ALTERACAO, ISNULL(u.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
FROM IMOB.Unidade u
INNER JOIN IMOB.Empreendimento e ON e.ID_EMPREENDIMENTO = u.ID_EMPREENDIMENTO
INNER JOIN CAD.Centro_Custo cc   ON cc.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO
LEFT  JOIN IMOB.Bloco b          ON b.ID_BLOCO = u.ID_BLOCO
OUTER APPLY (SELECT COUNT(*) AS QTD, STRING_AGG(CONVERT(NVARCHAR(MAX), g.NUMERO), N', ') WITHIN GROUP (ORDER BY TRY_CONVERT(INT, g.NUMERO), g.NUMERO) AS VAGAS
             FROM IMOB.Vaga g WHERE g.ID_UNIDADE = u.ID_UNIDADE AND g.DT_EXCLUSAO IS NULL) v;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Bloco_Excluir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Bloco_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Desativa (ou reativa, @Reativar = 1) um bloco. Com unidade ou
                vaga ativa, recusa.
                O botão Excluir manda para a lixeira (SIS_Lixeira_Excluir).
                Permissão: DESATIVAR em IMOB_EMPREENDIMENTO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Bloco_Excluir @IdUsuario = 2, @IdBloco = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Bloco_Excluir]
    @IdUsuario  INT,
    @IdBloco  INT,
    @Reativar   BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Bloco_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Ativo      BIT;

    BEGIN TRY
        SET @Reativar = ISNULL(@Reativar, 0);
        SELECT @Ativo = t.ATIVO FROM IMOB.Bloco t WHERE t.ID_BLOCO = @IdBloco;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'DESATIVAR') = 0 THEN N'Você não tem permissão para desativar ou reativar blocos.'
            WHEN @Ativo IS NULL THEN N'Registro não encontrado.'
            WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Bloco', @IdBloco) = 1 THEN N'O registro está na lixeira: recupere-o antes (Sistema › Lixeira).'
            WHEN @Ativo = 1 AND @Reativar = 1 THEN N'O registro já está ativo.'
            WHEN @Ativo = 0 AND @Reativar = 0 THEN N'O registro já está desativado.'
            WHEN @Reativar = 0 AND (EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_BLOCO = @IdBloco AND u.ATIVO = 1) OR EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_BLOCO = @IdBloco AND v.ATIVO = 1)) THEN N'O bloco tem unidades ou vagas ativas.'
            WHEN @Reativar = 1 AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco t INNER JOIN IMOB.Empreendimento e ON e.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO WHERE t.ID_BLOCO = @IdBloco AND e.ATIVO = 1) THEN N'O empreendimento está desativado: reative-o antes.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        UPDATE t
           SET t.ATIVO = @Reativar, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Bloco t
        WHERE t.ID_BLOCO = @IdBloco AND t.ATIVO <> @Reativar;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Reativar = 1 THEN N'Registro reativado.' ELSE N'Registro desativado (continua no histórico).' END AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível alterar a situação do registro. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Bloco_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Bloco_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui (@IdBloco vazio) ou altera um bloco ou torre da obra. Nome único na obra.
                Permissão: ALTERAR em IMOB_EMPREENDIMENTO (os blocos ficam na ficha da obra).
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON: codigo, nivel, mensagem,
                campo), como no Financeiro.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Bloco_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @Nome = N'Torre I';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Bloco_Gravar]
    @IdUsuario         INT,
    @IdBloco           INT           = NULL,
    @IdEmpreendimento  INT,
    @Nome              NVARCHAR(40),
    @Ordem             SMALLINT      = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Bloco_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);

    BEGIN TRY
        SET @Nome = LTRIM(RTRIM(ISNULL(@Nome, N'')));
        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'ALTERAR') = 0 THEN N'Você não tem permissão para gravar blocos.'
            WHEN @IdBloco IS NOT NULL AND SIS.fn_SIS_Na_Lixeira(N'IMOB.Bloco', @IdBloco) = 1 THEN N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).'
            WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento) THEN N'Bloco não encontrado nesta obra.'
            WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
            WHEN @Nome = N'' THEN N'Informe o nome do bloco.'
            WHEN EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.NOME = @Nome AND b.ID_BLOCO <> ISNULL(@IdBloco, 0)) THEN N'Já existe um bloco com este nome nesta obra (veja também a lixeira).'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        IF @IdBloco IS NULL
        BEGIN
            INSERT INTO IMOB.Bloco (ID_EMPREENDIMENTO, NOME, ORDEM, USUARIO_CRIACAO) VALUES (@IdEmpreendimento, @Nome, ISNULL(@Ordem, 0), ISNULL(@Usuario, N'sistema'));
            SET @IdBloco = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE b SET b.NOME = @Nome, b.ORDEM = ISNULL(@Ordem, 0), b.DT_ALTERACAO = SYSDATETIME(), b.USUARIO_ALTERACAO = @Usuario FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Bloco gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Já existe um bloco com este nome nesta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o bloco. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdBloco AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Bloco_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Bloco_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Blocos de uma obra, com a quantidade de unidades. Não lista a lixeira.
                Permissão: VER em Empreendimentos ou em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Bloco_Listar @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Bloco_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT,
    @SomenteAtivos     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Bloco_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os blocos.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT b.ID_BLOCO, b.ID_EMPREENDIMENTO, b.NOME, b.ORDEM,
               (SELECT COUNT(*) FROM IMOB.Unidade u WITH (NOLOCK) WHERE u.ID_BLOCO = b.ID_BLOCO AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL) AS QTD_UNIDADES,
               b.ATIVO, b.DT_CRIACAO, b.DT_ALTERACAO, ISNULL(b.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Bloco b WITH (NOLOCK)
        WHERE b.ID_EMPREENDIMENTO = @IdEmpreendimento
          AND b.DT_EXCLUSAO IS NULL
          AND (ISNULL(@SomenteAtivos, 0) = 0 OR b.ATIVO = 1)
        ORDER BY b.ORDEM, b.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os blocos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Empreendimento_Conferencia_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Conferencia_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : O que não fecha no cadastro da obra (fn_IMOB_Empreendimento_Conferencia): soma
                das frações, áreas, quantidade, repetidas e vagas livres. Sem linha = tudo certo.
                Permissão: VER em Empreendimentos ou em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Conferencia_Listar @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Conferencia_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Conferencia_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os empreendimentos.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT c.CODIGO, c.NIVEL, c.MENSAGEM, c.QTD
        FROM IMOB.fn_IMOB_Empreendimento_Conferencia(@IdEmpreendimento) c
        ORDER BY c.ORDEM;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível conferir o empreendimento. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Empreendimento_Excluir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Desativa (ou reativa, @Reativar = 1) um empreendimento.
                O botão Excluir manda para a lixeira (SIS_Lixeira_Excluir).
                Permissão: DESATIVAR em IMOB_EMPREENDIMENTO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Excluir @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Excluir]
    @IdUsuario  INT,
    @IdEmpreendimento  INT,
    @Reativar   BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Ativo      BIT;

    BEGIN TRY
        SET @Reativar = ISNULL(@Reativar, 0);
        SELECT @Ativo = t.ATIVO FROM IMOB.Empreendimento t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'DESATIVAR') = 0 THEN N'Você não tem permissão para desativar ou reativar empreendimentos.'
            WHEN @Ativo IS NULL THEN N'Registro não encontrado.'
            WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Empreendimento', @IdEmpreendimento) = 1 THEN N'O registro está na lixeira: recupere-o antes (Sistema › Lixeira).'
            WHEN @Ativo = 1 AND @Reativar = 1 THEN N'O registro já está ativo.'
            WHEN @Ativo = 0 AND @Reativar = 0 THEN N'O registro já está desativado.'
            WHEN @Reativar = 1 AND NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e INNER JOIN CAD.Centro_Custo cc ON cc.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND cc.ATIVO = 1) THEN N'O centro de custo desta obra está desativado: reative-o antes.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        UPDATE t
           SET t.ATIVO = @Reativar, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Empreendimento t
        WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND t.ATIVO <> @Reativar;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Reativar = 1 THEN N'Registro reativado.' ELSE N'Registro desativado (continua no histórico).' END AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível alterar a situação do registro. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Empreendimento_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui (@IdEmpreendimento vazio) ou altera uma obra à venda. O centro de custo tem
                de ser do tipo OBRA e ativo, e só serve a uma obra; depois de ter unidades, a
                obra não troca de centro. A ficha manda todos os campos: vazio apaga.
                Regra 8: pôr à venda (SITUACAO A_VENDA) sem o registro da incorporação avisa,
                bloqueia ou não confere (parâmetro IMOB_SEM_REGISTRO).
                Permissão: INCLUIR ou ALTERAR em IMOB_EMPREENDIMENTO.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON: codigo, nivel, mensagem,
                campo), como no Financeiro.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Gravar @IdUsuario = 2, @IdCentroCusto = 1, @Nome = N'Teste';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Gravar]
    @IdUsuario               INT,
    @IdEmpreendimento        INT             = NULL,
    @IdCentroCusto           INT,
    @Nome                    NVARCHAR(100),
    @Tipo                    VARCHAR(12)     = 'RESIDENCIAL',
    @Situacao                VARCHAR(12)     = 'PREPARACAO',
    @Cep                     VARCHAR(20)     = NULL,
    @Logradouro              NVARCHAR(150)   = NULL,
    @Numero                  NVARCHAR(20)    = NULL,
    @Complemento             NVARCHAR(60)    = NULL,
    @Bairro                  NVARCHAR(60)    = NULL,
    @Cidade                  NVARCHAR(60)    = NULL,
    @Uf                      VARCHAR(2)      = NULL,
    @Matricula               NVARCHAR(40)    = NULL,
    @Cartorio                NVARCHAR(100)   = NULL,
    @RegistroIncorporacao    NVARCHAR(40)    = NULL,
    @DtRegistro              DATE            = NULL,
    @Cno                     VARCHAR(20)     = NULL,
    @DtInicio                DATE            = NULL,
    @DtEntregaPrevista       DATE            = NULL,
    @CarenciaDias            SMALLINT        = NULL,
    @DtHabiteSe              DATE            = NULL,
    @DtEntrega               DATE            = NULL,
    @IdIndiceObra            INT             = NULL,
    @IdIndiceApos            INT             = NULL,
    @ComissaoPerc            DECIMAL(5,2)    = NULL,
    @RegimeTributacao        VARCHAR(20)     = NULL,
    @DtRegimeInicio          DATE            = NULL,
    @QtdUnidadesPrevista     SMALLINT        = NULL,
    @AreaTerreno             DECIMAL(12,4)   = NULL,
    @AreaConstruida          DECIMAL(12,4)   = NULL,
    @DescricaoContrato       NVARCHAR(4000)  = NULL,
    @Observacao              NVARCHAR(1000)  = NULL,
    @AvisosConfirmados       NVARCHAR(1000)  = NULL,
    @Motivo                  NVARCHAR(400)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Avisos     NVARCHAR(MAX) = N'[]';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Regra      TABLE (CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, CAMPO VARCHAR(40) NOT NULL);
    DECLARE @SituacaoAntes VARCHAR(12), @RegistroAntes NVARCHAR(40), @CentroAntes INT, @Nivel VARCHAR(12), @Existente INT;

    BEGIN TRY
        SET @Nome = LTRIM(RTRIM(ISNULL(@Nome, N'')));
        SET @Tipo = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Situacao = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Cep = CAD.fn_CAD_Somente_Digitos(ISNULL(@Cep, ''));
        SET @Logradouro = LTRIM(RTRIM(ISNULL(@Logradouro, N'')));
        SET @Numero = LTRIM(RTRIM(ISNULL(@Numero, N'')));
        SET @Complemento = LTRIM(RTRIM(ISNULL(@Complemento, N'')));
        SET @Bairro = LTRIM(RTRIM(ISNULL(@Bairro, N'')));
        SET @Cidade = LTRIM(RTRIM(ISNULL(@Cidade, N'')));
        SET @Uf = UPPER(LTRIM(RTRIM(ISNULL(@Uf, ''))));
        SET @Matricula = LTRIM(RTRIM(ISNULL(@Matricula, N'')));
        SET @Cartorio = LTRIM(RTRIM(ISNULL(@Cartorio, N'')));
        SET @RegistroIncorporacao = LTRIM(RTRIM(ISNULL(@RegistroIncorporacao, N'')));
        SET @Cno = CAD.fn_CAD_Somente_Digitos(ISNULL(@Cno, ''));
        SET @RegimeTributacao = UPPER(LTRIM(RTRIM(ISNULL(@RegimeTributacao, ''))));
        SET @DescricaoContrato = LTRIM(RTRIM(ISNULL(@DescricaoContrato, N'')));
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', CASE WHEN @IdEmpreendimento IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar empreendimentos.';
        IF @Recusa = N'' AND @IdEmpreendimento IS NOT NULL
        BEGIN
            SELECT @SituacaoAntes = e.SITUACAO, @RegistroAntes = e.REGISTRO_INCORPORACAO, @CentroAntes = e.ID_CENTRO_CUSTO FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento;
            SET @Recusa = CASE WHEN @SituacaoAntes IS NULL THEN N'Empreendimento não encontrado.'
                               WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Empreendimento', @IdEmpreendimento) = 1 THEN N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).' ELSE N'' END;
        END;
        IF @Recusa = N''
            SET @Recusa = CASE
                WHEN @Nome = N'' THEN N'Informe o nome do empreendimento.'
                WHEN @Tipo NOT IN ('RESIDENCIAL', 'COMERCIAL', 'MISTO', 'LOTEAMENTO') THEN N'Tipo inválido: residencial, comercial, misto ou loteamento.'
                WHEN @Situacao NOT IN ('PREPARACAO', 'A_VENDA', 'ENCERRADO') THEN N'Situação inválida: em preparação, à venda ou encerrado.'
                WHEN ISNULL(@IdCentroCusto, 0) <> ISNULL(@CentroAntes, 0)
                     AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo cc WHERE cc.ID_CENTRO_CUSTO = @IdCentroCusto AND cc.TIPO = 'OBRA' AND cc.ATIVO = 1) THEN N'Escolha um centro de custo ativo do tipo obra.'
                WHEN @CentroAntes <> @IdCentroCusto AND EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento) THEN N'A obra já tem unidades: não pode trocar de centro de custo.'
                WHEN @Cep <> '' AND LEN(@Cep) <> 8 THEN N'CEP inválido: são 8 números.'
                WHEN @Uf <> '' AND @Uf NOT LIKE '[A-Z][A-Z]' THEN N'UF inválida: são 2 letras.'
                WHEN @Cno <> '' AND LEN(@Cno) <> 12 THEN N'CNO inválido: são 12 números.'
                WHEN @CarenciaDias < 0 THEN N'A carência não pode ser negativa.'
                WHEN @ComissaoPerc NOT BETWEEN 0 AND 100 THEN N'A comissão é um percentual de 0 a 100.'
                WHEN @QtdUnidadesPrevista < 1 THEN N'O total de unidades da obra tem de ser maior que zero.'
                WHEN @AreaTerreno <= 0 OR @AreaConstruida <= 0 THEN N'A área tem de ser maior que zero.'
                WHEN @RegimeTributacao NOT IN ('', 'RET', 'LUCRO_PRESUMIDO') THEN N'Regime de tributação inválido: RET ou Lucro Presumido.'
                WHEN @RegimeTributacao = '' AND @DtRegimeInicio IS NOT NULL THEN N'Escolha o regime de tributação da data informada.'
                WHEN @DtEntregaPrevista < @DtInicio THEN N'A entrega prevista não pode ser antes do início da obra.'
                WHEN @DtHabiteSe < @DtInicio THEN N'A certidão de construção (habite-se) não pode ser antes do início da obra.'
                WHEN @DtEntrega < @DtInicio THEN N'A entrega das chaves não pode ser antes do início da obra.'
                WHEN EXISTS (SELECT 1 FROM (VALUES (@IdIndiceObra), (@IdIndiceApos)) v (ID) WHERE v.ID IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Indice i WHERE i.ID_INDICE = v.ID AND i.ATIVO = 1)) THEN N'O índice escolhido não existe ou está desativado.'
                ELSE N'' END;
        IF @Recusa = N''
        BEGIN
            SELECT @Existente = e.ID_EMPREENDIMENTO FROM IMOB.Empreendimento e WHERE e.ID_CENTRO_CUSTO = @IdCentroCusto AND e.ID_EMPREENDIMENTO <> ISNULL(@IdEmpreendimento, 0);
            IF @Existente IS NOT NULL
                SET @Recusa = CASE WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Empreendimento', @Existente) = 1 THEN N'O empreendimento deste centro de custo está na lixeira: recupere-o (Sistema › Lixeira).' ELSE N'Já existe um empreendimento com este centro de custo.' END;
        END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Nivel = UPPER(SIS.fn_SIS_Parametro('IMOB_SEM_REGISTRO'));
        IF @Situacao = 'A_VENDA' AND @RegistroIncorporacao = N'' AND @Nivel IN ('AVISO', 'BLOQUEIO') AND NOT (ISNULL(@SituacaoAntes, '') = 'A_VENDA' AND ISNULL(@RegistroAntes, N'x') = N'')
            INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('SEM_REGISTRO', @Nivel, N'A obra está sem o número do registro da incorporação no cartório. A lei exige o registro antes de vender na planta.', 'registroIncorporacao');

        -- Resultado das regras (mesmo formato do Financeiro)
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.CAMPO AS campo FROM @Regra r FOR JSON PATH), N'[]');
        IF EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.CODIGO;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;
        IF (EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM @Regra r WHERE r.NIVEL = 'AVISO' AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(CASE WHEN EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') THEN N'Informe o motivo para gravar.' ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(1 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;
        IF @IdEmpreendimento IS NULL
        BEGIN
            INSERT INTO IMOB.Empreendimento (ID_CENTRO_CUSTO, NOME, TIPO, SITUACAO, CEP, LOGRADOURO,
                                    NUMERO, COMPLEMENTO, BAIRRO, CIDADE, UF, MATRICULA,
                                    CARTORIO, REGISTRO_INCORPORACAO, DT_REGISTRO, CNO, DT_INICIO, DT_ENTREGA_PREVISTA,
                                    CARENCIA_DIAS, DT_HABITE_SE, DT_ENTREGA, ID_INDICE_OBRA, ID_INDICE_APOS, COMISSAO_PERC,
                                    REGIME_TRIBUTACAO, DT_REGIME_INICIO, QTD_UNIDADES_PREVISTA, AREA_TERRENO, AREA_CONSTRUIDA, DESCRICAO_CONTRATO,
                                    OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdCentroCusto, @Nome, @Tipo, @Situacao, @Cep, @Logradouro,
                                    @Numero, @Complemento, @Bairro, @Cidade, @Uf, @Matricula,
                                    @Cartorio, @RegistroIncorporacao, @DtRegistro, @Cno, @DtInicio, @DtEntregaPrevista,
                                    @CarenciaDias, @DtHabiteSe, @DtEntrega, @IdIndiceObra, @IdIndiceApos, @ComissaoPerc,
                                    @RegimeTributacao, @DtRegimeInicio, @QtdUnidadesPrevista, @AreaTerreno, @AreaConstruida, @DescricaoContrato,
                                    @Observacao, ISNULL(@Usuario, N'sistema'));
            SET @IdEmpreendimento = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE t
               SET t.ID_CENTRO_CUSTO = @IdCentroCusto, t.NOME = @Nome, t.TIPO = @Tipo, t.SITUACAO = @Situacao,
                   t.CEP = @Cep, t.LOGRADOURO = @Logradouro, t.NUMERO = @Numero, t.COMPLEMENTO = @Complemento,
                   t.BAIRRO = @Bairro, t.CIDADE = @Cidade, t.UF = @Uf, t.MATRICULA = @Matricula,
                   t.CARTORIO = @Cartorio, t.REGISTRO_INCORPORACAO = @RegistroIncorporacao, t.DT_REGISTRO = @DtRegistro, t.CNO = @Cno,
                   t.DT_INICIO = @DtInicio, t.DT_ENTREGA_PREVISTA = @DtEntregaPrevista, t.CARENCIA_DIAS = @CarenciaDias, t.DT_HABITE_SE = @DtHabiteSe,
                   t.DT_ENTREGA = @DtEntrega, t.ID_INDICE_OBRA = @IdIndiceObra, t.ID_INDICE_APOS = @IdIndiceApos, t.COMISSAO_PERC = @ComissaoPerc,
                   t.REGIME_TRIBUTACAO = @RegimeTributacao, t.DT_REGIME_INICIO = @DtRegimeInicio, t.QTD_UNIDADES_PREVISTA = @QtdUnidadesPrevista, t.AREA_TERRENO = @AreaTerreno,
                   t.AREA_CONSTRUIDA = @AreaConstruida, t.DESCRICAO_CONTRATO = @DescricaoContrato, t.OBSERVACAO = @Observacao,
                   t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
            FROM IMOB.Empreendimento t
            WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            SELECT N'IMOB.Empreendimento', @IdEmpreendimento, r.CODIGO, r.NIVEL, r.MENSAGEM, CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END, @IdUsuario, ISNULL(@Usuario, N'sistema')
            FROM @Regra r;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Empreendimento gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Já existe um empreendimento com este centro de custo.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o empreendimento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdEmpreendimento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Empreendimento_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Tela Empreendimentos e escolha da obra nas telas de Imóveis: uma linha por obra,
                com a empresa do centro de custo e as unidades por situação (só as ativas).
                DT_LIMITE_ENTREGA = entrega prevista + carência. Não lista a lixeira.
                Permissão: VER em Empreendimentos ou em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Listar]
    @IdUsuario     INT,
    @Situacao      VARCHAR(12) = NULL,
    @SomenteAtivos BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os empreendimentos.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT e.ID_EMPREENDIMENTO, e.NOME, e.TIPO, e.SITUACAO, e.ID_CENTRO_CUSTO, cc.CODIGO AS CENTRO_CODIGO, cc.DESCRICAO AS CENTRO_DESCRICAO,
               cc.ID_EMPRESA, em.RAZAO_SOCIAL AS EMPRESA_RAZAO_SOCIAL, em.NOME_FANTASIA AS EMPRESA_NOME_FANTASIA, em.CNPJ AS EMPRESA_CNPJ,
               e.CIDADE, e.UF, e.REGISTRO_INCORPORACAO, e.DT_INICIO, e.DT_ENTREGA_PREVISTA, e.CARENCIA_DIAS,
               DATEADD(DAY, ISNULL(e.CARENCIA_DIAS, 0), e.DT_ENTREGA_PREVISTA) AS DT_LIMITE_ENTREGA, e.DT_HABITE_SE, e.DT_ENTREGA, e.QTD_UNIDADES_PREVISTA,
               ISNULL(q.QTD, 0) AS QTD_UNIDADES, ISNULL(q.DISP, 0) AS QTD_DISPONIVEL, ISNULL(q.RES, 0) AS QTD_RESERVADA, ISNULL(q.VEND, 0) AS QTD_VENDIDA,
               ISNULL(q.PERM, 0) AS QTD_PERMUTADA, ISNULL(q.FORA, 0) AS QTD_FORA_VENDA,
               (SELECT COUNT(*) FROM IMOB.Vaga v WITH (NOLOCK) WHERE v.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND v.ATIVO = 1 AND v.DT_EXCLUSAO IS NULL) AS QTD_VAGAS,
               e.ATIVO, e.DT_CRIACAO, e.USUARIO_CRIACAO, e.DT_ALTERACAO, ISNULL(e.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Empreendimento e WITH (NOLOCK)
        INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO
        INNER JOIN CAD.Empresa em WITH (NOLOCK) ON em.ID_EMPRESA = cc.ID_EMPRESA
        LEFT  JOIN CAD.Indice io WITH (NOLOCK) ON io.ID_INDICE = e.ID_INDICE_OBRA
        LEFT  JOIN CAD.Indice ia WITH (NOLOCK) ON ia.ID_INDICE = e.ID_INDICE_APOS
        OUTER APPLY (SELECT COUNT(*) AS QTD,
                            SUM(CASE WHEN u.SITUACAO = 'DISPONIVEL' THEN 1 ELSE 0 END) AS DISP, SUM(CASE WHEN u.SITUACAO = 'RESERVADA' THEN 1 ELSE 0 END) AS RES,
                            SUM(CASE WHEN u.SITUACAO = 'VENDIDA' THEN 1 ELSE 0 END) AS VEND, SUM(CASE WHEN u.SITUACAO = 'PERMUTADA' THEN 1 ELSE 0 END) AS PERM,
                            SUM(CASE WHEN u.SITUACAO = 'FORA_VENDA' THEN 1 ELSE 0 END) AS FORA
                     FROM IMOB.Unidade u WITH (NOLOCK) WHERE u.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL) q
        WHERE e.DT_EXCLUSAO IS NULL
          AND (ISNULL(@Situacao, '') = '' OR e.SITUACAO = @Situacao)
          AND (ISNULL(@SomenteAtivos, 0) = 0 OR e.ATIVO = 1)
        ORDER BY e.ATIVO DESC, e.NOME;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os empreendimentos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Empreendimento_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Empreendimento_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Ficha de um empreendimento: todos os campos, a empresa, os índices e as
                quantidades. Permissão: VER em Empreendimentos. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Empreendimento_Obter @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Empreendimento_Obter]
    @IdUsuario         INT,
    @IdEmpreendimento  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Empreendimento_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os empreendimentos.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WITH (NOLOCK) WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento)
            THROW 50001, N'Empreendimento não encontrado.', 1;

        SELECT e.ID_EMPREENDIMENTO, e.NOME, e.TIPO, e.SITUACAO, e.ID_CENTRO_CUSTO, cc.CODIGO AS CENTRO_CODIGO, cc.DESCRICAO AS CENTRO_DESCRICAO,
               cc.ID_EMPRESA, em.RAZAO_SOCIAL AS EMPRESA_RAZAO_SOCIAL, em.NOME_FANTASIA AS EMPRESA_NOME_FANTASIA, em.CNPJ AS EMPRESA_CNPJ,
               e.CIDADE, e.UF, e.REGISTRO_INCORPORACAO, e.DT_INICIO, e.DT_ENTREGA_PREVISTA, e.CARENCIA_DIAS,
               DATEADD(DAY, ISNULL(e.CARENCIA_DIAS, 0), e.DT_ENTREGA_PREVISTA) AS DT_LIMITE_ENTREGA, e.DT_HABITE_SE, e.DT_ENTREGA, e.QTD_UNIDADES_PREVISTA,
               e.CEP, e.LOGRADOURO, e.NUMERO, e.COMPLEMENTO, e.BAIRRO, e.MATRICULA, e.CARTORIO, e.DT_REGISTRO, e.CNO,
               e.ID_INDICE_OBRA, ISNULL(io.CODIGO, '') AS INDICE_OBRA_CODIGO, e.ID_INDICE_APOS, ISNULL(ia.CODIGO, '') AS INDICE_APOS_CODIGO,
               e.COMISSAO_PERC, e.REGIME_TRIBUTACAO, e.DT_REGIME_INICIO, e.AREA_TERRENO, e.AREA_CONSTRUIDA, e.DESCRICAO_CONTRATO, e.OBSERVACAO,
               CAST(CASE WHEN e.DT_EXCLUSAO IS NULL THEN 0 ELSE 1 END AS BIT) AS NA_LIXEIRA,
               ISNULL(q.QTD, 0) AS QTD_UNIDADES, ISNULL(q.DISP, 0) AS QTD_DISPONIVEL, ISNULL(q.RES, 0) AS QTD_RESERVADA, ISNULL(q.VEND, 0) AS QTD_VENDIDA,
               ISNULL(q.PERM, 0) AS QTD_PERMUTADA, ISNULL(q.FORA, 0) AS QTD_FORA_VENDA,
               (SELECT COUNT(*) FROM IMOB.Vaga v WITH (NOLOCK) WHERE v.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND v.ATIVO = 1 AND v.DT_EXCLUSAO IS NULL) AS QTD_VAGAS,
               e.ATIVO, e.DT_CRIACAO, e.USUARIO_CRIACAO, e.DT_ALTERACAO, ISNULL(e.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Empreendimento e WITH (NOLOCK)
        INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO
        INNER JOIN CAD.Empresa em WITH (NOLOCK) ON em.ID_EMPRESA = cc.ID_EMPRESA
        LEFT  JOIN CAD.Indice io WITH (NOLOCK) ON io.ID_INDICE = e.ID_INDICE_OBRA
        LEFT  JOIN CAD.Indice ia WITH (NOLOCK) ON ia.ID_INDICE = e.ID_INDICE_APOS
        OUTER APPLY (SELECT COUNT(*) AS QTD,
                            SUM(CASE WHEN u.SITUACAO = 'DISPONIVEL' THEN 1 ELSE 0 END) AS DISP, SUM(CASE WHEN u.SITUACAO = 'RESERVADA' THEN 1 ELSE 0 END) AS RES,
                            SUM(CASE WHEN u.SITUACAO = 'VENDIDA' THEN 1 ELSE 0 END) AS VEND, SUM(CASE WHEN u.SITUACAO = 'PERMUTADA' THEN 1 ELSE 0 END) AS PERM,
                            SUM(CASE WHEN u.SITUACAO = 'FORA_VENDA' THEN 1 ELSE 0 END) AS FORA
                     FROM IMOB.Unidade u WITH (NOLOCK) WHERE u.ID_EMPREENDIMENTO = e.ID_EMPREENDIMENTO AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL) q
        WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o empreendimento. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Excluir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Desativa (ou reativa, @Reativar = 1) uma unidade. Reservada,
                vendida, permutada ou com vaga, recusa.
                O botão Excluir manda para a lixeira (SIS_Lixeira_Excluir).
                Permissão: DESATIVAR em IMOB_UNIDADE. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Excluir @IdUsuario = 2, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Excluir]
    @IdUsuario  INT,
    @IdUnidade  INT,
    @Reativar   BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Ativo      BIT;

    BEGIN TRY
        SET @Reativar = ISNULL(@Reativar, 0);
        SELECT @Ativo = t.ATIVO FROM IMOB.Unidade t WHERE t.ID_UNIDADE = @IdUnidade;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'DESATIVAR') = 0 THEN N'Você não tem permissão para desativar ou reativar unidades.'
            WHEN @Ativo IS NULL THEN N'Registro não encontrado.'
            WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Unidade', @IdUnidade) = 1 THEN N'O registro está na lixeira: recupere-o antes (Sistema › Lixeira).'
            WHEN @Ativo = 1 AND @Reativar = 1 THEN N'O registro já está ativo.'
            WHEN @Ativo = 0 AND @Reativar = 0 THEN N'O registro já está desativado.'
            WHEN @Reativar = 0 AND EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade AND u.SITUACAO NOT IN ('DISPONIVEL', 'FORA_VENDA')) THEN N'Só dá para desativar unidade disponível ou fora de venda.'
            WHEN @Reativar = 0 AND EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_UNIDADE = @IdUnidade) THEN N'A unidade tem vagas: deixe as vagas livres antes.'
            WHEN @Reativar = 1 AND NOT EXISTS (SELECT 1 FROM IMOB.Unidade t INNER JOIN IMOB.Empreendimento e ON e.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO WHERE t.ID_UNIDADE = @IdUnidade AND e.ATIVO = 1) THEN N'O empreendimento está desativado: reative-o antes.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        UPDATE t
           SET t.ATIVO = @Reativar, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Unidade t
        WHERE t.ID_UNIDADE = @IdUnidade AND t.ATIVO <> @Reativar;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Reativar = 1 THEN N'Registro reativado.' ELSE N'Registro desativado (continua no histórico).' END AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível alterar a situação do registro. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui (@IdUnidade vazio) ou altera uma unidade. A nova nasce Disponível; a
                situação só muda pela IMOB_Unidade_Situacao_Gravar. Não pode repetir número nem
                número da unidade no mesmo bloco; a unidade não troca de obra. A ficha manda
                todos os campos: vazio apaga.
                Unidade vendida ou permutada: mudar número, área ou fração já preenchidos pede
                motivo (o contrato foi feito com os dados antigos); preencher o que falta, não.
                Permissão: INCLUIR ou ALTERAR em IMOB_UNIDADE.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON: codigo, nivel, mensagem,
                campo), como no Financeiro.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @Tipo = 'SALA', @Numero = '105';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Gravar]
    @IdUsuario               INT,
    @IdUnidade               INT             = NULL,
    @IdEmpreendimento        INT,
    @IdBloco                 INT             = NULL,
    @Tipo                    VARCHAR(12),
    @Numero                  VARCHAR(20),
    @NumeroUnidade           VARCHAR(10)     = NULL,
    @Pavimento               SMALLINT        = NULL,
    @Dormitorios             TINYINT         = NULL,
    @Suites                  TINYINT         = NULL,
    @Banheiros               TINYINT         = NULL,
    @Comodos                 NVARCHAR(1000)  = NULL,
    @AreaPrivativa           DECIMAL(12,4)   = NULL,
    @AreaPrivativaPadrao     DECIMAL(12,4)   = NULL,
    @AreaPrivativaDiferente  DECIMAL(12,4)   = NULL,
    @AreaVaranda             DECIMAL(12,4)   = NULL,
    @AreaGaragem             DECIMAL(12,4)   = NULL,
    @AreaComum               DECIMAL(12,4)   = NULL,
    @AreaTotal               DECIMAL(12,4)   = NULL,
    @AreaDescoberta          DECIMAL(12,4)   = NULL,
    @FracaoIdeal             DECIMAL(9,6)    = NULL,
    @FracaoTerreno           DECIMAL(12,4)   = NULL,
    @Matricula               NVARCHAR(40)    = NULL,
    @Confrontacoes           NVARCHAR(1000)  = NULL,
    @DescricaoContrato       NVARCHAR(4000)  = NULL,
    @Observacao              NVARCHAR(1000)  = NULL,
    @AvisosConfirmados       NVARCHAR(1000)  = NULL,
    @Motivo                  NVARCHAR(400)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Avisos     NVARCHAR(MAX) = N'[]';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Regra      TABLE (CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, CAMPO VARCHAR(40) NOT NULL);
    DECLARE @Situacao VARCHAR(12), @ObraAntes INT, @Nova BIT = CASE WHEN @IdUnidade IS NULL THEN 1 ELSE 0 END;

    BEGIN TRY
        SET @Tipo = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Numero = UPPER(LTRIM(RTRIM(ISNULL(@Numero, ''))));
        SET @NumeroUnidade = UPPER(LTRIM(RTRIM(ISNULL(@NumeroUnidade, ''))));
        SET @Comodos = LTRIM(RTRIM(ISNULL(@Comodos, N'')));
        SET @Matricula = LTRIM(RTRIM(ISNULL(@Matricula, N'')));
        SET @Confrontacoes = LTRIM(RTRIM(ISNULL(@Confrontacoes, N'')));
        SET @DescricaoContrato = LTRIM(RTRIM(ISNULL(@DescricaoContrato, N'')));
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', CASE WHEN @Nova = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar unidades.';
        IF @Recusa = N'' AND @Nova = 0
        BEGIN
            SELECT @Situacao = u.SITUACAO, @ObraAntes = u.ID_EMPREENDIMENTO FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade;
            SET @Recusa = CASE WHEN @Situacao IS NULL THEN N'Unidade não encontrada.'
                               WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Unidade', @IdUnidade) = 1 THEN N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).'
                               WHEN @ObraAntes <> ISNULL(@IdEmpreendimento, 0) THEN N'A unidade não pode trocar de obra.' ELSE N'' END;
        END;
        IF @Recusa = N''
            SET @Recusa = CASE
                WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
                WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.ATIVO = 1) THEN N'O bloco escolhido não é desta obra ou está desativado.'
                WHEN @Tipo NOT IN ('APARTAMENTO', 'SALA', 'LOJA', 'CASA', 'LOTE') THEN N'Tipo inválido: apartamento, sala, loja, casa ou lote.'
                WHEN @Numero = '' THEN N'Informe o número da unidade.'
                WHEN @Suites > @Dormitorios THEN N'As suítes já contam nos dormitórios: não podem ser mais do que eles.'
                WHEN @AreaPrivativa < 0 OR @AreaPrivativaPadrao < 0 OR @AreaPrivativaDiferente < 0 OR @AreaVaranda < 0 OR @AreaGaragem < 0 OR @AreaComum < 0
                     OR @AreaTotal < 0 OR @AreaDescoberta < 0 OR @FracaoTerreno < 0 THEN N'A área não pode ser negativa.'
                WHEN @FracaoIdeal <= 0 OR @FracaoIdeal > 100 THEN N'A fração ideal é um percentual maior que 0 e até 100.'
                WHEN EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(u.ID_BLOCO, 0) = ISNULL(@IdBloco, 0) AND u.TIPO = @Tipo AND u.NUMERO = @Numero AND u.ID_UNIDADE <> ISNULL(@IdUnidade, 0))
                     THEN N'Já existe ' + IMOB.fn_IMOB_Unidade_Nome(@Tipo, @Numero) + N' nesta obra (veja também a lixeira).'
                WHEN @NumeroUnidade <> '' AND EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(u.ID_BLOCO, 0) = ISNULL(@IdBloco, 0) AND u.NUMERO_UNIDADE = @NumeroUnidade AND u.ID_UNIDADE <> ISNULL(@IdUnidade, 0))
                     THEN N'O número da unidade ' + CONVERT(NVARCHAR(10), @NumeroUnidade) + N' já é de outra unidade desta obra (veja também a lixeira).'
                ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF @Situacao IN ('VENDIDA', 'PERMUTADA')
           AND EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade
                       AND (u.NUMERO <> @Numero OR u.TIPO <> @Tipo OR (u.NUMERO_UNIDADE <> '' AND u.NUMERO_UNIDADE <> @NumeroUnidade)
                            OR (u.AREA_PRIVATIVA IS NOT NULL AND ISNULL(@AreaPrivativa, -1) <> u.AREA_PRIVATIVA) OR (u.AREA_PRIVATIVA_PADRAO IS NOT NULL AND ISNULL(@AreaPrivativaPadrao, -1) <> u.AREA_PRIVATIVA_PADRAO) OR (u.AREA_PRIVATIVA_DIFERENTE IS NOT NULL AND ISNULL(@AreaPrivativaDiferente, -1) <> u.AREA_PRIVATIVA_DIFERENTE) OR (u.AREA_COMUM IS NOT NULL AND ISNULL(@AreaComum, -1) <> u.AREA_COMUM) OR (u.AREA_TOTAL IS NOT NULL AND ISNULL(@AreaTotal, -1) <> u.AREA_TOTAL) OR (u.AREA_DESCOBERTA IS NOT NULL AND ISNULL(@AreaDescoberta, -1) <> u.AREA_DESCOBERTA) OR (u.FRACAO_IDEAL IS NOT NULL AND ISNULL(@FracaoIdeal, -1) <> u.FRACAO_IDEAL) OR (u.FRACAO_TERRENO IS NOT NULL AND ISNULL(@FracaoTerreno, -1) <> u.FRACAO_TERRENO)))
            INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('UNIDADE_VENDIDA', 'MOTIVO', N'A unidade está ' + LOWER(IMOB.fn_IMOB_Situacao_Nome(@Situacao)) + N': o contrato foi feito com o número, as áreas e a fração antigos. Informe o motivo da mudança.', 'numero');

        -- Resultado das regras (mesmo formato do Financeiro)
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.CAMPO AS campo FROM @Regra r FOR JSON PATH), N'[]');
        IF EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.CODIGO;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;
        IF (EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM @Regra r WHERE r.NIVEL = 'AVISO' AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(CASE WHEN EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') THEN N'Informe o motivo para gravar.' ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(1 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;
        IF @Nova = 1
        BEGIN
            INSERT INTO IMOB.Unidade (ID_EMPREENDIMENTO, ID_BLOCO, TIPO, NUMERO, NUMERO_UNIDADE, PAVIMENTO,
                                    DORMITORIOS, SUITES, BANHEIROS, COMODOS, AREA_PRIVATIVA, AREA_PRIVATIVA_PADRAO,
                                    AREA_PRIVATIVA_DIFERENTE, AREA_VARANDA, AREA_GARAGEM, AREA_COMUM, AREA_TOTAL, AREA_DESCOBERTA,
                                    FRACAO_IDEAL, FRACAO_TERRENO, MATRICULA, CONFRONTACOES, DESCRICAO_CONTRATO, OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdEmpreendimento, @IdBloco, @Tipo, @Numero, @NumeroUnidade, @Pavimento,
                                    @Dormitorios, @Suites, @Banheiros, @Comodos, @AreaPrivativa, @AreaPrivativaPadrao,
                                    @AreaPrivativaDiferente, @AreaVaranda, @AreaGaragem, @AreaComum, @AreaTotal, @AreaDescoberta,
                                    @FracaoIdeal, @FracaoTerreno, @Matricula, @Confrontacoes, @DescricaoContrato, @Observacao, ISNULL(@Usuario, N'sistema'));
            SET @IdUnidade = SCOPE_IDENTITY();
            INSERT INTO IMOB.Unidade_Situacao (ID_UNIDADE, SITUACAO, ORIGEM, USUARIO_CRIACAO) VALUES (@IdUnidade, 'DISPONIVEL', 'CADASTRO', ISNULL(@Usuario, N'sistema'));
        END
        ELSE
            UPDATE t
               SET t.ID_EMPREENDIMENTO = @IdEmpreendimento, t.ID_BLOCO = @IdBloco, t.TIPO = @Tipo, t.NUMERO = @Numero,
                   t.NUMERO_UNIDADE = @NumeroUnidade, t.PAVIMENTO = @Pavimento, t.DORMITORIOS = @Dormitorios, t.SUITES = @Suites,
                   t.BANHEIROS = @Banheiros, t.COMODOS = @Comodos, t.AREA_PRIVATIVA = @AreaPrivativa, t.AREA_PRIVATIVA_PADRAO = @AreaPrivativaPadrao,
                   t.AREA_PRIVATIVA_DIFERENTE = @AreaPrivativaDiferente, t.AREA_VARANDA = @AreaVaranda, t.AREA_GARAGEM = @AreaGaragem, t.AREA_COMUM = @AreaComum,
                   t.AREA_TOTAL = @AreaTotal, t.AREA_DESCOBERTA = @AreaDescoberta, t.FRACAO_IDEAL = @FracaoIdeal, t.FRACAO_TERRENO = @FracaoTerreno,
                   t.MATRICULA = @Matricula, t.CONFRONTACOES = @Confrontacoes, t.DESCRICAO_CONTRATO = @DescricaoContrato, t.OBSERVACAO = @Observacao,
                   t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
            FROM IMOB.Unidade t
            WHERE t.ID_UNIDADE = @IdUnidade;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            SELECT N'IMOB.Unidade', @IdUnidade, r.CODIGO, r.NIVEL, r.MENSAGEM, CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END, @IdUsuario, ISNULL(@Usuario, N'sistema')
            FROM @Regra r;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Unidade gravada.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este número acabou de ser usado em outra unidade desta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a unidade. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Tela Unidades: filtros por obra, bloco, tipo, situação, pavimento e busca (número,
                número da unidade, vaga ou obra). Ordem do prédio: bloco, pavimento, número.
                Não lista a lixeira. Permissão: VER em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT           = NULL,
    @IdBloco           INT           = NULL,
    @Tipo              VARCHAR(12)   = NULL,
    @Situacao          VARCHAR(12)   = NULL,
    @Pavimento         SMALLINT      = NULL,
    @Busca             NVARCHAR(60)  = NULL,
    @SomenteAtivos     BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as unidades.', 1;

        SET @EtapaAtual = 'Consulta';
        SET @Busca = REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Busca, N''))), N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]');

        SELECT u.ID_UNIDADE, u.ID_EMPREENDIMENTO, u.EMPREENDIMENTO, u.ID_BLOCO, u.BLOCO, u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, u.NOME, u.PAVIMENTO, u.PAVIMENTO_NOME,
               u.SITUACAO, u.SITUACAO_NOME, u.DORMITORIOS, u.SUITES, u.BANHEIROS, u.AREA_PRIVATIVA, u.AREA_COMUM, u.AREA_TOTAL, u.AREA_DESCOBERTA, u.FRACAO_IDEAL,
               u.QTD_VAGAS, u.VAGAS, u.ATIVO, u.DT_ALTERACAO, u.USUARIO_ALTERACAO
        FROM IMOB.vw_IMOB_Unidade u WITH (NOLOCK)
        WHERE u.NA_LIXEIRA = 0
          AND (@IdEmpreendimento IS NULL OR u.ID_EMPREENDIMENTO = @IdEmpreendimento)
          AND (@IdBloco IS NULL OR u.ID_BLOCO = @IdBloco)
          AND (ISNULL(@Tipo, '') = '' OR u.TIPO = @Tipo)
          AND (ISNULL(@Situacao, '') = '' OR u.SITUACAO = @Situacao)
          AND (@Pavimento IS NULL OR u.PAVIMENTO = @Pavimento)
          AND (ISNULL(@SomenteAtivos, 0) = 0 OR u.ATIVO = 1)
          AND (@Busca = N'' OR u.NOME COLLATE Latin1_General_CI_AI LIKE N'%' + @Busca + N'%' OR u.EMPREENDIMENTO COLLATE Latin1_General_CI_AI LIKE N'%' + @Busca + N'%'
               OR u.NUMERO_UNIDADE LIKE @Busca
               OR EXISTS (SELECT 1 FROM IMOB.Vaga v WITH (NOLOCK) WHERE v.ID_UNIDADE = u.ID_UNIDADE AND v.DT_EXCLUSAO IS NULL AND v.NUMERO LIKE @Busca))
        ORDER BY u.EMPREENDIMENTO, u.BLOCO_ORDEM, u.BLOCO, u.PAVIMENTO, u.TIPO, TRY_CONVERT(INT, u.NUMERO), u.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as unidades. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Lote_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Lote_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui várias unidades de uma vez, por pavimento, tudo ou nada, com número de lote.
                Do pavimento @PavimentoDe ao @PavimentoAte, @QtdPorPavimento em cada um. Número:
                  @Digitos 1 ou 2: pavimento + ordem (2º pavimento, 3ª: 23 ou 203);
                  @Digitos 0: em sequência, a partir de @NumeroInicial.
                @UnidadeInicial preenche o número da unidade no registro, em sequência.
                @SomenteConferir = 1 (padrão): só a prévia. Se algum número já existe, nada entra.
                Todas nascem Disponíveis; áreas e frações entram depois, na ficha.
                Permissão: INCLUIR em IMOB_UNIDADE.
                Devolve SUCESSO, MENSAGEM, QTD, ITENS (JSON) e ID_LOTE.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Lote_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @Tipo = 'SALA', @PavimentoDe = 1, @PavimentoAte = 2, @QtdPorPavimento = 12;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Lote_Gravar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT,
    @IdBloco           INT         = NULL,
    @Tipo              VARCHAR(12),
    @PavimentoDe       SMALLINT,
    @PavimentoAte      SMALLINT    = NULL,
    @QtdPorPavimento   SMALLINT,
    @Digitos           TINYINT     = 2,
    @NumeroInicial     INT         = 1,
    @UnidadeInicial    INT         = NULL,
    @SomenteConferir   BIT         = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Lote_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Max INT = ISNULL(NULLIF(SIS.fn_SIS_Parametro_Inteiro('IMOB_LOTE_MAX'), 0), 300);
    DECLARE @Qtd INT, @IdLote BIGINT, @Itens NVARCHAR(MAX), @Repetidas NVARCHAR(MAX), @Descricao NVARCHAR(400);
    DECLARE @I TABLE (ORDEM INT NOT NULL, PAVIMENTO SMALLINT NOT NULL, NUMERO VARCHAR(20) NOT NULL, NUMERO_UNIDADE VARCHAR(10) NOT NULL, NOME NVARCHAR(40) NOT NULL, EXISTE BIT NOT NULL);

    BEGIN TRY
        SET @Tipo = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @PavimentoAte = ISNULL(@PavimentoAte, @PavimentoDe);
        SET @NumeroInicial = ISNULL(@NumeroInicial, 1);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @Digitos = ISNULL(@Digitos, 2);
        SET @Qtd = (CONVERT(INT, @PavimentoAte) - @PavimentoDe + 1) * @QtdPorPavimento;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para incluir unidades.';
        ELSE
            SET @Recusa = CASE
                WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
                WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.ATIVO = 1) THEN N'O bloco escolhido não é desta obra ou está desativado.'
                WHEN @Tipo NOT IN ('APARTAMENTO', 'SALA', 'LOJA', 'CASA', 'LOTE') THEN N'Tipo inválido: apartamento, sala, loja, casa ou lote.'
                WHEN @PavimentoDe IS NULL OR @PavimentoAte < @PavimentoDe THEN N'Confira os pavimentos: o último não pode ser antes do primeiro.'
                WHEN ISNULL(@QtdPorPavimento, 0) < 1 THEN N'Informe quantas unidades há por pavimento.'
                WHEN @Digitos > 2 THEN N'Numeração inválida.'
                WHEN @Digitos > 0 AND @PavimentoDe < 1 THEN N'No térreo e no subsolo, use a numeração em sequência.'
                WHEN @Digitos = 1 AND @QtdPorPavimento > 9 THEN N'Com mais de 9 unidades por pavimento, use 2 algarismos depois do pavimento.'
                WHEN @Digitos = 2 AND @QtdPorPavimento > 99 THEN N'São no máximo 99 unidades por pavimento.'
                WHEN @NumeroInicial < 0 OR @UnidadeInicial < 0 THEN N'O primeiro número não pode ser negativo.'
                WHEN @Qtd > @Max THEN N'São ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidades; o limite é ' + CONVERT(NVARCHAR(10), @Max) + N' de cada vez.'
                ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        WITH N AS (SELECT TOP (@Qtd) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS N FROM sys.all_columns a CROSS JOIN sys.all_columns b)
        INSERT INTO @I (ORDEM, PAVIMENTO, NUMERO, NUMERO_UNIDADE, NOME, EXISTE)
        SELECT x.N, x.PAV, x.NUM, x.UNI, IMOB.fn_IMOB_Unidade_Nome(@Tipo, x.NUM),
               CASE WHEN EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(u.ID_BLOCO, 0) = ISNULL(@IdBloco, 0)
                                   AND ((u.TIPO = @Tipo AND u.NUMERO = x.NUM) OR (x.UNI <> '' AND u.NUMERO_UNIDADE = x.UNI))) THEN 1 ELSE 0 END
        FROM (SELECT n.N, p.PAV, CONVERT(VARCHAR(20), CASE @Digitos WHEN 0 THEN @NumeroInicial + n.N WHEN 1 THEN p.PAV * 10 + p.POS ELSE p.PAV * 100 + p.POS END) AS NUM,
                     CASE WHEN @UnidadeInicial IS NULL THEN '' ELSE CONVERT(VARCHAR(10), @UnidadeInicial + n.N) END AS UNI
              FROM N n CROSS APPLY (SELECT CONVERT(INT, @PavimentoDe + n.N / @QtdPorPavimento) AS PAV, CONVERT(INT, n.N % @QtdPorPavimento + 1) AS POS) p) x;

        SET @Itens = ISNULL((SELECT i.NUMERO AS numero, i.NOME AS nome, i.NUMERO_UNIDADE AS numeroUnidade, i.PAVIMENTO AS pavimento, CAST(i.EXISTE AS BIT) AS existe FROM @I i ORDER BY i.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SELECT @Repetidas = STRING_AGG(CONVERT(NVARCHAR(MAX), i.NOME), N', ') WITHIN GROUP (ORDER BY i.ORDEM) FROM @I i WHERE i.EXISTE = 1;
        IF @Repetidas IS NOT NULL OR @SomenteConferir = 1
        BEGIN
            SELECT CAST(CASE WHEN @Repetidas IS NULL THEN 1 ELSE 0 END AS BIT) AS SUCESSO, CAST(CASE WHEN @Repetidas IS NULL THEN N'Serão incluídas ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidades.' ELSE LEFT(N'Nada foi incluído. Já existem (veja também a lixeira): ' + @Repetidas + N'.', 400) END AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @Descricao = LEFT(CONVERT(NVARCHAR(10), @Qtd) + N' unidades: ' + (SELECT e.NOME FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento), 400);
        BEGIN TRANSACTION;
            EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'IMOB_UNIDADE', @Descricao = @Descricao, @TabelaReferencia = N'IMOB.Empreendimento', @IdReferencia = @IdEmpreendimento, @IdLote = @IdLote OUTPUT;
            INSERT INTO IMOB.Unidade (ID_EMPREENDIMENTO, ID_BLOCO, TIPO, NUMERO, NUMERO_UNIDADE, PAVIMENTO, ID_LOTE, USUARIO_CRIACAO)
            SELECT @IdEmpreendimento, @IdBloco, @Tipo, i.NUMERO, i.NUMERO_UNIDADE, i.PAVIMENTO, @IdLote, ISNULL(@Usuario, N'sistema') FROM @I i ORDER BY i.ORDEM;
            INSERT INTO IMOB.Unidade_Situacao (ID_UNIDADE, SITUACAO, ORIGEM, USUARIO_CRIACAO)
            SELECT u.ID_UNIDADE, 'DISPONIVEL', 'CADASTRO', ISNULL(@Usuario, N'sistema') FROM IMOB.Unidade u WHERE u.ID_LOTE = @IdLote;
            EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Incluídas ' + CONVERT(NVARCHAR(10), @Qtd) + N' unidades (lote ' + CONVERT(NVARCHAR(20), @IdLote) + N').' AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, @IdLote AS ID_LOTE;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Um dos números acabou de ser incluído por outra pessoa. Nada foi gravado.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível incluir as unidades. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Ficha de uma unidade: todos os campos, com as vagas dela.
                Permissão: VER em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Obter @IdUsuario = 2, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Obter]
    @IdUsuario  INT,
    @IdUnidade  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Obter]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as unidades.', 1;

        SET @EtapaAtual = 'Consulta';
        IF NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WITH (NOLOCK) WHERE u.ID_UNIDADE = @IdUnidade)
            THROW 50001, N'Unidade não encontrada.', 1;

        SELECT u.* FROM IMOB.vw_IMOB_Unidade u WITH (NOLOCK) WHERE u.ID_UNIDADE = @IdUnidade;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a unidade. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Situacao_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Situacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Muda a situação da unidade, com motivo, e guarda no histórico. Até o módulo de
                Vendas ficar pronto, é por aqui que a administradora marca reservada, vendida ou
                permutada; depois, só "Fora de venda" continua manual (regra 3 do desenho).
                Permissão: SITUACAO em IMOB_UNIDADE. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Situacao_Gravar @IdUsuario = 2, @IdUnidade = 1, @Situacao = 'FORA_VENDA', @Motivo = N'Unidade dos sócios';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Situacao_Gravar]
    @IdUsuario  INT,
    @IdUnidade  INT,
    @Situacao   VARCHAR(12),
    @Motivo     NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Situacao_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Antes      VARCHAR(12), @Ativo BIT, @Nome NVARCHAR(40);

    BEGIN TRY
        SET @Situacao = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Motivo   = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Usuario  = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        BEGIN TRANSACTION;
        SELECT @Antes = u.SITUACAO, @Ativo = u.ATIVO, @Nome = IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) FROM IMOB.Unidade u WITH (UPDLOCK, HOLDLOCK) WHERE u.ID_UNIDADE = @IdUnidade;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'SITUACAO') = 0 THEN N'Você não tem permissão para mudar a situação da unidade.'
            WHEN @Antes IS NULL THEN N'Unidade não encontrada.'
            WHEN @Ativo = 0 THEN N'A unidade está desativada ou na lixeira: reative antes.'
            WHEN @Situacao NOT IN ('DISPONIVEL', 'RESERVADA', 'VENDIDA', 'PERMUTADA', 'FORA_VENDA') THEN N'Escolha a situação da unidade.'
            WHEN @Situacao = @Antes THEN N'A unidade já está nesta situação.'
            WHEN LEN(@Motivo) < 5 THEN N'Informe o motivo (pelo menos 5 letras).'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        UPDATE u SET u.SITUACAO = @Situacao, u.DT_ALTERACAO = SYSDATETIME(), u.USUARIO_ALTERACAO = @Usuario FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade;
        INSERT INTO IMOB.Unidade_Situacao (ID_UNIDADE, SITUACAO_ANTES, SITUACAO, MOTIVO, ORIGEM, USUARIO_CRIACAO)
        VALUES (@IdUnidade, @Antes, @Situacao, @Motivo, 'MANUAL', ISNULL(@Usuario, N'sistema'));
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(@Nome + N': ' + IMOB.fn_IMOB_Situacao_Nome(@Situacao) + N'.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível mudar a situação da unidade. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdUnidade AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Situacao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Situacao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Histórico da situação de uma unidade, da mais nova para a mais antiga.
                Permissão: VER em Unidades. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Unidade_Situacao_Listar @IdUsuario = 2, @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Situacao_Listar]
    @IdUsuario  INT,
    @IdUnidade  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Situacao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as unidades.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT s.ID_UNIDADE_SITUACAO, s.SITUACAO_ANTES, IMOB.fn_IMOB_Situacao_Nome(s.SITUACAO_ANTES) AS SITUACAO_ANTES_NOME,
               s.SITUACAO, IMOB.fn_IMOB_Situacao_Nome(s.SITUACAO) AS SITUACAO_NOME, s.MOTIVO, s.ORIGEM, s.DT_CRIACAO, s.USUARIO_CRIACAO
        FROM IMOB.Unidade_Situacao s WITH (NOLOCK)
        WHERE s.ID_UNIDADE = @IdUnidade
        ORDER BY s.ID_UNIDADE_SITUACAO DESC;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o histórico da situação. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Trava_Conferir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Trava_Conferir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Trava própria de IMOB.Unidade e IMOB.Vaga para a lixeira e o desfazer
                (SIS.Tabela_Config.PROC_VALIDAR). @Mensagem vazia = pode.
                Unidade: LIXEIRA só disponível ou fora de venda; DESFAZER recusa na vendida ou
                permutada (acerta-se pela ficha, com motivo). Vaga: LIXEIRA só a livre.
                Uso interno (DENY para a API).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Trava_Conferir]
    @Tabela      NVARCHAR(256),
    @IdRegistro  BIGINT,
    @Operacao    VARCHAR(20),
    @Mensagem    NVARCHAR(400) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Situacao VARCHAR(12);
    SET @Mensagem = N'';

    IF @Tabela = N'IMOB.Vaga'
    BEGIN
        IF @Operacao = 'LIXEIRA' AND EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_VAGA = @IdRegistro AND v.ID_UNIDADE IS NOT NULL)
            SET @Mensagem = N'A vaga é de uma unidade: deixe-a livre antes.';
        RETURN;
    END;

    SELECT @Situacao = u.SITUACAO FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdRegistro;
    IF @Operacao = 'LIXEIRA' AND @Situacao NOT IN ('DISPONIVEL', 'FORA_VENDA')
        SET @Mensagem = N'Só dá para excluir unidade disponível ou fora de venda.';
    IF @Operacao = 'DESFAZER' AND @Situacao IN ('VENDIDA', 'PERMUTADA')
        SET @Mensagem = N'A unidade está vendida ou permutada: acerte pela ficha, com o motivo.';
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Vaga_Excluir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Vaga_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Desativa (ou reativa, @Reativar = 1) uma vaga. A que é de uma
                unidade precisa ficar livre antes.
                O botão Excluir manda para a lixeira (SIS_Lixeira_Excluir).
                Permissão: DESATIVAR em IMOB_UNIDADE. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Vaga_Excluir @IdUsuario = 2, @IdVaga = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Vaga_Excluir]
    @IdUsuario  INT,
    @IdVaga  INT,
    @Reativar   BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Vaga_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Ativo      BIT;

    BEGIN TRY
        SET @Reativar = ISNULL(@Reativar, 0);
        SELECT @Ativo = t.ATIVO FROM IMOB.Vaga t WHERE t.ID_VAGA = @IdVaga;

        SET @Recusa = CASE
            WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'DESATIVAR') = 0 THEN N'Você não tem permissão para desativar ou reativar vagas.'
            WHEN @Ativo IS NULL THEN N'Registro não encontrado.'
            WHEN SIS.fn_SIS_Na_Lixeira(N'IMOB.Vaga', @IdVaga) = 1 THEN N'O registro está na lixeira: recupere-o antes (Sistema › Lixeira).'
            WHEN @Ativo = 1 AND @Reativar = 1 THEN N'O registro já está ativo.'
            WHEN @Ativo = 0 AND @Reativar = 0 THEN N'O registro já está desativado.'
            WHEN @Reativar = 0 AND EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_VAGA = @IdVaga AND v.ID_UNIDADE IS NOT NULL) THEN N'A vaga é de uma unidade: deixe-a livre antes.'
            WHEN @Reativar = 1 AND NOT EXISTS (SELECT 1 FROM IMOB.Vaga t INNER JOIN IMOB.Empreendimento e ON e.ID_EMPREENDIMENTO = t.ID_EMPREENDIMENTO WHERE t.ID_VAGA = @IdVaga AND e.ATIVO = 1) THEN N'O empreendimento está desativado: reative-o antes.'
            ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        UPDATE t
           SET t.ATIVO = @Reativar, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Vaga t
        WHERE t.ID_VAGA = @IdVaga AND t.ATIVO <> @Reativar;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(CASE WHEN @Reativar = 1 THEN N'Registro reativado.' ELSE N'Registro desativado (continua no histórico).' END AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível alterar a situação do registro. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Vaga_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Vaga_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui (@IdVaga vazio) ou altera uma vaga, e liga a vaga a uma unidade
                (@IdUnidade) ou a deixa livre (vazio). A vaga de uma unidade não passa direto
                para outra: primeiro fica livre. Tirar a vaga de unidade vendida ou permutada
                pede motivo. Permissão: INCLUIR ou ALTERAR em IMOB_UNIDADE.
                Devolve SUCESSO, MENSAGEM, ID, PENDENTE e AVISOS (JSON: codigo, nivel, mensagem,
                campo), como no Financeiro.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Vaga_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @Numero = '6', @IdUnidade = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Vaga_Gravar]
    @IdUsuario         INT,
    @IdVaga            INT            = NULL,
    @IdEmpreendimento  INT,
    @IdBloco           INT            = NULL,
    @Numero            VARCHAR(10),
    @LocalVaga         NVARCHAR(60)   = NULL,
    @Coberta           BIT            = 1,
    @Area              DECIMAL(12,4)  = NULL,
    @IdUnidade         INT            = NULL,
    @Observacao        NVARCHAR(400)  = NULL,
    @AvisosConfirmados NVARCHAR(1000) = NULL,
    @Motivo            NVARCHAR(400)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Vaga_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Avisos     NVARCHAR(MAX) = N'[]';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Regra      TABLE (CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL, MENSAGEM NVARCHAR(400) NOT NULL, CAMPO VARCHAR(40) NOT NULL);
    DECLARE @Obra INT, @UnidadeAntes INT, @Nome NVARCHAR(40), @Situacao VARCHAR(12);

    BEGIN TRY
        SET @Numero = UPPER(LTRIM(RTRIM(ISNULL(@Numero, ''))));
        SET @LocalVaga = LTRIM(RTRIM(ISNULL(@LocalVaga, N'')));
        SET @Observacao = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @AvisosConfirmados = ISNULL(@AvisosConfirmados, N'');
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        BEGIN TRANSACTION;
        SELECT @Obra = v.ID_EMPREENDIMENTO, @UnidadeAntes = v.ID_UNIDADE, @Nome = IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO), @Situacao = u.SITUACAO
        FROM IMOB.Vaga v WITH (UPDLOCK, HOLDLOCK) LEFT JOIN IMOB.Unidade u ON u.ID_UNIDADE = v.ID_UNIDADE WHERE v.ID_VAGA = @IdVaga;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', CASE WHEN @IdVaga IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar vagas.';
        ELSE
            SET @Recusa = CASE
                WHEN @IdVaga IS NOT NULL AND @Obra IS NULL THEN N'Vaga não encontrada.'
                WHEN @IdVaga IS NOT NULL AND SIS.fn_SIS_Na_Lixeira(N'IMOB.Vaga', @IdVaga) = 1 THEN N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).'
                WHEN @Obra <> ISNULL(@IdEmpreendimento, 0) THEN N'A vaga não pode trocar de obra.'
                WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
                WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.ATIVO = 1) THEN N'O bloco escolhido não é desta obra ou está desativado.'
                WHEN @Numero = '' THEN N'Informe o número da vaga.'
                WHEN @Area <= 0 THEN N'A área tem de ser maior que zero.'
                WHEN EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(v.ID_BLOCO, 0) = ISNULL(@IdBloco, 0) AND v.NUMERO = @Numero AND v.ID_VAGA <> ISNULL(@IdVaga, 0))
                     THEN N'Já existe a vaga ' + CONVERT(NVARCHAR(10), @Numero) + N' nesta obra (veja também a lixeira).'
                WHEN @IdUnidade IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Unidade u WHERE u.ID_UNIDADE = @IdUnidade AND u.ID_EMPREENDIMENTO = @IdEmpreendimento AND u.ATIVO = 1) THEN N'A unidade escolhida não é desta obra ou está desativada.'
                WHEN @IdUnidade IS NOT NULL AND EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_VAGA = @IdVaga AND v.ATIVO = 0) THEN N'A vaga está desativada: reative antes de ligar a uma unidade.'
                WHEN @UnidadeAntes <> @IdUnidade THEN N'A vaga ' + CONVERT(NVARCHAR(10), @Numero) + N' já é da unidade ' + @Nome + N'. Deixe-a livre antes de passar para outra.'
                ELSE N'' END;
        IF @Recusa <> N'' COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF @UnidadeAntes IS NOT NULL AND @IdUnidade IS NULL AND @Situacao IN ('VENDIDA', 'PERMUTADA')
            INSERT INTO @Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('VAGA_VENDIDA', 'MOTIVO', N'A vaga é da unidade ' + @Nome + N', que está ' + LOWER(IMOB.fn_IMOB_Situacao_Nome(@Situacao)) + N'. Informe o motivo para deixá-la livre.', 'idUnidade');
        IF EXISTS (SELECT 1 FROM @Regra) AND LEN(@Motivo) < 5 COMMIT TRANSACTION;

        -- Resultado das regras (mesmo formato do Financeiro)
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.CAMPO AS campo FROM @Regra r FOR JSON PATH), N'[]');
        IF EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM @Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.CODIGO;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;
        IF (EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') AND LEN(@Motivo) < 5)
           OR EXISTS (SELECT 1 FROM @Regra r WHERE r.NIVEL = 'AVISO' AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(CASE WHEN EXISTS (SELECT 1 FROM @Regra WHERE NIVEL = 'MOTIVO') THEN N'Informe o motivo para gravar.' ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(1 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @EtapaAtual = 'Gravação';
        IF @IdVaga IS NULL
        BEGIN
            INSERT INTO IMOB.Vaga (ID_EMPREENDIMENTO, ID_BLOCO, NUMERO, LOCAL_VAGA, COBERTA, AREA, ID_UNIDADE, OBSERVACAO, USUARIO_CRIACAO)
            VALUES (@IdEmpreendimento, @IdBloco, @Numero, @LocalVaga, ISNULL(@Coberta, 1), @Area, @IdUnidade, @Observacao, ISNULL(@Usuario, N'sistema'));
            SET @IdVaga = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE v
               SET v.ID_BLOCO = @IdBloco, v.NUMERO = @Numero, v.LOCAL_VAGA = @LocalVaga, v.COBERTA = ISNULL(@Coberta, 1), v.AREA = @Area, v.ID_UNIDADE = @IdUnidade,
                   v.OBSERVACAO = @Observacao, v.DT_ALTERACAO = SYSDATETIME(), v.USUARIO_ALTERACAO = @Usuario
            FROM IMOB.Vaga v
            WHERE v.ID_VAGA = @IdVaga;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            SELECT N'IMOB.Vaga', @IdVaga, r.CODIGO, r.NIVEL, r.MENSAGEM, CASE WHEN r.NIVEL = 'MOTIVO' THEN @Motivo ELSE N'' END, @IdUsuario, ISNULL(@Usuario, N'sistema')
            FROM @Regra r;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Vaga gravada.' AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este número acabou de ser usado em outra vaga desta obra.' AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a vaga. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdVaga AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Vaga_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Vaga_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Vagas de uma obra ou de uma unidade, com o dono. @SomenteLivres = 1: só as sem
                unidade. Não lista a lixeira. Permissão: VER em Unidades.
                Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Vaga_Listar @IdUsuario = 2, @IdEmpreendimento = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Vaga_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT = NULL,
    @IdUnidade         INT = NULL,
    @SomenteLivres     BIT = 0,
    @SomenteAtivos     BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Vaga_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as vagas.', 1;

        SET @EtapaAtual = 'Consulta';
        SELECT v.ID_VAGA, v.ID_EMPREENDIMENTO, e.NOME AS EMPREENDIMENTO, v.ID_BLOCO, ISNULL(b.NOME, N'') AS BLOCO, v.NUMERO, v.LOCAL_VAGA, v.COBERTA, v.AREA,
               v.ID_UNIDADE, CASE WHEN u.ID_UNIDADE IS NULL THEN N'' ELSE IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) END AS UNIDADE, ISNULL(u.SITUACAO, '') AS UNIDADE_SITUACAO,
               v.OBSERVACAO, v.ID_LOTE, v.ATIVO, v.DT_CRIACAO, v.DT_ALTERACAO, ISNULL(v.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
        FROM IMOB.Vaga v WITH (NOLOCK)
        INNER JOIN IMOB.Empreendimento e WITH (NOLOCK) ON e.ID_EMPREENDIMENTO = v.ID_EMPREENDIMENTO
        LEFT  JOIN IMOB.Bloco b WITH (NOLOCK) ON b.ID_BLOCO = v.ID_BLOCO
        LEFT  JOIN IMOB.Unidade u WITH (NOLOCK) ON u.ID_UNIDADE = v.ID_UNIDADE
        WHERE v.DT_EXCLUSAO IS NULL
          AND (@IdEmpreendimento IS NULL OR v.ID_EMPREENDIMENTO = @IdEmpreendimento)
          AND (@IdUnidade IS NULL OR v.ID_UNIDADE = @IdUnidade)
          AND (ISNULL(@SomenteLivres, 0) = 0 OR v.ID_UNIDADE IS NULL)
          AND (ISNULL(@SomenteAtivos, 0) = 0 OR v.ATIVO = 1)
        ORDER BY e.NOME, ISNULL(b.ORDEM, 0), b.NOME, TRY_CONVERT(INT, v.NUMERO), v.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as vagas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Vaga_Lote_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Vaga_Lote_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Inclui várias vagas livres de uma vez (ex.: 1 a 40 no subsolo 1), tudo ou nada, com
                número de lote. @SomenteConferir = 1 (padrão): só a prévia.
                Permissão: INCLUIR em IMOB_UNIDADE.
                Devolve SUCESSO, MENSAGEM, QTD, ITENS (JSON) e ID_LOTE.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Vaga_Lote_Gravar @IdUsuario = 2, @IdEmpreendimento = 1, @NumeroDe = 1, @NumeroAte = 40, @LocalVaga = N'Subsolo 1';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Vaga_Lote_Gravar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT,
    @IdBloco           INT            = NULL,
    @NumeroDe          INT,
    @NumeroAte         INT,
    @LocalVaga         NVARCHAR(60)   = NULL,
    @Coberta           BIT            = 1,
    @Area              DECIMAL(12,4)  = NULL,
    @SomenteConferir   BIT            = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Vaga_Lote_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Max INT = ISNULL(NULLIF(SIS.fn_SIS_Parametro_Inteiro('IMOB_LOTE_MAX'), 0), 300);
    DECLARE @Qtd INT, @IdLote BIGINT, @Itens NVARCHAR(MAX), @Repetidas NVARCHAR(MAX), @Descricao NVARCHAR(400);
    DECLARE @I TABLE (ORDEM INT NOT NULL, NUMERO VARCHAR(10) NOT NULL, NOME NVARCHAR(40) NOT NULL, EXISTE BIT NOT NULL);

    BEGIN TRY
        SET @LocalVaga = LTRIM(RTRIM(ISNULL(@LocalVaga, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para incluir vagas.';
        ELSE
            SET @Recusa = CASE
                WHEN NOT EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1) THEN N'Escolha um empreendimento ativo.'
                WHEN @IdBloco IS NOT NULL AND NOT EXISTS (SELECT 1 FROM IMOB.Bloco b WHERE b.ID_BLOCO = @IdBloco AND b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.ATIVO = 1) THEN N'O bloco escolhido não é desta obra ou está desativado.'
                WHEN ISNULL(@NumeroDe, -1) < 0 OR ISNULL(@NumeroAte, -1) < @NumeroDe OR @NumeroAte > 99999 THEN N'Confira os números: o último não pode ser antes do primeiro.'
                WHEN @NumeroAte - @NumeroDe + 1 > @Max THEN N'São ' + CONVERT(NVARCHAR(10), @NumeroAte - @NumeroDe + 1) + N' vagas; o limite é ' + CONVERT(NVARCHAR(10), @Max) + N' de cada vez.'
                WHEN @Area <= 0 THEN N'A área tem de ser maior que zero.'
                ELSE N'' END;
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        SET @Qtd = @NumeroAte - @NumeroDe + 1;
        WITH N AS (SELECT TOP (@Qtd) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS N FROM sys.all_columns a CROSS JOIN sys.all_columns b)
        INSERT INTO @I (ORDEM, NUMERO, NOME, EXISTE)
        SELECT n.N, CONVERT(VARCHAR(10), @NumeroDe + n.N), N'Vaga ' + CONVERT(NVARCHAR(10), @NumeroDe + n.N),
               CASE WHEN EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(v.ID_BLOCO, 0) = ISNULL(@IdBloco, 0) AND v.NUMERO = CONVERT(VARCHAR(10), @NumeroDe + n.N)) THEN 1 ELSE 0 END
        FROM N n;

        SET @Itens = ISNULL((SELECT i.NUMERO AS numero, i.NOME AS nome, CAST(i.EXISTE AS BIT) AS existe FROM @I i ORDER BY i.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');
        SELECT @Repetidas = STRING_AGG(CONVERT(NVARCHAR(MAX), i.NOME), N', ') WITHIN GROUP (ORDER BY i.ORDEM) FROM @I i WHERE i.EXISTE = 1;
        IF @Repetidas IS NOT NULL OR @SomenteConferir = 1
        BEGIN
            SELECT CAST(CASE WHEN @Repetidas IS NULL THEN 1 ELSE 0 END AS BIT) AS SUCESSO, CAST(CASE WHEN @Repetidas IS NULL THEN N'Serão incluídas ' + CONVERT(NVARCHAR(10), @Qtd) + N' vagas.' ELSE LEFT(N'Nada foi incluído. Já existem (veja também a lixeira): ' + @Repetidas + N'.', 400) END AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @Descricao = LEFT(CONVERT(NVARCHAR(10), @Qtd) + N' vagas: ' + (SELECT e.NOME FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento), 400);
        BEGIN TRANSACTION;
            EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'IMOB_VAGA', @Descricao = @Descricao, @TabelaReferencia = N'IMOB.Empreendimento', @IdReferencia = @IdEmpreendimento, @IdLote = @IdLote OUTPUT;
            INSERT INTO IMOB.Vaga (ID_EMPREENDIMENTO, ID_BLOCO, NUMERO, LOCAL_VAGA, COBERTA, AREA, ID_LOTE, USUARIO_CRIACAO)
            SELECT @IdEmpreendimento, @IdBloco, i.NUMERO, @LocalVaga, ISNULL(@Coberta, 1), @Area, @IdLote, ISNULL(@Usuario, N'sistema') FROM @I i ORDER BY i.ORDEM;
            EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Qtd;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Incluídas ' + CONVERT(NVARCHAR(10), @Qtd) + N' vagas (lote ' + CONVERT(NVARCHAR(20), @IdLote) + N').' AS NVARCHAR(400)) AS MENSAGEM, @Qtd AS QTD, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, @IdLote AS ID_LOTE;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF ERROR_NUMBER() IN (2601, 2627)
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Um dos números acabou de ser incluído por outra pessoa. Nada foi gravado.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível incluir as vagas. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Registro_Conflito_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Registro_Conflito_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : PF2 (pente fino da 3.6): dois usuários no mesmo registro. A ficha
                manda a data da última alteração que ela leu (cabeçalho
                X-Registro-Lido); se o registro mudou depois disso, devolve
                CONFLITO = 1 com quem mudou e quando, e a tela pergunta antes de
                gravar por cima. Só consulta. Chamada pela API
                (Infra/ConflitoMiddleware.cs) antes da gravação.
                @Registro: LANCAMENTO, OCORRENCIA, PARCEIRO, EMPRESA, CENTRO,
                CONTA, PLANO_1, PLANO_2 ou PLANO_3 (nível do plano de contas),
                EMPREENDIMENTO, UNIDADE ou VAGA.
                @Lido: DT_ALTERACAO lida (sem alteração = DT_CRIACAO).
                Registro não encontrado ou nome desconhecido: CONFLITO = 0 (quem
                grava dá a resposta certa).
                Devolve 1 linha: CONFLITO, MENSAGEM.
  Changelog:
    v1.0 (24/12/2026) - Criação (PF2).
    v1.1 (25/12/2026) - I2: EMPREENDIMENTO, UNIDADE e VAGA.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Registro_Conflito_Obter @Registro = 'PARCEIRO', @IdRegistro = 1689, @Lido = '2026-01-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Registro_Conflito_Obter]
    @Registro    VARCHAR(20),
    @IdRegistro  BIGINT,
    @Lido        DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Atual   DATETIME2(0);
    DECLARE @Login   NVARCHAR(100);
    DECLARE @Quem    NVARCHAR(150);

    IF @Registro = 'LANCAMENTO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM FIN.Lancamento t WHERE t.ID_LANCAMENTO = @IdRegistro;
    ELSE IF @Registro = 'OCORRENCIA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM FIN.Ocorrencia t WHERE t.ID_OCORRENCIA = @IdRegistro;
    ELSE IF @Registro = 'PARCEIRO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Pessoa t WHERE t.ID_PESSOA = @IdRegistro;
    ELSE IF @Registro = 'EMPRESA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Empresa t WHERE t.ID_EMPRESA = @IdRegistro;
    ELSE IF @Registro = 'CENTRO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Centro_Custo t WHERE t.ID_CENTRO_CUSTO = @IdRegistro;
    ELSE IF @Registro = 'CONTA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM BANCO.Conta t WHERE t.ID_CONTA = @IdRegistro;
    ELSE IF @Registro = 'PLANO_1'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Grupo t WHERE t.ID_PLANO_GRUPO = @IdRegistro;
    ELSE IF @Registro = 'PLANO_2'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Subgrupo t WHERE t.ID_PLANO_SUBGRUPO = @IdRegistro;
    ELSE IF @Registro = 'PLANO_3'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Conta t WHERE t.ID_PLANO_CONTA = @IdRegistro;
    ELSE IF @Registro = 'EMPREENDIMENTO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Empreendimento t WHERE t.ID_EMPREENDIMENTO = @IdRegistro;
    ELSE IF @Registro = 'UNIDADE'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Unidade t WHERE t.ID_UNIDADE = @IdRegistro;
    ELSE IF @Registro = 'VAGA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Vaga t WHERE t.ID_VAGA = @IdRegistro;

    SELECT @Quem = u.NOME FROM SIS.Usuario u WHERE u.LOGIN = @Login;

    SELECT CAST(CASE WHEN @Atual > @Lido THEN 1 ELSE 0 END AS BIT) AS CONFLITO,
           CAST(CASE WHEN @Atual > @Lido
                     THEN N'Depois que você abriu esta ficha, ela foi alterada por ' + COALESCE(@Quem, @Login, N'outra pessoa') + N' em ' + FORMAT(@Atual, 'dd/MM/yyyy') + N' às ' + FORMAT(@Atual, 'HH:mm')
                          + N'. Se você gravar por cima, as mudanças feitas nesse meio tempo podem se perder.'
                     ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.CAD_Centro_Custo_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[CAD_Centro_Custo_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Inclui (@IdCentroCusto NULL) ou altera um centro de custo. Código
                curto, único, em maiúsculas (letras, números, "_" e "-"). Empresa e
                conta padrão têm de estar ativas (conta vazia = vale a da empresa).
                Permissão: INCLUIR ou ALTERAR em CAD_CENTRO_CUSTO. Devolve SUCESSO, MENSAGEM, ID.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 03a).
    v1.1 (22/11/2026) - Etapa 04b (P20): recusa alterar registro que está na lixeira.
    v1.2 (25/11/2026) - Etapa 04e: @DtEncerramento (só grava com
                        @MexerEncerramento = 1; sem ele, não mexe); conta padrão
                        precisa ser da mesma empresa; centro com lançamento não
                        muda de empresa.
    v1.3 (25/12/2026) - I2: centro de empreendimento não deixa de ser obra.

  Homologação (LOCAL):
    -- EXEC CAD.CAD_Centro_Custo_Gravar @IdUsuario = 2, @IdEmpresa = 1, @Codigo = 'ESC', @Descricao = N'Escritório', @Tipo = 'ADMINISTRATIVO';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Centro_Custo_Gravar]
    @IdUsuario              INT,
    @IdCentroCusto          INT           = NULL,
    @IdEmpresa              INT,
    @Codigo                 VARCHAR(20),
    @Descricao              NVARCHAR(100),
    @Tipo                   VARCHAR(15),
    @Contabil               BIT           = 1,
    @IdContaBancariaPadrao  INT           = NULL,
    @DtEncerramento         DATE          = NULL,
    @MexerEncerramento      BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[CAD].[CAD_Centro_Custo_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);

    BEGIN TRY
        SET @Codigo    = UPPER(LTRIM(RTRIM(ISNULL(@Codigo, ''))));
        SET @Descricao = LTRIM(RTRIM(ISNULL(@Descricao, N'')));
        SET @Tipo      = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Contabil  = ISNULL(@Contabil, 1);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_CENTRO_CUSTO', CASE WHEN @IdCentroCusto IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar centros de custo.';
        IF @Recusa = N'' AND @IdCentroCusto IS NOT NULL AND SIS.fn_SIS_Na_Lixeira(N'CAD.Centro_Custo', @IdCentroCusto) = 1
            SET @Recusa = N'O registro está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).';
        IF @Recusa = N'' AND @IdCentroCusto IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo cc WHERE cc.ID_CENTRO_CUSTO = @IdCentroCusto)
            SET @Recusa = N'Centro de custo não encontrado.';
        IF @Recusa = N'' AND (@Codigo = '' OR REPLACE(REPLACE(@Codigo, '_', ''), '-', '') LIKE '%[^A-Z0-9]%' COLLATE Latin1_General_BIN2)
            SET @Recusa = N'Código inválido: use letras sem acento, números, "_" ou "-" (ex.: 62 ou ESC).';
        IF @Recusa = N'' AND @Descricao = N''
            SET @Recusa = N'Informe a descrição do centro de custo.';
        IF @Recusa = N'' AND @Tipo NOT IN ('OBRA', 'ADMINISTRATIVO', 'IMOVEL_PROPRIO', 'PARTICULAR')
            SET @Recusa = N'Tipo inválido: obra, administrativo, imóvel próprio ou particular.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa AND e.ATIVO = 1)
            SET @Recusa = N'Escolha uma empresa ativa.';
        IF @Recusa = N'' AND @IdContaBancariaPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdContaBancariaPadrao AND c.ATIVO = 1)
            SET @Recusa = N'A conta padrão escolhida não existe ou está desativada.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM CAD.Centro_Custo cc WHERE cc.CODIGO = @Codigo AND cc.ID_CENTRO_CUSTO <> ISNULL(@IdCentroCusto, 0))
            SET @Recusa = N'Já existe um centro de custo com este código.';
        IF @Recusa = N'' AND @IdContaBancariaPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = @IdContaBancariaPadrao AND c.ID_EMPRESA = @IdEmpresa)
            SET @Recusa = N'A conta padrão precisa ser uma conta da mesma empresa do centro de custo.';
        IF @Recusa = N'' AND @IdCentroCusto IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Centro_Custo cc WHERE cc.ID_CENTRO_CUSTO = @IdCentroCusto AND cc.ID_EMPRESA <> @IdEmpresa)
           AND EXISTS (SELECT 1 FROM FIN.Lancamento l WHERE l.ID_CENTRO_CUSTO = @IdCentroCusto)
            SET @Recusa = N'O centro de custo já tem lançamentos: não pode mudar de empresa.';
        IF @Recusa = N'' AND @Tipo <> 'OBRA' AND EXISTS (SELECT 1 FROM IMOB.Empreendimento e WHERE e.ID_CENTRO_CUSTO = @IdCentroCusto)
            SET @Recusa = N'O centro de custo é de um empreendimento (Imóveis): o tipo tem de continuar Obra.';
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdCentroCusto AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        SET @EtapaAtual = 'Gravação';
        IF @IdCentroCusto IS NULL
        BEGIN
            INSERT INTO CAD.Centro_Custo (ID_EMPRESA, CODIGO, DESCRICAO, TIPO, CONTABIL, ID_CONTA_BANCARIA_PADRAO, DT_ENCERRAMENTO, USUARIO_CRIACAO)
            VALUES (@IdEmpresa, @Codigo, @Descricao, @Tipo, @Contabil, @IdContaBancariaPadrao, CASE WHEN @MexerEncerramento = 1 THEN @DtEncerramento END, @Usuario);
            SET @IdCentroCusto = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE cc
               SET cc.ID_EMPRESA = @IdEmpresa, cc.CODIGO = @Codigo, cc.DESCRICAO = @Descricao, cc.TIPO = @Tipo, cc.CONTABIL = @Contabil,
                   cc.ID_CONTA_BANCARIA_PADRAO = @IdContaBancariaPadrao,
                   cc.DT_ENCERRAMENTO = CASE WHEN ISNULL(@MexerEncerramento, 0) = 1 THEN @DtEncerramento ELSE cc.DT_ENCERRAMENTO END,
                   cc.DT_ALTERACAO = SYSDATETIME(), cc.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Centro_Custo cc
            WHERE cc.ID_CENTRO_CUSTO = @IdCentroCusto;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Centro de custo gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdCentroCusto AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o centro de custo. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdCentroCusto AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/Carga_IMOB_Auditoria_Triggers.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : triggers de auditoria das tabelas do IMOB
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Liga a auditoria (seção 3.7) nas tabelas do módulo Imóveis. A
                IMOB.Unidade_Situacao já é um histórico: não é auditada.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Empreendimento', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Bloco', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Unidade', @Criar = 1;
EXEC SIS.SIS_Auditoria_Trigger_Gerar @Tabela = N'IMOB.Vaga', @Criar = 1;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.rl_sistemacmj_api.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : papel [rl_sistemacmj_api]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Papel do banco usado pelo login da API e do serviço do
                sistema (CLAUDE.md seção 2): só EXECUTA procedures e
                functions dos schemas do sistema; não lê nem grava tabela
                direto (as procedures fazem isso por encadeamento de dono).
                Proteções a mais:
                  - DENY de INSERT/UPDATE/DELETE em SIS.Auditoria (além da
                    trigger de proteção);
                  - DENY de EXECUTE no gerador de triggers (só instalação);
                  - DENY de EXECUTE no registro de atualização (só o atualizar.cmd);
                  - DENY de EXECUTE nas procedures internas da lixeira e do
                    desfazer (só chamadas por dentro, pelas procedures das
                    telas, com EXECUTE AS OWNER).
                O login e o usuário do banco (ex.: sistemacmj_api) são
                criados na instalação do servidor (instalador / MASTER), que
                também coloca o usuário neste papel: a senha nunca fica em
                arquivo do projeto.
                Idempotente: pode rodar de novo.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (22/11/2026) - DENY em SIS_Atualizacao_Registrar (etapa 03h).
    v1.2 (22/11/2026) - Etapa 04b (P20): DENY nas procedures internas da
                        lixeira e do desfazer.
    v1.3 (25/11/2026) - Etapa 04f: DENY na trava própria do lançamento
                        (FIN_Lancamento_Trava_Conferir).
    v1.4 (30/11/2026) - Etapa 04i2a: DENY no motor da conciliação automática
                        (BANCO_Conciliacao_Auto_Aplicar).
    v1.5 (25/12/2026) - I2: DENY na trava própria das unidades e vagas.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF DATABASE_PRINCIPAL_ID(N'rl_sistemacmj_api') IS NULL
    CREATE ROLE [rl_sistemacmj_api] AUTHORIZATION [dbo];
GO

DECLARE @Sql NVARCHAR(MAX) = N'';

SELECT @Sql = @Sql + N'GRANT EXECUTE ON SCHEMA::' + QUOTENAME(s.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.schemas s
WHERE s.name IN (N'SIS', N'CAD', N'BANCO', N'IMOB', N'VENDA', N'FIN', N'COBR', N'OBRA', N'GER', N'COMP');

EXEC sys.sp_executesql @Sql;
GO

DENY INSERT, UPDATE, DELETE ON [SIS].[Auditoria] TO [rl_sistemacmj_api];
DENY EXECUTE ON [SIS].[SIS_Auditoria_Trigger_Gerar] TO [rl_sistemacmj_api];
IF OBJECT_ID(N'[SIS].[SIS_Atualizacao_Registrar]', N'P') IS NOT NULL
    DENY EXECUTE ON [SIS].[SIS_Atualizacao_Registrar] TO [rl_sistemacmj_api];
GO

DECLARE @Internas NVARCHAR(MAX) = N'';
SELECT @Internas = @Internas + N'DENY EXECUTE ON ' + QUOTENAME(OBJECT_SCHEMA_NAME(o.object_id)) + N'.' + QUOTENAME(o.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.objects o
WHERE o.type = 'P'
  AND o.object_id IN (OBJECT_ID(N'[SIS].[SIS_Lixeira_Marcar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Apagar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Referencias]'),
                      OBJECT_ID(N'[SIS].[SIS_Tabela_Trava_Conferir]'), OBJECT_ID(N'[SIS].[SIS_Historico_Desfazer_Montar]'),
                      OBJECT_ID(N'[FIN].[FIN_Lancamento_Trava_Conferir]'), OBJECT_ID(N'[BANCO].[BANCO_Conciliacao_Auto_Aplicar]'),
                      OBJECT_ID(N'[IMOB].[IMOB_Unidade_Trava_Conferir]'));
EXEC sys.sp_executesql @Internas;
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
    v2.1 (21/12/2026) - P49: SALDO_INICIAL (corrigir o saldo inicial de conta
                        que já tem movimento, com motivo).
    v2.2 (21/12/2026) - AM-c1: RETORNAR (arquivo morto: linha volta ao
                        movimento; só os administradores).
    v2.3 (21/12/2026) - R1: CORRIGIR_PARCEIRO (lançamento com baixa no
                        parceiro errado; só os administradores).
    v2.4 (24/12/2026) - P40a: RENEGOCIAR (parcelas a receber, com juros).
    I2 (25/12/2026) - SITUACAO (unidades do módulo Imóveis).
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
        ('IMPRIMIR',         N'Imprimir',                    55),
        ('SALDO_INICIAL',    N'Corrigir o saldo inicial da conta (com motivo)', 270),
        ('RETORNAR',         N'Retornar ao movimento (só administradores)', 280),
        ('CORRIGIR_PARCEIRO', N'Corrigir o parceiro com baixa (só administradores)', 290),
        ('RENEGOCIAR',       N'Renegociar parcelas a receber, com juros', 300),
        ('SITUACAO',         N'Mudar a situação da unidade (com motivo)', 310)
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
-- Arquivo: sql/objetos/IMOB/Carga_IMOB_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga das telas do módulo Imóveis em [SIS].[Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Telas do módulo IMOB e as ações de cada uma. Nascem desligadas; as páginas são
                feitas na I3a (empreendimentos) e na I3b (unidades e vagas). Idempotente.
                SITUACAO (só em Unidades): mudar a situação da unidade, com motivo; nasce só dos
                administradores (regra 9 do desenho).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'IMOB_EMPREENDIMENTO', N'Empreendimentos', 'TELA', 'imob/empreendimentos.html', 10, 0, 0, 'IMOB.Empreendimento,IMOB.Bloco'
FROM SIS.Modulo m
WHERE m.CODIGO = 'IMOB'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'IMOB_EMPREENDIMENTO');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXCLUIR'), ('DESFAZER'), ('EXPORTAR'), ('IMPRIMIR'), ('ENVIAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'IMOB_EMPREENDIMENTO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'IMOB_UNIDADE', N'Unidades', 'TELA', 'imob/unidades.html', 20, 0, 0, 'IMOB.Unidade,IMOB.Vaga,IMOB.Unidade_Situacao'
FROM SIS.Modulo m
WHERE m.CODIGO = 'IMOB'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'IMOB_UNIDADE');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXCLUIR'), ('DESFAZER'), ('EXPORTAR'), ('IMPRIMIR'), ('ENVIAR'), ('SITUACAO')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'IMOB_UNIDADE'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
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
    P31a (24/12/2026) - FIN_FECHAMENTO = FIN-0016.
    P25a (24/12/2026) - FIN_CONFERENCIA = FIN-0017.
    P09a (24/12/2026) - FIN_CREDITO = FIN-0018.
    v1.6 (22/12/2026) - B1a: COBR_BOLETO = COB-0001 e COBR_CONVENIO = COB-0002.
    v1.7 (25/12/2026) - I2: IMOB_EMPREENDIMENTO = IMB-0001 e IMOB_UNIDADE = IMB-0003.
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
        -- Imóveis (IMB-0002 e IMB-0004: fichas da obra e da unidade, nas I3a e I3b)
        ('IMOB_EMPREENDIMENTO', 'IMB-0001'),
        ('IMOB_UNIDADE',        'IMB-0003'),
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
        ('FIN_FECHAMENTO',      'FIN-0016'),
        ('FIN_CONFERENCIA',     'FIN-0017'),
        ('FIN_CREDITO',         'FIN-0018'),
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
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tabela_Config.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Tabela_Config] e do grupo de e-mail da lixeira
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Configuração do desfazer e da lixeira por tabela (P20,
                docs/requisitos/Lixeira_Desfazer.md). Inclui o que falta e
                acerta a parte técnica (filhas, campos, descrição) das que já
                existem; o prazo próprio (DIAS_GUARDA) é da CMJ e nunca é
                mudado por aqui.
                Grupo de e-mail LIXEIRA_AVISO (aviso do que será apagado):
                nasce com o e-mail interno do sistema; a CMJ ajusta na tela
                Grupos de e-mail.
                Idempotente.
  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04b).
    v1.1 (25/11/2026) - Etapa 04d: CAD.Pessoa_Tipo (filha da Pessoa) e CAD.Parceiro_Tipo.
    v1.2 (25/11/2026) - Etapa 04f: FIN.Lancamento (lixeira, parcelas vão junto,
                        trava própria FIN_Lancamento_Trava_Conferir: só manual,
                        sem baixa, mês fechado de conta contábil) e FIN.Parcela
                        (desfazer; inclusão de parcela não é desfeita).
                        PROC_VALIDAR entra também pela carga.
    v1.3 (26/11/2026) - Etapa 04f2c (P27): FIN.Lancamento_Pendencia (filha
                        do lançamento) e FIN.Pendencia_Tipo (lixeira).
    v1.4 (05/12/2026) - P01b: SIS.Feriado (histórico e desfazer; sem lixeira:
                        feriado se desativa).
    v1.5 (05/12/2026) - P02a: FIN.Ocorrencia (histórico e desfazer; sem
                        lixeira: a ocorrência se encerra).
    v1.6 (06/12/2026) - P33a1: CAD.Indice, CAD.Indice_Valor e
                        FIN.Parcela_Reajuste (histórico e desfazer).
    v1.7 (21/12/2026) - P49: BANCO.Conta não desfaz SALDO_INICIAL nem
                        DT_SALDO_INICIAL pelo histórico (só pelo botão Corrigir
                        saldo inicial, que confere fechamentos e pede motivo).
    v1.8 (24/12/2026) - P53: SIS.Grupo_Email com os endereços no histórico (sem
                        desfazer: muda-se pela tela Grupos de e-mail).
    v1.9 (25/12/2026) - I2: IMOB.Empreendimento, Bloco, Unidade e Vaga (lixeira,
                        histórico e desfazer; a situação da unidade e a
                        ligação da vaga só mudam pelas telas).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaConfig;

SELECT v.TABELA, v.DESFAZER, v.LIXEIRA, v.BLOQUEADOS, v.UNICOS, v.FILHAS, v.INCLUSAO, v.EXCLUSAO, v.DESCRICAO
INTO #CargaConfig
FROM (VALUES
        (CAST(N'CAD.Pessoa' AS NVARCHAR(256)), CAST(1 AS BIT), CAST(1 AS BIT), CAST(N'' AS NVARCHAR(1000)), CAST(N'CPF_CNPJ' AS NVARCHAR(400)),
         CAST(N'CAD.Pessoa_Contato.ID_PESSOA,CAD.Pessoa_Vinculo.ID_PESSOA,CAD.Pessoa_Dado_Bancario.ID_PESSOA,CAD.Pessoa_Tipo.ID_PESSOA' AS NVARCHAR(1000)),
         CAST('LIXEIRA' AS VARCHAR(10)), CAST('RECUSAR' AS VARCHAR(10)),
         CAST(N't.NOME + CASE WHEN t.CPF_CNPJ <> '''' THEN N'' ('' + CONVERT(NVARCHAR(20), t.CPF_CNPJ) + N'')'' ELSE N'''' END' AS NVARCHAR(1000))),
        (N'CAD.Pessoa_Contato',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(20), t.TIPO) + N'': '' + t.VALOR'),
        (N'CAD.Pessoa_Tipo',          1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Tipo '' + CAST(t.ID_PARCEIRO_TIPO AS NVARCHAR(10))'),
        (N'CAD.Parceiro_Tipo',        1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Pessoa_Vinculo',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Vínculo '' + CONVERT(NVARCHAR(30), t.TIPO)'),
        (N'CAD.Pessoa_Dado_Bancario', 1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Conta '' + CONVERT(NVARCHAR(20), t.AGENCIA) + N'' / '' + CONVERT(NVARCHAR(30), t.CONTA)'),
        (N'CAD.Empresa',              1, 1, N'', N'CNPJ', N'', 'LIXEIRA', 'RECUSAR', N't.RAZAO_SOCIAL'),
        (N'CAD.Centro_Custo',         1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N'CONVERT(NVARCHAR(30), t.CODIGO) + N'' - '' + t.DESCRICAO'),
        (N'CAD.Plano_Grupo',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Subgrupo',       1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Conta',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Conta',              1, 1, N'SALDO_INICIAL,DT_SALDO_INICIAL', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Banco',              1, 0, N'', N'', N'', 'RECUSAR', 'RECUSAR', N'CONVERT(NVARCHAR(10), t.CODIGO) + N'' - '' + t.NOME'),
        (N'SIS.Usuario',              1, 0, N'SENHA_HASH,SENHA_SALT,SENHA_ITERACOES,SENHA_ALGORITMO,DT_SENHA,TROCAR_SENHA,TENTATIVAS_ERRADAS,DT_ULTIMO_LOGIN,BLOQUEADO,DT_BLOQUEIO,INTERNO',
         N'', N'SIS.Usuario_Permissao.ID_USUARIO', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(100), t.LOGIN) + N'' - '' + t.NOME'),
        (N'SIS.Usuario_Permissao',    1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'SIS.Perfil',               1, 0, N'NIVEL_ADMIN', N'', N'SIS.Perfil_Permissao.ID_PERFIL', 'DESATIVAR', 'RECUSAR', N't.NOME'),
        (N'SIS.Perfil_Permissao',     1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'FIN.Lancamento',           1, 1, N'TIPO,ORIGEM,ID_ORIGEM,ID_LOTE,CODIGO_ACCESS,ORIGEM_ACCESS,ID_PEDIDO_COMPRA', N'', N'FIN.Parcela.ID_LANCAMENTO,FIN.Lancamento_Pendencia.ID_LANCAMENTO', 'LIXEIRA', 'RECUSAR',
         N'CASE t.TIPO WHEN ''P'' THEN N''A pagar '' ELSE N''A receber '' END + CASE WHEN t.DOCUMENTO <> N'''' THEN N''doc. '' + t.DOCUMENTO + N'' - '' ELSE N'''' END + t.HISTORICO + N'' ('' + CONVERT(NVARCHAR(30), t.VALOR_TOTAL) + N'')'''),
        (N'FIN.Parcela',              1, 0, N'VALOR_BAIXADO,SITUACAO,ID_LANCAMENTO,CODIGO_ACCESS,ID_LOTE', N'', N'', 'RECUSAR', 'RECUSAR',
         N'N''Parcela '' + CONVERT(NVARCHAR(5), t.NUMERO) + N''/'' + CONVERT(NVARCHAR(5), t.QTD_PARCELAS) + N'' venc. '' + CONVERT(NVARCHAR(10), t.DT_VENCIMENTO, 103)')
        ,(N'FIN.Lancamento_Pendencia', 1, 0, N'ID_LANCAMENTO,ORIGEM', N'', N'', 'DESATIVAR', 'RECUSAR',
         N'N''Pendência '' + CASE t.SITUACAO WHEN ''RESOLVIDA'' THEN N''resolvida'' ELSE N''aberta'' END + N'' (tipo '' + CAST(t.ID_PENDENCIA_TIPO AS NVARCHAR(10)) + N'')'''),
        (N'FIN.Pendencia_Tipo',       1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'SIS.Feriado',              1, 0, N'SISTEMA,CODIGO', N'', N'', 'DESATIVAR', 'RECUSAR', N't.DESCRICAO'),
        (N'FIN.Ocorrencia',           1, 0, N'TIPO,FREQUENCIA,COMPETENCIA_INICIO,ULTIMA_COMPETENCIA,QTD_GERADAS,CODIGO_ACCESS', N'', N'', 'RECUSAR', 'RECUSAR',
         N'CASE t.TIPO WHEN ''P'' THEN N''A pagar: '' ELSE N''A receber: '' END + t.DESCRICAO'),
        (N'CAD.Indice',               1, 0, N'CODIGO,SISTEMA', N'CODIGO', N'', 'RECUSAR', 'RECUSAR', N'CONVERT(NVARCHAR(20), t.CODIGO) + N'' - '' + t.NOME'),
        (N'CAD.Indice_Valor',         1, 0, N'ID_INDICE,MES', N'', N'', 'RECUSAR', 'RECUSAR', N'N''Índice de '' + RIGHT(CONVERT(NVARCHAR(10), t.MES, 103), 7)'),
        (N'FIN.Parcela_Reajuste',     1, 0, N'ID_PARCELA,GRUPO_ACCESS', N'', N'', 'RECUSAR', 'RECUSAR', N'N''Reajuste da parcela '' + CONVERT(NVARCHAR(20), t.ID_PARCELA)'),
        (N'SIS.Grupo_Email',          0, 0, N'CODIGO', N'CODIGO', N'SIS.Grupo_Email_Destinatario.ID_GRUPO_EMAIL', 'RECUSAR', 'RECUSAR', N't.NOME'),
        (N'IMOB.Empreendimento',      1, 1, N'ID_CENTRO_CUSTO,SITUACAO', N'', N'IMOB.Bloco.ID_EMPREENDIMENTO', 'LIXEIRA', 'RECUSAR', N't.NOME'),
        (N'IMOB.Bloco',               1, 1, N'ID_EMPREENDIMENTO', N'', N'', 'LIXEIRA', 'RECUSAR', N't.NOME'),
        (N'IMOB.Unidade',             1, 1, N'ID_EMPREENDIMENTO,SITUACAO,ID_LOTE,CODIGO_ACCESS', N'', N'IMOB.Unidade_Situacao.ID_UNIDADE', 'LIXEIRA', 'RECUSAR', N'IMOB.fn_IMOB_Unidade_Nome(t.TIPO, t.NUMERO)'),
        (N'IMOB.Vaga',                1, 1, N'ID_EMPREENDIMENTO,ID_UNIDADE,ID_LOTE', N'', N'', 'LIXEIRA', 'RECUSAR', N'N''Vaga '' + CONVERT(NVARCHAR(10), t.NUMERO)')
     ) v (TABELA, DESFAZER, LIXEIRA, BLOQUEADOS, UNICOS, FILHAS, INCLUSAO, EXCLUSAO, DESCRICAO);

INSERT INTO SIS.Tabela_Config (TABELA, PERMITE_DESFAZER, PERMITE_LIXEIRA, CAMPOS_BLOQUEADOS, CAMPOS_UNICOS, TABELAS_FILHAS, DESFAZER_INCLUSAO, DESFAZER_EXCLUSAO, DESCRICAO_SQL, USUARIO_CRIACAO)
SELECT c.TABELA, c.DESFAZER, c.LIXEIRA, c.BLOQUEADOS, c.UNICOS, c.FILHAS, c.INCLUSAO, c.EXCLUSAO, c.DESCRICAO, N'instalacao'
FROM #CargaConfig c
WHERE OBJECT_ID(c.TABELA, N'U') IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM SIS.Tabela_Config t WHERE t.TABELA = c.TABELA);

UPDATE t
   SET t.PERMITE_DESFAZER = c.DESFAZER, t.PERMITE_LIXEIRA = c.LIXEIRA, t.CAMPOS_BLOQUEADOS = c.BLOQUEADOS, t.CAMPOS_UNICOS = c.UNICOS,
       t.TABELAS_FILHAS = c.FILHAS, t.DESFAZER_INCLUSAO = c.INCLUSAO, t.DESFAZER_EXCLUSAO = c.EXCLUSAO, t.DESCRICAO_SQL = c.DESCRICAO,
       t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN #CargaConfig c ON c.TABELA = t.TABELA
WHERE t.PERMITE_DESFAZER <> c.DESFAZER OR t.PERMITE_LIXEIRA <> c.LIXEIRA OR t.CAMPOS_BLOQUEADOS <> c.BLOQUEADOS OR t.CAMPOS_UNICOS <> c.UNICOS
   OR t.TABELAS_FILHAS <> c.FILHAS OR t.DESFAZER_INCLUSAO <> c.INCLUSAO OR t.DESFAZER_EXCLUSAO <> c.EXCLUSAO OR t.DESCRICAO_SQL <> c.DESCRICAO;

UPDATE t
   SET t.PROC_VALIDAR = v.PROC_VALIDAR, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN (VALUES (CAST(N'FIN.Lancamento' AS NVARCHAR(256)), CAST(N'FIN.FIN_Lancamento_Trava_Conferir' AS NVARCHAR(256))),
                   (N'FIN.Parcela', N'FIN.FIN_Lancamento_Trava_Conferir'),
                   (N'IMOB.Unidade', N'IMOB.IMOB_Unidade_Trava_Conferir'), (N'IMOB.Vaga', N'IMOB.IMOB_Unidade_Trava_Conferir')) v (TABELA, PROC_VALIDAR) ON v.TABELA = t.TABELA
WHERE t.PROC_VALIDAR <> v.PROC_VALIDAR;

DROP TABLE IF EXISTS #CargaConfig;
GO

INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'LIXEIRA_AVISO', N'Aviso da lixeira', N'Recebem o aviso diário do que será apagado de vez da lixeira (Sistema › Lixeira).', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'LIXEIRA_AVISO');

INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
SELECT g.ID_GRUPO_EMAIL, N'construtora.m.judice@gmail.com', N'Administração do sistema', N'instalacao'
FROM SIS.Grupo_Email g
WHERE g.CODIGO = 'LIXEIRA_AVISO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email_Destinatario d WHERE d.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL);
GO

-- P25a: grupo que recebe a conferência diária dos lançamentos (só a administração; a CMJ ajusta na tela Grupos de e-mail)
INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'CONFERENCIA_DIARIA', N'Conferência diária', N'Recebem os casos novos da conferência diária dos lançamentos (Financeiro › Conferência diária).', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'CONFERENCIA_DIARIA');

IF @@ROWCOUNT = 1   -- só quando o grupo nasce: endereço retirado depois não volta
    INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
    SELECT g.ID_GRUPO_EMAIL, N'construtora.m.judice@gmail.com', N'Administração do sistema', N'instalacao'
    FROM SIS.Grupo_Email g
    WHERE g.CODIGO = 'CONFERENCIA_DIARIA';
GO

-- =============================================================================
-- Arquivo: sql/objetos/IMOB/Carga_IMOB_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros do módulo Imóveis em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Só insere o que falta (regra 39): nunca sobrescreve o valor que a CMJ alterou.
                Parâmetro NOVO: pôr também o número no fim da Carga_SIS_Parametro_Numero.sql
                (P50), no mesmo pacote.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;
SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('IMOB_SEM_REGISTRO' AS VARCHAR(60)), CAST(N'AVISO' AS NVARCHAR(4000)), CAST('TEXTO' AS VARCHAR(10)),
         CAST(N'Imóveis: pôr a obra à venda sem o número do registro da incorporação no cartório. AVISO = avisa e deixa confirmar; BLOQUEIO = não deixa; NAO = não confere.' AS NVARCHAR(400)), 1, CAST(N'AVISO;BLOQUEIO;NAO' AS NVARCHAR(400))),
        ('IMOB_FRACAO_TOLERANCIA', N'0.20', 'DECIMAL',
         N'Imóveis: diferença aceita, em pontos percentuais, entre a soma das frações ideais da obra e 100% (o contrato arredonda cada uma em 2 casas).', 1, N''),
        ('IMOB_AREA_TOLERANCIA', N'0.05', 'DECIMAL',
         N'Imóveis: diferença aceita, em m², entre a área total da unidade e a soma das partes.', 1, N''),
        ('IMOB_LOTE_MAX', N'300', 'INTEIRO',
         N'Imóveis: máximo de unidades ou de vagas incluídas de uma vez. Protege contra erro de digitação.', 1, N'')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'IMOB'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

DROP TABLE IF EXISTS #CargaParametro;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro_Numero.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga do número único dos parâmetros (P50)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do número de cada parâmetro (1, 2, 3...), pedido
                P50 do Celso, para facilitar a comunicação ("mude o parâmetro
                nº 37"). Mesma ideia do código curto das telas (P34).
                Regras:
                  - o número é FIXO, igual em todas as instalações: nunca muda
                    nem é reaproveitado. Parâmetro que sair do sistema: a linha
                    dele continua aqui, com o comentário "aposentado";
                  - numeração única, independente do módulo; os 188 primeiros
                    foram dados na ordem do módulo e do nome;
                  - parâmetro NOVO recebe o próximo número livre, no FIM da
                    lista, no mesmo pacote que cria o parâmetro (o teste P50
                    mostra qual é o próximo);
                  - a carga só preenche o que está vazio e PARA com erro se o
                    banco tiver outro número, se houver número repetido ou se
                    algum parâmetro ficar sem número.
                Não mexe em DT_ALTERACAO nem em USUARIO_ALTERACAO: a tela
                mostra ali quem mudou o VALOR.
                No MASTER, vai depois de todas as cargas de parâmetros
                (montar_master, ESPECIAL 9.85).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50): números 1 a 188.
    v1.1 (21/12/2026) - AM-a: 189 (FIN_ARQ_MORTO_MAX_EXPORTAR).
    v1.2 (21/12/2026) - AM-c1: 190 (FIN_ARQ_MORTO_MAX_RETORNAR).
    v1.3 (22/12/2026) - P37 e P38: 191 a 193.
    v1.4 (22/12/2026) - P29a (recibo): 194 a 196.
    v1.5 (22/12/2026) - P29d (recibo por e-mail): 197 e 198.
    v1.6 (22/12/2026) - B2b (boleto): 199 (COBR_BOLETO_AVISO_GOLPE).
    v1.7 (22/12/2026) - B2c (boleto): 200 (COBR_BOLETO_PDF_MAX).
    v1.8 (23/12/2026) - B3c (boleto): 201 (COBR_REMESSA_HORA_LIMITE).
    v1.9 (23/12/2026) - B4d2a (boleto, conciliação): 202 (BANCO_CONCILIA_SOMA_MAX).
    v2.0 (23/12/2026) - R27c: 203 (FIN_REAJUSTE_CONTAS_VENDA).
    v2.1 (23/12/2026) - B6a (e-mail do boleto): 204 a 208.
    v2.2 (23/12/2026) - B7a (API do Sicredi): 209 a 213.
    v2.3 (24/12/2026) - B7c1 (214) e B7e (215 a 218).
    v2.4 (24/12/2026) - B7g: 214 aposentado; 219 (ROTINA_HISTORICO_DIAS).
    v2.5 (25/12/2026) - Cópia dos anexos: 233 (BACKUP_ANEXOS).
    v2.6 (25/12/2026) - I2 (Imóveis): 234 a 237.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Numero;
SELECT v.CHAVE, v.NUMERO
INTO #Numero
FROM (VALUES
        -- Cadastros
        (CAST('CENTRO_ENCERRADO_BLOQUEIA' AS VARCHAR(60)), CAST(1 AS INT)),
        ('CEP_CACHE_DIAS', 2),
        ('CEP_CONSULTA_ATIVA', 3),
        ('CEP_URL_PRINCIPAL', 4),
        ('CEP_URL_RESERVA', 5),
        ('CIDADE_PADRAO', 6),
        ('CNPJ_CONSULTA_ATIVA', 7),
        ('CNPJ_URL', 8),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', 9),
        ('COBRANCA_APTO_EXIGE_EMAIL', 10),
        ('COBRANCA_APTO_EXIGE_ENDERECO', 11),
        ('COBRANCA_APTO_EXIGE_TELEFONE', 12),
        ('CONSULTA_TEMPO_LIMITE_SEG', 13),
        ('PARCEIRO_ROTULO', 14),
        ('PARCEIRO_ROTULO_PLURAL', 15),
        ('SELETOR_LIMITE', 16),
        -- Financeiro e bancos
        ('AGENDA_ATUALIZAR_MIN', 17),
        ('AGENDA_PERIODO_MAX_DIAS', 18),
        ('BANCO_CONCILIA_ATRASO_DIAS', 19),
        ('BANCO_CONCILIA_AUTOMATICA', 20),
        ('BANCO_CONCILIA_BAIXA_AUTO', 21),
        ('BANCO_CONCILIA_BAIXA_AUTO_DIAS', 22),
        ('BANCO_CONCILIA_BAIXA_AUTO_TIPOS', 23),
        ('BANCO_CONCILIA_BAIXA_DIAS', 24),
        ('BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL', 25),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', 26),
        ('BANCO_EXTRATO_MAX_DIAS', 27),
        ('BANCO_LIQUIDACAO_TEXTOS', 28),
        ('BANCO_OFX_PREFERE_CORRENTE', 29),
        ('BANCO_OFX_TAMANHO_MAX_KB', 30),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', 31),
        ('BANCO_SALDO_INICIAL_AVISO_GRUPO', 32),
        ('FIN_APLIC_INTEGRACAO', 33),
        ('FIN_APLIC_PLANO_IRRF', 34),
        ('FIN_APLIC_PLANO_RENDIMENTO', 35),
        ('FIN_BAIXA_CALCULA_PAGAR', 36),
        ('FIN_BAIXA_CARENCIA_DIAS', 37),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', 38),
        ('FIN_BAIXA_DIAS_FUTURO', 39),
        ('FIN_BAIXA_FORMA_PADRAO', 40),
        ('FIN_BAIXA_JUROS_MES_PERC', 41),
        ('FIN_BAIXA_MOVIMENTO_POR_PARCELA', 42),
        ('FIN_BAIXA_MOVIMENTO_UNICO_FORMAS', 43),
        ('FIN_BAIXA_MULTA_PERC', 44),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', 45),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', 46),
        ('FIN_COMPETENCIA_MESES', 47),
        ('FIN_CUSTO_MAX_DIAS', 48),
        ('FIN_CUSTO_MIGRADO_ATE', 49),
        ('FIN_CUSTO_PERMUTA_CONTAS', 50),
        ('FIN_DATA_AVISO_DIAS', 51),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', 52),
        ('FIN_DUPLIC_VALOR_DIAS', 53),
        ('FIN_EMISSAO_DIAS_FUTURO', 54),
        ('FIN_LISTA_DIAS_A_VENCER', 55),
        ('FIN_LISTA_OCULTA_CANCELADAS', 56),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', 57),
        ('FIN_LISTA_POR_PAGINA', 58),
        ('FIN_LISTA_SITUACAO_INICIAL', 59),
        ('FIN_LISTA_VISAO_INICIAL', 60),
        ('FIN_LIVRO_AUTO_DESDE', 61),
        ('FIN_LIVRO_AVISO_GRUPO', 62),
        ('FIN_LIVRO_CAIXA_CONTABIL', 63),
        ('FIN_LIVRO_CONFERIR_MESES', 64),
        ('FIN_LIVRO_CONTRAPARTIDA', 65),
        ('FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO', 66),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', 67),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', 68),
        ('FIN_LIVRO_ENTREGA_GRUPO', 69),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', 70),
        ('FIN_LIVRO_MAX_DIAS', 71),
        ('FIN_LIVRO_MIGRADO_ATE', 72),
        ('FIN_LIVRO_MODO', 73),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', 74),
        ('FIN_LIVRO_PLANILHA_COLUNAS', 75),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', 76),
        ('FIN_LIVRO_SUPRIMENTO', 77),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', 78),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', 79),
        ('FIN_NF_MAX_DIAS', 80),
        ('FIN_NF_MIGRADO_ATE', 81),
        ('FIN_OCORRENCIA_AUTO_ATIVA', 82),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', 83),
        ('FIN_OCORRENCIA_AUTO_GRUPO', 84),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', 85),
        ('FIN_PEND_A_PARTIR_DE', 86),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', 87),
        ('FIN_PEND_RECEBER_NAO_APTO', 88),
        ('FIN_PEND_SEM_CENTRO', 89),
        ('FIN_PEND_SEM_DOCUMENTO', 90),
        ('FIN_PEND_SEM_PLANO', 91),
        ('FIN_PEND_VENCIDA_DIAS', 92),
        ('FIN_REAJUSTE_CASAS_FATOR', 93),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', 94),
        ('FIN_REAJUSTE_TIPO_PARCELA', 95),
        ('FIN_REAJUSTE_VENCIDAS', 96),
        ('FIN_RECEITAS_INTEGRACOES', 97),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', 98),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', 99),
        ('FIN_REGRA_DUPLIC_VALOR', 100),
        ('FIN_REGRA_TIPO_CONTA', 101),
        ('FIN_REGRA_TIPO_PARCEIRO', 102),
        ('FIN_REGRA_VALOR_FORA_PADRAO', 103),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', 104),
        ('FIN_TRANSF_ENTRE_EMPRESAS', 105),
        ('FIN_TRAVA_DATAS_ATIVA', 106),
        ('FIN_VALOR_FORA_PADRAO_MESES', 107),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', 108),
        ('FIN_VALOR_FORA_PADRAO_VEZES', 109),
        ('FIN_VENC_NAO_UTIL_PAGAR', 110),
        ('FIN_VENC_NAO_UTIL_RECEBER', 111),
        ('FIN_VENCIMENTO_ANOS_FUTURO', 112),
        ('INICIO_ANOS_PADRAO', 113),
        ('INICIO_INCLUI_PROJECAO_PADRAO', 114),
        ('INICIO_INCLUI_REALIZADO_PADRAO', 115),
        ('INICIO_PERIODO_PADRAO', 116),
        ('INICIO_SALDO_ACUMULADO_PADRAO', 117),
        ('INICIO_VISAO_PADRAO', 118),
        -- Sistema
        ('AMBIENTE', 119),
        ('AMBIENTE_TESTE_DICAS', 120),
        ('AMBIENTE_TESTE_EMAILS', 121),
        ('ANEXO_PASTA_RAIZ', 122),
        ('ANEXO_TAMANHO_MAX_MB', 123),
        ('ATUALIZACAO_PASTA', 124),
        ('BACKUP_DIAS_ALERTA_TESTE', 125),
        ('BACKUP_DIAS_MANTER', 126),
        ('BACKUP_HORAS_ALERTA_COMPLETO', 127),
        ('BACKUP_HORAS_ALERTA_LOG', 128),
        ('BACKUP_NUVEM_LOGS', 129),
        ('BACKUP_NUVEM_MANTER', 130),
        ('BACKUP_NUVEM_SUBPASTA', 131),
        ('BACKUP_PASTA', 132),
        ('BACKUP_PASTA_EXTERNA', 133),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', 134),
        ('CALENDARIO_ANO_INICIAL', 135),
        ('CALENDARIO_ANOS_FRENTE', 136),
        ('CALENDARIO_AVISO_ANOS', 137),
        ('CALENDARIO_AVISO_GRUPO', 138),
        ('CALENDARIO_SABADO_EMPRESA', 139),
        ('EMAIL_ADMIN_ALERTA', 140),
        ('EMAIL_COR_ALERTA', 141),
        ('EMAIL_COR_SUCESSO', 142),
        ('EMAIL_DOMINIO_INTERNO', 143),
        ('EMAIL_LOCAL_LIBERADOS', 144),
        ('EMAIL_LOGO_ENDERECO', 145),
        ('EMAIL_LOGO_MODO', 146),
        ('EMAIL_LOGO_NOME_ARQUIVO', 147),
        ('EMAIL_MINUTOS_PRESO', 148),
        ('EMAIL_RODAPE_CNPJ', 149),
        ('EMAIL_TENTATIVAS_MAX', 150),
        ('EMAIL_TESTE', 151),
        ('EMPRESA_COR_PRINCIPAL', 152),
        ('EMPRESA_COR_SECUNDARIA', 153),
        ('EMPRESA_LOGO', 154),
        ('EMPRESA_LOGO_EMAIL', 155),
        ('EMPRESA_LOGO_HORIZONTAL', 156),
        ('EMPRESA_LOGO_SIMBOLO', 157),
        ('ENTER_PROXIMO_CAMPO_PADRAO', 158),
        ('FILTRO_SALVO_MAX', 159),
        ('FONTE_TAMANHO_PADRAO', 160),
        ('IDENTIDADE_PASTA', 161),
        ('LIXEIRA_ATIVA', 162),
        ('LIXEIRA_AVISO_DIAS', 163),
        ('LIXEIRA_AVISO_GRUPO', 164),
        ('LIXEIRA_DIAS_GUARDA', 165),
        ('LIXEIRA_LIMPEZA_ATIVA', 166),
        ('LOG_PASSO_DIAS_RETENCAO', 167),
        ('LOGIN_COMPUTADOR_MINUTOS', 168),
        ('LOGIN_COMPUTADOR_TENTATIVAS', 169),
        ('MODULOS_AVISO_TELAS_NOVAS', 170),
        ('MODULOS_MOTIVO_OBRIGATORIO', 171),
        ('NOVIDADES_AVISO_ATIVO', 172),
        ('NOVIDADES_VERSOES_MAX', 173),
        ('SAIDA_EMAIL_CONTA', 174),
        ('SAIDA_EMAIL_MAX_DESTINATARIOS', 175),
        ('SAIDA_PDF_MAX_LINHAS', 176),
        ('SAUDE_DIARIA_GRUPO', 177),
        ('SAUDE_DIARIA_SEM_NOVIDADE', 178),
        ('SENHA_PBKDF2_ITERACOES', 179),
        ('SENHA_PROVISORIA_HORAS', 180),
        ('SENHA_PROVISORIA_PADRAO', 181),
        ('SENHA_TAMANHO_MINIMO', 182),
        ('SENHA_TENTATIVAS_BLOQUEIO', 183),
        ('SESSAO_MINUTOS_INATIVIDADE', 184),
        ('SISTEMA_NOME', 185),
        ('TEMA_PADRAO', 186),
        ('VERSAO_AVISO_EMAIL_ATIVO', 187),
        ('VERSAO_AVISO_GRUPO', 188),
        -- Incluídos depois da P50 (na ordem em que nasceram)
        ('FIN_ARQ_MORTO_MAX_EXPORTAR', 189),
        ('FIN_ARQ_MORTO_MAX_RETORNAR', 190),
        ('FIN_PEND_SEM_NF_DIAS', 191),
        ('FIN_DOCS_VALIDADE_DIAS', 192),
        ('FIN_DOCS_AVISO_GRUPO', 193),
        ('FIN_RECIBO_RESSALVA', 194),
        ('FIN_RECIBO_CHEQUE_TEXTO', 195),
        ('FIN_RECIBO_ASSINANTE', 196),
        ('FIN_RECIBO_EMAIL_ASSUNTO', 197),
        ('FIN_RECIBO_EMAIL_TEXTO', 198),
        ('COBR_BOLETO_AVISO_GOLPE', 199),
        ('COBR_BOLETO_PDF_MAX', 200),
        ('COBR_REMESSA_HORA_LIMITE', 201),
        ('BANCO_CONCILIA_SOMA_MAX', 202),
        ('FIN_REAJUSTE_CONTAS_VENDA', 203),
        ('COBR_EMAIL_ASSUNTO', 204),
        ('COBR_EMAIL_TEXTO', 205),
        ('COBR_EMAIL_VENCIDO_ASSUNTO', 206),
        ('COBR_EMAIL_VENCIDO_TEXTO', 207),
        ('COBR_BOLETO_INSTRUCAO', 208),
        ('COBR_API_LIGADA', 209),
        ('COBR_API_TENTATIVAS_MAX', 210),
        ('COBR_API_FALHAS_AVISO', 211),
        ('COBR_API_MINUTOS_PRESO', 212),
        ('COBR_API_AVISO_GRUPO', 213),
        ('COBR_API_QRCODE_DIAS', 214),   -- aposentado em 24/12/2026 (B7g2), nunca chegou à CMJ
        ('COBR_API_PAGOS_MINUTOS', 215),
        ('COBR_API_PAGOS_INICIO', 216),
        ('COBR_API_PAGOS_FIM', 217),
        ('COBR_API_PAGOS_DIAS', 218),
        ('ROTINA_HISTORICO_DIAS', 219),
        ('FIN_CONF_A_PARTIR_DE', 220),
        ('FIN_CONF_AVISO_GRUPO', 221),
        ('FIN_CONF_DATA_FUTURA', 222),
        ('FIN_CONF_PAGTO_REPETIDO', 223),
        ('FIN_CONF_TRANSF_DOBRO', 224),
        ('FIN_CONF_CONTA_REPETIDA', 225),
        ('FIN_CONF_SEM_MOVIMENTO', 226),
        ('FIN_CONF_VENC_EMISSAO', 227),
        ('FIN_CONF_VENC_ANOS', 228),
        ('FIN_CONF_TOTAIS', 229),
        ('FIN_CREDITO_CLIENTE', 230),
        ('FIN_RENEGOCIACAO', 231),
        ('FIN_RENEGOCIACAO_MAX_PARCELAS', 232),
        ('BACKUP_ANEXOS', 233),
        ('IMOB_SEM_REGISTRO', 234),
        ('IMOB_FRACAO_TOLERANCIA', 235),
        ('IMOB_AREA_TOLERANCIA', 236),
        ('IMOB_LOTE_MAX', 237)
     ) v (CHAVE, NUMERO);

DECLARE @Erro NVARCHAR(2000) = N'';

-- 1. A própria lista: nem chave nem número repetido.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), n.CHAVE + ' = ' + CONVERT(VARCHAR(10), n.NUMERO)), N', '), N'')
FROM #Numero n
WHERE n.NUMERO <= 0
   OR EXISTS (SELECT 1 FROM #Numero d WHERE d.NUMERO = n.NUMERO AND d.CHAVE <> n.CHAVE)
   OR (SELECT COUNT(*) FROM #Numero d WHERE d.CHAVE = n.CHAVE) > 1;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número ou parâmetro repetido na carga: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 2. Número já dado é fixo.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(200), p.CHAVE + ' (' + CONVERT(VARCHAR(10), p.NUMERO) + ' no banco, ' + CONVERT(VARCHAR(10), n.NUMERO) + ' na carga)'), N', '), N'')
FROM #Numero n
INNER JOIN SIS.Parametro p ON p.CHAVE = n.CHAVE
WHERE p.NUMERO <> 0 AND p.NUMERO <> n.NUMERO;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Numero;
    SET @Erro = N'Carga_SIS_Parametro_Numero: número já dado é fixo e não pode mudar: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

-- 3. Preenche só o que está vazio.
UPDATE p
   SET p.NUMERO = n.NUMERO
FROM SIS.Parametro p
INNER JOIN #Numero n ON n.CHAVE = p.CHAVE
WHERE p.NUMERO = 0;

DROP TABLE IF EXISTS #Numero;

-- 4. Ninguém sem número.
SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), p.CHAVE), N', '), N'')
FROM SIS.Parametro p
WHERE p.NUMERO = 0;
IF @Erro <> N''
BEGIN
    SET @Erro = N'Carga_SIS_Parametro_Numero: parâmetro sem número (incluir no fim da carga): ' + @Erro;
    THROW 50001, @Erro, 1;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros que cada tela usa (P50b-2a)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do quadro "Parâmetros que esta tela usa" da ajuda
                (SIS.Tela_Parametro). Uma linha por tela ou ficha: o código
                curto e as chaves dos parâmetros, separadas por espaço.
                Regras:
                  - tela, ficha ou parâmetro novo: acrescentar AQUI, no mesmo
                    pacote. O teste das telas acusa a chave que está num campo
                    (data-parametro) e falta no quadro da tela;
                  - entram também os parâmetros sem campo próprio e os das
                    rotinas ligadas à tela (ex.: aviso do livro caixa);
                  - o número não é escrito aqui: vem de SIS.Parametro.NUMERO;
                  - a carga deixa a tabela igual à lista (inclui o que falta e
                    tira o que saiu) e PARA com erro se houver código de tela
                    ou parâmetro que não existe.
                No MASTER, vai depois das cargas do código das telas e do
                número dos parâmetros (montar_master, ESPECIAL 9.87).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).
    v1.1 (21/12/2026) - AM-a: FIN-0010 (Arquivo morto).
    v1.2 (21/12/2026) - AM-b: FIN-0010 com os parâmetros do menu Saídas.
    v1.3 (21/12/2026) - AM-c1: FIN-0010 com FIN_ARQ_MORTO_MAX_RETORNAR.
    v1.4 (22/12/2026) - B2b: COB-0001 (Boletos).
    v1.5 (22/12/2026) - B2c: COB-0001 com COBR_BOLETO_PDF_MAX.
    v1.6 (23/12/2026) - B3c: COB-0001 com COBR_REMESSA_HORA_LIMITE.
    v1.7 (23/12/2026) - B4d2a: BCO-0007 com BANCO_CONCILIA_SOMA_MAX.
    v1.8 (23/12/2026) - R27c: FIN-0004 e FIN-0007 com FIN_REAJUSTE_CONTAS_VENDA.
    v1.9 (23/12/2026) - B5b: COB-0002 (Convênios de cobrança).
    v1.10 (23/12/2026) - B5c1: COB-0001 com os parâmetros do menu Saídas.
    v1.11 (23/12/2026) - B5e: COB-0001 com os parâmetros do retorno.
    v1.12 (23/12/2026) - B6a: COB-0001 com os textos do e-mail e a instrução; COB-0002 com a instrução.
    v1.13 (23/12/2026) - B7a: COB-0001 e COB-0002 com os parâmetros da API do Sicredi.
    v1.14 (24/12/2026) - B7e: COB-0001 com COBR_API_PAGOS_*.
    v1.15 (24/12/2026) - P52a: SIS-0005 (Rotinas automáticas).
    v1.16 (24/12/2026) - B7g: COB-0001 sem COBR_API_QRCODE_DIAS; SIS-0005 com
                         ROTINA_HISTORICO_DIAS e LOG_PASSO_DIAS_RETENCAO.
    v1.17 (24/12/2026) - P53: SIS-0012 (Grupos de e-mail).
    v1.18 (25/12/2026) - I2: IMB-0001 (Empreendimentos) e IMB-0003 (Unidades).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Uso;
SELECT DISTINCT v.CODIGO_CURTO, CAST(LTRIM(RTRIM(s.value)) AS VARCHAR(60)) AS CHAVE
INTO #Uso
FROM (VALUES
        -- Cadastros
        (CAST('CAD-0001' AS VARCHAR(10)), CAST('SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS' AS VARCHAR(MAX))),   -- Empresas
        ('CAD-0002', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da empresa
        ('CAD-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE PARCEIRO_ROTULO_PLURAL SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Parceiros
        ('CAD-0004', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE CONSULTA_TEMPO_LIMITE_SEG PARCEIRO_ROTULO SELETOR_LIMITE '
            + 'FIN_LISTA_OCULTA_SO_CONTABIL ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ficha do parceiro
        ('CAD-0006', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Centros de custo
        ('CAD-0007', 'CENTRO_ENCERRADO_BLOQUEIA SELETOR_LIMITE ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do centro de custo
        ('CAD-0008', 'FIN_PEND_SEM_NF_DIAS LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Plano de contas
        ('CAD-0009', 'CALENDARIO_ANO_INICIAL CALENDARIO_ANOS_FRENTE CALENDARIO_AVISO_ANOS CALENDARIO_AVISO_GRUPO '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Feriados
        ('CAD-0010', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Índices
        -- Cobrança
        ('COB-0001', 'COBR_API_AVISO_GRUPO COBR_API_FALHAS_AVISO COBR_API_LIGADA COBR_API_MINUTOS_PRESO COBR_API_PAGOS_DIAS COBR_API_PAGOS_FIM COBR_API_PAGOS_INICIO COBR_API_PAGOS_MINUTOS COBR_API_TENTATIVAS_MAX BANCO_CONCILIA_DIAS_TOLERANCIA COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_INSTRUCAO COBR_BOLETO_PDF_MAX COBR_EMAIL_ASSUNTO COBR_EMAIL_TEXTO '
            + 'COBR_EMAIL_VENCIDO_ASSUNTO COBR_EMAIL_VENCIDO_TEXTO COBR_REMESSA_HORA_LIMITE FIN_BAIXA_MULTA_PERC FIN_LISTA_POR_PAGINA '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Boletos
        ('COB-0002', 'COBR_API_LIGADA COBR_BOLETO_INSTRUCAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC'),   -- Convênios de cobrança
        -- Financeiro
        ('FIN-0001', 'AGENDA_ATUALIZAR_MIN AGENDA_PERIODO_MAX_DIAS FIN_DOCS_AVISO_GRUPO FIN_DOCS_VALIDADE_DIAS FIN_PEND_SEM_NF_DIAS FIN_LISTA_POR_PAGINA INICIO_ANOS_PADRAO '
            + 'INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Agenda (tela inicial)
        ('FIN-0002', 'SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DIAS_FUTURO '
            + 'FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a pagar
        ('FIN-0003', 'FIN_CREDITO_CLIENTE FIN_RENEGOCIACAO COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'FIN_CREDITO_CLIENTE FIN_RENEGOCIACAO FIN_RENEGOCIACAO_MAX_PARCELAS CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CONTAS_VENDA FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_CONTAS_VENDA FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
        ('FIN-0008', 'FIN_LIVRO_AUTO_DESDE FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CAIXA_CONTABIL FIN_LIVRO_CONFERIR_MESES '
            + 'FIN_LIVRO_CONTRAPARTIDA FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO FIN_LIVRO_CONTRAPARTIDA_TEXTO '
            + 'FIN_LIVRO_ENTREGA_DIA_LIMITE FIN_LIVRO_ENTREGA_GRUPO FIN_LIVRO_INCLUI_SO_CONTABIL FIN_LIVRO_MAX_DIAS '
            + 'FIN_LIVRO_MIGRADO_ATE FIN_LIVRO_MODO FIN_LIVRO_PLANILHA_ARQUIVO FIN_LIVRO_PLANILHA_COLUNAS '
            + 'FIN_LIVRO_SO_CENTRO_CONTABIL FIN_LIVRO_SUPRIMENTO FIN_LIVRO_SUPRIMENTO_FORMAS FIN_LIVRO_SUPRIMENTO_TEXTO'),   -- Livro caixa contábil
        ('FIN-0009', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tipos de pendência
        ('FIN-0010', 'FIN_ARQ_MORTO_MAX_EXPORTAR FIN_ARQ_MORTO_MAX_RETORNAR FIN_LISTA_POR_PAGINA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Arquivo morto
        ('FIN-0011', 'FIN_CUSTO_MAX_DIAS FIN_CUSTO_MIGRADO_ATE FIN_CUSTO_PERMUTA_CONTAS SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Custo por empresa/obra
        ('FIN-0012', 'FIN_NF_MAX_DIAS FIN_NF_MIGRADO_ATE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Notas fiscais recebidas
        ('FIN-0013', 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CASAS_FATOR '
            + 'FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Valor atualizado
        ('FIN-0014', 'FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Receitas recebidas
        ('FIN-0015', 'SELETOR_LIMITE FIN_APLIC_INTEGRACAO FIN_APLIC_PLANO_IRRF FIN_APLIC_PLANO_RENDIMENTO SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Aplicações financeiras
        ('FIN-0016', 'ANEXO_PASTA_RAIZ FIN_CAIXA_FECHAMENTO_TIPOS FIN_LIVRO_PLANILHA_COLUNAS FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Fechamento contábil
        ('FIN-0017', 'FIN_CONF_A_PARTIR_DE FIN_CONF_AVISO_GRUPO FIN_CONF_DATA_FUTURA FIN_CONF_PAGTO_REPETIDO FIN_CONF_TRANSF_DOBRO FIN_CONF_CONTA_REPETIDA '
            + 'FIN_CONF_SEM_MOVIMENTO FIN_CONF_VENC_EMISSAO FIN_CONF_VENC_ANOS FIN_CONF_TOTAIS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conferência diária
        ('FIN-0018', 'FIN_CREDITO_CLIENTE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Créditos de clientes
        -- Bancos
        ('BCO-0001', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas bancárias
        ('BCO-0002', 'SELETOR_LIMITE BANCO_SALDO_INICIAL_AVISO_GRUPO ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da conta
        ('BCO-0003', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Bancos
        ('BCO-0004', 'SELETOR_LIMITE FIN_BAIXA_DIAS_FUTURO FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_LISTA_POR_PAGINA '
            + 'FIN_TRANSF_ENTRE_EMPRESAS FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Transferências
        ('BCO-0005', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_EXTRATO_MAX_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS '
            + 'FIN_CAIXA_FECHAMENTO_TIPOS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Extrato e saldos
        ('BCO-0006', 'BANCO_CONCILIA_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_TIPOS '
            + 'FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Fechamento de caixa
        ('BCO-0007', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_CONCILIA_AUTOMATICA BANCO_CONCILIA_BAIXA_AUTO '
            + 'BANCO_CONCILIA_BAIXA_AUTO_DIAS BANCO_CONCILIA_BAIXA_AUTO_TIPOS BANCO_CONCILIA_BAIXA_DIAS '
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_CONCILIA_SOMA_MAX BANCO_EXTRATO_MAX_DIAS '
            + 'BANCO_LIQUIDACAO_TEXTOS BANCO_OFX_PREFERE_CORRENTE BANCO_OFX_TAMANHO_MAX_KB BANCO_REGRA_LANCAR_AUTOMATICO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conciliação
        -- Sistema
        ('SIS-0004', 'MODULOS_AVISO_TELAS_NOVAS MODULOS_MOTIVO_OBRIGATORIO'),   -- Módulos e telas
        ('SIS-0005', 'CALENDARIO_AVISO_GRUPO EMAIL_ADMIN_ALERTA FIN_CONF_AVISO_GRUPO FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO LOG_PASSO_DIAS_RETENCAO ROTINA_HISTORICO_DIAS SAUDE_DIARIA_GRUPO'),   -- Rotinas automáticas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0012', 'BANCO_SALDO_INICIAL_AVISO_GRUPO CALENDARIO_AVISO_GRUPO COBR_API_AVISO_GRUPO FIN_CONF_AVISO_GRUPO FIN_DOCS_AVISO_GRUPO FIN_LIVRO_AVISO_GRUPO '
            + 'FIN_LIVRO_ENTREGA_GRUPO FIN_OCORRENCIA_AUTO_GRUPO LIXEIRA_AVISO_GRUPO SAUDE_DIARIA_GRUPO VERSAO_AVISO_GRUPO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Grupos de e-mail
        ('SIS-0014', 'EMAIL_RODAPE_CNPJ EMPRESA_COR_PRINCIPAL EMPRESA_LOGO_EMAIL SISTEMA_NOME'),   -- Comunicados
        ('SIS-0018', 'LIXEIRA_ATIVA LIXEIRA_AVISO_DIAS LIXEIRA_AVISO_GRUPO LIXEIRA_DIAS_GUARDA LIXEIRA_LIMPEZA_ATIVA'),   -- Lixeira
        ('SIS-0019', 'NOVIDADES_AVISO_ATIVO NOVIDADES_VERSOES_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS VERSAO_AVISO_EMAIL_ATIVO VERSAO_AVISO_GRUPO'),   -- Versões
        ('SIS-0020', 'BACKUP_DIAS_ALERTA_TESTE BACKUP_DIAS_MANTER BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG '
            + 'BACKUP_NUVEM_LOGS BACKUP_NUVEM_MANTER BACKUP_NUVEM_SUBPASTA BACKUP_PASTA BACKUP_PASTA_EXTERNA '
            + 'BACKUP_RESTAURACAO_MOTIVO_MINIMO EMAIL_ADMIN_ALERTA'),   -- Backups
        -- Imóveis
        ('IMB-0001', 'IMOB_AREA_TOLERANCIA IMOB_FRACAO_TOLERANCIA IMOB_SEM_REGISTRO LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Empreendimentos
        ('IMB-0003', 'IMOB_AREA_TOLERANCIA IMOB_LOTE_MAX LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Unidades
        ('SIS-0022', 'INICIO_ANOS_PADRAO INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO ENTER_PROXIMO_CAMPO_PADRAO FONTE_TAMANHO_PADRAO '
            + 'TEMA_PADRAO')    -- Minhas preferências
     ) v (CODIGO_CURTO, CHAVES)
CROSS APPLY STRING_SPLIT(v.CHAVES, ' ') s
WHERE LTRIM(RTRIM(s.value)) <> '';

DECLARE @Erro NVARCHAR(2000) = N'';

SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), x.NOME), N', '), N'')
FROM (SELECT DISTINCT u.CODIGO_CURTO AS NOME FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO_CURTO = u.CODIGO_CURTO)
        AND NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CODIGO_CURTO = u.CODIGO_CURTO)
      UNION
      SELECT DISTINCT u.CHAVE FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = u.CHAVE)) x;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Uso;
    SET @Erro = N'Carga_SIS_Tela_Parametro: tela ou parâmetro que não existe: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

BEGIN TRANSACTION;

DELETE t
FROM SIS.Tela_Parametro t
INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO
WHERE NOT EXISTS (SELECT 1 FROM #Uso u WHERE u.CODIGO_CURTO = t.CODIGO_CURTO AND u.CHAVE = p.CHAVE);

INSERT INTO SIS.Tela_Parametro (CODIGO_CURTO, ID_PARAMETRO, USUARIO_CRIACAO)
SELECT u.CODIGO_CURTO, p.ID_PARAMETRO, N'carga P50b'
FROM #Uso u
INNER JOIN SIS.Parametro p ON p.CHAVE = u.CHAVE
WHERE NOT EXISTS (SELECT 1 FROM SIS.Tela_Parametro t WHERE t.CODIGO_CURTO = u.CODIGO_CURTO AND t.ID_PARAMETRO = p.ID_PARAMETRO);

COMMIT TRANSACTION;

DROP TABLE IF EXISTS #Uso;
GO

PRINT N'Pacote i2 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
