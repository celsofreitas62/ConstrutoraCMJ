/*******************************************************************************
  Objeto      : [FIN].[Parcela_Reajuste]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Dados do reajuste de cada parcela de venda (P33a1, pedido da
                Renata de 06/12/2026; contrato, cláusula 7ª): o valor original
                (do contrato, na data-base), o índice, o mês e o número-índice
                da data-base, o tipo e o número da parcela. O reajuste (P33a2)
                faz valor novo = VALOR_BASE × (número-índice do mês ÷
                NUMERO_INDICE_BASE) e guarda o último mês e fator usados.
                Liga-se ao módulo de venda de imóveis da fase 5 (pedido do
                Celso de 06/12/2026): ID_VENDA fica nulo até lá; a venda do
                Access de cada parcela está em FIN.Lancamento_Venda_Access
                (CONTRATO = imóvel + cliente) e o grupo de data-base do Access
                em GRUPO_ACCESS. Vale para as parcelas migradas e para as que a
                venda gerar depois.
                SOFRE_REAJUSTE = 0: parcela de valor fixo (fica fora do
                reajuste, mas entra na planilha do mês).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Parcela_Reajuste]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Parcela_Reajuste]
    (
        ID_PARCELA           BIGINT         NOT NULL,
        SOFRE_REAJUSTE       BIT            NOT NULL CONSTRAINT DF_Parcela_Reajuste_SOFRE   DEFAULT (1),
        ID_INDICE            INT            NULL,
        MES_BASE             DATE           NULL,
        NUMERO_INDICE_BASE   DECIMAL(18,6)  NULL,
        VALOR_BASE           DECIMAL(18,2)  NOT NULL,
        TIPO_PARCELA         NVARCHAR(30)   NOT NULL CONSTRAINT DF_Parcela_Reajuste_TIPO    DEFAULT (N''),
        NUMERO_PARCELA       SMALLINT       NULL,
        QTD_PARCELAS         SMALLINT       NULL,
        GRUPO_ACCESS         INT            NULL,
        ID_VENDA             BIGINT         NULL,
        ULTIMO_MES_INDICE    DATE           NULL,
        ULTIMO_FATOR         DECIMAL(18,8)  NULL,
        DT_ULTIMO_REAJUSTE   DATETIME2(0)   NULL,
        OBSERVACAO           NVARCHAR(400)  NOT NULL CONSTRAINT DF_Parcela_Reajuste_OBS     DEFAULT (N''),
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Parcela_Reajuste_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Parcela_Reajuste_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO         DATETIME2(0)   NULL,
        USUARIO_ALTERACAO    NVARCHAR(100)  NULL,
        CONSTRAINT PK_Parcela_Reajuste         PRIMARY KEY CLUSTERED (ID_PARCELA),
        CONSTRAINT FK_Parcela_Reajuste_Parcela FOREIGN KEY (ID_PARCELA) REFERENCES [FIN].[Parcela] (ID_PARCELA),
        CONSTRAINT FK_Parcela_Reajuste_Indice  FOREIGN KEY (ID_INDICE) REFERENCES [CAD].[Indice] (ID_INDICE),
        CONSTRAINT CK_Parcela_Reajuste_VALOR   CHECK (VALOR_BASE >= 0),
        CONSTRAINT CK_Parcela_Reajuste_MES     CHECK (MES_BASE IS NULL OR DAY(MES_BASE) = 1),
        CONSTRAINT CK_Parcela_Reajuste_INDICE  CHECK (SOFRE_REAJUSTE = 0 OR (ID_INDICE IS NOT NULL AND NUMERO_INDICE_BASE > 0))
    );
    CREATE NONCLUSTERED INDEX IX_Parcela_Reajuste_INDICE ON [FIN].[Parcela_Reajuste] (SOFRE_REAJUSTE, ID_INDICE) INCLUDE (NUMERO_INDICE_BASE, VALOR_BASE);
END;
GO
