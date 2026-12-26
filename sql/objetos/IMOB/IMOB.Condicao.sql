/*******************************************************************************
  Objeto      : [IMOB].[Condicao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Condição de pagamento de uma tabela de preços (regra 6 do desenho I1).
                ID_UNIDADE vazio = o modelo da obra; preenchido = condição própria da unidade.
                Pertence à tabela, e não à obra: a tabela nova leva uma cópia, e a anterior guarda a
                condição que valia. Só muda enquanto a tabela é rascunho.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Condicao]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Condicao]
    (
        ID_CONDICAO             INT             IDENTITY(1,1) NOT NULL,
        ID_TABELA_PRECO         INT             NOT NULL,
        ID_UNIDADE              INT             NULL,
        OBSERVACAO              NVARCHAR(400)   NOT NULL CONSTRAINT DF_Condicao_OBSERVACAO DEFAULT (N''),
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Condicao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Condicao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        CONSTRAINT PK_Condicao         PRIMARY KEY CLUSTERED (ID_CONDICAO),
        CONSTRAINT UQ_Condicao_UNIDADE UNIQUE (ID_TABELA_PRECO, ID_UNIDADE),
        CONSTRAINT FK_Condicao_Tabela  FOREIGN KEY (ID_TABELA_PRECO) REFERENCES [IMOB].[Tabela_Preco] (ID_TABELA_PRECO),
        CONSTRAINT FK_Condicao_Unidade FOREIGN KEY (ID_UNIDADE)      REFERENCES [IMOB].[Unidade] (ID_UNIDADE)
    );
END;
GO
