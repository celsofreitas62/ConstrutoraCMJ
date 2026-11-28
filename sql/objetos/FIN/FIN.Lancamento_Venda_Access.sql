/*******************************************************************************
  Objeto      : [FIN].[Lancamento_Venda_Access]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 28/11/2026
  Descrição   : Referência da venda do Access em cada lançamento a receber que
                veio de parcela de venda na migração (P28c; decisão de
                26/11/2026). Na fase 5, a "Venda anterior ao sistema" usa esta
                tabela para sugerir a ligação das parcelas ao contrato e à
                unidade (a Renata confere). Os nomes do imóvel, da obra e do
                cliente são cópia do Access no dia da migração, porque o schema
                MIG é apagado depois da virada.
                Gravada só pela migração (MIG_Movimento_Transformar), que apaga e
                grava de novo a cada rodada; sem auditoria nem lixeira (o
                lançamento já tem as dele).
                No Access não existe número da venda: cada parcela tem o seu
                LinkVenda (LINK_VENDA) e o que junta as parcelas de uma venda é
                o CONTRATO = código do imóvel + código do cliente ("491:1484").

  Changelog:
    v1.0 (28/11/2026) - Criação (etapa P28c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Lancamento_Venda_Access]', N'U') IS NULL
    CREATE TABLE [FIN].[Lancamento_Venda_Access]
    (
        ID_LANCAMENTO     BIGINT         NOT NULL,
        ORIGEM_ACCESS     VARCHAR(20)    NOT NULL,
        CODIGO_ACCESS     INT            NOT NULL,
        LINK_VENDA        INT            NOT NULL,
        CONTRATO          VARCHAR(40)    NOT NULL CONSTRAINT DF_Lancamento_Venda_Access_CONTRATO  DEFAULT (''),
        DOCUMENTO         NVARCHAR(100)  NOT NULL CONSTRAINT DF_Lancamento_Venda_Access_DOCUMENTO DEFAULT (N''),
        COD_IMOVEL        INT            NULL,
        IMOVEL            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Lancamento_Venda_Access_IMOVEL    DEFAULT (N''),
        COD_OBRA          NVARCHAR(40)   NOT NULL CONSTRAINT DF_Lancamento_Venda_Access_COD_OBRA  DEFAULT (N''),
        OBRA              NVARCHAR(200)  NOT NULL CONSTRAINT DF_Lancamento_Venda_Access_OBRA      DEFAULT (N''),
        COD_CLIENTE       INT            NULL,
        CLIENTE           NVARCHAR(200)  NOT NULL CONSTRAINT DF_Lancamento_Venda_Access_CLIENTE   DEFAULT (N''),
        DT_CRIACAO        DATETIME2(0)   NOT NULL CONSTRAINT DF_Lancamento_Venda_Access_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO   NVARCHAR(100)  NOT NULL CONSTRAINT DF_Lancamento_Venda_Access_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Lancamento_Venda_Access PRIMARY KEY CLUSTERED (ID_LANCAMENTO),
        CONSTRAINT FK_Lancamento_Venda_Access_Lancamento FOREIGN KEY (ID_LANCAMENTO) REFERENCES [FIN].[Lancamento] (ID_LANCAMENTO)
    );
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Lancamento_Venda_Access]') AND i.name = N'IX_Lancamento_Venda_Access_CONTRATO')
    CREATE NONCLUSTERED INDEX IX_Lancamento_Venda_Access_CONTRATO ON [FIN].[Lancamento_Venda_Access] (CONTRATO) INCLUDE (LINK_VENDA, COD_IMOVEL, COD_CLIENTE);
GO
