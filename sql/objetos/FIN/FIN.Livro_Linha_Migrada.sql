/*******************************************************************************
  Objeto      : [FIN].[Livro_Linha_Migrada]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 12/12/2026
  Descrição   : Linhas do livro caixa contábil trazidas do Access para o período
                entre o saldo de abertura da migração e o último dia do Access
                migrado (P02g M2b, aprovado pelo Celso em 12/12/2026). No modo
                INTEGRADOS, até FIN_LIVRO_MIGRADO_ATE o livro mostra estas
                linhas (iguais ao "Extrato Movimento Contábil" do Access: todas
                as linhas integradas e pagas da empresa, inclusive as
                contrapartidas dos pagamentos em lote) no lugar das baixas e
                transferências do SisCMJ; depois dessa data valem as linhas do
                SisCMJ e as automáticas. Preenchida só pela migração
                (MIG.MIG_Livro_Processar); refeita a cada rodada.
                HISTORICO_PADRAO: descrição do histórico do Access;
                COMPLEMENTO: complemento do Access.
  Changelog:
    v1.0 (12/12/2026) - Criação (P02g M2b1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Livro_Linha_Migrada]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Livro_Linha_Migrada]
    (
        ID_LINHA           BIGINT         IDENTITY(1,1) NOT NULL,
        ID_EMPRESA         INT            NOT NULL,
        ID_CONTA           INT            NOT NULL,
        DATA               DATE           NOT NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        ID_PESSOA          INT            NULL,
        ID_PLANO_CONTA     INT            NULL,
        ID_CENTRO_CUSTO    INT            NULL,
        DOCUMENTO          NVARCHAR(40)   NOT NULL CONSTRAINT DF_Livro_Linha_Migrada_DOCUMENTO DEFAULT (N''),
        HISTORICO_PADRAO   NVARCHAR(80)   NOT NULL CONSTRAINT DF_Livro_Linha_Migrada_HP        DEFAULT (N''),
        COMPLEMENTO        NVARCHAR(300)  NOT NULL CONSTRAINT DF_Livro_Linha_Migrada_COMPL     DEFAULT (N''),
        INTEGRACAO         VARCHAR(12)    NOT NULL CONSTRAINT DF_Livro_Linha_Migrada_INTEG     DEFAULT ('COMPLETA'),
        NUM_ACCESS         INT            NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Livro_Linha_Migrada_DT_CRIACAO DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Livro_Linha_Migrada         PRIMARY KEY CLUSTERED (ID_LINHA),
        CONSTRAINT FK_Livro_Linha_Migrada_Empresa FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Livro_Linha_Migrada_Conta   FOREIGN KEY (ID_CONTA)   REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Livro_Linha_Migrada_INTEG   CHECK (INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL'))
    );
    CREATE INDEX IX_Livro_Linha_Migrada_EMPRESA_DATA ON [FIN].[Livro_Linha_Migrada] (ID_EMPRESA, DATA);
END;
GO
