/*******************************************************************************
  Objeto      : [COBR].[Remessa_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Boletos de cada remessa (B3a). MOVIMENTO do CNAB 240: 01 = entrada (registrar o
                boleto), 02 = pedido de baixa.
                ATIVO = 1: o pedido está valendo; só pode haver um por boleto e movimento, e é
                isso que impede mandar duas vezes. Vira 0 quando a remessa é desfeita (B3c) ou
                quando o banco recusa o pedido e ele pode ir de novo (B4).
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Remessa_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Remessa_Item]
    (
        ID_REMESSA_ITEM    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_REMESSA         BIGINT         NOT NULL,
        ID_BOLETO          BIGINT         NOT NULL,
        MOVIMENTO          CHAR(2)        NOT NULL,
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Remessa_Item_ATIVO DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Remessa_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Remessa_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Remessa_Item           PRIMARY KEY CLUSTERED (ID_REMESSA_ITEM),
        CONSTRAINT UQ_Remessa_Item_BOLETO    UNIQUE (ID_REMESSA, ID_BOLETO),
        CONSTRAINT FK_Remessa_Item_Remessa   FOREIGN KEY (ID_REMESSA) REFERENCES [COBR].[Remessa] (ID_REMESSA),
        CONSTRAINT FK_Remessa_Item_Boleto    FOREIGN KEY (ID_BOLETO)  REFERENCES [COBR].[Boleto] (ID_BOLETO),
        CONSTRAINT CK_Remessa_Item_MOVIMENTO CHECK (MOVIMENTO IN ('01', '02'))
    );
    CREATE UNIQUE INDEX UX_Remessa_Item_ATIVO ON [COBR].[Remessa_Item] (ID_BOLETO, MOVIMENTO) WHERE ATIVO = 1;
END;
GO
