/*******************************************************************************
  Objeto      : [FIN].[Custo_Linha_Migrada]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Despesas pagas por obra/centro de custo trazidas do Access, para
                o relatório de custo por empresa/obra (P39, o "Custo empresa
                fornec." do Access) ficar igual ao Access até o último dia
                migrado (mesma solução do livro caixa, P02g M2b): até
                FIN_CUSTO_MIGRADO_ATE o relatório usa estas linhas; depois
                dessa data, as baixas do SisCMJ.
                TIPO_LINHA:
                  SALDO_INICIAL : "saldo inicial de despesas" da EmpVinculada
                                  do Access (entra sempre no "Anterior"; sem
                                  data de pagamento);
                  MOVIMENTO     : despesa paga do Access (Plano1 <> 1, sem
                                  "Somente integração", débito <> 0), do
                                  movimento e do arquivo morto.
                Preenchida só pela migração (MIG.MIG_Custo_Processar), refeita
                a cada rodada. PARCEIRO e PLANO guardam o texto do Access
                quando não há de-para (o relatório mostra o texto).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Custo_Linha_Migrada]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Custo_Linha_Migrada]
    (
        ID_LINHA           BIGINT         IDENTITY(1,1) NOT NULL,
        TIPO_LINHA         VARCHAR(15)    NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_TIPO DEFAULT ('MOVIMENTO'),
        ID_CENTRO_CUSTO    INT            NOT NULL,
        DT_PAGAMENTO       DATE           NULL,
        DT_MOVIMENTO       DATE           NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        ID_PESSOA          INT            NULL,
        PARCEIRO           NVARCHAR(150)  NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_PARCEIRO   DEFAULT (N''),
        DOCUMENTO          NVARCHAR(40)   NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_DOCUMENTO  DEFAULT (N''),
        ID_PLANO_CONTA     INT            NULL,
        PLANO              NVARCHAR(200)  NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_PLANO      DEFAULT (N''),
        HISTORICO          NVARCHAR(300)  NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_HISTORICO  DEFAULT (N''),
        NUM_ACCESS         INT            NULL,
        VINCULADA_ACCESS   INT            NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_DT_CRIACAO DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Custo_Linha_Migrada          PRIMARY KEY CLUSTERED (ID_LINHA),
        CONSTRAINT FK_Custo_Linha_Migrada_Centro   FOREIGN KEY (ID_CENTRO_CUSTO) REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Custo_Linha_Migrada_Pessoa   FOREIGN KEY (ID_PESSOA)       REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT FK_Custo_Linha_Migrada_Plano    FOREIGN KEY (ID_PLANO_CONTA)  REFERENCES [CAD].[Plano_Conta] (ID_PLANO_CONTA),
        CONSTRAINT CK_Custo_Linha_Migrada_TIPO     CHECK (TIPO_LINHA IN ('SALDO_INICIAL', 'MOVIMENTO')),
        CONSTRAINT CK_Custo_Linha_Migrada_DATA     CHECK (TIPO_LINHA = 'SALDO_INICIAL' OR DT_PAGAMENTO IS NOT NULL)
    );
    CREATE INDEX IX_Custo_Linha_Migrada_CENTRO ON [FIN].[Custo_Linha_Migrada] (ID_CENTRO_CUSTO, DT_PAGAMENTO) INCLUDE (VALOR);
END;
GO
