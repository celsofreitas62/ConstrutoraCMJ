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
                NATUREZA (v1.1, P44a1): D = despesa (débito pago), R = receita
                (crédito recebido; o "Relatório Custos Empresa" do Access).
                Uma linha do Access com débito e crédito vira duas linhas.
                O saldo inicial de receitas da EmpVinculada é SALDO_INICIAL/R.
                PERMUTA (v1.1): '' = não é permuta; D = despesa de permuta
                (Plano1 25 do Access); R = receita de permuta (Plano3 410).
                Vale para as duas naturezas (o Access usa crédito - débito).
                VALOR_EXATO (v1.1): o valor do Access com 4 casas (o Access soma
                com 4 casas e só arredonda o total); VALOR = arredondado.
                Preenchida só pela migração (MIG.MIG_Custo_Processar), refeita
                a cada rodada. PARCEIRO e PLANO guardam o texto do Access
                quando não há de-para (o relatório mostra o texto).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
    v1.1 (13/12/2026) - P44a1 (P45, custo por plano com receitas e saldo):
                        NATUREZA (D/R) e PERMUTA ('', D, R); as receitas
                        do Access passam a vir também; VALOR_EXATO (4 casas).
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
        NATUREZA           CHAR(1)        NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_NATUREZA  DEFAULT ('D'),
        PERMUTA            CHAR(1)        NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_PERMUTA   DEFAULT (''),
        VALOR_EXATO        DECIMAL(18,4)  NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_DT_CRIACAO DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Custo_Linha_Migrada          PRIMARY KEY CLUSTERED (ID_LINHA),
        CONSTRAINT FK_Custo_Linha_Migrada_Centro   FOREIGN KEY (ID_CENTRO_CUSTO) REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Custo_Linha_Migrada_Pessoa   FOREIGN KEY (ID_PESSOA)       REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT FK_Custo_Linha_Migrada_Plano    FOREIGN KEY (ID_PLANO_CONTA)  REFERENCES [CAD].[Plano_Conta] (ID_PLANO_CONTA),
        CONSTRAINT CK_Custo_Linha_Migrada_TIPO     CHECK (TIPO_LINHA IN ('SALDO_INICIAL', 'MOVIMENTO')),
        CONSTRAINT CK_Custo_Linha_Migrada_DATA     CHECK (TIPO_LINHA = 'SALDO_INICIAL' OR DT_PAGAMENTO IS NOT NULL),
        CONSTRAINT CK_Custo_Linha_Migrada_NATUREZA CHECK (NATUREZA IN ('D', 'R')),
        CONSTRAINT CK_Custo_Linha_Migrada_PERMUTA  CHECK (PERMUTA IN ('', 'D', 'R'))
    );
    CREATE INDEX IX_Custo_Linha_Migrada_CENTRO ON [FIN].[Custo_Linha_Migrada] (ID_CENTRO_CUSTO, DT_PAGAMENTO) INCLUDE (VALOR);
END;
GO

-- v1.1 (P44a1): colunas novas na tabela que já existe
IF COL_LENGTH(N'[FIN].[Custo_Linha_Migrada]', N'NATUREZA') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada]
        ADD NATUREZA CHAR(1) NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_NATUREZA DEFAULT ('D');
GO
IF COL_LENGTH(N'[FIN].[Custo_Linha_Migrada]', N'PERMUTA') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada]
        ADD PERMUTA CHAR(1) NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_PERMUTA DEFAULT ('');
GO
IF COL_LENGTH(N'[FIN].[Custo_Linha_Migrada]', N'VALOR_EXATO') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada] ADD VALOR_EXATO DECIMAL(18,4) NULL;
GO
IF OBJECT_ID(N'[FIN].[CK_Custo_Linha_Migrada_NATUREZA]', N'C') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada]
        ADD CONSTRAINT CK_Custo_Linha_Migrada_NATUREZA CHECK (NATUREZA IN ('D', 'R'));
GO
IF OBJECT_ID(N'[FIN].[CK_Custo_Linha_Migrada_PERMUTA]', N'C') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada]
        ADD CONSTRAINT CK_Custo_Linha_Migrada_PERMUTA CHECK (PERMUTA IN ('', 'D', 'R'));
GO
