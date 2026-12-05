/*******************************************************************************
  Objeto      : [FIN].[Ocorrencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Ocorrências mensais (P02; desenho aprovado pelo Celso em
                05/12/2026): o "modelo" de um lançamento que se repete (energia,
                internet, aluguel, honorários; a pagar ou a receber), com os
                campos do lançamento e a regra de repetição. A geração (P02b)
                cria os lançamentos reais (ORIGEM = RECORRENTE) num lote do mês.
                  FREQUENCIA: MENSAL, BIMESTRAL, TRIMESTRAL, SEMESTRAL, ANUAL,
                    contada a partir de COMPETENCIA_INICIO (1º dia do mês).
                  DIA_VENCIMENTO: 1 a 31 (mês mais curto = último dia do mês);
                    MESES_VENCIMENTO: o vencimento cai N meses depois da
                    competência (0 = no mesmo mês).
                  AJUSTE_DIA_UTIL: PARAMETRO (segue FIN_VENC_NAO_UTIL_*),
                    PROXIMO, ANTERIOR ou MANTER (P01).
                  Fim: COMPETENCIA_FIM e/ou QTD_VEZES (vazios = sem fim).
                  VALOR_ESTIMADO: 1 = o valor muda todo mês (energia), 0 = fixo.
                  ATUALIZA_VALOR (nasce 1, pedido do Celso): a baixa do
                    lançamento mais recente gerado atualiza o valor da
                    ocorrência e dos meses seguintes ainda em aberto que
                    ninguém alterou à mão (P02b).
                  GERACAO_AUTOMATICA: entra na geração automática (P02e).
                  SITUACAO: ATIVA, PAUSADA (até PAUSADA_ATE; vazio = até
                    reativar) ou ENCERRADA (não volta a gerar).
                  ULTIMA_COMPETENCIA e QTD_GERADAS: controle da geração (só a
                    geração grava).
                Não é apagada: encerra-se (histórico pela auditoria).

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
    v1.1 (05/12/2026) - P02b: COMPETENCIA_ACCESS_ATE (último mês que o Access
                        já gerou, gravado pela migração P02c: até ele nada é
                        gerado de novo). O que foi gerado pelo sistema fica em
                        FIN.Ocorrencia_Geracao (fonte de "já gerada").
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Ocorrencia]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Ocorrencia]
    (
        ID_OCORRENCIA        INT            IDENTITY(1,1) NOT NULL,
        DESCRICAO            NVARCHAR(80)   NOT NULL,
        TIPO                 CHAR(1)        NOT NULL,
        ID_EMPRESA           INT            NOT NULL,
        ID_CENTRO_CUSTO      INT            NOT NULL,
        ID_PESSOA            INT            NOT NULL,
        ID_PLANO_CONTA       INT            NOT NULL,
        ID_HISTORICO_PADRAO  INT            NULL,
        ID_CONTA_PREVISTA    INT            NULL,
        DOCUMENTO            NVARCHAR(40)   NOT NULL CONSTRAINT DF_Ocorrencia_DOCUMENTO          DEFAULT (N''),
        HISTORICO            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Ocorrencia_HISTORICO          DEFAULT (N''),
        OBSERVACAO           NVARCHAR(2000) NOT NULL CONSTRAINT DF_Ocorrencia_OBSERVACAO         DEFAULT (N''),
        INTEGRACAO           VARCHAR(12)    NOT NULL CONSTRAINT DF_Ocorrencia_INTEGRACAO         DEFAULT ('COMPLETA'),
        VALOR                DECIMAL(18,2)  NOT NULL,
        VALOR_ESTIMADO       BIT            NOT NULL CONSTRAINT DF_Ocorrencia_VALOR_ESTIMADO     DEFAULT (0),
        FREQUENCIA           VARCHAR(10)    NOT NULL CONSTRAINT DF_Ocorrencia_FREQUENCIA         DEFAULT ('MENSAL'),
        DIA_VENCIMENTO       TINYINT        NOT NULL,
        MESES_VENCIMENTO     TINYINT        NOT NULL CONSTRAINT DF_Ocorrencia_MESES_VENCIMENTO   DEFAULT (0),
        AJUSTE_DIA_UTIL      VARCHAR(9)     NOT NULL CONSTRAINT DF_Ocorrencia_AJUSTE_DIA_UTIL    DEFAULT ('PARAMETRO'),
        COMPETENCIA_INICIO   DATE           NOT NULL,
        COMPETENCIA_FIM      DATE           NULL,
        QTD_VEZES            SMALLINT       NULL,
        ATUALIZA_VALOR       BIT            NOT NULL CONSTRAINT DF_Ocorrencia_ATUALIZA_VALOR     DEFAULT (1),
        GERACAO_AUTOMATICA   BIT            NOT NULL CONSTRAINT DF_Ocorrencia_GERACAO_AUTOMATICA DEFAULT (1),
        SITUACAO             VARCHAR(10)    NOT NULL CONSTRAINT DF_Ocorrencia_SITUACAO           DEFAULT ('ATIVA'),
        PAUSADA_ATE          DATE           NULL,
        MOTIVO_SITUACAO      NVARCHAR(400)  NOT NULL CONSTRAINT DF_Ocorrencia_MOTIVO_SITUACAO    DEFAULT (N''),
        ULTIMA_COMPETENCIA   DATE           NULL,
        QTD_GERADAS          SMALLINT       NOT NULL CONSTRAINT DF_Ocorrencia_QTD_GERADAS        DEFAULT (0),
        CODIGO_ACCESS        INT            NULL,
        DT_CRIACAO           DATETIME2(0)   NOT NULL CONSTRAINT DF_Ocorrencia_DT_CRIACAO         DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO      NVARCHAR(100)  NOT NULL CONSTRAINT DF_Ocorrencia_USUARIO_CRIACAO    DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO         DATETIME2(0)   NULL,
        USUARIO_ALTERACAO    NVARCHAR(100)  NULL,
        CONSTRAINT PK_Ocorrencia                 PRIMARY KEY CLUSTERED (ID_OCORRENCIA),
        CONSTRAINT FK_Ocorrencia_Empresa         FOREIGN KEY (ID_EMPRESA)          REFERENCES [CAD].[Empresa] (ID_EMPRESA),
        CONSTRAINT FK_Ocorrencia_Centro_Custo    FOREIGN KEY (ID_CENTRO_CUSTO)     REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Ocorrencia_Pessoa          FOREIGN KEY (ID_PESSOA)           REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT FK_Ocorrencia_Plano_Conta     FOREIGN KEY (ID_PLANO_CONTA)      REFERENCES [CAD].[Plano_Conta] (ID_PLANO_CONTA),
        CONSTRAINT FK_Ocorrencia_Historico       FOREIGN KEY (ID_HISTORICO_PADRAO) REFERENCES [FIN].[Historico_Padrao] (ID_HISTORICO_PADRAO),
        CONSTRAINT FK_Ocorrencia_Conta_Prevista  FOREIGN KEY (ID_CONTA_PREVISTA)   REFERENCES [BANCO].[Conta] (ID_CONTA),
        CONSTRAINT CK_Ocorrencia_DESCRICAO       CHECK (LTRIM(RTRIM(DESCRICAO)) <> N''),
        CONSTRAINT CK_Ocorrencia_TIPO            CHECK (TIPO IN ('P', 'R')),
        CONSTRAINT CK_Ocorrencia_INTEGRACAO      CHECK (INTEGRACAO IN ('COMPLETA', 'SO_CONTABIL', 'NENHUMA')),
        CONSTRAINT CK_Ocorrencia_VALOR           CHECK (VALOR > 0),
        CONSTRAINT CK_Ocorrencia_FREQUENCIA      CHECK (FREQUENCIA IN ('MENSAL', 'BIMESTRAL', 'TRIMESTRAL', 'SEMESTRAL', 'ANUAL')),
        CONSTRAINT CK_Ocorrencia_DIA_VENCIMENTO  CHECK (DIA_VENCIMENTO BETWEEN 1 AND 31),
        CONSTRAINT CK_Ocorrencia_MESES_VENC      CHECK (MESES_VENCIMENTO BETWEEN 0 AND 12),
        CONSTRAINT CK_Ocorrencia_AJUSTE          CHECK (AJUSTE_DIA_UTIL IN ('PARAMETRO', 'PROXIMO', 'ANTERIOR', 'MANTER')),
        CONSTRAINT CK_Ocorrencia_INICIO          CHECK (DAY(COMPETENCIA_INICIO) = 1),
        CONSTRAINT CK_Ocorrencia_FIM             CHECK (COMPETENCIA_FIM IS NULL OR (DAY(COMPETENCIA_FIM) = 1 AND COMPETENCIA_FIM >= COMPETENCIA_INICIO)),
        CONSTRAINT CK_Ocorrencia_QTD_VEZES       CHECK (QTD_VEZES IS NULL OR QTD_VEZES BETWEEN 1 AND 1200),
        CONSTRAINT CK_Ocorrencia_SITUACAO        CHECK (SITUACAO IN ('ATIVA', 'PAUSADA', 'ENCERRADA')),
        CONSTRAINT CK_Ocorrencia_PAUSADA_ATE     CHECK (PAUSADA_ATE IS NULL OR (DAY(PAUSADA_ATE) = 1 AND SITUACAO = 'PAUSADA')),
        CONSTRAINT CK_Ocorrencia_ULTIMA          CHECK (ULTIMA_COMPETENCIA IS NULL OR DAY(ULTIMA_COMPETENCIA) = 1)
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia]') AND i.name = N'IX_Ocorrencia_SITUACAO')
    CREATE NONCLUSTERED INDEX IX_Ocorrencia_SITUACAO ON [FIN].[Ocorrencia] (SITUACAO, TIPO) INCLUDE (ID_EMPRESA, VALOR);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia]') AND i.name = N'UQ_Ocorrencia_CODIGO_ACCESS')
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Ocorrencia_CODIGO_ACCESS ON [FIN].[Ocorrencia] (CODIGO_ACCESS) WHERE CODIGO_ACCESS IS NOT NULL;
GO

IF COL_LENGTH(N'FIN.Ocorrencia', N'COMPETENCIA_ACCESS_ATE') IS NULL
    ALTER TABLE [FIN].[Ocorrencia] ADD COMPETENCIA_ACCESS_ATE DATE NULL
        CONSTRAINT CK_Ocorrencia_ACCESS_ATE CHECK (COMPETENCIA_ACCESS_ATE IS NULL OR DAY(COMPETENCIA_ACCESS_ATE) = 1);
GO
