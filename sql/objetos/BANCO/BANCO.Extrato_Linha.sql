/*******************************************************************************
  Objeto      : [BANCO].[Extrato_Linha]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Linhas do extrato OFX. FITID (identificador do banco) é único
                por conta. VALOR: positivo entrou, negativo saiu. SITUACAO: PENDENTE
                (sem par no sistema), CONCILIADA (ligada a um BANCO.Movimento) ou
                IGNORADA (decisão do usuário).

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (30/11/2026) - Etapa 04i1: MOTIVO, DT_SITUACAO e USUARIO_SITUACAO
                        (quem e por que conciliou, desfez ou ignorou; a
                        tabela não tem trigger de auditoria porque as
                        linhas vêm do arquivo do banco). Linha anterior ao
                        saldo inicial da conta já entra IGNORADA, com o
                        motivo.
    v1.2 (19/12/2026) - R05 parte 2 (Renata, M6): ID_LINHA_PRINCIPAL. Várias
                        linhas do extrato conciliadas com um movimento só
                        (ex.: pagamento em lote antigo, uma saída pelo total
                        no sistema e uma linha por pagamento no banco): os
                        movimentos ficam ligados à linha principal; as outras
                        linhas do grupo apontam para ela.
    v1.3 (19/12/2026) - BA-a (baixa automática na conciliação): BAIXA_AUTO
                        = 1 na linha conciliada pela baixa automática (lista
                        das baixas automáticas e estorno).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Extrato_Linha]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Extrato_Linha]
    (
        ID_EXTRATO_LINHA    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_EXTRATO_ARQUIVO  BIGINT         NOT NULL,
        ID_CONTA            INT            NOT NULL,
        FITID               VARCHAR(100)   NOT NULL,
        DT_LANCAMENTO       DATE           NOT NULL,
        VALOR               DECIMAL(18,2)  NOT NULL,
        TIPO_OFX            VARCHAR(20)    NOT NULL CONSTRAINT DF_Extrato_Linha_TIPO_OFX  DEFAULT (''),
        DOCUMENTO           NVARCHAR(40)   NOT NULL CONSTRAINT DF_Extrato_Linha_DOCUMENTO DEFAULT (N''),
        HISTORICO           NVARCHAR(255)  NOT NULL CONSTRAINT DF_Extrato_Linha_HISTORICO DEFAULT (N''),
        SITUACAO            VARCHAR(10)    NOT NULL CONSTRAINT DF_Extrato_Linha_SITUACAO  DEFAULT ('PENDENTE'),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Extrato_Linha_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Extrato_Linha_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Extrato_Linha          PRIMARY KEY CLUSTERED (ID_EXTRATO_LINHA),
        CONSTRAINT UQ_Extrato_Linha_FITID    UNIQUE (ID_CONTA, FITID),
        CONSTRAINT FK_Extrato_Linha_Arquivo  FOREIGN KEY (ID_EXTRATO_ARQUIVO) REFERENCES [BANCO].[Extrato_Arquivo] (ID_EXTRATO_ARQUIVO),
        CONSTRAINT FK_Extrato_Linha_Conta    FOREIGN KEY (ID_CONTA) REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Extrato_Linha_SITUACAO CHECK (SITUACAO IN ('PENDENTE', 'CONCILIADA', 'IGNORADA'))
    );
    CREATE INDEX IX_Extrato_Linha_CONTA_DATA ON [BANCO].[Extrato_Linha] (ID_CONTA, DT_LANCAMENTO, SITUACAO);
END;
GO

-- v1.1 (04i1): decisão sobre a linha
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'MOTIVO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD MOTIVO NVARCHAR(400) NOT NULL CONSTRAINT DF_Extrato_Linha_MOTIVO DEFAULT (N'');
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'DT_SITUACAO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD DT_SITUACAO DATETIME2(0) NULL;
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'USUARIO_SITUACAO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD USUARIO_SITUACAO NVARCHAR(100) NULL;
GO

-- v1.2 (R05 parte 2): grupo de linhas conciliadas juntas
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'ID_LINHA_PRINCIPAL') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD ID_LINHA_PRINCIPAL BIGINT NULL
        CONSTRAINT FK_Extrato_Linha_Principal FOREIGN KEY REFERENCES [BANCO].[Extrato_Linha] (ID_EXTRATO_LINHA);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Extrato_Linha_PRINCIPAL' AND object_id = OBJECT_ID(N'BANCO.Extrato_Linha'))
    CREATE INDEX IX_Extrato_Linha_PRINCIPAL ON [BANCO].[Extrato_Linha] (ID_LINHA_PRINCIPAL) WHERE ID_LINHA_PRINCIPAL IS NOT NULL;
GO

-- v1.3 (BA-a): linha conciliada pela baixa automática
IF COL_LENGTH(N'BANCO.Extrato_Linha', N'BAIXA_AUTO') IS NULL
    ALTER TABLE [BANCO].[Extrato_Linha] ADD BAIXA_AUTO BIT NOT NULL CONSTRAINT DF_Extrato_Linha_BAIXA_AUTO DEFAULT (0);
GO
