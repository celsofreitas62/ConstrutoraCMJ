/*******************************************************************************
  Objeto      : [FIN].[Arquivo_Morto_Retorno]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Linhas do arquivo morto que voltaram ao movimento (AM-c, botão
                "Retornar ao movimento"). Uma linha por retorno: o lançamento
                criado, o lote, o motivo e quem fez. A linha do arquivo morto
                não muda. Desfazer marca DESFEITO = 1 (o registro fica).
                O índice único garante um só retorno vigente por linha.
                A ligação com o arquivo morto é por ORIGEM_ACCESS e
                CODIGO_ACCESS (chave única dele), sem FK: a carga da migração
                apaga e refaz o arquivo morto, com outro ID.

  Changelog:
    v1.0 (21/12/2026) - Criação (AM-c1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Arquivo_Morto_Retorno]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Arquivo_Morto_Retorno]
    (
        ID_ARQUIVO_MORTO_RETORNO  BIGINT         IDENTITY(1,1) NOT NULL,
        ORIGEM_ACCESS             VARCHAR(20)    NOT NULL,
        CODIGO_ACCESS             INT            NOT NULL,
        ID_LANCAMENTO             BIGINT         NOT NULL,
        ID_LOTE                   BIGINT         NOT NULL,
        PAGO                      BIT            NOT NULL,
        MOTIVO                    NVARCHAR(400)  NOT NULL,
        DESFEITO                  BIT            NOT NULL CONSTRAINT DF_Arquivo_Morto_Retorno_DESFEITO DEFAULT (0),
        DT_DESFEITO               DATETIME2(0)   NULL,
        USUARIO_DESFEITO          NVARCHAR(100)  NULL,
        MOTIVO_DESFEITO           NVARCHAR(400)  NOT NULL CONSTRAINT DF_Arquivo_Morto_Retorno_MOTIVO_DESFEITO DEFAULT (N''),
        DT_CRIACAO                DATETIME2(0)   NOT NULL CONSTRAINT DF_Arquivo_Morto_Retorno_DT_CRIACAO DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO           NVARCHAR(100)  NOT NULL CONSTRAINT DF_Arquivo_Morto_Retorno_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        CONSTRAINT PK_Arquivo_Morto_Retorno      PRIMARY KEY CLUSTERED (ID_ARQUIVO_MORTO_RETORNO),
        CONSTRAINT FK_Arquivo_Morto_Retorno_Lote FOREIGN KEY (ID_LOTE) REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Arquivo_Morto_Retorno_DESFEITO CHECK ((DESFEITO = 0 AND DT_DESFEITO IS NULL) OR (DESFEITO = 1 AND DT_DESFEITO IS NOT NULL))
    );
    CREATE UNIQUE INDEX UQ_Arquivo_Morto_Retorno_VIGENTE ON [FIN].[Arquivo_Morto_Retorno] (ORIGEM_ACCESS, CODIGO_ACCESS) WHERE DESFEITO = 0;
    CREATE INDEX IX_Arquivo_Morto_Retorno_LANCAMENTO ON [FIN].[Arquivo_Morto_Retorno] (ID_LANCAMENTO);
END;
GO
