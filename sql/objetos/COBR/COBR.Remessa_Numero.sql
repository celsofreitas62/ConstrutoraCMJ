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
