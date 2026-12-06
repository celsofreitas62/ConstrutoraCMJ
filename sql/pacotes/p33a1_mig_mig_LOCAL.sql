/*******************************************************************************
  Pacote      : P33a1 - migracao dos dados de reajuste das parcelas de venda do Access (MIG.DePara_Reajuste_Grupo, MIG_Reajuste_Processar); so migracao
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p33a1 já rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/local/P33a1_Migracao_Reajuste_LOCAL.sql (prévia; depois com @Executar = 1) e o teste P33a1.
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
-- Arquivo: sql/objetos/MIG/MIG.DePara_Reajuste_Grupo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[DePara_Reajuste_Grupo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : De-para dos "índices" do Access (que na prática são grupos de
                data-base dos contratos: "Opera Jul.24", "INCC-M out26"...) para
                o índice do sistema, o mês e o número-índice da data-base
                (P33a1). Os números foram deduzidos do valor atual das parcelas
                em aberto (valor ÷ valor original = fator do último reajuste do
                Access, feito com out/26 = 4.518,31) e vão para a Renata
                conferir (questionário P33a, pergunta 1); CONFERIDO = 1 quando
                ela confirmar. Lida pela MIG.MIG_Reajuste_Processar.
                Schema MIG: só migração, não entra no MASTER.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'MIG.DePara_Reajuste_Grupo', N'U') IS NULL
BEGIN
    CREATE TABLE [MIG].[DePara_Reajuste_Grupo]
    (
        GRUPO_ACCESS        INT            NOT NULL,
        NOME_ACCESS         NVARCHAR(60)   NOT NULL,
        CODIGO_INDICE       VARCHAR(20)    NOT NULL CONSTRAINT DF_DePara_Reajuste_INDICE DEFAULT ('INCC-M'),
        MES_BASE            DATE           NULL,
        NUMERO_INDICE_BASE  DECIMAL(18,6)  NULL,
        CONFERIDO           BIT            NOT NULL CONSTRAINT DF_DePara_Reajuste_CONFERIDO DEFAULT (0),
        OBSERVACAO          NVARCHAR(400)  NOT NULL CONSTRAINT DF_DePara_Reajuste_OBS DEFAULT (N''),
        CONSTRAINT PK_DePara_Reajuste_Grupo PRIMARY KEY (GRUPO_ACCESS)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/Carga_MIG_DePara_Reajuste_Grupo.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [MIG].[DePara_Reajuste_Grupo]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Grupos de data-base do Access com parcelas de venda em aberto
                (P33a1, LOCAL com o Access de 28/11/2026): mês pelo nome do grupo
                (quando dá) e número-índice deduzido do valor atual das parcelas.
                CONFERIDO = 0 até a Renata responder o questionário P33a (os
                números conferidos com a tabela dela de 2026 já vêm 1).
                Idempotente: apaga e carrega de novo (é da migração).
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DELETE FROM MIG.DePara_Reajuste_Grupo;

INSERT INTO MIG.DePara_Reajuste_Grupo (GRUPO_ACCESS, NOME_ACCESS, CODIGO_INDICE, MES_BASE, NUMERO_INDICE_BASE, CONFERIDO, OBSERVACAO)
VALUES
    (16, N'INCC-M',         'INCC-M', NULL,         3757.03, 0, N'Mês da data-base não identificado pelo nome (pergunta 1).'),
    (61, N'Orion Revenda1', 'INCC-M', NULL,         3757.03, 0, N'Mesmo número do grupo 16 (pergunta 1).'),
    (44, N'Orion Maio24',   'INCC-M', '2024-05-01', 3833.94, 0, N''),
    (51, N'Opera Jul.24',   'INCC-M', '2024-07-01', 3896.2883, 1, N'Conferido no exemplo da Renata de nov/2026 (3.896,2883).'),
    (52, N'Opera Out.24',   'INCC-M', '2024-10-01', 3971.58, 0, N''),
    (53, N'Opera Jan.25',   'INCC-M', '2025-01-01', 4037.87, 0, N''),
    (54, N'Opera Fev.25',   'INCC-M', '2025-02-01', 4058.44, 0, N'Deduzido das parcelas reajustadas; 5 parcelas nunca reajustadas (pergunta 6).'),
    (55, N'Opera Abr.25',   'INCC-M', '2025-04-01', 4097.92, 0, N''),
    (56, N'Opera Mai.25',   'INCC-M', '2025-05-01', 4108.57, 0, N''),
    (59, N'Orion Maio25',   'INCC-M', '2025-05-01', 4108.57, 0, N'Mesmo número do grupo 56.'),
    (58, N'Opera Jun.25',   'INCC-M', '2025-06-01', 4148.01, 0, N''),
    (60, N'Orion Dez2025',  'INCC-M', '2025-12-01', 4253.55, 0, N''),
    (62, N'INCC M jan26',   'INCC-M', '2026-01-01', 4280.34, 1, N'Igual à tabela INCC-M 2026 da Renata.'),
    (63, N'INCC M Fev26',   'INCC-M', '2026-02-01', 4294.90, 1, N'Igual à tabela INCC-M 2026 da Renata.'),
    (64, N'INCC-M jun26',   'INCC-M', '2026-06-01', 4426.02, 1, N'Igual à tabela INCC-M 2026 da Renata.'),
    (66, N'INCC-M out26',   'INCC-M', '2026-10-01', 4518.31, 1, N'Igual à tabela INCC-M 2026 da Renata; ainda sem reajuste.'),
    (41, N'INCC26',         'INCC-M', NULL,         NULL,    0, N'Uma parcela vencida em 2025 (Maui, pergunta 7): fica fora do reajuste até a resposta.');
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/MIG.MIG_Reajuste_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Reajuste_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Migração dos dados de reajuste das parcelas de venda em aberto
                (P33a1): para cada parcela a receber ABERTA ou PARCIAL que veio
                de venda do Access (FIN.Lancamento_Venda_Access, movimento
                atual), grava FIN.Parcela_Reajuste com:
                  VALOR_BASE      = ValorOriginalImovel (2 casas);
                  SOFRE_REAJUSTE  = SofreReajuste do Access, e o grupo precisa
                                    ter número-índice da data-base no de-para
                                    (MIG.DePara_Reajuste_Grupo); sem número,
                                    fica de fora (SOFRE_REAJUSTE = 0, aviso);
                  índice, mês e número-índice da data-base = do de-para;
                  TIPO_PARCELA    = início do complemento ("Mensal", "Chaves"...);
                  NUMERO/QTD      = do NumDoc ("Parcela 16/32");
                  ULTIMO_FATOR    = valor atual ÷ valor original (o que o Access
                                    já aplicou) e ULTIMO_MES_INDICE =
                                    @MesUltimoReajusteAccess (padrão out/2026).
                AVISO: valor atual diferente de valor original × (out/26 ÷ base)
                em mais de R$ 0,50 (as diferenças de centavos vêm das casas do
                número-índice da base e do valor original do Access).
                @Executar = 0 (padrão): só a prévia. @Executar = 1: grava tudo ou
                nada; pode rodar de novo: inclui as novas e atualiza só as que o
                sistema ainda não reajustou (DT_ULTIMO_REAJUSTE nulo).
                Devolve uma linha por parcela (SITUACAO OK, FORA ou AVISO).
                Schema MIG: só migração, não entra no MASTER.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
  Homologação (LOCAL):
    -- EXEC MIG.MIG_Reajuste_Processar @Executar = 0;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Reajuste_Processar]
    @Executar                 BIT  = 0,
    @MesUltimoReajusteAccess  DATE = '2026-10-01'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[MIG].[MIG_Reajuste_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Leitura';
    DECLARE @IdSistema  INT, @Usuario NVARCHAR(100), @Incluidas INT = 0, @Atualizadas INT = 0;

    DROP TABLE IF EXISTS #R;

    BEGIN TRY
        SELECT @IdSistema = u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdSistema), N'migracao');

        SELECT p.ID_PARCELA, va.ID_LANCAMENTO, va.CODIGO_ACCESS, va.CONTRATO, va.CLIENTE, va.IMOVEL, va.OBRA, p.DT_VENCIMENTO, p.VALOR AS VALOR_ATUAL,
               TRY_CONVERT(INT, a.IndiceReajuste)                                                     AS GRUPO,
               CAST(CASE WHEN a.SofreReajuste = N'True' THEN 1 ELSE 0 END AS BIT)                     AS SR_ACCESS,
               CAST(ROUND(TRY_CONVERT(DECIMAL(18,6), a.ValorOriginalImovel), 2) AS DECIMAL(18,2))     AS VALOR_BASE,
               LEFT(LTRIM(RTRIM(LEFT(ISNULL(a.Complemento, N''), CHARINDEX(N' - ', ISNULL(a.Complemento, N'') + N' - ') - 1))), 30) AS TIPO_PARCELA,
               LTRIM(RTRIM(ISNULL(a.NumDoc, N'')))                                                    AS NUMDOC,
               CAST(NULL AS SMALLINT) AS NUMERO, CAST(NULL AS SMALLINT) AS QTD,
               CAST(NULL AS INT) AS ID_INDICE, CAST(NULL AS DATE) AS MES_BASE, CAST(NULL AS DECIMAL(18,6)) AS NUMERO_BASE,
               CAST(0 AS BIT) AS SOFRE, CAST('OK' AS VARCHAR(6)) AS SITUACAO, CAST(N'' AS NVARCHAR(400)) AS AVISO,
               CAST(0 AS BIT) AS EXISTE, CAST(0 AS BIT) AS REAJUSTADA_NO_SISTEMA
        INTO #R
        FROM FIN.Lancamento_Venda_Access va
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = va.ID_LANCAMENTO
        INNER JOIN FIN.Parcela p    ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
        INNER JOIN MIG.Access_Movimento a ON TRY_CONVERT(INT, a.NumMovimento) = va.CODIGO_ACCESS
        WHERE va.ORIGEM_ACCESS = 'ACCESS_MOVTO'
          AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
          AND p.SITUACAO IN ('ABERTA', 'PARCIAL');

        SET @EtapaAtual = 'De-paras';
        -- "Parcela 16/32" -> 16 e 32
        UPDATE r
           SET r.NUMERO = TRY_CONVERT(SMALLINT, LTRIM(RTRIM(SUBSTRING(x.T, 1, CHARINDEX('/', x.T + '/') - 1)))),
               r.QTD    = TRY_CONVERT(SMALLINT, LTRIM(RTRIM(SUBSTRING(x.T, CHARINDEX('/', x.T + '/') + 1, 10))))
        FROM #R r
        CROSS APPLY (SELECT LTRIM(REPLACE(r.NUMDOC, N'Parcela', N'')) AS T) x
        WHERE r.NUMDOC LIKE N'Parcela%/%';

        UPDATE r
           SET r.ID_INDICE   = i.ID_INDICE,
               r.MES_BASE    = d.MES_BASE,
               r.NUMERO_BASE = d.NUMERO_INDICE_BASE
        FROM #R r
        INNER JOIN MIG.DePara_Reajuste_Grupo d ON d.GRUPO_ACCESS = r.GRUPO
        LEFT JOIN CAD.Indice i ON i.CODIGO = d.CODIGO_INDICE;

        UPDATE #R
           SET SOFRE = CASE WHEN SR_ACCESS = 1 AND ID_INDICE IS NOT NULL AND NUMERO_BASE > 0 AND VALOR_BASE > 0 THEN 1 ELSE 0 END;

        UPDATE #R
           SET SITUACAO = 'FORA',
               AVISO = CASE WHEN SR_ACCESS = 0 THEN N'No Access a parcela não sofre reajuste (valor fixo).'
                            WHEN VALOR_BASE IS NULL OR VALOR_BASE <= 0 THEN N'Sem valor original no Access.'
                            WHEN GRUPO IS NULL OR NOT EXISTS (SELECT 1 FROM MIG.DePara_Reajuste_Grupo d WHERE d.GRUPO_ACCESS = #R.GRUPO)
                                 THEN N'Grupo de data-base do Access sem de-para (' + ISNULL(CAST(GRUPO AS NVARCHAR(10)), N'vazio') + N').'
                            ELSE N'Grupo de data-base sem número-índice (aguardando a Renata).' END
        WHERE SOFRE = 0;

        UPDATE #R SET VALOR_BASE = VALOR_ATUAL WHERE VALOR_BASE IS NULL OR VALOR_BASE <= 0;

        UPDATE #R
           SET SITUACAO = 'AVISO',
               AVISO = N'Valor atual não bate com o original × fator do grupo (diferença de '
                     + FORMAT(ABS(VALOR_ATUAL - ROUND(VALOR_BASE * (4518.31 / NUMERO_BASE), 2)), 'N2', 'pt-BR') + N').'
        WHERE SOFRE = 1 AND ABS(VALOR_ATUAL - ROUND(VALOR_BASE * (CAST(4518.31 AS DECIMAL(18,6)) / NUMERO_BASE), 2)) > 0.50
          AND @MesUltimoReajusteAccess = '2026-10-01';

        UPDATE r SET r.EXISTE = 1, r.REAJUSTADA_NO_SISTEMA = CASE WHEN x.DT_ULTIMO_REAJUSTE IS NOT NULL THEN 1 ELSE 0 END
        FROM #R r INNER JOIN FIN.Parcela_Reajuste x ON x.ID_PARCELA = r.ID_PARCELA;

        IF ISNULL(@Executar, 0) = 1
        BEGIN
            SET @EtapaAtual = 'Gravação';
            EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdSistema, @Origem = N'MIGRACAO';
            BEGIN TRANSACTION;

            INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, TIPO_PARCELA,
                                              NUMERO_PARCELA, QTD_PARCELAS, GRUPO_ACCESS, ULTIMO_MES_INDICE, ULTIMO_FATOR, OBSERVACAO, USUARIO_CRIACAO)
            SELECT r.ID_PARCELA, r.SOFRE, r.ID_INDICE, r.MES_BASE, r.NUMERO_BASE, r.VALOR_BASE, r.TIPO_PARCELA,
                   r.NUMERO, r.QTD, r.GRUPO, CASE WHEN r.SOFRE = 1 THEN @MesUltimoReajusteAccess END,
                   CASE WHEN r.VALOR_BASE > 0 THEN CAST(r.VALOR_ATUAL / r.VALOR_BASE AS DECIMAL(18,8)) END,
                   LEFT(N'Migração do Access.' + CASE WHEN r.AVISO <> N'' THEN N' ' + r.AVISO ELSE N'' END, 400), @Usuario
            FROM #R r
            WHERE r.EXISTE = 0;
            SET @Incluidas = @@ROWCOUNT;

            UPDATE x
               SET x.SOFRE_REAJUSTE = r.SOFRE, x.ID_INDICE = r.ID_INDICE, x.MES_BASE = r.MES_BASE, x.NUMERO_INDICE_BASE = r.NUMERO_BASE,
                   x.VALOR_BASE = r.VALOR_BASE, x.TIPO_PARCELA = r.TIPO_PARCELA, x.NUMERO_PARCELA = r.NUMERO, x.QTD_PARCELAS = r.QTD,
                   x.GRUPO_ACCESS = r.GRUPO, x.ULTIMO_MES_INDICE = CASE WHEN r.SOFRE = 1 THEN @MesUltimoReajusteAccess END,
                   x.ULTIMO_FATOR = CASE WHEN r.VALOR_BASE > 0 THEN CAST(r.VALOR_ATUAL / r.VALOR_BASE AS DECIMAL(18,8)) END,
                   x.OBSERVACAO = LEFT(N'Migração do Access.' + CASE WHEN r.AVISO <> N'' THEN N' ' + r.AVISO ELSE N'' END, 400),
                   x.DT_ALTERACAO = SYSDATETIME(), x.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela_Reajuste x
            INNER JOIN #R r ON r.ID_PARCELA = x.ID_PARCELA
            WHERE r.EXISTE = 1 AND r.REAJUSTADA_NO_SISTEMA = 0
              AND (x.SOFRE_REAJUSTE <> r.SOFRE OR ISNULL(x.ID_INDICE, 0) <> ISNULL(r.ID_INDICE, 0) OR ISNULL(x.MES_BASE, '19000101') <> ISNULL(r.MES_BASE, '19000101')
                   OR ISNULL(x.NUMERO_INDICE_BASE, 0) <> ISNULL(r.NUMERO_BASE, 0) OR x.VALOR_BASE <> r.VALOR_BASE OR x.TIPO_PARCELA <> r.TIPO_PARCELA
                   OR ISNULL(x.NUMERO_PARCELA, 0) <> ISNULL(r.NUMERO, 0) OR ISNULL(x.QTD_PARCELAS, 0) <> ISNULL(r.QTD, 0));
            SET @Atualizadas = @@ROWCOUNT;

            COMMIT TRANSACTION;
        END;

        SELECT r.SITUACAO, r.AVISO, r.ID_PARCELA, r.ID_LANCAMENTO, r.CODIGO_ACCESS, r.CONTRATO, r.CLIENTE, r.IMOVEL, r.OBRA, r.DT_VENCIMENTO,
               r.TIPO_PARCELA, r.NUMERO, r.QTD, r.GRUPO, r.MES_BASE, r.NUMERO_BASE, r.VALOR_BASE, r.VALOR_ATUAL,
               CAST(CASE WHEN r.VALOR_BASE > 0 THEN r.VALOR_ATUAL / r.VALOR_BASE END AS DECIMAL(18,8)) AS FATOR_ATUAL,
               r.SOFRE AS SOFRE_REAJUSTE, r.EXISTE, r.REAJUSTADA_NO_SISTEMA, @Incluidas AS QTD_INCLUIDAS, @Atualizadas AS QTD_ATUALIZADAS
        FROM #R r
        ORDER BY CASE r.SITUACAO WHEN 'FORA' THEN 0 WHEN 'AVISO' THEN 1 ELSE 2 END, r.OBRA, r.CLIENTE, r.DT_VENCIMENTO;

        DROP TABLE IF EXISTS #R;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #R;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

PRINT N'Pacote p33a1_mig concluído sem erro.';
GO

SET NOEXEC OFF;
GO
