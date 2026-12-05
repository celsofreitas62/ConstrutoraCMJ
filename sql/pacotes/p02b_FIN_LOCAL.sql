/*******************************************************************************
  Pacote      : P02b - geracao das ocorrencias mensais (P02b1) e atualiza valor na baixa (P02b2, tg_FIN_Baixa_Ocorrencia; lancamento RECORRENTE alteravel na ficha): FIN.Ocorrencia_Geracao, gerar com previa e tudo-ou-nada (lote do mes), lotes, desfazer lote, acao GERAR; lancamento RECORRENTE pode ser cancelado; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 05/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p02a já rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P02b_Homologacao_Geracao.sql, P02b2_Homologacao_Atualiza_Valor.sql, P02a, 04f e 04g.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.Ocorrencia.sql
-- =============================================================================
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

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.Ocorrencia_Geracao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Ocorrencia_Geracao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Cada competência gerada de uma ocorrência mensal (P02b): liga
                ocorrência + mês ao lançamento criado e ao lote do mês. Fonte de
                "já gerada" (nunca gera duas vezes o mesmo mês: índice único
                das gerações ATIVAS). VALOR_GERADO e DT_VENCIMENTO_GERADO
                guardam como nasceu; ALTERADO_MANUAL = 1 quando alguém mudou o
                valor ou o vencimento na ficha do lançamento (P02b2): esse mês
                deixa de ser atualizado pelo "Atualiza valor" (decisão do Celso,
                05/12/2026). SITUACAO DESFEITA = o lote foi desfeito (o
                lançamento foi cancelado); o mês pode ser gerado de novo.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Ocorrencia_Geracao]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Ocorrencia_Geracao]
    (
        ID_OCORRENCIA_GERACAO  BIGINT         IDENTITY(1,1) NOT NULL,
        ID_OCORRENCIA          INT            NOT NULL,
        COMPETENCIA            DATE           NOT NULL,
        NUMERO                 INT            NOT NULL,
        ID_LANCAMENTO          BIGINT         NOT NULL,
        ID_LOTE                BIGINT         NOT NULL,
        VALOR_GERADO           DECIMAL(18,2)  NOT NULL,
        DT_VENCIMENTO_GERADO   DATE           NOT NULL,
        ALTERADO_MANUAL        BIT            NOT NULL CONSTRAINT DF_Ocorrencia_Geracao_ALTERADO_MANUAL DEFAULT (0),
        SITUACAO               VARCHAR(10)    NOT NULL CONSTRAINT DF_Ocorrencia_Geracao_SITUACAO        DEFAULT ('ATIVA'),
        DT_CRIACAO             DATETIME2(0)   NOT NULL CONSTRAINT DF_Ocorrencia_Geracao_DT_CRIACAO      DEFAULT (SYSDATETIME()),
        USUARIO_CRIACAO        NVARCHAR(100)  NOT NULL CONSTRAINT DF_Ocorrencia_Geracao_USUARIO_CRIACAO DEFAULT (ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME())),
        DT_ALTERACAO           DATETIME2(0)   NULL,
        USUARIO_ALTERACAO      NVARCHAR(100)  NULL,
        CONSTRAINT PK_Ocorrencia_Geracao             PRIMARY KEY CLUSTERED (ID_OCORRENCIA_GERACAO),
        CONSTRAINT FK_Ocorrencia_Geracao_Ocorrencia  FOREIGN KEY (ID_OCORRENCIA) REFERENCES [FIN].[Ocorrencia] (ID_OCORRENCIA),
        CONSTRAINT FK_Ocorrencia_Geracao_Lancamento  FOREIGN KEY (ID_LANCAMENTO) REFERENCES [FIN].[Lancamento] (ID_LANCAMENTO),
        CONSTRAINT FK_Ocorrencia_Geracao_Lote        FOREIGN KEY (ID_LOTE)       REFERENCES [SIS].[Lote] (ID_LOTE),
        CONSTRAINT CK_Ocorrencia_Geracao_COMPETENCIA CHECK (DAY(COMPETENCIA) = 1),
        CONSTRAINT CK_Ocorrencia_Geracao_SITUACAO    CHECK (SITUACAO IN ('ATIVA', 'DESFEITA'))
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia_Geracao]') AND i.name = N'UQ_Ocorrencia_Geracao_MES')
    CREATE UNIQUE NONCLUSTERED INDEX UQ_Ocorrencia_Geracao_MES ON [FIN].[Ocorrencia_Geracao] (ID_OCORRENCIA, COMPETENCIA) WHERE SITUACAO = 'ATIVA';
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia_Geracao]') AND i.name = N'IX_Ocorrencia_Geracao_LOTE')
    CREATE NONCLUSTERED INDEX IX_Ocorrencia_Geracao_LOTE ON [FIN].[Ocorrencia_Geracao] (ID_LOTE) INCLUDE (ID_LANCAMENTO, SITUACAO);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes i WHERE i.object_id = OBJECT_ID(N'[FIN].[Ocorrencia_Geracao]') AND i.name = N'IX_Ocorrencia_Geracao_LANCAMENTO')
    CREATE NONCLUSTERED INDEX IX_Ocorrencia_Geracao_LANCAMENTO ON [FIN].[Ocorrencia_Geracao] (ID_LANCAMENTO);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Ocorrencia_Datas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Ocorrencia_Datas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Datas das ocorrências mensais GRAVADAS (P02): para cada
                ocorrência (qualquer situação), as competências entre @De e
                @Ate pela regra dela (fonte única FIN.fn_FIN_Ocorrencia_Serie),
                com VALOR, TIPO, SITUACAO e:
                  PAUSADA = 1 se a ocorrência está pausada nessa competência;
                  GERADA  = 1 se a competência já foi gerada: geração
                            ATIVA em FIN.Ocorrencia_Geracao ou mês até
                            COMPETENCIA_ACCESS_ATE (gerado pelo Access).
                Usada pela lista e prévia (P02a), pela geração (P02b) e pela
                projeção na agenda (P02e).

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
    v1.1 (05/12/2026) - P02b: GERADA pela FIN.Ocorrencia_Geracao (um mês desfeito
                        volta a poder ser gerado) e pelo mês do Access.

  Homologação:
    -- SELECT * FROM FIN.fn_FIN_Ocorrencia_Datas('2026-12-01', '2027-12-01') ORDER BY ID_OCORRENCIA, COMPETENCIA;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Ocorrencia_Datas] (@De DATE, @Ate DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT o.ID_OCORRENCIA,
           s.COMPETENCIA,
           s.NUMERO,
           s.DT_VENCIMENTO_BASE,
           s.DT_VENCIMENTO,
           o.TIPO,
           o.VALOR,
           o.SITUACAO,
           CAST(CASE WHEN o.SITUACAO = 'PAUSADA' AND (o.PAUSADA_ATE IS NULL OR s.COMPETENCIA < o.PAUSADA_ATE) THEN 1 ELSE 0 END AS BIT) AS PAUSADA,
           CAST(CASE WHEN (o.COMPETENCIA_ACCESS_ATE IS NOT NULL AND s.COMPETENCIA <= o.COMPETENCIA_ACCESS_ATE)
                       OR EXISTS (SELECT 1 FROM FIN.Ocorrencia_Geracao g
                                  WHERE g.ID_OCORRENCIA = o.ID_OCORRENCIA AND g.COMPETENCIA = s.COMPETENCIA AND g.SITUACAO = 'ATIVA')
                     THEN 1 ELSE 0 END AS BIT)                                                                                AS GERADA
    FROM FIN.Ocorrencia o
    CROSS APPLY FIN.fn_FIN_Ocorrencia_Serie(o.TIPO, o.FREQUENCIA, o.DIA_VENCIMENTO, o.MESES_VENCIMENTO, o.AJUSTE_DIA_UTIL,
                                            o.COMPETENCIA_INICIO, o.COMPETENCIA_FIM, o.QTD_VEZES, @De, @Ate) s
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Cancelar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Cancelar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Cancela um lançamento (botão Cancelar da ficha): o lançamento
                fica CANCELADO, com data, usuário e motivo, e as parcelas em
                aberto ficam CANCELADA. Continua na lista (filtro Canceladas) e
                no histórico; volta pelo desfazer da aba Histórico. Só sem
                baixa, fora de mês fechado (conta contábil) e de origem manual
                ou migração. Motivo obrigatório. Tudo-ou-nada.
                Permissão: CANCELAR em FIN_PAGAR / FIN_RECEBER.
                Devolve SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).

    v1.1 (27/11/2026) - Etapa 04g4: só a baixa viva (não estornada) impede o
                        cancelamento (fn_FIN_Parcela_Baixa_Viva).
    v1.2 (05/12/2026) - P02b: lançamento gerado pelas ocorrências mensais
                        (ORIGEM = RECORRENTE) também pode ser cancelado (o mês
                        continua contado como gerado; desfazer o lote usa esta
                        procedure).
  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Cancelar @IdUsuario = 2, @IdLancamento = 1, @Motivo = N'Lançado em dobro';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Cancelar]
    @IdUsuario     INT,
    @IdLancamento  BIGINT,
    @Motivo        NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Cancelar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Tipo       CHAR(1);
    DECLARE @Situacao   VARCHAR(10);
    DECLARE @Origem     VARCHAR(15);
    DECLARE @Linhas     INT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        SELECT @Tipo = l.TIPO, @Situacao = l.SITUACAO, @Origem = l.ORIGEM
        FROM FIN.Lancamento l WHERE l.ID_LANCAMENTO = @IdLancamento;

        IF @Tipo IS NULL
            SET @Recusa = N'Lançamento não encontrado.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'CANCELAR') = 0
            SET @Recusa = N'Você não tem permissão para cancelar lançamentos.';
        IF @Recusa = N'' AND SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', @IdLancamento) = 1
            SET @Recusa = N'O lançamento está na lixeira.';
        IF @Recusa = N'' AND @Situacao = 'CANCELADO'
            SET @Recusa = N'O lançamento já está cancelado.';
        IF @Recusa = N'' AND @Origem NOT IN ('MANUAL', 'MIGRACAO', 'RECORRENTE')
            SET @Recusa = N'Este lançamento foi gerado por outra rotina (' + CONVERT(NVARCHAR(15), @Origem) + N'): cancele pela tela de origem.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
            SET @Recusa = N'O lançamento tem pagamento ou recebimento: estorne as baixas antes de cancelar.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM FIN.Lancamento l
                                     INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
                                     INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
                                     WHERE l.ID_LANCAMENTO = @IdLancamento)
            SET @Recusa = N'O mês do lançamento está fechado (conta contábil).';
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo do cancelamento.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID;
            RETURN;
        END;

        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        UPDATE l
           SET l.SITUACAO = 'CANCELADO', l.DT_CANCELAMENTO = SYSDATETIME(), l.USUARIO_CANCELAMENTO = @Usuario,
               l.MOTIVO_CANCELAMENTO = @Motivo, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Lancamento l
        WHERE l.ID_LANCAMENTO = @IdLancamento AND l.SITUACAO = 'ATIVO';
        SET @Linhas = @@ROWCOUNT;

        UPDATE p
           SET p.SITUACAO = 'CANCELADA', p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela p
        WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO = 'ABERTA';

        COMMIT TRANSACTION;

        SELECT CAST(CASE WHEN @Linhas = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 1 THEN N'Lançamento cancelado.' ELSE N'O lançamento foi alterado por outra pessoa. Abra a ficha de novo.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdLancamento AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível cancelar o lançamento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Gerar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Gerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Gera os lançamentos das ocorrências mensais (P02b; decisões do
                Celso de 05/12/2026) de @CompetenciaDe a @CompetenciaAte (padrão:
                o mês atual), só o que ainda não foi gerado, de ocorrências não
                encerradas e não pausadas no mês (@IdOcorrencia = só uma;
                @Automatica = 1 só as marcadas "geração automática").
                  - Cada lançamento passa pela FIN.FIN_Lancamento_Gravar (as
                    mesmas regras da ficha: trava de datas, mês fechado,
                    centro encerrado, duplicidade...). Avisos são confirmados
                    pela própria geração; bloqueio ou trava de datas recusam.
                  - Emissão = dia da geração (a trava não aceita emissão no
                    futuro); competência = mês da ocorrência; 1 parcela no
                    vencimento calculado (dia útil, P01), conta prevista da
                    ocorrência; documento e histórico com "MM/AAAA" no fim.
                  - ORIGEM = RECORRENTE, ID_ORIGEM = ocorrência; um LOTE por
                    mês gerado ("lote do mês"); FIN.Ocorrencia_Geracao liga
                    ocorrência + mês + lançamento.
                  - @SomenteConferir = 1 (padrão): só a prévia, nada é gravado.
                  - Gravação TUDO-OU-NADA (regra 16): um item recusado =
                    nada é gerado; a lista mostra qual e por quê.
                Permissão: GERAR na tela FIN_OCORRENCIA e INCLUIR em Contas a
                pagar / a receber conforme o tipo.
                Devolve a lista (uma linha por ocorrência e mês) com
                SITUACAO: OK, AVISO (avisos que a geração confirma), RECUSADO,
                GERADO; sem nada na lista, uma linha de resumo (ID_OCORRENCIA
                nulo, SITUACAO NADA ou RECUSADO) com a mensagem; e @Sucesso, @Mensagem, @QtdGerados em OUTPUT.
                @SemResultado = 1: sem a lista (rotina automática).

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = 1, @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Gerar]
    @IdUsuario         INT,
    @CompetenciaDe     DATE          = NULL,
    @CompetenciaAte    DATE          = NULL,
    @IdOcorrencia      INT           = NULL,
    @SomenteConferir   BIT           = 1,
    @Automatica        BIT           = 0,
    @SemResultado      BIT           = 0,
    @Sucesso           BIT           = NULL OUTPUT,
    @Mensagem          NVARCHAR(400) = NULL OUTPUT,
    @QtdGerados        INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Gerar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MesAtual   DATE          = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
    DECLARE @Hoje       DATE          = CAST(SYSDATETIME() AS DATE);
    DECLARE @i INT, @Total INT, @Trava INT, @IdLote BIGINT, @Comp DATE, @CompAnterior DATE, @IdLanc BIGINT, @QtdLote INT;
    DECLARE @pIdOc INT, @pTipo CHAR(1), @pCentro INT, @pPessoa INT, @pPlano INT, @pHist INT, @pDoc NVARCHAR(40), @pHistorico NVARCHAR(200),
            @pObs NVARCHAR(2000), @pValor DECIMAL(18,2), @pIntegracao VARCHAR(12), @pParcelas NVARCHAR(400), @pAvisos NVARCHAR(1000), @pVenc DATE;
    DECLARE @DescLote NVARCHAR(400), @Nulo BIGINT;
    DECLARE @R TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));

    SET @Sucesso = 0; SET @Mensagem = N''; SET @QtdGerados = 0;
    DROP TABLE IF EXISTS #Item;
    CREATE TABLE #Item (ORDEM INT IDENTITY(1,1) PRIMARY KEY, ID_OCORRENCIA INT, DESCRICAO NVARCHAR(80), TIPO CHAR(1), COMPETENCIA DATE, NUMERO INT,
                        DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), ID_CONTA_PREVISTA INT, SITUACAO VARCHAR(10) NOT NULL DEFAULT (''),
                        MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), CONFIRMAR NVARCHAR(1000) NOT NULL DEFAULT (N''),
                        ID_LANCAMENTO BIGINT NULL, ID_LOTE BIGINT NULL);

    BEGIN TRY
        SET @CompetenciaDe  = ISNULL(DATEADD(DAY, 1 - DAY(@CompetenciaDe), @CompetenciaDe), @MesAtual);
        SET @CompetenciaAte = ISNULL(DATEADD(DAY, 1 - DAY(@CompetenciaAte), @CompetenciaAte), @CompetenciaDe);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'GERAR') = 0
            SET @Mensagem = N'Você não tem permissão para gerar as ocorrências mensais.';
        ELSE IF @CompetenciaAte < @CompetenciaDe
            SET @Mensagem = N'O mês final não pode ser antes do mês inicial.';
        ELSE IF DATEDIFF(MONTH, @CompetenciaDe, @CompetenciaAte) > 24
            SET @Mensagem = N'Gere no máximo 25 meses de uma vez.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Seleção';
            INSERT INTO #Item (ID_OCORRENCIA, DESCRICAO, TIPO, COMPETENCIA, NUMERO, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA)
            SELECT o.ID_OCORRENCIA, o.DESCRICAO, o.TIPO, d.COMPETENCIA, d.NUMERO, d.DT_VENCIMENTO, o.VALOR, o.ID_CONTA_PREVISTA
            FROM FIN.fn_FIN_Ocorrencia_Datas(@CompetenciaDe, @CompetenciaAte) d
            INNER JOIN FIN.Ocorrencia o ON o.ID_OCORRENCIA = d.ID_OCORRENCIA
            WHERE d.GERADA = 0
              AND d.PAUSADA = 0
              AND o.SITUACAO <> 'ENCERRADA'
              AND (@IdOcorrencia IS NULL OR o.ID_OCORRENCIA = @IdOcorrencia)
              AND (ISNULL(@Automatica, 0) = 0 OR o.GERACAO_AUTOMATICA = 1)
            ORDER BY d.COMPETENCIA, o.TIPO, o.DESCRICAO, o.ID_OCORRENCIA;
            SET @Total = @@ROWCOUNT;

            UPDATE #Item
               SET SITUACAO = 'RECUSADO',
                   MENSAGEM = N'Sem permissão para incluir em Contas a ' + CASE TIPO WHEN 'P' THEN N'pagar' ELSE N'receber' END + N'.'
            WHERE SIS.fn_SIS_Tem_Permissao(@IdUsuario, CASE TIPO WHEN 'P' THEN 'FIN_PAGAR' ELSE 'FIN_RECEBER' END, 'INCLUIR') = 0;

            -- 1) Prévia de cada lançamento pelas regras da ficha
            SET @EtapaAtual = 'Prévia';
            SET @i = 1;
            WHILE @i <= @Total
            BEGIN
                IF EXISTS (SELECT 1 FROM #Item WHERE ORDEM = @i AND SITUACAO = '')
                BEGIN
                    SELECT @pIdOc = o.ID_OCORRENCIA, @pTipo = o.TIPO, @pCentro = o.ID_CENTRO_CUSTO, @pPessoa = o.ID_PESSOA, @pPlano = o.ID_PLANO_CONTA,
                           @pHist = o.ID_HISTORICO_PADRAO, @pObs = o.OBSERVACAO, @pValor = o.VALOR, @pIntegracao = o.INTEGRACAO,
                           @pDoc = CASE WHEN o.DOCUMENTO = N'' THEN N'' ELSE LEFT(o.DOCUMENTO, 32) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7) END,
                           @pHistorico = LEFT(ISNULL(NULLIF(o.HISTORICO, N''), o.DESCRICAO), 190) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7),
                           @Comp = it.COMPETENCIA, @pVenc = it.DT_VENCIMENTO,
                           @pParcelas = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), it.DT_VENCIMENTO, 23) + N'","valor":' + CONVERT(NVARCHAR(30), o.VALOR)
                                      + CASE WHEN o.ID_CONTA_PREVISTA IS NULL THEN N'' ELSE N',"idContaPrevista":' + CONVERT(NVARCHAR(12), o.ID_CONTA_PREVISTA) END + N'}]'
                    FROM #Item it INNER JOIN FIN.Ocorrencia o ON o.ID_OCORRENCIA = it.ID_OCORRENCIA
                    WHERE it.ORDEM = @i;

                    DELETE FROM @R;
                    INSERT INTO @R (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                    EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @pTipo, @IdCentroCusto = @pCentro, @IdPessoa = @pPessoa,
                         @IdPlanoConta = @pPlano, @IdHistoricoPadrao = @pHist, @Documento = @pDoc, @DtEmissao = @Hoje, @DtCompetencia = @Comp,
                         @Historico = @pHistorico, @Observacao = @pObs, @ValorTotal = @pValor, @Integracao = @pIntegracao,
                         @Parcelas = @pParcelas, @SomenteConferir = 1;

                    UPDATE it
                       SET SITUACAO  = CASE WHEN r.SUCESSO = 0 THEN 'RECUSADO'
                                            WHEN EXISTS (SELECT 1 FROM OPENJSON(ISNULL(r.AVISOS, N'[]')) WITH (nivel VARCHAR(12) '$.nivel') j WHERE j.nivel = 'MOTIVO') THEN 'RECUSADO'
                                            WHEN EXISTS (SELECT 1 FROM OPENJSON(ISNULL(r.AVISOS, N'[]')) WITH (nivel VARCHAR(12) '$.nivel') j WHERE j.nivel = 'AVISO') THEN 'AVISO'
                                            ELSE 'OK' END,
                           MENSAGEM  = LEFT(CASE WHEN r.SUCESSO = 0 THEN ISNULL(r.MENSAGEM, N'Recusado.')
                                                 ELSE ISNULL((SELECT STRING_AGG(CAST(j.mensagem AS NVARCHAR(MAX)), N' ') FROM OPENJSON(ISNULL(r.AVISOS, N'[]'))
                                                              WITH (nivel VARCHAR(12) '$.nivel', mensagem NVARCHAR(400) '$.mensagem') j
                                                              WHERE j.nivel IN ('MOTIVO', 'AVISO')), N'') END, 400),
                           CONFIRMAR = ISNULL((SELECT STRING_AGG(CAST(j.codigo AS NVARCHAR(MAX)), N',') FROM OPENJSON(ISNULL(r.AVISOS, N'[]'))
                                               WITH (codigo VARCHAR(40) '$.codigo', nivel VARCHAR(12) '$.nivel') j WHERE j.nivel = 'AVISO'), N'')
                    FROM #Item it CROSS JOIN (SELECT TOP 1 * FROM @R) r
                    WHERE it.ORDEM = @i;

                    UPDATE #Item SET SITUACAO = 'RECUSADO', MENSAGEM = N'A prévia do lançamento não respondeu.' WHERE ORDEM = @i AND SITUACAO = '';
                    UPDATE #Item SET MENSAGEM = N'Data fora da trava de datas: a geração não lança fora da trava. ' + MENSAGEM
                    WHERE ORDEM = @i AND SITUACAO = 'RECUSADO' AND MENSAGEM NOT LIKE N'Sem permissão%'
                      AND EXISTS (SELECT 1 FROM @R r CROSS APPLY OPENJSON(ISNULL(r.AVISOS, N'[]')) WITH (nivel VARCHAR(12) '$.nivel') j WHERE r.SUCESSO = 1 AND j.nivel = 'MOTIVO');
                END;
                SET @i += 1;
            END;

            IF @Total = 0
                SELECT @Sucesso = 1, @Mensagem = N'Nada a gerar: todas as ocorrências do período já foram geradas (ou estão pausadas ou encerradas).';
            ELSE IF EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'RECUSADO')
                SELECT @Sucesso = 0,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #Item WHERE SITUACAO = 'RECUSADO') AS NVARCHAR(10))
                                 + N' lançamento(s) recusado(s): ' + CASE WHEN @SomenteConferir = 1 THEN N'corrija antes de gerar' ELSE N'nada foi gerado' END
                                 + N' (a geração é tudo ou nada).';
            ELSE IF @SomenteConferir = 1
                SELECT @Sucesso = 1,
                       @Mensagem = CAST(@Total AS NVARCHAR(10)) + N' lançamento(s) prontos para gerar'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #Item WHERE SITUACAO = 'AVISO') THEN N' (alguns com aviso, que a geração confirma)' ELSE N'' END + N'.';
        END;

        -- 2) Gravação (tudo-ou-nada)
        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;

            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_OCORRENCIA_GERAR', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Outra geração das ocorrências mensais está em andamento. Tente de novo em alguns segundos.';
            END;

            IF @Mensagem = N''
               AND EXISTS (SELECT 1 FROM #Item it INNER JOIN FIN.Ocorrencia_Geracao g WITH (UPDLOCK, HOLDLOCK)
                           ON g.ID_OCORRENCIA = it.ID_OCORRENCIA AND g.COMPETENCIA = it.COMPETENCIA AND g.SITUACAO = 'ATIVA')
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Algum mês acabou de ser gerado por outra pessoa. Abra a prévia de novo.';
            END;

            SET @i = 1; SET @CompAnterior = NULL; SET @QtdLote = 0;
            WHILE @Mensagem = N'' AND @i <= @Total
            BEGIN
                SELECT @Comp = COMPETENCIA FROM #Item WHERE ORDEM = @i;
                IF @CompAnterior IS NULL OR @Comp <> @CompAnterior
                BEGIN
                    IF @IdLote IS NOT NULL EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdLote;
                    SET @DescLote = N'Ocorrências mensais ' + RIGHT(CONVERT(NVARCHAR(10), @Comp, 103), 7)
                                                    + CASE WHEN ISNULL(@Automatica, 0) = 1 THEN N' (geração automática)' ELSE N'' END;
                    EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'RECORRENTE', @Descricao = @DescLote,
                         @TabelaReferencia = N'FIN.Ocorrencia', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;
                    SET @CompAnterior = @Comp; SET @QtdLote = 0;
                END;

                SELECT @pIdOc = o.ID_OCORRENCIA, @pTipo = o.TIPO, @pCentro = o.ID_CENTRO_CUSTO, @pPessoa = o.ID_PESSOA, @pPlano = o.ID_PLANO_CONTA,
                       @pHist = o.ID_HISTORICO_PADRAO, @pObs = o.OBSERVACAO, @pValor = o.VALOR, @pIntegracao = o.INTEGRACAO, @pVenc = it.DT_VENCIMENTO,
                       @pDoc = CASE WHEN o.DOCUMENTO = N'' THEN N'' ELSE LEFT(o.DOCUMENTO, 32) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7) END,
                       @pHistorico = LEFT(ISNULL(NULLIF(o.HISTORICO, N''), o.DESCRICAO), 190) + N' ' + RIGHT(CONVERT(NVARCHAR(10), it.COMPETENCIA, 103), 7),
                       @pAvisos = it.CONFIRMAR,
                       @pParcelas = N'[{"vencimento":"' + CONVERT(NVARCHAR(10), it.DT_VENCIMENTO, 23) + N'","valor":' + CONVERT(NVARCHAR(30), o.VALOR)
                                  + CASE WHEN o.ID_CONTA_PREVISTA IS NULL THEN N'' ELSE N',"idContaPrevista":' + CONVERT(NVARCHAR(12), o.ID_CONTA_PREVISTA) END + N'}]'
                FROM #Item it INNER JOIN FIN.Ocorrencia o ON o.ID_OCORRENCIA = it.ID_OCORRENCIA
                WHERE it.ORDEM = @i;

                DELETE FROM @R;
                INSERT INTO @R (SUCESSO, MENSAGEM, ID, PENDENTE, AVISOS)
                EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @IdUsuario, @Tipo = @pTipo, @IdCentroCusto = @pCentro, @IdPessoa = @pPessoa,
                     @IdPlanoConta = @pPlano, @IdHistoricoPadrao = @pHist, @Documento = @pDoc, @DtEmissao = @Hoje, @DtCompetencia = @Comp,
                     @Historico = @pHistorico, @Observacao = @pObs, @ValorTotal = @pValor, @Integracao = @pIntegracao,
                     @Parcelas = @pParcelas, @AvisosConfirmados = @pAvisos, @SomenteConferir = 0;

                SET @IdLanc = (SELECT TOP 1 r.ID FROM @R r WHERE r.SUCESSO = 1);
                IF @@TRANCOUNT = 0 OR XACT_STATE() <> 1 OR @IdLanc IS NULL
                BEGIN
                    UPDATE #Item SET SITUACAO = 'RECUSADO', MENSAGEM = LEFT(ISNULL((SELECT TOP 1 r.MENSAGEM FROM @R r), N'O lançamento foi recusado.'), 400) WHERE ORDEM = @i;
                    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
                    EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
                    SELECT @Sucesso = 0, @Mensagem = N'Um lançamento foi recusado na gravação: nada foi gerado (a geração é tudo ou nada).';
                    BREAK;
                END;

                UPDATE l SET l.ORIGEM = 'RECORRENTE', l.ID_ORIGEM = @pIdOc, l.ID_LOTE = @IdLote
                FROM FIN.Lancamento l WHERE l.ID_LANCAMENTO = @IdLanc;
                UPDATE p SET p.ID_LOTE = @IdLote
                FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLanc AND ISNULL(p.ID_LOTE, 0) <> @IdLote;

                INSERT INTO FIN.Ocorrencia_Geracao (ID_OCORRENCIA, COMPETENCIA, NUMERO, ID_LANCAMENTO, ID_LOTE, VALOR_GERADO, DT_VENCIMENTO_GERADO, USUARIO_CRIACAO)
                SELECT it.ID_OCORRENCIA, it.COMPETENCIA, it.NUMERO, @IdLanc, @IdLote, @pValor, @pVenc, ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema')
                FROM #Item it WHERE it.ORDEM = @i;

                UPDATE #Item SET SITUACAO = 'GERADO', ID_LANCAMENTO = @IdLanc, ID_LOTE = @IdLote WHERE ORDEM = @i;
                SET @QtdLote += 1; SET @QtdGerados += 1;
                SET @i += 1;
            END;

            IF @Mensagem = N''
            BEGIN
                EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdLote;

                UPDATE o
                   SET o.ULTIMA_COMPETENCIA = CASE WHEN o.COMPETENCIA_ACCESS_ATE > x.ULTIMA THEN o.COMPETENCIA_ACCESS_ATE ELSE x.ULTIMA END,
                       o.QTD_GERADAS        = x.QTD
                FROM FIN.Ocorrencia o
                INNER JOIN (SELECT g.ID_OCORRENCIA, MAX(g.COMPETENCIA) AS ULTIMA, COUNT(*) AS QTD
                            FROM FIN.Ocorrencia_Geracao g
                            WHERE g.SITUACAO = 'ATIVA' AND g.ID_OCORRENCIA IN (SELECT ID_OCORRENCIA FROM #Item)
                            GROUP BY g.ID_OCORRENCIA) x ON x.ID_OCORRENCIA = o.ID_OCORRENCIA;

                COMMIT TRANSACTION;
                SELECT @Sucesso = 1,
                       @Mensagem = CAST(@QtdGerados AS NVARCHAR(10)) + N' lançamento(s) gerado(s) em '
                                 + CAST((SELECT COUNT(DISTINCT COMPETENCIA) FROM #Item) AS NVARCHAR(5)) + N' lote(s) do mês.';
            END
            ELSE
                SET @QtdGerados = 0;
        END;

        IF ISNULL(@SemResultado, 0) = 0 AND NOT EXISTS (SELECT 1 FROM #Item)
            INSERT INTO #Item (ID_OCORRENCIA, DESCRICAO, SITUACAO, MENSAGEM)
            VALUES (NULL, N'', CASE WHEN @Sucesso = 1 THEN 'NADA' ELSE 'RECUSADO' END, @Mensagem);

        IF ISNULL(@SemResultado, 0) = 0
            SELECT it.ID_OCORRENCIA, it.DESCRICAO, it.TIPO, it.COMPETENCIA, it.NUMERO, it.DT_VENCIMENTO, it.VALOR,
                   CAST(CASE WHEN it.SITUACAO = '' THEN 'OK' ELSE it.SITUACAO END AS VARCHAR(10)) AS SITUACAO,
                   it.MENSAGEM, it.ID_LANCAMENTO, it.ID_LOTE,
                   @Sucesso AS SUCESSO_GERAL, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM_GERAL
            FROM #Item it
            ORDER BY it.ORDEM;

        DROP TABLE IF EXISTS #Item;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        SELECT @Sucesso = 0, @Mensagem = N'Não foi possível gerar as ocorrências mensais. O erro foi registrado para análise.', @QtdGerados = 0;
        IF ISNULL(@SemResultado, 0) = 0
            SELECT CAST(NULL AS INT) AS ID_OCORRENCIA, CAST(N'' AS NVARCHAR(80)) AS DESCRICAO, CAST('' AS CHAR(1)) AS TIPO, CAST(NULL AS DATE) AS COMPETENCIA,
                   CAST(NULL AS INT) AS NUMERO, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS VALOR,
                   CAST('ERRO' AS VARCHAR(10)) AS SITUACAO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_LANCAMENTO,
                   CAST(NULL AS BIGINT) AS ID_LOTE, @Sucesso AS SUCESSO_GERAL, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM_GERAL;
        DROP TABLE IF EXISTS #Item;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Lote_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Lote_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : "Lotes do mês" da tela de Ocorrências mensais (P02b): cada
                geração (um lote por mês gerado), com quantos lançamentos ainda
                valem, quantos já foram desfeitos, quantos já têm pagamento ou
                recebimento e os totais a pagar e a receber. Os lançamentos do
                lote abrem na lista de Contas a pagar/receber pelo número do
                lote. @Meses: lotes criados nos últimos N meses (padrão 12).
                Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Lote_Listar]
    @IdUsuario  INT,
    @Meses      INT = 12
AS
BEGIN
    SET NOCOUNT ON;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver as ocorrências mensais.', 1;

    SET @Meses = CASE WHEN @Meses BETWEEN 1 AND 120 THEN @Meses ELSE 12 END;

    SELECT lt.ID_LOTE,
           lt.DESCRICAO,
           MIN(g.COMPETENCIA)                                                                   AS COMPETENCIA,
           lt.DT_CRIACAO,
           lt.USUARIO_CRIACAO,
           lt.SITUACAO,
           SUM(CASE WHEN g.SITUACAO = 'ATIVA' THEN 1 ELSE 0 END)                                AS QTD_ATIVOS,
           SUM(CASE WHEN g.SITUACAO = 'DESFEITA' THEN 1 ELSE 0 END)                             AS QTD_DESFEITOS,
           SUM(CASE WHEN g.SITUACAO = 'ATIVA' AND p.VALOR_BAIXADO > 0 THEN 1 ELSE 0 END)        AS QTD_COM_BAIXA,
           CAST(SUM(CASE WHEN g.SITUACAO = 'ATIVA' AND l.SITUACAO = 'ATIVO' AND l.TIPO = 'P' THEN l.VALOR_TOTAL ELSE 0 END) AS DECIMAL(18,2)) AS VALOR_PAGAR,
           CAST(SUM(CASE WHEN g.SITUACAO = 'ATIVA' AND l.SITUACAO = 'ATIVO' AND l.TIPO = 'R' THEN l.VALOR_TOTAL ELSE 0 END) AS DECIMAL(18,2)) AS VALOR_RECEBER
    FROM SIS.Lote lt WITH (NOLOCK)
    INNER JOIN FIN.Ocorrencia_Geracao g WITH (NOLOCK) ON g.ID_LOTE = lt.ID_LOTE
    INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = g.ID_LANCAMENTO
    OUTER APPLY (SELECT SUM(x.VALOR_BAIXADO) AS VALOR_BAIXADO FROM FIN.Parcela x WITH (NOLOCK) WHERE x.ID_LANCAMENTO = l.ID_LANCAMENTO) p
    WHERE lt.ORIGEM = 'RECORRENTE'
      AND lt.DT_CRIACAO >= DATEADD(MONTH, -@Meses, SYSDATETIME())
    GROUP BY lt.ID_LOTE, lt.DESCRICAO, lt.DT_CRIACAO, lt.USUARIO_CRIACAO, lt.SITUACAO
    ORDER BY lt.ID_LOTE DESC;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Lote_Desfazer.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Lote_Desfazer]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Desfaz um lote do mês das ocorrências mensais (P02b): cancela
                (FIN.FIN_Lancamento_Cancelar, com o motivo) os lançamentos do
                lote que ainda não têm pagamento/recebimento; os que já têm
                ficam (e continuam valendo). Os meses desfeitos voltam a poder
                ser gerados. Lote sem nenhum lançamento valendo fica CANCELADO.
                @SomenteConferir = 1: só diz quantos sairiam e quantos ficam.
                Tudo-ou-nada (regra 16). Permissão: GERAR em FIN_OCORRENCIA e
                CANCELAR em Contas a pagar/receber (conferido no cancelamento).
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_DESFAZER, QTD_FICAM.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Lote_Desfazer]
    @IdUsuario        INT,
    @IdLote           BIGINT,
    @Motivo           NVARCHAR(400) = N'',
    @SomenteConferir  BIT           = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Lote_Desfazer]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @QtdSai INT = 0, @QtdFica INT = 0, @i INT = 1, @IdLanc BIGINT, @Falha NVARCHAR(400);
    DECLARE @Sai TABLE (ORDEM INT IDENTITY(1,1), ID_OCORRENCIA_GERACAO BIGINT, ID_LANCAMENTO BIGINT, CANCELADO BIT);
    DECLARE @R TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'GERAR') = 0
            SET @Recusa = N'Você não tem permissão para desfazer a geração das ocorrências mensais.';
        IF @Recusa = N'' AND NOT EXISTS (SELECT 1 FROM SIS.Lote lt WHERE lt.ID_LOTE = @IdLote AND lt.ORIGEM = 'RECORRENTE')
            SET @Recusa = N'Lote das ocorrências mensais não encontrado.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM SIS.Lote lt WHERE lt.ID_LOTE = @IdLote AND lt.SITUACAO = 'CANCELADO')
            SET @Recusa = N'Este lote já foi desfeito.';
        IF @Recusa = N'' AND @SomenteConferir = 0 AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo para desfazer o lote (pelo menos 5 letras).';
        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_DESFAZER, 0 AS QTD_FICAM;
            RETURN;
        END;

        INSERT INTO @Sai (ID_OCORRENCIA_GERACAO, ID_LANCAMENTO, CANCELADO)
        SELECT g.ID_OCORRENCIA_GERACAO, g.ID_LANCAMENTO, CAST(CASE WHEN l.SITUACAO = 'CANCELADO' THEN 1 ELSE 0 END AS BIT)
        FROM FIN.Ocorrencia_Geracao g
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO
        WHERE g.ID_LOTE = @IdLote AND g.SITUACAO = 'ATIVA'
          AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p CROSS APPLY FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) b WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO)
        ORDER BY g.ID_OCORRENCIA_GERACAO;
        SET @QtdSai = @@ROWCOUNT;
        SELECT @QtdFica = COUNT(*) FROM FIN.Ocorrencia_Geracao g WHERE g.ID_LOTE = @IdLote AND g.SITUACAO = 'ATIVA';
        SET @QtdFica = @QtdFica - @QtdSai;

        IF @SomenteConferir = 1 OR @QtdSai = 0
        BEGIN
            SELECT CAST(CASE WHEN @QtdSai > 0 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @QtdSai = 0 THEN N'Nada a desfazer: todos os lançamentos deste lote já têm pagamento ou recebimento.'
                             ELSE CAST(@QtdSai AS NVARCHAR(10)) + N' lançamento(s) serão cancelados'
                                + CASE WHEN @QtdFica > 0 THEN N'; ' + CAST(@QtdFica AS NVARCHAR(10)) + N' já têm pagamento ou recebimento e ficam.' ELSE N'.' END END
                        AS NVARCHAR(400)) AS MENSAGEM,
                   @QtdSai AS QTD_DESFAZER, @QtdFica AS QTD_FICAM;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        WHILE @i <= @QtdSai
        BEGIN
            SELECT @IdLanc = s.ID_LANCAMENTO FROM @Sai s WHERE s.ORDEM = @i AND s.CANCELADO = 0;
            IF @@ROWCOUNT = 1
            BEGIN
                DELETE FROM @R;
                INSERT INTO @R (SUCESSO, MENSAGEM, ID)
                EXEC FIN.FIN_Lancamento_Cancelar @IdUsuario = @IdUsuario, @IdLancamento = @IdLanc, @Motivo = @Motivo;
                IF @@TRANCOUNT = 0 OR XACT_STATE() <> 1 OR NOT EXISTS (SELECT 1 FROM @R WHERE SUCESSO = 1)
                BEGIN
                    SET @Falha = ISNULL((SELECT TOP 1 MENSAGEM FROM @R), N'O cancelamento foi recusado.');
                    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
                    SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Nada foi desfeito: ' + @Falha AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_DESFAZER, @QtdFica AS QTD_FICAM;
                    RETURN;
                END;
            END;
            SET @i += 1;
        END;

        UPDATE g SET g.SITUACAO = 'DESFEITA', g.DT_ALTERACAO = SYSDATETIME(), g.USUARIO_ALTERACAO = SIS.fn_SIS_Usuario_Login(@IdUsuario)
        FROM FIN.Ocorrencia_Geracao g INNER JOIN @Sai s ON s.ID_OCORRENCIA_GERACAO = g.ID_OCORRENCIA_GERACAO
        WHERE g.SITUACAO = 'ATIVA';

        UPDATE o
           SET o.ULTIMA_COMPETENCIA = CASE WHEN x.ULTIMA IS NULL THEN o.COMPETENCIA_ACCESS_ATE
                                           WHEN o.COMPETENCIA_ACCESS_ATE > x.ULTIMA THEN o.COMPETENCIA_ACCESS_ATE ELSE x.ULTIMA END,
               o.QTD_GERADAS        = ISNULL(x.QTD, 0)
        FROM FIN.Ocorrencia o
        OUTER APPLY (SELECT MAX(g.COMPETENCIA) AS ULTIMA, COUNT(g.ID_OCORRENCIA_GERACAO) AS QTD
                     FROM FIN.Ocorrencia_Geracao g WHERE g.ID_OCORRENCIA = o.ID_OCORRENCIA AND g.SITUACAO = 'ATIVA') x
        WHERE o.ID_OCORRENCIA IN (SELECT g.ID_OCORRENCIA FROM FIN.Ocorrencia_Geracao g WHERE g.ID_LOTE = @IdLote);

        IF @QtdFica = 0
            UPDATE SIS.Lote SET SITUACAO = 'CANCELADO', DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = SIS.fn_SIS_Usuario_Login(@IdUsuario)
            WHERE ID_LOTE = @IdLote AND SITUACAO <> 'CANCELADO';

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CAST(@QtdSai AS NVARCHAR(10)) + N' lançamento(s) cancelado(s); os meses podem ser gerados de novo.'
                    + CASE WHEN @QtdFica > 0 THEN N' ' + CAST(@QtdFica AS NVARCHAR(10)) + N' com pagamento ou recebimento ficaram.' ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM,
               @QtdSai AS QTD_DESFAZER, @QtdFica AS QTD_FICAM;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível desfazer o lote. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_DESFAZER, 0 AS QTD_FICAM;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Inclui (@IdLancamento NULL) ou altera um lançamento a pagar (P)
                ou a receber (R) com as suas parcelas (telas Contas a pagar e
                Contas a receber, etapa 04f). Tudo-ou-nada.
                @Parcelas: JSON [{"id":null|ID_PARCELA,"vencimento":"aaaa-mm-dd",
                "valor":100.00,"idContaPrevista":null}]; a numeração é refeita
                pela ordem de vencimento. Parcela existente fora da lista é
                retirada (só sem nenhuma baixa, nem estornada). Empresa vem do centro de custo.
                Proteções contra erro de digitação (P17), conferidas aqui e na
                prévia (@SomenteConferir = 1, usada por FIN_Lancamento_Conferir):
                  BLOQUEIO  não grava (fixos: parceiro/centro/conta inativos,
                            mês fechado de conta contábil, trava de datas sem a
                            permissão LANCAR_RETROATIVO; e as regras FIN_REGRA_*
                            com BLOQUEIO, CENTRO_ENCERRADO_BLOQUEIA = S);
                  MOTIVO    trava de datas para quem tem LANCAR_RETROATIVO:
                            grava só com @MotivoRetroativo;
                  AVISO     grava só se o código vier em @AvisosConfirmados
                            (lista separada por vírgula).
                Avisos confirmados e motivos ficam em SIS.Aviso_Confirmado.
                Em alteração, cada regra só olha o que mudou. Com baixa, ficam
                travados o parceiro, o valor total e as parcelas com baixa.
                Duplicidade de documento: só documento com número (no Access o
                campo também guardava textos como "Pis, Cofins e CSLL").
                @MarcarTipoParceiro = 1: marca o tipo Fornecedor (P) ou Cliente
                (R) no parceiro (resposta ao aviso TIPO_PARCEIRO).
                Permissão: INCLUIR ou ALTERAR em FIN_PAGAR / FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, PENDENTE (há avisos a
                confirmar ou motivo a informar) e AVISOS (JSON: codigo, nivel,
                mensagem, idReferencia, campo).
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (26/11/2026) - Etapa 04f2b: integração em branco vale COMPLETA (a API
                        manda texto vazio quando a ficha não informa).

    v1.2 (27/11/2026) - Etapa 04g4: só a baixa viva (não estornada) trava
                        parceiro, valor total e parcela (fn_FIN_Parcela_Baixa_Viva);
                        parcela só com baixa estornada muda, mas não sai.
    v1.3 (05/12/2026) - P02b2: lançamento gerado pelas ocorrências mensais
                        (ORIGEM = RECORRENTE) pode ser alterado na ficha; valor ou
                        vencimento mudado à mão marca o mês (ALTERADO_MANUAL em
                        FIN.Ocorrencia_Geracao) para o "Atualiza valor" não mexer.
  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = 2, @Tipo = 'P', @IdCentroCusto = 1, @IdPessoa = 1, @IdPlanoConta = 1,
    --      @DtEmissao = '2026-11-25', @ValorTotal = 100, @Parcelas = N'[{"vencimento":"2026-12-10","valor":100}]', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Gravar]
    @IdUsuario           INT,
    @IdLancamento        BIGINT          = NULL,
    @Tipo                CHAR(1)         = NULL,
    @IdCentroCusto       INT             = NULL,
    @IdPessoa            INT             = NULL,
    @IdPlanoConta        INT             = NULL,
    @IdHistoricoPadrao   INT             = NULL,
    @Documento           NVARCHAR(40)    = NULL,
    @DtEmissao           DATE            = NULL,
    @DtCompetencia       DATE            = NULL,
    @Historico           NVARCHAR(200)   = NULL,
    @Observacao          NVARCHAR(2000)  = NULL,
    @ValorTotal          DECIMAL(18,2)   = NULL,
    @Previsao            BIT             = 0,
    @Integracao          VARCHAR(12)     = NULL,
    @Parcelas            NVARCHAR(MAX)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @MotivoRetroativo    NVARCHAR(400)   = NULL,
    @MarcarTipoParceiro  BIT             = 0,
    @SomenteConferir     BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Item         VARCHAR(40);
    DECLARE @Hoje         DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Novo         BIT;
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @Nivel        VARCHAR(12);
    DECLARE @N            INT;
    DECLARE @Meses        INT;
    DECLARE @V            DECIMAL(18,6);
    DECLARE @Soma         DECIMAL(18,2);
    DECLARE @IdEmpresa    INT;
    DECLARE @TemBaixa     BIT = 0;
    DECLARE @PodeRetro    BIT = 0;
    DECLARE @IdTipoMarcar INT;
    DECLARE @IdTipoNA     INT;

    -- valores atuais (alteração)
    DECLARE @aTipo CHAR(1), @aCentro INT, @aPessoa INT, @aPlano INT, @aDocumento NVARCHAR(40), @aEmissao DATE,
            @aCompetencia DATE, @aValor DECIMAL(18,2), @aOrigem VARCHAR(15), @aSituacao VARCHAR(10), @aEmpresa INT;
    DECLARE @MudouPessoa BIT = 1, @MudouPlano BIT = 1, @MudouCentro BIT = 1, @MudouEmissao BIT = 1,
            @MudouCompetencia BIT = 1, @MudouValor BIT = 1, @MudouDocumento BIT = 1;

    DROP TABLE IF EXISTS #P;
    DROP TABLE IF EXISTS #Regra;
    CREATE TABLE #P (CHAVE INT NOT NULL, ID_PARCELA BIGINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL,
                     ID_CONTA_PREVISTA INT NULL, NUMERO SMALLINT NULL, MUDOU BIT NOT NULL DEFAULT (1));
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Novo               = CASE WHEN @IdLancamento IS NULL THEN 1 ELSE 0 END;
        SET @Documento          = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Historico          = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Observacao         = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Integracao         = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(LTRIM(RTRIM(@Integracao)), ''), 'COMPLETA'))));
        SET @Previsao           = ISNULL(@Previsao, 0);
        SET @MotivoRetroativo   = LTRIM(RTRIM(ISNULL(@MotivoRetroativo, N'')));
        SET @AvisosConfirmados  = UPPER(ISNULL(@AvisosConfirmados, N''));
        SET @MarcarTipoParceiro = ISNULL(@MarcarTipoParceiro, 0);
        SET @SomenteConferir    = ISNULL(@SomenteConferir, 0);

        ---------------------------------------------------------------------
        -- 1) Situação atual (alteração) e permissão
        ---------------------------------------------------------------------
        IF @Novo = 0
        BEGIN
            SELECT @aTipo = l.TIPO, @aCentro = l.ID_CENTRO_CUSTO, @aPessoa = l.ID_PESSOA, @aPlano = l.ID_PLANO_CONTA,
                   @aDocumento = l.DOCUMENTO, @aEmissao = l.DT_EMISSAO, @aCompetencia = l.DT_COMPETENCIA, @aValor = l.VALOR_TOTAL,
                   @aOrigem = l.ORIGEM, @aSituacao = l.SITUACAO, @aEmpresa = l.ID_EMPRESA
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento;

            IF @aTipo IS NULL
                SET @Recusa = N'Lançamento não encontrado.';
            ELSE
                SET @Tipo = @aTipo;

            -- só baixa viva (não estornada) trava o lançamento (04g4)
            IF EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
                SET @TemBaixa = 1;
        END;

        SET @Tipo = UPPER(ISNULL(@Tipo, ''));
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' WHEN 'R' THEN 'FIN_RECEBER' ELSE '' END;

        IF @Recusa = N'' AND @Item = ''
            SET @Recusa = N'Informe se o lançamento é a pagar ou a receber.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, CASE WHEN @Novo = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para ' + CASE WHEN @Novo = 1 THEN N'incluir' ELSE N'alterar' END
                        + N' contas a ' + CASE @Tipo WHEN 'P' THEN N'pagar.' ELSE N'receber.' END;
        IF @Recusa = N'' AND @Novo = 0 AND SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', @IdLancamento) = 1
            SET @Recusa = N'O lançamento está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).';
        IF @Recusa = N'' AND @Novo = 0 AND @aSituacao = 'CANCELADO'
            SET @Recusa = N'O lançamento está cancelado e não pode ser alterado.';
        IF @Recusa = N'' AND @Novo = 0 AND @aOrigem NOT IN ('MANUAL', 'MIGRACAO', 'RECORRENTE')
            SET @Recusa = N'Este lançamento foi gerado por outra rotina (' + CONVERT(NVARCHAR(15), @aOrigem) + N'): altere pela tela de origem.';

        ---------------------------------------------------------------------
        -- 2) Campos do documento
        ---------------------------------------------------------------------
        IF @Recusa = N'' AND @IdCentroCusto IS NULL AND (@Novo = 1 OR @aCentro IS NOT NULL)
            SET @Recusa = N'Escolha o centro de custo (obra ou setor).';
        IF @Recusa = N'' AND @IdPessoa IS NULL AND (@Novo = 1 OR @aPessoa IS NOT NULL)
            SET @Recusa = N'Escolha o parceiro (' + CASE @Tipo WHEN 'P' THEN N'fornecedor' ELSE N'cliente' END + N').';
        IF @Recusa = N'' AND @IdPlanoConta IS NULL AND (@Novo = 1 OR @aPlano IS NOT NULL)
            SET @Recusa = N'Escolha a conta do plano de contas.';
        IF @Recusa = N'' AND @DtEmissao IS NULL
            SET @Recusa = N'Informe a data de emissão do documento.';
        IF @Recusa = N'' AND @DtEmissao NOT BETWEEN '1990-01-01' AND '2099-12-31'
            SET @Recusa = N'Data de emissão inválida: confira o ano.';
        IF @Recusa = N'' AND ISNULL(@ValorTotal, 0) <= 0
            SET @Recusa = N'Informe o valor total (maior que zero).';
        IF @Recusa = N'' AND @Integracao NOT IN ('COMPLETA', 'SO_CONTABIL', 'NENHUMA')
            SET @Recusa = N'Integração inválida.';
        IF @Recusa = N'' AND @IdHistoricoPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM FIN.Historico_Padrao h WHERE h.ID_HISTORICO_PADRAO = @IdHistoricoPadrao AND h.ATIVO = 1)
            SET @Recusa = N'O histórico padrão escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdCentroCusto IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto)
            SET @Recusa = N'Centro de custo não encontrado.';
        IF @Recusa = N'' AND @IdPessoa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa)
            SET @Recusa = N'Parceiro não encontrado.';
        IF @Recusa = N'' AND @IdPlanoConta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta c WHERE c.ID_PLANO_CONTA = @IdPlanoConta)
            SET @Recusa = N'Conta do plano não encontrada.';

        IF @DtEmissao IS NOT NULL
            SET @DtCompetencia = DATEFROMPARTS(YEAR(ISNULL(@DtCompetencia, @DtEmissao)), MONTH(ISNULL(@DtCompetencia, @DtEmissao)), 1);
        SELECT @IdEmpresa = c.ID_EMPRESA FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto;
        SET @IdEmpresa = ISNULL(@IdEmpresa, @aEmpresa);
        IF @Recusa = N'' AND @IdEmpresa IS NULL
            SET @Recusa = N'Escolha o centro de custo (a empresa vem dele).';

        IF @Novo = 0
        BEGIN
            SET @MudouPessoa      = CASE WHEN ISNULL(@IdPessoa, 0)      = ISNULL(@aPessoa, 0)  THEN 0 ELSE 1 END;
            SET @MudouPlano       = CASE WHEN ISNULL(@IdPlanoConta, 0)  = ISNULL(@aPlano, 0)   THEN 0 ELSE 1 END;
            SET @MudouCentro      = CASE WHEN ISNULL(@IdCentroCusto, 0) = ISNULL(@aCentro, 0)  THEN 0 ELSE 1 END;
            SET @MudouEmissao     = CASE WHEN @DtEmissao = @aEmissao         THEN 0 ELSE 1 END;
            SET @MudouCompetencia = CASE WHEN @DtCompetencia = @aCompetencia THEN 0 ELSE 1 END;
            SET @MudouValor       = CASE WHEN @ValorTotal = @aValor          THEN 0 ELSE 1 END;
            SET @MudouDocumento   = CASE WHEN @Documento = ISNULL(@aDocumento, N'') COLLATE Latin1_General_CI_AI THEN 0 ELSE 1 END;
        END;

        IF @Recusa = N'' AND @TemBaixa = 1 AND @MudouPessoa = 1
            SET @Recusa = N'O lançamento já tem pagamento ou recebimento: o parceiro não pode mudar.';
        IF @Recusa = N'' AND @TemBaixa = 1 AND @MudouValor = 1
            SET @Recusa = N'O lançamento já tem pagamento ou recebimento: o valor total não pode mudar (ajuste só as parcelas em aberto).';

        ---------------------------------------------------------------------
        -- 3) Parcelas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Parcelas';
        IF @Recusa = N'' AND (ISNULL(@Parcelas, N'') = N'' OR ISJSON(@Parcelas) = 0)
            SET @Recusa = N'Informe ao menos uma parcela (use "Gerar parcelas").';

        IF @Recusa = N''
        BEGIN
            INSERT INTO #P (CHAVE, ID_PARCELA, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA)
            SELECT CONVERT(INT, k.[key]), j.id, TRY_CONVERT(DATE, j.vencimento, 23), j.valor, j.idContaPrevista
            FROM OPENJSON(@Parcelas) k
            CROSS APPLY OPENJSON(k.value) WITH (id BIGINT '$.id', vencimento VARCHAR(10) '$.vencimento',
                                                valor DECIMAL(18,2) '$.valor', idContaPrevista INT '$.idContaPrevista') j
            WHERE k.[type] = 5;

            SET @N    = (SELECT COUNT(*) FROM #P);
            SET @Soma = (SELECT ISNULL(SUM(x.VALOR), 0) FROM #P x);

            IF @N = 0
                SET @Recusa = N'Informe ao menos uma parcela (use "Gerar parcelas").';
            ELSE IF @N > 480
                SET @Recusa = N'No máximo 480 parcelas por lançamento.';
            ELSE IF EXISTS (SELECT 1 FROM #P WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO NOT BETWEEN '1990-01-01' AND '2099-12-31')
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), CHAVE + 1) FROM #P
                                              WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO NOT BETWEEN '1990-01-01' AND '2099-12-31' ORDER BY CHAVE)
                            + N': informe um vencimento válido.';
            ELSE IF EXISTS (SELECT 1 FROM #P WHERE ISNULL(VALOR, 0) <= 0)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), CHAVE + 1) FROM #P WHERE ISNULL(VALOR, 0) <= 0 ORDER BY CHAVE)
                            + N': informe um valor maior que zero.';
            ELSE IF @Soma <> @ValorTotal
                SET @Recusa = N'A soma das parcelas (' + SIS.fn_SIS_Formatar_Moeda(@Soma)
                            + N') é diferente do valor total (' + SIS.fn_SIS_Formatar_Moeda(@ValorTotal) + N').';
            ELSE IF EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA IS NOT NULL
                              AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = x.ID_PARCELA AND p.ID_LANCAMENTO = ISNULL(@IdLancamento, 0)))
                SET @Recusa = N'Parcela de outro lançamento na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT x.ID_PARCELA FROM #P x WHERE x.ID_PARCELA IS NOT NULL GROUP BY x.ID_PARCELA HAVING COUNT(*) > 1)
                SET @Recusa = N'Parcela repetida na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT 1 FROM #P x WHERE x.ID_CONTA_PREVISTA IS NOT NULL
                              AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = x.ID_CONTA_PREVISTA AND c.DT_EXCLUSAO IS NULL
                                                AND (c.ATIVO = 1 OR EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = x.ID_PARCELA AND p.ID_CONTA_PREVISTA = c.ID_CONTA))))
                SET @Recusa = N'A conta bancária prevista de uma parcela não existe ou está desativada.';
        END;

        IF @Recusa = N'' AND @Novo = 0
        BEGIN
            UPDATE x
               SET x.MUDOU = CASE WHEN p.DT_VENCIMENTO = x.DT_VENCIMENTO AND p.VALOR = x.VALOR THEN 0 ELSE 1 END
            FROM #P x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = x.ID_PARCELA;

            -- parcelas com baixa viva: não mudam e não saem
            IF EXISTS (SELECT 1 FROM FIN.Parcela p
                       WHERE p.ID_LANCAMENTO = @IdLancamento
                         AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA))
                         AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA AND x.MUDOU = 0))
                SET @Recusa = N'Parcela com pagamento ou recebimento não pode mudar de vencimento ou valor, nem ser retirada.';
            -- parcela só com baixa estornada: pode mudar, mas não sai (guarda o histórico)
            ELSE IF EXISTS (SELECT 1 FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO = @IdLancamento
                              AND EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA)
                              AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA))
                SET @Recusa = N'Parcela com baixa estornada não pode ser retirada (guarda o histórico); mude o vencimento ou o valor dela.';
        END;

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
                   CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        WITH n AS (SELECT x.NUMERO, ROW_NUMBER() OVER (ORDER BY x.DT_VENCIMENTO, x.CHAVE) AS NOVO FROM #P x)
        UPDATE n SET n.NUMERO = n.NOVO;

        ---------------------------------------------------------------------
        -- 4) Regras (P17)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';
        SET @PodeRetro = SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO');

        -- cadastros inativos (bloqueio fixo)
        IF @MudouPessoa = 1 AND @IdPessoa IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND (p.ATIVO = 0 OR p.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('PARCEIRO_INATIVO', 'BLOQUEIO', N'O parceiro escolhido está desativado ou na lixeira.', 'idPessoa');
        IF @MudouCentro = 1 AND @IdCentroCusto IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND (c.ATIVO = 0 OR c.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CENTRO_INATIVO', 'BLOQUEIO', N'O centro de custo escolhido está desativado ou na lixeira.', 'idCentroCusto');
        IF @MudouPlano = 1 AND @IdPlanoConta IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta c ON c.ID_PLANO_CONTA = v.ID_PLANO_CONTA
                       WHERE v.ID_PLANO_CONTA = @IdPlanoConta AND (v.ATIVO_EFETIVO = 0 OR c.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta do plano escolhida está desativada ou na lixeira.', 'idPlanoConta');

        -- centro de custo encerrado
        IF (@MudouCentro = 1 OR @MudouEmissao = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'CENTRO_ENCERRADO', CASE WHEN ISNULL(SIS.fn_SIS_Parametro_SN('CENTRO_ENCERRADO_BLOQUEIA'), 1) = 1 THEN 'BLOQUEIO' ELSE 'AVISO' END,
                   N'O centro de custo ' + CONVERT(NVARCHAR(20), c.CODIGO) + N' foi encerrado em ' + CONVERT(NVARCHAR(10), c.DT_ENCERRAMENTO, 103) + N'.', 'idCentroCusto'
            FROM CAD.Centro_Custo c
            WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND c.DT_ENCERRAMENTO <= @DtEmissao;

        -- mês fechado (só conta contábil; olha o mês novo e, na alteração, o atual)
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES))
               + N' está fechado para a empresa ' + ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) + N' (conta contábil).', 'dtCompetencia'
        FROM (SELECT @IdEmpresa AS EMP, @DtCompetencia AS MES, @IdPlanoConta AS PLANO
              UNION ALL SELECT @aEmpresa, @aCompetencia, @aPlano WHERE @Novo = 0) x
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = x.EMP AND m.MES = x.MES AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = x.PLANO AND pc.CONTABIL = 1
        INNER JOIN CAD.Empresa e      ON e.ID_EMPRESA = x.EMP
        ORDER BY m.MES;

        -- trava de datas (bloqueio, ou motivo para quem tem LANCAR_RETROATIVO)
        IF @MudouEmissao = 1 AND FIN.fn_FIN_Data_Recusa('EMISSAO', @DtEmissao) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_EMISSAO', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END, FIN.fn_FIN_Data_Recusa('EMISSAO', @DtEmissao), 'dtEmissao');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'DATA_VENCIMENTO', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
               N'Parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N': ' + FIN.fn_FIN_Data_Recusa('VENCIMENTO', x.DT_VENCIMENTO), 'parcelas'
        FROM #P x
        WHERE x.MUDOU = 1 AND FIN.fn_FIN_Data_Recusa('VENCIMENTO', x.DT_VENCIMENTO) <> N''
        ORDER BY x.NUMERO;

        -- data a confirmar (dentro do permitido, mas distante de hoje)
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_DATA_AVISO_DIAS'), 3);
        IF @MudouEmissao = 1 AND ABS(DATEDIFF(DAY, @Hoje, @DtEmissao)) > @N AND NOT EXISTS (SELECT 1 FROM #Regra WHERE CODIGO = 'DATA_EMISSAO')
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_CONFIRMAR', 'AVISO', N'Confirma a data de emissão ' + CONVERT(NVARCHAR(10), @DtEmissao, 103) + N'?', 'dtEmissao');
        IF NOT EXISTS (SELECT 1 FROM #Regra WHERE CODIGO IN ('DATA_VENCIMENTO', 'DATA_CONFIRMAR'))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'DATA_CONFIRMAR', 'AVISO',
                   N'Confirma o vencimento ' + CONVERT(NVARCHAR(10), x.DT_VENCIMENTO, 103) + N' (parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N', já passado)?', 'parcelas'
            FROM #P x
            WHERE x.MUDOU = 1 AND x.DT_VENCIMENTO < DATEADD(DAY, -@N, @Hoje)
            ORDER BY x.NUMERO;

        -- vencimento antes da emissão
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_VENC_ANTES_EMISSAO');
        IF @Nivel <> 'NAO'
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'VENC_ANTES_EMISSAO', @Nivel,
                   N'A parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N' vence em ' + CONVERT(NVARCHAR(10), x.DT_VENCIMENTO, 103)
                   + N', antes da emissão (' + CONVERT(NVARCHAR(10), @DtEmissao, 103) + N').', 'parcelas'
            FROM #P x
            WHERE (x.MUDOU = 1 OR @MudouEmissao = 1) AND x.DT_VENCIMENTO < @DtEmissao
            ORDER BY x.NUMERO;

        -- competência distante da emissão
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_COMPETENCIA_DISTANTE');
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_COMPETENCIA_MESES'), 3);
        SET @Meses = ABS(DATEDIFF(MONTH, @DtEmissao, @DtCompetencia));
        IF @Nivel <> 'NAO' AND (@MudouEmissao = 1 OR @MudouCompetencia = 1) AND @Meses > @N
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('COMPETENCIA_DISTANTE', @Nivel,
                    N'A competência ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(@DtCompetencia)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(@DtCompetencia))
                    + N' está a ' + CONVERT(NVARCHAR(5), @Meses) + N' meses da emissão.', 'dtCompetencia');

        -- mesmo parceiro e mesmo documento (só documento com número)
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO');
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL AND @Documento LIKE N'%[0-9]%' AND (@MudouDocumento = 1 OR @MudouPessoa = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT TOP 1 'DUPLIC_DOCUMENTO', @Nivel,
                   N'O documento ' + l.DOCUMENTO + N' deste parceiro já foi lançado (nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO)
                   + N', emissão ' + CONVERT(NVARCHAR(10), l.DT_EMISSAO, 103) + N', ' + SIS.fn_SIS_Formatar_Moeda(l.VALOR_TOTAL) + N').',
                   l.ID_LANCAMENTO, 'documento'
            FROM FIN.Lancamento l WITH (NOLOCK)
            WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
              AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
            ORDER BY l.DT_EMISSAO DESC, l.ID_LANCAMENTO DESC;

        -- possível duplicidade: mesmo parceiro, mesmo valor de parcela, vencimento próximo
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_VALOR');
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_DUPLIC_VALOR_DIAS'), 5);
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT TOP 1 'DUPLIC_VALOR', @Nivel,
                   N'Possível duplicidade: o lançamento nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO) + N' deste parceiro tem parcela de '
                   + SIS.fn_SIS_Formatar_Moeda(p.VALOR) + N' com vencimento em ' + CONVERT(NVARCHAR(10), p.DT_VENCIMENTO, 103) + N'.',
                   l.ID_LANCAMENTO, 'parcelas'
            FROM #P x
            INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.VALOR = x.VALOR AND p.SITUACAO <> 'CANCELADA'
                                                     AND p.DT_VENCIMENTO BETWEEN DATEADD(DAY, -@N, x.DT_VENCIMENTO) AND DATEADD(DAY, @N, x.DT_VENCIMENTO)
            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE (x.MUDOU = 1 OR @MudouPessoa = 1)
              AND l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
              AND NOT EXISTS (SELECT 1 FROM #Regra r WHERE r.CODIGO = 'DUPLIC_DOCUMENTO' AND r.ID_REFERENCIA = l.ID_LANCAMENTO)
            ORDER BY ABS(DATEDIFF(DAY, x.DT_VENCIMENTO, p.DT_VENCIMENTO)), l.ID_LANCAMENTO DESC;

        -- valor fora do padrão (média do mesmo parceiro e conta do plano)
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_VALOR_FORA_PADRAO');
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL AND @IdPlanoConta IS NOT NULL AND (@MudouValor = 1 OR @MudouPessoa = 1 OR @MudouPlano = 1)
        BEGIN
            SET @V     = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_VALOR_FORA_PADRAO_VEZES'), 3);
            SET @N     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_VALOR_FORA_PADRAO_MIN_HIST'), 3);
            SET @Meses = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_VALOR_FORA_PADRAO_MESES'), 12);
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'VALOR_FORA_PADRAO', @Nivel,
                   N'O valor ' + SIS.fn_SIS_Formatar_Moeda(@ValorTotal) + N' é ' + CONVERT(NVARCHAR(20), CAST(ROUND(@ValorTotal / NULLIF(h.MEDIA, 0), 1) AS DECIMAL(18,1)))
                   + N' vezes a média (' + SIS.fn_SIS_Formatar_Moeda(CAST(h.MEDIA AS DECIMAL(18,2))) + N') dos últimos ' + CONVERT(NVARCHAR(10), h.QTD)
                   + N' lançamentos deste parceiro nesta conta.', 'valorTotal'
            FROM (SELECT COUNT(*) AS QTD, AVG(l.VALOR_TOTAL) AS MEDIA
                  FROM FIN.Lancamento l WITH (NOLOCK)
                  WHERE l.ID_PESSOA = @IdPessoa AND l.ID_PLANO_CONTA = @IdPlanoConta AND l.TIPO = @Tipo
                    AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
                    AND l.DT_EMISSAO >= DATEADD(MONTH, -@Meses, @DtEmissao)
                    AND l.DT_EMISSAO <= @DtEmissao) h
            WHERE h.QTD >= @N AND h.MEDIA > 0 AND @ValorTotal > h.MEDIA * @V;
        END;

        -- parceiro sem o tipo Fornecedor / Cliente
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_PARCEIRO');
        IF @Nivel <> 'NAO' AND @MudouPessoa = 1 AND @MarcarTipoParceiro = 0
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0)))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('TIPO_PARCEIRO', @Nivel, N'O parceiro não está marcado como ' + CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END + N'.', 'idPessoa');

        -- conta de receita no a pagar, ou de despesa no a receber
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_CONTA');
        IF @Nivel <> 'NAO' AND @MudouPlano = 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'TIPO_CONTA', @Nivel,
                   N'A conta ' + CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO + N' é de ' + CASE v.TIPO WHEN 'RECEITA' THEN N'receita' ELSE N'despesa' END
                   + N' e o lançamento é a ' + CASE @Tipo WHEN 'P' THEN N'pagar.' ELSE N'receber.' END, 'idPlanoConta'
            FROM CAD.vw_CAD_Plano_Conta v
            WHERE v.ID_PLANO_CONTA = @IdPlanoConta AND ((@Tipo = 'P' AND v.TIPO = 'RECEITA') OR (@Tipo = 'R' AND v.TIPO = 'DESPESA'));

        ---------------------------------------------------------------------
        -- 5) Resultado das regras
        ---------------------------------------------------------------------
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
                   CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF (EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@MotivoRetroativo) < 5)
           OR EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Pendente = 0 THEN N'Nada a confirmar.'
                             WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@MotivoRetroativo) < 5
                                  THEN N'Data fora da trava de datas: informe o motivo para gravar.'
                             ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM,
                   @IdLancamento AS ID, @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- 6) Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @N = (SELECT COUNT(*) FROM #P);
        SELECT @IdTipoMarcar = t.ID_PARCEIRO_TIPO FROM CAD.Parceiro_Tipo t WHERE t.CODIGO = CASE @Tipo WHEN 'P' THEN 'FORNECEDOR' ELSE 'CLIENTE' END;
        SELECT @IdTipoNA = t.ID_PARCEIRO_TIPO FROM CAD.Parceiro_Tipo t WHERE t.CODIGO = 'NA';

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        -- duplicidade de documento conferida de novo com trava (regra 22)
        IF FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO') = 'BLOQUEIO' AND @IdPessoa IS NOT NULL AND @Documento LIKE N'%[0-9]%'
           AND (@MudouDocumento = 1 OR @MudouPessoa = 1)
           AND EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (UPDLOCK, HOLDLOCK)
                       WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
                         AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0))
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este documento deste parceiro acabou de ser lançado por outra pessoa.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @Novo = 1
        BEGIN
            INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, DOCUMENTO,
                                        DT_EMISSAO, DT_COMPETENCIA, HISTORICO, OBSERVACAO, VALOR_TOTAL, ORIGEM, SITUACAO, PREVISAO,
                                        INTEGRACAO, USUARIO_CRIACAO)
            VALUES (@Tipo, @IdEmpresa, @IdCentroCusto, @IdPessoa, @IdPlanoConta, @IdHistoricoPadrao, ISNULL(@Documento, N''),
                    @DtEmissao, @DtCompetencia, ISNULL(@Historico, N''), ISNULL(@Observacao, N''), ISNULL(@ValorTotal, 0), 'MANUAL', 'ATIVO',
                    ISNULL(@Previsao, 0), ISNULL(@Integracao, 'COMPLETA'), ISNULL(@Usuario, N'sistema'));
            SET @IdLancamento = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE l
               SET l.ID_EMPRESA = @IdEmpresa, l.ID_CENTRO_CUSTO = @IdCentroCusto, l.ID_PESSOA = @IdPessoa, l.ID_PLANO_CONTA = @IdPlanoConta,
                   l.ID_HISTORICO_PADRAO = @IdHistoricoPadrao, l.DOCUMENTO = ISNULL(@Documento, N''), l.DT_EMISSAO = @DtEmissao,
                   l.DT_COMPETENCIA = @DtCompetencia, l.HISTORICO = ISNULL(@Historico, N''), l.OBSERVACAO = ISNULL(@Observacao, N''),
                   l.VALOR_TOTAL = ISNULL(@ValorTotal, 0), l.PREVISAO = ISNULL(@Previsao, 0), l.INTEGRACAO = ISNULL(@Integracao, 'COMPLETA'),
                   l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento;

        -- parcelas: retira as que saíram (sem baixa), acerta as que ficaram, inclui as novas
        DELETE p
        FROM FIN.Parcela p
        WHERE p.ID_LANCAMENTO = @IdLancamento
          AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA)
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA);

        UPDATE p
           SET p.NUMERO = x.NUMERO, p.QTD_PARCELAS = @N, p.DT_VENCIMENTO = x.DT_VENCIMENTO, p.VALOR = x.VALOR,
               p.ID_CONTA_PREVISTA = x.ID_CONTA_PREVISTA,
               p.SITUACAO = CASE WHEN p.SITUACAO = 'CANCELADA' THEN p.SITUACAO
                                 WHEN p.VALOR_BAIXADO = 0 THEN 'ABERTA'
                                 WHEN p.VALOR_BAIXADO >= x.VALOR THEN 'PAGA' ELSE 'PARCIAL' END,
               p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela p
        INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA
        WHERE p.NUMERO <> x.NUMERO OR p.QTD_PARCELAS <> @N OR p.DT_VENCIMENTO <> x.DT_VENCIMENTO OR p.VALOR <> x.VALOR
           OR ISNULL(p.ID_CONTA_PREVISTA, 0) <> ISNULL(x.ID_CONTA_PREVISTA, 0);

        INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR, SITUACAO, ID_CONTA_PREVISTA, USUARIO_CRIACAO)
        SELECT @IdLancamento, ISNULL(x.NUMERO, 1), @N, x.DT_VENCIMENTO, ISNULL(x.VALOR, 0), 'ABERTA', x.ID_CONTA_PREVISTA, ISNULL(@Usuario, N'sistema')
        FROM #P x
        WHERE x.ID_PARCELA IS NULL;

        -- marcar o tipo Fornecedor / Cliente no parceiro (resposta ao aviso)
        IF @MarcarTipoParceiro = 1 AND @IdPessoa IS NOT NULL AND @IdTipoMarcar IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0)))
        BEGIN
            UPDATE pt SET pt.ATIVO = 1, pt.DT_ALTERACAO = SYSDATETIME(), pt.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa_Tipo pt
            WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoMarcar AND pt.ATIVO = 0;

            INSERT INTO CAD.Pessoa_Tipo (ID_PESSOA, ID_PARCEIRO_TIPO, ATIVO, USUARIO_CRIACAO)
            SELECT @IdPessoa, @IdTipoMarcar, 1, ISNULL(@Usuario, N'sistema')
            WHERE NOT EXISTS (SELECT 1 FROM CAD.Pessoa_Tipo pt WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoMarcar);

            UPDATE pt SET pt.ATIVO = 0, pt.DT_ALTERACAO = SYSDATETIME(), pt.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa_Tipo pt
            WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoNA AND pt.ATIVO = 1;

            UPDATE p
               SET p.FORNECEDOR = CASE WHEN @Tipo = 'P' THEN 1 ELSE p.FORNECEDOR END,
                   p.CLIENTE    = CASE WHEN @Tipo = 'R' THEN 1 ELSE p.CLIENTE END,
                   p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa p
            WHERE p.ID_PESSOA = @IdPessoa;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            VALUES (N'FIN.Lancamento', @IdLancamento, 'TIPO_PARCEIRO', 'AVISO',
                    N'Tipo ' + CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END + N' marcado no parceiro.', N'', @IdUsuario, ISNULL(@Usuario, N'sistema'));
        END;

        -- avisos confirmados e motivo da trava de datas
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Lancamento', @IdLancamento, r.CODIGO, r.NIVEL, r.MENSAGEM,
               CASE WHEN r.NIVEL = 'MOTIVO' THEN ISNULL(@MotivoRetroativo, N'') ELSE N'' END, r.ID_REFERENCIA, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r
        WHERE r.NIVEL IN ('AVISO', 'MOTIVO');

        -- P02b2: mês gerado por ocorrência mensal com valor ou vencimento mudado à mão
        -- deixa de ser atualizado pelo "Atualiza valor" (decisão do Celso, 05/12/2026)
        IF @Novo = 0
            UPDATE g
               SET g.ALTERADO_MANUAL = 1, g.DT_ALTERACAO = SYSDATETIME(), g.USUARIO_ALTERACAO = ISNULL(@Usuario, N'sistema')
            FROM FIN.Ocorrencia_Geracao g
            WHERE g.ID_LANCAMENTO = @IdLancamento
              AND g.SITUACAO = 'ATIVA'
              AND g.ALTERADO_MANUAL = 0
              AND (   (SELECT COUNT(*) FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA') <> 1
                   OR EXISTS (SELECT 1 FROM FIN.Parcela p
                              WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA'
                                AND (p.VALOR <> g.VALOR_GERADO OR p.DT_VENCIMENTO <> g.DT_VENCIMENTO_GERADO)));

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Lançamento gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
               CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #P;
        DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        DROP TABLE IF EXISTS #P;
        DROP TABLE IF EXISTS #Regra;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o lançamento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.tg_FIN_Baixa_Ocorrencia.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[tg_FIN_Baixa_Ocorrencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : "Atualiza valor" das ocorrências mensais (P02b2; pedido do Celso
                e decisões de 05/12/2026). Quando o lançamento gerado por uma
                ocorrência com ATUALIZA_VALOR = 1 recebe uma baixa ("confirmado")
                e é o mês MAIS RECENTE dela com baixa:
                  1) o valor da ocorrência passa a ser o VALOR DO DOCUMENTO desse
                     lançamento (VALOR_TOTAL, sem juros, multa ou desconto);
                  2) os meses SEGUINTES já gerados dessa ocorrência, ainda em
                     aberto (sem baixa viva, uma parcela, mês não fechado) e que
                     ninguém alterou à mão (ALTERADO_MANUAL = 0), recebem o
                     valor novo (lançamento, parcela e VALOR_GERADO).
                Vale para qualquer caminho de baixa (tela, conciliação, retorno
                do banco). Estorno não mexe em nada. Só age em lançamento
                RECORRENTE (a migração e os manuais não são afetados).
                Automação de integridade: erro registra e relança (regra 18).

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [FIN].[tg_FIN_Baixa_Ocorrencia]
ON [FIN].[Baixa]
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NULL AND i.VALOR_PRINCIPAL > 0) RETURN;

    DECLARE @Usuario NVARCHAR(100) = ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME());

    BEGIN TRY
        DROP TABLE IF EXISTS #Conf;

        -- Confirmações: o mês mais recente de cada ocorrência que recebeu baixa agora
        SELECT x.ID_OCORRENCIA, x.COMPETENCIA, x.VALOR
        INTO #Conf
        FROM (SELECT g.ID_OCORRENCIA, g.COMPETENCIA, l.VALOR_TOTAL AS VALOR,
                     ROW_NUMBER() OVER (PARTITION BY g.ID_OCORRENCIA ORDER BY g.COMPETENCIA DESC) AS RN
              FROM (SELECT DISTINCT i.ID_PARCELA FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NULL AND i.VALOR_PRINCIPAL > 0) b
              INNER JOIN FIN.Parcela p            ON p.ID_PARCELA = b.ID_PARCELA
              INNER JOIN FIN.Lancamento l         ON l.ID_LANCAMENTO = p.ID_LANCAMENTO AND l.ORIGEM = 'RECORRENTE' AND l.SITUACAO = 'ATIVO'
              INNER JOIN FIN.Ocorrencia_Geracao g ON g.ID_LANCAMENTO = l.ID_LANCAMENTO AND g.SITUACAO = 'ATIVA'
              INNER JOIN FIN.Ocorrencia o         ON o.ID_OCORRENCIA = g.ID_OCORRENCIA AND o.ATUALIZA_VALOR = 1 AND o.SITUACAO <> 'ENCERRADA'
              WHERE NOT EXISTS (SELECT 1
                                FROM FIN.Ocorrencia_Geracao g2
                                INNER JOIN FIN.Parcela p2 ON p2.ID_LANCAMENTO = g2.ID_LANCAMENTO
                                WHERE g2.ID_OCORRENCIA = g.ID_OCORRENCIA AND g2.SITUACAO = 'ATIVA'
                                  AND g2.COMPETENCIA > g.COMPETENCIA AND p2.VALOR_BAIXADO > 0)) x
        WHERE x.RN = 1;

        IF NOT EXISTS (SELECT 1 FROM #Conf) BEGIN DROP TABLE IF EXISTS #Conf; RETURN; END;

        -- 1) Valor da ocorrência (só o que muda)
        UPDATE o
           SET o.VALOR = c.VALOR, o.DT_ALTERACAO = SYSDATETIME(), o.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Ocorrencia o
        INNER JOIN #Conf c ON c.ID_OCORRENCIA = o.ID_OCORRENCIA
        WHERE o.VALOR <> c.VALOR AND c.VALOR > 0;

        -- 2) Meses seguintes ainda em aberto e não alterados à mão
        DROP TABLE IF EXISTS #Atual;
        SELECT g.ID_OCORRENCIA_GERACAO, g.ID_LANCAMENTO, c.VALOR
        INTO #Atual
        FROM #Conf c
        INNER JOIN FIN.Ocorrencia_Geracao g ON g.ID_OCORRENCIA = c.ID_OCORRENCIA AND g.SITUACAO = 'ATIVA'
                                           AND g.COMPETENCIA > c.COMPETENCIA AND g.ALTERADO_MANUAL = 0
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO AND l.SITUACAO = 'ATIVO'
        WHERE c.VALOR > 0
          AND l.VALOR_TOTAL <> c.VALOR
          AND (SELECT COUNT(*) FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA') = 1
          AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p CROSS APPLY FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) bv WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO)
          AND NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1);

        IF EXISTS (SELECT 1 FROM #Atual)
        BEGIN
            UPDATE l SET l.VALOR_TOTAL = a.VALOR, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l INNER JOIN #Atual a ON a.ID_LANCAMENTO = l.ID_LANCAMENTO
            WHERE l.VALOR_TOTAL <> a.VALOR;

            UPDATE p SET p.VALOR = a.VALOR, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela p INNER JOIN #Atual a ON a.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE p.SITUACAO <> 'CANCELADA' AND p.VALOR <> a.VALOR;

            UPDATE g SET g.VALOR_GERADO = a.VALOR, g.DT_ALTERACAO = SYSDATETIME(), g.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Ocorrencia_Geracao g INNER JOIN #Atual a ON a.ID_OCORRENCIA_GERACAO = g.ID_OCORRENCIA_GERACAO
            WHERE g.VALOR_GERADO <> a.VALOR;
        END;

        DROP TABLE IF EXISTS #Atual;
        DROP TABLE IF EXISTS #Conf;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[FIN].[tg_FIN_Baixa_Ocorrencia]', N'Atualiza valor', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Acao.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Acao]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Ações que as telas podem ter. Só insere o que falta
                (regra 39). Ação nova de um módulo futuro entra aqui.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02b).
    v1.1 (16/11/2026) - Ação EXECUTAR (rotinas e comandos; etapa 02d).
    v1.2 (20/11/2026) - Ação RESTAURAR (restauração de backup pela tela; etapa 03d2).
    v1.3 (22/11/2026) - Etapa 04b (P20): DESATIVAR (o antigo "Excluir", que só
                        desativava), DESFAZER (pelo histórico), RECUPERAR e
                        ESVAZIAR (lixeira); EXCLUIR passa a mandar para a
                        lixeira (nome acertado).
    v1.4 (25/11/2026) - Etapa 04f: LANCAR_RETROATIVO (lançar fora da trava de
                        datas do financeiro, com motivo; decisão de 18/11/2026).
    v1.5 (26/11/2026) - Etapa 04f2c (P27): PENDENCIA (incluir, resolver e
                        reabrir pendências dos lançamentos).
    v1.6 (26/11/2026) - Etapa 04g: LIBERAR_PENDENCIA (baixar parcela com
                        pendência que bloqueia, com justificativa) e
                        DESCONTO_LIMITE (desconto na baixa acima do
                        limite do parâmetro, com motivo).
    v1.7 (27/11/2026) - Etapa 04g2: AJUSTE_CAIXA (gerar o movimento de
                        ajuste da diferença no fechamento de caixa).
    v1.8 (27/11/2026) - Etapa 04h1 (P04): VER_TOTAIS (ver os totais D/C/Saldo
                        e o saldo previsto na tela inicial).
    v1.9 (05/12/2026) - P02b: GERAR (gerar e desfazer os lotes das ocorrências
                        mensais).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Acao (CODIGO, NOME, ORDEM)
SELECT v.CODIGO, v.NOME, v.ORDEM
FROM (VALUES
        (CAST('VER' AS VARCHAR(20)), CAST(N'Ver / consultar' AS NVARCHAR(60)), CAST(10 AS SMALLINT)),
        ('INCLUIR',          N'Incluir',                     20),
        ('ALTERAR',          N'Alterar',                     30),
        ('EXCLUIR',          N'Excluir / cancelar registro', 40),
        ('EXPORTAR',         N'Exportar para Excel',         50),
        ('IMPORTAR',         N'Importar arquivo',            60),
        ('BAIXAR',           N'Baixar (pagar/receber)',      70),
        ('ESTORNAR',         N'Estornar',                    80),
        ('CANCELAR',         N'Cancelar (contrato, boleto)', 90),
        ('REABRIR',          N'Reabrir (mês, contrato)',    100),
        ('APROVAR',          N'Aprovar',                    110),
        ('ENVIAR',           N'Enviar (e-mail, remessa)',   120),
        ('DESBLOQUEAR',      N'Desbloquear usuário',        130),
        ('REDEFINIR_SENHA',  N'Definir senha provisória',   140),
        ('EXECUTAR',         N'Executar (rotina, comando)', 150),
        ('RESTAURAR',        N'Restaurar backup do banco',  160),
        ('DESATIVAR',        N'Desativar / reativar',        45),
        ('DESFAZER',         N'Desfazer pelo histórico',    170),
        ('RECUPERAR',        N'Recuperar da lixeira',       180),
        ('ESVAZIAR',         N'Esvaziar a lixeira (apagar de vez)', 190),
        ('LANCAR_RETROATIVO', N'Lançar fora da trava de datas (com motivo)', 200),
        ('PENDENCIA',        N'Pendências (incluir, resolver, reabrir)', 210),
        ('LIBERAR_PENDENCIA', N'Baixar com pendência que bloqueia (com justificativa)', 220),
        ('DESCONTO_LIMITE', N'Desconto na baixa acima do limite (com motivo)', 230),
        ('AJUSTE_CAIXA',     N'Ajustar a diferença no fechamento de caixa', 240),
        ('VER_TOTAIS',       N'Ver totais e saldos (tela inicial)', 250),
        ('GERAR',            N'Gerar (ocorrências mensais, lotes)', 260)
     ) v (CODIGO, NOME, ORDEM)
WHERE NOT EXISTS (SELECT 1 FROM SIS.Acao a WHERE a.CODIGO = v.CODIGO);
GO

UPDATE a
   SET a.NOME = N'Excluir (vai para a lixeira) / cancelar', a.DT_ALTERACAO = SYSDATETIME(), a.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Acao a
WHERE a.CODIGO = 'EXCLUIR' AND a.NOME = N'Excluir / cancelar registro';
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Item.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Item] e [SIS].[Item_Acao] do módulo FIN
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 17/11/2026
  Descrição   : Tela "Arquivo morto" (só consulta: VER e EXPORTAR, sem incluir,
                alterar ou excluir). Nasce DESABILITADA, como toda tela de módulo
                novo. As telas de lançamento, baixa e conciliação entram na fase 4.

  Changelog:
    v1.0 (17/11/2026) - Criação (etapa 03c).
    v1.1 (25/11/2026) - Etapa 04f: telas "Contas a pagar" (FIN_PAGAR) e
                        "Contas a receber" (FIN_RECEBER), mesma tela com o tipo
                        no endereço, permissões separadas; nascem desabilitadas.
    v1.2 (26/11/2026) - Etapa 04f2c (P27): tela "Tipos de pendência"
                        (FIN_PENDENCIA_TIPO, nasce desabilitada); ação PENDENCIA
                        nas telas de pagar e receber, dada (só quando nasce) a
                        quem já tinha ALTERAR; FIN.Lancamento_Pendencia nas
                        tabelas das duas telas.
    v1.3 (26/11/2026) - Etapa 04g: ações BAIXAR e ESTORNAR nas telas de
                        pagar e receber, dadas (só quando nascem) a quem já
                        tinha ALTERAR; LIBERAR_PENDENCIA e
                        DESCONTO_LIMITE nascem sem ninguém (os
                        administradores dão pela tela Perfis e permissões);
                        FIN.Baixa nas tabelas das duas telas.
    v1.4 (27/11/2026) - Etapa 04g2: telas do módulo Bancos "Transferências"
                        (BANCO_TRANSFERENCIA), "Extrato e saldos"
                        (BANCO_EXTRATO) e "Fechamento de caixa"
                        (BANCO_CAIXA), nascem desabilitadas. Ações do dia a
                        dia (ver, incluir, estornar, exportar, fechar o
                        caixa) dadas, só quando nascem, a quem já tinha
                        ALTERAR em Contas a pagar; LANCAR_RETROATIVO,
                        REABRIR e AJUSTE_CAIXA nascem sem ninguém.
    v1.5 (27/11/2026) - Etapa 04h1 (P03, P04): tela "Agenda financeira"
                        (FIN_AGENDA = a tela inicial, index.html), nasce
                        desabilitada, com VER, EXPORTAR e VER_TOTAIS. Só
                        quando nascem: VER para quem já via Contas a pagar
                        ou a receber e EXPORTAR para quem já exportava
                        numa delas (perfil e permissão individual);
                        VER_TOTAIS nasce sem ninguém (P04: dada pelos
                        administradores).
    v1.6 (30/11/2026) - Etapa 04i1: tela do módulo Bancos "Conciliação"
                        (BANCO_CONCILIACAO, banco/conciliacao.html), nasce
                        desabilitada, com VER, IMPORTAR (importar o OFX),
                        ALTERAR (conciliar, desfazer, ignorar), INCLUIR
                        (lançamento a partir da linha do extrato), EXCLUIR
                        (desfazer a importação) e EXPORTAR. Só quando
                        nascem: todas para quem já tinha ALTERAR em Contas
                        a pagar (perfil e permissão individual), como as
                        outras telas do Bancos.
    v1.7 (02/12/2026) - Etapa 04i4b: BANCO.Regra_Classificacao entra nas
                        tabelas da tela BANCO_CONCILIACAO (histórico).
    v1.8 (05/12/2026) - P02a: tela FIN_OCORRENCIA (Ocorrências mensais, tabela
                        FIN.Ocorrencia; nasce desligada). P02b: ação GERAR.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_ARQUIVO_MORTO', N'Arquivo morto', 'TELA', 'fin/arquivo-morto.html', 90, 0, 0, 'FIN.Arquivo_Morto'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_ARQUIVO_MORTO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_ARQUIVO_MORTO' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('FIN_ARQUIVO_MORTO', 'EXPORTAR')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, 'FIN.Lancamento,FIN.Parcela'
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40)), CAST(N'Contas a pagar' AS NVARCHAR(80)), CAST('fin/lancamentos.html?tipo=P' AS VARCHAR(200)), CAST(10 AS SMALLINT)),
             ('FIN_RECEBER', N'Contas a receber', 'fin/lancamentos.html?tipo=R', 20)) v (CODIGO, NOME, CAMINHO, ORDEM)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('CANCELAR'), ('EXCLUIR'), ('EXPORTAR'), ('DESFAZER'), ('LANCAR_RETROATIVO')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Etapa 04f2c (P27): tabelas das telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia';
GO

-- Tela Financeiro › Tipos de pendência
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_PENDENCIA_TIPO', N'Tipos de pendência', 'TELA', 'fin/pendencia-tipos.html', 80, 0, 0, 'FIN.Pendencia_Tipo'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_PENDENCIA_TIPO');
GO

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('EXCLUIR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_PENDENCIA_TIPO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- Ação PENDENCIA nas telas de pagar e receber: quem tinha ALTERAR recebe, só quando a ação nasce
DECLARE @NovosPendencia TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM INTO @NovosPendencia (ID_ITEM_ACAO, ID_ITEM)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) v (ITEM)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = 'PENDENCIA'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosPendencia n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- Etapa 04g: baixa e estorno nas telas de pagar e receber
UPDATE i
   SET i.TABELAS_DA_TELA = 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa', i.DT_ALTERACAO = SYSDATETIME(), i.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Item i
WHERE i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
  AND i.TABELAS_DA_TELA <> 'FIN.Lancamento,FIN.Parcela,FIN.Lancamento_Pendencia,FIN.Baixa';
GO

-- BAIXAR e ESTORNAR: quem tinha ALTERAR recebe, só quando a ação nasce na tela
DECLARE @NovosBaixa TABLE (ID_ITEM_ACAO INT NOT NULL, ID_ITEM INT NOT NULL, ACAO VARCHAR(20) NOT NULL);
DECLARE @IdAlterar INT = (SELECT a.ID_ACAO FROM SIS.Acao a WHERE a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, inserted.ID_ITEM, '' INTO @NovosBaixa (ID_ITEM_ACAO, ID_ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('BAIXAR' AS VARCHAR(20))), ('ESTORNAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT DISTINCT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBaixa n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM = n.ID_ITEM AND ia.ID_ACAO = @IdAlterar
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = ia.ID_ITEM_ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- LIBERAR_PENDENCIA e DESCONTO_LIMITE: nascem sem ninguém
INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('FIN_PAGAR' AS VARCHAR(40))), ('FIN_RECEBER')) t (ITEM)
CROSS JOIN (VALUES (CAST('LIBERAR_PENDENCIA' AS VARCHAR(20))), ('DESCONTO_LIMITE')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = t.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

-- 04g2: telas do módulo Bancos
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, v.CODIGO, v.NOME, 'TELA', v.CAMINHO, v.ORDEM, 0, 0, v.TABELAS
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST(N'Transferências' AS NVARCHAR(80)), CAST('banco/transferencias.html' AS VARCHAR(200)), CAST(30 AS SMALLINT), CAST('FIN.Transferencia,BANCO.Movimento' AS VARCHAR(400))),
             ('BANCO_EXTRATO', N'Extrato e saldos',    'banco/extrato.html', 40, 'BANCO.Movimento'),
             ('BANCO_CAIXA',   N'Fechamento de caixa', 'banco/caixa.html',   50, 'BANCO.Caixa_Fechamento')) v (CODIGO, NOME, CAMINHO, ORDEM, TABELAS)
INNER JOIN SIS.Modulo m ON m.CODIGO = 'BANCO'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = v.CODIGO);
GO

DECLARE @NovosBanco TABLE (ID_ITEM_ACAO INT NOT NULL, ITEM VARCHAR(40) NULL, ACAO VARCHAR(20) NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL, NULL INTO @NovosBanco (ID_ITEM_ACAO, ITEM, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('BANCO_TRANSFERENCIA' AS VARCHAR(40)), CAST('VER' AS VARCHAR(20))), ('BANCO_TRANSFERENCIA', 'INCLUIR'),
             ('BANCO_TRANSFERENCIA', 'ESTORNAR'), ('BANCO_TRANSFERENCIA', 'EXPORTAR'), ('BANCO_TRANSFERENCIA', 'LANCAR_RETROATIVO'),
             ('BANCO_EXTRATO', 'VER'), ('BANCO_EXTRATO', 'EXPORTAR'),
             ('BANCO_CAIXA', 'VER'), ('BANCO_CAIXA', 'INCLUIR'), ('BANCO_CAIXA', 'EXPORTAR'), ('BANCO_CAIXA', 'REABRIR'),
             ('BANCO_CAIXA', 'AJUSTE_CAIXA')) v (ITEM, ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = v.ITEM
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ITEM = i.CODIGO, n.ACAO = a.CODIGO
FROM @NovosBanco n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

DELETE FROM @NovosBanco WHERE ACAO IN ('LANCAR_RETROATIVO', 'REABRIR', 'AJUSTE_CAIXA');

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosBanco n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04h1: tela inicial = Agenda financeira (P03, P04)
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_AGENDA', N'Agenda financeira', 'TELA', 'index.html', 5, 0, 0, ''
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_AGENDA');
GO

DECLARE @NovosAgenda TABLE (ID_ITEM_ACAO INT NOT NULL, ACAO VARCHAR(20) NULL);

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO, NULL INTO @NovosAgenda (ID_ITEM_ACAO, ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('EXPORTAR'), ('VER_TOTAIS')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_AGENDA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

UPDATE n SET n.ACAO = a.CODIGO
FROM @NovosAgenda n
INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = n.ID_ITEM_ACAO
INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO;

-- VER e EXPORTAR: para quem já tinha a mesma ação em Contas a pagar ou a receber (só quando nascem)
INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT DISTINCT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, 'C', N'instalacao'
FROM @NovosAgenda n
INNER JOIN SIS.Acao a ON a.CODIGO = n.ACAO
INNER JOIN SIS.Item_Acao iaf ON iaf.ID_ACAO = a.ID_ACAO
INNER JOIN SIS.Item i ON i.ID_ITEM = iaf.ID_ITEM AND i.CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER')
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = iaf.ID_ITEM_ACAO AND up.TIPO = 'C'
WHERE n.ACAO IN ('VER', 'EXPORTAR')
  AND NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO)
GROUP BY up.ID_USUARIO, n.ID_ITEM_ACAO;
GO

-- 04i1: conciliação pelo OFX
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'BANCO_CONCILIACAO', N'Conciliação', 'TELA', 'banco/conciliacao.html', 60, 0, 0,
       'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento'
FROM SIS.Modulo m
WHERE m.CODIGO = 'BANCO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'BANCO_CONCILIACAO');
GO

DECLARE @NovosConc TABLE (ID_ITEM_ACAO INT NOT NULL);
DECLARE @IdAlterarPagar INT = (SELECT ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia
                               INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'FIN_PAGAR'
                               INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'ALTERAR');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
OUTPUT inserted.ID_ITEM_ACAO INTO @NovosConc (ID_ITEM_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('IMPORTAR'), ('ALTERAR'), ('INCLUIR'), ('EXCLUIR'), ('EXPORTAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'BANCO_CONCILIACAO'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);

INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO, USUARIO_CRIACAO)
SELECT pp.ID_PERFIL, n.ID_ITEM_ACAO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Perfil_Permissao pp ON pp.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Perfil_Permissao x WHERE x.ID_PERFIL = pp.ID_PERFIL AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);

INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO, USUARIO_CRIACAO)
SELECT up.ID_USUARIO, n.ID_ITEM_ACAO, up.TIPO, N'instalacao'
FROM @NovosConc n
INNER JOIN SIS.Usuario_Permissao up ON up.ID_ITEM_ACAO = @IdAlterarPagar
WHERE NOT EXISTS (SELECT 1 FROM SIS.Usuario_Permissao x WHERE x.ID_USUARIO = up.ID_USUARIO AND x.ID_ITEM_ACAO = n.ID_ITEM_ACAO);
GO

-- 04i4b: regras de classificação na tela da conciliação
UPDATE SIS.Item
   SET TABELAS_DA_TELA = 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao'
WHERE CODIGO = 'BANCO_CONCILIACAO'
  AND TABELAS_DA_TELA <> 'BANCO.Extrato_Arquivo,BANCO.Extrato_Linha,BANCO.Movimento,BANCO.Regra_Classificacao';
GO

-- P02a: Ocorrências mensais
INSERT INTO SIS.Item (ID_MODULO, ID_ITEM_PAI, CODIGO, NOME, TIPO, CAMINHO, ORDEM, EXCLUSIVO_GERAL, HABILITADO, TABELAS_DA_TELA)
SELECT m.ID_MODULO, NULL, 'FIN_OCORRENCIA', N'Ocorrências mensais', 'TELA', 'fin/ocorrencias.html', 30, 0, 0, 'FIN.Ocorrencia'
FROM SIS.Modulo m
WHERE m.CODIGO = 'FIN'
  AND NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO = 'FIN_OCORRENCIA');

INSERT INTO SIS.Item_Acao (ID_ITEM, ID_ACAO)
SELECT i.ID_ITEM, a.ID_ACAO
FROM (VALUES (CAST('VER' AS VARCHAR(20))), ('INCLUIR'), ('ALTERAR'), ('DESATIVAR'), ('EXPORTAR'), ('DESFAZER'), ('GERAR')) v (ACAO)
INNER JOIN SIS.Item i ON i.CODIGO = 'FIN_OCORRENCIA'
INNER JOIN SIS.Acao a ON a.CODIGO = v.ACAO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Item_Acao ia WHERE ia.ID_ITEM = i.ID_ITEM AND ia.ID_ACAO = a.ID_ACAO);
GO

PRINT N'Pacote p02b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
