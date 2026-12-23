/*******************************************************************************
  Objeto      : [COBR].[Boleto_Site]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Marca "Boleto feito no site do Sicredi" da parcela (B5a, desenho aprovado
                pelo Celso em 23/12/2026). Parcela marcada (ATIVO = 1) não gera boleto no
                SisCMJ. Não muda valor, saldo nem baixa.
                Tirar a marca não apaga a linha: ATIVO = 0, com quem tirou e quando; marcar
                de novo grava outra linha (histórico).
                PARCELA, DT_VENCIMENTO e VALOR são os do dia da marca. Sem FK para a parcela
                de propósito: tirar a parcela da ficha não apaga o histórico; quem lê a
                marca sempre parte de FIN.Parcela.
                Só a COBR_Boleto_Site_Gravar escreve aqui.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Boleto_Site]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Boleto_Site]
    (
        ID_BOLETO_SITE     BIGINT         IDENTITY(1,1) NOT NULL,
        ID_PARCELA         BIGINT         NOT NULL,
        ID_LANCAMENTO      BIGINT         NOT NULL,
        ID_EMPRESA         INT            NOT NULL,
        PARCELA            SMALLINT       NOT NULL,
        DT_VENCIMENTO      DATE           NOT NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        NOSSO_NUMERO       VARCHAR(9)     NOT NULL CONSTRAINT DF_Boleto_Site_NOSSO_NUMERO    DEFAULT (''),
        ATIVO              BIT            NOT NULL CONSTRAINT DF_Boleto_Site_ATIVO           DEFAULT (1),
        DT_RETIRADA        DATETIME2(0)   NULL,
        USUARIO_RETIRADA   NVARCHAR(100)  NOT NULL CONSTRAINT DF_Boleto_Site_USUARIO_RETIRADA DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Boleto_Site_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Boleto_Site_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        CONSTRAINT PK_Boleto_Site              PRIMARY KEY CLUSTERED (ID_BOLETO_SITE),
        CONSTRAINT FK_Boleto_Site_Empresa      FOREIGN KEY (ID_EMPRESA) REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT CK_Boleto_Site_NOSSO_NUMERO CHECK (NOSSO_NUMERO NOT LIKE '%[^0-9]%' AND LEN(NOSSO_NUMERO) IN (0, 9)),
        CONSTRAINT CK_Boleto_Site_RETIRADA     CHECK ((ATIVO = 1 AND DT_RETIRADA IS NULL) OR (ATIVO = 0 AND DT_RETIRADA IS NOT NULL))
    );
    CREATE UNIQUE INDEX UX_Boleto_Site_PARCELA_ATIVO ON [COBR].[Boleto_Site] (ID_PARCELA) WHERE ATIVO = 1;
    CREATE INDEX IX_Boleto_Site_LANCAMENTO   ON [COBR].[Boleto_Site] (ID_LANCAMENTO) INCLUDE (ID_PARCELA, ATIVO);
    CREATE INDEX IX_Boleto_Site_NOSSO_NUMERO ON [COBR].[Boleto_Site] (ID_EMPRESA, NOSSO_NUMERO) INCLUDE (ID_PARCELA, ATIVO);
END;
GO
