/*******************************************************************************
  Objeto      : [COBR].[Remessa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Arquivo de remessa do CNAB 240 (B3a): um por convênio e por ambiente (homologação
                nunca vai junto com produção).
                SITUACAO: GERADA (falta enviar ao banco), ENVIADA (a pessoa confirmou o envio
                pelo Sicredi Internet), DESFEITA (só a última, antes de enviar; o NUMERO volta
                para a sequência). ARQUIVO = nome no padrão do banco, CCCCCMDD.XXX; a extensão
                não se repete no dia nem depois de desfazer, para ninguém enviar o arquivo errado.
                O texto do arquivo fica em COBR.Remessa_Arquivo e os boletos em COBR.Remessa_Item.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Remessa]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Remessa]
    (
        ID_REMESSA         BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONVENIO        INT            NOT NULL,
        HOMOLOGACAO        BIT            NOT NULL CONSTRAINT DF_Remessa_HOMOLOGACAO     DEFAULT (0),
        NUMERO             INT            NOT NULL,
        SITUACAO           VARCHAR(12)    NOT NULL CONSTRAINT DF_Remessa_SITUACAO        DEFAULT ('GERADA'),
        MOTIVO_SITUACAO    NVARCHAR(400)  NOT NULL CONSTRAINT DF_Remessa_MOTIVO_SITUACAO DEFAULT (N''),
        BENEFICIARIO       CHAR(5)        NOT NULL,
        DT_ARQUIVO         DATE           NOT NULL,
        SEQUENCIA_DIA      SMALLINT       NOT NULL,
        ARQUIVO            VARCHAR(12)    NOT NULL,
        QTD_ENTRADAS       INT            NOT NULL CONSTRAINT DF_Remessa_QTD_ENTRADAS    DEFAULT (0),
        QTD_BAIXAS         INT            NOT NULL CONSTRAINT DF_Remessa_QTD_BAIXAS      DEFAULT (0),
        VALOR_ENTRADAS     DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Remessa_VALOR_ENTRADAS  DEFAULT (0),
        DT_ENVIO           DATETIME2(0)   NULL,
        USUARIO_ENVIO      NVARCHAR(100)  NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Remessa_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Remessa_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Remessa            PRIMARY KEY CLUSTERED (ID_REMESSA),
        CONSTRAINT UQ_Remessa_ARQUIVO    UNIQUE (BENEFICIARIO, DT_ARQUIVO, SEQUENCIA_DIA),
        CONSTRAINT FK_Remessa_Convenio   FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT CK_Remessa_SITUACAO   CHECK (SITUACAO IN ('GERADA', 'ENVIADA', 'DESFEITA')),
        CONSTRAINT CK_Remessa_NUMERO     CHECK (NUMERO BETWEEN 1 AND 999999),
        CONSTRAINT CK_Remessa_SEQUENCIA  CHECK (SEQUENCIA_DIA BETWEEN 1 AND 999),
        CONSTRAINT CK_Remessa_QTD        CHECK (QTD_ENTRADAS >= 0 AND QTD_BAIXAS >= 0 AND QTD_ENTRADAS + QTD_BAIXAS > 0),
        CONSTRAINT CK_Remessa_ENVIO      CHECK (SITUACAO <> 'ENVIADA' OR (DT_ENVIO IS NOT NULL AND USUARIO_ENVIO IS NOT NULL))
    );
    CREATE UNIQUE INDEX UX_Remessa_NUMERO ON [COBR].[Remessa] (ID_CONVENIO, HOMOLOGACAO, NUMERO) WHERE SITUACAO IN ('GERADA', 'ENVIADA');
    CREATE INDEX IX_Remessa_SITUACAO ON [COBR].[Remessa] (SITUACAO, ID_CONVENIO);
END;
GO
