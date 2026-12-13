/*******************************************************************************
  Pacote      : P44a - custo por plano com receitas e saldo (P45): receitas e permuta em FIN.Custo_Linha_Migrada (v1.1) e na fn_FIN_Custo_Linhas (v1.1), parametro FIN_CUSTO_PERMUTA_CONTAS; banco continua 3.3
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 13/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p39a, p39b e p39e ja rodados (banco 3.3).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar o p44a_mig e MIG.MIG_Custo_Processar; depois sql/testes/FIN/P39b_Homologacao_Custo.sql e P44a_Homologacao_Custo_Receitas.sql.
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
-- Arquivo: sql/objetos/FIN/FIN.Custo_Linha_Migrada.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[Custo_Linha_Migrada]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Despesas pagas por obra/centro de custo trazidas do Access, para
                o relatório de custo por empresa/obra (P39, o "Custo empresa
                fornec." do Access) ficar igual ao Access até o último dia
                migrado (mesma solução do livro caixa, P02g M2b): até
                FIN_CUSTO_MIGRADO_ATE o relatório usa estas linhas; depois
                dessa data, as baixas do SisCMJ.
                TIPO_LINHA:
                  SALDO_INICIAL : "saldo inicial de despesas" da EmpVinculada
                                  do Access (entra sempre no "Anterior"; sem
                                  data de pagamento);
                  MOVIMENTO     : despesa paga do Access (Plano1 <> 1, sem
                                  "Somente integração", débito <> 0), do
                                  movimento e do arquivo morto.
                NATUREZA (v1.1, P44a1): D = despesa (débito pago), R = receita
                (crédito recebido; o "Relatório Custos Empresa" do Access).
                Uma linha do Access com débito e crédito vira duas linhas.
                O saldo inicial de receitas da EmpVinculada é SALDO_INICIAL/R.
                PERMUTA (v1.1): '' = não é permuta; D = despesa de permuta
                (Plano1 25 do Access); R = receita de permuta (Plano3 410).
                Vale para as duas naturezas (o Access usa crédito - débito).
                VALOR_EXATO (v1.1): o valor do Access com 4 casas (o Access soma
                com 4 casas e só arredonda o total); VALOR = arredondado.
                Preenchida só pela migração (MIG.MIG_Custo_Processar), refeita
                a cada rodada. PARCEIRO e PLANO guardam o texto do Access
                quando não há de-para (o relatório mostra o texto).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
    v1.1 (13/12/2026) - P44a1 (P45, custo por plano com receitas e saldo):
                        NATUREZA (D/R) e PERMUTA ('', D, R); as receitas
                        do Access passam a vir também; VALOR_EXATO (4 casas).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'[FIN].[Custo_Linha_Migrada]', N'U') IS NULL
BEGIN
    CREATE TABLE [FIN].[Custo_Linha_Migrada]
    (
        ID_LINHA           BIGINT         IDENTITY(1,1) NOT NULL,
        TIPO_LINHA         VARCHAR(15)    NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_TIPO DEFAULT ('MOVIMENTO'),
        ID_CENTRO_CUSTO    INT            NOT NULL,
        DT_PAGAMENTO       DATE           NULL,
        DT_MOVIMENTO       DATE           NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        ID_PESSOA          INT            NULL,
        PARCEIRO           NVARCHAR(150)  NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_PARCEIRO   DEFAULT (N''),
        DOCUMENTO          NVARCHAR(40)   NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_DOCUMENTO  DEFAULT (N''),
        ID_PLANO_CONTA     INT            NULL,
        PLANO              NVARCHAR(200)  NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_PLANO      DEFAULT (N''),
        HISTORICO          NVARCHAR(300)  NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_HISTORICO  DEFAULT (N''),
        NUM_ACCESS         INT            NULL,
        VINCULADA_ACCESS   INT            NULL,
        NATUREZA           CHAR(1)        NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_NATUREZA  DEFAULT ('D'),
        PERMUTA            CHAR(1)        NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_PERMUTA   DEFAULT (''),
        VALOR_EXATO        DECIMAL(18,4)  NULL,
        DT_CRIACAO         DATETIME2(0)   NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_DT_CRIACAO DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Custo_Linha_Migrada          PRIMARY KEY CLUSTERED (ID_LINHA),
        CONSTRAINT FK_Custo_Linha_Migrada_Centro   FOREIGN KEY (ID_CENTRO_CUSTO) REFERENCES [CAD].[Centro_Custo] (ID_CENTRO_CUSTO),
        CONSTRAINT FK_Custo_Linha_Migrada_Pessoa   FOREIGN KEY (ID_PESSOA)       REFERENCES [CAD].[Pessoa] (ID_PESSOA),
        CONSTRAINT FK_Custo_Linha_Migrada_Plano    FOREIGN KEY (ID_PLANO_CONTA)  REFERENCES [CAD].[Plano_Conta] (ID_PLANO_CONTA),
        CONSTRAINT CK_Custo_Linha_Migrada_TIPO     CHECK (TIPO_LINHA IN ('SALDO_INICIAL', 'MOVIMENTO')),
        CONSTRAINT CK_Custo_Linha_Migrada_DATA     CHECK (TIPO_LINHA = 'SALDO_INICIAL' OR DT_PAGAMENTO IS NOT NULL),
        CONSTRAINT CK_Custo_Linha_Migrada_NATUREZA CHECK (NATUREZA IN ('D', 'R')),
        CONSTRAINT CK_Custo_Linha_Migrada_PERMUTA  CHECK (PERMUTA IN ('', 'D', 'R'))
    );
    CREATE INDEX IX_Custo_Linha_Migrada_CENTRO ON [FIN].[Custo_Linha_Migrada] (ID_CENTRO_CUSTO, DT_PAGAMENTO) INCLUDE (VALOR);
END;
GO

-- v1.1 (P44a1): colunas novas na tabela que já existe
IF COL_LENGTH(N'[FIN].[Custo_Linha_Migrada]', N'NATUREZA') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada]
        ADD NATUREZA CHAR(1) NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_NATUREZA DEFAULT ('D');
GO
IF COL_LENGTH(N'[FIN].[Custo_Linha_Migrada]', N'PERMUTA') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada]
        ADD PERMUTA CHAR(1) NOT NULL CONSTRAINT DF_Custo_Linha_Migrada_PERMUTA DEFAULT ('');
GO
IF COL_LENGTH(N'[FIN].[Custo_Linha_Migrada]', N'VALOR_EXATO') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada] ADD VALOR_EXATO DECIMAL(18,4) NULL;
GO
IF OBJECT_ID(N'[FIN].[CK_Custo_Linha_Migrada_NATUREZA]', N'C') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada]
        ADD CONSTRAINT CK_Custo_Linha_Migrada_NATUREZA CHECK (NATUREZA IN ('D', 'R'));
GO
IF OBJECT_ID(N'[FIN].[CK_Custo_Linha_Migrada_PERMUTA]', N'C') IS NULL
    ALTER TABLE [FIN].[Custo_Linha_Migrada]
        ADD CONSTRAINT CK_Custo_Linha_Migrada_PERMUTA CHECK (PERMUTA IN ('', 'D', 'R'));
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Custo_Linhas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Custo_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Fonte ÚNICA das despesas pagas por obra/centro de custo
                (relatório de custo por empresa/obra, P39; o "Custo empresa
                fornec." do Access). Uma linha por pagamento, até @DtAte:
                  - ACCESS : FIN.Custo_Linha_Migrada até FIN_CUSTO_MIGRADO_ATE
                             (linhas do Access e o saldo inicial de despesas);
                  - SISTEMA: baixas do SisCMJ depois de FIN_CUSTO_MIGRADO_ATE
                             (ou todas, com o parâmetro vazio) de lançamentos
                             a pagar com centro de custo, fora os "só contábil"
                             e as contas de receita (como o Access: Plano1 <> 1
                             e sem "Somente integração"). Valor = o que foi
                             pago pela despesa (principal + juros + multa +
                             correção - desconto - abatimento; retenção e
                             tarifa não mudam o custo); estorno entra negativo
                             e anula a baixa.
                Empresa = a do centro de custo. @IdEmpresa e @IdCentro vazios
                = todos. Leitura em linha (sem efeito colateral).
                v1.1 (P44a1): devolve também as RECEITAS (NATUREZA = R):
                  - ACCESS : créditos recebidos do Access e o saldo inicial
                             de receitas (FIN.Custo_Linha_Migrada);
                  - SISTEMA: baixas de lançamentos a receber com centro de
                             custo, fora os "só contábil" (valor recebido:
                             principal + juros + multa + correção -
                             desconto - abatimento).
                  Despesas = NATUREZA D (regras do P39, sem mudança).
                  PERMUTA: '' / D (despesa de permuta) / R (receita de
                  permuta). No Access vem da migração (Plano1 25 e Plano3
                  410); no SisCMJ, conta do plano que está em
                  FIN_CUSTO_PERMUTA_CONTAS (códigos separados por ';': o
                  código da conta, ou do grupo/subgrupo, que vale para
                  todas as contas dele); D ou R pelo tipo do grupo.
                  Quem quer só despesas filtra NATUREZA = 'D'.
                  VALOR_EXATO: valor com 4 casas (linhas do Access) para
                  somar como o Access, que só arredonda o total; VALOR =
                  arredondado (para mostrar a linha).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
    v1.1 (13/12/2026) - P44a1: receitas (NATUREZA), permuta (PERMUTA) e
                        conta do plano pela vw_CAD_Plano_Conta; VALOR_EXATO.

  Homologação (LOCAL):
    -- SELECT ORIGEM, NATUREZA, PERMUTA, COUNT(*), SUM(VALOR) FROM FIN.fn_FIN_Custo_Linhas(NULL, 54, '20261130') GROUP BY ORIGEM, NATUREZA, PERMUTA;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Custo_Linhas] (@IdEmpresa INT, @IdCentro INT, @DtAte DATE)
RETURNS TABLE
AS
RETURN
WITH P AS (SELECT TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_CUSTO_MIGRADO_ATE'), N''))), N''), 23) AS MIGRADO_ATE,
                  CAST(ISNULL(SIS.fn_SIS_Parametro('FIN_CUSTO_PERMUTA_CONTAS'), N'') AS NVARCHAR(400)) AS PERMUTA_CONTAS)
SELECT CAST('ACCESS' AS VARCHAR(10))             AS ORIGEM,
       m.TIPO_LINHA,
       m.ID_CENTRO_CUSTO,
       cc.ID_EMPRESA,
       m.DT_PAGAMENTO,
       m.DT_MOVIMENTO,
       m.DT_VENCIMENTO,
       m.VALOR,
       m.ID_PESSOA,
       CAST(ISNULL(pe.NOME, m.PARCEIRO) AS NVARCHAR(150)) AS PARCEIRO,
       m.DOCUMENTO,
       m.ID_PLANO_CONTA,
       CAST(m.PLANO AS NVARCHAR(200))            AS PLANO_TEXTO,
       CAST(m.HISTORICO AS NVARCHAR(300))        AS HISTORICO,
       CAST(NULL AS BIGINT)                      AS ID_LANCAMENTO,
       m.NUM_ACCESS,
       m.ID_LINHA                                AS ORDEM_ID,
       m.NATUREZA,
       m.PERMUTA,
       CAST(ISNULL(m.VALOR_EXATO, m.VALOR) AS DECIMAL(18,4)) AS VALOR_EXATO
FROM FIN.Custo_Linha_Migrada m WITH (NOLOCK)
CROSS JOIN P
INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = m.ID_CENTRO_CUSTO
LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = m.ID_PESSOA
WHERE P.MIGRADO_ATE IS NOT NULL
  AND (m.TIPO_LINHA = 'SALDO_INICIAL' OR (m.DT_PAGAMENTO <= P.MIGRADO_ATE AND m.DT_PAGAMENTO <= @DtAte))
  AND (@IdCentro IS NULL OR m.ID_CENTRO_CUSTO = @IdCentro)
  AND (@IdEmpresa IS NULL OR cc.ID_EMPRESA = @IdEmpresa)
UNION ALL
SELECT CAST('SISTEMA' AS VARCHAR(10)),
       CAST('MOVIMENTO' AS VARCHAR(15)),
       l.ID_CENTRO_CUSTO,
       cc.ID_EMPRESA,
       b.DT_PAGAMENTO,
       l.DT_EMISSAO,
       pa.DT_VENCIMENTO,
       CAST(b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO AS DECIMAL(18,2)),
       l.ID_PESSOA,
       CAST(ISNULL(pe.NOME, N'') AS NVARCHAR(150)),
       l.DOCUMENTO,
       l.ID_PLANO_CONTA,
       CAST(N'' AS NVARCHAR(200)),
       CAST(l.HISTORICO AS NVARCHAR(300)),
       l.ID_LANCAMENTO,
       CAST(NULL AS INT),
       b.ID_BAIXA,
       CAST(CASE WHEN l.TIPO = 'R' THEN 'R' ELSE 'D' END AS CHAR(1)),
       CAST(CASE WHEN vc.CODIGO IS NOT NULL
                  AND EXISTS (SELECT 1 FROM STRING_SPLIT(P.PERMUTA_CONTAS, N';') sp
                              WHERE LTRIM(RTRIM(sp.value)) <> N''
                                AND (vc.CODIGO = LTRIM(RTRIM(sp.value)) OR vc.CODIGO LIKE LTRIM(RTRIM(sp.value)) + N'.%'))
                 THEN CASE WHEN vc.TIPO = 'RECEITA' THEN 'R' ELSE 'D' END
                 ELSE '' END AS CHAR(1)),
       CAST(b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO AS DECIMAL(18,4))
FROM FIN.Baixa b WITH (NOLOCK)
CROSS JOIN P
INNER JOIN FIN.Parcela pa WITH (NOLOCK)        ON pa.ID_PARCELA = b.ID_PARCELA
INNER JOIN FIN.Lancamento l WITH (NOLOCK)      ON l.ID_LANCAMENTO = pa.ID_LANCAMENTO
INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK)   ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
LEFT  JOIN CAD.vw_CAD_Plano_Conta vc           ON vc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
LEFT  JOIN CAD.Pessoa pe WITH (NOLOCK)         ON pe.ID_PESSOA = l.ID_PESSOA
WHERE l.TIPO IN ('P', 'R')
  AND l.INTEGRACAO <> 'SO_CONTABIL'
  AND (l.TIPO = 'R' OR ISNULL(vc.TIPO, '') <> 'RECEITA')
  AND b.DT_PAGAMENTO <= @DtAte
  AND (P.MIGRADO_ATE IS NULL OR b.DT_PAGAMENTO > P.MIGRADO_ATE)
  AND (@IdCentro IS NULL OR l.ID_CENTRO_CUSTO = @IdCentro)
  AND (@IdEmpresa IS NULL OR cc.ID_EMPRESA = @IdEmpresa);
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Custo_Resumo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Custo_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Quadro do relatório de custo por empresa/obra (P39, tela
                Financeiro › Custo por empresa/obra, FIN_CUSTO): despesas pagas
                ANTERIOR (tudo antes de @DtDe, com o saldo inicial de despesas
                do Access), NO PERÍODO (@DtDe a @DtAte) e TOTAL, como a
                "Posição da empresa" do Access. Fonte: fn_FIN_Custo_Linhas.
                @IdCentro = uma obra/centro; @IdEmpresa = todos os centros da
                empresa; os dois vazios = todas as empresas.
                Período vazio = mês anterior (fechamento do mês). Período maior
                que FIN_CUSTO_MAX_DIAS é recusado.
                Permissão: VER em FIN_CUSTO.
                Devolve 1 linha: DT_DE, DT_ATE, ALVO (nome da obra/empresa),
                ANTERIOR, PERIODO, TOTAL, QTD_LINHAS, MIGRADO_ATE.
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
    v1.1 (13/12/2026) - P44a1: a fn_FIN_Custo_Linhas passou a trazer também
                        as receitas; aqui continuam só as despesas
                        (NATUREZA = 'D').

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Custo_Resumo @IdUsuario = 2, @IdEmpresa = NULL, @IdCentro = 54, @DtDe = '20261101', @DtAte = '20261130';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Custo_Resumo]
    @IdUsuario  INT,
    @IdEmpresa  INT  = NULL,
    @IdCentro   INT  = NULL,
    @DtDe       DATE = NULL,
    @DtAte      DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Custo_Resumo]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MaxDias    INT;
    DECLARE @Alvo       NVARCHAR(200);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CUSTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o custo por empresa/obra.', 1;

        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_CUSTO_MAX_DIAS'), 3700);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial do período é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período longo demais para o relatório (parâmetro FIN_CUSTO_MAX_DIAS).', 1;

        SET @EtapaAtual = 'Alvo';
        SET @Alvo = CASE
                        WHEN @IdCentro IS NOT NULL THEN (SELECT TOP (1) cc.DESCRICAO + N' - ' + e.RAZAO_SOCIAL
                                                         FROM CAD.Centro_Custo cc WITH (NOLOCK)
                                                         INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = cc.ID_EMPRESA
                                                         WHERE cc.ID_CENTRO_CUSTO = @IdCentro)
                        WHEN @IdEmpresa IS NOT NULL THEN (SELECT TOP (1) e.RAZAO_SOCIAL FROM CAD.Empresa e WITH (NOLOCK) WHERE e.ID_EMPRESA = @IdEmpresa)
                        ELSE N'Todas as empresas'
                    END;
        IF @Alvo IS NULL
            THROW 50001, N'Empresa ou obra não encontrada.', 1;

        SET @EtapaAtual = 'Totais';
        SELECT @DtDe AS DT_DE, @DtAte AS DT_ATE, CAST(@Alvo AS NVARCHAR(200)) AS ALVO,
               CAST(ISNULL(SUM(CASE WHEN x.TIPO_LINHA = 'SALDO_INICIAL' OR x.DT_PAGAMENTO < @DtDe THEN x.VALOR END), 0) AS DECIMAL(18,2)) AS ANTERIOR,
               CAST(ISNULL(SUM(CASE WHEN x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @DtDe THEN x.VALOR END), 0) AS DECIMAL(18,2)) AS PERIODO,
               CAST(ISNULL(SUM(x.VALOR), 0) AS DECIMAL(18,2)) AS TOTAL,
               CAST(ISNULL(SUM(CASE WHEN x.TIPO_LINHA = 'MOVIMENTO' AND x.DT_PAGAMENTO >= @DtDe THEN 1 ELSE 0 END), 0) AS INT) AS QTD_LINHAS,
               CAST(ISNULL(SIS.fn_SIS_Parametro('FIN_CUSTO_MIGRADO_ATE'), N'') AS VARCHAR(10)) AS MIGRADO_ATE
        FROM FIN.fn_FIN_Custo_Linhas(@IdEmpresa, @IdCentro, @DtAte) x
        WHERE x.NATUREZA = 'D';
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() <> 50001 AND XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Custo_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Custo_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Linhas do relatório de custo por empresa/obra (P39, tela
                Financeiro › Custo por empresa/obra, FIN_CUSTO), nas duas
                visões aprovadas pelo Celso:
                  ANALITICO : uma linha por pagamento do período, como o
                              "Custo empresa fornec." do Access (fornecedor,
                              documento, data do movimento, do vencimento e
                              do pagamento, valor e ACUMULADO, que começa no
                              "Anterior");
                  SINTETICO : por conta do plano (grupo › subgrupo › conta):
                              ANTERIOR, PERIODO e TOTAL de cada conta (como o
                              "Custos Empresa" do Access, por plano).
                Mesmas regras e validações do FIN_Custo_Resumo (fonte
                fn_FIN_Custo_Linhas). Permissão: VER em FIN_CUSTO.
                ANALITICO devolve: ORIGEM, ID_LANCAMENTO, NUM_ACCESS,
                DT_PAGAMENTO, DT_MOVIMENTO, DT_VENCIMENTO, PARCEIRO, DOCUMENTO,
                HISTORICO, CENTRO, EMPRESA, CONTA_CODIGO, CONTA, GRUPO, VALOR,
                ACUMULADO.
                SINTETICO devolve: GRUPO_NUMERO, GRUPO, SUBGRUPO_NUMERO,
                SUBGRUPO, CONTA_CODIGO, CONTA, ANTERIOR, PERIODO, TOTAL,
                QTD_PERIODO (contas sem movimento nenhum até @DtAte não vêm).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
    v1.1 (13/12/2026) - P44a1: a fn_FIN_Custo_Linhas passou a trazer também
                        as receitas; aqui continuam só as despesas
                        (NATUREZA = 'D').

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Custo_Listar @IdUsuario = 2, @IdCentro = 54, @DtDe = '20261101', @DtAte = '20261130', @Visao = 'ANALITICO';
    -- EXEC FIN.FIN_Custo_Listar @IdUsuario = 2, @IdCentro = 54, @DtDe = '20261101', @DtAte = '20261130', @Visao = 'SINTETICO';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Custo_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT         = NULL,
    @IdCentro   INT         = NULL,
    @DtDe       DATE        = NULL,
    @DtAte      DATE        = NULL,
    @Visao      VARCHAR(10) = 'ANALITICO'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Custo_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @MaxDias    INT;
    DECLARE @Anterior   DECIMAL(18,2);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_CUSTO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o custo por empresa/obra.', 1;

        SET @Visao   = UPPER(LTRIM(RTRIM(ISNULL(@Visao, 'ANALITICO'))));
        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_CUSTO_MAX_DIAS'), 3700);
        IF @Visao NOT IN ('ANALITICO', 'SINTETICO')
            THROW 50001, N'Visão inválida (analítico ou sintético).', 1;
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial do período é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período longo demais para o relatório (parâmetro FIN_CUSTO_MAX_DIAS).', 1;

        DROP TABLE IF EXISTS #S;
        DROP TABLE IF EXISTS #L;
        SET @EtapaAtual = 'Linhas';
        SELECT x.ORIGEM, x.TIPO_LINHA, x.ID_CENTRO_CUSTO, x.ID_EMPRESA, x.DT_PAGAMENTO, x.DT_MOVIMENTO, x.DT_VENCIMENTO, x.VALOR,
               x.PARCEIRO, x.DOCUMENTO, x.ID_PLANO_CONTA, x.PLANO_TEXTO, x.HISTORICO, x.ID_LANCAMENTO, x.NUM_ACCESS, x.ORDEM_ID,
               CAST(CASE WHEN x.TIPO_LINHA = 'SALDO_INICIAL' OR x.DT_PAGAMENTO < @DtDe THEN 1 ELSE 0 END AS BIT) AS ANTES
        INTO #L
        FROM FIN.fn_FIN_Custo_Linhas(@IdEmpresa, @IdCentro, @DtAte) x
        WHERE x.NATUREZA = 'D';

        IF @Visao = 'SINTETICO'
        BEGIN
            SET @EtapaAtual = 'Sintético';
            DROP TABLE IF EXISTS #S;
            SELECT CAST(ISNULL(d.NUMERO_GRUPO, 999) AS SMALLINT)                          AS GRUPO_NUMERO,
                   CAST(ISNULL(d.GRUPO_DESCRICAO, N'Sem conta do plano') AS NVARCHAR(80)) AS GRUPO,
                   CAST(ISNULL(d.NUMERO_SUBGRUPO, 0) AS SMALLINT)                        AS SUBGRUPO_NUMERO,
                   CAST(ISNULL(d.SUBGRUPO_DESCRICAO, N'') AS NVARCHAR(80))               AS SUBGRUPO,
                   CAST(ISNULL(d.CODIGO, '') AS VARCHAR(12))                             AS CONTA_CODIGO,
                   d.CONTA_NOME                                                          AS CONTA,
                   CAST(SUM(CASE WHEN d.ANTES = 1 THEN d.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS ANTERIOR,
                   CAST(SUM(CASE WHEN d.ANTES = 0 THEN d.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS PERIODO,
                   CAST(SUM(d.VALOR) AS DECIMAL(18,2))                                   AS TOTAL,
                   CAST(SUM(CASE WHEN d.ANTES = 0 THEN 1 ELSE 0 END) AS INT)            AS QTD_PERIODO,
                   d.ORDEM
            INTO #S
            FROM (SELECT l.ANTES, l.VALOR, v.NUMERO_GRUPO, v.GRUPO_DESCRICAO, v.NUMERO_SUBGRUPO, v.SUBGRUPO_DESCRICAO, v.CODIGO,
                         CAST(ISNULL(v.DESCRICAO, CASE WHEN l.PLANO_TEXTO <> N'' THEN l.PLANO_TEXTO
                                                       WHEN l.TIPO_LINHA = 'SALDO_INICIAL' THEN N'Saldo inicial de despesas (Access)'
                                                       ELSE N'(sem conta)' END) AS NVARCHAR(200)) AS CONTA_NOME,
                         ISNULL(v.ORDEM_ARVORE, '99.99.999') AS ORDEM
                  FROM #L l
                  LEFT JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = l.ID_PLANO_CONTA) d
            GROUP BY d.NUMERO_GRUPO, d.GRUPO_DESCRICAO, d.NUMERO_SUBGRUPO, d.SUBGRUPO_DESCRICAO, d.CODIGO, d.CONTA_NOME, d.ORDEM;

            SELECT GRUPO_NUMERO, GRUPO, SUBGRUPO_NUMERO, SUBGRUPO, CONTA_CODIGO, CONTA, ANTERIOR, PERIODO, TOTAL, QTD_PERIODO
            FROM #S
            WHERE ANTERIOR <> 0 OR PERIODO <> 0 OR QTD_PERIODO > 0
            ORDER BY ORDEM, CONTA;

            DROP TABLE IF EXISTS #S;
            DROP TABLE IF EXISTS #L;
            RETURN;
        END;

        SET @EtapaAtual = 'Analítico';
        SELECT @Anterior = ISNULL(SUM(l.VALOR), 0) FROM #L l WHERE l.ANTES = 1;

        SELECT l.ORIGEM,
               l.ID_LANCAMENTO,
               l.NUM_ACCESS,
               l.DT_PAGAMENTO,
               l.DT_MOVIMENTO,
               l.DT_VENCIMENTO,
               l.PARCEIRO,
               l.DOCUMENTO,
               l.HISTORICO,
               CAST(cc.DESCRICAO AS NVARCHAR(100))                                     AS CENTRO,
               CAST(e.RAZAO_SOCIAL AS NVARCHAR(150))                                   AS EMPRESA,
               CAST(ISNULL(v.CODIGO, '') AS VARCHAR(12))                               AS CONTA_CODIGO,
               CAST(ISNULL(v.DESCRICAO, l.PLANO_TEXTO) AS NVARCHAR(200))              AS CONTA,
               CAST(ISNULL(v.GRUPO_DESCRICAO, N'') AS NVARCHAR(80))                   AS GRUPO,
               l.VALOR,
               CAST(@Anterior + SUM(l.VALOR) OVER (ORDER BY l.DT_PAGAMENTO, l.ORIGEM, l.ORDEM_ID ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS ACUMULADO
        FROM #L l
        INNER JOIN CAD.Centro_Custo cc WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        INNER JOIN CAD.Empresa e WITH (NOLOCK)       ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v          ON v.ID_PLANO_CONTA = l.ID_PLANO_CONTA
        WHERE l.ANTES = 0
        ORDER BY l.DT_PAGAMENTO, l.ORIGEM, l.ORDEM_ID;

        DROP TABLE IF EXISTS #L;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #S;
            DROP TABLE IF EXISTS #L;
            IF ERROR_NUMBER() <> 50001
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/Carga_FIN_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros do financeiro em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Trava de datas (aprovada em 18/11/2026) e proteções contra
                erro de digitação nos lançamentos (P17, aprovado em 25/11/2026).
                Regras FIN_REGRA_*: AVISO (pede confirmação, que fica
                registrada), BLOQUEIO (não deixa gravar) ou NAO (desligada).
                Só insere o que falta (regra 39): nunca sobrescreve o valor
                que a CMJ já alterou. NIVEL_MINIMO e OPCOES são da instalação
                e são acertados sempre. Os parâmetros de uso têm NIVEL_MINIMO
                1 (os dois administradores alteram em "Parâmetros de uso").
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (25/11/2026) - Etapa 04f2a: parâmetros da lista (dias "a vencer",
                        situação e visão ao abrir, canceladas em "todas").
    v1.2 (26/11/2026) - Etapa 04f2c (P27): regras das pendências automáticas
                        FIN_PEND_* (todas só para lançamentos em aberto;
                        data de corte e valor do anexo alteráveis pela
                        administradora, pedido do Celso em 26/11/2026).
    v1.3 (26/11/2026) - Etapa 04g: baixa (juros, multa, carência, cálculo
                        no a pagar, limite de desconto) e fechamento de caixa
                        (tipos de conta, aviso na transferência entre
                        empresas). Aprovado pelo Celso em 26/11/2026.
    v1.4 (27/11/2026) - Etapa 04g2: BANCO_EXTRATO_MAX_DIAS (período máximo do
                        extrato) e FIN_CAIXA_FECHAMENTO_ATRASO_DIAS (dias sem
                        fechar o caixa até a conta aparecer como atrasada).
    v1.5 (27/11/2026) - Etapa 04g3: FIN_BAIXA_FORMA_PADRAO (forma de pagamento
                        que a janela de baixa já traz escolhida). Aprovado
                        pelo Celso em 27/11/2026.
    v1.6 (30/11/2026) - Etapa 04i1 (conciliação pelo OFX, aprovada pelo
                        Celso em 30/11/2026): BANCO_OFX_TAMANHO_MAX_KB,
                        BANCO_CONCILIA_DIAS_TOLERANCIA,
                        BANCO_CONCILIA_AUTOMATICA e
                        BANCO_CONCILIA_ATRASO_DIAS (aviso de conta sem
                        conciliar, sugestão 3 aprovada).
    v1.7 (02/12/2026) - Etapa 04i4 (lançar pela linha e regras, aprovado pelo
                        Celso em 02/12/2026): BANCO_LIQUIDACAO_TEXTOS (aviso
                        de liquidação de cobrança ao lançar pela linha) e
                        BANCO_REGRA_LANCAR_AUTOMATICO (regras marcadas lançam
                        sozinhas; nasce N).
    v1.8 (05/12/2026) - P01 (feriados e dias úteis, aprovado pelo Celso em
                        05/12/2026): FIN_VENC_NAO_UTIL_PAGAR e
                        FIN_VENC_NAO_UTIL_RECEBER (vencimento em dia sem
                        expediente bancário vai para o próximo dia útil).
    v1.9 (06/12/2026) - P02e1 (geração automática das ocorrências mensais,
                        decisões do Celso de 06/12/2026):
                        FIN_OCORRENCIA_AUTO_ATIVA (nasce N), _DIAS_ANTES (5),
                        _MESES_FRENTE (1) e _GRUPO (SISTEMA_AVISO).
    v2.0 (06/12/2026) - P33a2 (reajuste das parcelas de venda; padrões até a
                        Renata responder o questionário P33a):
                        FIN_REAJUSTE_MESES_APOS_INDICE (2),
                        FIN_REAJUSTE_VENCIDAS (N), FIN_REAJUSTE_CASAS_FATOR (8)
                        e FIN_REAJUSTE_TIPO_PARCELA (ACCESS).
    v2.1 (06/12/2026) - P33b1 (livro caixa contábil; padrões como o Access até
                        a Renata responder o questionário P33b): FIN_LIVRO_MODO
                        (INTEGRADOS; REAL = movimento real das contas, escolha
                        do Celso 06/12/2026), FIN_LIVRO_CAIXA_CONTABIL (Caixa
                        contábil), FIN_LIVRO_SO_CENTRO_CONTABIL (S),
                        FIN_LIVRO_INCLUI_SO_CONTABIL (S) e FIN_LIVRO_MAX_DIAS
                        (400).
    v2.2 (06/12/2026) - P33b2 (entregas do livro caixa): FIN_LIVRO_ENTREGA_GRUPO
                        (CONTABILIDADE), FIN_LIVRO_AVISO_GRUPO (SISTEMA_AVISO)
                        e FIN_LIVRO_CONFERIR_MESES (12).
    v2.3 (06/12/2026) - P33b3: FIN_LIVRO_PLANILHA_ARQUIVO (UNICO = um arquivo com
                        o resumo e uma aba por empresa; POR_EMPRESA = um arquivo
                        por empresa).
    v3.0 (13/12/2026) - P39b (custo por empresa/obra): FIN_CUSTO_MIGRADO_ATE
                        (período trazido do Access, preenchido pela migração)
                        e FIN_CUSTO_MAX_DIAS (3700, cerca de 10 anos).
    v3.1 (13/12/2026) - P44a1 (custo por plano com receitas e saldo):
                        FIN_CUSTO_PERMUTA_CONTAS (contas de permuta, para o
                        "total sem permuta"; preenchido pela migração).
    v2.9 (12/12/2026) - P02g M2b1: FIN_LIVRO_INCLUI_SO_CONTABIL = S (como o
                        Access; troca o N antigo) e FIN_LIVRO_MIGRADO_ATE
                        (período do livro trazido do Access).
    v2.8 (12/12/2026) - P02g: FIN_REAJUSTE_MESES_APOS_INDICE = 1 (índice de
                        novembro vale a partir das parcelas de dezembro; decisão
                        do Celso, teste da Renata); troca o valor antigo 2.
    v2.7 (08/12/2026) - P02f5: FIN_LIVRO_ENTREGA_DIA_LIMITE (7).
    v2.6 (08/12/2026) - P02f3c (respostas da Renata, P33b e P35): FIN_LIVRO_AUTO_DESDE,
                        FIN_LIVRO_CONTRAPARTIDA(_TEXTO), FIN_LIVRO_SUPRIMENTO(_FORMAS,
                        _TEXTO): contrapartida e suprimento de caixa automáticos.
    v2.5 (07/12/2026) - P02f3b (respostas da Renata, questionário P33b):
                        FIN_LIVRO_INCLUI_SO_CONTABIL = N, FIN_LIVRO_PLANILHA_ARQUIVO
                        = POR_EMPRESA e FIN_LIVRO_PLANILHA_COLUNAS (as do Access).
    v2.4 (07/12/2026) - P02f3a (respostas da Renata, questionário P33a):
                        FIN_REAJUSTE_VENCIDAS = S (vencidas não pagas também
                        reajustam) e FIN_REAJUSTE_TIPO_PARCELA = ARRUMADO.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;

SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('FIN_TRAVA_DATAS_ATIVA' AS VARCHAR(60)), CAST(N'S' AS NVARCHAR(4000)), CAST('SN' AS VARCHAR(10)),
         CAST(N'Liga a trava de datas dos lançamentos (datas muito antigas ou futuras são recusadas; quem tem a permissão "Lançar fora da trava de datas" grava informando o motivo).' AS NVARCHAR(400)),
         CAST(1 AS TINYINT), CAST(N'' AS NVARCHAR(200))),
        ('FIN_DIAS_TOLERANCIA_MES_ANTERIOR', N'5', 'INTEIRO',
         N'Data anterior ao 1º dia do mês atual é recusada, menos até este dia do mês, quando o mês anterior ainda é aceito.', 1, N''),
        ('FIN_EMISSAO_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de emissão do documento pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_BAIXA_DIAS_FUTURO', N'0', 'INTEIRO',
         N'Quantos dias no futuro a data de pagamento, recebimento, transferência ou movimento bancário pode ter (0 = não pode ser futura).', 1, N''),
        ('FIN_VENCIMENTO_ANOS_FUTURO', N'35', 'INTEIRO',
         N'Até quantos anos à frente um vencimento pode ser lançado.', 1, N''),
        ('FIN_DATA_AVISO_DIAS', N'3', 'INTEIRO',
         N'Data de emissão (ou vencimento no passado) a mais destes dias de hoje, mesmo dentro do permitido: a tela pede para confirmar a data.', 1, N''),
        ('FIN_REGRA_DUPLIC_DOCUMENTO', N'BLOQUEIO', 'TEXTO',
         N'Mesmo parceiro e mesmo número de documento já lançado (no mesmo tipo, a pagar ou a receber). Vale para documento com número.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_DUPLIC_VALOR', N'AVISO', 'TEXTO',
         N'Possível duplicidade: mesmo parceiro, mesmo valor de parcela e vencimento próximo (dias em FIN_DUPLIC_VALOR_DIAS).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_DUPLIC_VALOR_DIAS', N'5', 'INTEIRO',
         N'Diferença de dias no vencimento para considerar possível duplicidade.', 1, N''),
        ('FIN_REGRA_VALOR_FORA_PADRAO', N'AVISO', 'TEXTO',
         N'Valor fora do padrão: maior que FIN_VALOR_FORA_PADRAO_VEZES vezes a média dos lançamentos do mesmo parceiro e conta do plano.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_VALOR_FORA_PADRAO_VEZES', N'3', 'DECIMAL',
         N'Quantas vezes acima da média o valor precisa estar para o aviso de valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MIN_HIST', N'3', 'INTEIRO',
         N'Quantos lançamentos anteriores (mesmo parceiro e conta) são necessários para calcular a média do valor fora do padrão.', 1, N''),
        ('FIN_VALOR_FORA_PADRAO_MESES', N'12', 'INTEIRO',
         N'Quantos meses para trás entram na média do valor fora do padrão.', 1, N''),
        ('FIN_REGRA_VENC_ANTES_EMISSAO', N'AVISO', 'TEXTO',
         N'Vencimento de alguma parcela antes da data de emissão do documento.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_COMPETENCIA_DISTANTE', N'AVISO', 'TEXTO',
         N'Mês de competência distante do mês de emissão (mais que FIN_COMPETENCIA_MESES meses).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_COMPETENCIA_MESES', N'3', 'INTEIRO',
         N'Diferença máxima, em meses, entre a competência e a emissão antes do aviso.', 1, N''),
        ('FIN_REGRA_TIPO_PARCEIRO', N'AVISO', 'TEXTO',
         N'Parceiro sem o tipo Fornecedor (contas a pagar) ou Cliente (contas a receber); o aviso oferece marcar o tipo.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_REGRA_TIPO_CONTA', N'AVISO', 'TEXTO',
         N'Conta do plano de receita usada em contas a pagar, ou de despesa em contas a receber.', 1, N'AVISO;BLOQUEIO;NAO'),
        ('FIN_LISTA_POR_PAGINA', N'100', 'INTEIRO',
         N'Quantas linhas por página nas listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_DIAS_A_VENCER', N'7', 'INTEIRO',
         N'Quantos dias à frente contam como "a vencer" no contador e no filtro das listas de contas a pagar e a receber.', 1, N''),
        ('FIN_LISTA_SITUACAO_INICIAL', N'EM_ABERTO', 'TEXTO',
         N'Situação já escolhida ao abrir as listas de contas a pagar e a receber (TODAS = sem filtro).', 1, N'EM_ABERTO;VENCIDA;HOJE;A_VENCER;TODAS'),
        ('FIN_LISTA_VISAO_INICIAL', N'PARCELA', 'TEXTO',
         N'Visão ao abrir as listas: PARCELA (uma linha por vencimento) ou LANCAMENTO (uma linha por lançamento).', 1, N'PARCELA;LANCAMENTO'),
        ('FIN_LISTA_OCULTA_CANCELADAS', N'S', 'SN',
         N'S = a situação "Todas" não mostra as parcelas canceladas (aparecem só escolhendo "Cancelada").', 1, N''),
        ('FIN_PEND_SEM_CENTRO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem centro de custo.', 1, N''),
        ('FIN_PEND_SEM_PLANO', N'S', 'SN',
         N'Pendência automática: lançamento em aberto sem conta do plano de contas.', 1, N''),
        ('FIN_PEND_SEM_DOCUMENTO', N'P', 'TEXTO',
         N'Pendência automática: lançamento em aberto sem número de documento. P = só contas a pagar, R = só a receber, A = ambos, N = desligada.', 1, N'P;R;A;N'),
        ('FIN_PEND_PAGAR_SEM_ANEXO_VALOR', N'1000.00', 'DECIMAL',
         N'Pendência automática: conta a pagar em aberto com valor total acima deste, sem nenhum anexo (nota, boleto, contrato). 0 = desligada.', 1, N''),
        ('FIN_PEND_RECEBER_NAO_APTO', N'S', 'SN',
         N'Pendência automática: conta a receber em aberto de parceiro com o cadastro não apto para cobrança (falta CPF/CNPJ, endereço completo ou e-mail de cobrança).', 1, N''),
        ('FIN_PEND_VENCIDA_DIAS', N'30', 'INTEIRO',
         N'Pendência automática: parcela em aberto vencida há mais destes dias. 0 = desligada.', 1, N''),
        ('FIN_PEND_A_PARTIR_DE', N'2022-01-01', 'DATA',
         N'As pendências automáticas só olham os lançamentos em aberto com emissão a partir desta data. 01/01/2022 (início dos dados migrados) = todos.', 1, N''),
        ('FIN_BAIXA_MULTA_PERC', N'2.00', 'DECIMAL',
         N'Baixa com atraso: multa sugerida, em % do saldo da parcela (uma vez). 0 = sem multa.', 1, N''),
        ('FIN_BAIXA_JUROS_MES_PERC', N'1.00', 'DECIMAL',
         N'Baixa com atraso: juros sugeridos, em % ao mês, proporcionais aos dias de atraso (pro rata). 0 = sem juros.', 1, N''),
        ('FIN_BAIXA_CARENCIA_DIAS', N'0', 'INTEIRO',
         N'Baixa: dias depois do vencimento sem multa nem juros. Passou da carência, conta desde o vencimento.', 1, N''),
        ('FIN_BAIXA_CALCULA_PAGAR', N'N', 'SN',
         N'Calcular juros e multa também nas contas a pagar (N = o valor informado pelo fornecedor é digitado).', 1, N''),
        ('FIN_BAIXA_DESCONTO_LIMITE_PERC', N'5.00', 'DECIMAL',
         N'Desconto máximo na baixa a receber, em % do saldo da parcela. Acima disso, só com a ação "Desconto acima do limite" e motivo. 0 = sem limite.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_TIPOS', N'CAIXA', 'TEXTO',
         N'Tipos de conta que usam o fechamento de caixa, separados por vírgula (CAIXA, CORRENTE, POUPANCA, APLICACAO, PERMUTA). Vazio = nenhum.', 1, N''),
        ('FIN_TRANSF_ENTRE_EMPRESAS', N'AVISO', 'TEXTO',
         N'Transferência entre contas de empresas diferentes do grupo: AVISO (pede confirmação), BLOQUEIO (não deixa) ou NAO (sem aviso).', 1, N'AVISO;BLOQUEIO;NAO'),
        ('BANCO_EXTRATO_MAX_DIAS', N'400', 'INTEIRO',
         N'Extrato da conta: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_CAIXA_FECHAMENTO_ATRASO_DIAS', N'1', 'INTEIRO',
         N'Fechamento de caixa: dias com movimento sem fechar até a conta aparecer como "fechamento atrasado". 0 = não avisa.', 1, N''),
        ('FIN_BAIXA_FORMA_PADRAO', N'PIX', 'TEXTO',
         N'Janela de baixa: forma de pagamento que já vem escolhida (o usuário pode trocar).', 1, N'PIX;BOLETO;TED;DOC;DEBITO;DINHEIRO;CHEQUE;PERMUTA;CARTAO;OUTRA'),
        ('BANCO_OFX_TAMANHO_MAX_KB', N'5120', 'INTEIRO',
         N'Conciliação: tamanho máximo de cada arquivo OFX importado, em KB.', 1, N''),
        ('BANCO_CONCILIA_DIAS_TOLERANCIA', N'3', 'INTEIRO',
         N'Conciliação: diferença máxima de dias entre a data do extrato e a do movimento do sistema para formar um par (mesmo valor).', 1, N''),
        ('BANCO_CONCILIA_AUTOMATICA', N'S', 'SN',
         N'Conciliação: conciliar sozinho na importação quando houver um único par possível (N = tudo vira sugestão para o usuário confirmar).', 1, N''),
        ('BANCO_CONCILIA_ATRASO_DIAS', N'7', 'INTEIRO',
         N'Conciliação: dias com movimento sem conciliar até a conta aparecer como "conciliação atrasada" na tela de saldos. 0 = não avisa.', 1, N''),
        ('BANCO_LIQUIDACAO_TEXTOS', N'LIQ.COBRANCA,RECEB. COB', 'TEXTO',
         N'Conciliação: trechos do histórico do extrato (separados por vírgula) que indicam liquidação de cobrança (crédito agrupado das parcelas). Ao lançar uma linha assim, o sistema avisa para usar "Procurar outros movimentos" e não duplicar a receita.', 1, N''),
        ('BANCO_REGRA_LANCAR_AUTOMATICO', N'N', 'SN',
         N'Conciliação: S = as regras de classificação marcadas "lançar sozinho" criam o lançamento já baixado e conciliado na importação (só quando não há aviso). N = as regras só sugerem.', 1, N''),
        ('FIN_VENC_NAO_UTIL_PAGAR', N'PROXIMO', 'TEXTO',
         N'Contas a pagar: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_VENC_NAO_UTIL_RECEBER', N'PROXIMO', 'TEXTO',
         N'Contas a receber: vencimento que cai em sábado, domingo ou feriado bancário. PROXIMO = próximo dia útil; ANTERIOR = dia útil anterior; MANTER = fica na data.', 1, N'PROXIMO;ANTERIOR;MANTER'),
        ('FIN_OCORRENCIA_AUTO_ATIVA', N'N', 'SN',
         N'Ocorrências mensais: S = a rotina diária "Ocorrências mensais: gerar" lança sozinha as ocorrências marcadas "geração automática". Nasce N: ligue na virada do Access, para não lançar em dobro.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_DIAS_ANTES', N'5', 'INTEIRO',
         N'Ocorrências mensais: quantos dias antes da virada do mês a geração automática já lança o(s) mês(es) seguinte(s).', 1, N''),
        ('FIN_OCORRENCIA_AUTO_MESES_FRENTE', N'1', 'INTEIRO',
         N'Ocorrências mensais: quantos meses à frente a geração automática lança (1 = só o mês seguinte; máximo 12). Os meses mais distantes aparecem na agenda como previsão.', 1, N''),
        ('FIN_OCORRENCIA_AUTO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Ocorrências mensais: grupo de e-mail que recebe o resumo da geração automática e o alerta das ocorrências recusadas (Sistema › E-mails › Grupos de e-mail).', 1, N''),
        ('FIN_REAJUSTE_MESES_APOS_INDICE', N'1', 'INTEIRO',
         N'Reajuste das parcelas de venda: o índice de um mês reajusta as parcelas que vencem a partir de quantos meses depois (1 = o INCC-M de novembro vale para os vencimentos a partir de dezembro; 2 = a partir de janeiro).', 1, N''),
        ('FIN_REAJUSTE_VENCIDAS', N'S', 'SN',
         N'Reajuste das parcelas de venda: S = reajusta também as parcelas vencidas e não pagas (como o Access fazia); N = vencida fica com o valor do mês do vencimento (contrato, cláusula 7ª).', 1, N''),
        ('FIN_REAJUSTE_CASAS_FATOR', N'8', 'INTEIRO',
         N'Reajuste das parcelas de venda: casas decimais do fator (número-índice do mês ÷ número-índice da data-base). O valor da parcela fica sempre com 2 casas.', 1, N''),
        ('FIN_REAJUSTE_TIPO_PARCELA', N'ARRUMADO', 'TEXTO',
         N'Planilha das parcelas: ACCESS = tipo de parcela como veio do Access; ARRUMADO = nome padrão (Mensal, Semestral, Anual, Chaves, Aporte, Entrada, Reserva) com o número.', 1, N'ACCESS;ARRUMADO'),
        ('FIN_LIVRO_MODO', N'INTEGRADOS', 'TEXTO',
         N'Livro caixa contábil: INTEGRADOS = como o "Extrato Movimento Contábil" do Access (só lançamentos com integração, empresa do lançamento, transferências só do lado do Caixa contábil); REAL = tudo o que passou nas contas da empresa (bate com o extrato do banco).', 1, N'INTEGRADOS;REAL'),
        ('FIN_LIVRO_CAIXA_CONTABIL', N'Caixa contábil', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): nome das contas que fazem o papel do caixa contábil (os antigos créditos e débitos soltos do Access); as transferências entram só do lado dessas contas.', 1, N''),
        ('FIN_LIVRO_SO_CENTRO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = só lançamentos de centros de custo marcados como contábeis (como as obras "Contábil" do Access); N = todos os centros.', 1, N''),
        ('FIN_LIVRO_INCLUI_SO_CONTABIL', N'S', 'SN',
         N'Livro caixa contábil (modo INTEGRADOS): S = os lançamentos "só contábil" pagos também entram (como no Access); N = só os de integração completa.', 1, N''),
        ('FIN_LIVRO_MIGRADO_ATE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): até esta data (AAAA-MM-DD) o livro mostra as linhas trazidas do Access na migração, iguais ao Access; depois dela, as do SisCMJ. Preenchido pela migração. Vazio = não há período migrado.', 2, N''),
        ('FIN_LIVRO_MAX_DIAS', N'400', 'INTEIRO',
         N'Livro caixa contábil: período máximo de uma consulta, em dias.', 1, N''),
        ('FIN_LIVRO_ENTREGA_GRUPO', N'CONTABILIDADE', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail da contabilidade (Sistema › E-mails › Grupos de e-mail); quem já vem como destinatário no envio do livro pelo sistema.', 1, N''),
        ('FIN_LIVRO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Livro caixa contábil: grupo de e-mail que recebe o aviso de livro alterado depois de entregue à contabilidade.', 1, N''),
        ('FIN_LIVRO_CONFERIR_MESES', N'12', 'INTEIRO',
         N'Livro caixa contábil: quantos meses para trás a rotina diária confere se alguma entrega ficou desatualizada.', 1, N''),
        ('FIN_LIVRO_PLANILHA_ARQUIVO', N'POR_EMPRESA', 'TEXTO',
         N'Livro caixa contábil, planilha de todas as empresas: UNICO = um arquivo .xlsx com a aba Resumo e uma aba por empresa; POR_EMPRESA = um arquivo .xlsx por empresa (no download vêm juntos num .zip; no e-mail, um anexo por empresa).', 1, N'UNICO;POR_EMPRESA'),
        ('FIN_LIVRO_PLANILHA_COLUNAS', N'DATA,HISTORICO_PADRAO,DOCUMENTO,COMPLEMENTO,PARCEIRO,DEBITO,CREDITO', 'TEXTO',
         N'Livro caixa contábil: colunas da planilha de cada empresa, na ordem, separadas por vírgula. Podem ser: DATA (data do pagamento), CONTA, HISTORICO_PADRAO (histórico), DOCUMENTO, COMPLEMENTO (texto do lançamento), PARCELA, PARCEIRO, PLANO, CODIGO_CONTABIL, CENTRO, DEBITO (saída), CREDITO (entrada), SALDO. Padrão = as do Access.', 1, N''),
        ('FIN_LIVRO_AUTO_DESDE', N'', 'TEXTO',
         N'Livro caixa contábil (modo INTEGRADOS): a partir desta data (AAAA-MM-DD; na CMJ, o dia da virada) o sistema gera sozinho a contrapartida dos pagamentos feitos pelo banco e o suprimento de caixa dos pagamentos sem nota fiscal. Antes dela valem os lançamentos manuais da migração. Vazio = não gera.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA', N'S', 'SN',
         N'Livro caixa contábil: S = cada pagamento que entra no livro, feito por conta de banco, ganha uma entrada do mesmo valor (contrapartida: o dinheiro saiu do banco, não do caixa). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_CONTRAPARTIDA_TEXTO', N'Pagamento pelo banco', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de contrapartida (o sistema acrescenta a conta do banco).', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO', N'S', 'SN',
         N'Livro caixa contábil: S = pagamento sem integração contábil (sem nota fiscal) feito por conta de banco nas formas de FIN_LIVRO_SUPRIMENTO_FORMAS entra no livro como suprimento de caixa (uma linha por pagamento, com o nº do cheque). Só a partir de FIN_LIVRO_AUTO_DESDE.', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_FORMAS', N'CHEQUE,CARTAO', 'TEXTO',
         N'Livro caixa contábil: formas de pagamento que viram suprimento de caixa, separadas por vírgula (CHEQUE, CARTAO = saque com cartão, DINHEIRO, PIX, TED, DOC, DEBITO, BOLETO, OUTRA).', 1, N''),
        ('FIN_LIVRO_SUPRIMENTO_TEXTO', N'Suprimento de caixa', 'TEXTO',
         N'Livro caixa contábil: histórico da linha de suprimento de caixa (o sistema acrescenta a conta do banco e o nº do cheque).', 1, N''),
        ('FIN_LIVRO_ENTREGA_DIA_LIMITE', N'7', 'INTEIRO',
         N'Livro caixa contábil: neste dia do mês, se o livro do mês anterior de alguma empresa que vai para a contabilidade ainda não foi registrado como entregue, sai um e-mail de aviso (grupo FIN_LIVRO_AVISO_GRUPO). 0 = não avisa.', 1, N''),
        ('FIN_CUSTO_MIGRADO_ATE', N'', 'TEXTO',
         N'Custo por empresa/obra: até esta data (AAAA-MM-DD) o relatório usa as despesas pagas trazidas do Access na migração (iguais ao "Custo empresa fornec." do Access); depois dela, as baixas do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_CUSTO_MAX_DIAS', N'3700', 'INTEIRO',
         N'Custo por empresa/obra: maior período (em dias) aceito no relatório.', 1, N''),
        ('FIN_CUSTO_PERMUTA_CONTAS', N'', 'TEXTO',
         N'Custo por empresa/obra: contas do plano que são permuta (para o "total sem permuta"), pelo código, separadas por ponto e vírgula. O código de um grupo ou subgrupo vale para todas as contas dele (ex.: 00 = grupo Permutas). Conta de grupo de receita = receita de permuta; as demais = despesa de permuta. Preenchido pela migração quando vazio.', 1, N'')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'FIN'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

-- v2.8 (P02g, decisão do Celso 12/12/2026): o índice de novembro reajusta a partir de dezembro.
-- Troca só o valor antigo de fábrica (2); se a CMJ já escolheu outro, fica.
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_REAJUSTE_MESES_APOS_INDICE' AND VALOR = N'2';
-- v2.9 (P02g M2b, aprovado pelo Celso 12/12/2026): o livro do Access inclui os "só contábil" pagos.
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_LIVRO_INCLUI_SO_CONTABIL' AND VALOR = N'N';

-- Parâmetros de uso de outras etapas que os dois administradores também alteram
UPDATE p
   SET p.NIVEL_MINIMO = 1
FROM SIS.Parametro p
WHERE p.CHAVE IN ('CENTRO_ENCERRADO_BLOQUEIA')
  AND p.NIVEL_MINIMO <> 1;

DROP TABLE IF EXISTS #CargaParametro;
GO

PRINT N'Pacote p44a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
