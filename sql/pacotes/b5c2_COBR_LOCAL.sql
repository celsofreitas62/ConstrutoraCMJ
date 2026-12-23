/*******************************************************************************
  Pacote      : B5c2 - tela Boletos: emitir com previa, cancelar e imprimir (COBR_Boleto_A_Emitir_Listar, COBR_Boleto_Emitir v1.2, COBR_Boleto_Cancelar v1.1, COBR_Boleto_Impressao_Listar v1.1) e aviso ao cancelar ou excluir lancamento com boleto do site (fn_COBR_Lancamento_Boletos_Site, FIN_Lancamento_Cancelar v1.4, SIS_Lixeira_Excluir v1.1, FIN_Ocorrencia_Lote_Desfazer v1.1); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b5c1 ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B5c2_Homologacao_Boleto_Emitir_Tela.sql, B5c1, B1b, B1c, B2c, B5a, 04b, 04f, 04g4, P02b e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Lancamento_Boletos_Site.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Lancamento_Boletos_Site]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Boletos feitos no site do Sicredi nas parcelas de um lançamento, com a frase
                do aviso ao cancelar ou excluir o lançamento inteiro (B5c2, regra 7 do
                desenho): só avisa, não bloqueia. Sempre uma linha; QTD = 0 e MENSAGEM vazia
                quando não há marca. Usada pelo cancelamento, pela lixeira e pelo desfazer
                do lote das ocorrências.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5c2).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Lancamento_Boletos_Site(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Lancamento_Boletos_Site] (@IdLancamento BIGINT)
RETURNS TABLE
AS
RETURN
(
    SELECT r.QTD,
           CAST(CASE WHEN r.QTD = 0 THEN N''
                     WHEN r.QTD = 1 THEN N'A parcela ' + CONVERT(NVARCHAR(5), r.NUMERO) + N' tem boleto feito no site do Sicredi, que continua valendo. Cancele também no site do banco.'
                     ELSE CONVERT(NVARCHAR(5), r.QTD) + N' parcelas têm boleto feito no site do Sicredi, e eles continuam valendo. Cancele também no site do banco.' END AS NVARCHAR(400)) AS MENSAGEM
    FROM (SELECT COUNT(*) AS QTD, MIN(p.NUMERO) AS NUMERO
          FROM FIN.Parcela p
          INNER JOIN COBR.Boleto_Site s ON s.ID_PARCELA = p.ID_PARCELA AND s.ATIVO = 1
          WHERE p.ID_LANCAMENTO = @IdLancamento) r
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_A_Emitir_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_A_Emitir_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas que a pessoa pode escolher para emitir boleto (B5c2, tela Boletos):
                em aberto, a vencer (o banco não registra vencimento passado), sem boleto e
                sem a marca do site (COBR.fn_COBR_Parcelas_Sem_Boleto), das empresas com a
                cobrança ligada. Quem decide se o boleto sai é a COBR_Boleto_Emitir.
                No máximo 500 linhas; TOTAL_LINHAS diz quantas são ao todo.
                Volta sempre pelo menos uma linha: EMPRESAS (JSON das empresas ligadas) vem
                em todas; sem parcela, ID_PARCELA vem vazio.
                Permissão: INCLUIR em COBR_BOLETO. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5c2).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_A_Emitir_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_A_Emitir_Listar]
    @IdUsuario  INT,
    @IdEmpresa  INT           = NULL,
    @De         DATE          = NULL,
    @Ate        DATE          = NULL,
    @Busca      NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_A_Emitir_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Hoje       DATE          = SYSDATETIME();
    DECLARE @Termo      NVARCHAR(100) = LTRIM(RTRIM(ISNULL(@Busca, N'')));
    DECLARE @Parte      NVARCHAR(320);
    DECLARE @Valor      DECIMAL(18,2);
    DECLARE @Total      INT;
    DECLARE @Empresas   NVARCHAR(MAX);

    DROP TABLE IF EXISTS #E;
    DROP TABLE IF EXISTS #A;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 0
            THROW 50001, N'Você não tem permissão para emitir boletos.', 1;
        IF @De > @Ate
            THROW 50001, N'A data inicial do período é depois da final.', 1;

        SET @EtapaAtual = 'Empresas';
        SELECT e.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA,
               CAST(MAX(CASE v.SITUACAO WHEN 'PRODUCAO' THEN 1 ELSE 0 END) AS BIT) AS PRODUCAO
        INTO #E
        FROM COBR.Convenio v
        INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL
        INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE v.SITUACAO <> 'DESLIGADO'
        GROUP BY e.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL);
        SET @Empresas = ISNULL((SELECT x.ID_EMPRESA AS id, x.EMPRESA AS nome, x.PRODUCAO AS producao FROM #E x ORDER BY x.EMPRESA FOR JSON PATH), N'[]');

        SET @EtapaAtual = 'Parcelas';
        SET @Parte = N'%' + REPLACE(REPLACE(REPLACE(@Termo, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%';
        SET @Valor = TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(@Termo, N'.', N''), N',', N'.'));
        SELECT s.ID_PARCELA, s.ID_LANCAMENTO, e.EMPRESA, e.PRODUCAO, s.NUMERO, s.QTD_PARCELAS, s.DT_VENCIMENTO, s.SALDO, s.HISTORICO, s.DOCUMENTO, ISNULL(pe.NOME, N'') AS CLIENTE
        INTO #A
        FROM #E e
        CROSS APPLY COBR.fn_COBR_Parcelas_Sem_Boleto(e.ID_EMPRESA) s
        LEFT JOIN CAD.Pessoa pe ON pe.ID_PESSOA = s.ID_PESSOA
        WHERE (@IdEmpresa IS NULL OR e.ID_EMPRESA = @IdEmpresa)
          AND s.DT_VENCIMENTO >= @Hoje
          AND (@De  IS NULL OR s.DT_VENCIMENTO >= @De)
          AND (@Ate IS NULL OR s.DT_VENCIMENTO <= @Ate)
          AND (   @Termo = N''
               OR pe.NOME     COLLATE Latin1_General_CI_AI LIKE @Parte
               OR s.HISTORICO COLLATE Latin1_General_CI_AI LIKE @Parte
               OR s.DOCUMENTO COLLATE Latin1_General_CI_AI LIKE @Parte
               OR s.SALDO = @Valor
               OR s.ID_LANCAMENTO = TRY_CONVERT(BIGINT, @Termo))
        OPTION (RECOMPILE);
        SET @Total = @@ROWCOUNT;

        SET @EtapaAtual = 'Resultado';
        SELECT a.ID_PARCELA, a.ID_LANCAMENTO, a.EMPRESA, a.PRODUCAO, a.NUMERO, a.QTD_PARCELAS, a.DT_VENCIMENTO, a.SALDO, a.HISTORICO, a.DOCUMENTO, a.CLIENTE,
               @Total AS TOTAL_LINHAS, @Empresas AS EMPRESAS
        FROM (SELECT 1 AS X) u
        LEFT JOIN (SELECT TOP (500) x.* FROM #A x ORDER BY x.DT_VENCIMENTO, x.CLIENTE, x.ID_PARCELA) a ON 1 = 1
        ORDER BY a.DT_VENCIMENTO, a.CLIENTE, a.ID_PARCELA;

        DROP TABLE IF EXISTS #E;
        DROP TABLE IF EXISTS #A;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #E;
            DROP TABLE IF EXISTS #A;
        END;
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar as parcelas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Emitir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Emitir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Emite boletos Sicredi de uma ou várias parcelas a receber (B1b, desenho
                aprovado pelo Celso em 22/12/2026). @Parcelas: JSON com os números das
                parcelas, ex.: [101,102].
                @SomenteConferir = 1 (padrão): só a prévia, nada é gravado.
                Na gravação saem todas as que estão em ordem, de uma vez (tudo ou
                nada); as outras ficam de fora com o motivo.
                Valor = saldo em aberto da parcela. O convênio é o da empresa do
                lançamento (o da conta prevista da parcela tem preferência).
                RECUSA: conta a pagar, cancelada, na lixeira, previsão, só contábil, sem
                saldo, vencida, sem cliente, boleto ativo na parcela, empresa sem
                convênio ligado ou sem CNPJ e endereço, cadastro do cliente irregular
                (P10; CPF/CNPJ, CEP, endereço, cidade e UF são sempre exigidos, porque o
                Sicredi recusa sem eles).
                AVISO (sai só com o código em @AvisosConfirmados): REAJUSTE_PENDENTE =
                falta aplicar o índice que vale para o mês do vencimento (com boleto
                ativo a parcela fica fora do reajuste).
                Permissão: INCLUIR em COBR_BOLETO.
                Devolve uma linha por parcela, com SUCESSO_GERAL e MENSAGEM_GERAL.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
    v1.1 (23/12/2026) - B5a: RECUSA BOLETO_NO_SITE (parcela com a marca "Boleto feito no
                        site do Sicredi"), para o cliente não receber dois boletos.
    v1.2 (23/12/2026) - B5c2: @QtdPrevia e @TotalPrevia (o que a pessoa viu na prévia): se
                        mudou, recusa tudo. NULL não compara; a API sempre manda.

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Emitir @IdUsuario = 2, @Parcelas = N'[1]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Emitir]
    @IdUsuario         INT,
    @Parcelas          NVARCHAR(MAX),
    @AvisosConfirmados NVARCHAR(1000) = NULL,
    @SomenteConferir   BIT            = 1,
    @QtdPrevia         INT            = NULL,
    @TotalPrevia       DECIMAL(18,2)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Emitir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Sucesso    BIT           = 0;
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Ano        SMALLINT      = YEAR(SYSDATETIME());
    DECLARE @MesesApos  INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 1);
    DECLARE @Multa      DECIMAL(9,4)  = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0);
    DECLARE @Juros      DECIMAL(9,4)  = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0);
    DECLARE @Qtd        INT;

    CREATE TABLE #B (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, ID_LANCAMENTO BIGINT NULL, ID_EMPRESA INT NULL, ID_PESSOA INT NULL, ID_CONVENIO INT NULL,
                     PARCELA SMALLINT NULL, QTD_PARCELAS SMALLINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL, DOCUMENTO NVARCHAR(40) NULL,
                     REFERENTE NVARCHAR(200) NULL, CLIENTE NVARCHAR(150) NULL, SITUACAO VARCHAR(8) NOT NULL DEFAULT ('OK'), CODIGO VARCHAR(40) NOT NULL DEFAULT (''),
                     MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), NOSSO_NUMERO CHAR(9) NULL, ID_BOLETO BIGINT NULL);
    CREATE TABLE #N (ID_CONVENIO INT NOT NULL PRIMARY KEY, BYTE_GERACAO TINYINT NOT NULL, QTD INT NOT NULL, ANTERIOR INT NOT NULL DEFAULT (0));

    BEGIN TRY
        SET @SomenteConferir   = ISNULL(@SomenteConferir, 1);
        SET @AvisosConfirmados = UPPER(ISNULL(@AvisosConfirmados, N''));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 0
            SET @Msg = N'Você não tem permissão para emitir boletos.';
        IF @Msg = N'' AND ISJSON(ISNULL(@Parcelas, N'')) = 0
            SET @Msg = N'Escolha pelo menos uma parcela.';

        IF @Msg = N''
        BEGIN
            INSERT INTO #B (ID_PARCELA)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Parcelas) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
            IF @@ROWCOUNT = 0
                SET @Msg = N'Escolha pelo menos uma parcela.';
        END;

        IF @Msg = N''
        BEGIN
            BEGIN TRANSACTION;   -- trava as parcelas: dois cliques não geram dois boletos

            SET @EtapaAtual = 'Montar os boletos';
            UPDATE b
               SET b.ID_LANCAMENTO = l.ID_LANCAMENTO, b.ID_EMPRESA = l.ID_EMPRESA, b.ID_PESSOA = l.ID_PESSOA, b.PARCELA = p.NUMERO, b.QTD_PARCELAS = p.QTD_PARCELAS,
                   b.DT_VENCIMENTO = p.DT_VENCIMENTO, b.VALOR = p.SALDO, b.DOCUMENTO = l.DOCUMENTO, b.CLIENTE = pe.NOME, b.ID_CONVENIO = v.ID_CONVENIO,
                   b.REFERENTE = LEFT(COALESCE(NULLIF(l.HISTORICO, N''), pc.DESCRICAO, N'') + CASE WHEN ISNULL(cc.DESCRICAO, N'') <> N'' THEN N' - ' + cc.DESCRICAO ELSE N'' END, 200),
                   b.SITUACAO = CASE WHEN r.CODIGO <> '' THEN 'RECUSA' ELSE 'OK' END, b.CODIGO = r.CODIGO, b.MENSAGEM = r.MENSAGEM
            FROM #B b
            INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = b.ID_PARCELA
            INNER JOIN FIN.Lancamento l     ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            INNER JOIN CAD.Empresa e        ON e.ID_EMPRESA = l.ID_EMPRESA
            LEFT  JOIN CAD.Pessoa pe        ON pe.ID_PESSOA = l.ID_PESSOA
            LEFT  JOIN CAD.Plano_Conta pc   ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
            LEFT  JOIN CAD.Centro_Custo cc  ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            OUTER APPLY (SELECT TOP (1) x.ID_CONVENIO
                         FROM COBR.Convenio x INNER JOIN BANCO.Conta c ON c.ID_CONTA = x.ID_CONTA
                         WHERE c.ID_EMPRESA = l.ID_EMPRESA AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND x.SITUACAO <> 'DESLIGADO'
                         ORDER BY CASE WHEN x.ID_CONTA = p.ID_CONTA_PREVISTA THEN 0 ELSE 1 END, x.ID_CONVENIO) v
            OUTER APPLY (SELECT TOP (1) a.NOSSO_NUMERO_TEXTO FROM COBR.Boleto a WHERE a.ID_PARCELA = p.ID_PARCELA AND a.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY a.ID_BOLETO DESC) ja
            LEFT JOIN COBR.Boleto_Site st ON st.ID_PARCELA = p.ID_PARCELA AND st.ATIVO = 1
            OUTER APPLY CAD.fn_CAD_Pessoa_Pendencia_Cobranca(l.ID_PESSOA) ap
            OUTER APPLY CAD.fn_CAD_Documento_Checar(pe.CPF_CNPJ) dp
            OUTER APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) de
            CROSS APPLY (SELECT CAST(CASE WHEN l.TIPO <> 'R' THEN 'A_PAGAR'
                                          WHEN l.SITUACAO = 'CANCELADO' OR p.SITUACAO = 'CANCELADA' OR l.DT_EXCLUSAO IS NOT NULL THEN 'CANCELADA'
                                          WHEN l.PREVISAO = 1 THEN 'PREVISAO'
                                          WHEN l.INTEGRACAO = 'SO_CONTABIL' THEN 'SO_CONTABIL'
                                          WHEN ja.NOSSO_NUMERO_TEXTO IS NOT NULL THEN 'JA_TEM_BOLETO'
                                          WHEN st.ID_BOLETO_SITE IS NOT NULL THEN 'BOLETO_NO_SITE'
                                          WHEN p.SALDO <= 0 THEN 'SEM_SALDO'
                                          WHEN p.SALDO > 99999999.99 THEN 'VALOR_ALTO'
                                          WHEN p.DT_VENCIMENTO < @Hoje THEN 'VENCIDA'
                                          WHEN v.ID_CONVENIO IS NULL THEN 'SEM_CONVENIO'
                                          WHEN de.VALIDO = 0 OR LEN(e.CNPJ) <> 14 OR e.LOGRADOURO = N'' OR e.CIDADE = N'' OR LEN(e.UF) <> 2 THEN 'EMPRESA_INCOMPLETA'
                                          WHEN l.ID_PESSOA IS NULL THEN 'SEM_CLIENTE'
                                          WHEN ap.APTO = 0 THEN 'CADASTRO_IRREGULAR'
                                          WHEN dp.VALIDO = 0 OR LEN(pe.CEP) <> 8 OR pe.LOGRADOURO = N'' OR pe.CIDADE = N'' OR LEN(pe.UF) <> 2 THEN 'CADASTRO_MINIMO'
                                          ELSE '' END AS VARCHAR(40)) AS CODIGO) k
            CROSS APPLY (SELECT k.CODIGO, CAST(CASE k.CODIGO
                                    WHEN 'A_PAGAR'            THEN N'Boleto é só para contas a receber.'
                                    WHEN 'CANCELADA'          THEN N'A parcela ou o lançamento está cancelado ou na lixeira.'
                                    WHEN 'PREVISAO'           THEN N'O lançamento é uma previsão: tire a marca de previsão antes.'
                                    WHEN 'SO_CONTABIL'        THEN N'Lançamento só contábil não gera boleto.'
                                    WHEN 'JA_TEM_BOLETO'      THEN N'A parcela já tem o boleto ' + ja.NOSSO_NUMERO_TEXTO + N'.'
                                    WHEN 'BOLETO_NO_SITE'     THEN N'A parcela já tem boleto feito no site do Sicredi' + CASE WHEN st.NOSSO_NUMERO <> '' THEN N' (' + st.NOSSO_NUMERO + N')' ELSE N'' END
                                                                   + N'. Para emitir pelo SisCMJ, cancele o do site e tire a marca na ficha do lançamento (Boleto do site).'
                                    WHEN 'SEM_SALDO'          THEN N'A parcela não tem saldo em aberto.'
                                    WHEN 'VALOR_ALTO'         THEN N'O valor passa do limite do boleto (R$ 99.999.999,99).'
                                    WHEN 'VENCIDA'            THEN N'A parcela já venceu: o banco não registra boleto com vencimento passado.'
                                    WHEN 'SEM_CONVENIO'       THEN N'A empresa não tem convênio de cobrança ligado (Cobrança › Convênios de cobrança).'
                                    WHEN 'EMPRESA_INCOMPLETA' THEN N'Preencha CNPJ, endereço, cidade e UF da empresa (Cadastros › Empresas).'
                                    WHEN 'SEM_CLIENTE'        THEN N'O lançamento está sem o cliente.'
                                    WHEN 'CADASTRO_IRREGULAR' THEN N'Cadastro do cliente irregular para boleto: ' + ISNULL(ap.PENDENCIA, N'') + N'.'
                                    WHEN 'CADASTRO_MINIMO'    THEN N'O Sicredi exige CPF/CNPJ válido, CEP, endereço, cidade e UF do cliente.'
                                    ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM) r;

            UPDATE #B SET SITUACAO = 'RECUSA', CODIGO = 'NAO_ENCONTRADA', MENSAGEM = N'Parcela não encontrada.' WHERE ID_LANCAMENTO IS NULL;

            -- reajuste que vale para o mês do vencimento ainda não aplicado (com boleto ativo a parcela fica fora do reajuste)
            UPDATE b
               SET b.SITUACAO = CASE WHEN EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = N'REAJUSTE_PENDENTE') THEN 'OK' ELSE 'AVISO' END,
                   b.CODIGO = 'REAJUSTE_PENDENTE',
                   b.MENSAGEM = N'Falta aplicar o ' + ix.CODIGO + N' de ' + RIGHT(CONVERT(NVARCHAR(10), m.MES, 103), 7)
                              + N', que vale para este vencimento. Com o boleto emitido, a parcela fica fora do reajuste.'
            FROM #B b
            INNER JOIN FIN.Parcela_Reajuste pr ON pr.ID_PARCELA = b.ID_PARCELA AND pr.SOFRE_REAJUSTE = 1
            INNER JOIN CAD.Indice ix           ON ix.ID_INDICE = pr.ID_INDICE
            CROSS APPLY (SELECT DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(b.DT_VENCIMENTO), MONTH(b.DT_VENCIMENTO), 1)) AS MES) m
            WHERE b.SITUACAO = 'OK'
              AND ISNULL(pr.ULTIMO_MES_INDICE, '19000101') < m.MES
              AND ISNULL(pr.MES_BASE, '19000101') < m.MES
              AND NOT EXISTS (SELECT 1 FROM FIN.Reajuste rj WHERE rj.ID_INDICE = pr.ID_INDICE AND rj.SITUACAO = 'APLICADO' AND rj.MES_INDICE >= m.MES
                                AND (rj.ID_EMPRESA IS NULL OR rj.ID_EMPRESA = b.ID_EMPRESA));

            SET @Qtd = (SELECT COUNT(*) FROM #B WHERE SITUACAO = 'OK');

            IF @SomenteConferir = 0
               AND (@QtdPrevia <> @Qtd OR @TotalPrevia <> (SELECT ISNULL(SUM(b.VALOR), 0) FROM #B b WHERE b.SITUACAO = 'OK'))
                SET @Msg = N'As parcelas mudaram depois da conferência. Nada foi emitido: confira de novo.';

            IF @SomenteConferir = 0 AND @Qtd > 0 AND @Msg = N''
            BEGIN
                SET @EtapaAtual = 'Nosso número';
                INSERT INTO #N (ID_CONVENIO, BYTE_GERACAO, QTD)
                SELECT v.ID_CONVENIO, CASE v.CANAL WHEN 'API' THEN v.BYTE_API ELSE v.BYTE_CNAB END, COUNT(*)
                FROM #B b INNER JOIN COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) ON v.ID_CONVENIO = b.ID_CONVENIO
                WHERE b.SITUACAO = 'OK'
                GROUP BY v.ID_CONVENIO, v.CANAL, v.BYTE_API, v.BYTE_CNAB;

                -- o convênio está travado: ninguém mais numera nele até o fim desta gravação
                INSERT INTO COBR.Nosso_Numero (ID_CONVENIO, ANO, BYTE_GERACAO, ULTIMO_NUMERO, USUARIO_CRIACAO)
                SELECT n.ID_CONVENIO, @Ano, n.BYTE_GERACAO, 0, @Usuario
                FROM #N n
                WHERE NOT EXISTS (SELECT 1 FROM COBR.Nosso_Numero x WITH (UPDLOCK, HOLDLOCK) WHERE x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO);

                UPDATE n SET n.ANTERIOR = x.ULTIMO_NUMERO
                FROM #N n INNER JOIN COBR.Nosso_Numero x WITH (UPDLOCK, HOLDLOCK) ON x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO;

                IF EXISTS (SELECT 1 FROM #N WHERE ANTERIOR + QTD > 99999)
                    SET @Msg = N'O nosso número deste ano acabou neste byte: troque o byte de geração no convênio.';
                ELSE
                BEGIN
                    UPDATE x SET x.ULTIMO_NUMERO = n.ANTERIOR + n.QTD, x.DT_ALTERACAO = SYSDATETIME(), x.USUARIO_ALTERACAO = @Usuario
                    FROM COBR.Nosso_Numero x INNER JOIN #N n ON x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO;

                    UPDATE b SET b.NOSSO_NUMERO = COBR.fn_COBR_Nosso_Numero(v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, @Ano, n.BYTE_GERACAO, n.ANTERIOR + o.SEQ)
                    FROM #B b
                    INNER JOIN (SELECT y.ID_PARCELA, ROW_NUMBER() OVER (PARTITION BY y.ID_CONVENIO ORDER BY y.DT_VENCIMENTO, y.ID_PARCELA) AS SEQ FROM #B y WHERE y.SITUACAO = 'OK') o ON o.ID_PARCELA = b.ID_PARCELA
                    INNER JOIN #N n            ON n.ID_CONVENIO = b.ID_CONVENIO
                    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO;

                    SET @EtapaAtual = 'Gravação';
                    INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, NOSSO_NUMERO, DOCUMENTO, PARCELA, QTD_PARCELAS, REFERENTE,
                                             DT_EMISSAO, DT_VENCIMENTO, VALOR, MULTA_PERC, JUROS_MES_PERC, ESPECIE, ACEITE, HIBRIDO, INSTRUCAO, COOPERATIVA, POSTO, BENEFICIARIO,
                                             BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_BAIRRO,
                                             PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL, USUARIO_CRIACAO)
                    SELECT b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, v.CANAL, CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END, b.NOSSO_NUMERO,
                           ISNULL(b.DOCUMENTO, N''), b.PARCELA, b.QTD_PARCELAS, ISNULL(b.REFERENTE, N''), @Hoje, b.DT_VENCIMENTO, b.VALOR,
                           ISNULL(v.MULTA_PERC, @Multa), ISNULL(v.JUROS_MES_PERC, @Juros), v.ESPECIE, v.ACEITE, v.HIBRIDO, v.INSTRUCAO, v.COOPERATIVA, v.POSTO, v.BENEFICIARIO,
                           e.RAZAO_SOCIAL, e.CNPJ,
                           LEFT(e.LOGRADOURO + CASE WHEN e.NUMERO <> N'' THEN N', ' + e.NUMERO ELSE N'' END + CASE WHEN e.COMPLEMENTO <> N'' THEN N', ' + e.COMPLEMENTO ELSE N'' END
                                + CASE WHEN e.BAIRRO <> N'' THEN N' - ' + e.BAIRRO ELSE N'' END + N' - ' + e.CIDADE + N'/' + e.UF, 400),
                           pe.NOME, pe.CPF_CNPJ,
                           LEFT(pe.LOGRADOURO + CASE WHEN pe.NUMERO <> N'' THEN N', ' + pe.NUMERO ELSE N'' END + CASE WHEN pe.COMPLEMENTO <> N'' THEN N', ' + pe.COMPLEMENTO ELSE N'' END, 250),
                           pe.BAIRRO, pe.CEP, pe.CIDADE, pe.UF, c.CODIGO_BARRAS, c.LINHA_DIGITAVEL, @Usuario
                    FROM #B b
                    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
                    INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = b.ID_EMPRESA
                    INNER JOIN CAD.Pessoa pe   ON pe.ID_PESSOA = b.ID_PESSOA
                    CROSS APPLY COBR.fn_COBR_Boleto_Codigo(b.NOSSO_NUMERO, v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, b.VALOR, b.DT_VENCIMENTO) c
                    WHERE b.SITUACAO = 'OK'
                    ORDER BY b.ID_CONVENIO, b.NOSSO_NUMERO;

                    IF @@ROWCOUNT <> @Qtd
                        THROW 50001, N'Quantidade de boletos gravados diferente da conferida.', 1;

                    UPDATE b SET b.ID_BOLETO = x.ID_BOLETO, b.SITUACAO = 'EMITIDO'
                    FROM #B b INNER JOIN COBR.Boleto x ON x.ID_CONVENIO = b.ID_CONVENIO AND x.NOSSO_NUMERO = b.NOSSO_NUMERO;

                    INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
                    SELECT N'COBR.Boleto', b.ID_BOLETO, b.CODIGO, 'AVISO', b.MENSAGEM, N'', b.ID_PARCELA, @IdUsuario, @Usuario
                    FROM #B b WHERE b.SITUACAO = 'EMITIDO' AND b.CODIGO <> '';
                END;
            END;
            COMMIT TRANSACTION;

            IF @Msg = N''
                SELECT @Sucesso = CASE WHEN @Qtd > 0 THEN 1 ELSE 0 END,
                       @Msg = CASE WHEN @Qtd = 0 THEN N'Nenhum boleto pode ser emitido: veja o motivo de cada parcela.'
                                   WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @Qtd) + N' boleto(s) prontos para emitir.'
                                   ELSE CONVERT(NVARCHAR(10), @Qtd) + N' boleto(s) emitido(s).' END
                            + CASE WHEN @Qtd > 0 AND EXISTS (SELECT 1 FROM #B WHERE SITUACAO IN ('RECUSA', 'AVISO'))
                                   THEN N' ' + CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM #B WHERE SITUACAO IN ('RECUSA', 'AVISO'))) + N' de fora: veja o motivo.' ELSE N'' END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Msg = N'Não foi possível emitir os boletos. Nada foi gravado; o erro foi registrado para análise.';
        SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, CAST(NULL AS BIGINT) AS ID_BOLETO, CAST('ERRO' AS VARCHAR(8)) AS SITUACAO, CAST('' AS VARCHAR(40)) AS CODIGO, CAST(N'' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(N'' AS NVARCHAR(150)) AS CLIENTE, CAST(NULL AS SMALLINT) AS PARCELA, CAST(NULL AS SMALLINT) AS QTD_PARCELAS, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS VALOR,
               CAST('' AS VARCHAR(11)) AS NOSSO_NUMERO, CAST('' AS VARCHAR(47)) AS LINHA_DIGITAVEL, @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL;
        RETURN;
    END CATCH;

    IF NOT EXISTS (SELECT 1 FROM #B) INSERT INTO #B (ID_PARCELA, SITUACAO) VALUES (0, 'RECUSA');
    SELECT NULLIF(b.ID_PARCELA, 0) AS ID_PARCELA, b.ID_BOLETO, b.SITUACAO, b.CODIGO, b.MENSAGEM, ISNULL(b.CLIENTE, N'') AS CLIENTE, b.PARCELA, b.QTD_PARCELAS, b.DT_VENCIMENTO, b.VALOR,
           ISNULL(x.NOSSO_NUMERO_TEXTO, '') AS NOSSO_NUMERO, CAST(ISNULL(x.LINHA_DIGITAVEL, '') AS VARCHAR(47)) AS LINHA_DIGITAVEL, @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL
    FROM #B b LEFT JOIN COBR.Boleto x ON x.ID_BOLETO = b.ID_BOLETO
    ORDER BY CASE b.SITUACAO WHEN 'RECUSA' THEN 0 WHEN 'AVISO' THEN 1 ELSE 2 END, b.CLIENTE, b.DT_VENCIMENTO, b.ID_PARCELA;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Cancelar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Cancelar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Cancela o boleto que ainda não foi ao banco (ou de homologação) ou pede
                a baixa do que já foi (B1b). O pedido de baixa entra na próxima remessa
                (B3) ou vai pela API (B7); a parcela só destrava quando o banco confirma.
                Motivo obrigatório. Permissão: CANCELAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, SITUACAO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
    v1.1 (23/12/2026) - B5c2: recusa o boleto que o banco já informou como pago e que
                        ainda não foi baixado (não há o que cancelar no banco).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Cancelar]
    @IdUsuario  INT,
    @IdBoleto   BIGINT,
    @Motivo     NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Cancelar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Situacao   VARCHAR(12);
    DECLARE @Nova       VARCHAR(12)   = '';
    DECLARE @Homologa   BIT;

    BEGIN TRY
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        BEGIN TRANSACTION;

        SELECT @Situacao = b.SITUACAO, @Homologa = b.HOMOLOGACAO FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_BOLETO = @IdBoleto;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'CANCELAR') = 0
            SET @Recusa = N'Você não tem permissão para cancelar boletos.';
        IF @Recusa = N'' AND @Situacao IS NULL
            SET @Recusa = N'Boleto não encontrado.';
        IF @Recusa = N'' AND @Situacao = 'BAIXA_PEDIDA'
            SET @Recusa = N'A baixa deste boleto já foi pedida: falta o banco confirmar.';
        IF @Recusa = N'' AND @Situacao NOT IN ('EMITIDO', 'ENVIADO', 'REGISTRADO')
            SET @Recusa = N'Este boleto já está encerrado.';
        IF @Recusa = N''
            SELECT @Recusa = N'Este boleto já foi pago e não pode ser cancelado. ' + LEFT(pg.TEXTO, 300) FROM COBR.fn_COBR_Boleto_Pago_Pendente(@IdBoleto) pg;
        IF @Recusa = N'' AND LEN(@Motivo) < 5
            SET @Recusa = N'Informe o motivo (pelo menos 5 letras).';

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
            SET @Nova = CASE WHEN @Situacao = 'EMITIDO' OR @Homologa = 1 THEN 'CANCELADO' ELSE 'BAIXA_PEDIDA' END;
            UPDATE b SET b.SITUACAO = @Nova, b.MOTIVO_SITUACAO = @Motivo, b.DT_ALTERACAO = SYSDATETIME(), b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b WHERE b.ID_BOLETO = @IdBoleto;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa <> N'' THEN @Recusa WHEN @Nova = 'CANCELADO' THEN N'Boleto cancelado.'
                         ELSE N'Pedido de baixa registrado: vai ao banco na próxima remessa.' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdBoleto AS ID, CAST(ISNULL(NULLIF(@Nova, ''), ISNULL(@Situacao, '')) AS VARCHAR(12)) AS SITUACAO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível cancelar o boleto. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdBoleto AS ID, CAST(ISNULL(@Situacao, '') AS VARCHAR(12)) AS SITUACAO;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Impressao_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Impressao_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Primeiro passo do PDF dos boletos (B2c): diz quais podem sair e devolve os dados
                do desenho. Nada é gravado. @Boletos: JSON com os números, ex.: [1,2]; a ordem da
                lista é a das páginas; repetido conta uma vez.
                @Acao: IMPRIMIR, EXPORTAR (baixar o PDF) ou ENVIAR (e-mail ao cliente).
                @Conferencia = 1: aceita também o que o banco ainda não confirmou e o de
                homologação, que saem com tarja. Regra: fn_COBR_Boleto_Impressao.
                Permissão: VER e a ação em COBR_BOLETO. Limite por PDF: COBR_BOLETO_PDF_MAX.
                Devolve uma linha por boleto, com SUCESSO_GERAL e MENSAGEM_GERAL; CODIGO vazio =
                sai; AVISO = sai, mas convém olhar (vencido, híbrido sem o código PIX);
                VIA_CONFERENCIA = a página leva tarja. Pedido recusado: uma linha só.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
    v1.1 (23/12/2026) - B5c2: AVISO também no boleto que o banco já informou como pago e
                        que ainda não foi baixado.

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = 2, @Boletos = N'[1]', @Conferencia = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Impressao_Listar]
    @IdUsuario    INT,
    @Boletos      NVARCHAR(MAX),
    @Acao         VARCHAR(20) = 'IMPRIMIR',
    @Conferencia  BIT         = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Impressao_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Max        INT;
    DECLARE @Qtd        INT           = 0;
    DECLARE @Pode       INT           = 0;

    DROP TABLE IF EXISTS #I;
    CREATE TABLE #I (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, ORDEM INT NOT NULL, CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''));

    BEGIN TRY
        SET @Acao        = UPPER(LTRIM(RTRIM(ISNULL(@Acao, ''))));
        SET @Conferencia = ISNULL(@Conferencia, 0);
        SET @Max         = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_BOLETO_PDF_MAX'), 100);

        IF @Acao NOT IN ('IMPRIMIR', 'EXPORTAR', 'ENVIAR')
            SET @Msg = N'Saída inválida.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver os boletos.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', @Acao) = 0
            SET @Msg = CASE @Acao WHEN 'IMPRIMIR' THEN N'Você não tem permissão para imprimir boletos.'
                                  WHEN 'EXPORTAR' THEN N'Você não tem permissão para baixar boletos em PDF.'
                                  ELSE N'Você não tem permissão para enviar boletos por e-mail.' END;

        IF @Msg = N'' AND ISJSON(ISNULL(@Boletos, N'')) = 1
        BEGIN
            INSERT INTO #I (ID_BOLETO, ORDEM)
            SELECT TRY_CONVERT(BIGINT, j.[value]), MIN(TRY_CONVERT(INT, j.[key]))
            FROM OPENJSON(@Boletos) j
            WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL AND TRY_CONVERT(INT, j.[key]) IS NOT NULL
            GROUP BY TRY_CONVERT(BIGINT, j.[value]);
            SET @Qtd = @@ROWCOUNT;
        END;
        IF @Msg = N'' AND @Qtd = 0
            SET @Msg = N'Escolha pelo menos um boleto.';
        IF @Msg = N'' AND @Max > 0 AND @Qtd > @Max
            SET @Msg = N'No máximo ' + CONVERT(NVARCHAR(10), @Max) + N' boletos por PDF (você escolheu ' + CONVERT(NVARCHAR(10), @Qtd) + N').';

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Regras';
            UPDATE i SET i.CODIGO = r.CODIGO, i.MENSAGEM = r.MENSAGEM
            FROM #I i
            LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO
            CROSS APPLY COBR.fn_COBR_Boleto_Impressao(b.SITUACAO, b.HOMOLOGACAO, @Conferencia, @Acao) r;
            SELECT @Pode = COUNT(*) FROM #I WHERE CODIGO = '';
        END;

        SET @EtapaAtual = 'Resultado';
        SELECT CAST(CASE WHEN @Msg = N'' AND @Pode > 0 THEN 1 ELSE 0 END AS BIT) AS SUCESSO_GERAL,
               CAST(CASE WHEN @Msg <> N'' THEN @Msg
                         WHEN @Pode = 0 AND @Qtd = 1 THEN i.MENSAGEM
                         WHEN @Pode = 0 THEN N'Nenhum dos boletos escolhidos pode sair: veja o motivo de cada um.'
                         ELSE CONVERT(NVARCHAR(10), @Pode) + CASE WHEN @Pode = 1 THEN N' boleto pronto.' ELSE N' boletos prontos.' END
                              + CASE WHEN @Qtd > @Pode THEN N' ' + CONVERT(NVARCHAR(10), @Qtd - @Pode) + N' de fora: veja o motivo.' ELSE N'' END
                    END AS NVARCHAR(400)) AS MENSAGEM_GERAL,
               i.ID_BOLETO, i.CODIGO, i.MENSAGEM,
               CAST(CASE WHEN i.CODIGO <> '' THEN N''
                         WHEN pg.TEXTO IS NOT NULL THEN LEFT(N'Já foi pago: não mande ao cliente. ' + pg.TEXTO, 400)
                         ELSE CASE WHEN b.DT_VENCIMENTO < @Hoje THEN N'Vencido em ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + N'. ' ELSE N'' END
                              + CASE WHEN b.REGISTRADO = 1 AND b.HOMOLOGACAO = 0 AND b.HIBRIDO = 1 AND b.PIX_COPIA_COLA = N'' THEN N'Sai sem o QR Code PIX: o banco não devolveu o código.' ELSE N'' END
                    END AS NVARCHAR(400)) AS AVISO,
               CAST(CASE WHEN b.HOMOLOGACAO = 1 OR b.REGISTRADO = 0 THEN 1 ELSE 0 END AS BIT) AS VIA_CONFERENCIA,
               b.ID_EMPRESA, b.ID_PESSOA, b.HOMOLOGACAO, b.SITUACAO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS,
               b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR, b.MULTA_PERC, b.JUROS_MES_PERC, b.MULTA_VALOR, b.JUROS_DIA_VALOR, b.ESPECIE,
               b.ACEITE, b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME, b.BENEFICIARIO_CNPJ,
               b.BENEFICIARIO_ENDERECO, b.PAGADOR_NOME, b.PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO, b.PAGADOR_CEP, b.PAGADOR_CIDADE,
               b.PAGADOR_UF, b.CODIGO_BARRAS, b.LINHA_DIGITAVEL, b.PIX_COPIA_COLA, b.REGISTRADO, b.AVISO_GOLPE
        FROM (SELECT 1 AS X) u
        LEFT JOIN #I i ON @Msg = N''
        LEFT JOIN COBR.vw_COBR_Boleto_Documento b ON b.ID_BOLETO = i.ID_BOLETO
        OUTER APPLY COBR.fn_COBR_Boleto_Pago_Pendente(i.ID_BOLETO) pg
        ORDER BY i.ORDEM, i.ID_BOLETO;
        DROP TABLE IF EXISTS #I;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #I;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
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
    v1.3 (22/12/2026) - B1c (P16): recusa com boleto ativo.
    v1.4 (23/12/2026) - B5c2 (regra 7, decisão do Celso): cancela normalmente, mas a
                        MENSAGEM avisa quando há boleto feito no site do Sicredi, e
                        o aviso fica registrado (BOLETO_SITE_CANCELADO).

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
    DECLARE @AvisoSite  NVARCHAR(400) = N'';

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
        IF @Recusa = N''
            SELECT TOP 1 @Recusa = b.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos(@IdLancamento) b ORDER BY b.ID_BOLETO;   -- P16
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

        IF @Linhas = 1
            SELECT @AvisoSite = s.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos_Site(@IdLancamento) s;
        IF @AvisoSite <> N''
            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            VALUES (N'FIN.Lancamento', @IdLancamento, 'BOLETO_SITE_CANCELADO', 'AVISO', @AvisoSite, @Motivo, @IdUsuario, ISNULL(@Usuario, N'sistema'));

        COMMIT TRANSACTION;

        SELECT CAST(CASE WHEN @Linhas = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 1 THEN N'Lançamento cancelado.' + CASE WHEN @AvisoSite <> N'' THEN N' Atenção: ' + @AvisoSite ELSE N'' END ELSE N'O lançamento foi alterado por outra pessoa. Abra a ficha de novo.' END AS NVARCHAR(400)) AS MENSAGEM,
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
-- Arquivo: sql/objetos/SIS/SIS.SIS_Lixeira_Excluir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Lixeira_Excluir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Botão Excluir das telas (P20): manda o registro para a
                lixeira, de onde pode ser recuperado até o fim do prazo
                (LIXEIRA_DIAS_GUARDA ou o prazo próprio da tela). Só exclui o
                que nada usa; senão recusa e sugere Desativar.
                Permissão: EXCLUIR na tela (@Item), e a tela precisa mostrar
                a tabela (SIS.Item.TABELAS_DA_TELA).
                Devolve 1 linha: SUCESSO, MENSAGEM, ID_LIXEIRA, DT_APAGAR.
  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04b).
    v1.1 (23/12/2026) - B5c2 (regra 7, decisão do Celso): lançamento com boleto
                        feito no site do Sicredi vai para a lixeira normalmente,
                        mas a MENSAGEM avisa e o aviso fica registrado
                        (BOLETO_SITE_EXCLUIDO).
  Homologação (LOCAL):
    -- EXEC SIS.SIS_Lixeira_Excluir @IdUsuario = 2, @Item = 'CAD_PESSOA', @Tabela = N'CAD.Pessoa', @IdRegistro = 1, @Motivo = N'cadastro em dobro';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Lixeira_Excluir]
    @IdUsuario   INT,
    @Item        VARCHAR(40),
    @Tabela      NVARCHAR(256),
    @IdRegistro  BIGINT,
    @Motivo      NVARCHAR(400) = NULL
WITH EXECUTE AS OWNER
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Lixeira_Excluir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @TranCountEntrada INT = @@TRANCOUNT;
    DECLARE @Recusa NVARCHAR(400) = N'', @IdLixeira BIGINT, @DtApagar DATE, @AvisoSite NVARCHAR(400) = N'';

    BEGIN TRY
        SET @Tabela = LTRIM(RTRIM(ISNULL(@Tabela, N'')));
        SET @Motivo = LTRIM(RTRIM(ISNULL(@Motivo, N'')));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'EXCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para excluir nesta tela.';
        ELSE IF SIS.fn_SIS_Item_Tem_Tabela(@Item, @Tabela) = 0
            SET @Recusa = N'Esta tela não exclui esse tipo de registro.';
        ELSE IF @IdRegistro IS NULL
            SET @Recusa = N'Escolha o registro a excluir.';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_LIXEIRA, CAST(NULL AS DATE) AS DT_APAGAR;
            RETURN;
        END;

        SET @EtapaAtual = 'Lixeira';
        IF @TranCountEntrada = 0 BEGIN TRANSACTION;
            EXEC SIS.SIS_Lixeira_Marcar @IdUsuario = @IdUsuario, @Tabela = @Tabela, @IdRegistro = @IdRegistro, @Item = @Item,
                 @Motivo = @Motivo, @IdLixeira = @IdLixeira OUTPUT, @Mensagem = @Recusa OUTPUT;
            IF ISNULL(@Recusa, N'') = N'' AND @Tabela = N'FIN.Lancamento'
                SELECT @AvisoSite = s.MENSAGEM FROM COBR.fn_COBR_Lancamento_Boletos_Site(@IdRegistro) s;
            IF @AvisoSite <> N''
                INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
                VALUES (N'FIN.Lancamento', @IdRegistro, 'BOLETO_SITE_EXCLUIDO', 'AVISO', @AvisoSite, @Motivo, @IdUsuario, ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema'));
        IF @TranCountEntrada = 0 COMMIT TRANSACTION;

        IF ISNULL(@Recusa, N'') <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(NULL AS BIGINT) AS ID_LIXEIRA, CAST(NULL AS DATE) AS DT_APAGAR;
            RETURN;
        END;

        SELECT @DtApagar = l.DT_APAGAR FROM SIS.Lixeira l WHERE l.ID_LIXEIRA = @IdLixeira;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(N'Registro enviado para a lixeira. Pode ser recuperado até ' + ISNULL(SIS.fn_SIS_Formatar_Data(@DtApagar), N'') + N' (Sistema › Lixeira).' + CASE WHEN @AvisoSite <> N'' THEN N' Atenção: ' + @AvisoSite ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM,
               @IdLixeira AS ID_LIXEIRA, @DtApagar AS DT_APAGAR;
    END TRY
    BEGIN CATCH
        IF @TranCountEntrada = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível excluir o registro. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID_LIXEIRA, CAST(NULL AS DATE) AS DT_APAGAR;
    END CATCH;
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
    v1.1 (23/12/2026) - B5c2 (regra 7): na prévia e no fim, avisa quantos dos
                        lançamentos têm boleto feito no site do Sicredi.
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
    DECLARE @QtdSai INT = 0, @QtdFica INT = 0, @i INT = 1, @IdLanc BIGINT, @Falha NVARCHAR(400), @QtdSite INT = 0, @AvisoSite NVARCHAR(200) = N'';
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
        SELECT @QtdSite = COUNT(*) FROM @Sai s CROSS APPLY COBR.fn_COBR_Lancamento_Boletos_Site(s.ID_LANCAMENTO) b WHERE s.CANCELADO = 0 AND b.QTD > 0;
        IF @QtdSite > 0
            SET @AvisoSite = N' Atenção: ' + CAST(@QtdSite AS NVARCHAR(10)) + N' com boleto feito no site do Sicredi, que continua valendo. Cancele também no site do banco.';

        IF @SomenteConferir = 1 OR @QtdSai = 0
        BEGIN
            SELECT CAST(CASE WHEN @QtdSai > 0 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @QtdSai = 0 THEN N'Nada a desfazer: todos os lançamentos deste lote já têm pagamento ou recebimento.'
                             ELSE CAST(@QtdSai AS NVARCHAR(10)) + N' lançamento(s) serão cancelados'
                                + CASE WHEN @QtdFica > 0 THEN N'; ' + CAST(@QtdFica AS NVARCHAR(10)) + N' já têm pagamento ou recebimento e ficam.' ELSE N'.' END + @AvisoSite END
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
                    + CASE WHEN @QtdFica > 0 THEN N' ' + CAST(@QtdFica AS NVARCHAR(10)) + N' com pagamento ou recebimento ficaram.' ELSE N'' END + @AvisoSite AS NVARCHAR(400)) AS MENSAGEM,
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

PRINT N'Pacote b5c2 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
