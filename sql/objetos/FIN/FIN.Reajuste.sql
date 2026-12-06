/*******************************************************************************
  Objeto      : [FIN].[Reajuste] e [FIN].[Reajuste_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Histórico dos reajustes das parcelas de venda (P33a2, pedido da
                Renata de 06/12/2026). Um reajuste = um índice num mês (ex.:
                INCC-M de nov/26) aplicado às parcelas em aberto que vencem a
                partir de VENCIMENTO_DE (e às vencidas, com o parâmetro
                FIN_REAJUSTE_VENCIDAS = S), de uma empresa ou de todas. Cada
                parcela mudada vira um item com o valor antes e depois, o fator e
                o que a FIN.Parcela_Reajuste tinha antes (para desfazer).
                SITUACAO: APLICADO ou DESFEITO (com motivo, quem e quando).
                ID_LOTE: o lote do reajuste (a auditoria das parcelas e dos
                lançamentos fica ligada a ele).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Reajuste]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Reajuste]
    (
        ID_REAJUSTE        INT            IDENTITY(1,1) NOT NULL,
        ID_INDICE          INT            NOT NULL,
        MES_INDICE         DATE           NOT NULL,
        NUMERO_INDICE      DECIMAL(18,6)  NOT NULL,
        VENCIMENTO_DE      DATE           NOT NULL,
        INCLUI_VENCIDAS    BIT            NOT NULL CONSTRAINT DF_Reajuste_VENCIDAS DEFAULT (0),
        ID_EMPRESA         INT            NULL,
        SITUACAO           VARCHAR(10)    NOT NULL CONSTRAINT DF_Reajuste_SITUACAO DEFAULT ('APLICADO'),
        QTD_PARCELAS       INT            NOT NULL CONSTRAINT DF_Reajuste_QTD      DEFAULT (0),
        VALOR_ANTES        DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Reajuste_ANTES    DEFAULT (0),
        VALOR_DEPOIS       DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Reajuste_DEPOIS   DEFAULT (0),
        ID_LOTE            BIGINT         NULL,
        MOTIVO_DESFEITO    NVARCHAR(400)  NOT NULL CONSTRAINT DF_Reajuste_MOTIVO   DEFAULT (N''),
        DT_DESFEITO        DATETIME2(0)   NULL,
        USUARIO_DESFEITO   NVARCHAR(100)  NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Reajuste_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Reajuste_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Reajuste          PRIMARY KEY CLUSTERED (ID_REAJUSTE),
        CONSTRAINT FK_Reajuste_Indice   FOREIGN KEY (ID_INDICE)  REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT FK_Reajuste_Empresa  FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Reajuste_Lote     FOREIGN KEY (ID_LOTE)    REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Reajuste_MES      CHECK (DAY(MES_INDICE) = 1),
        CONSTRAINT CK_Reajuste_SITUACAO CHECK (SITUACAO IN ('APLICADO', 'DESFEITO'))
    );
    CREATE NONCLUSTERED INDEX IX_Reajuste_INDICE ON [FIN].[Reajuste] (ID_INDICE, MES_INDICE, SITUACAO);
END;
GO

IF OBJECT_ID(N'[FIN].[Reajuste_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Reajuste_Item]
    (
        ID_REAJUSTE_ITEM     BIGINT         IDENTITY(1,1) NOT NULL,
        ID_REAJUSTE          INT            NOT NULL,
        ID_PARCELA           BIGINT         NOT NULL,
        ID_LANCAMENTO        BIGINT         NOT NULL,
        NUMERO_INDICE_BASE   DECIMAL(18,6)  NOT NULL,
        FATOR                DECIMAL(18,8)  NOT NULL,
        VALOR_ANTES          DECIMAL(18,2)  NOT NULL,
        VALOR_DEPOIS         DECIMAL(18,2)  NOT NULL,
        ULTIMO_MES_ANTES     DATE           NULL,
        ULTIMO_FATOR_ANTES   DECIMAL(18,8)  NULL,
        DT_ULTIMO_ANTES      DATETIME2(0)   NULL,
        CONSTRAINT PK_Reajuste_Item          PRIMARY KEY CLUSTERED (ID_REAJUSTE_ITEM),
        CONSTRAINT FK_Reajuste_Item_Reajuste FOREIGN KEY (ID_REAJUSTE) REFERENCES [FIN].[Reajuste] (ID_REAJUSTE),
        CONSTRAINT FK_Reajuste_Item_Parcela  FOREIGN KEY (ID_PARCELA)  REFERENCES [FIN].[Parcela] (ID_PARCELA),
        CONSTRAINT UQ_Reajuste_Item          UNIQUE (ID_REAJUSTE, ID_PARCELA)
    );
    CREATE NONCLUSTERED INDEX IX_Reajuste_Item_PARCELA ON [FIN].[Reajuste_Item] (ID_PARCELA, ID_REAJUSTE);
END;
GO
