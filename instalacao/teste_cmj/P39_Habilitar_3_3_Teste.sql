/*******************************************************************************
  Script      : P39_Habilitar_3_3_Teste.sql (servidor da CMJ, banco de TESTE)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026 (P39e)
  Quando      : depois do atualizar.cmd da versão 3.3, no SSMS do servidor.
  O que faz   : - liga a tela nova Financeiro › Custo por empresa/obra (FIN-0011);
                - cria (ou atualiza) a rotina da migração MIG.MIG_Custo_Processar
                  e traz do Access as despesas pagas por obra até o corte do
                  livro caixa (FIN_LIVRO_MIGRADO_ATE), para o relatório ficar
                  igual ao "Custo empresa fornec." do Access;
                - conferência: Orion, novembro/2026 (Access de 12/12:
                  Anterior 6.877.460,42 / No período 291.606,06 / Total 7.169.066,48).
                Pode rodar de novo (refaz as linhas trazidas do Access).
*******************************************************************************/
USE [SISTEMACMJ];
GO
IF DB_NAME() <> N'SISTEMACMJ'
   OR ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'') <> N'TESTE'
   OR NOT EXISTS (SELECT 1 FROM SIS.Versao_Banco WHERE VERSAO = '3.3')
   OR OBJECT_ID(N'MIG.Access_Movimento', N'U') IS NULL
