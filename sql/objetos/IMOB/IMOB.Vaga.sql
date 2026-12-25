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
