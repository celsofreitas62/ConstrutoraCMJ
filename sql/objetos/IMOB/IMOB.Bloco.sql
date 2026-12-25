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
