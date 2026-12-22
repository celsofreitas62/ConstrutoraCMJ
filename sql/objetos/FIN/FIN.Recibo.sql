/*******************************************************************************
  Objeto      : [FIN].[Recibo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Recibo de recebimento entregue ao cliente (P29). Guarda uma cópia
                dos dados do dia da emissão (empresa, cliente, valores, textos):
                a 2ª via sai igual à 1ª mesmo que o cadastro mude depois.
                VALOR = o que entrou de verdade nas baixas (soma dos itens).
                QTD_EMISSOES: 1 = original; de 2 em diante sai "2ª via".
                Estorno de uma das baixas cancela o recibo inteiro (gatilho
                tg_FIN_Baixa_Recibo). Nada é apagado e o número não volta.
  Changelog:
    v1.0 (22/12/2026) - Criação (P29a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Recibo]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Recibo]
    (
        ID_RECIBO            BIGINT         IDENTITY(1,1) NOT NULL,
        ID_EMPRESA           INT            NOT NULL,
        ANO                  SMALLINT       NOT NULL,
        NUMERO               INT            NOT NULL,
        ID_PESSOA            INT            NOT NULL,
        DT_EMISSAO           DATE           NOT NULL,
        DT_PAGAMENTO         DATE           NOT NULL,
        FORMA                VARCHAR(12)    NOT NULL,
        VALOR                DECIMAL(18,2)  NOT NULL,
        VALOR_EXTENSO        NVARCHAR(600)  NOT NULL,
        EMPRESA_NOME         NVARCHAR(150)  NOT NULL,
        EMPRESA_CNPJ         VARCHAR(14)    NOT NULL CONSTRAINT DF_Recibo_EMPRESA_CNPJ       DEFAULT (''),
        EMPRESA_ENDERECO     NVARCHAR(400)  NOT NULL CONSTRAINT DF_Recibo_EMPRESA_ENDERECO   DEFAULT (N''),
        CIDADE               NVARCHAR(70)   NOT NULL CONSTRAINT DF_Recibo_CIDADE             DEFAULT (N''),
        PESSOA_NOME          NVARCHAR(150)  NOT NULL,
        PESSOA_CPF_CNPJ      VARCHAR(14)    NOT NULL CONSTRAINT DF_Recibo_PESSOA_CPF_CNPJ    DEFAULT (''),
        RESSALVA             NVARCHAR(1000) NOT NULL CONSTRAINT DF_Recibo_RESSALVA           DEFAULT (N''),
        ASSINANTE            NVARCHAR(150)  NOT NULL CONSTRAINT DF_Recibo_ASSINANTE          DEFAULT (N''),
        SITUACAO             VARCHAR(10)    NOT NULL CONSTRAINT DF_Recibo_SITUACAO           DEFAULT ('EMITIDO'),
        QTD_EMISSOES         INT            NOT NULL CONSTRAINT DF_Recibo_QTD_EMISSOES       DEFAULT (1),
        DT_ULTIMA_EMISSAO    DATETIME2(0)   NOT NULL CONSTRAINT DF_Recibo_DT_ULTIMA_EMISSAO  DEFAULT (SYSDATETIME()),
        DT_CANCELAMENTO      DATETIME2(0)   NULL,
        USUARIO_CANCELAMENTO NVARCHAR(100)  NULL,
        MOTIVO_CANCELAMENTO  NVARCHAR(400)  NOT NULL CONSTRAINT DF_Recibo_MOTIVO_CANCELAMENTO DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Recibo_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Recibo_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Recibo          PRIMARY KEY CLUSTERED (ID_RECIBO),
        CONSTRAINT UQ_Recibo_NUMERO   UNIQUE (ID_EMPRESA, ANO, NUMERO),
        CONSTRAINT FK_Recibo_Empresa  FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Recibo_Pessoa   FOREIGN KEY (ID_PESSOA)  REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT CK_Recibo_SITUACAO CHECK (SITUACAO IN ('EMITIDO', 'CANCELADO')),
        CONSTRAINT CK_Recibo_VALOR    CHECK (VALOR > 0),
        CONSTRAINT CK_Recibo_NUMERO   CHECK (NUMERO > 0)
    );
    CREATE INDEX IX_Recibo_PESSOA ON [FIN].[Recibo] (ID_PESSOA, DT_EMISSAO);
END;
GO
