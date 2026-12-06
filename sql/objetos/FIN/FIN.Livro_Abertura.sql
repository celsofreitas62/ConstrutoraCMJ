/*******************************************************************************
  Objeto      : [FIN].[Livro_Abertura]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Saldo de abertura do livro caixa contábil (P33b), por empresa
                (ID_CONTA vazio = saldo da empresa) ou por conta. Vale no modo
                INTEGRADOS (FIN_LIVRO_MODO): a partir de DT_ABERTURA o saldo do
                livro = VALOR + linhas do dia em diante; linhas anteriores ficam
                como histórico (não contam no saldo), como o saldo inicial da
                conta bancária. No modo REAL vale o saldo inicial da própria
                conta (BANCO.Conta). Informado pela administradora (saldo que a
                contabilidade tem no dia) ou vindo da migração.
                ORIGEM: INFORMADO ou MIGRACAO.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Livro_Abertura]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Livro_Abertura]
    (
        ID_LIVRO_ABERTURA  INT            IDENTITY(1,1) NOT NULL,
        ID_EMPRESA         INT            NOT NULL,
        ID_CONTA           INT            NULL,
        DT_ABERTURA        DATE           NOT NULL,
        VALOR              DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Livro_Abertura_VALOR      DEFAULT (0),
        ORIGEM             VARCHAR(10)    NOT NULL CONSTRAINT DF_Livro_Abertura_ORIGEM     DEFAULT ('INFORMADO'),
        OBSERVACAO         NVARCHAR(400)  NOT NULL CONSTRAINT DF_Livro_Abertura_OBSERVACAO DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Livro_Abertura_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Livro_Abertura_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Livro_Abertura         PRIMARY KEY CLUSTERED (ID_LIVRO_ABERTURA),
        CONSTRAINT FK_Livro_Abertura_Empresa FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Livro_Abertura_Conta   FOREIGN KEY (ID_CONTA)   REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Livro_Abertura_ORIGEM  CHECK (ORIGEM IN ('INFORMADO', 'MIGRACAO'))
    );
    CREATE UNIQUE INDEX UQ_Livro_Abertura_EMPRESA ON [FIN].[Livro_Abertura] (ID_EMPRESA) WHERE ID_CONTA IS NULL;
    CREATE UNIQUE INDEX UQ_Livro_Abertura_CONTA   ON [FIN].[Livro_Abertura] (ID_EMPRESA, ID_CONTA) WHERE ID_CONTA IS NOT NULL;
END;
GO
