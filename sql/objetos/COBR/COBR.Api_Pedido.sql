/*******************************************************************************
  Objeto      : [COBR].[Api_Pedido]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Fila de pedidos à API de Cobrança do Sicredi (B7a, regra 53; desenho aprovado pelo Celso
                em 23/12/2026). Quem chama o banco é o serviço do sistema; o SQL só enfileira e
                aplica a resposta.
                TIPO: REGISTRAR (o boleto novo) ou BAIXAR (o pedido de baixa).
                ACAO: o que a última captura mandou fazer (REGISTRAR, BAIXAR ou CONSULTAR).
                CONSULTAR_ANTES = 1: antes de mandar (de novo), perguntar ao banco.
                TEVE_INCERTO = 1: alguma tentativa pode ter chegado ao banco sem resposta.
                RECUSA_BANCO: recusa que ainda falta conferir por consulta.
                DT_ACEITE: quando o banco aceitou o pedido de baixa (ele conclui depois).
                ID_REQUISICAO muda a cada captura: resposta atrasada não vale mais.
                Nunca guarda credencial, token nem cabeçalho.
  Changelog:
    v1.0 (23/12/2026) - Criação (B7a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Api_Pedido]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Api_Pedido]
    (
        ID_API_PEDIDO      BIGINT           IDENTITY(1,1) NOT NULL,
        ID_BOLETO          BIGINT           NOT NULL,
        TIPO               VARCHAR(10)      NOT NULL,
        STATUS             VARCHAR(12)      NOT NULL CONSTRAINT DF_Api_Pedido_STATUS            DEFAULT ('PENDENTE'),
        ACAO               VARCHAR(10)      NOT NULL CONSTRAINT DF_Api_Pedido_ACAO              DEFAULT (''),
        ID_REQUISICAO      UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Api_Pedido_ID_REQUISICAO     DEFAULT (NEWID()),
        CONSULTAR_ANTES    BIT              NOT NULL CONSTRAINT DF_Api_Pedido_CONSULTAR_ANTES   DEFAULT (0),
        TEVE_INCERTO       BIT              NOT NULL CONSTRAINT DF_Api_Pedido_TEVE_INCERTO      DEFAULT (0),
        RECUSA_BANCO       NVARCHAR(400)    NOT NULL CONSTRAINT DF_Api_Pedido_RECUSA_BANCO      DEFAULT (N''),
        DT_ACEITE          DATETIME2(0)     NULL,
        TENTATIVAS         INT              NOT NULL CONSTRAINT DF_Api_Pedido_TENTATIVAS        DEFAULT (0),
        PROXIMA_TENTATIVA  DATETIME2(0)     NOT NULL CONSTRAINT DF_Api_Pedido_PROXIMA_TENTATIVA DEFAULT (SYSDATETIME()),
        DT_CAPTURA         DATETIME2(0)     NULL,
        SERVIDOR           NVARCHAR(128)    NOT NULL CONSTRAINT DF_Api_Pedido_SERVIDOR          DEFAULT (N''),
        MENSAGEM           NVARCHAR(400)    NOT NULL CONSTRAINT DF_Api_Pedido_MENSAGEM          DEFAULT (N''),
        DT_CONCLUSAO       DATETIME2(0)     NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Api_Pedido_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Api_Pedido_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Api_Pedido        PRIMARY KEY CLUSTERED (ID_API_PEDIDO),
        CONSTRAINT FK_Api_Pedido_Boleto FOREIGN KEY (ID_BOLETO) REFERENCES [COBR].[Boleto] (ID_BOLETO),
        CONSTRAINT CK_Api_Pedido_TIPO   CHECK (TIPO IN ('REGISTRAR', 'BAIXAR')),
        CONSTRAINT CK_Api_Pedido_ACAO   CHECK (ACAO IN ('', 'REGISTRAR', 'BAIXAR', 'CONSULTAR')),
        CONSTRAINT CK_Api_Pedido_STATUS CHECK (STATUS IN ('PENDENTE', 'PROCESSANDO', 'CONCLUIDO', 'RECUSADO', 'ERRO', 'CANCELADO'))
    );
    CREATE UNIQUE INDEX UX_Api_Pedido_ABERTO ON [COBR].[Api_Pedido] (ID_BOLETO, TIPO) WHERE STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO');
    CREATE INDEX IX_Api_Pedido_STATUS ON [COBR].[Api_Pedido] (STATUS, PROXIMA_TENTATIVA);
    CREATE INDEX IX_Api_Pedido_BOLETO ON [COBR].[Api_Pedido] (ID_BOLETO, ID_API_PEDIDO);
END;
GO
