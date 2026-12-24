/*******************************************************************************
  Pacote      : PF4 - livro caixa mais rapido (FIN_Livro_Caixa_Listar e FIN_Livro_Caixa_Resumo); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote pf3 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/FIN/P33b_Homologacao_Livro_Caixa.sql, P33b3, P33b4 e R18.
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
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Caixa_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Caixa_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Linhas do livro caixa contábil no período (P33b, pedido da
                Renata): por empresa (@IdEmpresa vazio = todas), em ordem de
                data, com conta, documento, parceiro, plano de contas, centro,
                histórico, ENTRADA, SAIDA, SALDO_CONTA e SALDO_EMPRESA
                acumulados (a partir do saldo anterior). Linhas pela fonte
                única FIN.fn_FIN_Livro_Linhas + aberturas
                (FIN.fn_FIN_Livro_Aberturas); modo pelo parâmetro
                FIN_LIVRO_MODO (INTEGRADOS = como o Access; REAL = movimento
                real das contas), @Modo só para conferência.
                ORIGEM: BAIXA, TRANSFERENCIA, TARIFA, AJUSTE ou ABERTURA (saldo
                de abertura dentro do período: não é entrada nem saída).
                CONTA_SALDO = 0: histórico antes da abertura (não mexe no
                saldo). @OcultarEstornados e @Texto só escondem linhas (os
                saldos contam tudo). Todas as linhas trazem o MODO.
                Período padrão: mês anterior; no máximo FIN_LIVRO_MAX_DIAS.
                Permissão: VER em FIN_LIVRO_CAIXA (recusa por THROW 50001).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1); regras pela FIN.fn_FIN_Livro_Regras (P33b2).
    v1.1 (07/12/2026) - P02f3b: coluna HISTORICO_PADRAO (histórico padrão do
                        lançamento, o "Histórico" do Access; o HISTORICO é o complemento);
                        nas linhas automáticas (P02f3c), o texto da contrapartida/suprimento.
    v1.2 (12/12/2026) - P02g M2b1: linhas MIGRACAO (do Access): HISTORICO_PADRAO
                        e complemento separados do texto da linha.
    v1.3 (24/12/2026) - PF4: leitura das linhas mais rápida (sem mudar o resultado).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Caixa_Listar @IdUsuario = 2, @IdEmpresa = 29, @DtDe = '2026-10-01', @DtAte = '2026-10-31';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Caixa_Listar]
    @IdUsuario          INT,
    @IdEmpresa          INT            = NULL,
    @DtDe               DATE           = NULL,
    @DtAte              DATE           = NULL,
    @IdConta            INT            = NULL,
    @OcultarEstornados  BIT            = 0,
    @Texto              NVARCHAR(100)  = NULL,
    @Modo               VARCHAR(10)    = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc          NVARCHAR(128) = N'[FIN].[FIN_Livro_Caixa_Listar]';
    DECLARE @EtapaAtual        VARCHAR(100)  = 'Permissão';
    DECLARE @MaxDias           INT;
    DECLARE @CaixaContabil     NVARCHAR(60);
    DECLARE @SoCentroContabil  BIT;
    DECLARE @IncluiSoContabil  BIT;

    DROP TABLE IF EXISTS #L;
    DROP TABLE IF EXISTS #SA;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o livro caixa contábil.', 1;

        SET @EtapaAtual = 'Período';
        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_MAX_DIAS'), 400);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período grande demais para o livro caixa: escolha no máximo o número de dias do parâmetro FIN_LIVRO_MAX_DIAS.', 1;
        IF @IdEmpresa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            THROW 50001, N'Empresa não encontrada.', 1;

        SELECT @Modo = r.MODO, @CaixaContabil = r.CAIXA_CONTABIL, @SoCentroContabil = r.SO_CENTRO_CONTABIL, @IncluiSoContabil = r.INCLUI_SO_CONTABIL
        FROM FIN.fn_FIN_Livro_Regras(@Modo) r;
        IF @Modo NOT IN ('INTEGRADOS', 'REAL')
            THROW 50001, N'Modo do livro caixa inválido (use INTEGRADOS ou REAL).', 1;

        SET @EtapaAtual = 'Linhas';
        CREATE TABLE #L
        (
            SEQ               INT IDENTITY(1,1) NOT NULL,
            ID_EMPRESA        INT            NOT NULL,
            ID_CONTA          INT            NULL,
            DATA              DATE           NOT NULL,
            ORIGEM            VARCHAR(15)    NOT NULL,
            ID_BAIXA          BIGINT         NULL,
            ID_LANCAMENTO     BIGINT         NULL,
            ID_PARCELA        BIGINT         NULL,
            ID_TRANSFERENCIA  BIGINT         NULL,
            ID_MOVIMENTO      BIGINT         NULL,
            TIPO_LANCAMENTO   CHAR(1)        NOT NULL,
            ID_PESSOA         INT            NULL,
            ID_PLANO_CONTA    INT            NULL,
            ID_CENTRO_CUSTO   INT            NULL,
            DOCUMENTO         NVARCHAR(40)   NOT NULL,
            HISTORICO         NVARCHAR(400)  NOT NULL,
            VALOR             DECIMAL(18,2)  NOT NULL,
            ESTORNADO         BIT            NOT NULL,
            INTEGRACAO        VARCHAR(12)    NOT NULL,
            ID_CONTA_OUTRA    INT            NULL,
            ORDEM             TINYINT        NOT NULL,
            ID_ORDEM          BIGINT         NOT NULL,
            CONTA_SALDO       BIT            NOT NULL
        );

        INSERT INTO #L (ID_EMPRESA, ID_CONTA, DATA, ORIGEM, ID_BAIXA, ID_LANCAMENTO, ID_PARCELA, ID_TRANSFERENCIA, ID_MOVIMENTO, TIPO_LANCAMENTO,
                        ID_PESSOA, ID_PLANO_CONTA, ID_CENTRO_CUSTO, DOCUMENTO, HISTORICO, VALOR, ESTORNADO, INTEGRACAO, ID_CONTA_OUTRA, ORDEM, ID_ORDEM, CONTA_SALDO)
        SELECT f.ID_EMPRESA, f.ID_CONTA, f.DATA, f.ORIGEM, f.ID_BAIXA, f.ID_LANCAMENTO, f.ID_PARCELA, f.ID_TRANSFERENCIA, f.ID_MOVIMENTO, ISNULL(f.TIPO_LANCAMENTO, ''),
               f.ID_PESSOA, f.ID_PLANO_CONTA, f.ID_CENTRO_CUSTO, ISNULL(f.DOCUMENTO, N''), ISNULL(f.HISTORICO, N''), ISNULL(f.VALOR, 0), ISNULL(f.ESTORNADO, 0),
               ISNULL(f.INTEGRACAO, ''), f.ID_CONTA_OUTRA, f.ORDEM, f.ID_ORDEM, f.CONTA_SALDO
        FROM FIN.fn_FIN_Livro_Linhas(@IdEmpresa, @DtAte, @Modo, @CaixaContabil, @SoCentroContabil, @IncluiSoContabil) f
        WHERE (@IdConta IS NULL OR f.ID_CONTA = @IdConta)
        UNION ALL
        SELECT a.ID_EMPRESA, a.ID_CONTA, a.DATA, 'ABERTURA', NULL, NULL, NULL, NULL, NULL, '', NULL, NULL, NULL, N'', ISNULL(a.HISTORICO, N''),
               ISNULL(a.VALOR, 0), 0, '', NULL, 0, 0, 1
        FROM FIN.fn_FIN_Livro_Aberturas(@IdEmpresa, @DtAte, @Modo) a
        WHERE (@IdConta IS NULL OR a.ID_CONTA = @IdConta)
        OPTION (RECOMPILE);   -- PF4: com os valores à vista, o plano fica 5 vezes mais rápido

        SET @EtapaAtual = 'Saldo anterior';
        SELECT l.ID_EMPRESA, l.ID_CONTA, CAST(SUM(l.VALOR) AS DECIMAL(18,2)) AS SALDO
        INTO #SA
        FROM #L l
        WHERE l.DATA < @DtDe AND l.CONTA_SALDO = 1
        GROUP BY l.ID_EMPRESA, l.ID_CONTA;

        SET @Texto = NULLIF(LTRIM(RTRIM(ISNULL(@Texto, N''))), N'');

        SET @EtapaAtual = 'Consulta';
        ;WITH p AS
        (
            SELECT l.*,
                   CAST(ISNULL((SELECT s.SALDO FROM #SA s WHERE s.ID_EMPRESA = l.ID_EMPRESA AND ISNULL(s.ID_CONTA, -1) = ISNULL(l.ID_CONTA, -1)), 0)
                        + SUM(CASE WHEN l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END)
                          OVER (PARTITION BY l.ID_EMPRESA, l.ID_CONTA ORDER BY l.DATA, l.ORDEM, l.ID_ORDEM, l.SEQ ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS SALDO_CONTA,
                   CAST(ISNULL((SELECT SUM(s.SALDO) FROM #SA s WHERE s.ID_EMPRESA = l.ID_EMPRESA), 0)
                        + SUM(CASE WHEN l.CONTA_SALDO = 1 THEN l.VALOR ELSE 0 END)
                          OVER (PARTITION BY l.ID_EMPRESA ORDER BY l.DATA, l.ORDEM, l.ID_ORDEM, l.SEQ ROWS UNBOUNDED PRECEDING) AS DECIMAL(18,2)) AS SALDO_EMPRESA
            FROM #L l
            WHERE l.DATA BETWEEN @DtDe AND @DtAte
        )
        SELECT CAST(@Modo AS VARCHAR(10)) AS MODO,
               p.ID_EMPRESA, CAST(ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS NVARCHAR(120)) AS EMPRESA,
               ISNULL(p.ID_CONTA, 0) AS ID_CONTA,
               CAST(CASE WHEN p.ID_CONTA IS NULL THEN N'(saldo da empresa)'
                         ELSE k.DESCRICAO + CASE WHEN k.ID_EMPRESA <> p.ID_EMPRESA THEN N' (' + ISNULL(NULLIF(ek.NOME_FANTASIA, N''), ek.RAZAO_SOCIAL) + N')' ELSE N'' END
                    END AS NVARCHAR(200)) AS CONTA,
               p.DATA, p.ORIGEM,
               ISNULL(p.ID_LANCAMENTO, 0) AS ID_LANCAMENTO, ISNULL(p.ID_BAIXA, 0) AS ID_BAIXA, ISNULL(p.ID_TRANSFERENCIA, 0) AS ID_TRANSFERENCIA,
               p.TIPO_LANCAMENTO, p.DOCUMENTO,
               CAST(ISNULL(CONVERT(NVARCHAR(10), pa.NUMERO) + N'/' + CONVERT(NVARCHAR(10), pa.QTD_PARCELAS), N'') AS NVARCHAR(30)) AS PARCELA,
               CAST(ISNULL(ISNULL(NULLIF(pe.NOME_FANTASIA, N''), pe.NOME), N'') AS NVARCHAR(200)) AS PARCEIRO,
               CAST(ISNULL(CONVERT(NVARCHAR(12), pc.CODIGO) + N' ' + pc.DESCRICAO, N'') AS NVARCHAR(200)) AS PLANO,
               CAST(ISNULL(pc.CONTA_CONTABIL_REF, '') AS VARCHAR(30)) AS CONTA_CONTABIL_REF,
               CAST(ISNULL(cc.DESCRICAO, N'') AS NVARCHAR(200)) AS CENTRO,
               CAST(CASE WHEN p.ORIGEM = 'TRANSFERENCIA' AND p.HISTORICO = N'' THEN N'Transferência'
                         WHEN p.ORIGEM = 'MIGRACAO' THEN SUBSTRING(p.HISTORICO, CHARINDEX(N' – ', p.HISTORICO + N' – ') + 3, 400)
                         ELSE p.HISTORICO END AS NVARCHAR(400)) AS HISTORICO,
               CAST(CASE WHEN p.ORIGEM IN ('CONTRAPARTIDA', 'SUPRIMENTO', 'MIGRACAO') THEN LEFT(p.HISTORICO, CHARINDEX(N' – ', p.HISTORICO + N' – ') - 1)
                         ELSE ISNULL(hp.DESCRICAO, N'') END AS NVARCHAR(80)) AS HISTORICO_PADRAO,
               CAST(ISNULL(ko.DESCRICAO, N'') AS NVARCHAR(60)) AS OUTRA_CONTA,
               CAST(CASE WHEN p.ORIGEM <> 'ABERTURA' AND p.VALOR > 0 THEN p.VALOR ELSE 0 END AS DECIMAL(18,2)) AS ENTRADA,
               CAST(CASE WHEN p.ORIGEM <> 'ABERTURA' AND p.VALOR < 0 THEN -p.VALOR ELSE 0 END AS DECIMAL(18,2)) AS SAIDA,
               p.VALOR, p.SALDO_CONTA, p.SALDO_EMPRESA, p.ESTORNADO, p.CONTA_SALDO, p.INTEGRACAO
        FROM p
        INNER JOIN CAD.Empresa e        WITH (NOLOCK) ON e.ID_EMPRESA = p.ID_EMPRESA
        LEFT  JOIN BANCO.Conta k        WITH (NOLOCK) ON k.ID_CONTA = p.ID_CONTA
        LEFT  JOIN CAD.Empresa ek       WITH (NOLOCK) ON ek.ID_EMPRESA = k.ID_EMPRESA
        LEFT  JOIN BANCO.Conta ko       WITH (NOLOCK) ON ko.ID_CONTA = p.ID_CONTA_OUTRA
        LEFT  JOIN FIN.Parcela pa       WITH (NOLOCK) ON pa.ID_PARCELA = p.ID_PARCELA
        LEFT  JOIN CAD.Pessoa pe        WITH (NOLOCK) ON pe.ID_PESSOA = p.ID_PESSOA
        LEFT  JOIN CAD.vw_CAD_Plano_Conta pc WITH (NOLOCK) ON pc.ID_PLANO_CONTA = p.ID_PLANO_CONTA
        LEFT  JOIN CAD.Centro_Custo cc  WITH (NOLOCK) ON cc.ID_CENTRO_CUSTO = p.ID_CENTRO_CUSTO
        LEFT  JOIN FIN.Lancamento lh    WITH (NOLOCK) ON lh.ID_LANCAMENTO = p.ID_LANCAMENTO
        LEFT  JOIN FIN.Historico_Padrao hp WITH (NOLOCK) ON hp.ID_HISTORICO_PADRAO = lh.ID_HISTORICO_PADRAO
        WHERE (ISNULL(@OcultarEstornados, 0) = 0 OR p.ESTORNADO = 0)
          AND (@Texto IS NULL OR p.HISTORICO LIKE N'%' + @Texto + N'%' OR p.DOCUMENTO LIKE N'%' + @Texto + N'%'
               OR ISNULL(pe.NOME, N'') LIKE N'%' + @Texto + N'%' OR ISNULL(pe.NOME_FANTASIA, N'') LIKE N'%' + @Texto + N'%')
        ORDER BY EMPRESA, p.ID_EMPRESA, p.DATA, p.ORDEM, p.ID_ORDEM, p.SEQ;

        DROP TABLE IF EXISTS #L;
        DROP TABLE IF EXISTS #SA;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L;
            DROP TABLE IF EXISTS #SA;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível montar o livro caixa. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Livro_Caixa_Resumo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Livro_Caixa_Resumo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Resumo do livro caixa contábil no período (P33b): por empresa e
                conta (NIVEL CONTA), total da empresa (NIVEL EMPRESA) e total
                geral (NIVEL GERAL, só com todas as empresas): SALDO_ANTERIOR,
                ENTRADAS, SAIDAS, ABERTURA (saldo de abertura dentro do
                período), SALDO_FINAL e QTD_LINHAS. Mesmas linhas do
                FIN_Livro_Caixa_Listar (fonte única). Conferência com o banco
                (sugestão aprovada pelo Celso, 06/12/2026), só no nível CONTA:
                SALDO_SISTEMA (saldo da conta no sistema em @DtAte,
                BANCO.fn_BANCO_Conta_Saldo), SALDO_EXTRATO e DT_SALDO_EXTRATO
                (último OFX importado até @DtAte) e DIFERENCA_SISTEMA
                (SALDO_FINAL - SALDO_SISTEMA; no modo INTEGRADOS a diferença é
                o que não é integrado, só para conferência interna).
                Contas aparecem quando têm linha ou abertura até @DtAte (no
                modo REAL também as contas ativas da empresa).
                Permissão: @Acao em FIN_LIVRO_CAIXA (VER na tela; EXPORTAR
                na planilha; ENVIAR na entrega), recusa por THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33b1); regras pela FIN.fn_FIN_Livro_Regras (P33b2).
    v1.1 (06/12/2026) - P33b4: @Acao (VER, EXPORTAR ou ENVIAR) para a API
                        conferir no banco a permissão da planilha e da entrega
                        (antes a planilha saía só com VER).
    v1.2 (24/12/2026) - PF4: leitura das linhas mais rápida (sem mudar o resultado).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = 2, @DtDe = '2026-10-01', @DtAte = '2026-10-31';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Livro_Caixa_Resumo]
    @IdUsuario  INT,
    @IdEmpresa  INT          = NULL,
    @DtDe       DATE         = NULL,
    @DtAte      DATE         = NULL,
    @Modo       VARCHAR(10)  = NULL,
    @Acao       VARCHAR(20)  = 'VER'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc          NVARCHAR(128) = N'[FIN].[FIN_Livro_Caixa_Resumo]';
    DECLARE @EtapaAtual        VARCHAR(100)  = 'Permissão';
    DECLARE @MaxDias           INT;
    DECLARE @CaixaContabil     NVARCHAR(60);
    DECLARE @SoCentroContabil  BIT;
    DECLARE @IncluiSoContabil  BIT;
    DECLARE @IdConta           INT = NULL;

    DROP TABLE IF EXISTS #L;
    DROP TABLE IF EXISTS #C;

    BEGIN TRY
        SET @Acao = ISNULL(NULLIF(LTRIM(RTRIM(@Acao)), ''), 'VER');
        IF @Acao NOT IN ('VER', 'EXPORTAR', 'ENVIAR')
            THROW 50001, N'Ação inválida para o livro caixa contábil.', 1;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o livro caixa contábil.', 1;
        IF @Acao = 'EXPORTAR' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'EXPORTAR') = 0
            THROW 50001, N'Você não tem permissão para baixar a planilha do livro caixa contábil.', 1;
        IF @Acao = 'ENVIAR' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_LIVRO_CAIXA', 'ENVIAR') = 0
            THROW 50001, N'Você não tem permissão para registrar ou enviar o livro caixa à contabilidade.', 1;

        SET @EtapaAtual = 'Período';
        SET @DtAte   = ISNULL(@DtAte, EOMONTH(SYSDATETIME(), -1));
        SET @DtDe    = ISNULL(@DtDe, DATEFROMPARTS(YEAR(@DtAte), MONTH(@DtAte), 1));
        SET @MaxDias = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_LIVRO_MAX_DIAS'), 400);
        IF @DtDe > @DtAte
            THROW 50001, N'A data inicial é depois da final.', 1;
        IF DATEDIFF(DAY, @DtDe, @DtAte) + 1 > @MaxDias
            THROW 50001, N'Período grande demais para o livro caixa: escolha no máximo o número de dias do parâmetro FIN_LIVRO_MAX_DIAS.', 1;
        IF @IdEmpresa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Empresa e WHERE e.ID_EMPRESA = @IdEmpresa)
            THROW 50001, N'Empresa não encontrada.', 1;

        SELECT @Modo = r.MODO, @CaixaContabil = r.CAIXA_CONTABIL, @SoCentroContabil = r.SO_CENTRO_CONTABIL, @IncluiSoContabil = r.INCLUI_SO_CONTABIL
        FROM FIN.fn_FIN_Livro_Regras(@Modo) r;
        IF @Modo NOT IN ('INTEGRADOS', 'REAL')
            THROW 50001, N'Modo do livro caixa inválido (use INTEGRADOS ou REAL).', 1;

        SET @EtapaAtual = 'Linhas';
        CREATE TABLE #L
        (
            SEQ               INT IDENTITY(1,1) NOT NULL,
            ID_EMPRESA        INT            NOT NULL,
            ID_CONTA          INT            NULL,
            DATA              DATE           NOT NULL,
            ORIGEM            VARCHAR(15)    NOT NULL,
            ID_BAIXA          BIGINT         NULL,
            ID_LANCAMENTO     BIGINT         NULL,
            ID_PARCELA        BIGINT         NULL,
            ID_TRANSFERENCIA  BIGINT         NULL,
            ID_MOVIMENTO      BIGINT         NULL,
            TIPO_LANCAMENTO   CHAR(1)        NOT NULL,
            ID_PESSOA         INT            NULL,
            ID_PLANO_CONTA    INT            NULL,
            ID_CENTRO_CUSTO   INT            NULL,
            DOCUMENTO         NVARCHAR(40)   NOT NULL,
            HISTORICO         NVARCHAR(400)  NOT NULL,
            VALOR             DECIMAL(18,2)  NOT NULL,
            ESTORNADO         BIT            NOT NULL,
            INTEGRACAO        VARCHAR(12)    NOT NULL,
            ID_CONTA_OUTRA    INT            NULL,
            ORDEM             TINYINT        NOT NULL,
            ID_ORDEM          BIGINT         NOT NULL,
            CONTA_SALDO       BIT            NOT NULL
        );

        INSERT INTO #L (ID_EMPRESA, ID_CONTA, DATA, ORIGEM, ID_BAIXA, ID_LANCAMENTO, ID_PARCELA, ID_TRANSFERENCIA, ID_MOVIMENTO, TIPO_LANCAMENTO,
                        ID_PESSOA, ID_PLANO_CONTA, ID_CENTRO_CUSTO, DOCUMENTO, HISTORICO, VALOR, ESTORNADO, INTEGRACAO, ID_CONTA_OUTRA, ORDEM, ID_ORDEM, CONTA_SALDO)
        SELECT f.ID_EMPRESA, f.ID_CONTA, f.DATA, f.ORIGEM, f.ID_BAIXA, f.ID_LANCAMENTO, f.ID_PARCELA, f.ID_TRANSFERENCIA, f.ID_MOVIMENTO, ISNULL(f.TIPO_LANCAMENTO, ''),
               f.ID_PESSOA, f.ID_PLANO_CONTA, f.ID_CENTRO_CUSTO, ISNULL(f.DOCUMENTO, N''), ISNULL(f.HISTORICO, N''), ISNULL(f.VALOR, 0), ISNULL(f.ESTORNADO, 0),
               ISNULL(f.INTEGRACAO, ''), f.ID_CONTA_OUTRA, f.ORDEM, f.ID_ORDEM, f.CONTA_SALDO
        FROM FIN.fn_FIN_Livro_Linhas(@IdEmpresa, @DtAte, @Modo, @CaixaContabil, @SoCentroContabil, @IncluiSoContabil) f
        WHERE (@IdConta IS NULL OR f.ID_CONTA = @IdConta)
        UNION ALL
        SELECT a.ID_EMPRESA, a.ID_CONTA, a.DATA, 'ABERTURA', NULL, NULL, NULL, NULL, NULL, '', NULL, NULL, NULL, N'', ISNULL(a.HISTORICO, N''),
               ISNULL(a.VALOR, 0), 0, '', NULL, 0, 0, 1
        FROM FIN.fn_FIN_Livro_Aberturas(@IdEmpresa, @DtAte, @Modo) a
        WHERE (@IdConta IS NULL OR a.ID_CONTA = @IdConta)
        OPTION (RECOMPILE);   -- PF4: com os valores à vista, o plano fica 5 vezes mais rápido

        SET @EtapaAtual = 'Contas';
        SELECT l.ID_EMPRESA, l.ID_CONTA,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA < @DtDe THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS SALDO_ANTERIOR,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA >= @DtDe AND l.ORIGEM <> 'ABERTURA' AND l.VALOR > 0 THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS ENTRADAS,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA >= @DtDe AND l.ORIGEM <> 'ABERTURA' AND l.VALOR < 0 THEN -l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS SAIDAS,
               CAST(SUM(CASE WHEN l.CONTA_SALDO = 1 AND l.DATA >= @DtDe AND l.ORIGEM = 'ABERTURA' THEN l.VALOR ELSE 0 END) AS DECIMAL(18,2)) AS ABERTURA,
               SUM(CASE WHEN l.DATA >= @DtDe AND l.ORIGEM <> 'ABERTURA' THEN 1 ELSE 0 END) AS QTD_LINHAS
        INTO #C
        FROM #L l
        GROUP BY l.ID_EMPRESA, l.ID_CONTA;

        IF @Modo = 'REAL'
            INSERT INTO #C (ID_EMPRESA, ID_CONTA, SALDO_ANTERIOR, ENTRADAS, SAIDAS, ABERTURA, QTD_LINHAS)
            SELECT k.ID_EMPRESA, k.ID_CONTA, 0, 0, 0, 0, 0
            FROM BANCO.Conta k WITH (NOLOCK)
            WHERE k.ATIVO = 1 AND (@IdEmpresa IS NULL OR k.ID_EMPRESA = @IdEmpresa)
              AND NOT EXISTS (SELECT 1 FROM #C c WHERE c.ID_EMPRESA = k.ID_EMPRESA AND c.ID_CONTA = k.ID_CONTA);

        SET @EtapaAtual = 'Consulta';
        ;WITH g AS
        (
            SELECT CAST(CASE WHEN GROUPING(c.ID_EMPRESA) = 1 THEN 'GERAL' WHEN GROUPING(c.ID_CONTA) = 1 THEN 'EMPRESA' ELSE 'CONTA' END AS VARCHAR(10)) AS NIVEL,
                   c.ID_EMPRESA, c.ID_CONTA,
                   CAST(SUM(c.SALDO_ANTERIOR) AS DECIMAL(18,2)) AS SALDO_ANTERIOR,
                   CAST(SUM(c.ENTRADAS) AS DECIMAL(18,2)) AS ENTRADAS,
                   CAST(SUM(c.SAIDAS) AS DECIMAL(18,2)) AS SAIDAS,
                   CAST(SUM(c.ABERTURA) AS DECIMAL(18,2)) AS ABERTURA,
                   SUM(c.QTD_LINHAS) AS QTD_LINHAS
            FROM #C c
            GROUP BY GROUPING SETS ((c.ID_EMPRESA, c.ID_CONTA), (c.ID_EMPRESA), ())
        )
        SELECT CAST(@Modo AS VARCHAR(10)) AS MODO, g.NIVEL,
               ISNULL(g.ID_EMPRESA, 0) AS ID_EMPRESA,
               CAST(CASE WHEN g.NIVEL = 'GERAL' THEN N'Todas as empresas' ELSE ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) END AS NVARCHAR(120)) AS EMPRESA,
               ISNULL(g.ID_CONTA, 0) AS ID_CONTA,
               CAST(CASE WHEN g.NIVEL <> 'CONTA' THEN N''
                         WHEN g.ID_CONTA IS NULL THEN N'(saldo da empresa)'
                         ELSE k.DESCRICAO + CASE WHEN k.ID_EMPRESA <> g.ID_EMPRESA THEN N' (' + ISNULL(NULLIF(ek.NOME_FANTASIA, N''), ek.RAZAO_SOCIAL) + N')' ELSE N'' END
                    END AS NVARCHAR(200)) AS CONTA,
               CAST(ISNULL(k.TIPO, '') AS VARCHAR(10)) AS TIPO_CONTA,
               g.SALDO_ANTERIOR, g.ENTRADAS, g.SAIDAS, g.ABERTURA,
               CAST(g.SALDO_ANTERIOR + g.ENTRADAS - g.SAIDAS + g.ABERTURA AS DECIMAL(18,2)) AS SALDO_FINAL,
               g.QTD_LINHAS,
               CAST(s.SALDO AS DECIMAL(18,2)) AS SALDO_SISTEMA,
               CAST(x.SALDO_FINAL AS DECIMAL(18,2)) AS SALDO_EXTRATO,
               x.DT_SALDO_FINAL AS DT_SALDO_EXTRATO,
               CAST(CASE WHEN s.SALDO IS NULL THEN NULL ELSE g.SALDO_ANTERIOR + g.ENTRADAS - g.SAIDAS + g.ABERTURA - s.SALDO END AS DECIMAL(18,2)) AS DIFERENCA_SISTEMA,
               CAST(@DtDe AS DATE) AS DT_DE, CAST(@DtAte AS DATE) AS DT_ATE
        FROM g
        LEFT JOIN CAD.Empresa e  WITH (NOLOCK) ON e.ID_EMPRESA = g.ID_EMPRESA
        LEFT JOIN BANCO.Conta k  WITH (NOLOCK) ON g.NIVEL = 'CONTA' AND k.ID_CONTA = g.ID_CONTA
        LEFT JOIN CAD.Empresa ek WITH (NOLOCK) ON ek.ID_EMPRESA = k.ID_EMPRESA
        OUTER APPLY (SELECT TOP 1 bs.SALDO FROM BANCO.fn_BANCO_Conta_Saldo(k.ID_CONTA, @DtAte) bs WHERE k.ID_CONTA IS NOT NULL AND bs.TEM_SALDO = 1) s
        OUTER APPLY (SELECT TOP 1 a.SALDO_FINAL, a.DT_SALDO_FINAL
                     FROM BANCO.Extrato_Arquivo a WITH (NOLOCK)
                     WHERE k.ID_CONTA IS NOT NULL AND a.ID_CONTA = k.ID_CONTA AND a.DT_SALDO_FINAL IS NOT NULL AND a.DT_SALDO_FINAL <= @DtAte
                     ORDER BY a.DT_SALDO_FINAL DESC, a.ID_EXTRATO_ARQUIVO DESC) x
        WHERE g.NIVEL <> 'GERAL' OR @IdEmpresa IS NULL
        ORDER BY CASE WHEN g.NIVEL = 'GERAL' THEN 1 ELSE 0 END, EMPRESA, g.ID_EMPRESA,
                 CASE g.NIVEL WHEN 'CONTA' THEN 0 ELSE 1 END, CONTA;

        DROP TABLE IF EXISTS #L;
        DROP TABLE IF EXISTS #C;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #L;
            DROP TABLE IF EXISTS #C;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível montar o resumo do livro caixa. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

PRINT N'Pacote pf4 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
