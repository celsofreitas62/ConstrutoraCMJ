/*******************************************************************************
  Pacote      : P02d - telas das ocorrencias mensais: serie de meses do tamanho exato (fn_FIN_Ocorrencia_Serie v1.1) e proximo vencimento mais rapido (FIN_Ocorrencia_Listar v1.1); banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 05/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes p02a a p02c já rodados.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P02a, P02b, P02b2 e MIG/P02c.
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
-- Arquivo: sql/objetos/FIN/FIN.fn_FIN_Ocorrencia_Serie.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[fn_FIN_Ocorrencia_Serie]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : FONTE ÚNICA da regra de repetição das ocorrências mensais (P02):
                recebe a regra (sem ler tabela) e devolve as competências entre
                @De e @Ate (normalizadas para o dia 1º), pela frequência contada
                de @CompetenciaInicio, respeitando @CompetenciaFim e @QtdVezes:
                  NUMERO             = vez da série (1, 2, 3...);
                  DT_VENCIMENTO_BASE = @DiaVencimento no mês da competência +
                                       @MesesVencimento (mês curto = último dia);
                  DT_VENCIMENTO      = ajustada ao dia útil (@AjusteDiaUtil;
                                       PARAMETRO = FIN.fn_FIN_Vencimento_Ajustar).
                Usada por FIN.fn_FIN_Ocorrencia_Datas (ocorrências gravadas) e
                pela prévia da ficha ainda não gravada. Até 9.999 meses.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
    v1.1 (05/12/2026) - P02d: grade de meses do tamanho exato (TOP); antes gerava
                        10.000 números para cada ocorrência (lista de 135
                        levava ~9 s).

  Homologação:
    -- SELECT * FROM FIN.fn_FIN_Ocorrencia_Serie('P', 'MENSAL', 31, 0, 'PARAMETRO', '2026-01-01', NULL, 12, '2026-01-01', '2026-12-01');
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [FIN].[fn_FIN_Ocorrencia_Serie]
(
    @Tipo               CHAR(1),
    @Frequencia         VARCHAR(10),
    @DiaVencimento      TINYINT,
    @MesesVencimento    TINYINT,
    @AjusteDiaUtil      VARCHAR(9),
    @CompetenciaInicio  DATE,
    @CompetenciaFim     DATE,
    @QtdVezes           SMALLINT,
    @De                 DATE,
    @Ate                DATE
)
RETURNS TABLE
AS
RETURN
(
    WITH Regra AS (
        SELECT CASE @Frequencia WHEN 'BIMESTRAL' THEN 2 WHEN 'TRIMESTRAL' THEN 3 WHEN 'SEMESTRAL' THEN 6 WHEN 'ANUAL' THEN 12 ELSE 1 END AS PASSO,
               DATEADD(DAY, 1 - DAY(@CompetenciaInicio), @CompetenciaInicio)                                              AS INICIO,
               DATEADD(DAY, 1 - DAY(ISNULL(@De, @CompetenciaInicio)), ISNULL(@De, @CompetenciaInicio))                   AS DE,
               DATEADD(DAY, 1 - DAY(ISNULL(@Ate, @CompetenciaInicio)), ISNULL(@Ate, @CompetenciaInicio))                 AS ATE,
               CASE WHEN @DiaVencimento BETWEEN 1 AND 31 THEN @DiaVencimento ELSE 1 END                                   AS DIA,
               CASE WHEN @MesesVencimento BETWEEN 0 AND 12 THEN @MesesVencimento ELSE 0 END                               AS MESES,
               CASE WHEN @AjusteDiaUtil IN ('PROXIMO', 'ANTERIOR', 'MANTER') THEN @AjusteDiaUtil ELSE 'PARAMETRO' END     AS AJUSTE
    ),
    Faixa AS (
        SELECT r.*,
               CASE WHEN DATEDIFF(MONTH, r.INICIO, r.DE) > 0 THEN DATEDIFF(MONTH, r.INICIO, r.DE) ELSE 0 END AS K_INI,
               DATEDIFF(MONTH, r.INICIO, r.ATE) AS K_FIM
        FROM Regra r
        WHERE r.INICIO IS NOT NULL
    ),
    -- grade do tamanho exato (só os meses da faixa pedida; até 9.999)
    Digito AS (SELECT n FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (n)),
    Num AS (
        SELECT TOP (CASE WHEN (SELECT f.K_FIM - f.K_INI + 1 FROM Faixa f) BETWEEN 1 AND 10000
                         THEN (SELECT f.K_FIM - f.K_INI + 1 FROM Faixa f) ELSE 0 END)
               CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS INT) AS n
        FROM Digito a CROSS JOIN Digito b CROSS JOIN Digito c CROSS JOIN Digito d
    ),
    Serie AS (
        SELECT f.*, DATEADD(MONTH, f.K_INI + Num.n, f.INICIO) AS COMPETENCIA, CAST((f.K_INI + Num.n) / f.PASSO + 1 AS INT) AS NUMERO
        FROM Faixa f
        CROSS JOIN Num
        WHERE (f.K_INI + Num.n) % f.PASSO = 0
    )
    SELECT s.COMPETENCIA,
           s.NUMERO,
           v.DT_VENCIMENTO_BASE,
           CASE s.AJUSTE WHEN 'PARAMETRO' THEN FIN.fn_FIN_Vencimento_Ajustar(v.DT_VENCIMENTO_BASE, @Tipo)
                         ELSE SIS.fn_SIS_Dia_Util_Ajustar(v.DT_VENCIMENTO_BASE, 'BANCO', s.AJUSTE) END AS DT_VENCIMENTO
    FROM Serie s
    CROSS APPLY (SELECT DATEADD(MONTH, s.MESES, s.COMPETENCIA) AS MES_VENC) m
    CROSS APPLY (SELECT DATEFROMPARTS(YEAR(m.MES_VENC), MONTH(m.MES_VENC),
                        CASE WHEN s.DIA > DAY(EOMONTH(m.MES_VENC)) THEN DAY(EOMONTH(m.MES_VENC)) ELSE s.DIA END) AS DT_VENCIMENTO_BASE) v
    WHERE s.COMPETENCIA >= s.DE
      AND (@CompetenciaFim IS NULL OR s.COMPETENCIA <= @CompetenciaFim)
      AND (@QtdVezes IS NULL OR s.NUMERO <= @QtdVezes)
);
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
-- Arquivo: sql/objetos/FIN/FIN.FIN_Ocorrencia_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Ocorrencia_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Lista da tela Financeiro › Ocorrências mensais (FIN_OCORRENCIA,
                P02): só os tipos que o usuário vê (VER em Contas a pagar /
                Contas a receber, como a agenda), com os nomes, a próxima
                competência ainda não gerada e o vencimento dela (fonte única
                FIN.fn_FIN_Ocorrencia_Datas). @Situacao vazia = ativas e
                pausadas; 'TODAS' inclui encerradas. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02a).
    v1.1 (05/12/2026) - P02d: próximo vencimento mais rápido (acha o mês sem
                        ajustar dia útil e ajusta só ele; a lista levava ~10 s
                        com as 135 ocorrências).

  Homologação:
    -- EXEC FIN.FIN_Ocorrencia_Listar @IdUsuario = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Ocorrencia_Listar]
    @IdUsuario   INT,
    @Tipo        CHAR(1)      = NULL,
    @Situacao    VARCHAR(10)  = NULL,
    @IdEmpresa   INT          = NULL,
    @Busca       NVARCHAR(60) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @VeP BIT, @VeR BIT;
    DECLARE @MesAtual DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_OCORRENCIA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver as ocorrências mensais.', 1;

        SET @VeP      = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_PAGAR', 'VER');
        SET @VeR      = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_RECEBER', 'VER');
        SET @Tipo     = NULLIF(UPPER(LTRIM(RTRIM(ISNULL(@Tipo, '')))), '');
        SET @Situacao = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Busca    = NULLIF(LTRIM(RTRIM(ISNULL(@Busca, N''))), N'');

        SET @EtapaAtual = 'Consulta';
        SELECT o.ID_OCORRENCIA,
               o.DESCRICAO,
               o.TIPO,
               o.ID_EMPRESA,
               ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL)               AS EMPRESA,
               o.ID_CENTRO_CUSTO,
               ISNULL(CONVERT(NVARCHAR(30), c.CODIGO) + N' - ' + c.DESCRICAO, N'') AS CENTRO_CUSTO,
               o.ID_PESSOA,
               ISNULL(p.NOME, N'')                                                 AS PARCEIRO,
               o.ID_PLANO_CONTA,
               ISNULL(CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO, N'') AS PLANO_CONTA,
               o.VALOR,
               o.VALOR_ESTIMADO,
               o.FREQUENCIA,
               o.DIA_VENCIMENTO,
               o.SITUACAO,
               o.PAUSADA_ATE,
               o.GERACAO_AUTOMATICA,
               o.ATUALIZA_VALOR,
               o.ULTIMA_COMPETENCIA,
               o.QTD_GERADAS,
               x.COMPETENCIA                                                       AS PROXIMA_COMPETENCIA,
               x.DT_VENCIMENTO                                                     AS PROXIMO_VENCIMENTO
        FROM FIN.Ocorrencia o WITH (NOLOCK)
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = o.ID_EMPRESA
        LEFT  JOIN CAD.Centro_Custo c WITH (NOLOCK) ON c.ID_CENTRO_CUSTO = o.ID_CENTRO_CUSTO
        LEFT  JOIN CAD.Pessoa p WITH (NOLOCK) ON p.ID_PESSOA = o.ID_PESSOA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = o.ID_PLANO_CONTA
        -- próximo mês ainda não gerado: primeiro acha o mês (sem ajustar dia útil), depois ajusta só ele
        OUTER APPLY (SELECT TOP 1 s.COMPETENCIA
                     FROM FIN.fn_FIN_Ocorrencia_Serie(o.TIPO, o.FREQUENCIA, o.DIA_VENCIMENTO, o.MESES_VENCIMENTO, 'MANTER',
                                                      o.COMPETENCIA_INICIO, o.COMPETENCIA_FIM, o.QTD_VEZES, @MesAtual, DATEADD(MONTH, 13, @MesAtual)) s
                     WHERE NOT (o.COMPETENCIA_ACCESS_ATE IS NOT NULL AND s.COMPETENCIA <= o.COMPETENCIA_ACCESS_ATE)
                       AND NOT (o.SITUACAO = 'PAUSADA' AND (o.PAUSADA_ATE IS NULL OR s.COMPETENCIA < o.PAUSADA_ATE))
                       AND NOT EXISTS (SELECT 1 FROM FIN.Ocorrencia_Geracao g WITH (NOLOCK)
                                       WHERE g.ID_OCORRENCIA = o.ID_OCORRENCIA AND g.COMPETENCIA = s.COMPETENCIA AND g.SITUACAO = 'ATIVA')
                     ORDER BY s.COMPETENCIA) xc
        OUTER APPLY (SELECT TOP 1 xc.COMPETENCIA, s.DT_VENCIMENTO
                     FROM FIN.fn_FIN_Ocorrencia_Serie(o.TIPO, o.FREQUENCIA, o.DIA_VENCIMENTO, o.MESES_VENCIMENTO, o.AJUSTE_DIA_UTIL,
                                                      o.COMPETENCIA_INICIO, o.COMPETENCIA_FIM, o.QTD_VEZES, xc.COMPETENCIA, xc.COMPETENCIA) s
                     WHERE xc.COMPETENCIA IS NOT NULL) x
        WHERE ((o.TIPO = 'P' AND @VeP = 1) OR (o.TIPO = 'R' AND @VeR = 1))
          AND (@Tipo IS NULL OR o.TIPO = @Tipo)
          AND (   (@Situacao = '' AND o.SITUACAO IN ('ATIVA', 'PAUSADA'))
               OR @Situacao = 'TODAS'
               OR o.SITUACAO = @Situacao)
          AND (@IdEmpresa IS NULL OR o.ID_EMPRESA = @IdEmpresa)
          AND (@Busca IS NULL OR o.DESCRICAO LIKE N'%' + @Busca + N'%' OR p.NOME LIKE N'%' + @Busca + N'%' OR o.HISTORICO LIKE N'%' + @Busca + N'%')
        ORDER BY o.TIPO, o.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar as ocorrências mensais. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

PRINT N'Pacote p02d concluído sem erro.';
GO

SET NOEXEC OFF;
GO
