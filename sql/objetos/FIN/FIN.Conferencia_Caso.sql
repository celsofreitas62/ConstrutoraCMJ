/*******************************************************************************
  Objeto      : [FIN].[Conferencia_Caso] e [FIN].[Conferencia_Rodada]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Conferência diária dos lançamentos (P25, FIN-0017).
                Conferencia_Caso: cada erro achado, uma linha por regra e
                registro. SITUACAO: ABERTO, RESOLVIDO (corrigido; a própria
                conferência marca) ou IGNORADO (alguém disse que é normal, com
                motivo). Ignorado volta a ABERTO se a data ou o valor mudar.
                DT_AVISO: quando saiu no e-mail (cada caso sai uma vez).
                Conferencia_Rodada: cada vez que a conferência rodou.
  Changelog:
    v1.0 (24/12/2026) - Criação (P25a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Conferencia_Caso]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Conferencia_Caso]
    (
        ID_CONFERENCIA_CASO  BIGINT         IDENTITY(1,1) NOT NULL,
        REGRA                VARCHAR(20)    NOT NULL,
        ID_REGISTRO          BIGINT         NOT NULL,
        ID_EMPRESA           INT            NULL,
        DATA                 DATE           NULL,
        VALOR                DECIMAL(18,2)  NULL,
        DESCRICAO            NVARCHAR(400)  NOT NULL CONSTRAINT DF_Conferencia_Caso_DESCRICAO DEFAULT (N''),
        LINK                 VARCHAR(200)   NOT NULL CONSTRAINT DF_Conferencia_Caso_LINK      DEFAULT (''),
        SITUACAO             VARCHAR(10)    NOT NULL CONSTRAINT DF_Conferencia_Caso_SITUACAO  DEFAULT ('ABERTO'),
        DT_ACHADO            DATETIME2(0)   NOT NULL CONSTRAINT DF_Conferencia_Caso_DT_ACHADO DEFAULT (SYSDATETIME()),
        DT_AVISO             DATETIME2(0)   NULL,
        DT_RESOLVIDO         DATETIME2(0)   NULL,
        RESOLUCAO            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Conferencia_Caso_RESOLUCAO DEFAULT (N''),
        DT_IGNORADO          DATETIME2(0)   NULL,
        USUARIO_IGNORADO     NVARCHAR(100)  NOT NULL CONSTRAINT DF_Conferencia_Caso_USUARIO_IGNORADO DEFAULT (N''),
        MOTIVO_IGNORADO      NVARCHAR(400)  NOT NULL CONSTRAINT DF_Conferencia_Caso_MOTIVO_IGNORADO  DEFAULT (N''),
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Conferencia_Caso_DT_CRIACAO       DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Conferencia_Caso_USUARIO_CRIACAO  DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO         DATETIME2(0)   NULL,
        USUARIO_ALTERACAO    NVARCHAR(100)  NULL,
        CONSTRAINT PK_Conferencia_Caso          PRIMARY KEY CLUSTERED (ID_CONFERENCIA_CASO),
        CONSTRAINT UQ_Conferencia_Caso_REGISTRO UNIQUE (REGRA, ID_REGISTRO),
        CONSTRAINT FK_Conferencia_Caso_Empresa  FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT CK_Conferencia_Caso_SITUACAO CHECK (SITUACAO IN ('ABERTO', 'RESOLVIDO', 'IGNORADO'))
    );
    CREATE INDEX IX_Conferencia_Caso_SITUACAO ON [FIN].[Conferencia_Caso] (SITUACAO, DT_ACHADO);
END;
GO

IF OBJECT_ID(N'[FIN].[Conferencia_Rodada]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Conferencia_Rodada]
    (
        ID_CONFERENCIA_RODADA  BIGINT         IDENTITY(1,1) NOT NULL,
        DT_RODADA              DATETIME2(0)   NOT NULL CONSTRAINT DF_Conferencia_Rodada_DT_RODADA DEFAULT (SYSDATETIME()),
        ORIGEM                 VARCHAR(10)    NOT NULL,
        USUARIO                NVARCHAR(100)  NOT NULL CONSTRAINT DF_Conferencia_Rodada_USUARIO    DEFAULT (N''),
        QTD_NOVOS              INT            NOT NULL CONSTRAINT DF_Conferencia_Rodada_QTD_NOVOS      DEFAULT (0),
        QTD_RESOLVIDOS         INT            NOT NULL CONSTRAINT DF_Conferencia_Rodada_QTD_RESOLVIDOS DEFAULT (0),
        QTD_ABERTOS            INT            NOT NULL CONSTRAINT DF_Conferencia_Rodada_QTD_ABERTOS    DEFAULT (0),
        CONSTRAINT PK_Conferencia_Rodada        PRIMARY KEY CLUSTERED (ID_CONFERENCIA_RODADA),
        CONSTRAINT CK_Conferencia_Rodada_ORIGEM CHECK (ORIGEM IN ('AGENDA', 'MANUAL'))
    );
END;
GO
