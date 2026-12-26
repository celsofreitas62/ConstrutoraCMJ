/*******************************************************************************
  Objeto      : [IMOB].[Tabela_Preco]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Tabela de preços da obra, com o mês-base (regra 4 do desenho I1). Preço nunca é
                apagado: reajuste ou correção cria outra tabela, e a anterior fica no histórico.
                SITUACAO: RASCUNHO (uma por obra; a única que se altera), VIGENTE (uma por obra),
                ANTERIOR (já valeu) ou CANCELADA (rascunho descartado, com motivo).
                ORIGEM: MANUAL (a primeira da obra), INDICE, PERCENTUAL ou DIGITADO (reajustes).
                FATOR: o que multiplicou os preços (8 casas). INDICE: NUMERO_ATE ÷ NUMERO_DE.
                ARREDONDAMENTO: múltiplo do preço reajustado, em R$ (0,01 = centavos).
                MES_BASE vira a data-base do contrato no módulo de Vendas.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Tabela_Preco]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Tabela_Preco]
    (
        ID_TABELA_PRECO         INT             IDENTITY(1,1) NOT NULL,
        ID_EMPREENDIMENTO       INT             NOT NULL,
        MES_BASE                DATE            NOT NULL,
        SITUACAO                VARCHAR(10)     NOT NULL CONSTRAINT DF_Tabela_Preco_SITUACAO   DEFAULT ('RASCUNHO'),
        ORIGEM                  VARCHAR(10)     NOT NULL,
        ID_TABELA_ANTERIOR      INT             NULL,
        ID_INDICE               INT             NULL,
        INDICE_MES_DE           DATE            NULL,
        INDICE_MES_ATE          DATE            NULL,
        INDICE_NUMERO_DE        DECIMAL(18,6)   NULL,
        INDICE_NUMERO_ATE       DECIMAL(18,6)   NULL,
        PERCENTUAL              DECIMAL(9,4)    NULL,
        FATOR                   DECIMAL(18,8)   NULL,
        ARREDONDAMENTO          DECIMAL(9,2)    NOT NULL CONSTRAINT DF_Tabela_Preco_ARREDONDA  DEFAULT (0.01),
        OBSERVACAO              NVARCHAR(1000)  NOT NULL CONSTRAINT DF_Tabela_Preco_OBSERVACAO DEFAULT (N''),
        DT_VIGENCIA             DATETIME2(0)    NULL,
        USUARIO_VIGENCIA        NVARCHAR(100)   NULL,
        DT_FIM_VIGENCIA         DATETIME2(0)    NULL,
        DT_CANCELAMENTO         DATETIME2(0)    NULL,
        USUARIO_CANCELAMENTO    NVARCHAR(100)   NULL,
        MOTIVO_CANCELAMENTO     NVARCHAR(400)   NOT NULL CONSTRAINT DF_Tabela_Preco_MOTIVO     DEFAULT (N''),
        ID_LOTE                 BIGINT          NULL,
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Tabela_Preco_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Tabela_Preco_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        CONSTRAINT PK_Tabela_Preco                PRIMARY KEY CLUSTERED (ID_TABELA_PRECO),
        CONSTRAINT FK_Tabela_Preco_Empreendimento FOREIGN KEY (ID_EMPREENDIMENTO)  REFERENCES [IMOB].[Empreendimento] (ID_EMPREENDIMENTO),
        CONSTRAINT FK_Tabela_Preco_Anterior       FOREIGN KEY (ID_TABELA_ANTERIOR) REFERENCES [IMOB].[Tabela_Preco] (ID_TABELA_PRECO),
        CONSTRAINT FK_Tabela_Preco_Indice         FOREIGN KEY (ID_INDICE)          REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT FK_Tabela_Preco_Lote           FOREIGN KEY (ID_LOTE)            REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Tabela_Preco_MES            CHECK (DAY(MES_BASE) = 1),
        CONSTRAINT CK_Tabela_Preco_SITUACAO       CHECK (SITUACAO IN ('RASCUNHO', 'VIGENTE', 'ANTERIOR', 'CANCELADA')),
        CONSTRAINT CK_Tabela_Preco_ORIGEM         CHECK (ORIGEM IN ('MANUAL', 'INDICE', 'PERCENTUAL', 'DIGITADO')),
        CONSTRAINT CK_Tabela_Preco_NUMEROS        CHECK (ARREDONDAMENTO >= 0.01 AND ISNULL(FATOR, 1) > 0)
    );
    CREATE NONCLUSTERED INDEX IX_Tabela_Preco_OBRA ON [IMOB].[Tabela_Preco] (ID_EMPREENDIMENTO, MES_BASE);
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UQ_Tabela_Preco_VIGENTE' AND object_id = OBJECT_ID(N'[IMOB].[Tabela_Preco]'))
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Tabela_Preco_VIGENTE ON [IMOB].[Tabela_Preco] (ID_EMPREENDIMENTO) WHERE SITUACAO = 'VIGENTE';
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UQ_Tabela_Preco_RASCUNHO' AND object_id = OBJECT_ID(N'[IMOB].[Tabela_Preco]'))
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Tabela_Preco_RASCUNHO ON [IMOB].[Tabela_Preco] (ID_EMPREENDIMENTO) WHERE SITUACAO = 'RASCUNHO';
GO
