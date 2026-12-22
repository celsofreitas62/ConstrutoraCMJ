/*******************************************************************************
  Objeto      : [COBR].[Boleto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Boleto Sicredi de uma parcela a receber (3.6, B1b). Guarda a cópia
                dos dados do dia da emissão (beneficiário, pagador, encargos): a 2ª via
                sai igual mesmo que o cadastro mude.
                SITUACAO: EMITIDO (ainda não foi ao banco), ENVIADO (na remessa ou na
                API, sem resposta), REGISTRADO (o banco aceitou), BAIXA_PEDIDA (na fila
                do pedido de baixa ou esperando o banco confirmar): esses quatro são o
                boleto ATIVO, e cada parcela só tem um. Encerrados: RECUSADO,
                LIQUIDADO, BAIXADO, CANCELADO. Nada é apagado; o número não volta.
                MOTIVO_SITUACAO: por que mudou; vai para COBR.Boleto_Historico pela
                trigger tg_COBR_Boleto_Historico.
                ID_PARCELA sem FK de propósito: parcela com boleto encerrado pode ser
                retirada do lançamento (com boleto ativo, a trava do B1c não deixa).
                SEU_NUMERO = ID_BOLETO (o Sicredi confere só 10 posições).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Boleto]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Boleto]
    (
        ID_BOLETO            BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONVENIO          INT            NOT NULL,
        ID_PARCELA           BIGINT         NOT NULL,
        ID_LANCAMENTO        BIGINT         NOT NULL,
        ID_EMPRESA           INT            NOT NULL,
        ID_PESSOA            INT            NOT NULL,
        CANAL                VARCHAR(10)    NOT NULL,
        HOMOLOGACAO          BIT            NOT NULL CONSTRAINT DF_Boleto_HOMOLOGACAO       DEFAULT (0),
        SITUACAO             VARCHAR(12)    NOT NULL CONSTRAINT DF_Boleto_SITUACAO          DEFAULT ('EMITIDO'),
        MOTIVO_SITUACAO      NVARCHAR(400)  NOT NULL CONSTRAINT DF_Boleto_MOTIVO_SITUACAO   DEFAULT (N''),
        NOSSO_NUMERO         CHAR(9)        NOT NULL,
        NOSSO_NUMERO_TEXTO   AS (CAST(LEFT(NOSSO_NUMERO, 2) + '/' + SUBSTRING(NOSSO_NUMERO, 3, 6) + '-' + RIGHT(NOSSO_NUMERO, 1) AS VARCHAR(11))) PERSISTED,
        SEU_NUMERO           AS (CONVERT(VARCHAR(10), ID_BOLETO)),
        DOCUMENTO            NVARCHAR(40)   NOT NULL CONSTRAINT DF_Boleto_DOCUMENTO         DEFAULT (N''),
        PARCELA              SMALLINT       NOT NULL,
        QTD_PARCELAS         SMALLINT       NOT NULL,
        REFERENTE            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Boleto_REFERENTE         DEFAULT (N''),
        DT_EMISSAO           DATE           NOT NULL,
        DT_VENCIMENTO        DATE           NOT NULL,
        VALOR                DECIMAL(18,2)  NOT NULL,
        MULTA_PERC           DECIMAL(9,4)   NOT NULL CONSTRAINT DF_Boleto_MULTA_PERC        DEFAULT (0),
        JUROS_MES_PERC       DECIMAL(9,4)   NOT NULL CONSTRAINT DF_Boleto_JUROS_MES_PERC    DEFAULT (0),
        ESPECIE              VARCHAR(3)     NOT NULL,
        ACEITE               BIT            NOT NULL CONSTRAINT DF_Boleto_ACEITE            DEFAULT (0),
        HIBRIDO              BIT            NOT NULL CONSTRAINT DF_Boleto_HIBRIDO           DEFAULT (1),
        INSTRUCAO            NVARCHAR(400)  NOT NULL CONSTRAINT DF_Boleto_INSTRUCAO         DEFAULT (N''),
        COOPERATIVA          CHAR(4)        NOT NULL,
        POSTO                CHAR(2)        NOT NULL,
        BENEFICIARIO         CHAR(5)        NOT NULL,
        BENEFICIARIO_NOME    NVARCHAR(150)  NOT NULL,
        BENEFICIARIO_CNPJ    VARCHAR(14)    NOT NULL,
        BENEFICIARIO_ENDERECO NVARCHAR(400) NOT NULL,
        PAGADOR_NOME         NVARCHAR(150)  NOT NULL,
        PAGADOR_CPF_CNPJ     VARCHAR(14)    NOT NULL,
        PAGADOR_ENDERECO     NVARCHAR(250)  NOT NULL,
        PAGADOR_BAIRRO       NVARCHAR(60)   NOT NULL CONSTRAINT DF_Boleto_PAGADOR_BAIRRO    DEFAULT (N''),
        PAGADOR_CEP          CHAR(8)        NOT NULL,
        PAGADOR_CIDADE       NVARCHAR(60)   NOT NULL,
        PAGADOR_UF           CHAR(2)        NOT NULL,
        CODIGO_BARRAS        CHAR(44)       NOT NULL,
        LINHA_DIGITAVEL      CHAR(47)       NOT NULL,
        PIX_COPIA_COLA       NVARCHAR(500)  NOT NULL CONSTRAINT DF_Boleto_PIX_COPIA_COLA    DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Boleto_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Boleto_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Boleto              PRIMARY KEY CLUSTERED (ID_BOLETO),
        CONSTRAINT UQ_Boleto_NOSSO_NUMERO UNIQUE (ID_CONVENIO, NOSSO_NUMERO),
        CONSTRAINT FK_Boleto_Convenio     FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO),
        CONSTRAINT FK_Boleto_Empresa      FOREIGN KEY (ID_EMPRESA)  REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Boleto_Pessoa       FOREIGN KEY (ID_PESSOA)   REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT CK_Boleto_CANAL        CHECK (CANAL IN ('CNAB240', 'API')),
        CONSTRAINT CK_Boleto_SITUACAO     CHECK (SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA', 'RECUSADO', 'LIQUIDADO', 'BAIXADO', 'CANCELADO')),
        CONSTRAINT CK_Boleto_VALOR        CHECK (VALOR > 0 AND VALOR <= 99999999.99),
        CONSTRAINT CK_Boleto_CODIGOS      CHECK (CODIGO_BARRAS NOT LIKE '%[^0-9]%' AND LINHA_DIGITAVEL NOT LIKE '%[^0-9]%' AND NOSSO_NUMERO NOT LIKE '%[^0-9]%')
    );
    CREATE UNIQUE INDEX UX_Boleto_PARCELA_ATIVO ON [COBR].[Boleto] (ID_PARCELA) WHERE SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA');
    CREATE INDEX IX_Boleto_PARCELA    ON [COBR].[Boleto] (ID_PARCELA) INCLUDE (SITUACAO);
    CREATE INDEX IX_Boleto_LANCAMENTO ON [COBR].[Boleto] (ID_LANCAMENTO) INCLUDE (ID_PARCELA, SITUACAO);
    CREATE INDEX IX_Boleto_SITUACAO   ON [COBR].[Boleto] (SITUACAO, DT_VENCIMENTO) INCLUDE (ID_CONVENIO, ID_EMPRESA, VALOR);
END;
GO
