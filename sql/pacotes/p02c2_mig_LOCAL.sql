/*******************************************************************************
  Pacote      : P02c2 - respostas da Renata a conferencia das ocorrencias mensais (MIG.Ocorrencia_Resposta, MIG_Ocorrencias_Processar v1.2); so migracao
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p02c já rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/local/P02c_Migracao_Ocorrencias_LOCAL.sql com @Executar = 1 e sql/testes/MIG/P02c_Homologacao_Migracao_Ocorrencias.sql.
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
-- Arquivo: sql/objetos/MIG/MIG.Ocorrencia_Resposta.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[Ocorrencia_Resposta]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Respostas da CMJ (Renata) à conferência das ocorrências mensais
                do Access (P02c2; documento
                CashBookCMJ/Ocorrencias_Mensais/Conferencia_Ocorrencias_Mensais_CMJ_P02cRESPONDIDO.docx,
                06/12/2026). Uma linha por ocorrência com resposta diferente de
                "continua como está": CONTINUA = 0 e sem centro de destino
                encerra; CENTRO_DESTINO = código do centro de custo para onde a
                ocorrência muda ("Mudar para empresa 68-Opera": continua no
                centro novo, com a conta bancária que as outras ocorrências
                daquele centro usam); VALOR_ESTIMADO = 1 marca o valor como
                estimado ("Preciso lembrar que tenho que pagar essa despesa.
                Não atualizo o valor em ocorrências"). Lida pela
                MIG.MIG_Ocorrencias_Processar (v1.2). Schema MIG: só migração,
                não entra no MASTER.
  Changelog:
    v1.0 (06/12/2026) - Criação (P02c2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'MIG.Ocorrencia_Resposta', N'U') IS NULL
BEGIN
    CREATE TABLE [MIG].[Ocorrencia_Resposta]
    (
        CODIGO_ACCESS    INT            NOT NULL,
        CONTINUA         BIT            NOT NULL,
        CENTRO_DESTINO   VARCHAR(20)    NULL,
        VALOR_ESTIMADO   BIT            NOT NULL CONSTRAINT DF_Ocorrencia_Resposta_ESTIMADO DEFAULT (0),
        OBSERVACAO       NVARCHAR(400)  NOT NULL CONSTRAINT DF_Ocorrencia_Resposta_OBS DEFAULT (N''),
        FONTE            NVARCHAR(200)  NOT NULL CONSTRAINT DF_Ocorrencia_Resposta_FONTE DEFAULT (N''),
        DT_CRIACAO       DATETIME2(0)   NOT NULL CONSTRAINT DF_Ocorrencia_Resposta_DT DEFAULT (SYSDATETIME()),
        CONSTRAINT PK_Ocorrencia_Resposta PRIMARY KEY (CODIGO_ACCESS)
    );
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/Carga_MIG_Ocorrencia_Resposta.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga de [MIG].[Ocorrencia_Resposta]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Respostas da Renata (06/12/2026) à conferência das 135
                ocorrências mensais (P02c2): 32 linhas diferentes de "Sim" sem
                observação: 3 encerram, 4 mudam para o centro 68 (Opera) e
                25 ficam com o valor estimado. Idempotente: apaga e carrega de
                novo (é da migração, não do usuário).
  Changelog:
    v1.0 (06/12/2026) - Criação (P02c2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DELETE FROM MIG.Ocorrencia_Resposta;

INSERT INTO MIG.Ocorrencia_Resposta (CODIGO_ACCESS, CONTINUA, CENTRO_DESTINO, VALOR_ESTIMADO, OBSERVACAO, FONTE)
SELECT v.N, v.C, v.D, v.E, v.O, N'Conferencia_Ocorrencias_Mensais_CMJ_P02cRESPONDIDO.docx (Renata, 06/12/2026)'
FROM (VALUES
        (1041, 0, '68', 0, N'Mudar para empresa 68-Opera'),
        (971, 0, '68', 0, N'Mudar para empresa 68-Opera'),
        (941, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (1062, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (927, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (949, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (943, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (993, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (944, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (950, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (947, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (948, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências'),
        (1022, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1040, 0, '68', 0, N'Mudar para empresa 68-Opera'),
        (970, 0, '68', 0, N'Mudar para empresa 68-Opera'),
        (1077, 0, NULL, 0, N''),
        (1021, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1014, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (988, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1019, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (992, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1004, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (999, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (987, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1028, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (989, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1024, 0, NULL, 0, N''),
        (1082, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (1076, 0, NULL, 0, N''),
        (840, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (13, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.'),
        (495, 1, NULL, 1, N'Preciso lembrar que tenho que pagar essa despesa. Não atualizo o valor  em ocorrências.')
     ) v (N, C, D, E, O);
GO

-- =============================================================================
-- Arquivo: sql/objetos/MIG/MIG.MIG_Ocorrencias_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [MIG].[MIG_Ocorrencias_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : Migração das ocorrências mensais do Access (P02c; aprovado pelo
                Celso em 05/12/2026) de MIG.Access_Ocorrencias para
                FIN.Ocorrencia, com os mesmos de-paras da migração do movimento:
                  centro  = DePara_Plano (imóvel da conta) ou DePara_Centro
                            (EmpVinculada); empresa vem do centro;
                  parceiro, conta bancária, histórico padrão = CODIGO_ACCESS
                            (conta 1/2/3/9 do Access não é banco: sem conta
                            prevista);
                  conta do plano = DePara_Plano (Plano3);
                  tipo   = débito → a pagar, crédito → a receber;
                  integração = SomenteIntegracao → SO_CONTABIL,
                            Integracao → COMPLETA, senão NENHUMA;
                  dia do vencimento = DiaVencimento (fora de 1..31: dia do
                            DataVencto, senão 10, com aviso);
                  início = mês do DataMovto; COMPETENCIA_ACCESS_ATE =
                            último ano/mês gerado pelo Access
                            (Access_Ocorrencias_AnoMes): nada até ele é gerado
                            de novo.
                Situação: com parceiro, centro ou conta do plano desativados =
                ENCERRADA (motivo da migração); sem de-para = NÃO MIGRA (fica na
                lista para a Renata). CODIGO_ACCESS = NumMovimento.
                @Executar = 0 (padrão): só a prévia. @Executar = 1: grava tudo ou
                nada; pode rodar de novo (na virada, com o Access novo): inclui
                as novas e atualiza só as que ninguém alterou no sistema.
                Devolve a lista (uma linha por ocorrência do Access).
                Respostas da CMJ (v1.2, P02c2): MIG.Ocorrencia_Resposta encerra
                (CONTINUA = 0), muda de centro (CENTRO_DESTINO: centro, empresa
                e a conta bancária mais usada pelas ocorrências daquele centro)
                e marca o valor estimado (VALOR_ESTIMADO).
                Schema MIG: só migração, não entra no MASTER.

  Changelog:
    v1.0 (05/12/2026) - Criação (P02c).
    v1.2 (06/12/2026) - P02c2: aplica as respostas da Renata
                        (MIG.Ocorrencia_Resposta) e grava VALOR_ESTIMADO.

  Homologação (LOCAL):
    -- EXEC MIG.MIG_Carga_Processar @Somente = N'Access_Ocorrencias,Access_Ocorrencias_AnoMes';
    -- EXEC MIG.MIG_Ocorrencias_Processar @Executar = 0;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [MIG].[MIG_Ocorrencias_Processar]
    @Executar  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[MIG].[MIG_Ocorrencias_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Leitura';
    DECLARE @IdSistema  INT, @Usuario NVARCHAR(100), @AccessAte DATE, @QtdIncluidas INT = 0, @QtdAtualizadas INT = 0;

    DROP TABLE IF EXISTS #O;

    BEGIN TRY
        SELECT @IdSistema = u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdSistema), N'migracao');

        SELECT TOP (1) @AccessAte = DATEFROMPARTS(a.ANO, a.MES, 1)
        FROM (SELECT TRY_CONVERT(INT, x.UltimoAnoGerado) AS ANO, TRY_CONVERT(INT, x.UltimoMesGerado) AS MES FROM MIG.Access_Ocorrencias_AnoMes x) a
        WHERE a.ANO BETWEEN 2000 AND 2100 AND a.MES BETWEEN 1 AND 12
        ORDER BY a.ANO DESC, a.MES DESC;

        SELECT TRY_CONVERT(INT, a.NumMovimento)                                                     AS NUM,
               TRY_CONVERT(INT, a.EmpVinculada)                                                     AS EV,
               TRY_CONVERT(INT, a.CodigoParceiro)                                                   AS PAR,
               TRY_CONVERT(INT, a.CodHistorico)                                                     AS HIST,
               TRY_CONVERT(INT, a.Plano3)                                                           AS P3,
               TRY_CONVERT(INT, a.ContaFinanceira)                                                  AS CONTA,
               TRY_CONVERT(DATE, LEFT(a.DataMovto, 10))                                             AS DM,
               TRY_CONVERT(DATE, LEFT(a.DataVencto, 10))                                            AS DV,
               ISNULL(TRY_CONVERT(DECIMAL(18,2), a.ValorDebito), 0)                                 AS DEB,
               ISNULL(TRY_CONVERT(DECIMAL(18,2), a.ValorCredito), 0)                                AS CRE,
               LEFT(LTRIM(RTRIM(ISNULL(a.Complemento, N''))), 200)                                  AS COMPL,
               LEFT(LTRIM(RTRIM(ISNULL(a.Observacao, N''))), 2000)                                  AS OBS,
               LEFT(LTRIM(RTRIM(ISNULL(a.NumDoc, N''))), 40)                                        AS DOC,
               CASE WHEN a.SomenteIntegracao = N'True' THEN 'SO_CONTABIL' WHEN a.Integracao = N'True' THEN 'COMPLETA' ELSE 'NENHUMA' END AS INTEGRACAO,
               TRY_CONVERT(INT, a.DiaVencimento)                                                    AS DIA_ACCESS,
               CAST(NULL AS CHAR(1)) AS TIPO, CAST(0 AS DECIMAL(18,2)) AS VALOR, CAST(NULL AS TINYINT) AS DIA,
               CAST(NULL AS INT) AS ID_CENTRO, CAST(NULL AS INT) AS ID_EMPRESA, CAST(NULL AS INT) AS ID_PESSOA, CAST(NULL AS INT) AS ID_PLANO,
               CAST(NULL AS INT) AS ID_CONTA, CAST(NULL AS INT) AS ID_HIST, CAST(N'' AS NVARCHAR(80)) AS DESCRICAO, CAST(NULL AS DATE) AS INICIO,
               CAST('' AS VARCHAR(10)) AS STATUS, CAST(N'' AS NVARCHAR(400)) AS MOTIVO, CAST(N'' AS NVARCHAR(400)) AS AVISO,
               CAST(NULL AS INT) AS ID_OCORRENCIA, CAST(0 AS BIT) AS ALTERADA_NO_SISTEMA, CAST(0 AS BIT) AS ESTIMADO
        INTO #O
        FROM MIG.Access_Ocorrencias a;

        SET @EtapaAtual = 'De-paras';
        UPDATE o
           SET o.TIPO       = CASE WHEN o.DEB > 0 AND o.CRE = 0 THEN 'P' WHEN o.CRE > 0 AND o.DEB = 0 THEN 'R' END,
               o.VALOR      = CASE WHEN o.DEB > 0 THEN o.DEB ELSE o.CRE END,
               o.DIA        = CASE WHEN o.DIA_ACCESS BETWEEN 1 AND 31 THEN o.DIA_ACCESS WHEN o.DV IS NOT NULL THEN DAY(o.DV) ELSE 10 END,
               o.AVISO      = CASE WHEN o.DIA_ACCESS BETWEEN 1 AND 31 THEN N''
                                   ELSE N'Sem dia do vencimento no Access: usado o dia ' + CAST(CASE WHEN o.DV IS NOT NULL THEN DAY(o.DV) ELSE 10 END AS NVARCHAR(2)) + N'.' END,
               o.ID_CENTRO  = COALESCE(dp.ID_CENTRO_CUSTO, dc.ID_CENTRO_CUSTO),
               o.ID_PESSOA  = p.ID_PESSOA,
               o.ID_PLANO   = dp.ID_PLANO_CONTA,
               o.ID_CONTA   = CASE WHEN o.CONTA IN (1, 2, 3, 9) THEN NULL ELSE k.ID_CONTA END,
               o.ID_HIST    = h.ID_HISTORICO_PADRAO,
               o.INICIO     = CASE WHEN o.DM IS NULL THEN CAST('20000101' AS DATE) ELSE DATEFROMPARTS(YEAR(o.DM), MONTH(o.DM), 1) END
        FROM #O o
        LEFT JOIN MIG.DePara_Centro dc ON dc.CODIGO_VINCULADA = o.EV
        LEFT JOIN MIG.DePara_Plano dp  ON dp.PLANO3_ACCESS = o.P3
        LEFT JOIN CAD.Pessoa p         ON p.CODIGO_ACCESS = o.PAR AND o.PAR > 1
        LEFT JOIN BANCO.Conta k        ON k.CODIGO_ACCESS = o.CONTA
        OUTER APPLY (SELECT TOP (1) x.ID_HISTORICO_PADRAO
                     FROM MIG.Access_Historico ah
                     INNER JOIN FIN.Historico_Padrao x ON x.CODIGO_ACCESS = TRY_CONVERT(INT, ah.CodHistorico)
                                                       OR x.DESCRICAO = LEFT(LTRIM(RTRIM(ISNULL(ah.Descricao, N''))), 80)
                     WHERE TRY_CONVERT(INT, ah.CodHistorico) = o.HIST
                     ORDER BY CASE WHEN x.CODIGO_ACCESS = o.HIST THEN 0 ELSE 1 END) h;

        UPDATE o SET o.ID_EMPRESA = c.ID_EMPRESA FROM #O o INNER JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = o.ID_CENTRO;

        UPDATE o
           SET o.DESCRICAO = LEFT(COALESCE(NULLIF(o.COMPL, N''), NULLIF(hp.DESCRICAO, N''), v.DESCRICAO, N'Ocorrência ' + CAST(o.NUM AS NVARCHAR(10)))
                                  + ISNULL(N' - ' + NULLIF(p.NOME, N''), N''), 80)
        FROM #O o
        LEFT JOIN FIN.Historico_Padrao hp ON hp.ID_HISTORICO_PADRAO = o.ID_HIST
        LEFT JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = o.ID_PLANO
        LEFT JOIN CAD.Pessoa p ON p.ID_PESSOA = o.ID_PESSOA;

        SET @EtapaAtual = 'Situação';
        UPDATE o
           SET o.STATUS = 'NAO_MIGRA',
               o.MOTIVO = CASE WHEN o.NUM IS NULL THEN N'Número da ocorrência inválido.'
                               WHEN o.TIPO IS NULL THEN N'Sem valor (ou com débito e crédito ao mesmo tempo).'
                               WHEN o.ID_CENTRO IS NULL THEN N'Empresa vinculada do Access sem centro de custo no sistema.'
                               WHEN o.ID_PLANO IS NULL THEN N'Conta do plano do Access (Plano3) sem correspondente no sistema.'
                               ELSE N'Parceiro do Access não encontrado no sistema.' END
        FROM #O o
        WHERE o.NUM IS NULL OR o.TIPO IS NULL OR o.ID_CENTRO IS NULL OR o.ID_PLANO IS NULL OR o.ID_PESSOA IS NULL;

        UPDATE o
           SET o.STATUS = 'ENCERRADA',
               o.MOTIVO = LEFT(N'Migração: ' + STUFF(CASE WHEN p.ATIVO = 0 THEN N', parceiro desativado' ELSE N'' END
                                                    + CASE WHEN c.ATIVO = 0 THEN N', centro de custo desativado' ELSE N'' END
                                                    + CASE WHEN pc.ATIVO = 0 THEN N', conta do plano desativada' ELSE N'' END, 1, 2, N'') + N'.', 400)
        FROM #O o
        INNER JOIN CAD.Pessoa p ON p.ID_PESSOA = o.ID_PESSOA
        INNER JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = o.ID_CENTRO
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = o.ID_PLANO
        WHERE o.STATUS = '' AND (p.ATIVO = 0 OR c.ATIVO = 0 OR pc.ATIVO = 0);

        UPDATE #O SET STATUS = 'ATIVA' WHERE STATUS = '';

        -- Respostas da CMJ (P02c2)
        SET @EtapaAtual = 'Respostas da CMJ';
        IF OBJECT_ID(N'MIG.Ocorrencia_Resposta', N'U') IS NOT NULL
        BEGIN
            -- muda de centro: centro, empresa e a conta mais usada pelas ocorrências do centro novo
            UPDATE o
               SET o.ID_CENTRO  = c.ID_CENTRO_CUSTO,
                   o.ID_EMPRESA = c.ID_EMPRESA,
                   o.ID_CONTA   = (SELECT TOP (1) x.ID_CONTA FROM #O x
                                   WHERE x.ID_CENTRO = c.ID_CENTRO_CUSTO AND x.ID_CONTA IS NOT NULL AND x.STATUS = 'ATIVA'
                                   GROUP BY x.ID_CONTA ORDER BY COUNT(*) DESC, x.ID_CONTA),
                   o.AVISO      = LTRIM(o.AVISO + N' Conferência da CMJ: mudou para o centro ' + c.CODIGO + N'.')
            FROM #O o
            INNER JOIN MIG.Ocorrencia_Resposta r ON r.CODIGO_ACCESS = o.NUM
            INNER JOIN CAD.Centro_Custo c ON c.CODIGO = r.CENTRO_DESTINO
            WHERE r.CENTRO_DESTINO IS NOT NULL AND o.STATUS = 'ATIVA';

            UPDATE o
               SET o.STATUS = 'ENCERRADA',
                   o.MOTIVO = LEFT(N'Conferência da CMJ (06/12/2026): não continua.' + ISNULL(N' ' + NULLIF(r.OBSERVACAO, N''), N''), 400)
            FROM #O o
            INNER JOIN MIG.Ocorrencia_Resposta r ON r.CODIGO_ACCESS = o.NUM
            WHERE r.CONTINUA = 0 AND r.CENTRO_DESTINO IS NULL AND o.STATUS = 'ATIVA';

            UPDATE o SET o.ESTIMADO = 1
            FROM #O o INNER JOIN MIG.Ocorrencia_Resposta r ON r.CODIGO_ACCESS = o.NUM
            WHERE r.VALOR_ESTIMADO = 1;
        END;
        UPDATE #O SET ID_CONTA = NULL, AVISO = LTRIM(AVISO + N' Conta bancária do Access desativada: ficou sem conta prevista.')
        WHERE ID_CONTA IS NOT NULL AND NOT EXISTS (SELECT 1 FROM BANCO.Conta k WHERE k.ID_CONTA = #O.ID_CONTA AND k.ATIVO = 1);

        UPDATE o SET o.ID_OCORRENCIA = x.ID_OCORRENCIA,
                     o.ALTERADA_NO_SISTEMA = CASE WHEN x.DT_ALTERACAO IS NOT NULL OR x.QTD_GERADAS > 0 THEN 1 ELSE 0 END
        FROM #O o INNER JOIN FIN.Ocorrencia x ON x.CODIGO_ACCESS = o.NUM;

        -- Gravação (tudo-ou-nada)
        IF ISNULL(@Executar, 0) = 1
        BEGIN
            SET @EtapaAtual = 'Gravação';
            EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdSistema, @Origem = N'MIGRACAO';
            BEGIN TRANSACTION;

            INSERT INTO FIN.Ocorrencia (DESCRICAO, TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, ID_CONTA_PREVISTA,
                                        DOCUMENTO, HISTORICO, OBSERVACAO, INTEGRACAO, VALOR, VALOR_ESTIMADO, FREQUENCIA, DIA_VENCIMENTO, MESES_VENCIMENTO,
                                        AJUSTE_DIA_UTIL, COMPETENCIA_INICIO, ATUALIZA_VALOR, GERACAO_AUTOMATICA, SITUACAO, MOTIVO_SITUACAO,
                                        COMPETENCIA_ACCESS_ATE, ULTIMA_COMPETENCIA, CODIGO_ACCESS, USUARIO_CRIACAO)
            SELECT o.DESCRICAO, o.TIPO, o.ID_EMPRESA, o.ID_CENTRO, o.ID_PESSOA, o.ID_PLANO, o.ID_HIST, o.ID_CONTA,
                   o.DOC, o.COMPL, o.OBS, o.INTEGRACAO, o.VALOR, o.ESTIMADO, 'MENSAL', o.DIA, 0,
                   'PARAMETRO', o.INICIO, 1, 1, o.STATUS, CASE WHEN o.STATUS = 'ENCERRADA' THEN o.MOTIVO ELSE N'' END,
                   CASE WHEN @AccessAte >= o.INICIO THEN @AccessAte END, CASE WHEN @AccessAte >= o.INICIO THEN @AccessAte END, o.NUM, @Usuario
            FROM #O o
            WHERE o.STATUS IN ('ATIVA', 'ENCERRADA') AND o.ID_OCORRENCIA IS NULL;
            SET @QtdIncluidas = @@ROWCOUNT;

            UPDATE x
               SET x.DESCRICAO = o.DESCRICAO, x.TIPO = o.TIPO, x.ID_EMPRESA = o.ID_EMPRESA, x.ID_CENTRO_CUSTO = o.ID_CENTRO, x.ID_PESSOA = o.ID_PESSOA,
                   x.ID_PLANO_CONTA = o.ID_PLANO, x.ID_HISTORICO_PADRAO = o.ID_HIST, x.ID_CONTA_PREVISTA = o.ID_CONTA, x.DOCUMENTO = o.DOC,
                   x.HISTORICO = o.COMPL, x.OBSERVACAO = o.OBS, x.INTEGRACAO = o.INTEGRACAO, x.VALOR = o.VALOR, x.VALOR_ESTIMADO = o.ESTIMADO, x.DIA_VENCIMENTO = o.DIA,
                   x.COMPETENCIA_INICIO = o.INICIO, x.SITUACAO = o.STATUS, x.MOTIVO_SITUACAO = CASE WHEN o.STATUS = 'ENCERRADA' THEN o.MOTIVO ELSE N'' END,
                   x.COMPETENCIA_ACCESS_ATE = CASE WHEN @AccessAte >= o.INICIO THEN @AccessAte END,
                   x.ULTIMA_COMPETENCIA = CASE WHEN @AccessAte >= o.INICIO THEN @AccessAte END
            FROM FIN.Ocorrencia x
            INNER JOIN #O o ON o.ID_OCORRENCIA = x.ID_OCORRENCIA
            WHERE o.STATUS IN ('ATIVA', 'ENCERRADA') AND o.ALTERADA_NO_SISTEMA = 0;
            SET @QtdAtualizadas = @@ROWCOUNT;

            COMMIT TRANSACTION;

            UPDATE o SET o.ID_OCORRENCIA = x.ID_OCORRENCIA FROM #O o INNER JOIN FIN.Ocorrencia x ON x.CODIGO_ACCESS = o.NUM WHERE o.ID_OCORRENCIA IS NULL;
        END;

        SELECT o.NUM AS NUM_ACCESS, o.ID_OCORRENCIA, o.STATUS, o.MOTIVO, o.AVISO, o.TIPO, o.DESCRICAO, ISNULL(p.NOME, N'') AS PARCEIRO,
               o.VALOR, o.DIA, ISNULL(CONVERT(NVARCHAR(30), c.CODIGO) + N' - ' + c.DESCRICAO, N'') AS CENTRO_CUSTO,
               ISNULL(CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO, N'') AS PLANO_CONTA, ISNULL(k.DESCRICAO, N'') AS CONTA_PREVISTA,
               o.DOC AS DOCUMENTO, o.COMPL AS COMPLEMENTO, o.INICIO, @AccessAte AS ACCESS_ATE, o.ALTERADA_NO_SISTEMA, o.ESTIMADO AS VALOR_ESTIMADO,
               @QtdIncluidas AS QTD_INCLUIDAS, @QtdAtualizadas AS QTD_ATUALIZADAS
        FROM #O o
        LEFT JOIN CAD.Pessoa p ON p.ID_PESSOA = o.ID_PESSOA
        LEFT JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = o.ID_CENTRO
        LEFT JOIN CAD.vw_CAD_Plano_Conta v ON v.ID_PLANO_CONTA = o.ID_PLANO
        LEFT JOIN BANCO.Conta k ON k.ID_CONTA = o.ID_CONTA
        ORDER BY CASE o.STATUS WHEN 'NAO_MIGRA' THEN 0 WHEN 'ENCERRADA' THEN 1 ELSE 2 END, o.TIPO, o.DESCRICAO;

        DROP TABLE IF EXISTS #O;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #O;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

PRINT N'Pacote p02c2 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
