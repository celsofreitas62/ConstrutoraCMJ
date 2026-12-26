/*******************************************************************************
  Objeto      : [IMOB].[Tabela_Preco_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Preço de cada unidade numa tabela de preços. PRECO_ANTERIOR: o da tabela em vigor
                quando esta nasceu; vazio = a unidade não tinha preço.
                ORIGEM_PRECO: REAJUSTE, MANTIDO (igual ao anterior) ou DIGITADO.
                Só muda enquanto a tabela é rascunho (tg_IMOB_Tabela_Preco_Item_Trava).

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Tabela_Preco_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Tabela_Preco_Item]
    (
        ID_TABELA_PRECO_ITEM    INT             IDENTITY(1,1) NOT NULL,
        ID_TABELA_PRECO         INT             NOT NULL,
        ID_UNIDADE              INT             NOT NULL,
        PRECO                   DECIMAL(18,2)   NOT NULL,
        PRECO_ANTERIOR          DECIMAL(18,2)   NULL,
        ORIGEM_PRECO            VARCHAR(10)     NOT NULL,
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Tabela_Preco_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Tabela_Preco_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        CONSTRAINT PK_Tabela_Preco_Item         PRIMARY KEY CLUSTERED (ID_TABELA_PRECO_ITEM),
        CONSTRAINT UQ_Tabela_Preco_Item_UNIDADE UNIQUE (ID_TABELA_PRECO, ID_UNIDADE),
        CONSTRAINT FK_Tabela_Preco_Item_Tabela  FOREIGN KEY (ID_TABELA_PRECO) REFERENCES [IMOB].[Tabela_Preco] (ID_TABELA_PRECO),
        CONSTRAINT FK_Tabela_Preco_Item_Unidade FOREIGN KEY (ID_UNIDADE)      REFERENCES [IMOB].[Unidade] (ID_UNIDADE),
        CONSTRAINT CK_Tabela_Preco_Item_PRECO   CHECK (PRECO > 0),
        CONSTRAINT CK_Tabela_Preco_Item_ORIGEM  CHECK (ORIGEM_PRECO IN ('REAJUSTE', 'MANTIDO', 'DIGITADO'))
    );
    CREATE NONCLUSTERED INDEX IX_Tabela_Preco_Item_UNIDADE ON [IMOB].[Tabela_Preco_Item] (ID_UNIDADE, ID_TABELA_PRECO);
END;
GO
