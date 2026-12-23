/*******************************************************************************
  Objeto      : [COBR].[Retorno_Item]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Cada título de um retorno confirmado (B4a; gravado a partir do B4b): os campos como vieram
                do banco (segmentos T, U e Y04) e o que o sistema decidiu (ACAO, CODIGO, MENSAGEM, AVISO;
                regra única em COBR.fn_COBR_Retorno_Titulos). ID_BOLETO vazio = boleto emitido fora
                do SisCMJ. LINHA = linha do segmento T no arquivo.
                SITUACAO: APLICADO (já valeu no SisCMJ), PENDENTE (falta baixar ou alguém resolver),
                INFORMATIVO (nada a fazer).
                Pagamento (ACAO PAGAR) que ainda não baixou: CODIGO e MENSAGEM dizem por quê (vazio =
                falta só baixar ou esperar a data do crédito). ID_BAIXA = a baixa que ele gerou; sem FK
                de propósito, como em FIN.Recibo_Item.
                Pagamento de boleto de fora (ACAO DE_FORA): ID_PARCELA = a parcela que a pessoa escolheu;
                ID_BAIXA = a baixa gerada ou, se o dinheiro já tinha entrado pelo extrato, a que já
                existia (SITUACAO INFORMATIVO). Estornar a baixa devolve o item para PENDENTE.
                DT_RESOLVIDO preenchida = alguém deu por resolvido (COBR_Retorno_Item_Resolver): SITUACAO
                INFORMATIVO, com o motivo. Reabrir limpa os três campos (o antes fica na auditoria).
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
    v1.1 (23/12/2026) - B4b: SITUACAO.
    v1.2 (23/12/2026) - B4c: ID_BAIXA.
    v1.3 (23/12/2026) - B4d1: ID_PARCELA (boleto de fora) e índice por ID_BAIXA.
    v1.4 (23/12/2026) - B5e: MOTIVO_RESOLVIDO, DT_RESOLVIDO e USUARIO_RESOLVIDO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Retorno_Item]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Retorno_Item]
    (
        ID_RETORNO_ITEM    BIGINT         IDENTITY(1,1) NOT NULL,
        ID_RETORNO         BIGINT         NOT NULL,
        LINHA              INT            NOT NULL,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL,
        ID_BOLETO          BIGINT         NULL,
        ACAO               VARCHAR(15)    NOT NULL,
        CODIGO             VARCHAR(40)    NOT NULL,
        MENSAGEM           NVARCHAR(400)  NOT NULL,
        AVISO              NVARCHAR(400)  NOT NULL,
        MULTA              DECIMAL(18,2)  NOT NULL,
        JUROS              DECIMAL(18,2)  NOT NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Retorno_Item_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_Item_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Retorno_Item         PRIMARY KEY CLUSTERED (ID_RETORNO_ITEM),
        CONSTRAINT UQ_Retorno_Item_LINHA   UNIQUE (ID_RETORNO, LINHA),
        CONSTRAINT FK_Retorno_Item_Retorno FOREIGN KEY (ID_RETORNO) REFERENCES [COBR].[Retorno] (ID_RETORNO),
        CONSTRAINT FK_Retorno_Item_Boleto  FOREIGN KEY (ID_BOLETO)  REFERENCES [COBR].[Boleto] (ID_BOLETO)
    );
    CREATE INDEX IX_Retorno_Item_BOLETO ON [COBR].[Retorno_Item] (ID_BOLETO, ACAO) WHERE ID_BOLETO IS NOT NULL;
END;
GO

IF COL_LENGTH(N'COBR.Retorno_Item', N'SITUACAO') IS NULL
    ALTER TABLE [COBR].[Retorno_Item] ADD SITUACAO VARCHAR(12) NOT NULL CONSTRAINT DF_Retorno_Item_SITUACAO DEFAULT ('PENDENTE')
        CONSTRAINT CK_Retorno_Item_SITUACAO CHECK (SITUACAO IN ('APLICADO', 'PENDENTE', 'INFORMATIVO'));
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[COBR].[Retorno_Item]') AND i.name = N'IX_Retorno_Item_PENDENTE')
    CREATE INDEX IX_Retorno_Item_PENDENTE ON [COBR].[Retorno_Item] (ACAO, ID_RETORNO) WHERE SITUACAO = 'PENDENTE';
GO

IF COL_LENGTH(N'COBR.Retorno_Item', N'ID_BAIXA') IS NULL
    ALTER TABLE [COBR].[Retorno_Item] ADD ID_BAIXA BIGINT NULL;
GO

IF COL_LENGTH(N'COBR.Retorno_Item', N'ID_PARCELA') IS NULL
    ALTER TABLE [COBR].[Retorno_Item] ADD ID_PARCELA BIGINT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[COBR].[Retorno_Item]') AND i.name = N'IX_Retorno_Item_BAIXA')
    CREATE INDEX IX_Retorno_Item_BAIXA ON [COBR].[Retorno_Item] (ID_BAIXA) WHERE ID_BAIXA IS NOT NULL;
GO

IF COL_LENGTH(N'COBR.Retorno_Item', N'DT_RESOLVIDO') IS NULL
    ALTER TABLE [COBR].[Retorno_Item] ADD
        MOTIVO_RESOLVIDO   NVARCHAR(400)  NOT NULL CONSTRAINT DF_Retorno_Item_MOTIVO_RESOLVIDO  DEFAULT (N''),
        DT_RESOLVIDO       DATETIME2(0)   NULL,
        USUARIO_RESOLVIDO  NVARCHAR(100)  NOT NULL CONSTRAINT DF_Retorno_Item_USUARIO_RESOLVIDO DEFAULT (N'');
GO
