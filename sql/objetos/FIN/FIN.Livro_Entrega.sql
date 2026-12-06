/*******************************************************************************
  Objeto      : [FIN].[Livro_Entrega]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Registro de cada entrega do livro caixa contábil à
                contabilidade (P33b2, pedido da Renata): empresa (vazio = o
                arquivo com todas), período, modo e regras usadas (para
                refazer a conta igual), totais e ASSINATURA (SHA-256 das
                linhas e do saldo anterior na hora da entrega:
                FIN.fn_FIN_Livro_Assinatura), forma (EMAIL pelo sistema ou
                MANUAL), destinatário e e-mail, data e hora, quem enviou,
                arquivo entregue (SIS.Anexo) e e-mail da fila (ID_EMAIL, sem
                FK: a fila é limpa com o tempo).
                Se depois da entrega alguma linha do período (ou de antes, que
                muda o saldo anterior) for alterada, a assinatura refeita não
                bate: a entrega fica DESATUALIZADA (lista e aviso diário por
                e-mail, sugestão aprovada pelo Celso em 06/12/2026);
                DT_AVISO_DESATUALIZADA = já avisado. Registro errado é
                CANCELADO com motivo (nada é apagado).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Livro_Entrega]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Livro_Entrega]
    (
        ID_LIVRO_ENTREGA        INT            IDENTITY(1,1) NOT NULL,
        ID_EMPRESA              INT            NULL,
        DT_DE                   DATE           NOT NULL,
        DT_ATE                  DATE           NOT NULL,
        MODO                    VARCHAR(10)    NOT NULL,
        CAIXA_CONTABIL          NVARCHAR(60)   NOT NULL CONSTRAINT DF_Livro_Entrega_CAIXA_CONTABIL DEFAULT (N''),
        SO_CENTRO_CONTABIL      BIT            NOT NULL CONSTRAINT DF_Livro_Entrega_SO_CENTRO      DEFAULT (1),
        INCLUI_SO_CONTABIL      BIT            NOT NULL CONSTRAINT DF_Livro_Entrega_INCLUI_SO      DEFAULT (1),
        ASSINATURA              VARBINARY(32)  NOT NULL,
        QTD_LINHAS              INT            NOT NULL CONSTRAINT DF_Livro_Entrega_QTD_LINHAS     DEFAULT (0),
        ENTRADAS                DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Livro_Entrega_ENTRADAS       DEFAULT (0),
        SAIDAS                  DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Livro_Entrega_SAIDAS         DEFAULT (0),
        SALDO_FINAL             DECIMAL(18,2)  NOT NULL CONSTRAINT DF_Livro_Entrega_SALDO_FINAL    DEFAULT (0),
        FORMA                   VARCHAR(10)    NOT NULL,
        DESTINATARIO            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Livro_Entrega_DESTINATARIO   DEFAULT (N''),
        EMAIL_DESTINO           NVARCHAR(400)  NOT NULL CONSTRAINT DF_Livro_Entrega_EMAIL_DESTINO  DEFAULT (N''),
        DT_HORA_ENTREGA         DATETIME2(0)   NOT NULL,
        ENVIADO_POR             NVARCHAR(100)  NOT NULL,
        ID_ANEXO                BIGINT         NULL,
        ID_EMAIL                BIGINT         NULL,
        OBSERVACAO              NVARCHAR(400)  NOT NULL CONSTRAINT DF_Livro_Entrega_OBSERVACAO     DEFAULT (N''),
        SITUACAO                VARCHAR(10)    NOT NULL CONSTRAINT DF_Livro_Entrega_SITUACAO       DEFAULT ('ENTREGUE'),
        DT_CANCELAMENTO         DATETIME2(0)   NULL,
        USUARIO_CANCELAMENTO    NVARCHAR(100)  NULL,
        MOTIVO_CANCELAMENTO     NVARCHAR(400)  NULL,
        DT_AVISO_DESATUALIZADA  DATETIME2(0)   NULL,
        DT_CRIACAO              DATETIME2(0)   NOT NULL CONSTRAINT DF_Livro_Entrega_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)  NOT NULL CONSTRAINT DF_Livro_Entrega_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)   NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)  NULL,
        CONSTRAINT PK_Livro_Entrega          PRIMARY KEY CLUSTERED (ID_LIVRO_ENTREGA),
        CONSTRAINT FK_Livro_Entrega_Empresa  FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Livro_Entrega_Anexo    FOREIGN KEY (ID_ANEXO)   REFERENCES [SIS].[Anexo] (ID_ANEXO),
        CONSTRAINT CK_Livro_Entrega_MODO     CHECK (MODO IN ('INTEGRADOS', 'REAL')),
        CONSTRAINT CK_Livro_Entrega_FORMA    CHECK (FORMA IN ('EMAIL', 'MANUAL')),
        CONSTRAINT CK_Livro_Entrega_SITUACAO CHECK (SITUACAO IN ('ENTREGUE', 'CANCELADA')),
        CONSTRAINT CK_Livro_Entrega_PERIODO  CHECK (DT_DE <= DT_ATE)
    );
    CREATE INDEX IX_Livro_Entrega_PERIODO ON [FIN].[Livro_Entrega] (DT_ATE, ID_EMPRESA) INCLUDE (SITUACAO);
END;
GO
