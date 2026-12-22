/*******************************************************************************
  Objeto      : [FIN].[Recibo_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Parcelas de cada recibo (P29), uma linha por baixa, com a cópia do
                que foi impresso. ID_BAIXA sem FK de propósito: a baixa de um
                título devolvido do arquivo morto pode ser desfeita (apagada) e o
                recibo, já cancelado pelo gatilho, continua como histórico.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Recibo_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Recibo_Item]
    (
        ID_RECIBO_ITEM  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_RECIBO       BIGINT         NOT NULL,
        ORDEM           INT            NOT NULL,
        ID_BAIXA        BIGINT         NOT NULL,
        PARCELA         SMALLINT       NOT NULL,
        QTD_PARCELAS    SMALLINT       NOT NULL,
        DT_VENCIMENTO   DATE           NOT NULL,
        DOCUMENTO       NVARCHAR(40)   NOT NULL CONSTRAINT DF_Recibo_Item_DOCUMENTO  DEFAULT (N''),
        REFERENTE       NVARCHAR(200)  NOT NULL CONSTRAINT DF_Recibo_Item_REFERENTE  DEFAULT (N''),
        PRINCIPAL       DECIMAL(18,2)  NOT NULL,
        ACRESCIMO       DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Recibo_Item_ACRESCIMO  DEFAULT (0),
        DESCONTO        DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Recibo_Item_DESCONTO   DEFAULT (0),
        RETENCAO        DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Recibo_Item_RETENCAO   DEFAULT (0),
        RECEBIDO        DECIMAL(18,2)  NOT NULL,
        PARCIAL         BIT            NOT NULL CONSTRAINT DF_Recibo_Item_PARCIAL    DEFAULT (0),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Recibo_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Recibo_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Recibo_Item         PRIMARY KEY CLUSTERED (ID_RECIBO_ITEM),
        CONSTRAINT UQ_Recibo_Item_BAIXA   UNIQUE (ID_RECIBO, ID_BAIXA),
        CONSTRAINT FK_Recibo_Item_Recibo  FOREIGN KEY (ID_RECIBO) REFERENCES [FIN].[Recibo] (ID_RECIBO)
    );
    CREATE INDEX IX_Recibo_Item_BAIXA ON [FIN].[Recibo_Item] (ID_BAIXA);
END;
GO
