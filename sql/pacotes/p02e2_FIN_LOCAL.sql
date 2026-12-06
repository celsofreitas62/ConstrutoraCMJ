/*******************************************************************************
  Pacote      : P02e2 - projecao das ocorrencias mensais na agenda (fn_FIN_Agenda_Base v1.1, Listar, Periodos e Resumo; preferencia INICIO_INCLUI_PROJECAO); banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p02a a p02e1 já rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P02e2_Homologacao_Projecao_Agenda.sql e 04h_Homologacao_Agenda.sql.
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
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Agenda_Base.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Agenda_Base]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Fonte única do que entra na agenda da tela inicial (P03,
                etapa 04h1): as parcelas de contas a pagar (D) e a receber (C)
                com vencimento entre @De e @Ate, de lançamentos ativos e fora
                da lixeira, só dos tipos que o usuário vê (@VerPagar /
                @VerReceber, conferidos por quem chama).
                  - em aberto (ABERTA/PARCIAL): entra o saldo da parcela;
                  - @Realizado = 1: entra também o já pago/recebido
                    (VALOR_BAIXADO, inclusive das parcelas PAGA).
                Lançamento de previsão entra e vem marcado (PREVISAO).
                Parcela cancelada nunca entra. Em linha (inline), para entrar
                no plano de quem chama (lição da 04f2c).
                VALOR_D / VALOR_C: o valor da agenda no lado certo (o outro
                fica 0). ABERTO_D / ABERTO_C: só o que está em aberto (base do
                saldo previsto acumulado).
                PROJEÇÃO (P02e2, @Projecao = 1): os meses das ocorrências
                mensais ainda não gerados entram como linhas PROJECAO = 1
                (ID_PARCELA e ID_LANCAMENTO nulos, ID_OCORRENCIA e COMPETENCIA
                preenchidos, SITUACAO 'PROJECAO'), calculadas na hora pela
                fonte única FIN.fn_FIN_Ocorrencia_Datas (nada é gravado):
                só ocorrências não encerradas, mês não pausado, não gerado e
                não lançado no Access, competência a partir do mês atual e
                vencimento a partir de hoje (projeção nunca fica "em atraso").
                O valor projetado conta como em aberto (entra no saldo
                previsto). O mês gerado sai da projeção e entra pela parcela.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04h1).
    v1.1 (06/12/2026) - P02e2: @Projecao e as linhas projetadas das ocorrências
                        mensais (colunas PROJECAO, ID_OCORRENCIA, COMPETENCIA).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Agenda_Base]
(
    @De         DATE,
    @Ate        DATE,
    @VerPagar   BIT,
    @VerReceber BIT,
    @Realizado  BIT,
    @IdEmpresa  INT,
    @Projecao   BIT
)
RETURNS TABLE
AS
RETURN
    SELECT x.ID_PARCELA, x.ID_LANCAMENTO, x.TIPO, x.DT_VENCIMENTO, x.SITUACAO, x.PREVISAO, x.ID_EMPRESA,
           x.VALOR, x.ABERTO, x.REALIZADO,
           CAST(x.ABERTO + x.REALIZADO AS DECIMAL(18,2))                                     AS VALOR_AGENDA,
           CAST(CASE WHEN x.TIPO = 'P' THEN x.ABERTO + x.REALIZADO ELSE 0 END AS DECIMAL(18,2)) AS VALOR_D,
           CAST(CASE WHEN x.TIPO = 'R' THEN x.ABERTO + x.REALIZADO ELSE 0 END AS DECIMAL(18,2)) AS VALOR_C,
           CAST(CASE WHEN x.TIPO = 'P' THEN x.ABERTO ELSE 0 END AS DECIMAL(18,2))            AS ABERTO_D,
           CAST(CASE WHEN x.TIPO = 'R' THEN x.ABERTO ELSE 0 END AS DECIMAL(18,2))            AS ABERTO_C,
           x.PROJECAO, x.ID_OCORRENCIA, x.COMPETENCIA
    FROM (SELECT p.ID_PARCELA, p.ID_LANCAMENTO, l.TIPO, p.DT_VENCIMENTO, p.SITUACAO, l.PREVISAO, l.ID_EMPRESA, p.VALOR,
                 CAST(CASE WHEN p.SITUACAO IN ('ABERTA', 'PARCIAL') THEN ISNULL(p.SALDO, 0) ELSE 0 END AS DECIMAL(18,2)) AS ABERTO,
                 CAST(CASE WHEN ISNULL(@Realizado, 0) = 1 THEN ISNULL(p.VALOR_BAIXADO, 0) ELSE 0 END AS DECIMAL(18,2)) AS REALIZADO,
                 CAST(0 AS BIT) AS PROJECAO, CAST(NULL AS INT) AS ID_OCORRENCIA, CAST(NULL AS DATE) AS COMPETENCIA
          FROM FIN.Parcela p WITH (NOLOCK)
          INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
          WHERE p.DT_VENCIMENTO >= @De
            AND p.DT_VENCIMENTO <= @Ate
            AND (p.SITUACAO IN ('ABERTA', 'PARCIAL') OR (ISNULL(@Realizado, 0) = 1 AND p.SITUACAO = 'PAGA'))
            AND l.DT_EXCLUSAO IS NULL
            AND l.SITUACAO = 'ATIVO'
            AND ((l.TIPO = 'P' AND ISNULL(@VerPagar, 0) = 1) OR (l.TIPO = 'R' AND ISNULL(@VerReceber, 0) = 1))
            AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa)

          UNION ALL

          -- Projeção das ocorrências mensais (P02e2): calculada na hora, nada gravado
          SELECT CAST(NULL AS BIGINT), CAST(NULL AS BIGINT), d.TIPO, d.DT_VENCIMENTO, CAST('PROJECAO' AS VARCHAR(10)), CAST(0 AS BIT), o.ID_EMPRESA,
                 CAST(d.VALOR AS DECIMAL(18,2)), CAST(d.VALOR AS DECIMAL(18,2)), CAST(0 AS DECIMAL(18,2)),
                 CAST(1 AS BIT), d.ID_OCORRENCIA, d.COMPETENCIA
          FROM (SELECT CAST(SYSDATETIME() AS DATE) AS HOJE,
                       DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1) AS MES_ATUAL) h
          CROSS APPLY FIN.fn_FIN_Ocorrencia_Datas(
                          -- o vencimento pode cair até 12 meses depois da competência (MESES_VENCIMENTO)
                          CASE WHEN DATEADD(MONTH, -13, @De) > h.MES_ATUAL THEN DATEADD(MONTH, -13, @De) ELSE h.MES_ATUAL END,
                          @Ate) d
          INNER JOIN FIN.Ocorrencia o WITH (NOLOCK) ON o.ID_OCORRENCIA = d.ID_OCORRENCIA
          WHERE ISNULL(@Projecao, 0) = 1
            AND @Ate >= h.HOJE
            AND d.GERADA = 0
            AND d.PAUSADA = 0
            AND o.SITUACAO <> 'ENCERRADA'
            AND d.COMPETENCIA >= h.MES_ATUAL
            AND d.DT_VENCIMENTO >= @De
            AND d.DT_VENCIMENTO <= @Ate
            AND d.DT_VENCIMENTO >= h.HOJE
            AND ((d.TIPO = 'P' AND ISNULL(@VerPagar, 0) = 1) OR (d.TIPO = 'R' AND ISNULL(@VerReceber, 0) = 1))
            AND (@IdEmpresa IS NULL OR o.ID_EMPRESA = @IdEmpresa)) x
    WHERE x.ABERTO + x.REALIZADO <> 0;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Agenda_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Agenda_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Lista da tela inicial (agenda financeira, P03, etapa 04h1):
                as parcelas a pagar e a receber do período (@De a @Ate), linha
                a linha, pela mesma regra do calendário (fn_FIN_Agenda_Base):
                em aberto pelo saldo e, com a opção ligada, também o já pago ou
                recebido. @SoAtraso = 1: só o "Em atraso" (em aberto, vencidas
                antes de hoje, sem olhar o período). @Tipo P/R filtra o lado;
                @Texto procura no parceiro, histórico, documento e número do
                lançamento. Paginada (FIN_LISTA_POR_PAGINA); TOTAL_LINHAS em
                todas as linhas. A linha abre o lançamento (ID_LANCAMENTO).
                PROJECAO = 1 (P02e2): mês de ocorrência mensal ainda não
                gerado, calculado na hora (só leitura; ID_PARCELA e
                ID_LANCAMENTO nulos, a linha abre a ocorrência pelo
                ID_OCORRENCIA). @IncluiProjecao NULL = preferência do usuário
                (INICIO_INCLUI_PROJECAO); no "Em atraso" nunca entra.
                Os valores de cada parcela aparecem para quem vê a tela (são
                os mesmos das listas de contas a pagar e a receber); os
                totais somados ficam no FIN_Agenda_Resumo (P04).
                @IncluiRealizado NULL = preferência do usuário.
                Permissão: VER em FIN_AGENDA. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04h1).
    v1.1 (06/12/2026) - P02e2: linhas projetadas das ocorrências mensais
                        (@IncluiProjecao, colunas ID_OCORRENCIA e COMPETENCIA).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Agenda_Listar @IdUsuario = 2, @De = '2026-11-27', @Ate = '2026-11-27';
    -- EXEC FIN.FIN_Agenda_Listar @IdUsuario = 2, @De = NULL, @Ate = NULL, @SoAtraso = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Agenda_Listar]
    @IdUsuario        INT,
    @De               DATE,
    @Ate              DATE,
    @SoAtraso         BIT           = 0,
    @Tipo             CHAR(1)       = NULL,
    @IdEmpresa        INT           = NULL,
    @IncluiRealizado  BIT           = NULL,
    @IncluiProjecao   BIT           = NULL,
    @Texto            NVARCHAR(100) = NULL,
    @Pagina           INT           = 1,
    @PorPagina        INT           = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Agenda_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje       DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias    INT;
    DECLARE @VerPagar   BIT;
    DECLARE @VerReceber BIT;
    DECLARE @Termo      NVARCHAR(110);
    DECLARE @Digitos    VARCHAR(100);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_AGENDA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a agenda financeira.', 1;

        SET @EtapaAtual = 'Período';
        SET @SoAtraso = ISNULL(@SoAtraso, 0);
        IF @SoAtraso = 1
        BEGIN
            SET @De  = '19000101';
            SET @Ate = DATEADD(DAY, -1, @Hoje);
            SET @IncluiRealizado = 0;
            SET @IncluiProjecao  = 0;
        END
        ELSE
        BEGIN
            IF @De IS NULL OR @Ate IS NULL
                THROW 50001, N'Informe o período.', 1;
            IF @Ate < @De
                THROW 50001, N'A data final não pode ser antes da inicial.', 1;
            SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('AGENDA_PERIODO_MAX_DIAS'), 3700);
            IF @MaxDias NOT BETWEEN 31 AND 7400 SET @MaxDias = 3700;
            IF DATEDIFF(DAY, @De, @Ate) + 1 > @MaxDias
                THROW 50001, N'Período longo demais para a agenda. Escolha um período menor.', 1;
        END;

        SET @EtapaAtual = 'Permissões e filtros';
        SET @VerPagar   = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @VerReceber = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        SET @Tipo = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Tipo, '')))), '');
        IF @Tipo = 'P' SET @VerReceber = 0;
        IF @Tipo = 'R' SET @VerPagar = 0;
        IF @IncluiRealizado IS NULL
            SET @IncluiRealizado = CASE WHEN SIS.fn_SIS_Preferencia_Valor(@IdUsuario, 'INICIO_INCLUI_REALIZADO') = N'S' THEN 1 ELSE 0 END;
        IF @IncluiProjecao IS NULL
            SET @IncluiProjecao = CASE WHEN SIS.fn_SIS_Preferencia_Valor(@IdUsuario, 'INICIO_INCLUI_PROJECAO') = N'S' THEN 1 ELSE 0 END;
        SET @Texto     = NULLIF(LTRIM(RTRIM(ISNULL(@Texto, N''))), N'');
        SET @Termo     = N'%' + REPLACE(REPLACE(REPLACE(ISNULL(@Texto, N''), N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @Digitos   = NULLIF(CONVERT(VARCHAR(100), CAD.fn_CAD_Somente_Digitos(ISNULL(@Texto, N''))), '');
        SET @PorPagina = ISNULL(@PorPagina, ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 100));
        IF @PorPagina NOT BETWEEN 10 AND 1000 SET @PorPagina = 100;
        SET @Pagina = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE @Pagina END;

        SET @EtapaAtual = 'Consulta';
        SELECT b.ID_PARCELA,
               b.ID_LANCAMENTO,
               b.TIPO,
               b.DT_VENCIMENTO,
               ISNULL(p.NUMERO, 1)                                                            AS NUMERO,
               ISNULL(p.QTD_PARCELAS, 1)                                                      AS QTD_PARCELAS,
               b.SITUACAO,
               b.PREVISAO,
               b.PROJECAO,
               b.ID_OCORRENCIA,
               b.COMPETENCIA,
               CAST(CASE WHEN b.ABERTO > 0 AND b.DT_VENCIMENTO < @Hoje THEN 1 ELSE 0 END AS BIT) AS VENCIDA,
               CAST(CASE WHEN b.ABERTO > 0 AND b.DT_VENCIMENTO < @Hoje THEN DATEDIFF(DAY, b.DT_VENCIMENTO, @Hoje) ELSE 0 END AS INT) AS DIAS_ATRASO,
               b.VALOR,
               b.ABERTO                                                                       AS SALDO_ABERTO,
               b.REALIZADO                                                                    AS VALOR_REALIZADO,
               b.VALOR_AGENDA,
               b.ID_EMPRESA,
               ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)                           AS EMPRESA_NOME,
               ISNULL(ISNULL(l.ID_PESSOA, o.ID_PESSOA), 0)                                    AS ID_PESSOA,
               ISNULL(NULLIF(pe.NOME_FANTASIA, N''), ISNULL(pe.NOME, N''))                    AS PESSOA_NOME,
               CASE WHEN b.PROJECAO = 1
                    THEN LEFT(ISNULL(NULLIF(o.HISTORICO, N''), o.DESCRICAO), 190) + N' ' + RIGHT(CONVERT(NVARCHAR(10), b.COMPETENCIA, 103), 7)
                    ELSE l.HISTORICO END                                                      AS HISTORICO,
               CASE WHEN b.PROJECAO = 1 THEN o.DOCUMENTO ELSE l.DOCUMENTO END                 AS DOCUMENTO,
               ISNULL(CONVERT(NVARCHAR(20), cc.CODIGO), N'')                                  AS CENTRO_CODIGO,
               ISNULL(cc.DESCRICAO, N'')                                                      AS CENTRO_DESCRICAO,
               CAST(COUNT(*) OVER () AS INT)                                                  AS TOTAL_LINHAS,
               @Pagina                                                                        AS PAGINA,
               @PorPagina                                                                     AS POR_PAGINA
        FROM FIN.fn_FIN_Agenda_Base(@De, @Ate, @VerPagar, @VerReceber, @IncluiRealizado, @IdEmpresa, @IncluiProjecao) b
        LEFT  JOIN FIN.Parcela p           WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
        LEFT  JOIN FIN.Lancamento l        WITH (NOLOCK) ON l.ID_LANCAMENTO = b.ID_LANCAMENTO
        LEFT  JOIN FIN.Ocorrencia o        WITH (NOLOCK) ON o.ID_OCORRENCIA = b.ID_OCORRENCIA
        INNER JOIN CAD.Empresa e           WITH (NOLOCK) ON e.ID_EMPRESA = b.ID_EMPRESA
        LEFT  JOIN CAD.Pessoa pe           WITH (NOLOCK) ON pe.ID_PESSOA = ISNULL(l.ID_PESSOA, o.ID_PESSOA)
        LEFT  JOIN CAD.Centro_Custo cc     WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = ISNULL(l.ID_CENTRO_CUSTO, o.ID_CENTRO_CUSTO)
        WHERE (@Texto IS NULL
               OR l.HISTORICO  COLLATE Latin1_General_CI_AI LIKE @Termo
               OR l.DOCUMENTO  COLLATE Latin1_General_CI_AI LIKE @Termo
               OR o.DESCRICAO  COLLATE Latin1_General_CI_AI LIKE @Termo
               OR o.HISTORICO  COLLATE Latin1_General_CI_AI LIKE @Termo
               OR o.DOCUMENTO  COLLATE Latin1_General_CI_AI LIKE @Termo
               OR pe.NOME      COLLATE Latin1_General_CI_AI LIKE @Termo
               OR pe.NOME_FANTASIA COLLATE Latin1_General_CI_AI LIKE @Termo
               OR (@Digitos IS NOT NULL AND LEN(@Digitos) >= 5 AND pe.CPF_CNPJ LIKE @Digitos + '%')
               OR CONVERT(NVARCHAR(20), l.ID_LANCAMENTO) = @Texto)
        ORDER BY b.DT_VENCIMENTO, b.TIPO, b.PROJECAO, ISNULL(NULLIF(pe.NOME_FANTASIA, N''), ISNULL(pe.NOME, N'')), b.ID_LANCAMENTO, p.NUMERO, b.ID_OCORRENCIA
        OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a lista da agenda. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Agenda_Periodos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Agenda_Periodos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Calendário da tela inicial (agenda financeira, P03/P04, etapa
                04h1): uma linha por dia, por mês ou por grupo de meses de
                @De a @Ate, inclusive os sem nenhuma conta (para o calendário
                desenhar todos os quadros):
                  @Agrupamento = 'DIA'   : um quadro por dia (semana, quinzena,
                                           mês);
                  @Agrupamento = 'MES'   : um quadro por mês (ano, vários
                                           anos), cortado em @De e @Ate;
                  @Agrupamento = 'MESES' : quadros de @MesesGrupo meses
                                           (bimestre = 2, trimestre = 3,
                                           quadrimestre = 4...), a partir do
                                           mês de @De.
                Por quadro: quantidades a pagar e a receber, quantas estão
                vencidas e em aberto, quantas são previsão, D, C e Saldo
                (C - D) e o SALDO_PREVISTO (saldo de hoje nas contas mais o
                que está em aberto de hoje até o fim do quadro; NULL nos
                quadros que acabam antes de hoje e quando a opção está
                desligada). P04: sem VER_TOTAIS em FIN_AGENDA, todos os
                valores voltam NULL (as quantidades continuam).
                @IncluiRealizado e @SaldoAcumulado NULL = preferência do
                usuário. Permissão: VER em FIN_AGENDA. Padrão "Listar":
                THROW 50001.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04h1).
    v1.1 (06/12/2026) - P02e2: meses não gerados das ocorrências mensais entram
                        nos totais e no saldo previsto como projeção
                        (@IncluiProjecao, NULL = preferência; coluna
                        QTD_PROJECAO).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Agenda_Periodos @IdUsuario = 2, @De = '2026-11-01', @Ate = '2026-11-30', @Agrupamento = 'DIA';
    -- EXEC FIN.FIN_Agenda_Periodos @IdUsuario = 2, @De = '2026-11-01', @Ate = '2027-04-30', @Agrupamento = 'MESES', @MesesGrupo = 3;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Agenda_Periodos]
    @IdUsuario        INT,
    @De               DATE,
    @Ate              DATE,
    @Agrupamento      VARCHAR(10) = 'DIA',
    @MesesGrupo       INT  = NULL,
    @IdEmpresa        INT  = NULL,
    @IncluiRealizado  BIT  = NULL,
    @SaldoAcumulado   BIT  = NULL,
    @IncluiProjecao   BIT  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Agenda_Periodos]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje         DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias      INT;
    DECLARE @VerPagar     BIT;
    DECLARE @VerReceber   BIT;
    DECLARE @VerTotais    BIT;
    DECLARE @SaldoContas  DECIMAL(18,2) = 0;
    DECLARE @MesDe        DATE;
    DECLARE @Qtd          INT;

    DECLARE @Quadros TABLE
    (
        ORDEM   INT  NOT NULL PRIMARY KEY,
        INICIO  DATE NOT NULL,
        FIM     DATE NOT NULL
    );

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_AGENDA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a agenda financeira.', 1;

        SET @EtapaAtual = 'Período';
        IF @De IS NULL OR @Ate IS NULL
            THROW 50001, N'Informe o período.', 1;
        IF @Ate < @De
            THROW 50001, N'A data final não pode ser antes da inicial.', 1;
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('AGENDA_PERIODO_MAX_DIAS'), 3700);
        IF @MaxDias NOT BETWEEN 31 AND 7400 SET @MaxDias = 3700;
        IF DATEDIFF(DAY, @De, @Ate) + 1 > @MaxDias
            THROW 50001, N'Período longo demais para a agenda. Escolha um período menor.', 1;
        SET @Agrupamento = UPPER(LTRIM(RTRIM(ISNULL(@Agrupamento, 'DIA'))));
        IF @Agrupamento NOT IN ('DIA', 'MES', 'MESES')
            THROW 50001, N'Agrupamento inválido.', 1;
        IF @Agrupamento = 'MESES' AND ISNULL(@MesesGrupo, 0) NOT BETWEEN 1 AND 24
            THROW 50001, N'Informe de 1 a 24 meses por quadro.', 1;

        SET @EtapaAtual = 'Permissões e preferências';
        SET @VerPagar   = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @VerReceber = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        SET @VerTotais  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_AGENDA', 'VER_TOTAIS');
        IF @IncluiRealizado IS NULL
            SET @IncluiRealizado = CASE WHEN SIS.fn_SIS_Preferencia_Valor(@IdUsuario, 'INICIO_INCLUI_REALIZADO') = N'S' THEN 1 ELSE 0 END;
        IF @IncluiProjecao IS NULL
            SET @IncluiProjecao = CASE WHEN SIS.fn_SIS_Preferencia_Valor(@IdUsuario, 'INICIO_INCLUI_PROJECAO') = N'S' THEN 1 ELSE 0 END;
        IF @SaldoAcumulado IS NULL
            SET @SaldoAcumulado = CASE WHEN SIS.fn_SIS_Preferencia_Valor(@IdUsuario, 'INICIO_SALDO_ACUMULADO') = N'S' THEN 1 ELSE 0 END;
        IF @VerTotais = 0 SET @SaldoAcumulado = 0;

        SET @EtapaAtual = 'Quadros';
        SET @MesDe = DATEFROMPARTS(YEAR(@De), MONTH(@De), 1);
        SET @Qtd   = CASE @Agrupamento
                         WHEN 'DIA' THEN DATEDIFF(DAY, @De, @Ate) + 1
                         WHEN 'MES' THEN DATEDIFF(MONTH, @De, @Ate) + 1
                         ELSE DATEDIFF(MONTH, @De, @Ate) / @MesesGrupo + 1
                     END;

        ;WITH n AS (SELECT TOP (@Qtd) CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS N
                    FROM sys.all_objects a CROSS JOIN sys.all_objects b)
        INSERT INTO @Quadros (ORDEM, INICIO, FIM)
        SELECT n.N + 1,
               CASE @Agrupamento WHEN 'DIA' THEN DATEADD(DAY, n.N, @De)
                                 WHEN 'MES' THEN CASE WHEN n.N = 0 THEN @De ELSE DATEADD(MONTH, n.N, @MesDe) END
                                 ELSE CASE WHEN n.N = 0 THEN @De ELSE DATEADD(MONTH, n.N * @MesesGrupo, @MesDe) END
               END,
               CASE @Agrupamento WHEN 'DIA' THEN DATEADD(DAY, n.N, @De)
                                 WHEN 'MES' THEN CASE WHEN EOMONTH(DATEADD(MONTH, n.N, @MesDe)) > @Ate THEN @Ate ELSE EOMONTH(DATEADD(MONTH, n.N, @MesDe)) END
                                 ELSE CASE WHEN DATEADD(DAY, -1, DATEADD(MONTH, (n.N + 1) * @MesesGrupo, @MesDe)) > @Ate THEN @Ate
                                           ELSE DATEADD(DAY, -1, DATEADD(MONTH, (n.N + 1) * @MesesGrupo, @MesDe)) END
               END
        FROM n;

        IF @SaldoAcumulado = 1
        BEGIN
            SET @EtapaAtual = 'Saldo das contas';
            SELECT @SaldoContas = ISNULL(SUM(s.SALDO), 0)
            FROM BANCO.Conta c WITH (NOLOCK)
            CROSS APPLY BANCO.fn_BANCO_Conta_Saldo(c.ID_CONTA, @Hoje) s
            WHERE c.ATIVO = 1
              AND c.MOSTRA_SALDO = 1
              AND c.DT_EXCLUSAO IS NULL
              AND s.TEM_SALDO = 1
              AND (@IdEmpresa IS NULL OR c.ID_EMPRESA = @IdEmpresa);

            -- o que está em aberto entre hoje e o início do período entra no saldo de partida
            IF @De > @Hoje
            BEGIN
                DECLARE @AteAntes DATE = DATEADD(DAY, -1, @De);
                SELECT @SaldoContas = @SaldoContas + ISNULL(SUM(b.ABERTO_C - b.ABERTO_D), 0)
                FROM FIN.fn_FIN_Agenda_Base(@Hoje, @AteAntes, @VerPagar, @VerReceber, 0, @IdEmpresa, @IncluiProjecao) b
                OPTION (RECOMPILE);
            END;
        END;

        SET @EtapaAtual = 'Consulta';
        ;WITH soma AS
        (
            SELECT q.ORDEM,
                   ISNULL(SUM(CASE WHEN b.TIPO = 'P' THEN 1 ELSE 0 END), 0)                                     AS QTD_PAGAR,
                   ISNULL(SUM(CASE WHEN b.TIPO = 'R' THEN 1 ELSE 0 END), 0)                                     AS QTD_RECEBER,
                   ISNULL(SUM(CASE WHEN b.ABERTO > 0 AND b.DT_VENCIMENTO < @Hoje THEN 1 ELSE 0 END), 0)         AS QTD_VENCIDAS,
                   ISNULL(SUM(CASE WHEN b.PREVISAO = 1 THEN 1 ELSE 0 END), 0)                                   AS QTD_PREVISAO,
                   ISNULL(SUM(CASE WHEN b.PROJECAO = 1 THEN 1 ELSE 0 END), 0)                                   AS QTD_PROJECAO,
                   ISNULL(SUM(b.VALOR_D), 0)                                                    AS TOTAL_D,
                   ISNULL(SUM(b.VALOR_C), 0)                                                    AS TOTAL_C,
                   ISNULL(SUM(CASE WHEN b.DT_VENCIMENTO >= @Hoje THEN b.ABERTO_C - b.ABERTO_D ELSE 0 END), 0) AS LIQUIDO_FUTURO
            FROM @Quadros q
            LEFT JOIN (SELECT x.*,
                              CASE @Agrupamento WHEN 'DIA' THEN DATEDIFF(DAY, @De, x.DT_VENCIMENTO)
                                                WHEN 'MES' THEN DATEDIFF(MONTH, @De, x.DT_VENCIMENTO)
                                                ELSE DATEDIFF(MONTH, @De, x.DT_VENCIMENTO) / @MesesGrupo END + 1 AS ORDEM_QUADRO
                       FROM FIN.fn_FIN_Agenda_Base(@De, @Ate, @VerPagar, @VerReceber, @IncluiRealizado, @IdEmpresa, @IncluiProjecao) x) b
                   ON b.ORDEM_QUADRO = q.ORDEM
            GROUP BY q.ORDEM
        )
        SELECT q.ORDEM,
               q.INICIO,
               q.FIM,
               CAST(CASE WHEN @Hoje BETWEEN q.INICIO AND q.FIM THEN 1 ELSE 0 END AS BIT)  AS TEM_HOJE,
               CAST(s.QTD_PAGAR AS INT)                                                   AS QTD_PAGAR,
               CAST(s.QTD_RECEBER AS INT)                                                 AS QTD_RECEBER,
               CAST(s.QTD_VENCIDAS AS INT)                                                AS QTD_VENCIDAS,
               CAST(s.QTD_PREVISAO AS INT)                                                AS QTD_PREVISAO,
               CAST(s.QTD_PROJECAO AS INT)                                                AS QTD_PROJECAO,
               CAST(CASE WHEN @VerTotais = 1 THEN s.TOTAL_D END AS DECIMAL(18,2))                 AS TOTAL_D,
               CAST(CASE WHEN @VerTotais = 1 THEN s.TOTAL_C END AS DECIMAL(18,2))                 AS TOTAL_C,
               CAST(CASE WHEN @VerTotais = 1 THEN s.TOTAL_C - s.TOTAL_D END AS DECIMAL(18,2))     AS SALDO,
               CAST(CASE WHEN @SaldoAcumulado = 1 AND q.FIM >= @Hoje
                         THEN @SaldoContas + SUM(s.LIQUIDO_FUTURO) OVER (ORDER BY q.ORDEM ROWS UNBOUNDED PRECEDING) END AS DECIMAL(18,2)) AS SALDO_PREVISTO
        FROM @Quadros q
        INNER JOIN soma s ON s.ORDEM = q.ORDEM
        ORDER BY q.ORDEM
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o calendário da agenda. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Agenda_Resumo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Agenda_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Barra de totais e quadros do topo da tela inicial (agenda
                financeira, P03/P04, etapa 04h1), para o período @De a @Ate:
                  - o que o usuário pode fazer (ver pagar e receber, ver
                    totais, exportar, atalhos: incluir conta a pagar e a
                    receber, extrato, fechamento de caixa, transferência);
                  - quantidade e totais D (a pagar), C (a receber) e Saldo
                    (C - D) do período, e o realizado quando a opção está
                    ligada;
                  - "Em atraso": parcelas em aberto vencidas antes de hoje
                    (fora do período escolhido), quantidade e valor;
                  - saldo de hoje nas contas (ativas e que mostram saldo) e
                    saldo previsto no fim do período (saldo de hoje + o que
                    está em aberto de hoje até @Ate; não conta o atraso).
                P04: sem VER_TOTAIS em FIN_AGENDA, todos os valores somados
                voltam NULL (as quantidades continuam). @IncluiRealizado e
                @SaldoAcumulado NULL = preferência do usuário.
                Permissão: VER em FIN_AGENDA. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04h1).
    v1.1 (27/11/2026) - PERIODO_MAX_DIAS e ATUALIZAR_MINUTOS (parâmetro
                        AGENDA_ATUALIZAR_MIN), para a tela (etapa 04h2).
    v1.2 (06/12/2026) - P02e2: meses não gerados das ocorrências mensais entram
                        nos totais e no saldo previsto como projeção
                        (@IncluiProjecao, NULL = preferência; colunas
                        INCLUI_PROJECAO, QTD_PROJECAO, PROJECAO_D e PROJECAO_C).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Agenda_Resumo @IdUsuario = 2, @De = '2026-11-01', @Ate = '2026-11-30';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Agenda_Resumo]
    @IdUsuario        INT,
    @De               DATE,
    @Ate              DATE,
    @IdEmpresa        INT = NULL,
    @IncluiRealizado  BIT = NULL,
    @SaldoAcumulado   BIT = NULL,
    @IncluiProjecao   BIT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Agenda_Resumo]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje         DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @MaxDias      INT;
    DECLARE @VerPagar     BIT;
    DECLARE @VerReceber   BIT;
    DECLARE @VerTotais    BIT;
    DECLARE @SaldoContas  DECIMAL(18,2) = NULL;
    DECLARE @AbertoFuturo DECIMAL(18,2) = 0;
    DECLARE @AtrasoQtdP   INT = 0, @AtrasoQtdR INT = 0;
    DECLARE @AtrasoD      DECIMAL(18,2) = 0, @AtrasoC DECIMAL(18,2) = 0;
    DECLARE @Ontem        DATE;
    DECLARE @AtualizarMin INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_AGENDA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver a agenda financeira.', 1;

        SET @EtapaAtual = 'Período';
        IF @De IS NULL OR @Ate IS NULL
            THROW 50001, N'Informe o período.', 1;
        IF @Ate < @De
            THROW 50001, N'A data final não pode ser antes da inicial.', 1;
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('AGENDA_PERIODO_MAX_DIAS'), 3700);
        IF @MaxDias NOT BETWEEN 31 AND 7400 SET @MaxDias = 3700;
        IF DATEDIFF(DAY, @De, @Ate) + 1 > @MaxDias
            THROW 50001, N'Período longo demais para a agenda. Escolha um período menor.', 1;

        SET @AtualizarMin = ISNULL(SIS.fn_SIS_Parametro_Inteiro('AGENDA_ATUALIZAR_MIN'), 5);
        IF @AtualizarMin NOT BETWEEN 0 AND 240 SET @AtualizarMin = 5;

        SET @EtapaAtual = 'Permissões e preferências';
        SET @VerPagar   = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @VerReceber = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        SET @VerTotais  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_AGENDA', 'VER_TOTAIS');
        IF @IncluiRealizado IS NULL
            SET @IncluiRealizado = CASE WHEN SIS.fn_SIS_Preferencia_Valor(@IdUsuario, 'INICIO_INCLUI_REALIZADO') = N'S' THEN 1 ELSE 0 END;
        IF @IncluiProjecao IS NULL
            SET @IncluiProjecao = CASE WHEN SIS.fn_SIS_Preferencia_Valor(@IdUsuario, 'INICIO_INCLUI_PROJECAO') = N'S' THEN 1 ELSE 0 END;
        IF @SaldoAcumulado IS NULL
            SET @SaldoAcumulado = CASE WHEN SIS.fn_SIS_Preferencia_Valor(@IdUsuario, 'INICIO_SALDO_ACUMULADO') = N'S' THEN 1 ELSE 0 END;
        IF @VerTotais = 0 SET @SaldoAcumulado = 0;

        SET @EtapaAtual = 'Em atraso';
        SET @Ontem = DATEADD(DAY, -1, @Hoje);
        SELECT @AtrasoQtdP = ISNULL(SUM(CASE WHEN b.TIPO = 'P' THEN 1 ELSE 0 END), 0),
               @AtrasoQtdR = ISNULL(SUM(CASE WHEN b.TIPO = 'R' THEN 1 ELSE 0 END), 0),
               @AtrasoD    = ISNULL(SUM(b.ABERTO_D), 0),
               @AtrasoC    = ISNULL(SUM(b.ABERTO_C), 0)
        FROM FIN.fn_FIN_Agenda_Base('19000101', @Ontem, @VerPagar, @VerReceber, 0, @IdEmpresa, 0) b
        OPTION (RECOMPILE);

        IF @SaldoAcumulado = 1
        BEGIN
            SET @EtapaAtual = 'Saldo das contas';
            SELECT @SaldoContas = ISNULL(SUM(s.SALDO), 0)
            FROM BANCO.Conta c WITH (NOLOCK)
            CROSS APPLY BANCO.fn_BANCO_Conta_Saldo(c.ID_CONTA, @Hoje) s
            WHERE c.ATIVO = 1
              AND c.MOSTRA_SALDO = 1
              AND c.DT_EXCLUSAO IS NULL
              AND s.TEM_SALDO = 1
              AND (@IdEmpresa IS NULL OR c.ID_EMPRESA = @IdEmpresa);

            -- saldo previsto no fim do período: o que está em aberto de hoje até @Ate
            IF @Ate >= @Hoje
                SELECT @AbertoFuturo = ISNULL(SUM(b.ABERTO_C - b.ABERTO_D), 0)
                FROM FIN.fn_FIN_Agenda_Base(@Hoje, @Ate, @VerPagar, @VerReceber, 0, @IdEmpresa, @IncluiProjecao) b
                OPTION (RECOMPILE);
        END;

        SET @EtapaAtual = 'Consulta';
        SELECT @De                                                                          AS DE,
               @Ate                                                                         AS ATE,
               @Hoje                                                                        AS HOJE,
               @MaxDias                                                                     AS PERIODO_MAX_DIAS,
               @AtualizarMin                                                                AS ATUALIZAR_MINUTOS,
               @VerPagar                                                                    AS VER_PAGAR,
               @VerReceber                                                                  AS VER_RECEBER,
               @VerTotais                                                                   AS VER_TOTAIS,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_AGENDA', 'EXPORTAR')               AS PODE_EXPORTAR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'INCLUIR')                 AS PODE_INCLUIR_PAGAR,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'INCLUIR')               AS PODE_INCLUIR_RECEBER,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_EXTRATO', 'VER')                 AS PODE_EXTRATO,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_CAIXA', 'VER')                   AS PODE_CAIXA,
               SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'BANCO_TRANSFERENCIA', 'INCLUIR')       AS PODE_TRANSFERIR,
               CAST(ISNULL(@IncluiRealizado, 0) AS BIT)                                     AS INCLUI_REALIZADO,
               CAST(ISNULL(@SaldoAcumulado, 0) AS BIT)                                      AS SALDO_ACUMULADO,
               CAST(ISNULL(@IncluiProjecao, 0) AS BIT)                                      AS INCLUI_PROJECAO,
               CAST(ISNULL(SUM(CASE WHEN b.TIPO = 'P' THEN 1 ELSE 0 END), 0) AS INT)        AS QTD_PAGAR,
               CAST(ISNULL(SUM(CASE WHEN b.TIPO = 'R' THEN 1 ELSE 0 END), 0) AS INT)        AS QTD_RECEBER,
               CAST(ISNULL(SUM(CASE WHEN b.PREVISAO = 1 THEN 1 ELSE 0 END), 0) AS INT)      AS QTD_PREVISAO,
               CAST(ISNULL(SUM(CASE WHEN b.PROJECAO = 1 THEN 1 ELSE 0 END), 0) AS INT)      AS QTD_PROJECAO,
               CAST(CASE WHEN @VerTotais = 1 THEN ISNULL(SUM(CASE WHEN b.PROJECAO = 1 THEN b.VALOR_D ELSE 0 END), 0) END AS DECIMAL(18,2)) AS PROJECAO_D,
               CAST(CASE WHEN @VerTotais = 1 THEN ISNULL(SUM(CASE WHEN b.PROJECAO = 1 THEN b.VALOR_C ELSE 0 END), 0) END AS DECIMAL(18,2)) AS PROJECAO_C,
               CAST(CASE WHEN @VerTotais = 1 THEN ISNULL(SUM(b.VALOR_D), 0) END AS DECIMAL(18,2))                 AS TOTAL_D,
               CAST(CASE WHEN @VerTotais = 1 THEN ISNULL(SUM(b.VALOR_C), 0) END AS DECIMAL(18,2))                 AS TOTAL_C,
               CAST(CASE WHEN @VerTotais = 1 THEN ISNULL(SUM(b.VALOR_C - b.VALOR_D), 0) END AS DECIMAL(18,2))     AS SALDO,
               CAST(CASE WHEN @VerTotais = 1 THEN ISNULL(SUM(CASE WHEN b.TIPO = 'P' THEN b.REALIZADO ELSE 0 END), 0) END AS DECIMAL(18,2)) AS REALIZADO_D,
               CAST(CASE WHEN @VerTotais = 1 THEN ISNULL(SUM(CASE WHEN b.TIPO = 'R' THEN b.REALIZADO ELSE 0 END), 0) END AS DECIMAL(18,2)) AS REALIZADO_C,
               CAST(ISNULL(@AtrasoQtdP, 0) AS INT)                                          AS ATRASO_QTD_PAGAR,
               CAST(ISNULL(@AtrasoQtdR, 0) AS INT)                                          AS ATRASO_QTD_RECEBER,
               CAST(CASE WHEN @VerTotais = 1 THEN ISNULL(@AtrasoD, 0) END AS DECIMAL(18,2)) AS ATRASO_D,
               CAST(CASE WHEN @VerTotais = 1 THEN ISNULL(@AtrasoC, 0) END AS DECIMAL(18,2)) AS ATRASO_C,
               CAST(CASE WHEN @SaldoAcumulado = 1 THEN ISNULL(@SaldoContas, 0) END AS DECIMAL(18,2))                       AS SALDO_CONTAS_HOJE,
               CAST(CASE WHEN @SaldoAcumulado = 1 AND @Ate >= @Hoje THEN ISNULL(@SaldoContas, 0) + ISNULL(@AbertoFuturo, 0) END AS DECIMAL(18,2)) AS SALDO_PREVISTO_FIM
        FROM FIN.fn_FIN_Agenda_Base(@De, @Ate, @VerPagar, @VerReceber, @IncluiRealizado, @IdEmpresa, @IncluiProjecao) b
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar a agenda. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Preferencia.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [SIS].[Preferencia] e dos parâmetros dos padrões
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 27/11/2026
  Descrição   : Preferências que cada usuário escolhe para si (P03 tela
                inicial e P06 tema, aprovados pelo Celso em 27/11/2026, etapa
                04h) e os parâmetros com o padrão de cada uma (nível 1: os dois
                administradores mudam pela tela Parâmetros de uso). Também o
                período máximo da agenda (AGENDA_PERIODO_MAX_DIAS) e de quanto
                em quanto tempo a tela inicial se atualiza sozinha
                (AGENDA_ATUALIZAR_MIN).
                Parâmetros: só insere o que falta (regra 39); NIVEL_MINIMO,
                OPCOES e DESCRICAO são da instalação e são acertados sempre.
                Catálogo: insere o que falta e acerta nome, descrição, grupo,
                tipo, opções, faixa e ordem (é da instalação, nunca do
                usuário); as escolhas dos usuários ficam intocadas.
  Changelog:
    v1.0 (27/11/2026) - Criação (etapa 04h1).
    v1.1 (27/11/2026) - AGENDA_ATUALIZAR_MIN (sugestão aprovada na 04h2).
    v1.2 (27/11/2026) - FONTE_TAMANHO e FONTE_TAMANHO_PADRAO (tamanho das letras
                        em todas as telas; pedido do Celso, 04h2e).
    v1.3 (06/12/2026) - P02e2: INICIO_INCLUI_PROJECAO (mostrar na tela inicial
                        os meses ainda não gerados das ocorrências mensais
                        como projeção; padrão S, pedido P03 do Celso).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;
CREATE TABLE #CargaParametro
(
    CHAVE      VARCHAR(60)    NOT NULL,
    VALOR      NVARCHAR(400)  NOT NULL,
    TIPO       VARCHAR(10)    NOT NULL,
    DESCRICAO  NVARCHAR(400)  NOT NULL,
    MODULO     VARCHAR(10)    NOT NULL,
    OPCOES     NVARCHAR(400)  NOT NULL
);

INSERT INTO #CargaParametro (CHAVE, VALOR, TIPO, DESCRICAO, MODULO, OPCOES)
VALUES
    ('INICIO_VISAO_PADRAO', N'CALENDARIO', 'TEXTO',
     N'Tela inicial: como abre para quem não escolheu nas Preferências (lista dos lançamentos ou calendário).', 'FIN', N'CALENDARIO;LISTA'),
    ('INICIO_PERIODO_PADRAO', N'MES', 'TEXTO',
     N'Tela inicial: período que abre para quem não escolheu nas Preferências.', 'FIN', N'SEMANA;QUINZENA;MES;BIMESTRE;TRIMESTRE;QUADRIMESTRE;ANO;ANOS'),
    ('INICIO_ANOS_PADRAO', N'2', 'INTEIRO',
     N'Tela inicial: quantos anos mostra quando o período é "Vários anos" (de 2 a 10).', 'FIN', N''),
    ('INICIO_INCLUI_REALIZADO_PADRAO', N'N', 'SN',
     N'Tela inicial: além do que está em aberto, mostra também o que já foi pago ou recebido (pelo vencimento).', 'FIN', N''),
    ('INICIO_SALDO_ACUMULADO_PADRAO', N'S', 'SN',
     N'Tela inicial: mostra o saldo previsto acumulado (saldo de hoje nas contas mais o que vence até cada dia). Só para quem pode ver os totais.', 'FIN', N''),
    ('INICIO_INCLUI_PROJECAO_PADRAO', N'S', 'SN',
     N'Tela inicial: os meses das ocorrências mensais ainda não gerados entram como projeção (linha travada, cor própria) nos totais, no saldo previsto e na lista.', 'FIN', N''),
    ('AGENDA_PERIODO_MAX_DIAS', N'3700', 'INTEIRO',
     N'Tela inicial: período mais longo que a agenda aceita, em dias (3700 = cerca de 10 anos).', 'FIN', N''),
    ('AGENDA_ATUALIZAR_MIN', N'5', 'INTEIRO',
     N'Tela inicial: de quantos em quantos minutos ela se atualiza sozinha enquanto está aberta (0 = não atualiza sozinha).', 'FIN', N''),
    ('TEMA_PADRAO', N'SISTEMA', 'TEXTO',
     N'Tema das telas para quem não escolheu nas Preferências: seguir o Windows (claro ou escuro), sempre claro ou sempre escuro.', 'SIS', N'SISTEMA;CLARO;ESCURO'),
    ('FONTE_TAMANHO_PADRAO', N'NORMAL', 'TEXTO',
     N'Tamanho das letras das telas para quem não escolheu nas Preferências.', 'SIS', N'PEQUENA;NORMAL;GRANDE;MUITO_GRANDE');

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, 1, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = c.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = 1, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> 1 OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

DROP TABLE IF EXISTS #CargaParametro;
GO

DROP TABLE IF EXISTS #CargaPreferencia;
CREATE TABLE #CargaPreferencia
(
    CODIGO           VARCHAR(40)    NOT NULL,
    NOME             NVARCHAR(80)   NOT NULL,
    DESCRICAO        NVARCHAR(400)  NOT NULL,
    GRUPO            NVARCHAR(60)   NOT NULL,
    TIPO             VARCHAR(10)    NOT NULL,
    OPCOES           NVARCHAR(400)  NOT NULL,
    VALOR_MINIMO     INT            NULL,
    VALOR_MAXIMO     INT            NULL,
    CHAVE_PARAMETRO  VARCHAR(60)    NOT NULL,
    ORDEM            SMALLINT       NOT NULL
);

INSERT INTO #CargaPreferencia (CODIGO, NOME, DESCRICAO, GRUPO, TIPO, OPCOES, VALOR_MINIMO, VALOR_MAXIMO, CHAVE_PARAMETRO, ORDEM)
VALUES
    ('INICIO_VISAO', N'Abrir a tela inicial em', N'Lista dos lançamentos, linha a linha, ou calendário com os totais de cada dia ou mês.',
     N'Tela inicial', 'TEXTO', N'CALENDARIO;LISTA', NULL, NULL, 'INICIO_VISAO_PADRAO', 10),
    ('INICIO_PERIODO', N'Período ao abrir', N'Período que a tela inicial mostra ao abrir. Dá para trocar na hora, na própria tela.',
     N'Tela inicial', 'TEXTO', N'SEMANA;QUINZENA;MES;BIMESTRE;TRIMESTRE;QUADRIMESTRE;ANO;ANOS', NULL, NULL, 'INICIO_PERIODO_PADRAO', 20),
    ('INICIO_ANOS', N'Quantos anos em "Vários anos"', N'Usado quando o período é "Vários anos".',
     N'Tela inicial', 'INTEIRO', N'', 2, 10, 'INICIO_ANOS_PADRAO', 30),
    ('INICIO_INCLUI_REALIZADO', N'Mostrar também o que já foi pago ou recebido', N'Sem esta opção, a agenda mostra só o que está em aberto (o saldo de cada parcela).',
     N'Tela inicial', 'SN', N'', NULL, NULL, 'INICIO_INCLUI_REALIZADO_PADRAO', 40),
    ('INICIO_SALDO_ACUMULADO', N'Mostrar o saldo previsto acumulado', N'Saldo de hoje nas contas mais o que vence até cada dia. Aparece só para quem pode ver os totais.',
     N'Tela inicial', 'SN', N'', NULL, NULL, 'INICIO_SALDO_ACUMULADO_PADRAO', 50),
    ('INICIO_INCLUI_PROJECAO', N'Mostrar a projeção das ocorrências mensais', N'Os meses das contas que se repetem (energia, internet, aluguel...) ainda não lançados aparecem como previsão, travados e com cor própria, e entram nos totais.',
     N'Tela inicial', 'SN', N'', NULL, NULL, 'INICIO_INCLUI_PROJECAO_PADRAO', 45),
    ('TEMA', N'Tema das telas', N'Seguir o Windows (claro ou escuro), sempre claro ou sempre escuro.',
     N'Aparência', 'TEXTO', N'SISTEMA;CLARO;ESCURO', NULL, NULL, 'TEMA_PADRAO', 10),
    ('FONTE_TAMANHO', N'Tamanho das letras', N'Aumenta ou diminui as letras (e o resto da tela junto) em todas as telas do sistema, só para você.',
     N'Aparência', 'TEXTO', N'PEQUENA;NORMAL;GRANDE;MUITO_GRANDE', NULL, NULL, 'FONTE_TAMANHO_PADRAO', 20);

INSERT INTO SIS.Preferencia (CODIGO, NOME, DESCRICAO, GRUPO, TIPO, OPCOES, VALOR_MINIMO, VALOR_MAXIMO, CHAVE_PARAMETRO, ORDEM, USUARIO_CRIACAO)
SELECT c.CODIGO, c.NOME, c.DESCRICAO, c.GRUPO, c.TIPO, c.OPCOES, c.VALOR_MINIMO, c.VALOR_MAXIMO, c.CHAVE_PARAMETRO, c.ORDEM, N'instalacao'
FROM #CargaPreferencia c
WHERE NOT EXISTS (SELECT 1 FROM SIS.Preferencia p WHERE p.CODIGO = c.CODIGO);

UPDATE p
   SET p.NOME = c.NOME, p.DESCRICAO = c.DESCRICAO, p.GRUPO = c.GRUPO, p.TIPO = c.TIPO, p.OPCOES = c.OPCOES,
       p.VALOR_MINIMO = c.VALOR_MINIMO, p.VALOR_MAXIMO = c.VALOR_MAXIMO, p.CHAVE_PARAMETRO = c.CHAVE_PARAMETRO, p.ORDEM = c.ORDEM,
       p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Preferencia p
INNER JOIN #CargaPreferencia c ON c.CODIGO = p.CODIGO
WHERE p.NOME <> c.NOME OR p.DESCRICAO <> c.DESCRICAO OR p.GRUPO <> c.GRUPO OR p.TIPO <> c.TIPO OR p.OPCOES <> c.OPCOES
   OR ISNULL(p.VALOR_MINIMO, -1) <> ISNULL(c.VALOR_MINIMO, -1) OR ISNULL(p.VALOR_MAXIMO, -1) <> ISNULL(c.VALOR_MAXIMO, -1)
   OR p.CHAVE_PARAMETRO <> c.CHAVE_PARAMETRO OR p.ORDEM <> c.ORDEM;

DROP TABLE IF EXISTS #CargaPreferencia;
GO

PRINT N'Pacote p02e2 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
