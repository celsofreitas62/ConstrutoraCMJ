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
