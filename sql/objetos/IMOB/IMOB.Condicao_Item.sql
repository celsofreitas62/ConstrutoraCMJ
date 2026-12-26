/*******************************************************************************
  Objeto      : [IMOB].[Condicao_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Partes da condição de pagamento, na ordem em que aparecem. PERCENTUAL é o da parte
                inteira (24 mensais somando 30% = 30), e as partes somam 100.
                PRIMEIRO_MES: meses entre a assinatura e a primeira parcela da parte (0 = no ato).

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Condicao_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Condicao_Item]
    (
        ID_CONDICAO_ITEM        INT             IDENTITY(1,1) NOT NULL,
        ID_CONDICAO             INT             NOT NULL,
        ORDEM                   SMALLINT        NOT NULL,
        TIPO                    VARCHAR(15)     NOT NULL,
        QTD_PARCELAS            SMALLINT        NOT NULL,
        PERCENTUAL              DECIMAL(9,4)    NOT NULL,
        PRIMEIRO_MES            SMALLINT        NOT NULL CONSTRAINT DF_Condicao_Item_PRIMEIRO_MES DEFAULT (0),
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Condicao_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Condicao_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        CONSTRAINT PK_Condicao_Item          PRIMARY KEY CLUSTERED (ID_CONDICAO_ITEM),
        CONSTRAINT UQ_Condicao_Item_ORDEM    UNIQUE (ID_CONDICAO, ORDEM),
        CONSTRAINT FK_Condicao_Item_Condicao FOREIGN KEY (ID_CONDICAO) REFERENCES [IMOB].[Condicao] (ID_CONDICAO),
        CONSTRAINT CK_Condicao_Item_TIPO     CHECK (TIPO IN ('AVISTA', 'RESERVA', 'ENTRADA', 'APORTE', 'MENSAL', 'SEMESTRAL', 'ANUAL', 'CHAVES', 'FINANCIAMENTO')),
        CONSTRAINT CK_Condicao_Item_NUMEROS  CHECK (QTD_PARCELAS BETWEEN 1 AND 480 AND PERCENTUAL > 0 AND PERCENTUAL <= 100 AND PRIMEIRO_MES BETWEEN 0 AND 600)
    );
END;
GO
