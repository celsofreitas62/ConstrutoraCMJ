/*******************************************************************************
  Objeto      : [CAD].[Indice] e [CAD].[Indice_Valor]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Índices de reajuste (P33a1, pedido da Renata de 06/12/2026):
                INCC-M e IGP-M da FGV, com o número-índice de cada mês
                (Dez/1992 = 1 no INCC-M). Usados pelo reajuste das parcelas de
                venda (FIN.Parcela_Reajuste) e, na fase 5, pelos contratos.
                CAD.Indice: CASAS_CALCULO = casas do número-índice que o sistema
                calcula enquanto a FGV não publica (fábrica 2, a confirmar com a
                Renata; pergunta 2 do questionário P33a). SISTEMA = 1: índice de
                fábrica (o código não muda).
                CAD.Indice_Valor: um mês por linha (MES = dia 1º). ORIGEM:
                  CALCULADO = (variação ÷ 100 + 1) × número-índice do mês
                              anterior, arredondado em CASAS_CALCULO;
                  OFICIAL   = número publicado pela FGV, digitado;
                  INFORMADO = carga da tabela da CMJ (2026).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[CAD].[Indice]', N'U') IS NULL
BEGIN
    CREATE TABLE [CAD].[Indice]
    (
        ID_INDICE          INT            IDENTITY(1,1) NOT NULL,
        CODIGO             VARCHAR(20)    NOT NULL,
        NOME               NVARCHAR(80)   NOT NULL,
        FONTE              NVARCHAR(80)   NOT NULL CONSTRAINT DF_Indice_FONTE           DEFAULT (N''),
        CASAS_CALCULO      TINYINT        NOT NULL CONSTRAINT DF_Indice_CASAS           DEFAULT (2),
        OBSERVACAO         NVARCHAR(400)  NOT NULL CONSTRAINT DF_Indice_OBSERVACAO      DEFAULT (N''),
        SISTEMA            BIT            NOT NULL CONSTRAINT DF_Indice_SISTEMA         DEFAULT (0),
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Indice_ATIVO           DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Indice_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Indice_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Indice        PRIMARY KEY CLUSTERED (ID_INDICE),
        CONSTRAINT UQ_Indice_CODIGO UNIQUE (CODIGO),
        CONSTRAINT CK_Indice_CODIGO CHECK (CODIGO <> ''),
        CONSTRAINT CK_Indice_NOME   CHECK (NOME <> N''),
        CONSTRAINT CK_Indice_CASAS  CHECK (CASAS_CALCULO BETWEEN 0 AND 6)
    );
END;
GO

IF OBJECT_ID(N'[CAD].[Indice_Valor]', N'U') IS NULL
BEGIN
    CREATE TABLE [CAD].[Indice_Valor]
    (
        ID_INDICE_VALOR    INT            IDENTITY(1,1) NOT NULL,
        ID_INDICE          INT            NOT NULL,
        MES                DATE           NOT NULL,
        VARIACAO_PERC      DECIMAL(9,4)   NULL,
        NUMERO_INDICE      DECIMAL(18,6)  NOT NULL,
        ORIGEM             VARCHAR(10)    NOT NULL,
        OBSERVACAO         NVARCHAR(400)  NOT NULL CONSTRAINT DF_Indice_Valor_OBSERVACAO      DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Indice_Valor_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Indice_Valor_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Indice_Valor        PRIMARY KEY CLUSTERED (ID_INDICE_VALOR),
        CONSTRAINT UQ_Indice_Valor_MES    UNIQUE (ID_INDICE, MES),
        CONSTRAINT FK_Indice_Valor_Indice FOREIGN KEY (ID_INDICE) REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT CK_Indice_Valor_MES    CHECK (DAY(MES) = 1),
        CONSTRAINT CK_Indice_Valor_NUMERO CHECK (NUMERO_INDICE > 0),
        CONSTRAINT CK_Indice_Valor_ORIGEM CHECK (ORIGEM IN ('CALCULADO', 'OFICIAL', 'INFORMADO'))
    );
END;
GO
