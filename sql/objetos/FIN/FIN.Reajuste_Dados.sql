/*******************************************************************************
  Objeto      : [FIN].[Reajuste_Dados] e [FIN].[Reajuste_Dados_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Histórico dos dados de reajuste informados na ficha do
                lançamento a receber (R27a). Um registro = uma gravação da
                janela "Dados de reajuste"; um item por parcela, com o que a
                FIN.Parcela_Reajuste e a parcela tinham antes (para desfazer) e
                o que ficou (para saber se alguém mudou depois).
                TINHA_DADOS = 0: a parcela não tinha dados; desfazer apaga.
                ID_REAJUSTE_USADO: reajuste cujo índice atualizou o valor na
                hora (regra 2 do R27); nulo = nenhum valor mudou.
                SITUACAO: GRAVADO ou DESFEITO (com motivo, quem e quando).
                ID_PARCELA no item não tem chave estrangeira de propósito: a
                parcela pode ser retirada na ficha (regra 5) e o histórico fica.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Reajuste_Dados]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Reajuste_Dados]
    (
        ID_REAJUSTE_DADOS  INT            IDENTITY(1,1) NOT NULL,
        ID_LANCAMENTO      BIGINT         NOT NULL,
        SOFRE_REAJUSTE     BIT            NOT NULL,
        ID_INDICE          INT            NULL,
        MES_BASE           DATE           NULL,
        ID_REAJUSTE_USADO  INT            NULL,
        QTD_PARCELAS       INT            NOT NULL CONSTRAINT DF_Reajuste_Dados_QTD       DEFAULT (0),
        QTD_VALOR_MUDOU    INT            NOT NULL CONSTRAINT DF_Reajuste_Dados_QTD_VALOR DEFAULT (0),
        VALOR_ANTES        DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Reajuste_Dados_ANTES     DEFAULT (0),
        VALOR_DEPOIS       DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Reajuste_Dados_DEPOIS    DEFAULT (0),
        MOTIVO             NVARCHAR(400)  NOT NULL CONSTRAINT DF_Reajuste_Dados_MOTIVO    DEFAULT (N''),
        ID_LOTE            BIGINT         NULL,
        SITUACAO           VARCHAR(10)    NOT NULL CONSTRAINT DF_Reajuste_Dados_SITUACAO  DEFAULT ('GRAVADO'),
        MOTIVO_DESFEITO    NVARCHAR(400)  NOT NULL CONSTRAINT DF_Reajuste_Dados_MOTIVO_DESFEITO DEFAULT (N''),
        DT_DESFEITO        DATETIME2(0)   NULL,
        USUARIO_DESFEITO   NVARCHAR(100)  NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Reajuste_Dados_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Reajuste_Dados_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Reajuste_Dados            PRIMARY KEY CLUSTERED (ID_REAJUSTE_DADOS),
        CONSTRAINT FK_Reajuste_Dados_Lancamento FOREIGN KEY (ID_LANCAMENTO)     REFERENCES [FIN].[Lancamento] (ID_LANCAMENTO),
        CONSTRAINT FK_Reajuste_Dados_Indice     FOREIGN KEY (ID_INDICE)         REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT FK_Reajuste_Dados_Reajuste   FOREIGN KEY (ID_REAJUSTE_USADO) REFERENCES [FIN].[Reajuste] (ID_REAJUSTE),
        CONSTRAINT FK_Reajuste_Dados_Lote       FOREIGN KEY (ID_LOTE)           REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Reajuste_Dados_MES        CHECK (MES_BASE IS NULL OR DAY(MES_BASE) = 1),
        CONSTRAINT CK_Reajuste_Dados_SITUACAO   CHECK (SITUACAO IN ('GRAVADO', 'DESFEITO'))
    );
    CREATE NONCLUSTERED INDEX IX_Reajuste_Dados_LANCAMENTO ON [FIN].[Reajuste_Dados] (ID_LANCAMENTO, ID_REAJUSTE_DADOS);
END;
GO

IF OBJECT_ID(N'[FIN].[Reajuste_Dados_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Reajuste_Dados_Item]
    (
        ID_REAJUSTE_DADOS_ITEM    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_REAJUSTE_DADOS         INT            NOT NULL,
        ID_PARCELA                BIGINT         NOT NULL,
        TINHA_DADOS               BIT            NOT NULL,
        SOFRE_ANTES               BIT            NULL,
        ID_INDICE_ANTES           INT            NULL,
        MES_BASE_ANTES            DATE           NULL,
        NUMERO_INDICE_BASE_ANTES  DECIMAL(18,6)  NULL,
        VALOR_BASE_ANTES          DECIMAL(18,2)  NULL,
        TIPO_PARCELA_ANTES        NVARCHAR(30)   NULL,
        NUMERO_PARCELA_ANTES      SMALLINT       NULL,
        QTD_PARCELAS_ANTES        SMALLINT       NULL,
        ULTIMO_MES_ANTES          DATE           NULL,
        ULTIMO_FATOR_ANTES        DECIMAL(18,8)  NULL,
        DT_ULTIMO_ANTES           DATETIME2(0)   NULL,
        VALOR_ANTES               DECIMAL(18,2)  NOT NULL,
        SOFRE_DEPOIS              BIT            NOT NULL,
        ID_INDICE_DEPOIS          INT            NULL,
        MES_BASE_DEPOIS           DATE           NULL,
        VALOR_BASE_DEPOIS         DECIMAL(18,2)  NOT NULL,
        TIPO_PARCELA_DEPOIS       NVARCHAR(30)   NOT NULL,
        NUMERO_PARCELA_DEPOIS     SMALLINT       NULL,
        QTD_PARCELAS_DEPOIS       SMALLINT       NULL,
        ULTIMO_MES_DEPOIS         DATE           NULL,
        VALOR_DEPOIS              DECIMAL(18,2)  NOT NULL,
        CONSTRAINT PK_Reajuste_Dados_Item       PRIMARY KEY CLUSTERED (ID_REAJUSTE_DADOS_ITEM),
        CONSTRAINT FK_Reajuste_Dados_Item_Dados FOREIGN KEY (ID_REAJUSTE_DADOS) REFERENCES [FIN].[Reajuste_Dados] (ID_REAJUSTE_DADOS),
        CONSTRAINT UQ_Reajuste_Dados_Item       UNIQUE (ID_REAJUSTE_DADOS, ID_PARCELA)
    );
    CREATE NONCLUSTERED INDEX IX_Reajuste_Dados_Item_PARCELA ON [FIN].[Reajuste_Dados_Item] (ID_PARCELA, ID_REAJUSTE_DADOS);
END;
GO
