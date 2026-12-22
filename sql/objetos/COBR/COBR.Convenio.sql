/*******************************************************************************
  Objeto      : [COBR].[Convenio]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Convênio de cobrança do Sicredi, um por conta corrente (a empresa
                vem da conta). Boleto Sicredi, 3.6, módulo B1a.
                CANAL: por onde o boleto vai ao banco (CNAB240 = arquivo, API); o
                boleto, as telas, o PDF e o e-mail são os mesmos.
                SITUACAO: DESLIGADO (não emite), HOMOLOGACAO (emite boleto de
                conferência do banco, sem valor), PRODUCAO (só com DT_HOMOLOGACAO).
                BYTE_CNAB / BYTE_API: byte de geração do nosso número (2 a 9; o 1 é
                da cooperativa), diferente por canal para nunca repetir número.
                MULTA_PERC / JUROS_MES_PERC vazios = parâmetros FIN_BAIXA_MULTA_PERC
                e FIN_BAIXA_JUROS_MES_PERC (nº 44 e nº 41).
                ESPECIE: sigla do Sicredi (DMI, DSI, NP, RC, ND, OS); vazia só com o
                convênio desligado (quem define é o contador).
                CHAVE_PIX: chave aleatória da conta, exigida na remessa do boleto com
                QR Code (HIBRIDO = 1).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
    v1.1 (22/12/2026) - B3a: CHAVE_PIX.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Convenio]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Convenio]
    (
        ID_CONVENIO          INT            IDENTITY(1,1) NOT NULL,
        ID_CONTA             INT            NOT NULL,
        COOPERATIVA          CHAR(4)        NOT NULL,
        POSTO                CHAR(2)        NOT NULL,
        BENEFICIARIO         CHAR(5)        NOT NULL,
        CANAL                VARCHAR(10)    NOT NULL CONSTRAINT DF_Convenio_CANAL          DEFAULT ('CNAB240'),
        SITUACAO             VARCHAR(12)    NOT NULL CONSTRAINT DF_Convenio_SITUACAO       DEFAULT ('DESLIGADO'),
        BYTE_CNAB            TINYINT        NOT NULL CONSTRAINT DF_Convenio_BYTE_CNAB      DEFAULT (2),
        BYTE_API             TINYINT        NOT NULL CONSTRAINT DF_Convenio_BYTE_API       DEFAULT (3),
        HIBRIDO              BIT            NOT NULL CONSTRAINT DF_Convenio_HIBRIDO        DEFAULT (1),
        ESPECIE              VARCHAR(3)     NOT NULL CONSTRAINT DF_Convenio_ESPECIE        DEFAULT (''),
        ACEITE               BIT            NOT NULL CONSTRAINT DF_Convenio_ACEITE         DEFAULT (0),
        MULTA_PERC           DECIMAL(9,4)   NULL,
        JUROS_MES_PERC       DECIMAL(9,4)   NULL,
        INSTRUCAO            NVARCHAR(400)  NOT NULL CONSTRAINT DF_Convenio_INSTRUCAO      DEFAULT (N''),
        DT_HOMOLOGACAO       DATE           NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Convenio_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Convenio_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Convenio              PRIMARY KEY CLUSTERED (ID_CONVENIO),
        CONSTRAINT UQ_Convenio_CONTA        UNIQUE (ID_CONTA),
        CONSTRAINT UQ_Convenio_BENEFICIARIO UNIQUE (COOPERATIVA, POSTO, BENEFICIARIO),
        CONSTRAINT FK_Convenio_Conta        FOREIGN KEY (ID_CONTA) REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Convenio_CODIGOS      CHECK (COOPERATIVA NOT LIKE '%[^0-9]%' AND POSTO NOT LIKE '%[^0-9]%' AND BENEFICIARIO NOT LIKE '%[^0-9]%'),
        CONSTRAINT CK_Convenio_CANAL        CHECK (CANAL IN ('CNAB240', 'API')),
        CONSTRAINT CK_Convenio_SITUACAO     CHECK (SITUACAO IN ('DESLIGADO', 'HOMOLOGACAO', 'PRODUCAO')),
        CONSTRAINT CK_Convenio_BYTES        CHECK (BYTE_CNAB BETWEEN 2 AND 9 AND BYTE_API BETWEEN 2 AND 9 AND BYTE_CNAB <> BYTE_API),
        CONSTRAINT CK_Convenio_ESPECIE      CHECK (ESPECIE IN ('', 'DMI', 'DSI', 'NP', 'RC', 'ND', 'OS') AND (ESPECIE <> '' OR SITUACAO = 'DESLIGADO')),
        CONSTRAINT CK_Convenio_ENCARGOS     CHECK (ISNULL(MULTA_PERC, 0) BETWEEN 0 AND 20 AND ISNULL(JUROS_MES_PERC, 0) BETWEEN 0 AND 20),
        CONSTRAINT CK_Convenio_PRODUCAO     CHECK (SITUACAO <> 'PRODUCAO' OR DT_HOMOLOGACAO IS NOT NULL)
    );
END;
GO

IF COL_LENGTH(N'COBR.Convenio', N'CHAVE_PIX') IS NULL
    ALTER TABLE [COBR].[Convenio] ADD CHAVE_PIX VARCHAR(77) NOT NULL CONSTRAINT DF_Convenio_CHAVE_PIX DEFAULT ('');
GO
