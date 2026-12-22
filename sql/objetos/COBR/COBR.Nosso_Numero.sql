/*******************************************************************************
  Objeto      : [COBR].[Nosso_Numero]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Último sequencial do nosso número por convênio, ano e byte de geração
                (boleto Sicredi, B1a). Formato AA/BXXXXX-D: o sequencial vai de 1 a
                99999 e recomeça a cada ano. Só anda para a frente: número cancelado
                não volta. Leitura e incremento atômicos (regra 23).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Nosso_Numero]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Nosso_Numero]
    (
        ID_NOSSO_NUMERO      INT            IDENTITY(1,1) NOT NULL,
        ID_CONVENIO          INT            NOT NULL,
        ANO                  SMALLINT       NOT NULL,
        BYTE_GERACAO         TINYINT        NOT NULL,
        ULTIMO_NUMERO        INT            NOT NULL CONSTRAINT DF_Nosso_Numero_ULTIMO DEFAULT (0),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Nosso_Numero_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Nosso_Numero_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Nosso_Numero          PRIMARY KEY CLUSTERED (ID_NOSSO_NUMERO),
        CONSTRAINT UQ_Nosso_Numero_CONVENIO UNIQUE (ID_CONVENIO, ANO, BYTE_GERACAO),
        CONSTRAINT FK_Nosso_Numero_Convenio FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT CK_Nosso_Numero_BYTE     CHECK (BYTE_GERACAO BETWEEN 2 AND 9),
        CONSTRAINT CK_Nosso_Numero_ULTIMO   CHECK (ULTIMO_NUMERO BETWEEN 0 AND 99999)
    );
END;
GO