BEGIN
    RAISERROR(N'Este script só roda no banco SISTEMACMJ de TESTE, já na versão 3.3 e com os dados da migração. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO

/*******************************************************************************
  Objeto      : [MIG].[MIG_Custo_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Custo por empresa/obra na migração (P39b; mesma solução do livro
                caixa, P02g M2b). Para cada EmpVinculada do Access marcada com
                "Custos" e com centro de custo no de-para (MIG.DePara_Centro):
                1) FIN.Custo_Linha_Migrada = despesas pagas do Access até
                   @MigradoAte, do movimento e do arquivo morto, com as regras
                   do "Custo empresa fornec." (Plano1 <> 1, sem "Somente
                   integração", débito <> 0); parceiro, conta do plano e
                   histórico pelos de-paras (texto do Access quando não há);
                   mais o "saldo inicial de despesas" da EmpVinculada;
                2) parâmetro FIN_CUSTO_MIGRADO_ATE = @MigradoAte.
                @MigradoAte vazio = o mesmo corte do livro caixa
                (FIN_LIVRO_MIGRADO_ATE) ou, sem ele, o último pagamento do
                Access até hoje. Refaz do zero a cada rodada.
                Devolve a conferência por obra (Access × migrado) e as
                EmpVinculadas com custos que ficaram de fora (sem centro).
                @Simular = 1: só a conferência (desfaz tudo).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39b).

  Homologação (LOCAL):
    -- EXEC MIG.MIG_Custo_Processar @Simular = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Custo_Processar]
    @MigradoAte  DATE = NULL,
    @Simular     BIT  = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[MIG].[MIG_Custo_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Obras';

    BEGIN TRY
        DROP TABLE IF EXISTS #V;
        SELECT TRY_CONVERT(INT, v.CodigoVinculada) AS VINC, v.NomeVinculada AS NOME,
               d.ID_CENTRO_CUSTO,
               CAST(ROUND(ISNULL(TRY_CONVERT(DECIMAL(18,4), v.SdoInicialDespesas), 0), 2) AS DECIMAL(18,2)) AS SALDO_INICIAL,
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
               TRY_CONVERT(INT, t.CodigoParceiro) AS PARCEIRO_ACCESS, TRY_CONVERT(INT, t.CodHistorico) AS HIST_ACCESS,
               TRY_CONVERT(INT, t.Plano3) AS PLANO3,
               CAST(LEFT(ISNULL(t.NumDoc, N''), 40) AS NVARCHAR(40)) AS DOCUMENTO,
               CAST(LEFT(ISNULL(t.Complemento, N''), 300) AS NVARCHAR(300)) AS COMPLEMENTO
        INTO #A
        FROM (SELECT NumMovimento, EmpVinculada, DataPagto, DataMovto, DataVencto, ValorDebito, CodigoParceiro, CodHistorico, Plano1, Plano3, NumDoc, Complemento, SomenteIntegracao
              FROM MIG.Access_Movimento
              UNION ALL
              SELECT NumMovimento, EmpVinculada, DataPagto, DataMovto, DataVencto, ValorDebito, CodigoParceiro, CodHistorico, Plano1, Plano3, NumDoc, Complemento, SomenteIntegracao
              FROM MIG.Access_ArquivoMorto) t
        WHERE ISNULL(t.Plano1, N'') <> N'1'
          AND ISNULL(t.SomenteIntegracao, N'') <> N'True'
          AND ISNULL(TRY_CONVERT(DECIMAL(18,4), t.ValorDebito), 0) <> 0
          AND TRY_CONVERT(DATE, t.DataPagto) <= @MigradoAte
          AND TRY_CONVERT(INT, t.EmpVinculada) IN (SELECT VINC FROM #V);

        BEGIN TRANSACTION;

            SET @EtapaAtual = 'Linhas migradas';
            DELETE FROM FIN.Custo_Linha_Migrada;

            INSERT INTO FIN.Custo_Linha_Migrada (TIPO_LINHA, ID_CENTRO_CUSTO, DT_PAGAMENTO, DT_MOVIMENTO, DT_VENCIMENTO, VALOR, ID_PESSOA, PARCEIRO,
                                                 DOCUMENTO, ID_PLANO_CONTA, PLANO, HISTORICO, NUM_ACCESS, VINCULADA_ACCESS)
            SELECT 'MOVIMENTO', v.ID_CENTRO_CUSTO, a.DT_PAGAMENTO, a.DT_MOVIMENTO, a.DT_VENCIMENTO, a.VALOR, p.ID_PESSOA,
                   CAST(LEFT(ISNULL(ap.NomeParceiro, N''), 150) AS NVARCHAR(150)), a.DOCUMENTO, dp.ID_PLANO_CONTA,
                   CAST(LEFT(ISNULL(p3.DescricaoPlano3, N''), 200) AS NVARCHAR(200)),
                   CAST(CASE WHEN a.COMPLEMENTO <> N'' THEN a.COMPLEMENTO ELSE LEFT(ISNULL(h.Descricao, N''), 300) END AS NVARCHAR(300)),
                   a.NUM, a.VINC
            FROM #A a
            INNER JOIN #V v ON v.VINC = a.VINC
            LEFT  JOIN MIG.DePara_Plano dp ON dp.PLANO3_ACCESS = a.PLANO3
            OUTER APPLY (SELECT TOP (1) x.ID_PESSOA FROM CAD.Pessoa x WHERE x.CODIGO_ACCESS = a.PARCEIRO_ACCESS ORDER BY x.ID_PESSOA) p
            OUTER APPLY (SELECT TOP (1) y.NomeParceiro FROM MIG.Access_Parceiros y WHERE TRY_CONVERT(INT, y.CodigoParceiro) = a.PARCEIRO_ACCESS) ap
            OUTER APPLY (SELECT TOP (1) z.DescricaoPlano3 FROM MIG.Access_Plano3 z WHERE TRY_CONVERT(INT, z.Plano3) = a.PLANO3) p3
            OUTER APPLY (SELECT TOP (1) w.Descricao FROM MIG.Access_Historico w WHERE TRY_CONVERT(INT, w.CodHistorico) = a.HIST_ACCESS) h
            WHERE v.ID_CENTRO_CUSTO IS NOT NULL;

            INSERT INTO FIN.Custo_Linha_Migrada (TIPO_LINHA, ID_CENTRO_CUSTO, DT_PAGAMENTO, VALOR, PLANO, HISTORICO, VINCULADA_ACCESS)
            SELECT 'SALDO_INICIAL', v.ID_CENTRO_CUSTO, NULL, v.SALDO_INICIAL, N'Saldo inicial de despesas (Access)',
                   N'Saldo inicial de despesas da obra no Access', v.VINC
            FROM #V v
            WHERE v.ID_CENTRO_CUSTO IS NOT NULL AND v.SALDO_INICIAL <> 0;

            SET @EtapaAtual = 'Parâmetro';
            UPDATE SIS.Parametro SET VALOR = CONVERT(NVARCHAR(10), @MigradoAte, 23) WHERE CHAVE = 'FIN_CUSTO_MIGRADO_ATE';

            SET @EtapaAtual = 'Conferência';
            SELECT CONVERT(CHAR(10), @MigradoAte, 23) AS MIGRADO_ATE, v.VINC AS VINCULADA_ACCESS, v.NOME, v.ID_CENTRO_CUSTO,
                   CAST(v.SALDO_INICIAL + ISNULL((SELECT SUM(a.VALOR) FROM #A a WHERE a.VINC = v.VINC), 0) AS DECIMAL(18,2)) AS ACCESS_TOTAL,
                   CAST(ISNULL((SELECT SUM(g.VALOR) FROM FIN.Custo_Linha_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC), 0) AS DECIMAL(18,2)) AS MIGRADO_TOTAL,
                   (SELECT COUNT(*) FROM FIN.Custo_Linha_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC AND g.TIPO_LINHA = 'MOVIMENTO') AS LINHAS,
                   (SELECT COUNT(*) FROM FIN.Custo_Linha_Migrada g WHERE g.VINCULADA_ACCESS = v.VINC AND g.ID_PLANO_CONTA IS NULL AND g.TIPO_LINHA = 'MOVIMENTO') AS SEM_CONTA_PLANO,
                   CAST(CASE WHEN v.ID_CENTRO_CUSTO IS NULL THEN N'FORA: sem centro de custo no de-para' ELSE N'' END AS NVARCHAR(60)) AS AVISO
            FROM #V v
            ORDER BY v.VINC;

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

SET NOCOUNT ON;
UPDATE SIS.Item
   SET HABILITADO = 1, SO_TESTE = 0, MOTIVO_HABILITACAO = N'Versão 3.3: custo por empresa/obra (P39)', DT_HABILITACAO = SYSDATETIME(),
       USUARIO_HABILITACAO = N'instalacao', DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO = 'FIN_CUSTO' AND (HABILITADO = 0 OR SO_TESTE = 1);
GO

EXEC MIG.MIG_Custo_Processar;
GO

DECLARE @c INT = (SELECT TOP (1) ID_CENTRO_CUSTO FROM FIN.Custo_Linha_Migrada WHERE VINCULADA_ACCESS = 75);
SELECT N'Orion nov/2026' AS CONFERENCIA,
       SUM(CASE WHEN TIPO_LINHA = 'SALDO_INICIAL' OR DT_PAGAMENTO < '20261101' THEN VALOR ELSE 0 END) AS ANTERIOR,
       SUM(CASE WHEN TIPO_LINHA = 'MOVIMENTO' AND DT_PAGAMENTO >= '20261101' THEN VALOR ELSE 0 END) AS NO_PERIODO,
       SUM(VALOR) AS TOTAL
FROM FIN.fn_FIN_Custo_Linhas(NULL, @c, '20261130');
SELECT CODIGO, NOME, CODIGO_CURTO, CASE WHEN HABILITADO = 1 THEN N'ligada' ELSE N'desligada' END AS SITUACAO FROM SIS.Item WHERE CODIGO = 'FIN_CUSTO';
GO
SET NOEXEC OFF;
GO
