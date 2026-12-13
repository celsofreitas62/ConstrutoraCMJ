/*******************************************************************************
  Pacote      : P44a - receitas, saldo inicial de receitas e permuta na migracao do custo (MIG_Custo_Processar v1.1); so migracao
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 13/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p44a ja rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : EXEC MIG.MIG_Custo_Processar (conferencia por obra, despesas e receitas).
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
-- Arquivo: sql/objetos/MIG/MIG.MIG_Custo_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Custo_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Custo por empresa/obra na migração (P39b; mesma solução do livro
                caixa, P02g M2b). Para cada EmpVinculada do Access marcada com
                "Custos" e com centro de custo no de-para (MIG.DePara_Centro):
                1) FIN.Custo_Linha_Migrada = despesas pagas (NATUREZA D) e,
                   desde a v1.1, receitas recebidas (NATUREZA R) do Access
                   até @MigradoAte, do movimento e do arquivo morto, com as
                   regras do "Relatório Custos Empresa" e do "Custo empresa
                   fornec." (Plano1 <> 1, sem "Somente integração"; débito
                   <> 0 = despesa, crédito <> 0 = receita; uma linha com os
                   dois vira duas); parceiro, conta do plano e histórico
                   pelos de-paras (texto do Access quando não há); mais os
                   "saldos iniciais" de despesas e de receitas da
                   EmpVinculada; PERMUTA = D nas linhas do Plano1
                   @Plano1Permuta (25) e R nas do Plano3
                   @Plano3PermutaReceita (410), como as consultas "Custos
                   Permuta Despesas/Receita" do Access;
                2) parâmetro FIN_CUSTO_MIGRADO_ATE = @MigradoAte;
                3) parâmetro FIN_CUSTO_PERMUTA_CONTAS, só se estiver vazio:
                   contas do SisCMJ que vieram das contas de permuta do
                   Access (o código do grupo quando o grupo inteiro veio de
                   permuta).
                @MigradoAte vazio = o mesmo corte do livro caixa
                (FIN_LIVRO_MIGRADO_ATE) ou, sem ele, o último pagamento do
                Access até hoje. Refaz do zero a cada rodada.
                Devolve a conferência por obra (Access × migrado, despesas e
                receitas) e as EmpVinculadas com custos que ficaram de fora
                (sem centro).
                @Simular = 1: só a conferência (desfaz tudo).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).
    v1.1 (13/12/2026) - P44a1 (P45, custo por plano com receitas e saldo):
                        receitas e saldo inicial de receitas, PERMUTA e o
                        parâmetro FIN_CUSTO_PERMUTA_CONTAS; conferência
                        também das receitas; VALOR_EXATO (4 casas, como o
                        Access soma).

  Homologação (LOCAL):
    -- EXEC MIG.MIG_Custo_Processar @Simular = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Custo_Processar]
    @MigradoAte            DATE = NULL,
    @Simular               BIT  = 0,
    @Plano1Permuta         INT  = 25,
    @Plano3PermutaReceita  INT  = 410
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[MIG].[MIG_Custo_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Obras';
    DECLARE @Permuta    NVARCHAR(400);

    BEGIN TRY
        DROP TABLE IF EXISTS #V;
        SELECT TRY_CONVERT(INT, v.CodigoVinculada) AS VINC, v.NomeVinculada AS NOME,
               d.ID_CENTRO_CUSTO,
               CAST(ROUND(ISNULL(TRY_CONVERT(DECIMAL(18,4), v.SdoInicialDespesas), 0), 2) AS DECIMAL(18,2)) AS SALDO_INICIAL,
               CAST(ROUND(ISNULL(TRY_CONVERT(DECIMAL(18,4), v.SdoInicialReceitas), 0), 2) AS DECIMAL(18,2)) AS SALDO_RECEITAS,
               TRY_CONVERT(DATE, v.DataInicialCustos) AS DT_INICIAL
        INTO #V
        FROM MIG.Access_EmpVinculada v
        LEFT JOIN MIG.DePara_Centro d ON d.CODIGO_VINCULADA = TRY_CONVERT(INT, v.CodigoVinculada)
        WHERE v.Custos = 'True';

        SET @EtapaAtual = 'Corte';
        IF @MigradoAte IS NULL
            SET @MigradoAte = TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_LIVRO_MIGRADO_ATE'), N''))), N''), 23);
        IF @MigradoAte IS NULL
            SELECT @MigradoAte = MAX(TRY_CONVERT(DATE, m.DataPagto))
            FROM MIG.Access_Movimento m
            WHERE TRY_CONVERT(DATE, m.DataPagto) <= CAST(SYSDATETIME() AS DATE);
        IF @MigradoAte IS NULL
            THROW 50001, N'Não há pagamentos no Access.', 1;

        SET @EtapaAtual = 'Linhas do Access';
        DROP TABLE IF EXISTS #A;
        SELECT TRY_CONVERT(INT, t.NumMovimento) AS NUM, TRY_CONVERT(INT, t.EmpVinculada) AS VINC,
               TRY_CONVERT(DATE, t.DataPagto) AS DT_PAGAMENTO, TRY_CONVERT(DATE, t.DataMovto) AS DT_MOVIMENTO, TRY_CONVERT(DATE, t.DataVencto) AS DT_VENCIMENTO,
               CAST(ROUND(ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0), 2) AS DECIMAL(18,2)) AS VALOR,
               CAST(ROUND(ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorCredito), 0), 2) AS DECIMAL(18,2)) AS VALOR_CREDITO,
               ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0)  AS VALOR4,
               ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorCredito), 0) AS VALOR_CREDITO4,
               TRY_CONVERT(INT, t.CodigoParceiro) AS PARCEIRO_ACCESS, TRY_CONVERT(INT, t.CodHistorico) AS HIST_ACCESS,
               TRY_CONVERT(INT, t.Plano1) AS PLANO1,
               TRY_CONVERT(INT, t.Plano3) AS PLANO3,
               CAST(LEFT(ISNULL(t.NumDoc, N''), 40) AS NVARCHAR(40)) AS DOCUMENTO,
               CAST(LEFT(ISNULL(t.Complemento, N''), 300) AS NVARCHAR(300)) AS COMPLEMENTO
        INTO #A
        FROM (SELECT NumMovimento, EmpVinculada, DataPagto, DataMovto, DataVencto, ValorDebito, ValorCredito, CodigoParceiro, CodHistorico, Plano1, Plano3, NumDoc, Complemento, SomenteIntegracao
              FROM MIG.Access_Movimento
              UNION ALL
              SELECT NumMovimento, EmpVinculada, DataPagto, DataMovto, DataVencto, ValorDebito, ValorCredito, CodigoParceiro, CodHistorico, Plano1, Plano3, NumDoc, Complemento, SomenteIntegracao
              FROM MIG.Access_ArquivoMorto) t
        WHERE ISNULL(t.Plano1, N'') <> N'1'
          AND ISNULL(t.SomenteIntegracao, N'') <> N'True'
          AND (ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0) <> 0 OR ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorCredito), 0) <> 0)
          AND TRY_CONVERT(DATE, t.DataPagto) <= @MigradoAte
          AND TRY_CONVERT(INT, t.EmpVinculada) IN (SELECT VINC FROM #V);

        SET @EtapaAtual = 'Contas de permuta';
        ;WITH PA AS (   -- contas do SisCMJ que vieram das contas de permuta do Access
            SELECT DISTINCT vc.ID_PLANO_CONTA, vc.CODIGO, vc.ID_PLANO_GRUPO, vc.NUMERO_GRUPO,
                   CAST(CASE WHEN TRY_CONVERT(INT, p3.Plano3) = @Plano3PermutaReceita THEN 'R' ELSE 'D' END AS CHAR(1)) AS QUAL
            FROM MIG.Access_Plano3 p3
            INNER JOIN MIG.Access_Plano2 p2 ON p2.Plano2 = p3.Plano2
            INNER JOIN MIG.DePara_Plano dp  ON dp.PLANO3_ACCESS = TRY_CONVERT(INT, p3.Plano3)
            INNER JOIN CAD.vw_CAD_Plano_Conta vc ON vc.ID_PLANO_CONTA = dp.ID_PLANO_CONTA
            WHERE TRY_CONVERT(INT, p2.Plano1) = @Plano1Permuta OR TRY_CONVERT(INT, p3.Plano3) = @Plano3PermutaReceita),
        GI AS (         -- grupos em que toda conta com de-para veio de permuta de despesa
            SELECT pa.ID_PLANO_GRUPO, MAX(pa.NUMERO_GRUPO) AS NUMERO_GRUPO
            FROM PA pa
            WHERE pa.QUAL = 'D'
              AND NOT EXISTS (SELECT 1
                              FROM MIG.DePara_Plano dp
                              INNER JOIN CAD.vw_CAD_Plano_Conta vc ON vc.ID_PLANO_CONTA = dp.ID_PLANO_CONTA
                              WHERE vc.ID_PLANO_GRUPO = pa.ID_PLANO_GRUPO
                                AND NOT EXISTS (SELECT 1 FROM PA x WHERE x.ID_PLANO_CONTA = vc.ID_PLANO_CONTA AND x.QUAL = 'D'))
            GROUP BY pa.ID_PLANO_GRUPO),
        CODS AS (
            SELECT CAST(RIGHT('0' + CONVERT(VARCHAR(3), gi.NUMERO_GRUPO), 2) AS NVARCHAR(20)) AS CODIGO FROM GI gi
            UNION
            SELECT CAST(pa.CODIGO AS NVARCHAR(20)) FROM PA pa
            WHERE pa.QUAL = 'R' OR NOT EXISTS (SELECT 1 FROM GI gi WHERE gi.ID_PLANO_GRUPO = pa.ID_PLANO_GRUPO))
        SELECT @Permuta = STRING_AGG(c.CODIGO, N';') WITHIN GROUP (ORDER BY c.CODIGO) FROM CODS c;

        BEGIN TRANSACTION;

            SET @EtapaAtual = 'Linhas migradas';
            DELETE FROM FIN.Custo_Linha_Migrada;

            INSERT INTO FIN.Custo_Linha_Migrada (TIPO_LINHA, ID_CENTRO_CUSTO, DT_PAGAMENTO, DT_MOVIMENTO, DT_VENCIMENTO, VALOR, ID_PESSOA, PARCEIRO,
                                                 DOCUMENTO, ID_PLANO_CONTA, PLANO, HISTORICO, NUM_ACCESS, VINCULADA_ACCESS, NATUREZA, PERMUTA, VALOR_EXATO)
            SELECT 'MOVIMENTO', v.ID_CENTRO_CUSTO, a.DT_PAGAMENTO, a.DT_MOVIMENTO, a.DT_VENCIMENTO, n.VALOR, p.ID_PESSOA,
                   CAST(LEFT(ISNULL(ap.NomeParceiro, N''), 150) AS NVARCHAR(150)), a.DOCUMENTO, dp.ID_PLANO_CONTA,
                   CAST(LEFT(ISNULL(p3.DescricaoPlano3, N''), 200) AS NVARCHAR(200)),
                   CAST(CASE WHEN a.COMPLEMENTO <> N'' THEN a.COMPLEMENTO ELSE LEFT(ISNULL(h.Descricao, N''), 300) END AS NVARCHAR(300)),
                   a.NUM, a.VINC, n.NATUREZA,
                   CAST(CASE WHEN a.PLANO1 = @Plano1Permuta THEN 'D' WHEN a.PLANO3 = @Plano3PermutaReceita THEN 'R' ELSE '' END AS CHAR(1)),
                   n.VALOR4
            FROM #A a
            INNER JOIN #V v ON v.VINC = a.VINC
            CROSS APPLY (VALUES (CAST('D' AS CHAR(1)), a.VALOR, a.VALOR4), (CAST('R' AS CHAR(1)), a.VALOR_CREDITO, a.VALOR_CREDITO4)) n (NATUREZA, VALOR, VALOR4)
            LEFT  JOIN MIG.DePara_Plano dp ON dp.PLANO3_ACCESS = a.PLANO3
            OUTER APPLY (SELECT TOP (1) x.ID_PESSOA FROM CAD.Pessoa x WHERE x.CODIGO_ACCESS = a.PARCEIRO_ACCESS ORDER BY x.ID_PESSOA) p
            OUTER APPLY (SELECT TOP (1) y.NomeParceiro FROM MIG.Access_Parceiros y WHERE TRY_CONVERT(INT, y.CodigoParceiro) = a.PARCEIRO_ACCESS) ap
            OUTER APPLY (SELECT TOP (1) z.DescricaoPlano3 FROM MIG.Access_Plano3 z WHERE TRY_CONVERT(INT, z.Plano3) = a.PLANO3) p3
            OUTER APPLY (SELECT TOP (1) w.Descricao FROM MIG.Access_Historico w WHERE TRY_CONVERT(INT, w.CodHistorico) = a.HIST_ACCESS) h
            WHERE v.ID_CENTRO_CUSTO IS NOT NULL
              AND n.VALOR4 <> 0;

            INSERT INTO FIN.Custo_Linha_Migrada (TIPO_LINHA, ID_CENTRO_CUSTO, DT_PAGAMENTO, VALOR, PLANO, HISTORICO, VINCULADA_ACCESS, NATUREZA, PERMUTA, VALOR_EXATO)
            SELECT 'SALDO_INICIAL', v.ID_CENTRO_CUSTO, NULL, s.VALOR, s.PLANO, s.HISTORICO, v.VINC, s.NATUREZA, '', s.VALOR
            FROM #V v
            CROSS APPLY (VALUES (CAST('D' AS CHAR(1)), v.SALDO_INICIAL,  N'Saldo inicial de despesas (Access)', N'Saldo inicial de despesas da obra no Access'),
                                (CAST('R' AS CHAR(1)), v.SALDO_RECEITAS, N'Saldo inicial de receitas (Access)', N'Saldo inicial de receitas da obra no Access')) s (NATUREZA, VALOR, PLANO, HISTORICO)
            WHERE v.ID_CENTRO_CUSTO IS NOT NULL AND s.VALOR <> 0;

            SET @EtapaAtual = 'Parâmetros';
            UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), @MigradoAte, 23) WHERE CHAVE = 'FIN_CUSTO_MIGRADO_ATE';
            UPDATE SIS.Parametro SET VALOR = ISNULL(@Permuta, N'')
            WHERE CHAVE = 'FIN_CUSTO_PERMUTA_CONTAS' AND LTRIM(RTRIM(ISNULL(VALOR, N''))) = N'';

            SET @EtapaAtual = 'Conferência';
            SELECT CONVERT(CHAR(10), @MigradoAte, 23) AS MIGRADO_ATE, v.VINC AS VINCULADA_ACCESS, v.NOME, v.ID_CENTRO_CUSTO,
                   CAST(v.SALDO_INICIAL + ISNULL((SELECT SUM(a.VALOR) FROM #A a WHERE a.VINC = v.VINC), 0) AS DECIMAL(18,2)) AS ACCESS_TOTAL,
                   CAST(ISNULL((SELECT SUM(g.VALOR) FROM FIN.Custo_Linha_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC AND g.NATUREZA = 'D'), 0) AS DECIMAL(18,2)) AS MIGRADO_TOTAL,
                   CAST(v.SALDO_RECEITAS + ISNULL((SELECT SUM(a.VALOR_CREDITO) FROM #A a WHERE a.VINC = v.VINC), 0) AS DECIMAL(18,2)) AS ACCESS_RECEITAS,
                   CAST(ISNULL((SELECT SUM(g.VALOR) FROM FIN.Custo_Linha_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC AND g.NATUREZA = 'R'), 0) AS DECIMAL(18,2)) AS MIGRADO_RECEITAS,
                   (SELECT COUNT(*) FROM FIN.Custo_Linha_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC AND g.TIPO_LINHA = 'MOVIMENTO') AS LINHAS,
                   (SELECT COUNT(*) FROM FIN.Custo_Linha_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC AND g.ID_PLANO_CONTA IS NULL AND g.TIPO_LINHA = 'MOVIMENTO') AS SEM_CONTA_PLANO,
                   (SELECT COUNT(*) FROM FIN.Custo_Linha_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC AND g.PERMUTA <> '') AS LINHAS_PERMUTA,
                   CAST(CASE WHEN v.ID_CENTRO_CUSTO IS NULL THEN N'FORA: sem centro de custo no de-para' ELSE N'' END AS NVARCHAR(60)) AS AVISO
            FROM #V v
            ORDER BY v.VINC;

            SELECT CAST(ISNULL(@Permuta, N'') AS NVARCHAR(400)) AS PERMUTA_CALCULADA,
                   CAST(ISNULL(SIS.fn_SIS_Parametro('FIN_CUSTO_PERMUTA_CONTAS'), N'') AS NVARCHAR(400)) AS FIN_CUSTO_PERMUTA_CONTAS;

        IF @Simular = 1 ROLLBACK TRANSACTION; ELSE COMMIT TRANSACTION;

        DROP TABLE IF EXISTS #A;
        DROP TABLE IF EXISTS #V;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #A;
            DROP TABLE IF EXISTS #V;
            IF ERROR_NUMBER() <> 50001
                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

PRINT N'Pacote p44a_mig concluído sem erro.';
GO

SET NOEXEC OFF;
GO
