/*******************************************************************************
  Objeto      : [FIN].[Recibo_Numeracao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Último número de recibo usado por empresa e ano (P29, decisão do
                Celso em 22/12/2026: uma sequência por empresa, que recomeça a
                cada ano). Só a FIN_Recibo_Emitir grava aqui, com leitura e soma
                num comando só (regra 23). Número cancelado não é reaproveitado.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Recibo_Numeracao]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Recibo_Numeracao]
    (
        ID_RECIBO_NUMERACAO  INT       IDENTITY(1,1) NOT NULL,
        ID_EMPRESA           INT       NOT NULL,
        ANO                  SMALLINT  NOT NULL,
        ULTIMO_NUMERO        INT       NOT NULL CONSTRAINT DF_Recibo_Numeracao_ULTIMO_NUMERO DEFAULT (0),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Recibo_Numeracao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Recibo_Numeracao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Recibo_Numeracao          PRIMARY KEY CLUSTERED (ID_RECIBO_NUMERACAO),
        CONSTRAINT UQ_Recibo_Numeracao_EMPRESA  UNIQUE (ID_EMPRESA, ANO),
        CONSTRAINT FK_Recibo_Numeracao_Empresa  FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT CK_Recibo_Numeracao_NUMERO   CHECK (ULTIMO_NUMERO >= 0)
    );
END;
GO
