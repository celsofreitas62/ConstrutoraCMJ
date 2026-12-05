/*******************************************************************************
  Objeto      : [FIN].[Ocorrencia_Geracao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Cada competência gerada de uma ocorrência mensal (P02b): liga
                ocorrência + mês ao lançamento criado e ao lote do mês. Fonte de
                "já gerada" (nunca gera duas vezes o mesmo mês: índice único
                das gerações ATIVAS). VALOR_GERADO e DT_VENCIMENTO_GERADO
                guardam como nasceu; ALTERADO_MANUAL = 1 quando alguém mudou o
                valor ou o vencimento na ficha do lançamento (P02b2): esse mês
                deixa de ser atualizado pelo "Atualiza valor" (decisão do Celso,
                05/12/2026). SITUACAO DESFEITA = o lote foi desfeito (o
                lançamento foi cancelado); o mês pode ser gerado de novo.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Ocorrencia_Geracao]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Ocorrencia_Geracao]
    (
        ID_OCORRENCIA_GERACAO  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_OCORRENCIA          INT            NOT NULL,
        COMPETENCIA            DATE           NOT NULL,
        NUMERO                 INT            NOT NULL,
        ID_LANCAMENTO          BIGINT         NOT NULL,
        ID_LOTE                BIGINT         NOT NULL,
        VALOR_GERADO           DECIMAL(18,2)  NOT NULL,
        DT_VENCIMENTO_GERADO   DATE           NOT NULL,
        ALTERADO_MANUAL        BIT            NOT NULL CONSTRAINT DF_Ocorrencia_Geracao_ALTERADO_MANUAL DEFAULT (0),
        SITUACAO               VARCHAR(10)    NOT NULL CONSTRAINT DF_Ocorrencia_Geracao_SITUACAO        DEFAULT ('ATIVA'),
        DT_CRIACAO             DATETIME2(0)   NOT NULL CONSTRAINT DF_Ocorrencia_Geracao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO        NVARCHAR(100)  NOT NULL CONSTRAINT DF_Ocorrencia_Geracao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO           DATETIME2(0)   NULL,
        USUARIO_ALTERACAO      NVARCHAR(100)  NULL,
        CONSTRAINT PK_Ocorrencia_Geracao             PRIMARY KEY CLUSTERED (ID_OCORRENCIA_GERACAO),
        CONSTRAINT FK_Ocorrencia_Geracao_Ocorrencia  FOREIGN KEY (ID_OCORRENCIA) REFERENCES [FIN].[Ocorrencia] (ID_OCORRENCIA),
        CONSTRAINT FK_Ocorrencia_Geracao_Lancamento  FOREIGN KEY (ID_LANCAMENTO) REFERENCES [FIN].[Lancamento] (ID_LANCAMENTO),
        CONSTRAINT FK_Ocorrencia_Geracao_Lote        FOREIGN KEY (ID_LOTE)       REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Ocorrencia_Geracao_COMPETENCIA CHECK (DAY(COMPETENCIA) = 1),
        CONSTRAINT CK_Ocorrencia_Geracao_SITUACAO    CHECK (SITUACAO IN ('ATIVA', 'DESFEITA'))
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia_Geracao]') AND i.name = N'UQ_Ocorrencia_Geracao_MES')
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Ocorrencia_Geracao_MES ON [FIN].[Ocorrencia_Geracao] (ID_OCORRENCIA, COMPETENCIA) WHERE SITUACAO = 'ATIVA';
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia_Geracao]') AND i.name = N'IX_Ocorrencia_Geracao_LOTE')
    CREATE NONCLUSTERED INDEX IX_Ocorrencia_Geracao_LOTE ON [FIN].[Ocorrencia_Geracao] (ID_LOTE) INCLUDE (ID_LANCAMENTO, SITUACAO);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia_Geracao]') AND i.name = N'IX_Ocorrencia_Geracao_LANCAMENTO')
    CREATE NONCLUSTERED INDEX IX_Ocorrencia_Geracao_LANCAMENTO ON [FIN].[Ocorrencia_Geracao] (ID_LANCAMENTO);
GO
