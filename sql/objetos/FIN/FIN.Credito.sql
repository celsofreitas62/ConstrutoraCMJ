/*******************************************************************************
  Objeto      : [FIN].[Credito] e [FIN].[Credito_Uso]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Crédito do cliente (P09, desenho aprovado pelo Celso em 24/12/2026):
                a sobra de um recebimento maior que a parcela.
                Credito: nasce na FIN_Baixa_Gravar. O dinheiro fica num
                lançamento próprio (ID_LANCAMENTO, origem CREDITO), já baixado
                (ID_BAIXA) no mesmo movimento da conta do recebimento
                (ID_BAIXA_ORIGEM): livro caixa, receitas, extrato e conciliação
                leem sem regra nova. Cliente e empresa são os desse lançamento.
                SITUACAO: ATIVO ou ESTORNADO (o recebimento foi estornado).
                Credito_Uso: cada uso numa parcela, por uma baixa só de
                abatimento, sem dinheiro (ID_BAIXA). Estornar essa baixa
                desfaz o uso (DESFEITO) e o valor volta para o crédito.
                Saldo = VALOR - usos ATIVOS (vw_FIN_Credito).
  Changelog:
    v1.0 (24/12/2026) - Criação (P09a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Credito]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Credito]
    (
        ID_CREDITO         INT            IDENTITY(1,1) NOT NULL,
        ID_LANCAMENTO      BIGINT         NOT NULL,
        ID_BAIXA           BIGINT         NOT NULL,
        ID_BAIXA_ORIGEM    BIGINT         NOT NULL,
        DT_CREDITO         DATE           NOT NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        SITUACAO           VARCHAR(10)    NOT NULL CONSTRAINT DF_Credito_SITUACAO DEFAULT ('ATIVO'),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Credito_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Credito_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Credito              PRIMARY KEY CLUSTERED (ID_CREDITO),
        CONSTRAINT UQ_Credito_LANCAMENTO   UNIQUE (ID_LANCAMENTO),
        CONSTRAINT UQ_Credito_BAIXA        UNIQUE (ID_BAIXA),
        CONSTRAINT UQ_Credito_BAIXA_ORIGEM UNIQUE (ID_BAIXA_ORIGEM),
        CONSTRAINT FK_Credito_Lancamento   FOREIGN KEY (ID_LANCAMENTO)   REFERENCES [FIN].[Lancamento] (ID_LANCAMENTO),
        CONSTRAINT FK_Credito_Baixa        FOREIGN KEY (ID_BAIXA)        REFERENCES [FIN].[Baixa] (ID_BAIXA),
        CONSTRAINT FK_Credito_Baixa_Origem FOREIGN KEY (ID_BAIXA_ORIGEM) REFERENCES [FIN].[Baixa] (ID_BAIXA),
        CONSTRAINT CK_Credito_VALOR        CHECK (VALOR > 0),
        CONSTRAINT CK_Credito_SITUACAO     CHECK (SITUACAO IN ('ATIVO', 'ESTORNADO'))
    );
END;
GO

IF OBJECT_ID(N'[FIN].[Credito_Uso]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Credito_Uso]
    (
        ID_CREDITO_USO     INT            IDENTITY(1,1) NOT NULL,
        ID_CREDITO         INT            NOT NULL,
        ID_PARCELA         BIGINT         NOT NULL,
        ID_BAIXA           BIGINT         NOT NULL,
        DT_USO             DATE           NOT NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        SITUACAO           VARCHAR(10)    NOT NULL CONSTRAINT DF_Credito_Uso_SITUACAO DEFAULT ('ATIVO'),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Credito_Uso_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Credito_Uso_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Credito_Uso          PRIMARY KEY CLUSTERED (ID_CREDITO_USO),
        CONSTRAINT UQ_Credito_Uso_BAIXA    UNIQUE (ID_BAIXA),
        CONSTRAINT FK_Credito_Uso_Credito  FOREIGN KEY (ID_CREDITO) REFERENCES [FIN].[Credito] (ID_CREDITO),
        CONSTRAINT FK_Credito_Uso_Parcela  FOREIGN KEY (ID_PARCELA) REFERENCES [FIN].[Parcela] (ID_PARCELA),
        CONSTRAINT FK_Credito_Uso_Baixa    FOREIGN KEY (ID_BAIXA)   REFERENCES [FIN].[Baixa] (ID_BAIXA),
        CONSTRAINT CK_Credito_Uso_VALOR    CHECK (VALOR > 0),
        CONSTRAINT CK_Credito_Uso_SITUACAO CHECK (SITUACAO IN ('ATIVO', 'DESFEITO'))
    );
    CREATE INDEX IX_Credito_Uso_CREDITO ON [FIN].[Credito_Uso] (ID_CREDITO, SITUACAO) INCLUDE (VALOR);
    CREATE INDEX IX_Credito_Uso_PARCELA ON [FIN].[Credito_Uso] (ID_PARCELA);
END;
GO
