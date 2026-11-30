/*******************************************************************************
  Objeto      : [BANCO].[Extrato_Arquivo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Cada arquivo de extrato (OFX) importado. O HASH impede importar o
                mesmo arquivo duas vezes. Mês sem movimento não tem arquivo (não é
                erro). Pedido do Celso, 17/11/2026; leitura e tela na fase 4.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (30/11/2026) - Etapa 04i1: BANCO_OFX, AGENCIA_OFX e CONTA_OFX (como
                        vieram no arquivo, para conferência), DT_SALDO_FINAL
                        (data do saldo informado pelo banco), SALDO_SISTEMA
                        (saldo do sistema nessa data, na hora da importação)
                        e ORIGEM (ENVIO = escolhido na tela, PASTA = lido da
                        pasta do OFX da empresa).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Extrato_Arquivo]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Extrato_Arquivo]
    (
        ID_EXTRATO_ARQUIVO  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CONTA            INT            NOT NULL,
        NOME_ARQUIVO        NVARCHAR(260)  NOT NULL,
        HASH_SHA256         VARCHAR(64)    NOT NULL,
        DT_INICIO           DATE           NULL,
        DT_FIM              DATE           NULL,
        SALDO_FINAL         DECIMAL(18,2)  NULL,
        QTD_LINHAS          INT            NOT NULL CONSTRAINT DF_Extrato_Arquivo_QTD_LINHAS DEFAULT (0),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Extrato_Arquivo_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Extrato_Arquivo_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Extrato_Arquivo       PRIMARY KEY CLUSTERED (ID_EXTRATO_ARQUIVO),
        CONSTRAINT UQ_Extrato_Arquivo_HASH  UNIQUE (HASH_SHA256),
        CONSTRAINT FK_Extrato_Arquivo_Conta FOREIGN KEY (ID_CONTA) REFERENCES [BANCO].[Conta] (ID_CONTA)
    );
END;
GO

-- v1.1 (04i1): dados de conferência da importação
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'BANCO_OFX') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD BANCO_OFX VARCHAR(10) NOT NULL CONSTRAINT DF_Extrato_Arquivo_BANCO_OFX DEFAULT ('');
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'AGENCIA_OFX') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD AGENCIA_OFX VARCHAR(20) NOT NULL CONSTRAINT DF_Extrato_Arquivo_AGENCIA_OFX DEFAULT ('');
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'CONTA_OFX') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD CONTA_OFX VARCHAR(30) NOT NULL CONSTRAINT DF_Extrato_Arquivo_CONTA_OFX DEFAULT ('');
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'DT_SALDO_FINAL') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD DT_SALDO_FINAL DATE NULL;
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'SALDO_SISTEMA') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD SALDO_SISTEMA DECIMAL(18,2) NULL;
IF COL_LENGTH(N'BANCO.Extrato_Arquivo', N'ORIGEM') IS NULL
    ALTER TABLE [BANCO].[Extrato_Arquivo] ADD ORIGEM VARCHAR(10) NOT NULL CONSTRAINT DF_Extrato_Arquivo_ORIGEM DEFAULT ('ENVIO');
GO
