/*******************************************************************************
  Objeto      : [BANCO].[Regra_Classificacao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : Regras de classificação das linhas do extrato (etapa 04i4b,
                sugestão aprovada pelo Celso em 30/11/2026 e detalhe em
                02/12/2026): histórico do extrato -> parceiro, centro de custo,
                conta do plano (e histórico e forma, opcionais).
                SINAL: D débito, C crédito. CONDICAO: IGUAL (texto-chave
                inteiro, BANCO.fn_BANCO_Texto_Chave) ou CONTEM (trecho do
                texto-chave). ID_CONTA NULL = vale para todas as contas.
                ORIGEM: APRENDIDA (gravada ao lançar pela linha) ou MANUAL
                (criada ou alterada na aba Regras). HISTORICO vazio = usa o
                do extrato. LANCAR_AUTOMATICO = lança sozinho na importação
                (só com o parâmetro BANCO_REGRA_LANCAR_AUTOMATICO = S e sem
                aviso). DT_EXCLUSAO preenchida = excluída (não volta).
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[BANCO].[Regra_Classificacao]', N'U') IS NULL
BEGIN
    CREATE TABLE [BANCO].[Regra_Classificacao]
    (
        ID_REGRA            INT            IDENTITY(1,1) NOT NULL,
        ID_CONTA            INT            NULL,
        SINAL               CHAR(1)        NOT NULL,
        CONDICAO            VARCHAR(10)    NOT NULL CONSTRAINT DF_Regra_Classificacao_CONDICAO   DEFAULT ('IGUAL'),
        TEXTO               NVARCHAR(200)  NOT NULL,
        ID_PESSOA           INT            NULL,
        ID_CENTRO_CUSTO     INT            NOT NULL,
        ID_PLANO_CONTA      INT            NOT NULL,
        HISTORICO           NVARCHAR(200)  NOT NULL CONSTRAINT DF_Regra_Classificacao_HISTORICO  DEFAULT (N''),
        FORMA               VARCHAR(12)    NOT NULL CONSTRAINT DF_Regra_Classificacao_FORMA      DEFAULT (''),
        LANCAR_AUTOMATICO   BIT            NOT NULL CONSTRAINT DF_Regra_Classificacao_AUTOMATICO DEFAULT (0),
        ORIGEM              VARCHAR(10)    NOT NULL CONSTRAINT DF_Regra_Classificacao_ORIGEM     DEFAULT ('APRENDIDA'),
        QTD_USOS            INT            NOT NULL CONSTRAINT DF_Regra_Classificacao_QTD_USOS   DEFAULT (0),
        DT_ULTIMO_USO       DATETIME2(0)   NULL,
        ATIVO               BIT            NOT NULL CONSTRAINT DF_Regra_Classificacao_ATIVO      DEFAULT (1),
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Regra_Classificacao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO    NVARCHAR(100)  NOT NULL CONSTRAINT DF_Regra_Classificacao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO       DATETIME2(0)   NULL,
        USUARIO_ALTERACAO  NVARCHAR(100)  NULL,
        DT_EXCLUSAO        DATETIME2(0)   NULL,
        USUARIO_EXCLUSAO   NVARCHAR(100)  NULL,
        CONSTRAINT PK_Regra_Classificacao          PRIMARY KEY CLUSTERED (ID_REGRA),
        CONSTRAINT FK_Regra_Classificacao_Conta    FOREIGN KEY (ID_CONTA)        REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT FK_Regra_Classificacao_Pessoa   FOREIGN KEY (ID_PESSOA)       REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT FK_Regra_Classificacao_Centro   FOREIGN KEY (ID_CENTRO_CUSTO) REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Regra_Classificacao_Plano    FOREIGN KEY (ID_PLANO_CONTA)  REFERENCES [CAD].[Plano_Conta] (ID_PLANO_CONTA),
        CONSTRAINT CK_Regra_Classificacao_SINAL    CHECK (SINAL IN ('D', 'C')),
        CONSTRAINT CK_Regra_Classificacao_CONDICAO CHECK (CONDICAO IN ('IGUAL', 'CONTEM')),
        CONSTRAINT CK_Regra_Classificacao_ORIGEM   CHECK (ORIGEM IN ('APRENDIDA', 'MANUAL')),
        CONSTRAINT CK_Regra_Classificacao_TEXTO    CHECK (LEN(TEXTO) > 0)
    );
    CREATE INDEX IX_Regra_Classificacao_TEXTO ON [BANCO].[Regra_Classificacao] (SINAL, TEXTO) WHERE DT_EXCLUSAO IS NULL;
END;
GO
