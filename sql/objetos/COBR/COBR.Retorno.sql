/*******************************************************************************
  Objeto      : [COBR].[Retorno]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Arquivo de retorno do CNAB 240 já confirmado (B4a; gravado a partir do B4b). Um por
                convênio, ambiente e NUMERO (a sequência que o Sicredi dá aos arquivos dele): é o que
                impede processar o mesmo arquivo duas vezes e mostra se falta algum no meio.
                VALOR_PAGO = soma do que o arquivo traz como pago, baixado aqui ou não.
                ARQUIVO = nome como a pessoa escolheu (só informa). O texto fica em
                COBR.Retorno_Arquivo e os títulos em COBR.Retorno_Item.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Retorno]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Retorno]
    (
        ID_RETORNO         BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONVENIO        INT            NOT NULL,
        HOMOLOGACAO        BIT            NOT NULL CONSTRAINT DF_Retorno_HOMOLOGACAO DEFAULT (0),
        NUMERO             INT            NOT NULL,
        ARQUIVO            NVARCHAR(260)  NOT NULL CONSTRAINT DF_Retorno_ARQUIVO     DEFAULT (N''),
        DT_GERACAO         DATETIME2(0)   NOT NULL,
        QTD_TITULOS        INT            NOT NULL CONSTRAINT DF_Retorno_QTD_TITULOS DEFAULT (0),
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Retorno_VALOR_PAGO  DEFAULT (0),
        HASH_SHA256        CHAR(64)       NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Retorno_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Retorno          PRIMARY KEY CLUSTERED (ID_RETORNO),
        CONSTRAINT UQ_Retorno_NUMERO   UNIQUE (ID_CONVENIO, HOMOLOGACAO, NUMERO),
        CONSTRAINT UQ_Retorno_HASH     UNIQUE (HASH_SHA256),
        CONSTRAINT FK_Retorno_Convenio FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT CK_Retorno_NUMERO   CHECK (NUMERO BETWEEN 1 AND 999999)
    );
END;
GO
