/*******************************************************************************
  Objeto      : [FIN].[Renegociacao], [FIN].[Renegociacao_Origem] e [FIN].[Renegociacao_Parcela]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Renegociação de parcelas a receber, com juros (P40, desenho
                aprovado pelo Celso em 24/12/2026).
                Renegociacao: um acordo. As parcelas novas ficam num lançamento
                próprio (ID_LANCAMENTO, origem ACORDO). DT_CALCULO: até quando
                contam multa e juros. VALOR_SALDO: o que estava em aberto nas
                parcelas antigas, já com os encargos de uma renegociação
                anterior ainda não pagos (ENCARGOS_ANTERIORES).
                Renegociacao_Origem: cada parcela antiga, encerrada por uma
                baixa só de abatimento, sem dinheiro (ID_BAIXA).
                Renegociacao_Parcela: cada parcela nova. PRINCIPAL é o de quando
                nasceu (o reajuste muda o valor da parcela, não este). ENCARGOS
                é fixo: nunca é reajustado, e é o que as Receitas recebidas
                mostram como juros (fn_FIN_Baixa_Encargo_Acordo).
                SITUACAO: ATIVA ou DESFEITA.
  Changelog:
    v1.0 (24/12/2026) - Criação (P40a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Renegociacao]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Renegociacao]
    (
        ID_RENEGOCIACAO      INT            IDENTITY(1,1) NOT NULL,
        ID_LANCAMENTO        BIGINT         NOT NULL,
        DT_RENEGOCIACAO      DATE           NOT NULL,
        DT_CALCULO           DATE           NOT NULL,
        VALOR_SALDO          DECIMAL(18,2)  NOT NULL,
        ENCARGOS_ANTERIORES  DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_ENC_ANT DEFAULT (0),
        MULTA                DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_MULTA DEFAULT (0),
        JUROS                DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_JUROS DEFAULT (0),
        MULTA_CALCULADA      DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_MULTA_CALC DEFAULT (0),
        JUROS_CALCULADOS     DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Renegociacao_JUROS_CALC DEFAULT (0),
        VALOR_TOTAL          DECIMAL(18,2)  NOT NULL,
        QTD_PARCELAS         SMALLINT       NOT NULL,
        MOTIVO               NVARCHAR(400)  NOT NULL CONSTRAINT DF_Renegociacao_MOTIVO DEFAULT (N''),
        SITUACAO             VARCHAR(10)    NOT NULL CONSTRAINT DF_Renegociacao_SITUACAO DEFAULT ('ATIVA'),
        DT_DESFEITA          DATETIME2(0)   NULL,
        USUARIO_DESFEITA     NVARCHAR(100)  NULL,
        MOTIVO_DESFEITA      NVARCHAR(400)  NOT NULL CONSTRAINT DF_Renegociacao_MOTIVO_DESF DEFAULT (N''),
        ID_LOTE              BIGINT         NULL,
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Renegociacao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Renegociacao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO         DATETIME2(0)   NULL,
        USUARIO_ALTERACAO    NVARCHAR(100)  NULL,
        CONSTRAINT PK_Renegociacao            PRIMARY KEY CLUSTERED (ID_RENEGOCIACAO),
        CONSTRAINT UQ_Renegociacao_LANCAMENTO UNIQUE (ID_LANCAMENTO),
        CONSTRAINT FK_Renegociacao_Lancamento FOREIGN KEY (ID_LANCAMENTO) REFERENCES [FIN].[Lancamento] (ID_LANCAMENTO),
        CONSTRAINT FK_Renegociacao_Lote       FOREIGN KEY (ID_LOTE)       REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Renegociacao_VALORES    CHECK (VALOR_SALDO > 0 AND ENCARGOS_ANTERIORES >= 0 AND MULTA >= 0 AND JUROS >= 0 AND VALOR_TOTAL = VALOR_SALDO + MULTA + JUROS),
        CONSTRAINT CK_Renegociacao_QTD        CHECK (QTD_PARCELAS >= 1),
        CONSTRAINT CK_Renegociacao_SITUACAO   CHECK (SITUACAO IN ('ATIVA', 'DESFEITA'))
    );
END;
GO

IF OBJECT_ID(N'[FIN].[Renegociacao_Origem]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Renegociacao_Origem]
    (
        ID_RENEGOCIACAO_ORIGEM INT           IDENTITY(1,1) NOT NULL,
        ID_RENEGOCIACAO        INT           NOT NULL,
        ID_PARCELA             BIGINT        NOT NULL,
        ID_BAIXA               BIGINT        NOT NULL,
        SALDO                  DECIMAL(18,2) NOT NULL,
        MULTA_CALCULADA        DECIMAL(18,2) NOT NULL CONSTRAINT DF_Renegociacao_Origem_MULTA DEFAULT (0),
        JUROS_CALCULADOS       DECIMAL(18,2) NOT NULL CONSTRAINT DF_Renegociacao_Origem_JUROS DEFAULT (0),
        DIAS_ATRASO            INT           NOT NULL CONSTRAINT DF_Renegociacao_Origem_DIAS DEFAULT (0),
        CONSTRAINT PK_Renegociacao_Origem              PRIMARY KEY CLUSTERED (ID_RENEGOCIACAO_ORIGEM),
        CONSTRAINT UQ_Renegociacao_Origem_BAIXA        UNIQUE (ID_BAIXA),
        CONSTRAINT FK_Renegociacao_Origem_Renegociacao FOREIGN KEY (ID_RENEGOCIACAO) REFERENCES [FIN].[Renegociacao] (ID_RENEGOCIACAO),
        CONSTRAINT FK_Renegociacao_Origem_Parcela      FOREIGN KEY (ID_PARCELA)      REFERENCES [FIN].[Parcela] (ID_PARCELA),
        CONSTRAINT FK_Renegociacao_Origem_Baixa        FOREIGN KEY (ID_BAIXA)        REFERENCES [FIN].[Baixa] (ID_BAIXA),
        CONSTRAINT CK_Renegociacao_Origem_SALDO        CHECK (SALDO > 0)
    );
    CREATE INDEX IX_Renegociacao_Origem_RENEGOCIACAO ON [FIN].[Renegociacao_Origem] (ID_RENEGOCIACAO);
    CREATE INDEX IX_Renegociacao_Origem_PARCELA      ON [FIN].[Renegociacao_Origem] (ID_PARCELA);
END;
GO

IF OBJECT_ID(N'[FIN].[Renegociacao_Parcela]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Renegociacao_Parcela]
    (
        ID_PARCELA       BIGINT        NOT NULL,
        ID_RENEGOCIACAO  INT           NOT NULL,
        PRINCIPAL        DECIMAL(18,2) NOT NULL,
        ENCARGOS         DECIMAL(18,2) NOT NULL CONSTRAINT DF_Renegociacao_Parcela_ENCARGOS DEFAULT (0),
        CONSTRAINT PK_Renegociacao_Parcela              PRIMARY KEY CLUSTERED (ID_PARCELA),
        CONSTRAINT FK_Renegociacao_Parcela_Parcela      FOREIGN KEY (ID_PARCELA)      REFERENCES [FIN].[Parcela] (ID_PARCELA),
        CONSTRAINT FK_Renegociacao_Parcela_Renegociacao FOREIGN KEY (ID_RENEGOCIACAO) REFERENCES [FIN].[Renegociacao] (ID_RENEGOCIACAO),
        CONSTRAINT CK_Renegociacao_Parcela_VALORES      CHECK (PRINCIPAL > 0 AND ENCARGOS >= 0)
    );
    CREATE INDEX IX_Renegociacao_Parcela_RENEGOCIACAO ON [FIN].[Renegociacao_Parcela] (ID_RENEGOCIACAO);
END;
GO
