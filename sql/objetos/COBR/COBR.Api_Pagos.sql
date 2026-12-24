/*******************************************************************************
  Objeto      : [COBR].[Api_Pagos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Consulta dos boletos pagos na API do Sicredi (B7e): a situação de cada convênio, uma linha
                por convênio. Os pagamentos em si ficam em COBR.Retorno_Item, como os do arquivo.
                DT_PROXIMA: quando consultar de novo. Na captura vai para 30 minutos à frente: se o
                serviço parar no meio, a consulta volta sozinha.
                DIA_CERTO: até que dia tudo já foi consultado sem erro. Servidor parado por dias: a
                próxima consulta começa daí.
                FALHAS: consultas seguidas com erro (zera quando dá certo).
                ID_REQUISICAO muda a cada captura. Nunca guarda credencial.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[COBR].[Api_Pagos]', N'U') IS NULL
BEGIN
    CREATE TABLE [COBR].[Api_Pagos]
    (
        ID_CONVENIO        INT              NOT NULL,
        ID_REQUISICAO      UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Api_Pagos_ID_REQUISICAO DEFAULT (NEWID()),
        DT_PROXIMA         DATETIME2(0)     NOT NULL CONSTRAINT DF_Api_Pagos_DT_PROXIMA    DEFAULT ('19000101'),
        DT_CAPTURA         DATETIME2(0)     NULL,
        SERVIDOR           NVARCHAR(128)    NOT NULL CONSTRAINT DF_Api_Pagos_SERVIDOR      DEFAULT (N''),
        DT_ULTIMA_CERTA    DATETIME2(0)     NULL,
        DIA_CERTO          DATE             NULL,
        FALHAS             INT              NOT NULL CONSTRAINT DF_Api_Pagos_FALHAS        DEFAULT (0),
        MENSAGEM           NVARCHAR(400)    NOT NULL CONSTRAINT DF_Api_Pagos_MENSAGEM      DEFAULT (N''),
        DT_CRIACAO         DATETIME2(0)     NOT NULL CONSTRAINT DF_Api_Pagos_DT_CRIACAO    DEFAULT (SYSDATETIME()),
        DT_ALTERACAO       DATETIME2(0)     NULL,
        CONSTRAINT PK_Api_Pagos          PRIMARY KEY CLUSTERED (ID_CONVENIO),
        CONSTRAINT FK_Api_Pagos_Convenio FOREIGN KEY (ID_CONVENIO) REFERENCES [COBR].[Convenio] (ID_CONVENIO)
    );
END;
GO
