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
                ORIGEM: CNAB (o arquivo) ou API (B7e: os pagamentos que o sistema perguntou ao Sicredi; um
                por convênio e dia, NUMERO = aammdd, DT_GERACAO = o dia, sem arquivo guardado).
                NOME: como chamar nos textos ("retorno nº 12", "consulta da API de 24/12/2026").
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (24/12/2026) - B7e: ORIGEM e NOME; número único por origem.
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

IF COL_LENGTH(N'COBR.Retorno', N'ORIGEM') IS NULL
    ALTER TABLE [COBR].[Retorno] ADD ORIGEM VARCHAR(5) NOT NULL CONSTRAINT DF_Retorno_ORIGEM DEFAULT ('CNAB')
        CONSTRAINT CK_Retorno_ORIGEM CHECK (ORIGEM IN ('CNAB', 'API'));
GO

IF COL_LENGTH(N'COBR.Retorno', N'NOME') IS NULL
    ALTER TABLE [COBR].[Retorno] ADD NOME AS (CAST(CASE ORIGEM WHEN 'API' THEN N'consulta da API de ' + CONVERT(NVARCHAR(10), DT_GERACAO, 103) ELSE N'retorno nº ' + CONVERT(NVARCHAR(10), NUMERO) END AS NVARCHAR(40)));
GO

IF NOT EXISTS (SELECT 1 FROM sys.key_constraints k WHERE k.name = N'UQ_Retorno_ORIGEM' AND k.parent_object_id = OBJECT_ID(N'[COBR].[Retorno]'))
BEGIN
    ALTER TABLE [COBR].[Retorno] DROP CONSTRAINT IF EXISTS UQ_Retorno_NUMERO;
    ALTER TABLE [COBR].[Retorno] ADD CONSTRAINT UQ_Retorno_ORIGEM UNIQUE (ID_CONVENIO, HOMOLOGACAO, ORIGEM, NUMERO);
END;
GO
