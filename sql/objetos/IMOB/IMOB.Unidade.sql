/*******************************************************************************
  Objeto      : [IMOB].[Unidade]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Unidade do empreendimento: apartamento, sala, loja, casa ou lote. Cadastrada
                uma vez só (regra 1 do desenho): renegociação e distrato são da venda.
                NUMERO: o do apartamento ou da sala (105). NUMERO_UNIDADE: o da unidade no
                registro da incorporação ("Unidade 4 - Apartamento 5"); vazio = não informado.
                PAVIMENTO: 0 = térreo, negativo = subsolo, NULL = não informado ou não tem.
                Áreas em m²: PRIVATIVA = PADRAO + DIFERENTE (varanda e garagem estão dentro da
                DIFERENTE); TOTAL = PRIVATIVA + COMUM; DESCOBERTA fica fora do total.
                FRACAO_IDEAL em % (a obra soma 100); FRACAO_TERRENO em m².
                SITUACAO: só muda pela IMOB_Unidade_Situacao_Gravar, com motivo; o histórico
                fica em IMOB.Unidade_Situacao. FORA_VENDA: ex. unidade dos sócios.
                CODIGO_ACCESS: CodImovel da venda original no Access (carga I6).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[IMOB].[Unidade]', N'U') IS NULL
BEGIN
    CREATE TABLE [IMOB].[Unidade]
    (
        ID_UNIDADE              INT             IDENTITY(1,1) NOT NULL,
        ID_EMPREENDIMENTO       INT             NOT NULL,
        ID_BLOCO                INT             NULL,
        TIPO                    VARCHAR(12)     NOT NULL,
        NUMERO                  VARCHAR(20)     NOT NULL,
        NUMERO_UNIDADE          VARCHAR(10)     NOT NULL CONSTRAINT DF_Unidade_NUMERO_UNIDADE DEFAULT (''),
        PAVIMENTO               SMALLINT        NULL,
        SITUACAO                VARCHAR(12)     NOT NULL CONSTRAINT DF_Unidade_SITUACAO       DEFAULT ('DISPONIVEL'),
        DORMITORIOS             TINYINT         NULL,
        SUITES                  TINYINT         NULL,
        BANHEIROS               TINYINT         NULL,
        COMODOS                 NVARCHAR(1000)  NOT NULL CONSTRAINT DF_Unidade_COMODOS        DEFAULT (N''),
        AREA_PRIVATIVA          DECIMAL(12,4)   NULL,
        AREA_PRIVATIVA_PADRAO   DECIMAL(12,4)   NULL,
        AREA_PRIVATIVA_DIFERENTE DECIMAL(12,4)  NULL,
        AREA_VARANDA            DECIMAL(12,4)   NULL,
        AREA_GARAGEM            DECIMAL(12,4)   NULL,
        AREA_COMUM              DECIMAL(12,4)   NULL,
        AREA_TOTAL              DECIMAL(12,4)   NULL,
        AREA_DESCOBERTA         DECIMAL(12,4)   NULL,
        FRACAO_IDEAL            DECIMAL(9,6)    NULL,
        FRACAO_TERRENO          DECIMAL(12,4)   NULL,
        MATRICULA               NVARCHAR(40)    NOT NULL CONSTRAINT DF_Unidade_MATRICULA      DEFAULT (N''),
        CONFRONTACOES           NVARCHAR(1000)  NOT NULL CONSTRAINT DF_Unidade_CONFRONTACOES  DEFAULT (N''),
        DESCRICAO_CONTRATO      NVARCHAR(4000)  NOT NULL CONSTRAINT DF_Unidade_DESCRICAO      DEFAULT (N''),
        OBSERVACAO              NVARCHAR(1000)  NOT NULL CONSTRAINT DF_Unidade_OBSERVACAO     DEFAULT (N''),
        ID_LOTE                 BIGINT          NULL,
        CODIGO_ACCESS           INT             NULL,
        ATIVO                   BIT             NOT NULL CONSTRAINT DF_Unidade_ATIVO          DEFAULT (1),
        DT_CRIACAO              DATETIME2(0)    NOT NULL CONSTRAINT DF_Unidade_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO         NVARCHAR(100)   NOT NULL CONSTRAINT DF_Unidade_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO            DATETIME2(0)    NULL,
        USUARIO_ALTERACAO       NVARCHAR(100)   NULL,
        DT_EXCLUSAO             DATETIME2(0)    NULL,
        USUARIO_EXCLUSAO        NVARCHAR(100)   NULL,
        CONSTRAINT PK_Unidade                PRIMARY KEY CLUSTERED (ID_UNIDADE),
        CONSTRAINT UQ_Unidade_NUMERO         UNIQUE (ID_EMPREENDIMENTO, ID_BLOCO, TIPO, NUMERO),
        CONSTRAINT FK_Unidade_Empreendimento FOREIGN KEY (ID_EMPREENDIMENTO) REFERENCES [IMOB].[Empreendimento] (ID_EMPREENDIMENTO),
        CONSTRAINT FK_Unidade_Bloco          FOREIGN KEY (ID_BLOCO)          REFERENCES [IMOB].[Bloco] (ID_BLOCO),
        CONSTRAINT FK_Unidade_Lote           FOREIGN KEY (ID_LOTE)           REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Unidade_TIPO           CHECK (TIPO IN ('APARTAMENTO', 'SALA', 'LOJA', 'CASA', 'LOTE')),
        CONSTRAINT CK_Unidade_NUMERO         CHECK (NUMERO <> ''),
        CONSTRAINT CK_Unidade_SITUACAO       CHECK (SITUACAO IN ('DISPONIVEL', 'RESERVADA', 'VENDIDA', 'PERMUTADA', 'FORA_VENDA')),
        CONSTRAINT CK_Unidade_FRACAO         CHECK (ISNULL(FRACAO_IDEAL, 1) > 0 AND ISNULL(FRACAO_IDEAL, 1) <= 100),
        CONSTRAINT CK_Unidade_AREAS          CHECK (ISNULL(AREA_PRIVATIVA, 0) >= 0 AND ISNULL(AREA_PRIVATIVA_PADRAO, 0) >= 0 AND ISNULL(AREA_PRIVATIVA_DIFERENTE, 0) >= 0
                                                    AND ISNULL(AREA_VARANDA, 0) >= 0 AND ISNULL(AREA_GARAGEM, 0) >= 0 AND ISNULL(AREA_COMUM, 0) >= 0
                                                    AND ISNULL(AREA_TOTAL, 0) >= 0 AND ISNULL(AREA_DESCOBERTA, 0) >= 0 AND ISNULL(FRACAO_TERRENO, 0) >= 0)
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'UQ_Unidade_NUMERO_UNIDADE' AND object_id = OBJECT_ID(N'[IMOB].[Unidade]'))
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Unidade_NUMERO_UNIDADE ON [IMOB].[Unidade] (ID_EMPREENDIMENTO, ID_BLOCO, NUMERO_UNIDADE) WHERE NUMERO_UNIDADE <> '';
GO
