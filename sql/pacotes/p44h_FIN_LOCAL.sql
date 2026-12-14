/*******************************************************************************
  Pacote      : P44h - achado 01 da Renata: so contabil fora das listas de contas a pagar/receber e da movimentacao do parceiro (FIN_Lancamento_Listar v1.4, FIN_Parceiro_Movimento_Resumo v1.1, FIN_LISTA_OCULTA_SO_CONTABIL); banco continua 3.3
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 14/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes do P44 ja rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P44h_Homologacao_So_Contabil.sql, 04f2a e 04f2d, e os testes das telas.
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
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Lista das telas Contas a pagar (@Tipo P) e Contas a receber
                (@Tipo R) e da aba Movimentação do Parceiro (@Tipo NULL com
                @IdPessoa: os dois tipos que o usuário pode ver).
                @Visao PARCELA (padrão): uma linha por vencimento.
                @Visao LANCAMENTO: uma linha por lançamento (vencimento = o
                primeiro das parcelas filtradas; valores = todas as parcelas).
                @Situacao: EM_ABERTO (aberta + parcial), ABERTA, PARCIAL, PAGA,
                CANCELADA, VENCIDA (em aberto e vencida), HOJE (em aberto
                vencendo hoje), A_VENCER (em aberto, de amanhã até
                FIN_LISTA_DIAS_A_VENCER dias) ou vazio (todas; sem as
                canceladas quando FIN_LISTA_OCULTA_CANCELADAS = S).
                @Integracao (v1.4, achado 01 da Renata, 14/12/2026): vazio =
                sem os "só contábil" quando FIN_LISTA_OCULTA_SO_CONTABIL = S
                (registro só para a contabilidade, não é conta do cliente nem
                do fornecedor; continua no livro caixa); TODAS; SO_CONTABIL
                (só eles); SEM_SO_CONTABIL. Devolve a coluna INTEGRACAO (a última).
                @CampoData escolhe a data do período (@VencDe/@VencAte):
                VENCIMENTO (padrão), EMISSAO ou COMPETENCIA (mês).
                Filtros opcionais por período, empresa, centro,
                parceiro, conta do plano, lote, documento, texto e valor.
                Paginação (@Pagina, @PorPagina; padrão FIN_LISTA_POR_PAGINA:
                a página é escolhida antes de buscar os detalhes) e
                totais do filtro inteiro em cada linha (TOTAL_*). Não lista o
                que está na lixeira. Permissão: VER em FIN_PAGAR / FIN_RECEBER.
                Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (25/11/2026) - Etapa 04f2a: situações HOJE e A_VENCER, período por
                        emissão ou competência (@CampoData) e canceladas fora
                        de "todas" pelo parâmetro FIN_LISTA_OCULTA_CANCELADAS.
    v1.2 (26/11/2026) - Etapa 04f2c (P27): filtro de pendências (@Pendencia
                        COM, AUTOMATICA, MANUAL, MINHAS, ATRASADA ou BLOQUEIA;
                        @PendenciaCodigo = tipo manual ou regra automática) e
                        colunas QTD_PENDENCIAS, PENDENCIAS (texto), PENDENCIA_
                        BLOQUEIA e PENDENCIA_ATRASADA, calculadas só para as
                        linhas da página (FIN.fn_FIN_Lancamento_Pendencias).
    v1.3 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.4 (14/12/2026) - P44 (achado 01 da Renata): "só contábil" fora da lista
                        por padrão (@Integracao, FIN_LISTA_OCULTA_SO_CONTABIL)
                        e coluna INTEGRACAO.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Listar @IdUsuario = 2, @Tipo = 'R', @Situacao = 'EM_ABERTO';
    -- EXEC FIN.FIN_Lancamento_Listar @IdUsuario = 2, @Tipo = 'P', @Visao = 'LANCAMENTO', @Texto = N'cimento';
    -- EXEC FIN.FIN_Lancamento_Listar @IdUsuario = 2, @Tipo = 'R', @Situacao = 'A_VENCER', @CampoData = 'EMISSAO', @VencDe = '2026-01-01';
    -- EXEC FIN.FIN_Lancamento_Listar @IdUsuario = 2, @Tipo = 'P', @Pendencia = 'COM', @Visao = 'LANCAMENTO';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Listar]
    @IdUsuario      INT,
    @Tipo           CHAR(1)        = NULL,
    @Visao          VARCHAR(12)    = 'PARCELA',
    @Situacao       VARCHAR(12)    = NULL,
    @VencDe         DATE           = NULL,
    @VencAte        DATE           = NULL,
    @CampoData      VARCHAR(12)    = 'VENCIMENTO',
    @IdEmpresa      INT            = NULL,
    @IdCentroCusto  INT            = NULL,
    @IdPessoa       INT            = NULL,
    @IdPlanoConta   INT            = NULL,
    @IdLote         BIGINT         = NULL,
    @IdLancamento   BIGINT         = NULL,
    @Documento      NVARCHAR(40)   = NULL,
    @Texto          NVARCHAR(100)  = NULL,
    @ValorDe        DECIMAL(18,2)  = NULL,
    @ValorAte       DECIMAL(18,2)  = NULL,
    @Ordem          VARCHAR(12)    = 'VENCIMENTO',
    @Pagina         INT            = 1,
    @PorPagina      INT            = NULL,
    @Pendencia      VARCHAR(12)    = NULL,
    @PendenciaCodigo VARCHAR(20)   = NULL,
    @Integracao     VARCHAR(16)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @VeP        BIT;
    DECLARE @VeR        BIT;
    DECLARE @Hoje       DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Termo      NVARCHAR(102);
    DECLARE @Digitos    VARCHAR(100);
    DECLARE @Linhas     INT = 0;
    DECLARE @TotValor   DECIMAL(18,2) = 0;
    DECLARE @TotBaixado DECIMAL(18,2) = 0;
    DECLARE @TotSaldo   DECIMAL(18,2) = 0;
    DECLARE @DiasAVencer INT;
    DECLARE @OcultaCanc  BIT;
    DECLARE @OcultaSoCont BIT;

    DROP TABLE IF EXISTS #F;
    DROP TABLE IF EXISTS #G;
    DROP TABLE IF EXISTS #T;
    DROP TABLE IF EXISTS #Pg;
    DROP TABLE IF EXISTS #PendL;

    BEGIN TRY
        SET @Tipo = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Tipo, '')))), '');
        SET @VeP  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @VeR  = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        IF (@Tipo = 'P' AND @VeP = 0) OR (@Tipo = 'R' AND @VeR = 0) OR (@Tipo IS NULL AND @VeP = 0 AND @VeR = 0)
            THROW 50001, N'Você não tem permissão para ver estes lançamentos.', 1;
        IF @Tipo IS NOT NULL AND @Tipo NOT IN ('P', 'R')
            THROW 50001, N'Tipo inválido.', 1;

        SET @Visao     = CASE WHEN UPPER(ISNULL(@Visao, '')) = 'LANCAMENTO' THEN 'LANCAMENTO' ELSE 'PARCELA' END;
        SET @Situacao  = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Situacao, '')))), '');
        SET @Ordem     = UPPER(ISNULL(@Ordem, 'VENCIMENTO'));
        SET @CampoData = CASE UPPER(ISNULL(@CampoData, '')) WHEN 'EMISSAO' THEN 'EMISSAO' WHEN 'COMPETENCIA' THEN 'COMPETENCIA' ELSE 'VENCIMENTO' END;
        SET @DiasAVencer = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_DIAS_A_VENCER'), 7);
        IF @DiasAVencer NOT BETWEEN 1 AND 365 SET @DiasAVencer = 7;
        SET @OcultaCanc  = ISNULL(SIS.fn_SIS_Parametro_SN('FIN_LISTA_OCULTA_CANCELADAS'), 1);
        SET @OcultaSoCont = ISNULL(SIS.fn_SIS_Parametro_SN('FIN_LISTA_OCULTA_SO_CONTABIL'), 1);
        SET @Integracao  = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Integracao, '')))), '');
        IF @Integracao IS NOT NULL AND @Integracao NOT IN ('TODAS', 'SO_CONTABIL', 'SEM_SO_CONTABIL')
            THROW 50001, N'Filtro de integração contábil inválido.', 1;
        IF @Integracao IS NULL
            SET @Integracao = CASE WHEN @OcultaSoCont = 1 THEN 'SEM_SO_CONTABIL' ELSE 'TODAS' END;
        SET @Pagina    = CASE WHEN ISNULL(@Pagina, 1) < 1 THEN 1 ELSE @Pagina END;
        SET @PorPagina = ISNULL(@PorPagina, ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LISTA_POR_PAGINA'), 100));
        IF @PorPagina NOT BETWEEN 10 AND 1000 SET @PorPagina = 100;
        SET @Documento = NULLIF(LTRIM(RTRIM(ISNULL(@Documento, N''))), N'');
        SET @Texto     = NULLIF(LTRIM(RTRIM(ISNULL(@Texto, N''))), N'');
        SET @Termo     = N'%' + REPLACE(REPLACE(REPLACE(ISNULL(@Texto, N''), N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @Digitos   = NULLIF(CONVERT(VARCHAR(100), CAD.fn_CAD_Somente_Digitos(ISNULL(@Texto, N''))), '');
        SET @Pendencia       = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Pendencia, '')))), '');
        SET @PendenciaCodigo = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@PendenciaCodigo, '')))), '');
        IF @PendenciaCodigo IS NOT NULL AND @Pendencia IS NULL SET @Pendencia = 'COM';

        SET @EtapaAtual = 'Filtro';
        SELECT p.ID_PARCELA, p.ID_LANCAMENTO, p.NUMERO, p.DT_VENCIMENTO, p.VALOR, p.VALOR_BAIXADO, p.SALDO, l.DT_EMISSAO,
               ISNULL(pe.NOME, N'') AS PESSOA_NOME
        INTO #F
        FROM FIN.Parcela p WITH (NOLOCK)
        INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN CAD.Pessoa pe    WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        WHERE l.DT_EXCLUSAO IS NULL
          AND ((l.TIPO = 'P' AND @VeP = 1) OR (l.TIPO = 'R' AND @VeR = 1))
          AND (@Tipo IS NULL OR l.TIPO = @Tipo)
          AND (@Integracao = 'TODAS'
               OR (@Integracao = 'SO_CONTABIL'     AND l.INTEGRACAO = 'SO_CONTABIL')
               OR (@Integracao = 'SEM_SO_CONTABIL' AND l.INTEGRACAO <> 'SO_CONTABIL'))
          AND ((@Situacao IS NULL AND (@OcultaCanc = 0 OR p.SITUACAO <> 'CANCELADA'))
               OR (@Situacao = 'EM_ABERTO' AND p.SITUACAO IN ('ABERTA', 'PARCIAL'))
               OR (@Situacao = 'VENCIDA'   AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO < @Hoje)
               OR (@Situacao = 'HOJE'      AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO = @Hoje)
               OR (@Situacao = 'A_VENCER'  AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO > @Hoje AND p.DT_VENCIMENTO <= DATEADD(DAY, @DiasAVencer, @Hoje))
               OR p.SITUACAO = @Situacao)
          AND (@VencDe IS NULL
               OR (@CampoData = 'VENCIMENTO'  AND p.DT_VENCIMENTO >= @VencDe)
               OR (@CampoData = 'EMISSAO'     AND l.DT_EMISSAO >= @VencDe)
               OR (@CampoData = 'COMPETENCIA' AND l.DT_COMPETENCIA >= DATEFROMPARTS(YEAR(@VencDe), MONTH(@VencDe), 1)))
          AND (@VencAte IS NULL
               OR (@CampoData = 'VENCIMENTO'  AND p.DT_VENCIMENTO <= @VencAte)
               OR (@CampoData = 'EMISSAO'     AND l.DT_EMISSAO <= @VencAte)
               OR (@CampoData = 'COMPETENCIA' AND l.DT_COMPETENCIA <= @VencAte))
          AND (@IdEmpresa     IS NULL OR l.ID_EMPRESA = @IdEmpresa)
          AND (@IdCentroCusto IS NULL OR l.ID_CENTRO_CUSTO = @IdCentroCusto)
          AND (@IdPessoa      IS NULL OR l.ID_PESSOA = @IdPessoa)
          AND (@IdPlanoConta  IS NULL OR l.ID_PLANO_CONTA = @IdPlanoConta)
          AND (@IdLote        IS NULL OR l.ID_LOTE = @IdLote OR p.ID_LOTE = @IdLote)
          AND (@IdLancamento  IS NULL OR l.ID_LANCAMENTO = @IdLancamento)
          AND (@Documento     IS NULL OR l.DOCUMENTO LIKE @Documento + N'%')
          AND (@ValorDe       IS NULL OR p.VALOR >= @ValorDe)
          AND (@ValorAte      IS NULL OR p.VALOR <= @ValorAte)
          AND (@Texto IS NULL
               OR l.HISTORICO  COLLATE Latin1_General_CI_AI LIKE @Termo
               OR l.DOCUMENTO  COLLATE Latin1_General_CI_AI LIKE @Termo
               OR l.OBSERVACAO COLLATE Latin1_General_CI_AI LIKE @Termo
               OR pe.NOME      COLLATE Latin1_General_CI_AI LIKE @Termo
               OR pe.NOME_FANTASIA COLLATE Latin1_General_CI_AI LIKE @Termo
               OR (@Digitos IS NOT NULL AND LEN(@Digitos) >= 5 AND pe.CPF_CNPJ LIKE @Digitos + '%')
               OR CONVERT(NVARCHAR(20), l.ID_LANCAMENTO) = @Texto)
        OPTION (RECOMPILE);

        -- P27: filtro de pendências (calcula só para os lançamentos que já passaram pelo filtro)
        IF @Pendencia IS NOT NULL
        BEGIN
            SET @EtapaAtual = 'Pendências';
            SELECT DISTINCT l.ID_LANCAMENTO
            INTO #PendL
            FROM (SELECT DISTINCT ID_LANCAMENTO FROM #F) l
            CROSS APPLY FIN.fn_FIN_Lancamento_Pendencias(l.ID_LANCAMENTO) pd
            WHERE (@Pendencia = 'COM'
                   OR (@Pendencia = 'AUTOMATICA' AND pd.ORIGEM = 'AUTOMATICA')
                   OR (@Pendencia = 'MANUAL'     AND pd.ORIGEM = 'MANUAL')
                   OR (@Pendencia = 'MINHAS'     AND pd.ORIGEM = 'MANUAL' AND pd.ID_USUARIO_RESPONSAVEL = @IdUsuario)
                   OR (@Pendencia = 'ATRASADA'   AND pd.ATRASADA = 1)
                   OR (@Pendencia = 'BLOQUEIA'   AND pd.BLOQUEIA_BAIXA = 1))
              AND (@PendenciaCodigo IS NULL OR pd.CODIGO = @PendenciaCodigo)
              -- só os candidatos: em aberto (automáticas) ou com pendência manual aberta
              AND (EXISTS (SELECT 1 FROM FIN.Parcela p2 WITH (NOLOCK) WHERE p2.ID_LANCAMENTO = l.ID_LANCAMENTO AND p2.SITUACAO IN ('ABERTA', 'PARCIAL'))
                   OR EXISTS (SELECT 1 FROM FIN.Lancamento_Pendencia x WITH (NOLOCK) WHERE x.ID_LANCAMENTO = l.ID_LANCAMENTO AND x.SITUACAO = 'ABERTA' AND x.ATIVO = 1));

            DELETE f FROM #F f WHERE NOT EXISTS (SELECT 1 FROM #PendL x WHERE x.ID_LANCAMENTO = f.ID_LANCAMENTO);
        END;

        -- linhas da página primeiro (só com o que já está em #F); detalhes depois, só para elas
        SET @EtapaAtual = 'Página';
        CREATE TABLE #Pg (ORDEM INT NOT NULL, ID_LANCAMENTO BIGINT NOT NULL, ID_PARCELA BIGINT NULL, DT_VENCIMENTO DATE NULL,
                          QTD INT NULL, VALOR DECIMAL(18,2) NULL, BAIXADO DECIMAL(18,2) NULL, SALDO DECIMAL(18,2) NULL,
                          EM_ABERTO INT NULL, CANCELADAS INT NULL, PRIMEIRA_VENCIDA DATE NULL);

        IF @Visao = 'PARCELA'
        BEGIN
            SELECT @Linhas = COUNT(*), @TotValor = ISNULL(SUM(f.VALOR), 0), @TotBaixado = ISNULL(SUM(f.VALOR_BAIXADO), 0), @TotSaldo = ISNULL(SUM(f.SALDO), 0) FROM #F f;

            INSERT INTO #Pg (ORDEM, ID_LANCAMENTO, ID_PARCELA, DT_VENCIMENTO)
            SELECT ROW_NUMBER() OVER (ORDER BY (SELECT 1)), x.ID_LANCAMENTO, x.ID_PARCELA, x.DT_VENCIMENTO
            FROM (SELECT f.ID_LANCAMENTO, f.ID_PARCELA, f.DT_VENCIMENTO, f.VALOR, f.PESSOA_NOME, f.DT_EMISSAO, f.NUMERO
                  FROM #F f
                  ORDER BY CASE WHEN @Ordem = 'VALOR'    THEN f.VALOR END DESC,
                           CASE WHEN @Ordem = 'PARCEIRO' THEN f.PESSOA_NOME END,
                           CASE WHEN @Ordem = 'EMISSAO'  THEN f.DT_EMISSAO END DESC,
                           f.DT_VENCIMENTO, f.ID_LANCAMENTO, f.NUMERO
                  OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY) x;
        END
        ELSE
        BEGIN
            SELECT g.ID_LANCAMENTO, MIN(g.DT_VENCIMENTO) AS DT_VENCIMENTO, MAX(g.PESSOA_NOME) AS PESSOA_NOME, MAX(g.DT_EMISSAO) AS DT_EMISSAO
            INTO #G
            FROM #F g
            GROUP BY g.ID_LANCAMENTO;

            SELECT p.ID_LANCAMENTO, COUNT(*) AS QTD, SUM(p.VALOR) AS VALOR, SUM(p.VALOR_BAIXADO) AS BAIXADO, SUM(p.SALDO) AS SALDO,
                   SUM(CASE WHEN p.SITUACAO IN ('ABERTA', 'PARCIAL') THEN 1 ELSE 0 END) AS EM_ABERTO,
                   SUM(CASE WHEN p.SITUACAO = 'CANCELADA' THEN 1 ELSE 0 END) AS CANCELADAS,
                   MIN(CASE WHEN p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO < @Hoje THEN p.DT_VENCIMENTO END) AS PRIMEIRA_VENCIDA
            INTO #T
            FROM FIN.Parcela p WITH (NOLOCK)
            INNER JOIN #G g ON g.ID_LANCAMENTO = p.ID_LANCAMENTO
            GROUP BY p.ID_LANCAMENTO;

            SELECT @Linhas = COUNT(*), @TotValor = ISNULL(SUM(t.VALOR), 0), @TotBaixado = ISNULL(SUM(t.BAIXADO), 0), @TotSaldo = ISNULL(SUM(t.SALDO), 0) FROM #T t;

            INSERT INTO #Pg (ORDEM, ID_LANCAMENTO, DT_VENCIMENTO, QTD, VALOR, BAIXADO, SALDO, EM_ABERTO, CANCELADAS, PRIMEIRA_VENCIDA)
            SELECT ROW_NUMBER() OVER (ORDER BY (SELECT 1)), x.ID_LANCAMENTO, x.DT_VENCIMENTO, x.QTD, x.VALOR, x.BAIXADO, x.SALDO, x.EM_ABERTO, x.CANCELADAS, x.PRIMEIRA_VENCIDA
            FROM (SELECT g.ID_LANCAMENTO, g.DT_VENCIMENTO, t.QTD, t.VALOR, t.BAIXADO, t.SALDO, t.EM_ABERTO, t.CANCELADAS, t.PRIMEIRA_VENCIDA
                  FROM #G g
                  INNER JOIN #T t ON t.ID_LANCAMENTO = g.ID_LANCAMENTO
                  ORDER BY CASE WHEN @Ordem = 'VALOR'    THEN t.VALOR END DESC,
                           CASE WHEN @Ordem = 'PARCEIRO' THEN g.PESSOA_NOME END,
                           CASE WHEN @Ordem = 'EMISSAO'  THEN g.DT_EMISSAO END DESC,
                           g.DT_VENCIMENTO, g.ID_LANCAMENTO
                  OFFSET (@Pagina - 1) * @PorPagina ROWS FETCH NEXT @PorPagina ROWS ONLY) x;
        END;

        SET @EtapaAtual = 'Consulta';
        SELECT l.ID_LANCAMENTO, pg.ID_PARCELA, l.TIPO,
               CAST(p.NUMERO AS SMALLINT) AS NUMERO,
               CAST(ISNULL(p.QTD_PARCELAS, pg.QTD) AS SMALLINT) AS QTD_PARCELAS,
               pg.DT_VENCIMENTO,
               CAST(ISNULL(p.VALOR, pg.VALOR) AS DECIMAL(18,2)) AS VALOR,
               CAST(ISNULL(p.VALOR_BAIXADO, pg.BAIXADO) AS DECIMAL(18,2)) AS VALOR_BAIXADO,
               CAST(ISNULL(p.SALDO, pg.SALDO) AS DECIMAL(18,2)) AS SALDO,
               CAST(CASE WHEN p.ID_PARCELA IS NOT NULL THEN p.SITUACAO
                         WHEN pg.CANCELADAS = pg.QTD THEN 'CANCELADA'
                         WHEN pg.EM_ABERTO = 0 THEN 'PAGA'
                         WHEN pg.BAIXADO > 0 THEN 'PARCIAL'
                         ELSE 'ABERTA' END AS VARCHAR(10)) AS SITUACAO,
               CAST(CASE WHEN p.ID_PARCELA IS NOT NULL AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO < @Hoje THEN 1
                         WHEN p.ID_PARCELA IS NULL AND pg.PRIMEIRA_VENCIDA IS NOT NULL THEN 1 ELSE 0 END AS BIT) AS VENCIDA,
               CASE WHEN p.ID_PARCELA IS NOT NULL AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.DT_VENCIMENTO < @Hoje THEN DATEDIFF(DAY, p.DT_VENCIMENTO, @Hoje)
                    WHEN p.ID_PARCELA IS NULL AND pg.PRIMEIRA_VENCIDA IS NOT NULL THEN DATEDIFF(DAY, pg.PRIMEIRA_VENCIDA, @Hoje) ELSE 0 END AS DIAS_ATRASO,
               l.DT_EMISSAO, l.DT_COMPETENCIA, l.DOCUMENTO, l.HISTORICO,
               l.ID_PESSOA, ISNULL(pe.NOME, N'') AS PESSOA_NOME,
               l.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA_NOME,
               l.ID_CENTRO_CUSTO, ISNULL(CONVERT(NVARCHAR(20), cc.CODIGO), N'') AS CENTRO_CODIGO, ISNULL(cc.DESCRICAO, N'') AS CENTRO_DESCRICAO,
               l.ID_PLANO_CONTA, ISNULL(CONVERT(NVARCHAR(12), v.CODIGO), N'') AS PLANO_CODIGO, ISNULL(v.DESCRICAO, N'') AS PLANO_DESCRICAO,
               ISNULL(p.ID_LOTE, l.ID_LOTE) AS ID_LOTE, l.ORIGEM, l.PREVISAO, l.SITUACAO AS LANCAMENTO_SITUACAO,
               @Linhas AS TOTAL_LINHAS, @TotValor AS TOTAL_VALOR, @TotBaixado AS TOTAL_BAIXADO, @TotSaldo AS TOTAL_SALDO,
               ISNULL(pd.QTD, 0) AS QTD_PENDENCIAS, CAST(ISNULL(pd.TEXTO, N'') AS NVARCHAR(1000)) AS PENDENCIAS,
               CAST(ISNULL(pd.BLOQUEIA, 0) AS BIT) AS PENDENCIA_BLOQUEIA, CAST(ISNULL(pd.ATRASADA, 0) AS BIT) AS PENDENCIA_ATRASADA,
               CAST(l.INTEGRACAO AS VARCHAR(12)) AS INTEGRACAO
        FROM #Pg pg
        INNER JOIN FIN.Lancamento l         WITH (NOLOCK) ON l.ID_LANCAMENTO = pg.ID_LANCAMENTO
        INNER JOIN CAD.Empresa e            WITH (NOLOCK) ON e.ID_EMPRESA = l.ID_EMPRESA
        LEFT  JOIN FIN.Parcela p            WITH (NOLOCK) ON p.ID_PARCELA = pg.ID_PARCELA
        LEFT  JOIN CAD.Pessoa pe            WITH (NOLOCK) ON pe.ID_PESSOA = l.ID_PESSOA
        LEFT  JOIN CAD.Centro_Custo cc      WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = l.ID_PLANO_CONTA
        OUTER APPLY (SELECT COUNT(*) AS QTD,
                            STRING_AGG(CONVERT(NVARCHAR(MAX), f.DESCRICAO), N'; ') AS TEXTO,
                            MAX(CAST(f.BLOQUEIA_BAIXA AS INT)) AS BLOQUEIA, MAX(CAST(f.ATRASADA AS INT)) AS ATRASADA
                     FROM FIN.fn_FIN_Lancamento_Pendencias(l.ID_LANCAMENTO) f) pd
        ORDER BY pg.ORDEM;

        DROP TABLE IF EXISTS #F;
        DROP TABLE IF EXISTS #G;
        DROP TABLE IF EXISTS #T;
        DROP TABLE IF EXISTS #Pg;
        DROP TABLE IF EXISTS #PendL;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #F;
            DROP TABLE IF EXISTS #G;
            DROP TABLE IF EXISTS #T;
            DROP TABLE IF EXISTS #Pg;
            DROP TABLE IF EXISTS #PendL;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os lançamentos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Parceiro_Movimento_Resumo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Parceiro_Movimento_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/11/2026
  Descrição   : Resumo do topo da aba Movimentação da ficha do Parceiro.
                Uma linha por tipo (P = a pagar, R = a receber) que o usuário
                pode ver (VER em FIN_PAGAR / FIN_RECEBER):
                  QTD/VALOR_EM_ABERTO   parcelas abertas ou parciais (saldo)
                  QTD/VALOR_VENCIDAS    das em aberto, vencidas antes de hoje
                  QTD/VALOR_PAGO_12M    baixas dos últimos 12 meses (valor
                                        líquido; estorno entra negativo e
                                        anula a original)
                  MEDIA_MENSAL_12M      VALOR_PAGO_12M / 12 (sugestão (b) da
                                        04f2d: ajuda a perceber valor fora do
                                        padrão)
                  DT_ULTIMO_PAGAMENTO   data da baixa mais recente
                Não conta o que está na lixeira nem lançamento cancelado.
                v1.1: nem os "só contábil" quando FIN_LISTA_OCULTA_SO_CONTABIL
                = S (registro só para a contabilidade; achado 01 da Renata).
                Sem permissão em nenhum dos dois tipos: THROW 50001.
                Padrão "Listar": THROW 50001 com mensagem amigável em erro.

  Changelog:
    v1.0 (26/11/2026) - Criação (etapa 04f2d).
    v1.1 (14/12/2026) - P44 (achado 01 da Renata): sem os "só contábil" pelo
                        parâmetro FIN_LISTA_OCULTA_SO_CONTABIL.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Parceiro_Movimento_Resumo @IdUsuario = 2, @IdPessoa = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Parceiro_Movimento_Resumo]
    @IdUsuario INT,
    @IdPessoa  INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Parceiro_Movimento_Resumo]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje       DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Desde      DATE;
    DECLARE @VeP        BIT;
    DECLARE @VeR        BIT;
    DECLARE @OcultaSoCont BIT = ISNULL(SIS.fn_SIS_Parametro_SN('FIN_LISTA_OCULTA_SO_CONTABIL'), 1);

    BEGIN TRY
        SET @VeP = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @VeR = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        IF @VeP = 0 AND @VeR = 0
            THROW 50001, N'Você não tem permissão para ver a movimentação financeira.', 1;
        IF NOT EXISTS (SELECT 1 FROM CAD.Pessoa WITH (NOLOCK) WHERE ID_PESSOA = @IdPessoa)
            THROW 50001, N'Parceiro não encontrado.', 1;

        SET @EtapaAtual = 'Consulta';
        SET @Desde = DATEADD(DAY, 1, DATEADD(MONTH, -12, @Hoje));

        ;WITH Tipos AS (
            SELECT t.TIPO
            FROM (VALUES ('P'), ('R')) t (TIPO)
            WHERE (t.TIPO = 'P' AND @VeP = 1) OR (t.TIPO = 'R' AND @VeR = 1)
        ),
        Aberto AS (
            SELECT l.TIPO,
                   COUNT(*)                                                     AS QTD_EM_ABERTO,
                   SUM(p.SALDO)                                                 AS VALOR_EM_ABERTO,
                   SUM(CASE WHEN p.DT_VENCIMENTO < @Hoje THEN 1 ELSE 0 END)     AS QTD_VENCIDAS,
                   SUM(CASE WHEN p.DT_VENCIMENTO < @Hoje THEN p.SALDO ELSE 0 END) AS VALOR_VENCIDAS
            FROM FIN.Parcela p WITH (NOLOCK)
            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE l.ID_PESSOA = @IdPessoa
              AND l.DT_EXCLUSAO IS NULL
              AND (@OcultaSoCont = 0 OR l.INTEGRACAO <> 'SO_CONTABIL')
              AND l.SITUACAO = 'ATIVO'
              AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
            GROUP BY l.TIPO
        ),
        Pago AS (
            SELECT l.TIPO,
                   SUM(CASE WHEN b.ID_BAIXA_ESTORNADA IS NULL THEN 1 ELSE -1 END) AS QTD_PAGO_12M,
                   SUM(b.VALOR_LIQUIDO)                                           AS VALOR_PAGO_12M
            FROM FIN.Baixa b WITH (NOLOCK)
            INNER JOIN FIN.Parcela p WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE l.ID_PESSOA = @IdPessoa
              AND l.DT_EXCLUSAO IS NULL
              AND (@OcultaSoCont = 0 OR l.INTEGRACAO <> 'SO_CONTABIL')
              AND b.DT_PAGAMENTO BETWEEN @Desde AND @Hoje
            GROUP BY l.TIPO
        ),
        Ultimo AS (
            SELECT l.TIPO, MAX(b.DT_PAGAMENTO) AS DT_ULTIMO_PAGAMENTO
            FROM FIN.Baixa b WITH (NOLOCK)
            INNER JOIN FIN.Parcela p WITH (NOLOCK) ON p.ID_PARCELA = b.ID_PARCELA
            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE l.ID_PESSOA = @IdPessoa
              AND l.DT_EXCLUSAO IS NULL
              AND (@OcultaSoCont = 0 OR l.INTEGRACAO <> 'SO_CONTABIL')
              AND b.ID_BAIXA_ESTORNADA IS NULL
            GROUP BY l.TIPO
        )
        SELECT t.TIPO,
               CAST(ISNULL(a.QTD_EM_ABERTO, 0) AS INT)              AS QTD_EM_ABERTO,
               CAST(ISNULL(a.VALOR_EM_ABERTO, 0) AS DECIMAL(18,2))  AS VALOR_EM_ABERTO,
               CAST(ISNULL(a.QTD_VENCIDAS, 0) AS INT)               AS QTD_VENCIDAS,
               CAST(ISNULL(a.VALOR_VENCIDAS, 0) AS DECIMAL(18,2))   AS VALOR_VENCIDAS,
               CAST(ISNULL(g.QTD_PAGO_12M, 0) AS INT)               AS QTD_PAGO_12M,
               CAST(ISNULL(g.VALOR_PAGO_12M, 0) AS DECIMAL(18,2))   AS VALOR_PAGO_12M,
               CAST(ROUND(ISNULL(g.VALOR_PAGO_12M, 0) / 12.0, 2) AS DECIMAL(18,2)) AS MEDIA_MENSAL_12M,
               u.DT_ULTIMO_PAGAMENTO,
               @Desde                                               AS DT_DESDE
        FROM Tipos t
        LEFT JOIN Aberto a ON a.TIPO = t.TIPO
        LEFT JOIN Pago   g ON g.TIPO = t.TIPO
        LEFT JOIN Ultimo u ON u.TIPO = t.TIPO
        ORDER BY t.TIPO
        OPTION (RECOMPILE);
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o resumo da movimentação. O erro foi registrado para análise.', 1;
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
    v3.2 (13/12/2026) - P44b (relação das notas fiscais recebidas):
                        FIN_NF_MIGRADO_ATE (preenchido pela migração) e
                        FIN_NF_MAX_DIAS (400).
    v3.3 (14/12/2026) - P44 (achado 01 da Renata): FIN_LISTA_OCULTA_SO_CONTABIL
                        (S: os "só contábil" ficam fora das listas de contas
                        a pagar/receber e da movimentação do parceiro).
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
         N'Custo por empresa/obra: contas do plano que são permuta (para o "total sem permuta"), pelo código, separadas por ponto e vírgula. O código de um grupo ou subgrupo vale para todas as contas dele (ex.: 00 = grupo Permutas). Conta de grupo de receita = receita de permuta; as demais = despesa de permuta. Preenchido pela migração quando vazio.', 1, N''),
        ('FIN_NF_MIGRADO_ATE', N'', 'TEXTO',
         N'Notas fiscais recebidas: até esta data (AAAA-MM-DD, pela data do movimento) a relação usa as notas trazidas do Access na migração (iguais ao relatório "Notas Fiscais Periodo" do Access); depois dela, os lançamentos a pagar do SisCMJ. Preenchido pela migração. Vazio = só o SisCMJ.', 2, N''),
        ('FIN_NF_MAX_DIAS', N'400', 'INTEIRO',
         N'Notas fiscais recebidas: maior período (em dias) aceito na relação.', 1, N''),
        ('FIN_LISTA_OCULTA_SO_CONTABIL', N'S', 'SN',
         N'Contas a pagar e a receber e movimentação do parceiro: S = os lançamentos "só contábil" (registro só para a contabilidade, que não é conta do cliente nem do fornecedor) ficam fora da lista e dos totais; aparecem pelo filtro "Só contábil". Continuam no livro caixa contábil.', 1, N'')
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

PRINT N'Pacote p44h concluído sem erro.';
GO

SET NOEXEC OFF;
GO
