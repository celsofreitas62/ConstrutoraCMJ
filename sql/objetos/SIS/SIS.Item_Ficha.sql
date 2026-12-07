/*******************************************************************************
  Objeto      : [SIS].[Item_Ficha]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 07/12/2026
  Descrição   : Fichas do sistema (P34): telas abertas a partir de uma lista
                (ex.: ficha do lançamento, aberta por Contas a pagar ou a
                receber), que não estão no menu mas têm código curto próprio,
                na mesma numeração das telas do módulo (SIS.Item.CODIGO_CURTO).
                CAMINHO     : página da ficha (relativo ao wwwroot, sem "?").
                ITENS_LISTA : códigos de SIS.Item (TELA) que abrem a ficha,
                              separados por vírgula; a ficha vale para quem
                              tem VER em pelo menos uma delas. Vazio = qualquer
                              usuário logado (ex.: Minhas preferências).
                Criada e mantida só por carga (Carga_SIS_Tela_Codigo), nunca
                por tela. Ficha que deixar de existir fica ATIVO = 0 e o código
                continua ocupado (nunca reaproveitado).

  Changelog:
    v1.0 (07/12/2026) - Criação (P34, código curto das telas).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[SIS].[Item_Ficha]', N'U') IS NULL
BEGIN
    CREATE TABLE [SIS].[Item_Ficha]
    (
        ID_ITEM_FICHA      INT            IDENTITY(1,1) NOT NULL,
        ID_MODULO          INT            NOT NULL,
        CODIGO_CURTO       VARCHAR(10)    NOT NULL,
        NOME               NVARCHAR(80)   NOT NULL,
        CAMINHO            VARCHAR(200)   NOT NULL,
        ITENS_LISTA        VARCHAR(400)   NOT NULL CONSTRAINT DF_Item_Ficha_ITENS_LISTA     DEFAULT (''),
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Item_Ficha_ATIVO           DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Item_Ficha_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Item_Ficha_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Item_Ficha              PRIMARY KEY CLUSTERED (ID_ITEM_FICHA),
        CONSTRAINT UQ_Item_Ficha_CODIGO_CURTO UNIQUE (CODIGO_CURTO),
        CONSTRAINT UQ_Item_Ficha_CAMINHO      UNIQUE (CAMINHO),
        CONSTRAINT FK_Item_Ficha_Modulo       FOREIGN KEY (ID_MODULO) REFERENCES [SIS].[Modulo] (ID_MODULO),
        CONSTRAINT CK_Item_Ficha_CODIGO_CURTO CHECK (CODIGO_CURTO LIKE '%[A-Z]-[0-9][0-9][0-9][0-9]' AND CODIGO_CURTO NOT LIKE '%[^A-Z0-9-]%'),
        CONSTRAINT CK_Item_Ficha_CAMINHO      CHECK (CAMINHO <> '' AND CAMINHO NOT LIKE '%?%'),
        CONSTRAINT CK_Item_Ficha_ITENS_LISTA  CHECK (ITENS_LISTA NOT LIKE '%[^A-Z0-9_,]%')
    );
END;
GO
