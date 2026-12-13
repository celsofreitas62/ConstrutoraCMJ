/*******************************************************************************
  Objeto      : [FIN].[Nota_Fiscal_Migrada]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Notas fiscais recebidas trazidas do Access, para a "Relação das
                notas fiscais recebidas" (P44b / P46; relatório "Notas Fiscais
                Periodo" do Access, que a Renata manda ao contador) ficar igual
                ao Access até o último dia migrado (mesma solução do custo por
                empresa/obra e do livro caixa): até FIN_NF_MIGRADO_ATE a
                relação usa estas linhas; depois dessa data, os lançamentos a
                pagar do SisCMJ. Uma linha por movimento do Access (cada
                parcela da nota é uma linha, como no Access), com a regra do
                Access: "Referente nota fiscal" preenchido, integrado à
                contabilidade, débito <> 0 e parceiro diferente de N/A.
                Preenchida só pela migração (MIG.MIG_Nota_Fiscal_Processar),
                refeita a cada rodada. PARCEIRO guarda o nome do Access.
  Changelog:
    v1.0 (13/12/2026) - Criação (P44b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Nota_Fiscal_Migrada]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Nota_Fiscal_Migrada]
    (
        ID_LINHA           BIGINT         IDENTITY(1,1) NOT NULL,
        ID_CENTRO_CUSTO    INT            NOT NULL,
        DT_MOVIMENTO       DATE           NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        DT_PAGAMENTO       DATE           NULL,
        NOTA_FISCAL        NVARCHAR(60)   NOT NULL CONSTRAINT DF_Nota_Fiscal_Migrada_NOTA_FISCAL DEFAULT (N''),
        ID_PESSOA          INT            NULL,
        PARCEIRO           NVARCHAR(150)  NOT NULL CONSTRAINT DF_Nota_Fiscal_Migrada_PARCEIRO    DEFAULT (N''),
        VALOR              DECIMAL(18,2)  NOT NULL,
        VALOR_EXATO        DECIMAL(18,4)  NOT NULL,
        NUM_ACCESS         INT            NULL,
        VINCULADA_ACCESS   INT            NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Nota_Fiscal_Migrada_DT_CRIACAO  DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Nota_Fiscal_Migrada        PRIMARY KEY CLUSTERED (ID_LINHA),
        CONSTRAINT FK_Nota_Fiscal_Migrada_Centro FOREIGN KEY (ID_CENTRO_CUSTO) REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Nota_Fiscal_Migrada_Pessoa FOREIGN KEY (ID_PESSOA)       REFERENCES [CAD].[Pessoa] (ID_PESSOA)
    );
    CREATE INDEX IX_Nota_Fiscal_Migrada_CENTRO ON [FIN].[Nota_Fiscal_Migrada] (ID_CENTRO_CUSTO, DT_MOVIMENTO);
END;
GO
