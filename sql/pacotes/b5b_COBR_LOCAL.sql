/*******************************************************************************
  Pacote      : B5b - tela Convenios de cobranca (COB-0002): conferencia das parcelas sem boleto antes de ligar (fn_COBR_Parcelas_Sem_Boleto, COBR_Convenio_Gravar v1.2, _Listar v1.2) e aviso de valor mudado em parcela com boleto do site (FIN_Lancamento_Gravar v1.8, FIN_Reajuste_Aplicar v1.4, FIN_Reajuste_Dados_Gravar v1.1); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b5a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B5b_Homologacao_Convenio_Tela.sql, B1a, B1c, B3a, B5a, 04f, 04f2c, P33a2, P44d, R27a, R27c, P50b2a e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Parcelas_Sem_Boleto.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Parcelas_Sem_Boleto]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas a receber em aberto da empresa sem boleto ativo no SisCMJ e sem a
                marca "Boleto feito no site do Sicredi" (B5b, regra 4 do desenho): são as que
                a pessoa confere com o site antes de ligar a cobrança. Regra única da lista,
                da contagem dos convênios e da trava ao ligar.
                Vencida entra (o boleto do site pode existir). Previsão e só contábil ficam
                de fora: nunca geram boleto.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5b).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Parcelas_Sem_Boleto(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Parcelas_Sem_Boleto] (@IdEmpresa INT)
RETURNS TABLE
AS
RETURN
    SELECT p.ID_PARCELA, p.ID_LANCAMENTO, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SALDO, l.ID_PESSOA, l.HISTORICO, l.DOCUMENTO
    FROM FIN.Lancamento l
    INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO IN ('ABERTA', 'PARCIAL') AND p.SALDO > 0
    WHERE l.ID_EMPRESA = @IdEmpresa
      AND l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
      AND l.PREVISAO = 0 AND l.INTEGRACAO <> 'SO_CONTABIL'
      AND NOT EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = p.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
      AND NOT EXISTS (SELECT 1 FROM COBR.Boleto_Site s WHERE s.ID_PARCELA = p.ID_PARCELA AND s.ATIVO = 1);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Sem_Boleto_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Sem_Boleto_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Parcelas em aberto da empresa do convênio sem boleto no SisCMJ e sem a marca
                do site, para conferir com o site do Sicredi antes de ligar a cobrança (B5b,
                regra 4). Uma linha por parcela. Regra em COBR.fn_COBR_Parcelas_Sem_Boleto.
                Permissão: VER em COBR_CONVENIO. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5b).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Sem_Boleto_Listar @IdUsuario = 2, @IdConvenio = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Sem_Boleto_Listar]
    @IdUsuario   INT,
    @IdConvenio  INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Convenio_Sem_Boleto_Listar]';
    DECLARE @IdEmpresa INT;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os convênios de cobrança.', 1;
        SELECT @IdEmpresa = c.ID_EMPRESA FROM COBR.Convenio v WITH (NOLOCK) INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA WHERE v.ID_CONVENIO = @IdConvenio;
        IF @IdEmpresa IS NULL
            THROW 50001, N'Convênio não encontrado.', 1;

        SELECT s.ID_PARCELA, s.ID_LANCAMENTO, s.NUMERO, s.QTD_PARCELAS, s.DT_VENCIMENTO, s.SALDO, s.HISTORICO, s.DOCUMENTO, ISNULL(pe.NOME, N'') AS CLIENTE,
               CAST(CASE WHEN s.DT_VENCIMENTO < CONVERT(DATE, SYSDATETIME()) THEN 1 ELSE 0 END AS BIT) AS VENCIDA
        FROM COBR.fn_COBR_Parcelas_Sem_Boleto(@IdEmpresa) s
        LEFT JOIN CAD.Pessoa pe WITH (NOLOCK) ON pe.ID_PESSOA = s.ID_PESSOA
        ORDER BY s.DT_VENCIMENTO, CLIENTE, s.ID_PARCELA;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar as parcelas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Conta_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Conta_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Contas correntes ativas do Sicredi (banco 748) que ainda não têm convênio de
                cobrança, para a escolha na inclusão (B5b).
                Permissão: VER em COBR_CONVENIO. Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5b).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Conta_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Conta_Listar]
    @IdUsuario INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Convenio_Conta_Listar]';

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os convênios de cobrança.', 1;

        SELECT c.ID_CONTA, c.DESCRICAO AS CONTA, c.AGENCIA, c.NUMERO, c.NUMERO_DV, c.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA
        FROM BANCO.Conta c WITH (NOLOCK)
        INNER JOIN BANCO.Banco b WITH (NOLOCK) ON b.ID_BANCO = c.ID_BANCO AND b.CODIGO = '748'
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE c.TIPO = 'CORRENTE' AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL
          AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONTA = c.ID_CONTA)
        ORDER BY EMPRESA, c.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar as contas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Boleto_Site_Marcar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Boleto_Site_Marcar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Marca "Boleto feito no site do Sicredi" em várias parcelas da empresa do
                convênio de uma vez, de um ou de vários lançamentos (B5b): as vendas vindas do
                Access têm um lançamento por parcela. @Parcelas: JSON com os números, [1,2].
                Só marca. O nosso número e a retirada da marca ficam na ficha do lançamento
                (COBR_Boleto_Site_Gravar). Mesma regra de quem pode: fn_COBR_Boleto_Site_Recusa.
                Tudo ou nada, com as parcelas travadas, como na emissão do boleto.
                Permissão: VER em COBR_CONVENIO e INCLUIR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, QTD_MARCADAS.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5b).

  Homologação (LOCAL):
    -- sql/testes/COBR/B5b_Homologacao_Convenio_Tela.sql
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Boleto_Site_Marcar]
    @IdUsuario   INT,
    @IdConvenio  INT,
    @Parcelas    NVARCHAR(MAX)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Convenio_Boleto_Site_Marcar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @IdEmpresa  INT, @Qtd INT = 0;

    DROP TABLE IF EXISTS #M;
    CREATE TABLE #M (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, ID_LANCAMENTO BIGINT NULL, NUMERO SMALLINT NULL);

    BEGIN TRY
        SELECT @IdEmpresa = c.ID_EMPRESA FROM COBR.Convenio v INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA WHERE v.ID_CONVENIO = @IdConvenio;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 0 OR SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 0
            SET @Recusa = N'Você não tem permissão para marcar boletos do site: é preciso poder emitir boletos.';
        ELSE IF @IdEmpresa IS NULL
            SET @Recusa = N'Convênio não encontrado.';
        ELSE IF ISJSON(ISNULL(@Parcelas, N'')) = 0
            SET @Recusa = N'Marque pelo menos uma parcela.';

        IF @Recusa = N''
        BEGIN
            INSERT INTO #M (ID_PARCELA)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Parcelas) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
            IF @@ROWCOUNT = 0
                SET @Recusa = N'Marque pelo menos uma parcela.';
        END;

        IF @Recusa = N''
        BEGIN
            BEGIN TRANSACTION;

            SET @EtapaAtual = 'Conferir as parcelas';
            UPDATE m SET m.ID_LANCAMENTO = l.ID_LANCAMENTO, m.NUMERO = p.NUMERO
            FROM #M m
            INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = m.ID_PARCELA
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO AND l.ID_EMPRESA = @IdEmpresa;

            IF EXISTS (SELECT 1 FROM #M WHERE ID_LANCAMENTO IS NULL)
                SET @Recusa = N'Uma das parcelas não é mais desta empresa. Abra a lista de novo.';
            ELSE IF EXISTS (SELECT 1 FROM #M m INNER JOIN COBR.Boleto_Site s WITH (UPDLOCK, HOLDLOCK) ON s.ID_PARCELA = m.ID_PARCELA AND s.ATIVO = 1)
                SET @Recusa = N'Uma das parcelas já foi marcada por outra pessoa. Abra a lista de novo.';
            ELSE
                SELECT TOP (1) @Recusa = N'Conta a receber nº ' + CONVERT(NVARCHAR(20), m.ID_LANCAMENTO) + N', parcela ' + CONVERT(NVARCHAR(10), m.NUMERO) + N': ' + r.MOTIVO
                FROM #M m CROSS APPLY COBR.fn_COBR_Boleto_Site_Recusa(m.ID_PARCELA) r
                WHERE r.MOTIVO <> N''
                ORDER BY m.ID_PARCELA;

            IF @Recusa = N''
            BEGIN
                SET @EtapaAtual = 'Gravação';
                INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, DT_VENCIMENTO, VALOR, USUARIO_CRIACAO)
                SELECT p.ID_PARCELA, p.ID_LANCAMENTO, @IdEmpresa, p.NUMERO, p.DT_VENCIMENTO, p.SALDO, @Usuario
                FROM #M m INNER JOIN FIN.Parcela p ON p.ID_PARCELA = m.ID_PARCELA;
                SET @Qtd = @@ROWCOUNT;
            END;

            COMMIT TRANSACTION;   -- na recusa, nada foi gravado
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN CONVERT(NVARCHAR(10), @Qtd) + N' parcela(s) marcada(s) com boleto do site.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
               @Qtd AS QTD_MARCADAS;
        DROP TABLE IF EXISTS #M;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível marcar. Nada foi mudado; o erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_MARCADAS;
        DROP TABLE IF EXISTS #M;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Convênios de cobrança com a empresa, a conta e o último nosso número
                do ano (por byte do canal em uso). Um por linha; @IdConvenio limita a um.
                Permissão: VER em COBR_CONVENIO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
    v1.1 (22/12/2026) - B3a: CHAVE_PIX e ULTIMA_REMESSA (do ambiente em uso).
    v1.2 (23/12/2026) - B5b: dados da conta, QTD_SEM_BOLETO (regra 4), JA_NUMEROU (códigos
                        travados), PODE_MARCAR_SITE, EMPRESA_COMPLETA (exigida para
                        ligar) e quem criou e alterou.

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Convenio_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Listar]
    @IdUsuario   INT,
    @IdConvenio  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SELECT v.ID_CONVENIO, v.ID_CONTA, c.DESCRICAO AS CONTA, c.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, e.CNPJ,
           v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, v.CANAL, v.SITUACAO, v.BYTE_CNAB, v.BYTE_API, v.HIBRIDO, v.ESPECIE, v.ACEITE,
           v.MULTA_PERC, v.JUROS_MES_PERC,
           ISNULL(v.MULTA_PERC, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0))         AS MULTA_EFETIVA,
           ISNULL(v.JUROS_MES_PERC, ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0)) AS JUROS_EFETIVO,
           v.INSTRUCAO, v.DT_HOMOLOGACAO, ISNULL(n.ULTIMO_NUMERO, 0) AS ULTIMO_NUMERO,
           v.CHAVE_PIX, ISNULL(rn.ULTIMO_NUMERO, 0) AS ULTIMA_REMESSA,
           c.AGENCIA, c.NUMERO AS CONTA_NUMERO, c.NUMERO_DV AS CONTA_DV,
           (SELECT COUNT(*) FROM COBR.fn_COBR_Parcelas_Sem_Boleto(c.ID_EMPRESA)) AS QTD_SEM_BOLETO,
           CAST(CASE WHEN EXISTS (SELECT 1 FROM COBR.Nosso_Numero x WITH (NOLOCK) WHERE x.ID_CONVENIO = v.ID_CONVENIO AND x.ULTIMO_NUMERO > 0) THEN 1 ELSE 0 END AS BIT) AS JA_NUMEROU,
           CAST(SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') AS BIT) AS PODE_MARCAR_SITE,
           CAST(CASE WHEN dc.VALIDO = 1 AND LEN(e.CNPJ) = 14 AND e.LOGRADOURO <> N'' AND e.CIDADE <> N'' AND LEN(e.UF) = 2 THEN 1 ELSE 0 END AS BIT) AS EMPRESA_COMPLETA,
           v.DT_CRIACAO, v.USUARIO_CRIACAO, v.DT_ALTERACAO, ISNULL(v.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
    FROM COBR.Convenio v WITH (NOLOCK)
    INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
    CROSS APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) dc
    LEFT  JOIN COBR.Nosso_Numero n WITH (NOLOCK) ON n.ID_CONVENIO = v.ID_CONVENIO AND n.ANO = YEAR(SYSDATETIME())
                                                AND n.BYTE_GERACAO = CASE v.CANAL WHEN 'API' THEN v.BYTE_API ELSE v.BYTE_CNAB END
    LEFT  JOIN COBR.Remessa_Numero rn WITH (NOLOCK) ON rn.ID_CONVENIO = v.ID_CONVENIO AND rn.HOMOLOGACAO = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END
    WHERE SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', 'VER') = 1
      AND (@IdConvenio IS NULL OR v.ID_CONVENIO = @IdConvenio)
    ORDER BY EMPRESA, c.DESCRICAO;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Convenio_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Convenio_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Inclui (@IdConvenio NULL) ou altera um convênio de cobrança do Sicredi.
                Recusa: conta que não é corrente ativa do banco 748; códigos fora do
                tamanho; conta ou beneficiário já usados em outro convênio; bytes
                iguais ou fora de 2 a 9; ligar sem espécie, sem CNPJ válido ou sem
                endereço da empresa; PRODUCAO sem a data da homologação; mudar conta,
                cooperativa, posto ou beneficiário de convênio que já tem boleto.
                Ao ligar, ou passar da homologação para a produção, @QtdSemBoleto é a
                quantidade de parcelas em aberto sem boleto e sem marca que a pessoa
                conferiu com o site do Sicredi: se houver alguma e o número não vier ou não
                bater, recusa (regra 4 do desenho do B5).
                Permissão: INCLUIR ou ALTERAR em COBR_CONVENIO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1a).
    v1.1 (22/12/2026) - B3a: @ChavePix (chave aleatória; NULL = não muda).
    v1.2 (23/12/2026) - B5b: @QtdSemBoleto, conferência com o site antes de ligar (regra 4).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Convenio_Gravar]
    @IdUsuario      INT,
    @IdConvenio     INT            = NULL,
    @IdConta        INT            = NULL,
    @Cooperativa    VARCHAR(10)    = NULL,
    @Posto          VARCHAR(10)    = NULL,
    @Beneficiario   VARCHAR(10)    = NULL,
    @Canal          VARCHAR(10)    = 'CNAB240',
    @Situacao       VARCHAR(12)    = 'DESLIGADO',
    @ByteCnab       TINYINT        = 2,
    @ByteApi        TINYINT        = 3,
    @Hibrido        BIT            = 1,
    @Especie        VARCHAR(3)     = '',
    @Aceite         BIT            = 0,
    @MultaPerc      DECIMAL(9,4)   = NULL,
    @JurosMesPerc   DECIMAL(9,4)   = NULL,
    @Instrucao      NVARCHAR(400)  = N'',
    @DtHomologacao  DATE           = NULL,
    @ChavePix       VARCHAR(100)   = NULL,
    @QtdSemBoleto   INT            = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Convenio_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Banco      VARCHAR(10);
    DECLARE @TipoConta  VARCHAR(10);
    DECLARE @EmpresaOk  BIT = 0;
    DECLARE @IdEmpresa  INT, @SemBoleto INT = 0;

    BEGIN TRY
        SET @Cooperativa  = RIGHT('0000' + LTRIM(RTRIM(ISNULL(@Cooperativa, ''))), CASE WHEN LEN(LTRIM(RTRIM(ISNULL(@Cooperativa, '')))) BETWEEN 1 AND 4 THEN 4 ELSE 10 END);
        SET @Posto        = LTRIM(RTRIM(ISNULL(@Posto, '')));
        SET @Beneficiario = RIGHT('00000' + LTRIM(RTRIM(ISNULL(@Beneficiario, ''))), CASE WHEN LEN(LTRIM(RTRIM(ISNULL(@Beneficiario, '')))) BETWEEN 1 AND 5 THEN 5 ELSE 10 END);
        SET @Canal        = UPPER(LTRIM(RTRIM(ISNULL(@Canal, ''))));
        SET @Situacao     = UPPER(LTRIM(RTRIM(ISNULL(@Situacao, ''))));
        SET @Especie      = UPPER(LTRIM(RTRIM(ISNULL(@Especie, ''))));
        SET @Instrucao    = LTRIM(RTRIM(ISNULL(@Instrucao, N'')));
        SET @ChavePix     = LOWER(LTRIM(RTRIM(@ChavePix)));

        SELECT @TipoConta = c.TIPO, @Banco = b.CODIGO, @IdEmpresa = c.ID_EMPRESA,
               @EmpresaOk = CASE WHEN d.VALIDO = 1 AND LEN(e.CNPJ) = 14 AND e.LOGRADOURO <> N'' AND e.CIDADE <> N'' AND LEN(e.UF) = 2 THEN 1 ELSE 0 END
        FROM BANCO.Conta c
        INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
        LEFT  JOIN BANCO.Banco b ON b.ID_BANCO = c.ID_BANCO
        CROSS APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) d
        WHERE c.ID_CONTA = @IdConta AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL;

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_CONVENIO', CASE WHEN @IdConvenio IS NULL THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para gravar convênios de cobrança.';
        IF @Recusa = N'' AND @IdConvenio IS NOT NULL AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio)
            SET @Recusa = N'Convênio não encontrado.';
        IF @Recusa = N'' AND (ISNULL(@TipoConta, '') <> 'CORRENTE' OR ISNULL(@Banco, '') <> '748')
            SET @Recusa = N'Escolha uma conta corrente ativa do Sicredi (banco 748).';
        IF @Recusa = N'' AND (LEN(@Cooperativa) <> 4 OR @Cooperativa LIKE '%[^0-9]%')
            SET @Recusa = N'Cooperativa: informe os 4 números (ex.: 0217).';
        IF @Recusa = N'' AND (LEN(@Posto) <> 2 OR @Posto LIKE '%[^0-9]%')
            SET @Recusa = N'Posto: informe os 2 números (ex.: 55).';
        IF @Recusa = N'' AND (LEN(@Beneficiario) <> 5 OR @Beneficiario LIKE '%[^0-9]%')
            SET @Recusa = N'Código do beneficiário: informe os 5 números, sem o posto e sem o dígito da conta.';
        IF @Recusa = N'' AND @Canal NOT IN ('CNAB240', 'API')
            SET @Recusa = N'Canal inválido: escolha CNAB 240 (arquivo) ou API.';
        IF @Recusa = N'' AND @Situacao NOT IN ('DESLIGADO', 'HOMOLOGACAO', 'PRODUCAO')
            SET @Recusa = N'Situação inválida.';
        IF @Recusa = N'' AND (ISNULL(@ByteCnab, 0) NOT BETWEEN 2 AND 9 OR ISNULL(@ByteApi, 0) NOT BETWEEN 2 AND 9 OR @ByteCnab = @ByteApi)
            SET @Recusa = N'Byte do nosso número: use de 2 a 9, diferente em cada canal.';
        IF @Recusa = N'' AND @Especie NOT IN ('', 'DMI', 'DSI', 'NP', 'RC', 'ND', 'OS')
            SET @Recusa = N'Espécie do documento inválida.';
        IF @Recusa = N'' AND (ISNULL(@MultaPerc, 0) NOT BETWEEN 0 AND 20 OR ISNULL(@JurosMesPerc, 0) NOT BETWEEN 0 AND 20)
            SET @Recusa = N'Multa e juros: informe de 0 a 20%.';
        IF @Recusa = N'' AND @ChavePix <> '' AND (LEN(@ChavePix) <> 36 OR TRY_CONVERT(UNIQUEIDENTIFIER, @ChavePix) IS NULL)
            SET @Recusa = N'Chave PIX: use a chave aleatória da conta no Sicredi (36 letras e números, com os traços).';
        IF @Recusa = N'' AND @Situacao <> 'DESLIGADO' AND @Especie = ''
            SET @Recusa = N'Antes de ligar o convênio, informe a espécie do documento (confirme com o contador).';
        IF @Recusa = N'' AND @Situacao <> 'DESLIGADO' AND @EmpresaOk = 0
            SET @Recusa = N'Antes de ligar o convênio, preencha CNPJ, endereço, cidade e UF da empresa (Cadastros › Empresas).';
        IF @Recusa = N'' AND @Situacao = 'PRODUCAO' AND @DtHomologacao IS NULL
            SET @Recusa = N'Só passa para produção depois que o Sicredi aprovar a homologação: informe a data.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO <> ISNULL(@IdConvenio, 0)
                                       AND (v.ID_CONTA = @IdConta OR (v.COOPERATIVA = @Cooperativa AND v.POSTO = @Posto AND v.BENEFICIARIO = @Beneficiario)))
            SET @Recusa = N'Já existe um convênio com esta conta ou com este beneficiário.';
        IF @Recusa = N'' AND EXISTS (SELECT 1 FROM COBR.Convenio v
                                     WHERE v.ID_CONVENIO = @IdConvenio
                                       AND (v.ID_CONTA <> @IdConta OR v.COOPERATIVA <> @Cooperativa OR v.POSTO <> @Posto OR v.BENEFICIARIO <> @Beneficiario)
                                       AND EXISTS (SELECT 1 FROM COBR.Nosso_Numero n WHERE n.ID_CONVENIO = v.ID_CONVENIO AND n.ULTIMO_NUMERO > 0))
            SET @Recusa = N'Este convênio já numerou boletos: a conta e os códigos do Sicredi não podem mudar.';

        -- regra 4 do B5: antes de ligar, conferir com o site as parcelas sem boleto e sem marca
        IF @Recusa = N'' AND @Situacao <> 'DESLIGADO' AND NOT EXISTS (SELECT 1 FROM COBR.Convenio v WHERE v.ID_CONVENIO = @IdConvenio AND v.SITUACAO IN (@Situacao, 'PRODUCAO'))
        BEGIN
            SET @SemBoleto = (SELECT COUNT(*) FROM COBR.fn_COBR_Parcelas_Sem_Boleto(@IdEmpresa));
            IF @SemBoleto > 0 AND @QtdSemBoleto IS NULL
                SET @Recusa = N'Antes de ligar, confira com o site do Sicredi as ' + CONVERT(NVARCHAR(10), @SemBoleto) + N' parcela(s) em aberto sem boleto e marque as que já têm boleto no site.';
            ELSE IF @SemBoleto > 0 AND @QtdSemBoleto <> @SemBoleto
                SET @Recusa = N'A lista de parcelas sem boleto mudou (agora são ' + CONVERT(NVARCHAR(10), @SemBoleto) + N'). Confira de novo antes de ligar.';
        END;

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        IF @IdConvenio IS NULL
        BEGIN
            INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, SITUACAO, BYTE_CNAB, BYTE_API, HIBRIDO, ESPECIE, ACEITE,
                                       MULTA_PERC, JUROS_MES_PERC, INSTRUCAO, DT_HOMOLOGACAO, CHAVE_PIX, USUARIO_CRIACAO)
            VALUES (@IdConta, @Cooperativa, @Posto, @Beneficiario, @Canal, @Situacao, @ByteCnab, @ByteApi, ISNULL(@Hibrido, 1), @Especie, ISNULL(@Aceite, 0),
                    @MultaPerc, @JurosMesPerc, @Instrucao, @DtHomologacao, ISNULL(@ChavePix, ''), @Usuario);
            SET @IdConvenio = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE v
               SET v.ID_CONTA = @IdConta, v.COOPERATIVA = @Cooperativa, v.POSTO = @Posto, v.BENEFICIARIO = @Beneficiario, v.CANAL = @Canal,
                   v.SITUACAO = @Situacao, v.BYTE_CNAB = @ByteCnab, v.BYTE_API = @ByteApi, v.HIBRIDO = ISNULL(@Hibrido, 1), v.ESPECIE = @Especie,
                   v.ACEITE = ISNULL(@Aceite, 0), v.MULTA_PERC = @MultaPerc, v.JUROS_MES_PERC = @JurosMesPerc, v.INSTRUCAO = @Instrucao,
                   v.DT_HOMOLOGACAO = @DtHomologacao, v.CHAVE_PIX = ISNULL(@ChavePix, v.CHAVE_PIX), v.DT_ALTERACAO = SYSDATETIME(), v.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Convenio v
            WHERE v.ID_CONVENIO = @IdConvenio;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Convênio gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o convênio. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Lancamento_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Lancamento_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/11/2026
  Descrição   : Inclui (@IdLancamento NULL) ou altera um lançamento a pagar (P)
                ou a receber (R) com as suas parcelas (telas Contas a pagar e
                Contas a receber, etapa 04f). Tudo-ou-nada.
                @Parcelas: JSON [{"id":null|ID_PARCELA,"vencimento":"aaaa-mm-dd",
                "valor":100.00,"idContaPrevista":null}]; a numeração é refeita
                pela ordem de vencimento. Parcela existente fora da lista é
                retirada (só sem nenhuma baixa, nem estornada). Empresa vem do centro de custo.
                Proteções contra erro de digitação (P17), conferidas aqui e na
                prévia (@SomenteConferir = 1, usada por FIN_Lancamento_Conferir):
                  BLOQUEIO  não grava (fixos: parceiro/centro/conta inativos,
                            mês fechado de conta contábil, trava de datas sem a
                            permissão LANCAR_RETROATIVO; e as regras FIN_REGRA_*
                            com BLOQUEIO, CENTRO_ENCERRADO_BLOQUEIA = S);
                  MOTIVO    trava de datas para quem tem LANCAR_RETROATIVO:
                            grava só com @MotivoRetroativo;
                  AVISO     grava só se o código vier em @AvisosConfirmados
                            (lista separada por vírgula).
                Avisos confirmados e motivos ficam em SIS.Aviso_Confirmado.
                Em alteração, cada regra só olha o que mudou. Com baixa, ficam
                travados o parceiro, o valor total e as parcelas com baixa.
                Duplicidade de documento: só documento com número (no Access o
                campo também guardava textos como "Pis, Cofins e CSLL").
                @MarcarTipoParceiro = 1: marca o tipo Fornecedor (P) ou Cliente
                (R) no parceiro (resposta ao aviso TIPO_PARCEIRO).
                Permissão: INCLUIR ou ALTERAR em FIN_PAGAR / FIN_RECEBER.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, PENDENTE (há avisos a
                confirmar ou motivo a informar) e AVISOS (JSON: codigo, nivel,
                mensagem, idReferencia, campo).
  Changelog:
    v1.0 (25/11/2026) - Criação (etapa 04f).
    v1.1 (26/11/2026) - Etapa 04f2b: integração em branco vale COMPLETA (a API
                        manda texto vazio quando a ficha não informa).

    v1.2 (27/11/2026) - Etapa 04g4: só a baixa viva (não estornada) trava
                        parceiro, valor total e parcela (fn_FIN_Parcela_Baixa_Viva);
                        parcela só com baixa estornada muda, mas não sai.
    v1.3 (05/12/2026) - P02b2: lançamento gerado pelas ocorrências mensais
                        (ORIGEM = RECORRENTE) pode ser alterado na ficha; valor ou
                        vencimento mudado à mão marca o mês (ALTERADO_MANUAL em
                        FIN.Ocorrencia_Geracao) para o "Atualiza valor" não mexer.
    v1.4 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.5 (22/12/2026) - B1c (P16): parcela com boleto ativo não muda de valor
                        nem de vencimento e não sai; o lançamento não muda de
                        cliente nem de empresa.
    v1.6 (23/12/2026) - R27a: os dados de reajuste acompanham a parcela. Parcela
                        retirada leva os dados junto (a chave estrangeira
                        recusava); a que já foi reajustada pelo SisCMJ não sai,
                        guarda o histórico. Nº, total e valor mudados na ficha
                        seguem para os dados de quem ainda não foi reajustado.
    v1.7 (23/12/2026) - R27c (decisão do Celso): aviso PARCELA_REAJUSTADA quando
                        o valor mudado à mão não chega ao valor do contrato
                        (parcela já reajustada): o próximo reajuste volta à
                        conta do contrato. A conta do reajuste não muda.
    v1.8 (23/12/2026) - B5b (regra 5, decisão do Celso): aviso BOLETO_SITE_VALOR
                        quando muda o valor de parcela com boleto feito no site
                        do Sicredi (o boleto de lá fica com o valor antigo).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = 2, @Tipo = 'P', @IdCentroCusto = 1, @IdPessoa = 1, @IdPlanoConta = 1,
    --      @DtEmissao = '2026-11-25', @ValorTotal = 100, @Parcelas = N'[{"vencimento":"2026-12-10","valor":100}]', @SomenteConferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Lancamento_Gravar]
    @IdUsuario           INT,
    @IdLancamento        BIGINT          = NULL,
    @Tipo                CHAR(1)         = NULL,
    @IdCentroCusto       INT             = NULL,
    @IdPessoa            INT             = NULL,
    @IdPlanoConta        INT             = NULL,
    @IdHistoricoPadrao   INT             = NULL,
    @Documento           NVARCHAR(40)    = NULL,
    @DtEmissao           DATE            = NULL,
    @DtCompetencia       DATE            = NULL,
    @Historico           NVARCHAR(200)   = NULL,
    @Observacao          NVARCHAR(2000)  = NULL,
    @ValorTotal          DECIMAL(18,2)   = NULL,
    @Previsao            BIT             = 0,
    @Integracao          VARCHAR(12)     = NULL,
    @Parcelas            NVARCHAR(MAX)   = NULL,
    @AvisosConfirmados   NVARCHAR(1000)  = NULL,
    @MotivoRetroativo    NVARCHAR(400)   = NULL,
    @MarcarTipoParceiro  BIT             = 0,
    @SomenteConferir     BIT             = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[FIN].[FIN_Lancamento_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Item         VARCHAR(40);
    DECLARE @Hoje         DATE = CONVERT(DATE, SYSDATETIME());
    DECLARE @Novo         BIT;
    DECLARE @Avisos       NVARCHAR(MAX) = N'[]';
    DECLARE @Pendente     BIT = 0;
    DECLARE @Nivel        VARCHAR(12);
    DECLARE @N            INT;
    DECLARE @Meses        INT;
    DECLARE @V            DECIMAL(18,6);
    DECLARE @Soma         DECIMAL(18,2);
    DECLARE @IdEmpresa    INT;
    DECLARE @TemBaixa     BIT = 0;
    DECLARE @PodeRetro    BIT = 0;
    DECLARE @IdTipoMarcar INT;
    DECLARE @IdTipoNA     INT;

    -- valores atuais (alteração)
    DECLARE @aTipo CHAR(1), @aCentro INT, @aPessoa INT, @aPlano INT, @aDocumento NVARCHAR(40), @aEmissao DATE,
            @aCompetencia DATE, @aValor DECIMAL(18,2), @aOrigem VARCHAR(15), @aSituacao VARCHAR(10), @aEmpresa INT;
    DECLARE @MudouPessoa BIT = 1, @MudouPlano BIT = 1, @MudouCentro BIT = 1, @MudouEmissao BIT = 1,
            @MudouCompetencia BIT = 1, @MudouValor BIT = 1, @MudouDocumento BIT = 1;

    DROP TABLE IF EXISTS #P;
    DROP TABLE IF EXISTS #Regra;
    CREATE TABLE #P (CHAVE INT NOT NULL, ID_PARCELA BIGINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL,
                     ID_CONTA_PREVISTA INT NULL, NUMERO SMALLINT NULL, MUDOU BIT NOT NULL DEFAULT (1));
    CREATE TABLE #Regra (ORDEM INT IDENTITY(1,1), CODIGO VARCHAR(40) NOT NULL, NIVEL VARCHAR(12) NOT NULL,
                         MENSAGEM NVARCHAR(400) NOT NULL, ID_REFERENCIA BIGINT NULL, CAMPO VARCHAR(40) NOT NULL DEFAULT (''));

    BEGIN TRY
        SET @Novo               = CASE WHEN @IdLancamento IS NULL THEN 1 ELSE 0 END;
        SET @Documento          = LTRIM(RTRIM(ISNULL(@Documento, N'')));
        SET @Historico          = LTRIM(RTRIM(ISNULL(@Historico, N'')));
        SET @Observacao         = LTRIM(RTRIM(ISNULL(@Observacao, N'')));
        SET @Integracao         = UPPER(LTRIM(RTRIM(ISNULL(NULLIF(LTRIM(RTRIM(@Integracao)), ''), 'COMPLETA'))));
        SET @Previsao           = ISNULL(@Previsao, 0);
        SET @MotivoRetroativo   = LTRIM(RTRIM(ISNULL(@MotivoRetroativo, N'')));
        SET @AvisosConfirmados  = UPPER(ISNULL(@AvisosConfirmados, N''));
        SET @MarcarTipoParceiro = ISNULL(@MarcarTipoParceiro, 0);
        SET @SomenteConferir    = ISNULL(@SomenteConferir, 0);

        ---------------------------------------------------------------------
        -- 1) Situação atual (alteração) e permissão
        ---------------------------------------------------------------------
        IF @Novo = 0
        BEGIN
            SELECT @aTipo = l.TIPO, @aCentro = l.ID_CENTRO_CUSTO, @aPessoa = l.ID_PESSOA, @aPlano = l.ID_PLANO_CONTA,
                   @aDocumento = l.DOCUMENTO, @aEmissao = l.DT_EMISSAO, @aCompetencia = l.DT_COMPETENCIA, @aValor = l.VALOR_TOTAL,
                   @aOrigem = l.ORIGEM, @aSituacao = l.SITUACAO, @aEmpresa = l.ID_EMPRESA
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento;

            IF @aTipo IS NULL
                SET @Recusa = N'Lançamento não encontrado.';
            ELSE
                SET @Tipo = @aTipo;

            -- só baixa viva (não estornada) trava o lançamento (04g4)
            IF EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA)))
                SET @TemBaixa = 1;
        END;

        SET @Tipo = UPPER(ISNULL(@Tipo, ''));
        SET @Item = CASE @Tipo WHEN 'P' THEN 'FIN_PAGAR' WHEN 'R' THEN 'FIN_RECEBER' ELSE '' END;

        IF @Recusa = N'' AND @Item = ''
            SET @Recusa = N'Informe se o lançamento é a pagar ou a receber.';
        IF @Recusa = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, CASE WHEN @Novo = 1 THEN 'INCLUIR' ELSE 'ALTERAR' END) = 0
            SET @Recusa = N'Você não tem permissão para ' + CASE WHEN @Novo = 1 THEN N'incluir' ELSE N'alterar' END
                        + N' contas a ' + CASE @Tipo WHEN 'P' THEN N'pagar.' ELSE N'receber.' END;
        IF @Recusa = N'' AND @Novo = 0 AND SIS.fn_SIS_Na_Lixeira(N'FIN.Lancamento', @IdLancamento) = 1
            SET @Recusa = N'O lançamento está na lixeira: recupere-o antes de alterar (Sistema › Lixeira).';
        IF @Recusa = N'' AND @Novo = 0 AND @aSituacao = 'CANCELADO'
            SET @Recusa = N'O lançamento está cancelado e não pode ser alterado.';
        IF @Recusa = N'' AND @Novo = 0 AND @aOrigem NOT IN ('MANUAL', 'MIGRACAO', 'RECORRENTE')
            SET @Recusa = N'Este lançamento foi gerado por outra rotina (' + CONVERT(NVARCHAR(15), @aOrigem) + N'): altere pela tela de origem.';

        ---------------------------------------------------------------------
        -- 2) Campos do documento
        ---------------------------------------------------------------------
        IF @Recusa = N'' AND @IdCentroCusto IS NULL AND (@Novo = 1 OR @aCentro IS NOT NULL)
            SET @Recusa = N'Escolha o centro de custo (obra ou setor).';
        IF @Recusa = N'' AND @IdPessoa IS NULL AND (@Novo = 1 OR @aPessoa IS NOT NULL)
            SET @Recusa = N'Escolha o parceiro (' + CASE @Tipo WHEN 'P' THEN N'fornecedor' ELSE N'cliente' END + N').';
        IF @Recusa = N'' AND @IdPlanoConta IS NULL AND (@Novo = 1 OR @aPlano IS NOT NULL)
            SET @Recusa = N'Escolha a conta do plano de contas.';
        IF @Recusa = N'' AND @DtEmissao IS NULL
            SET @Recusa = N'Informe a data de emissão do documento.';
        IF @Recusa = N'' AND @DtEmissao NOT BETWEEN '1990-01-01' AND '2099-12-31'
            SET @Recusa = N'Data de emissão inválida: confira o ano.';
        IF @Recusa = N'' AND ISNULL(@ValorTotal, 0) <= 0
            SET @Recusa = N'Informe o valor total (maior que zero).';
        IF @Recusa = N'' AND @Integracao NOT IN ('COMPLETA', 'SO_CONTABIL', 'NENHUMA')
            SET @Recusa = N'Integração inválida.';
        IF @Recusa = N'' AND @IdHistoricoPadrao IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM FIN.Historico_Padrao h WHERE h.ID_HISTORICO_PADRAO = @IdHistoricoPadrao AND h.ATIVO = 1)
            SET @Recusa = N'O histórico padrão escolhido não existe ou está desativado.';
        IF @Recusa = N'' AND @IdCentroCusto IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto)
            SET @Recusa = N'Centro de custo não encontrado.';
        IF @Recusa = N'' AND @IdPessoa IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa)
            SET @Recusa = N'Parceiro não encontrado.';
        IF @Recusa = N'' AND @IdPlanoConta IS NOT NULL AND NOT EXISTS (SELECT 1 FROM CAD.Plano_Conta c WHERE c.ID_PLANO_CONTA = @IdPlanoConta)
            SET @Recusa = N'Conta do plano não encontrada.';

        IF @DtEmissao IS NOT NULL
            SET @DtCompetencia = DATEFROMPARTS(YEAR(ISNULL(@DtCompetencia, @DtEmissao)), MONTH(ISNULL(@DtCompetencia, @DtEmissao)), 1);
        SELECT @IdEmpresa = c.ID_EMPRESA FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto;
        SET @IdEmpresa = ISNULL(@IdEmpresa, @aEmpresa);
        IF @Recusa = N'' AND @IdEmpresa IS NULL
            SET @Recusa = N'Escolha o centro de custo (a empresa vem dele).';

        IF @Novo = 0
        BEGIN
            SET @MudouPessoa      = CASE WHEN ISNULL(@IdPessoa, 0)      = ISNULL(@aPessoa, 0)  THEN 0 ELSE 1 END;
            SET @MudouPlano       = CASE WHEN ISNULL(@IdPlanoConta, 0)  = ISNULL(@aPlano, 0)   THEN 0 ELSE 1 END;
            SET @MudouCentro      = CASE WHEN ISNULL(@IdCentroCusto, 0) = ISNULL(@aCentro, 0)  THEN 0 ELSE 1 END;
            SET @MudouEmissao     = CASE WHEN @DtEmissao = @aEmissao         THEN 0 ELSE 1 END;
            SET @MudouCompetencia = CASE WHEN @DtCompetencia = @aCompetencia THEN 0 ELSE 1 END;
            SET @MudouValor       = CASE WHEN @ValorTotal = @aValor          THEN 0 ELSE 1 END;
            SET @MudouDocumento   = CASE WHEN @Documento = ISNULL(@aDocumento, N'') COLLATE Latin1_General_CI_AI THEN 0 ELSE 1 END;
        END;

        IF @Recusa = N'' AND @TemBaixa = 1 AND @MudouPessoa = 1
            SET @Recusa = N'O lançamento já tem pagamento ou recebimento: o parceiro não pode mudar.';
        IF @Recusa = N'' AND @TemBaixa = 1 AND @MudouValor = 1
            SET @Recusa = N'O lançamento já tem pagamento ou recebimento: o valor total não pode mudar (ajuste só as parcelas em aberto).';

        ---------------------------------------------------------------------
        -- 3) Parcelas
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Parcelas';
        IF @Recusa = N'' AND (ISNULL(@Parcelas, N'') = N'' OR ISJSON(@Parcelas) = 0)
            SET @Recusa = N'Informe ao menos uma parcela (use "Gerar parcelas").';

        IF @Recusa = N''
        BEGIN
            INSERT INTO #P (CHAVE, ID_PARCELA, DT_VENCIMENTO, VALOR, ID_CONTA_PREVISTA)
            SELECT CONVERT(INT, k.[key]), j.id, TRY_CONVERT(DATE, j.vencimento, 23), j.valor, j.idContaPrevista
            FROM OPENJSON(@Parcelas) k
            CROSS APPLY OPENJSON(k.value) WITH (id BIGINT '$.id', vencimento VARCHAR(10) '$.vencimento',
                                                valor DECIMAL(18,2) '$.valor', idContaPrevista INT '$.idContaPrevista') j
            WHERE k.[type] = 5;

            SET @N    = (SELECT COUNT(*) FROM #P);
            SET @Soma = (SELECT ISNULL(SUM(x.VALOR), 0) FROM #P x);

            IF @N = 0
                SET @Recusa = N'Informe ao menos uma parcela (use "Gerar parcelas").';
            ELSE IF @N > 480
                SET @Recusa = N'No máximo 480 parcelas por lançamento.';
            ELSE IF EXISTS (SELECT 1 FROM #P WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO NOT BETWEEN '1990-01-01' AND '2099-12-31')
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), CHAVE + 1) FROM #P
                                              WHERE DT_VENCIMENTO IS NULL OR DT_VENCIMENTO NOT BETWEEN '1990-01-01' AND '2099-12-31' ORDER BY CHAVE)
                            + N': informe um vencimento válido.';
            ELSE IF EXISTS (SELECT 1 FROM #P WHERE ISNULL(VALOR, 0) <= 0)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), CHAVE + 1) FROM #P WHERE ISNULL(VALOR, 0) <= 0 ORDER BY CHAVE)
                            + N': informe um valor maior que zero.';
            ELSE IF @Soma <> @ValorTotal
                SET @Recusa = N'A soma das parcelas (' + SIS.fn_SIS_Formatar_Moeda(@Soma)
                            + N') é diferente do valor total (' + SIS.fn_SIS_Formatar_Moeda(@ValorTotal) + N').';
            ELSE IF EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA IS NOT NULL
                              AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = x.ID_PARCELA AND p.ID_LANCAMENTO = ISNULL(@IdLancamento, 0)))
                SET @Recusa = N'Parcela de outro lançamento na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT x.ID_PARCELA FROM #P x WHERE x.ID_PARCELA IS NOT NULL GROUP BY x.ID_PARCELA HAVING COUNT(*) > 1)
                SET @Recusa = N'Parcela repetida na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT 1 FROM #P x WHERE x.ID_CONTA_PREVISTA IS NOT NULL
                              AND NOT EXISTS (SELECT 1 FROM BANCO.Conta c WHERE c.ID_CONTA = x.ID_CONTA_PREVISTA AND c.DT_EXCLUSAO IS NULL
                                                AND (c.ATIVO = 1 OR EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = x.ID_PARCELA AND p.ID_CONTA_PREVISTA = c.ID_CONTA))))
                SET @Recusa = N'A conta bancária prevista de uma parcela não existe ou está desativada.';
        END;

        IF @Recusa = N'' AND @Novo = 0
        BEGIN
            UPDATE x
               SET x.MUDOU = CASE WHEN p.DT_VENCIMENTO = x.DT_VENCIMENTO AND p.VALOR = x.VALOR THEN 0 ELSE 1 END
            FROM #P x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = x.ID_PARCELA;

            -- parcelas com baixa viva: não mudam e não saem
            IF EXISTS (SELECT 1 FROM FIN.Parcela p
                       WHERE p.ID_LANCAMENTO = @IdLancamento
                         AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA))
                         AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA AND x.MUDOU = 0))
                SET @Recusa = N'Parcela com pagamento ou recebimento não pode mudar de vencimento ou valor, nem ser retirada.';
            -- parcela só com baixa estornada: pode mudar, mas não sai (guarda o histórico)
            ELSE IF EXISTS (SELECT 1 FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO = @IdLancamento
                              AND EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA)
                              AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA))
                SET @Recusa = N'Parcela com baixa estornada não pode ser retirada (guarda o histórico); mude o vencimento ou o valor dela.';
            -- R27a: parcela que entrou num reajuste do mês também não sai (guarda o histórico)
            ELSE IF EXISTS (SELECT 1 FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO = @IdLancamento
                              AND EXISTS (SELECT 1 FROM FIN.Reajuste_Item i WHERE i.ID_PARCELA = p.ID_PARCELA)
                              AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA))
                SET @Recusa = N'Parcela que já foi reajustada não pode ser retirada (guarda o histórico); mude o vencimento ou o valor dela.';
        END;

        -- P16: boleto ativo trava cliente, empresa, valor, vencimento e retirada da parcela
        IF @Recusa = N'' AND @Novo = 0
            SELECT TOP 1 @Recusa = b.MENSAGEM
            FROM COBR.fn_COBR_Lancamento_Boletos(@IdLancamento) b
            WHERE @MudouPessoa = 1 OR @IdEmpresa <> @aEmpresa OR @Previsao = 1 OR @Integracao = 'SO_CONTABIL'
               OR NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = b.ID_PARCELA AND x.MUDOU = 0)
            ORDER BY b.ID_BOLETO;

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
                   CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        WITH n AS (SELECT x.NUMERO, ROW_NUMBER() OVER (ORDER BY x.DT_VENCIMENTO, x.CHAVE) AS NOVO FROM #P x)
        UPDATE n SET n.NUMERO = n.NOVO;

        ---------------------------------------------------------------------
        -- 4) Regras (P17)
        ---------------------------------------------------------------------
        SET @EtapaAtual = 'Regras';
        SET @PodeRetro = SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'LANCAR_RETROATIVO');

        -- cadastros inativos (bloqueio fixo)
        IF @MudouPessoa = 1 AND @IdPessoa IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND (p.ATIVO = 0 OR p.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('PARCEIRO_INATIVO', 'BLOQUEIO', N'O parceiro escolhido está desativado ou na lixeira.', 'idPessoa');
        IF @MudouCentro = 1 AND @IdCentroCusto IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Centro_Custo c WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND (c.ATIVO = 0 OR c.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CENTRO_INATIVO', 'BLOQUEIO', N'O centro de custo escolhido está desativado ou na lixeira.', 'idCentroCusto');
        IF @MudouPlano = 1 AND @IdPlanoConta IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.vw_CAD_Plano_Conta v INNER JOIN CAD.Plano_Conta c ON c.ID_PLANO_CONTA = v.ID_PLANO_CONTA
                       WHERE v.ID_PLANO_CONTA = @IdPlanoConta AND (v.ATIVO_EFETIVO = 0 OR c.DT_EXCLUSAO IS NOT NULL))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO) VALUES ('CONTA_INATIVA', 'BLOQUEIO', N'A conta do plano escolhida está desativada ou na lixeira.', 'idPlanoConta');

        -- centro de custo encerrado
        IF (@MudouCentro = 1 OR @MudouEmissao = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'CENTRO_ENCERRADO', CASE WHEN ISNULL(SIS.fn_SIS_Parametro_SN('CENTRO_ENCERRADO_BLOQUEIA'), 1) = 1 THEN 'BLOQUEIO' ELSE 'AVISO' END,
                   N'O centro de custo ' + CONVERT(NVARCHAR(20), c.CODIGO) + N' foi encerrado em ' + CONVERT(NVARCHAR(10), c.DT_ENCERRAMENTO, 103) + N'.', 'idCentroCusto'
            FROM CAD.Centro_Custo c
            WHERE c.ID_CENTRO_CUSTO = @IdCentroCusto AND c.DT_ENCERRAMENTO <= @DtEmissao;

        -- mês fechado (só conta contábil; olha o mês novo e, na alteração, o atual)
        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'MES_FECHADO', 'BLOQUEIO',
               N'O mês ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(m.MES)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(m.MES))
               + N' está fechado para a empresa ' + ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) + N' (conta contábil).', 'dtCompetencia'
        FROM (SELECT @IdEmpresa AS EMP, @DtCompetencia AS MES, @IdPlanoConta AS PLANO
              UNION ALL SELECT @aEmpresa, @aCompetencia, @aPlano WHERE @Novo = 0) x
        INNER JOIN FIN.Mes_Fechado m  ON m.ID_EMPRESA = x.EMP AND m.MES = x.MES AND m.FECHADO = 1
        INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = x.PLANO AND pc.CONTABIL = 1
        INNER JOIN CAD.Empresa e      ON e.ID_EMPRESA = x.EMP
        ORDER BY m.MES;

        -- trava de datas (bloqueio, ou motivo para quem tem LANCAR_RETROATIVO)
        IF @MudouEmissao = 1 AND FIN.fn_FIN_Data_Recusa('EMISSAO', @DtEmissao) <> N''
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_EMISSAO', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END, FIN.fn_FIN_Data_Recusa('EMISSAO', @DtEmissao), 'dtEmissao');

        INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
        SELECT TOP 1 'DATA_VENCIMENTO', CASE WHEN @PodeRetro = 1 THEN 'MOTIVO' ELSE 'BLOQUEIO' END,
               N'Parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N': ' + FIN.fn_FIN_Data_Recusa('VENCIMENTO', x.DT_VENCIMENTO), 'parcelas'
        FROM #P x
        WHERE x.MUDOU = 1 AND FIN.fn_FIN_Data_Recusa('VENCIMENTO', x.DT_VENCIMENTO) <> N''
        ORDER BY x.NUMERO;

        -- data a confirmar (dentro do permitido, mas distante de hoje)
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_DATA_AVISO_DIAS'), 3);
        IF @MudouEmissao = 1 AND ABS(DATEDIFF(DAY, @Hoje, @DtEmissao)) > @N AND NOT EXISTS (SELECT 1 FROM #Regra WHERE CODIGO = 'DATA_EMISSAO')
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('DATA_CONFIRMAR', 'AVISO', N'Confirma a data de emissão ' + CONVERT(NVARCHAR(10), @DtEmissao, 103) + N'?', 'dtEmissao');
        IF NOT EXISTS (SELECT 1 FROM #Regra WHERE CODIGO IN ('DATA_VENCIMENTO', 'DATA_CONFIRMAR'))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'DATA_CONFIRMAR', 'AVISO',
                   N'Confirma o vencimento ' + CONVERT(NVARCHAR(10), x.DT_VENCIMENTO, 103) + N' (parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N', já passado)?', 'parcelas'
            FROM #P x
            WHERE x.MUDOU = 1 AND x.DT_VENCIMENTO < DATEADD(DAY, -@N, @Hoje)
            ORDER BY x.NUMERO;

        -- vencimento antes da emissão
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_VENC_ANTES_EMISSAO');
        IF @Nivel <> 'NAO'
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT TOP 1 'VENC_ANTES_EMISSAO', @Nivel,
                   N'A parcela ' + CONVERT(NVARCHAR(5), x.NUMERO) + N' vence em ' + CONVERT(NVARCHAR(10), x.DT_VENCIMENTO, 103)
                   + N', antes da emissão (' + CONVERT(NVARCHAR(10), @DtEmissao, 103) + N').', 'parcelas'
            FROM #P x
            WHERE (x.MUDOU = 1 OR @MudouEmissao = 1) AND x.DT_VENCIMENTO < @DtEmissao
            ORDER BY x.NUMERO;

        -- competência distante da emissão
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_COMPETENCIA_DISTANTE');
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_COMPETENCIA_MESES'), 3);
        SET @Meses = ABS(DATEDIFF(MONTH, @DtEmissao, @DtCompetencia));
        IF @Nivel <> 'NAO' AND (@MudouEmissao = 1 OR @MudouCompetencia = 1) AND @Meses > @N
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('COMPETENCIA_DISTANTE', @Nivel,
                    N'A competência ' + RIGHT('0' + CONVERT(NVARCHAR(2), MONTH(@DtCompetencia)), 2) + N'/' + CONVERT(NVARCHAR(4), YEAR(@DtCompetencia))
                    + N' está a ' + CONVERT(NVARCHAR(5), @Meses) + N' meses da emissão.', 'dtCompetencia');

        -- mesmo parceiro e mesmo documento (só documento com número)
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO');
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL AND @Documento LIKE N'%[0-9]%' AND (@MudouDocumento = 1 OR @MudouPessoa = 1)
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT TOP 1 'DUPLIC_DOCUMENTO', @Nivel,
                   N'O documento ' + l.DOCUMENTO + N' deste parceiro já foi lançado (nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO)
                   + N', emissão ' + CONVERT(NVARCHAR(10), l.DT_EMISSAO, 103) + N', ' + SIS.fn_SIS_Formatar_Moeda(l.VALOR_TOTAL) + N').',
                   l.ID_LANCAMENTO, 'documento'
            FROM FIN.Lancamento l WITH (NOLOCK)
            WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
              AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
            ORDER BY l.DT_EMISSAO DESC, l.ID_LANCAMENTO DESC;

        -- possível duplicidade: mesmo parceiro, mesmo valor de parcela, vencimento próximo
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_VALOR');
        SET @N = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_DUPLIC_VALOR_DIAS'), 5);
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, ID_REFERENCIA, CAMPO)
            SELECT TOP 1 'DUPLIC_VALOR', @Nivel,
                   N'Possível duplicidade: o lançamento nº ' + CONVERT(NVARCHAR(20), l.ID_LANCAMENTO) + N' deste parceiro tem parcela de '
                   + SIS.fn_SIS_Formatar_Moeda(p.VALOR) + N' com vencimento em ' + CONVERT(NVARCHAR(10), p.DT_VENCIMENTO, 103) + N'.',
                   l.ID_LANCAMENTO, 'parcelas'
            FROM #P x
            INNER JOIN FIN.Parcela p    WITH (NOLOCK) ON p.VALOR = x.VALOR AND p.SITUACAO <> 'CANCELADA'
                                                     AND p.DT_VENCIMENTO BETWEEN DATEADD(DAY, -@N, x.DT_VENCIMENTO) AND DATEADD(DAY, @N, x.DT_VENCIMENTO)
            INNER JOIN FIN.Lancamento l WITH (NOLOCK) ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE (x.MUDOU = 1 OR @MudouPessoa = 1)
              AND l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
              AND NOT EXISTS (SELECT 1 FROM #Regra r WHERE r.CODIGO = 'DUPLIC_DOCUMENTO' AND r.ID_REFERENCIA = l.ID_LANCAMENTO)
            ORDER BY ABS(DATEDIFF(DAY, x.DT_VENCIMENTO, p.DT_VENCIMENTO)), l.ID_LANCAMENTO DESC;

        -- R27c: valor mudado à mão em parcela já reajustada (o valor do contrato não acompanha)
        IF @Novo = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'PARCELA_REAJUSTADA', 'AVISO',
                   CASE WHEN r.QTD = 1 THEN N'A parcela ' + CONVERT(NVARCHAR(5), r.NUMERO) + N' já foi reajustada. O valor novo vale só até o próximo reajuste, que volta'
                        ELSE CONVERT(NVARCHAR(5), r.QTD) + N' parcelas já foram reajustadas. Os valores novos valem só até o próximo reajuste, que volta' END
                   + N' à conta do valor do contrato. Para mudar de vez, use o botão "Dados de reajuste", na aba Parcelas, e corrija o valor do contrato.', 'parcelas'
            FROM (SELECT COUNT(*) AS QTD, MIN(x.NUMERO) AS NUMERO
                  FROM #P x
                  INNER JOIN FIN.Parcela p          ON p.ID_PARCELA = x.ID_PARCELA
                  INNER JOIN FIN.Parcela_Reajuste d ON d.ID_PARCELA = p.ID_PARCELA
                  WHERE d.SOFRE_REAJUSTE = 1 AND p.VALOR <> x.VALOR
                    AND (d.ULTIMO_MES_INDICE IS NOT NULL OR d.VALOR_BASE <> p.VALOR)) r
            WHERE r.QTD > 0;

        -- B5b: valor mudado em parcela com boleto feito no site do Sicredi (só avisa)
        IF @Novo = 0
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'BOLETO_SITE_VALOR', 'AVISO',
                   CASE WHEN r.QTD = 1 THEN N'A parcela ' + CONVERT(NVARCHAR(5), r.NUMERO) + N' tem boleto feito no site do Sicredi, e o boleto fica com o valor antigo.'
                        ELSE CONVERT(NVARCHAR(5), r.QTD) + N' parcelas têm boleto feito no site do Sicredi, e os boletos ficam com o valor antigo.' END
                   + N' Acerte também no site do banco.', 'parcelas'
            FROM (SELECT COUNT(*) AS QTD, MIN(x.NUMERO) AS NUMERO
                  FROM #P x
                  INNER JOIN FIN.Parcela p      ON p.ID_PARCELA = x.ID_PARCELA
                  INNER JOIN COBR.Boleto_Site s ON s.ID_PARCELA = p.ID_PARCELA AND s.ATIVO = 1
                  WHERE p.VALOR <> x.VALOR AND x.VALOR - p.VALOR_BAIXADO <> s.VALOR) r
            WHERE r.QTD > 0;

        -- valor fora do padrão (média do mesmo parceiro e conta do plano)
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_VALOR_FORA_PADRAO');
        IF @Nivel <> 'NAO' AND @IdPessoa IS NOT NULL AND @IdPlanoConta IS NOT NULL AND (@MudouValor = 1 OR @MudouPessoa = 1 OR @MudouPlano = 1)
        BEGIN
            SET @V     = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_VALOR_FORA_PADRAO_VEZES'), 3);
            SET @N     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_VALOR_FORA_PADRAO_MIN_HIST'), 3);
            SET @Meses = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_VALOR_FORA_PADRAO_MESES'), 12);
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'VALOR_FORA_PADRAO', @Nivel,
                   N'O valor ' + SIS.fn_SIS_Formatar_Moeda(@ValorTotal) + N' é ' + CONVERT(NVARCHAR(20), CAST(ROUND(@ValorTotal / NULLIF(h.MEDIA, 0), 1) AS DECIMAL(18,1)))
                   + N' vezes a média (' + SIS.fn_SIS_Formatar_Moeda(CAST(h.MEDIA AS DECIMAL(18,2))) + N') dos últimos ' + CONVERT(NVARCHAR(10), h.QTD)
                   + N' lançamentos deste parceiro nesta conta.', 'valorTotal'
            FROM (SELECT COUNT(*) AS QTD, AVG(l.VALOR_TOTAL) AS MEDIA
                  FROM FIN.Lancamento l WITH (NOLOCK)
                  WHERE l.ID_PESSOA = @IdPessoa AND l.ID_PLANO_CONTA = @IdPlanoConta AND l.TIPO = @Tipo
                    AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0)
                    AND l.DT_EMISSAO >= DATEADD(MONTH, -@Meses, @DtEmissao)
                    AND l.DT_EMISSAO <= @DtEmissao) h
            WHERE h.QTD >= @N AND h.MEDIA > 0 AND @ValorTotal > h.MEDIA * @V;
        END;

        -- parceiro sem o tipo Fornecedor / Cliente
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_PARCEIRO');
        IF @Nivel <> 'NAO' AND @MudouPessoa = 1 AND @MarcarTipoParceiro = 0
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0)))
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            VALUES ('TIPO_PARCEIRO', @Nivel, N'O parceiro não está marcado como ' + CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END + N'.', 'idPessoa');

        -- conta de receita no a pagar, ou de despesa no a receber
        SET @Nivel = FIN.fn_FIN_Regra_Nivel('FIN_REGRA_TIPO_CONTA');
        IF @Nivel <> 'NAO' AND @MudouPlano = 1
            INSERT INTO #Regra (CODIGO, NIVEL, MENSAGEM, CAMPO)
            SELECT 'TIPO_CONTA', @Nivel,
                   N'A conta ' + CONVERT(NVARCHAR(12), v.CODIGO) + N' - ' + v.DESCRICAO + N' é de ' + CASE v.TIPO WHEN 'RECEITA' THEN N'receita' ELSE N'despesa' END
                   + N' e o lançamento é a ' + CASE @Tipo WHEN 'P' THEN N'pagar.' ELSE N'receber.' END, 'idPlanoConta'
            FROM CAD.vw_CAD_Plano_Conta v
            WHERE v.ID_PLANO_CONTA = @IdPlanoConta AND ((@Tipo = 'P' AND v.TIPO = 'RECEITA') OR (@Tipo = 'R' AND v.TIPO = 'DESPESA'));

        ---------------------------------------------------------------------
        -- 5) Resultado das regras
        ---------------------------------------------------------------------
        SET @Avisos = ISNULL((SELECT r.CODIGO AS codigo, r.NIVEL AS nivel, r.MENSAGEM AS mensagem, r.ID_REFERENCIA AS idReferencia, r.CAMPO AS campo
                              FROM #Regra r
                              ORDER BY CASE r.NIVEL WHEN 'BLOQUEIO' THEN 0 WHEN 'MOTIVO' THEN 1 ELSE 2 END, r.ORDEM
                              FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        IF EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'BLOQUEIO')
        BEGIN
            SELECT TOP 1 @Recusa = r.MENSAGEM FROM #Regra r WHERE r.NIVEL = 'BLOQUEIO' ORDER BY r.ORDEM;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
                   CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF (EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@MotivoRetroativo) < 5)
           OR EXISTS (SELECT 1 FROM #Regra r WHERE r.NIVEL = 'AVISO'
                        AND NOT EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = r.CODIGO))
            SET @Pendente = 1;

        IF @SomenteConferir = 1 OR @Pendente = 1
        BEGIN
            SELECT CAST(CASE WHEN @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(CASE WHEN @Pendente = 0 THEN N'Nada a confirmar.'
                             WHEN EXISTS (SELECT 1 FROM #Regra WHERE NIVEL = 'MOTIVO') AND LEN(@MotivoRetroativo) < 5
                                  THEN N'Data fora da trava de datas: informe o motivo para gravar.'
                             ELSE N'Confira os avisos antes de gravar.' END AS NVARCHAR(400)) AS MENSAGEM,
                   @IdLancamento AS ID, @Pendente AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        ---------------------------------------------------------------------
        -- 6) Gravação
        ---------------------------------------------------------------------
        SET @Usuario = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @N = (SELECT COUNT(*) FROM #P);
        SELECT @IdTipoMarcar = t.ID_PARCEIRO_TIPO FROM CAD.Parceiro_Tipo t WHERE t.CODIGO = CASE @Tipo WHEN 'P' THEN 'FORNECEDOR' ELSE 'CLIENTE' END;
        SELECT @IdTipoNA = t.ID_PARCEIRO_TIPO FROM CAD.Parceiro_Tipo t WHERE t.CODIGO = 'NA';

        SET @EtapaAtual = 'Gravação';
        BEGIN TRANSACTION;

        -- duplicidade de documento conferida de novo com trava (regra 22)
        IF FIN.fn_FIN_Regra_Nivel('FIN_REGRA_DUPLIC_DOCUMENTO') = 'BLOQUEIO' AND @IdPessoa IS NOT NULL AND @Documento LIKE N'%[0-9]%'
           AND (@MudouDocumento = 1 OR @MudouPessoa = 1)
           AND EXISTS (SELECT 1 FROM FIN.Lancamento l WITH (UPDLOCK, HOLDLOCK)
                       WHERE l.ID_PESSOA = @IdPessoa AND l.TIPO = @Tipo AND l.DOCUMENTO = @Documento
                         AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND l.ID_LANCAMENTO <> ISNULL(@IdLancamento, 0))
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Este documento deste parceiro acabou de ser lançado por outra pessoa.' AS NVARCHAR(400)) AS MENSAGEM,
                   @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
            RETURN;
        END;

        IF @Novo = 1
        BEGIN
            INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, ID_HISTORICO_PADRAO, DOCUMENTO,
                                        DT_EMISSAO, DT_COMPETENCIA, HISTORICO, OBSERVACAO, VALOR_TOTAL, ORIGEM, SITUACAO, PREVISAO,
                                        INTEGRACAO, USUARIO_CRIACAO)
            VALUES (@Tipo, @IdEmpresa, @IdCentroCusto, @IdPessoa, @IdPlanoConta, @IdHistoricoPadrao, ISNULL(@Documento, N''),
                    @DtEmissao, @DtCompetencia, ISNULL(@Historico, N''), ISNULL(@Observacao, N''), ISNULL(@ValorTotal, 0), 'MANUAL', 'ATIVO',
                    ISNULL(@Previsao, 0), ISNULL(@Integracao, 'COMPLETA'), ISNULL(@Usuario, N'sistema'));
            SET @IdLancamento = SCOPE_IDENTITY();
        END
        ELSE
            UPDATE l
               SET l.ID_EMPRESA = @IdEmpresa, l.ID_CENTRO_CUSTO = @IdCentroCusto, l.ID_PESSOA = @IdPessoa, l.ID_PLANO_CONTA = @IdPlanoConta,
                   l.ID_HISTORICO_PADRAO = @IdHistoricoPadrao, l.DOCUMENTO = ISNULL(@Documento, N''), l.DT_EMISSAO = @DtEmissao,
                   l.DT_COMPETENCIA = @DtCompetencia, l.HISTORICO = ISNULL(@Historico, N''), l.OBSERVACAO = ISNULL(@Observacao, N''),
                   l.VALOR_TOTAL = ISNULL(@ValorTotal, 0), l.PREVISAO = ISNULL(@Previsao, 0), l.INTEGRACAO = ISNULL(@Integracao, 'COMPLETA'),
                   l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l
            WHERE l.ID_LANCAMENTO = @IdLancamento;

        -- R27a: dados de reajuste. A parcela que sai leva os dela; na que fica, nº, total e valor do
        -- contrato que eram os da parcela acompanham a mudança, enquanto não houve reajuste
        DELETE r
        FROM FIN.Parcela_Reajuste r
        INNER JOIN FIN.Parcela p ON p.ID_PARCELA = r.ID_PARCELA
        WHERE p.ID_LANCAMENTO = @IdLancamento
          AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA)
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA);

        UPDATE r
           SET r.NUMERO_PARCELA = CASE WHEN c.MESMO_NUMERO = 1 THEN x.NUMERO ELSE r.NUMERO_PARCELA END,
               r.QTD_PARCELAS   = CASE WHEN c.MESMO_NUMERO = 1 THEN @N ELSE r.QTD_PARCELAS END,
               r.VALOR_BASE     = CASE WHEN c.MESMO_VALOR = 1 THEN x.VALOR ELSE r.VALOR_BASE END,
               r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela_Reajuste r
        INNER JOIN FIN.Parcela p ON p.ID_PARCELA = r.ID_PARCELA
        INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA
        CROSS APPLY (SELECT CASE WHEN r.NUMERO_PARCELA = p.NUMERO AND r.QTD_PARCELAS = p.QTD_PARCELAS THEN 1 ELSE 0 END AS MESMO_NUMERO,
                            CASE WHEN r.VALOR_BASE = p.VALOR THEN 1 ELSE 0 END AS MESMO_VALOR) c
        WHERE r.ULTIMO_MES_INDICE IS NULL
          AND ((c.MESMO_NUMERO = 1 AND (p.NUMERO <> x.NUMERO OR p.QTD_PARCELAS <> @N)) OR (c.MESMO_VALOR = 1 AND p.VALOR <> x.VALOR));

        -- parcelas: retira as que saíram (sem baixa), acerta as que ficaram, inclui as novas
        DELETE p
        FROM FIN.Parcela p
        WHERE p.ID_LANCAMENTO = @IdLancamento
          AND NOT EXISTS (SELECT 1 FROM #P x WHERE x.ID_PARCELA = p.ID_PARCELA)
          AND NOT EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_PARCELA = p.ID_PARCELA);

        UPDATE p
           SET p.NUMERO = x.NUMERO, p.QTD_PARCELAS = @N, p.DT_VENCIMENTO = x.DT_VENCIMENTO, p.VALOR = x.VALOR,
               p.ID_CONTA_PREVISTA = x.ID_CONTA_PREVISTA,
               p.SITUACAO = CASE WHEN p.SITUACAO = 'CANCELADA' THEN p.SITUACAO
                                 WHEN p.VALOR_BAIXADO = 0 THEN 'ABERTA'
                                 WHEN p.VALOR_BAIXADO >= x.VALOR THEN 'PAGA' ELSE 'PARCIAL' END,
               p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Parcela p
        INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA
        WHERE p.NUMERO <> x.NUMERO OR p.QTD_PARCELAS <> @N OR p.DT_VENCIMENTO <> x.DT_VENCIMENTO OR p.VALOR <> x.VALOR
           OR ISNULL(p.ID_CONTA_PREVISTA, 0) <> ISNULL(x.ID_CONTA_PREVISTA, 0);

        INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR, SITUACAO, ID_CONTA_PREVISTA, USUARIO_CRIACAO)
        SELECT @IdLancamento, ISNULL(x.NUMERO, 1), @N, x.DT_VENCIMENTO, ISNULL(x.VALOR, 0), 'ABERTA', x.ID_CONTA_PREVISTA, ISNULL(@Usuario, N'sistema')
        FROM #P x
        WHERE x.ID_PARCELA IS NULL;

        -- marcar o tipo Fornecedor / Cliente no parceiro (resposta ao aviso)
        IF @MarcarTipoParceiro = 1 AND @IdPessoa IS NOT NULL AND @IdTipoMarcar IS NOT NULL
           AND EXISTS (SELECT 1 FROM CAD.Pessoa p WHERE p.ID_PESSOA = @IdPessoa AND ((@Tipo = 'P' AND p.FORNECEDOR = 0) OR (@Tipo = 'R' AND p.CLIENTE = 0)))
        BEGIN
            UPDATE pt SET pt.ATIVO = 1, pt.DT_ALTERACAO = SYSDATETIME(), pt.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa_Tipo pt
            WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoMarcar AND pt.ATIVO = 0;

            INSERT INTO CAD.Pessoa_Tipo (ID_PESSOA, ID_PARCEIRO_TIPO, ATIVO, USUARIO_CRIACAO)
            SELECT @IdPessoa, @IdTipoMarcar, 1, ISNULL(@Usuario, N'sistema')
            WHERE NOT EXISTS (SELECT 1 FROM CAD.Pessoa_Tipo pt WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoMarcar);

            UPDATE pt SET pt.ATIVO = 0, pt.DT_ALTERACAO = SYSDATETIME(), pt.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa_Tipo pt
            WHERE pt.ID_PESSOA = @IdPessoa AND pt.ID_PARCEIRO_TIPO = @IdTipoNA AND pt.ATIVO = 1;

            UPDATE p
               SET p.FORNECEDOR = CASE WHEN @Tipo = 'P' THEN 1 ELSE p.FORNECEDOR END,
                   p.CLIENTE    = CASE WHEN @Tipo = 'R' THEN 1 ELSE p.CLIENTE END,
                   p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM CAD.Pessoa p
            WHERE p.ID_PESSOA = @IdPessoa;

            INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_USUARIO, USUARIO_CRIACAO)
            VALUES (N'FIN.Lancamento', @IdLancamento, 'TIPO_PARCEIRO', 'AVISO',
                    N'Tipo ' + CASE @Tipo WHEN 'P' THEN N'Fornecedor' ELSE N'Cliente' END + N' marcado no parceiro.', N'', @IdUsuario, ISNULL(@Usuario, N'sistema'));
        END;

        -- avisos confirmados e motivo da trava de datas
        INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
        SELECT N'FIN.Lancamento', @IdLancamento, r.CODIGO, r.NIVEL, r.MENSAGEM,
               CASE WHEN r.NIVEL = 'MOTIVO' THEN ISNULL(@MotivoRetroativo, N'') ELSE N'' END, r.ID_REFERENCIA, @IdUsuario, ISNULL(@Usuario, N'sistema')
        FROM #Regra r
        WHERE r.NIVEL IN ('AVISO', 'MOTIVO');

        -- P02b2: mês gerado por ocorrência mensal com valor ou vencimento mudado à mão
        -- deixa de ser atualizado pelo "Atualiza valor" (decisão do Celso, 05/12/2026)
        IF @Novo = 0
            UPDATE g
               SET g.ALTERADO_MANUAL = 1, g.DT_ALTERACAO = SYSDATETIME(), g.USUARIO_ALTERACAO = ISNULL(@Usuario, N'sistema')
            FROM FIN.Ocorrencia_Geracao g
            WHERE g.ID_LANCAMENTO = @IdLancamento
              AND g.SITUACAO = 'ATIVA'
              AND g.ALTERADO_MANUAL = 0
              AND (   (SELECT COUNT(*) FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA') <> 1
                   OR EXISTS (SELECT 1 FROM FIN.Parcela p
                              WHERE p.ID_LANCAMENTO = g.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA'
                                AND (p.VALOR <> g.VALOR_GERADO OR p.DT_VENCIMENTO <> g.DT_VENCIMENTO_GERADO)));

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(N'Lançamento gravado.' AS NVARCHAR(400)) AS MENSAGEM, @IdLancamento AS ID,
               CAST(0 AS BIT) AS PENDENTE, CAST(@Avisos AS NVARCHAR(MAX)) AS AVISOS;

        DROP TABLE IF EXISTS #P;
        DROP TABLE IF EXISTS #Regra;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
            DROP TABLE IF EXISTS #Regra;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar o lançamento. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               @IdLancamento AS ID, CAST(0 AS BIT) AS PENDENTE, CAST(N'[]' AS NVARCHAR(MAX)) AS AVISOS;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Aplicar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Aplicar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Reajuste das parcelas de venda pelo índice de um mês (P33a2,
                pedido da Renata de 06/12/2026; contrato, cláusula 7ª):
                  valor novo = VALOR_BASE × fator, fator = número-índice do mês
                  (CAD.Indice_Valor) ÷ número-índice da data-base da parcela
                  (FIN.Parcela_Reajuste), com FIN_REAJUSTE_CASAS_FATOR casas
                  (fábrica 8) e o valor em 2 casas.
                Quais parcelas: as de FIN.Parcela_Reajuste do índice, que
                sofrem reajuste, ABERTAS, de lançamento ativo, que vencem a
                partir de VENCIMENTO_DE = 1º dia do mês do índice +
                FIN_REAJUSTE_MESES_APOS_INDICE meses (fábrica 2: o INCC-M de
                novembro, aplicado em dezembro, reajusta a partir de janeiro);
                com FIN_REAJUSTE_VENCIDAS = S também as vencidas antes disso
                (como o Access faz; pergunta 4 do questionário). @IdEmpresa
                limita a uma empresa.
                Ficam de fora, com o motivo (SITUACAO FORA): parcela com baixa
                parcial em dinheiro (v1.2, P48: a parcela só com crédito
                abatido, baixa de abatimento sem dinheiro, É reajustada: o valor
                da parcela do contrato muda e o crédito continua abatendo;
                fica de fora só se o valor novo não passar do crédito), mês do lançamento fechado (conta contábil), data-base
                depois do mês do índice. IGUAL: o valor não muda.
                Recusa: mês do índice sem número cadastrado; o mesmo índice e
                mês já aplicado (desfaça antes); índice de um mês anterior a
                outro já aplicado; nada a reajustar.
                @SomenteConferir = 1 (padrão): só a prévia. Gravação: as OK de
                uma vez (tudo ou nada), num lote REAJUSTE; grava FIN.Reajuste e
                os itens, muda o valor da parcela e do lançamento e o último mês
                e fator da FIN.Parcela_Reajuste.
                Permissão: GERAR na tela FIN_REAJUSTE.
                Devolve a lista (uma linha por parcela; sem @SemResultado) e
                @Sucesso, @Mensagem, @IdReajuste, @QtdReajustadas em OUTPUT.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a2).
    v1.1 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).
    v1.2 (14/12/2026) - P44d / P48 (Orival e Vanessa, regra confirmada pela
                        Renata com a parcela 32: contrato 10.416,69 × 1,0682 =
                        11.126,95, crédito 6.443,73, saldo 4.683,22): parcela
                        PARCIAL só com abatimento entra no reajuste.
    v1.3 (22/12/2026) - B1c (P16): parcela com boleto ativo fica de fora, com o
                        motivo na lista.
    v1.4 (23/12/2026) - B5b (regra 5, decisão do Celso): parcela com boleto feito
                        no site do Sicredi é reajustada, com aviso na MENSAGEM da
                        linha (primeiras da lista) e a quantidade na mensagem geral.

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = 2, @MesIndice = '2026-11-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Aplicar]
    @IdUsuario        INT,
    @MesIndice        DATE,
    @IdIndice         INT           = NULL,
    @IdEmpresa        INT           = NULL,
    @SomenteConferir  BIT           = 1,
    @SemResultado     BIT           = 0,
    @Sucesso          BIT           = NULL OUTPUT,
    @Mensagem         NVARCHAR(400) = NULL OUTPUT,
    @IdReajuste       INT           = NULL OUTPUT,
    @QtdReajustadas   INT           = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Aplicar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Numero DECIMAL(18,6), @CodIndice VARCHAR(20), @VencDe DATE, @Vencidas BIT, @Casas INT, @MesesApos INT, @IdLote BIGINT, @Nulo BIGINT, @Trava INT;
    DECLARE @DescLote NVARCHAR(400), @AvisoSite NVARCHAR(200) = N'';

    SELECT @Sucesso = 0, @Mensagem = N'', @IdReajuste = NULL, @QtdReajustadas = 0;
    DROP TABLE IF EXISTS #P;
    CREATE TABLE #P (ID_PARCELA BIGINT PRIMARY KEY, ID_LANCAMENTO BIGINT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), OBRA NVARCHAR(200), UNIDADE NVARCHAR(200),
                     CLIENTE NVARCHAR(200), TIPO_PARCELA NVARCHAR(30), NUMERO SMALLINT, QTD SMALLINT, DT_VENCIMENTO DATE, VALOR_BASE DECIMAL(18,2),
                     MES_BASE DATE, NUMERO_BASE DECIMAL(18,6), FATOR DECIMAL(18,8), VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2),
                     SITUACAO VARCHAR(6) NOT NULL DEFAULT ('OK'), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), SIT_PARCELA VARCHAR(10),
                     ULTIMO_MES DATE, ULTIMO_FATOR DECIMAL(18,8), DT_ULTIMO DATETIME2(0));

    BEGIN TRY
        SET @MesIndice = DATEFROMPARTS(YEAR(@MesIndice), MONTH(@MesIndice), 1);
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @IdIndice = ISNULL(@IdIndice, (SELECT i.ID_INDICE FROM CAD.Indice i WHERE i.CODIGO = 'INCC-M'));
        SELECT @CodIndice = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice;
        SELECT @Numero = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesIndice;
        SET @Casas     = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        SET @MesesApos = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 2);
        SET @Vencidas  = CASE WHEN UPPER(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('FIN_REAJUSTE_VENCIDAS'), N'N')))) = N'S' THEN 1 ELSE 0 END;
        IF @Casas NOT BETWEEN 4 AND 10 SET @Casas = 8;
        IF @MesesApos NOT BETWEEN 0 AND 6 SET @MesesApos = 2;
        SET @VencDe = DATEADD(MONTH, @MesesApos, @MesIndice);

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'GERAR') = 0
            SET @Mensagem = N'Você não tem permissão para reajustar as parcelas.';
        ELSE IF @CodIndice IS NULL
            SET @Mensagem = N'Índice não encontrado.';
        ELSE IF @Numero IS NULL
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' ainda não foi cadastrado (Cadastros › Índices de reajuste).';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE = @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' já foi aplicado. Para refazer, desfaça o reajuste antes.';
        ELSE IF EXISTS (SELECT 1 FROM FIN.Reajuste r WHERE r.ID_INDICE = @IdIndice AND r.MES_INDICE > @MesIndice AND r.SITUACAO = 'APLICADO'
                          AND (r.ID_EMPRESA IS NULL OR @IdEmpresa IS NULL OR r.ID_EMPRESA = @IdEmpresa))
            SET @Mensagem = N'Já existe reajuste com um mês mais novo do ' + @CodIndice + N'. Não dá para aplicar um índice mais antigo por cima.';

        IF @Mensagem = N''
        BEGIN
            SET @EtapaAtual = 'Seleção';
            INSERT INTO #P (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, EMPRESA, OBRA, UNIDADE, CLIENTE, TIPO_PARCELA, NUMERO, QTD, DT_VENCIMENTO,
                            VALOR_BASE, MES_BASE, NUMERO_BASE, VALOR_ANTES, SIT_PARCELA, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO)
            SELECT p.ID_PARCELA, l.ID_LANCAMENTO, l.ID_EMPRESA, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL),
                   ISNULL(NULLIF(va.OBRA, N''), ISNULL(CONVERT(NVARCHAR(20), c.CODIGO) + N' - ' + c.DESCRICAO, N'')),
                   ISNULL(va.IMOVEL, N''), ISNULL(NULLIF(va.CLIENTE, N''), ISNULL(pe.NOME, N'')),
                   r.TIPO_PARCELA, ISNULL(r.NUMERO_PARCELA, p.NUMERO), ISNULL(r.QTD_PARCELAS, p.QTD_PARCELAS), p.DT_VENCIMENTO,
                   r.VALOR_BASE, r.MES_BASE, r.NUMERO_INDICE_BASE, p.VALOR, p.SITUACAO, r.ULTIMO_MES_INDICE, r.ULTIMO_FATOR, r.DT_ULTIMO_REAJUSTE
            FROM FIN.Parcela_Reajuste r
            INNER JOIN FIN.Parcela p    ON p.ID_PARCELA = r.ID_PARCELA
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            INNER JOIN CAD.Empresa e    ON e.ID_EMPRESA = l.ID_EMPRESA
            LEFT JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            LEFT JOIN CAD.Pessoa pe     ON pe.ID_PESSOA = l.ID_PESSOA
            LEFT JOIN FIN.Lancamento_Venda_Access va ON va.ID_LANCAMENTO = l.ID_LANCAMENTO
            WHERE r.SOFRE_REAJUSTE = 1
              AND r.ID_INDICE = @IdIndice
              AND p.SITUACAO IN ('ABERTA', 'PARCIAL')
              AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL
              AND (p.DT_VENCIMENTO >= @VencDe OR @Vencidas = 1)
              AND (@IdEmpresa IS NULL OR l.ID_EMPRESA = @IdEmpresa);

            UPDATE #P
               SET FATOR = CAST(ROUND(@Numero / NUMERO_BASE, @Casas) AS DECIMAL(18,8));
            UPDATE #P
               SET VALOR_DEPOIS = CAST(ROUND(VALOR_BASE * FATOR, 2) AS DECIMAL(18,2));

            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Boleto ' + b.NOSSO_NUMERO_TEXTO + N' ativo: a parcela fica com o valor do boleto.'
            FROM #P x
            INNER JOIN COBR.Boleto b ON b.ID_PARCELA = x.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA');
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Parcela com baixa parcial: o valor não muda.'
            FROM #P x
            WHERE x.SITUACAO = 'OK' AND x.SIT_PARCELA = 'PARCIAL'
              AND EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(x.ID_PARCELA) v
                          INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                          WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0);
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Com o reajuste, o valor ficaria menor ou igual ao crédito já abatido.'
            FROM #P x
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = x.ID_PARCELA
            WHERE x.SITUACAO = 'OK' AND x.SIT_PARCELA = 'PARCIAL' AND x.VALOR_DEPOIS <= p.VALOR_BAIXADO;
            UPDATE #P SET SITUACAO = 'FORA', MENSAGEM = N'Data-base (' + RIGHT(CONVERT(NVARCHAR(10), MES_BASE, 103), 7) + N') depois do mês do índice.'
            WHERE SITUACAO = 'OK' AND MES_BASE > @MesIndice;
            UPDATE x SET x.SITUACAO = 'FORA', x.MENSAGEM = N'Mês ' + RIGHT(CONVERT(NVARCHAR(10), l.DT_COMPETENCIA, 103), 7) + N' fechado para a empresa (conta contábil).'
            FROM #P x
            INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = x.ID_LANCAMENTO
            INNER JOIN FIN.Mes_Fechado m ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
            INNER JOIN CAD.Plano_Conta pc ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
            WHERE x.SITUACAO = 'OK';
            UPDATE #P SET SITUACAO = 'IGUAL', MENSAGEM = N'O valor não muda.' WHERE SITUACAO = 'OK' AND VALOR_DEPOIS = VALOR_ANTES;

            -- B5b: o reajuste vale, mas o boleto feito no site do banco fica com o valor antigo
            UPDATE x SET x.MENSAGEM = N'Tem boleto feito no site do Sicredi, que fica com o valor antigo: acerte no site do banco.'
            FROM #P x
            INNER JOIN FIN.Parcela p      ON p.ID_PARCELA = x.ID_PARCELA
            INNER JOIN COBR.Boleto_Site s ON s.ID_PARCELA = x.ID_PARCELA AND s.ATIVO = 1
            WHERE x.SITUACAO = 'OK' AND x.VALOR_DEPOIS - p.VALOR_BAIXADO <> s.VALOR;
            IF EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'OK' AND MENSAGEM <> N'')
                SET @AvisoSite = N' Atenção: ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK' AND MENSAGEM <> N'') AS NVARCHAR(10))
                               + N' com boleto feito no site do Sicredi, que fica com o valor antigo.';

            IF NOT EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'OK')
                SELECT @Sucesso = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN 1 ELSE 0 END,
                       @Mensagem = CASE WHEN EXISTS (SELECT 1 FROM #P) THEN N'Nenhuma parcela muda de valor com este índice.'
                                        ELSE N'Nenhuma parcela de venda em aberto para reajustar a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N'.' END;
            ELSE IF @SomenteConferir = 1
                SELECT @Sucesso = 1,
                       @Mensagem = CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK') AS NVARCHAR(10)) + N' parcela(s) prontas para reajustar ('
                                 + FORMAT((SELECT SUM(VALOR_ANTES) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N' passam a '
                                 + FORMAT((SELECT SUM(VALOR_DEPOIS) FROM #P WHERE SITUACAO = 'OK'), 'N2', 'pt-BR') + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficam de fora' ELSE N'' END + N'.' + @AvisoSite;
        END;

        -- Gravação
        IF @Mensagem = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
            IF @Trava < 0
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Outro reajuste está em andamento. Tente de novo em alguns segundos.';
            END
            ELSE IF EXISTS (SELECT 1 FROM #P x INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = x.ID_PARCELA
                            WHERE x.SITUACAO = 'OK' AND (p.VALOR <> x.VALOR_ANTES OR p.SITUACAO <> x.SIT_PARCELA))
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT @Sucesso = 0, @Mensagem = N'Alguma parcela mudou enquanto a prévia estava aberta. Abra a prévia de novo.';
            END
            ELSE
            BEGIN
                SET @DescLote = N'Reajuste ' + @CodIndice + N' ' + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7)
                              + N' (vencimentos a partir de ' + CONVERT(NVARCHAR(10), @VencDe, 103) + N')';
                EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE', @Descricao = @DescLote,
                     @TabelaReferencia = N'FIN.Reajuste', @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

                INSERT INTO FIN.Reajuste (ID_INDICE, MES_INDICE, NUMERO_INDICE, VENCIMENTO_DE, INCLUI_VENCIDAS, ID_EMPRESA, QTD_PARCELAS, VALOR_ANTES, VALOR_DEPOIS, ID_LOTE, USUARIO_CRIACAO)
                SELECT @IdIndice, @MesIndice, @Numero, @VencDe, @Vencidas, @IdEmpresa, COUNT(*), SUM(VALOR_ANTES), SUM(VALOR_DEPOIS), @IdLote, @Usuario
                FROM #P WHERE SITUACAO = 'OK';
                SET @IdReajuste = SCOPE_IDENTITY();

                INSERT INTO FIN.Reajuste_Item (ID_REAJUSTE, ID_PARCELA, ID_LANCAMENTO, NUMERO_INDICE_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES_ANTES, ULTIMO_FATOR_ANTES, DT_ULTIMO_ANTES)
                SELECT @IdReajuste, ID_PARCELA, ID_LANCAMENTO, NUMERO_BASE, FATOR, VALOR_ANTES, VALOR_DEPOIS, ULTIMO_MES, ULTIMO_FATOR, DT_ULTIMO
                FROM #P WHERE SITUACAO = 'OK';

                UPDATE p SET p.VALOR = x.VALOR_DEPOIS, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela p INNER JOIN #P x ON x.ID_PARCELA = p.ID_PARCELA WHERE x.SITUACAO = 'OK';

                UPDATE l SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento l
                INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO IN (SELECT ID_LANCAMENTO FROM #P WHERE SITUACAO = 'OK') AND p.SITUACAO <> 'CANCELADA'
                            GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
                WHERE l.VALOR_TOTAL <> s.TOTAL;

                UPDATE r SET r.ULTIMO_MES_INDICE = @MesIndice, r.ULTIMO_FATOR = x.FATOR, r.DT_ULTIMO_REAJUSTE = SYSDATETIME(),
                             r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela_Reajuste r INNER JOIN #P x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.SITUACAO = 'OK';

                SET @QtdReajustadas = (SELECT COUNT(*) FROM #P WHERE SITUACAO = 'OK');
                EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdReajustadas;
                COMMIT TRANSACTION;

                SELECT @Sucesso = 1,
                       @Mensagem = CAST(@QtdReajustadas AS NVARCHAR(10)) + N' parcela(s) reajustada(s) com o ' + @CodIndice + N' de '
                                 + RIGHT(CONVERT(NVARCHAR(10), @MesIndice, 103), 7) + N' (reajuste nº ' + CAST(@IdReajuste AS NVARCHAR(10)) + N')'
                                 + CASE WHEN EXISTS (SELECT 1 FROM #P WHERE SITUACAO = 'FORA')
                                        THEN N'; ' + CAST((SELECT COUNT(*) FROM #P WHERE SITUACAO = 'FORA') AS NVARCHAR(10)) + N' ficaram de fora' ELSE N'' END + N'.' + @AvisoSite;
            END;
        END;

        IF ISNULL(@SemResultado, 0) = 0
            SELECT x.ID_PARCELA, x.ID_LANCAMENTO, x.ID_EMPRESA, x.EMPRESA, x.OBRA, x.UNIDADE, x.CLIENTE, x.TIPO_PARCELA, x.NUMERO, x.QTD, x.DT_VENCIMENTO,
                   x.VALOR_BASE, x.MES_BASE, x.NUMERO_BASE, x.FATOR, x.VALOR_ANTES, x.VALOR_DEPOIS, CAST(x.VALOR_DEPOIS - x.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
                   x.SITUACAO, x.MENSAGEM, @Numero AS NUMERO_INDICE, @VencDe AS VENCIMENTO_DE, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @IdReajuste AS ID_REAJUSTE
            FROM #P x
            ORDER BY CASE x.SITUACAO WHEN 'FORA' THEN 0 WHEN 'OK' THEN 1 ELSE 2 END, CASE WHEN x.SITUACAO = 'OK' AND x.MENSAGEM <> N'' THEN 0 ELSE 1 END, x.EMPRESA, x.OBRA, x.CLIENTE, x.DT_VENCIMENTO;
        DROP TABLE IF EXISTS #P;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Mensagem = N'Não foi possível reajustar as parcelas. O erro foi registrado para análise.', @IdReajuste = NULL, @QtdReajustadas = 0;
        IF ISNULL(@SemResultado, 0) = 0
            SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #P;
        END;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/FIN/FIN.FIN_Reajuste_Dados_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [FIN].[FIN_Reajuste_Dados_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Dados de reajuste das parcelas de uma venda lançada no SisCMJ
                (R27a, desenho aprovado em 23/12/2026): grava ou corrige a
                FIN.Parcela_Reajuste das parcelas de um lançamento a receber.
                @Parcelas: JSON [{"id":ID_PARCELA,"tipo":"Mensal",
                "valorContrato":1000.00,"numero":1,"total":36}]; só o id é
                obrigatório. NULL = todas as parcelas em aberto. O que não vem
                fica como já está gravado; sem dados gravados: tipo = começo do
                histórico, se reconhecer; valor do contrato = valor da parcela;
                nº e total = os da parcela. @TipoParcela vale para todas as que
                não trazem o próprio tipo.
                @SofreReajuste = 0: valor fixo, sem índice nem data-base.
                @AplicarUltimo = 1 (regra 2): atualiza na hora o valor com o
                último índice que o SisCMJ já aplicou (FIN.Reajuste do índice,
                da empresa ou de todas), com a mesma conta do reajuste: valor do
                contrato × fator. A coluna OFERECE_ATUALIZAR diz quando cabe.
                Regra 3 - o valor NÃO muda, mas os dados são gravados: parcela
                paga, com boleto ativo, com baixa parcial em dinheiro, de mês
                fechado (conta contábil), com crédito maior que o valor novo ou
                que vence antes do reajuste usado (o motivo vem em MENSAGEM).
                Regra 4 - corrigir parcela que o SisCMJ já reajustou pede
                @Motivo (PEDE_MOTIVO = 1). Tudo fica em FIN.Reajuste_Dados e
                desfaz pela FIN_Reajuste_Dados_Desfazer.
                Data-base: o número-índice vem de CAD.Indice_Valor; parcela que
                já tem o mesmo índice e mês mantém o número que já usava.
                @TotalPrevia: total de VALOR_DEPOIS que a pessoa viu na prévia;
                diferente = recusa (NULL não compara: a API deve mandar sempre).
                @SomenteConferir = 1 (padrão): só a prévia; a lista vem mesmo
                quando ainda falta um campo. Gravação: tudo ou nada, num lote
                REAJUSTE_DADOS.
                Permissão: GERAR na tela FIN_REAJUSTE (regra 1).
                Devolve uma linha por parcela, com as colunas gerais
                (SUCESSO_GERAL, MENSAGEM_GERAL...), ou uma linha só com
                ID_PARCELA nulo quando não há lista.
  Changelog:
    v1.0 (23/12/2026) - Criação (R27a).
    v1.1 (23/12/2026) - B5b (regra 5): avisa quando muda o valor de parcela com boleto
                        feito no site do Sicredi (MENSAGEM da linha e mensagem geral).

  Homologação (LOCAL):
    -- EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = 2, @IdLancamento = 1, @MesBase = '2026-10-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [FIN].[FIN_Reajuste_Dados_Gravar]
    @IdUsuario        INT,
    @IdLancamento     BIGINT,
    @SofreReajuste    BIT            = 1,
    @IdIndice         INT            = NULL,
    @MesBase          DATE           = NULL,
    @TipoParcela      NVARCHAR(30)   = NULL,
    @Parcelas         NVARCHAR(MAX)  = NULL,
    @AplicarUltimo    BIT            = 0,
    @Motivo           NVARCHAR(400)  = N'',
    @TotalPrevia      DECIMAL(18,2)  = NULL,
    @SomenteConferir  BIT            = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[FIN].[FIN_Reajuste_Dados_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Recusa NVARCHAR(400) = N'', @Mensagem NVARCHAR(400) = N'', @Sucesso BIT = 0, @SemLista BIT = 0, @AbriuTran BIT = 0, @Trava INT;
    DECLARE @TipoLanc CHAR(1), @SitLanc VARCHAR(10), @Excluido DATETIME2(0), @IdEmpresa INT, @Historico NVARCHAR(200), @TipoSugerido NVARCHAR(30) = N'', @MesFechado NVARCHAR(400) = N'';
    DECLARE @CodIndice VARCHAR(20), @NumeroBase DECIMAL(18,6), @Casas INT, @IdLote BIGINT, @Nulo BIGINT, @DescLote NVARCHAR(400);
    DECLARE @IdRj INT, @MesRj DATE, @NumeroRj DECIMAL(18,6), @VencDeRj DATE, @VencidasRj BIT;
    DECLARE @Oferece BIT = 0, @PedeMotivo BIT = 0, @TotalDepois DECIMAL(18,2), @QtdGravar INT = 0, @QtdValor INT = 0, @QtdTravadas INT = 0, @QtdSite INT = 0, @IdDados INT;

    DROP TABLE IF EXISTS #D;
    DROP TABLE IF EXISTS #J;
    CREATE TABLE #J (ID_PARCELA BIGINT NULL, TIPO NVARCHAR(100) NULL, VALOR_CONTRATO DECIMAL(18,2) NULL, NUMERO INT NULL, TOTAL INT NULL);
    CREATE TABLE #D (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, NUMERO SMALLINT, QTD_PARCELAS SMALLINT, DT_VENCIMENTO DATE, SIT_PARCELA VARCHAR(10), VALOR_BAIXADO DECIMAL(18,2),
                     VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2), VALOR_ULTIMO DECIMAL(18,2), FATOR DECIMAL(18,8),
                     TINHA BIT, aSOFRE BIT, aID_INDICE INT, aMES_BASE DATE, aNUMERO_BASE DECIMAL(18,6), aVALOR_BASE DECIMAL(18,2), aTIPO NVARCHAR(30), aNUMERO SMALLINT, aQTD SMALLINT,
                     aULTIMO_MES DATE, aULTIMO_FATOR DECIMAL(18,8), aDT_ULTIMO DATETIME2(0),
                     NUMERO_BASE DECIMAL(18,6), VALOR_BASE DECIMAL(18,2), TIPO NVARCHAR(30), NUM_CONTRATO INT, QTD_CONTRATO INT,
                     ACAO VARCHAR(8) NOT NULL DEFAULT ('IGUAL'), TRAVADA BIT NOT NULL DEFAULT (0), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''));

    BEGIN TRY
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @SofreReajuste   = ISNULL(@SofreReajuste, 1);
        SET @AplicarUltimo   = CASE WHEN @SofreReajuste = 1 THEN ISNULL(@AplicarUltimo, 0) ELSE 0 END;
        SET @Motivo          = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @TipoParcela     = NULLIF(FIN.fn_FIN_Tipo_Parcela_Nome(@TipoParcela, 'ARRUMADO'), N'');
        SET @MesBase         = CASE WHEN @SofreReajuste = 1 AND @MesBase IS NOT NULL THEN DATEFROMPARTS(YEAR(@MesBase), MONTH(@MesBase), 1) END;
        SET @Casas           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_CASAS_FATOR'), 8);
        IF @Casas NOT BETWEEN 4 AND 10 SET @Casas = 8;

        IF @SomenteConferir = 0
        BEGIN
            EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdUsuario;
            BEGIN TRANSACTION;
            SET @AbriuTran = 1;
            -- mesma trava do reajuste do mês: um não atravessa o outro
            EXEC @Trava = sys.sp_getapplock @Resource = N'FIN_REAJUSTE', @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 15000;
        END;

        ---------------------------------------------------------------------
        -- 1) Permissão, lançamento e lista de parcelas (sem isso não há prévia)
        ---------------------------------------------------------------------
        SELECT @TipoLanc = l.TIPO, @SitLanc = l.SITUACAO, @Excluido = l.DT_EXCLUSAO, @IdEmpresa = l.ID_EMPRESA, @Historico = l.HISTORICO
        FROM FIN.Lancamento l
        WHERE l.ID_LANCAMENTO = @IdLancamento;

        IF @Trava < 0
            SET @Recusa = N'Um reajuste está em andamento. Tente de novo em alguns segundos.';
        ELSE IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'GERAR') = 0
            SET @Recusa = N'Você não tem permissão para informar os dados de reajuste.';
        ELSE IF @TipoLanc IS NULL
            SET @Recusa = N'Lançamento não encontrado.';
        ELSE IF @TipoLanc <> 'R'
            SET @Recusa = N'Dados de reajuste só existem em contas a receber.';
        ELSE IF @SitLanc <> 'ATIVO' OR @Excluido IS NOT NULL
            SET @Recusa = N'O lançamento está cancelado ou na lixeira.';
        ELSE IF @Parcelas IS NOT NULL AND ISJSON(@Parcelas) = 0
            SET @Recusa = N'Lista de parcelas inválida: abra a ficha de novo.';

        IF @Recusa = N'' AND @Parcelas IS NOT NULL
        BEGIN
            INSERT INTO #J (ID_PARCELA, TIPO, VALOR_CONTRATO, NUMERO, TOTAL)
            SELECT j.id, NULLIF(LTRIM(RTRIM(j.tipo)), N''), j.valorContrato, j.numero, j.total
            FROM OPENJSON(@Parcelas) WITH (id BIGINT '$.id', tipo NVARCHAR(100) '$.tipo', valorContrato DECIMAL(18,2) '$.valorContrato', numero INT '$.numero', total INT '$.total') j;

            IF NOT EXISTS (SELECT 1 FROM #J)
                SET @Recusa = N'Marque pelo menos uma parcela.';
            ELSE IF EXISTS (SELECT 1 FROM #J j WHERE NOT EXISTS (SELECT 1 FROM FIN.Parcela p WHERE p.ID_PARCELA = j.ID_PARCELA AND p.ID_LANCAMENTO = @IdLancamento))
                SET @Recusa = N'Parcela de outro lançamento na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT j.ID_PARCELA FROM #J j GROUP BY j.ID_PARCELA HAVING COUNT(*) > 1)
                SET @Recusa = N'Parcela repetida na lista: abra a ficha de novo.';
            ELSE IF EXISTS (SELECT 1 FROM #J j INNER JOIN FIN.Parcela p ON p.ID_PARCELA = j.ID_PARCELA WHERE p.SITUACAO = 'CANCELADA')
                SET @Recusa = N'Parcela cancelada não recebe dados de reajuste.';
        END
        ELSE IF @Recusa = N''
        BEGIN
            INSERT INTO #J (ID_PARCELA)
            SELECT p.ID_PARCELA FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO IN ('ABERTA', 'PARCIAL');
            IF NOT EXISTS (SELECT 1 FROM #J)
                SET @Recusa = N'O lançamento não tem parcela em aberto. Marque as parcelas que devem receber os dados.';
        END;
        IF @Recusa <> N'' SET @SemLista = 1;

        ---------------------------------------------------------------------
        -- 2) O que cada parcela tem e o que vai ficar
        ---------------------------------------------------------------------
        IF @SemLista = 0
        BEGIN
            SET @EtapaAtual = 'Índice';
            IF @SofreReajuste = 1
            BEGIN
                SET @IdIndice = ISNULL(@IdIndice, (SELECT i.ID_INDICE FROM CAD.Indice i WHERE i.CODIGO = 'INCC-M'));
                SELECT @CodIndice = i.CODIGO FROM CAD.Indice i WHERE i.ID_INDICE = @IdIndice;
                SELECT @NumeroBase = v.NUMERO_INDICE FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @IdIndice AND v.MES = @MesBase;
                -- último índice que o SisCMJ aplicou para esta empresa, da data-base em diante (regra 2)
                SELECT TOP 1 @IdRj = r.ID_REAJUSTE, @MesRj = r.MES_INDICE, @NumeroRj = r.NUMERO_INDICE, @VencDeRj = r.VENCIMENTO_DE, @VencidasRj = r.INCLUI_VENCIDAS
                FROM FIN.Reajuste r
                WHERE r.ID_INDICE = @IdIndice AND r.SITUACAO = 'APLICADO' AND (r.ID_EMPRESA IS NULL OR r.ID_EMPRESA = @IdEmpresa) AND r.MES_INDICE >= @MesBase
                ORDER BY r.MES_INDICE DESC, r.ID_REAJUSTE DESC;
            END
            ELSE
                SET @IdIndice = NULL;

            -- "Mensal - Apto. 25 - ..." -> Mensal; o que não é um tipo conhecido fica em branco
            SET @TipoSugerido = FIN.fn_FIN_Tipo_Parcela_Nome(LEFT(LTRIM(LEFT(ISNULL(@Historico, N''), CHARINDEX(N' - ', ISNULL(@Historico, N'') + N' - ') - 1)), 30), 'ARRUMADO');
            IF NOT EXISTS (SELECT 1 FROM (VALUES (N'Reserva'), (N'Entrada'), (N'Sinal'), (N'Aporte'), (N'Mensal'), (N'Bimestral'), (N'Trimestral'), (N'Semestral'), (N'Anual'), (N'Chaves')) t (NOME)
                           WHERE @TipoSugerido = t.NOME OR (@TipoSugerido LIKE t.NOME + N' [0-9]%' AND @TipoSugerido NOT LIKE t.NOME + N' %[^0-9]%'))
                SET @TipoSugerido = N'';

            SELECT TOP 1 @MesFechado = N'Mês ' + RIGHT(CONVERT(NVARCHAR(10), l.DT_COMPETENCIA, 103), 7) + N' fechado para a empresa: o valor não muda.'
            FROM FIN.Lancamento l
            INNER JOIN FIN.Mes_Fechado m   ON m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1
            INNER JOIN CAD.Plano_Conta pc  ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA AND pc.CONTABIL = 1
            WHERE l.ID_LANCAMENTO = @IdLancamento
            ORDER BY m.MES;

            SET @EtapaAtual = 'Parcelas';
            IF @SomenteConferir = 0
                SELECT @Nulo = MAX(p.ID_PARCELA) FROM FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) WHERE p.ID_LANCAMENTO = @IdLancamento;
            SET @Nulo = NULL;

            INSERT INTO #D (ID_PARCELA, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, SIT_PARCELA, VALOR_BAIXADO, VALOR_ANTES, VALOR_DEPOIS, TINHA,
                            aSOFRE, aID_INDICE, aMES_BASE, aNUMERO_BASE, aVALOR_BASE, aTIPO, aNUMERO, aQTD, aULTIMO_MES, aULTIMO_FATOR, aDT_ULTIMO,
                            NUMERO_BASE, VALOR_BASE, TIPO, NUM_CONTRATO, QTD_CONTRATO)
            SELECT p.ID_PARCELA, p.NUMERO, p.QTD_PARCELAS, p.DT_VENCIMENTO, p.SITUACAO, p.VALOR_BAIXADO, p.VALOR, p.VALOR, CASE WHEN r.ID_PARCELA IS NULL THEN 0 ELSE 1 END,
                   r.SOFRE_REAJUSTE, r.ID_INDICE, r.MES_BASE, r.NUMERO_INDICE_BASE, r.VALOR_BASE, r.TIPO_PARCELA, r.NUMERO_PARCELA, r.QTD_PARCELAS, r.ULTIMO_MES_INDICE, r.ULTIMO_FATOR, r.DT_ULTIMO_REAJUSTE,
                   CASE WHEN @SofreReajuste = 0 THEN NULL WHEN r.ID_INDICE = @IdIndice AND r.MES_BASE = @MesBase AND r.NUMERO_INDICE_BASE > 0 THEN r.NUMERO_INDICE_BASE ELSE @NumeroBase END,
                   COALESCE(j.VALOR_CONTRATO, r.VALOR_BASE, p.VALOR),
                   COALESCE(NULLIF(FIN.fn_FIN_Tipo_Parcela_Nome(LEFT(j.TIPO, 30), 'ARRUMADO'), N''), @TipoParcela, NULLIF(r.TIPO_PARCELA, N''), @TipoSugerido),
                   COALESCE(j.NUMERO, r.NUMERO_PARCELA, p.NUMERO), COALESCE(j.TOTAL, r.QTD_PARCELAS, p.QTD_PARCELAS)
            FROM #J j
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = j.ID_PARCELA
            LEFT JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = p.ID_PARCELA;

            -- campos que faltam ou não fecham (a lista continua na tela)
            IF @SofreReajuste = 1 AND @CodIndice IS NULL
                SET @Recusa = N'Escolha o índice do reajuste.';
            ELSE IF @SofreReajuste = 1 AND @MesBase IS NULL
                SET @Recusa = N'Informe o mês da data-base.';
            ELSE IF EXISTS (SELECT 1 FROM #D WHERE ISNULL(VALOR_BASE, 0) <= 0)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), NUMERO) FROM #D WHERE ISNULL(VALOR_BASE, 0) <= 0 ORDER BY NUMERO) + N': informe o valor do contrato (maior que zero).';
            ELSE IF EXISTS (SELECT 1 FROM #D WHERE NUM_CONTRATO < 1 OR QTD_CONTRATO > 999 OR NUM_CONTRATO > QTD_CONTRATO)
                SET @Recusa = N'Parcela ' + (SELECT TOP 1 CONVERT(NVARCHAR(5), NUMERO) FROM #D WHERE NUM_CONTRATO < 1 OR QTD_CONTRATO > 999 OR NUM_CONTRATO > QTD_CONTRATO ORDER BY NUMERO)
                            + N': confira o nº e o total de parcelas (o nº vai de 1 até o total).';
            ELSE IF @SofreReajuste = 1 AND EXISTS (SELECT 1 FROM #D WHERE NUMERO_BASE IS NULL)
                SET @Recusa = N'O ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N' ainda não foi cadastrado (Cadastros › Índices de reajuste).';

            -- valor com o último índice aplicado e o que protege o valor (regras 2 e 3)
            IF @Recusa = N'' AND @IdRj IS NOT NULL
            BEGIN
                SET @EtapaAtual = 'Cálculo';
                UPDATE #D SET FATOR = CAST(ROUND(@NumeroRj / NULLIF(NUMERO_BASE, 0), @Casas) AS DECIMAL(18,8));
                UPDATE #D SET VALOR_ULTIMO = CAST(ROUND(VALOR_BASE * FATOR, 2) AS DECIMAL(18,2));

                UPDATE d
                   SET d.TRAVADA = 1, d.MENSAGEM = t.MOTIVO
                FROM #D d
                CROSS APPLY (SELECT CASE
                        WHEN d.SIT_PARCELA = 'PAGA' THEN N'Parcela já recebida: o valor não muda.'
                        WHEN EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_PARCELA = d.ID_PARCELA AND b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
                             THEN N'Parcela com boleto ativo: fica com o valor do boleto.'
                        WHEN EXISTS (SELECT 1 FROM FIN.fn_FIN_Parcela_Baixa_Viva(d.ID_PARCELA) v INNER JOIN FIN.Baixa b ON b.ID_BAIXA = v.ID_BAIXA
                                     WHERE b.VALOR_PRINCIPAL + b.JUROS + b.MULTA + b.CORRECAO - b.DESCONTO - b.ABATIMENTO <> 0)
                             THEN N'Parcela com baixa parcial: o valor não muda.'
                        WHEN d.VALOR_BAIXADO > 0 AND d.VALOR_ULTIMO <= d.VALOR_BAIXADO THEN N'O valor ficaria menor ou igual ao crédito já abatido.'
                        WHEN @MesFechado <> N'' THEN @MesFechado
                        WHEN d.DT_VENCIMENTO < @VencDeRj AND @VencidasRj = 0 THEN N'Vence antes de ' + CONVERT(NVARCHAR(10), @VencDeRj, 103) + N': o último reajuste não vale para ela.'
                        ELSE N'' END AS MOTIVO) t
                WHERE d.VALOR_ULTIMO <> d.VALOR_ANTES AND t.MOTIVO <> N'';

                IF EXISTS (SELECT 1 FROM #D WHERE TRAVADA = 0 AND VALOR_ULTIMO <> VALOR_ANTES)
                    SET @Oferece = 1;
                IF @AplicarUltimo = 1
                    UPDATE #D SET VALOR_DEPOIS = VALOR_ULTIMO WHERE TRAVADA = 0;
            END;

            UPDATE #D
               SET ACAO = CASE WHEN TINHA = 0 THEN 'INCLUIR'
                               WHEN aSOFRE <> @SofreReajuste OR ISNULL(aID_INDICE, 0) <> ISNULL(@IdIndice, 0) OR ISNULL(aMES_BASE, '19000101') <> ISNULL(@MesBase, '19000101')
                                    OR aVALOR_BASE <> VALOR_BASE OR aTIPO <> TIPO COLLATE Latin1_General_BIN2 OR ISNULL(aNUMERO, 0) <> ISNULL(NUM_CONTRATO, 0) OR ISNULL(aQTD, 0) <> ISNULL(QTD_CONTRATO, 0)
                                    OR VALOR_DEPOIS <> VALOR_ANTES THEN 'ALTERAR'
                               ELSE 'IGUAL' END;

            SELECT @QtdGravar   = ISNULL(SUM(CASE WHEN ACAO <> 'IGUAL' THEN 1 ELSE 0 END), 0),
                   @QtdValor    = ISNULL(SUM(CASE WHEN VALOR_DEPOIS <> VALOR_ANTES THEN 1 ELSE 0 END), 0),
                   @QtdTravadas = ISNULL(SUM(CASE WHEN TRAVADA = 1 AND @AplicarUltimo = 1 THEN 1 ELSE 0 END), 0),
                   @PedeMotivo  = ISNULL(MAX(CASE WHEN ACAO = 'ALTERAR' AND aDT_ULTIMO IS NOT NULL THEN 1 ELSE 0 END), 0),
                   @TotalDepois = SUM(VALOR_DEPOIS)
            FROM #D;

            -- B5b: o boleto feito no site do banco fica com o valor antigo (só avisa)
            UPDATE d SET d.MENSAGEM = N'Tem boleto feito no site do Sicredi, que fica com o valor antigo: acerte no site do banco.'
            FROM #D d
            INNER JOIN COBR.Boleto_Site s ON s.ID_PARCELA = d.ID_PARCELA AND s.ATIVO = 1
            WHERE d.VALOR_DEPOIS <> d.VALOR_ANTES AND d.VALOR_DEPOIS - d.VALOR_BAIXADO <> s.VALOR;
            SET @QtdSite = @@ROWCOUNT;

            IF @Recusa = N'' AND @QtdGravar = 0
                SET @Recusa = N'Nada mudou: as parcelas já têm estes dados.';
            ELSE IF @Recusa = N'' AND @SomenteConferir = 0 AND @TotalPrevia IS NOT NULL AND @TotalPrevia <> @TotalDepois
                SET @Recusa = N'Alguma parcela mudou enquanto a prévia estava aberta. Confira a prévia de novo.';
            ELSE IF @Recusa = N'' AND @SomenteConferir = 0 AND @PedeMotivo = 1 AND LEN(@Motivo) < 5
                SET @Recusa = N'Há parcela que já foi reajustada: informe o motivo da correção.';
        END;

        ---------------------------------------------------------------------
        -- 3) Gravação
        ---------------------------------------------------------------------
        IF @Recusa = N'' AND @SomenteConferir = 0
        BEGIN
            SET @EtapaAtual = 'Gravação';
            SET @DescLote = N'Dados de reajuste do lançamento nº ' + CONVERT(NVARCHAR(20), @IdLancamento)
                          + CASE WHEN @SofreReajuste = 1 THEN N' (' + @CodIndice + N', data-base ' + RIGHT(CONVERT(NVARCHAR(10), @MesBase, 103), 7) + N')' ELSE N' (valor fixo)' END;
            EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'REAJUSTE_DADOS', @Descricao = @DescLote,
                 @TabelaReferencia = N'FIN.Lancamento', @IdReferencia = @IdLancamento, @DefinirContexto = 1, @IdLote = @IdLote OUTPUT;

            INSERT INTO FIN.Reajuste_Dados (ID_LANCAMENTO, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, ID_REAJUSTE_USADO, QTD_PARCELAS, QTD_VALOR_MUDOU, VALOR_ANTES, VALOR_DEPOIS, MOTIVO, ID_LOTE, USUARIO_CRIACAO)
            SELECT @IdLancamento, @SofreReajuste, @IdIndice, @MesBase, CASE WHEN @QtdValor > 0 THEN @IdRj END, @QtdGravar, @QtdValor,
                   SUM(d.VALOR_ANTES), SUM(d.VALOR_DEPOIS), @Motivo, @IdLote, @Usuario
            FROM #D d WHERE d.ACAO <> 'IGUAL';
            SET @IdDados = SCOPE_IDENTITY();

            UPDATE r
               SET r.SOFRE_REAJUSTE = @SofreReajuste, r.ID_INDICE = @IdIndice, r.MES_BASE = @MesBase, r.NUMERO_INDICE_BASE = d.NUMERO_BASE,
                   r.VALOR_BASE = d.VALOR_BASE, r.TIPO_PARCELA = ISNULL(d.TIPO, N''), r.NUMERO_PARCELA = d.NUM_CONTRATO, r.QTD_PARCELAS = d.QTD_CONTRATO,
                   r.DT_ALTERACAO = SYSDATETIME(), r.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela_Reajuste r
            INNER JOIN #D d ON d.ID_PARCELA = r.ID_PARCELA
            WHERE d.ACAO = 'ALTERAR';

            INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, SOFRE_REAJUSTE, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS, OBSERVACAO, USUARIO_CRIACAO)
            SELECT d.ID_PARCELA, @SofreReajuste, @IdIndice, @MesBase, d.NUMERO_BASE, d.VALOR_BASE, ISNULL(d.TIPO, N''), d.NUM_CONTRATO, d.QTD_CONTRATO, N'Informado na ficha do lançamento.', @Usuario
            FROM #D d WHERE d.ACAO = 'INCLUIR';

            -- o valor já traz este índice: a parcela atualizada (ou que já estava igual) guarda o mês e o fator
            IF @AplicarUltimo = 1 AND @IdRj IS NOT NULL
                UPDATE r
                   SET r.ULTIMO_MES_INDICE = @MesRj, r.ULTIMO_FATOR = d.FATOR, r.DT_ULTIMO_REAJUSTE = SYSDATETIME()
                FROM FIN.Parcela_Reajuste r
                INNER JOIN #D d ON d.ID_PARCELA = r.ID_PARCELA
                WHERE d.ACAO <> 'IGUAL' AND d.VALOR_DEPOIS = d.VALOR_ULTIMO AND d.SIT_PARCELA IN ('ABERTA', 'PARCIAL');

            IF @QtdValor > 0
            BEGIN
                UPDATE p
                   SET p.VALOR = d.VALOR_DEPOIS, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Parcela p
                INNER JOIN #D d ON d.ID_PARCELA = p.ID_PARCELA
                WHERE d.VALOR_DEPOIS <> d.VALOR_ANTES;

                UPDATE l
                   SET l.VALOR_TOTAL = s.TOTAL, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
                FROM FIN.Lancamento l
                INNER JOIN (SELECT p.ID_LANCAMENTO, SUM(p.VALOR) AS TOTAL FROM FIN.Parcela p
                            WHERE p.ID_LANCAMENTO = @IdLancamento AND p.SITUACAO <> 'CANCELADA' GROUP BY p.ID_LANCAMENTO) s ON s.ID_LANCAMENTO = l.ID_LANCAMENTO
                WHERE l.VALOR_TOTAL <> s.TOTAL;
            END;

            INSERT INTO FIN.Reajuste_Dados_Item (ID_REAJUSTE_DADOS, ID_PARCELA, TINHA_DADOS, SOFRE_ANTES, ID_INDICE_ANTES, MES_BASE_ANTES, NUMERO_INDICE_BASE_ANTES, VALOR_BASE_ANTES,
                                                 TIPO_PARCELA_ANTES, NUMERO_PARCELA_ANTES, QTD_PARCELAS_ANTES, ULTIMO_MES_ANTES, ULTIMO_FATOR_ANTES, DT_ULTIMO_ANTES, VALOR_ANTES,
                                                 SOFRE_DEPOIS, ID_INDICE_DEPOIS, MES_BASE_DEPOIS, VALOR_BASE_DEPOIS, TIPO_PARCELA_DEPOIS, NUMERO_PARCELA_DEPOIS, QTD_PARCELAS_DEPOIS, ULTIMO_MES_DEPOIS, VALOR_DEPOIS)
            SELECT @IdDados, d.ID_PARCELA, d.TINHA, d.aSOFRE, d.aID_INDICE, d.aMES_BASE, d.aNUMERO_BASE, d.aVALOR_BASE,
                   d.aTIPO, d.aNUMERO, d.aQTD, d.aULTIMO_MES, d.aULTIMO_FATOR, d.aDT_ULTIMO, d.VALOR_ANTES,
                   r.SOFRE_REAJUSTE, r.ID_INDICE, r.MES_BASE, r.VALOR_BASE, r.TIPO_PARCELA, r.NUMERO_PARCELA, r.QTD_PARCELAS, r.ULTIMO_MES_INDICE, p.VALOR
            FROM #D d
            INNER JOIN FIN.Parcela p ON p.ID_PARCELA = d.ID_PARCELA
            INNER JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = d.ID_PARCELA
            WHERE d.ACAO <> 'IGUAL';

            EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @QtdGravar;
        END;

        -- recusa: nada foi gravado até aqui, então só fecha a transação e solta as travas
        IF @AbriuTran = 1
        BEGIN
            COMMIT TRANSACTION;
            SET @AbriuTran = 0;
        END;

        SET @EtapaAtual = 'Resultado';
        SELECT @Sucesso = CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END,
               @Mensagem = CASE WHEN @Recusa <> N'' THEN @Recusa
                                ELSE CAST(@QtdGravar AS NVARCHAR(10)) + CASE WHEN @SomenteConferir = 1 THEN N' parcela(s) vão receber os dados' ELSE N' parcela(s) com os dados de reajuste gravados' END
                                   + CASE WHEN @QtdValor > 0 THEN N'; ' + CAST(@QtdValor AS NVARCHAR(10)) + CASE WHEN @SomenteConferir = 1 THEN N' mudam' ELSE N' mudaram' END
                                               + N' de valor com o ' + @CodIndice + N' de ' + RIGHT(CONVERT(NVARCHAR(10), @MesRj, 103), 7) ELSE N'' END
                                   + CASE WHEN @QtdTravadas > 0 THEN N'; ' + CAST(@QtdTravadas AS NVARCHAR(10)) + N' ficam com o valor de hoje' ELSE N'' END + N'.'
                                   + CASE WHEN @QtdSite > 0 THEN N' Atenção: ' + CAST(@QtdSite AS NVARCHAR(10)) + N' com boleto feito no site do Sicredi, que fica com o valor antigo.' ELSE N'' END END;

        IF @SemLista = 1
            INSERT INTO #D (ID_PARCELA) VALUES (0);
        SELECT NULLIF(d.ID_PARCELA, 0) AS ID_PARCELA, d.NUMERO, d.QTD_PARCELAS, d.DT_VENCIMENTO, d.SIT_PARCELA AS SITUACAO_PARCELA,
               d.VALOR_ANTES, d.VALOR_DEPOIS, CAST(d.VALOR_DEPOIS - d.VALOR_ANTES AS DECIMAL(18,2)) AS DIFERENCA,
               ISNULL(d.TIPO, N'') AS TIPO_PARCELA, d.VALOR_BASE AS VALOR_CONTRATO, d.NUM_CONTRATO AS NUMERO_CONTRATO, d.QTD_CONTRATO AS TOTAL_CONTRATO,
               d.NUMERO_BASE AS NUMERO_INDICE_BASE, d.FATOR, d.TINHA AS TINHA_DADOS, d.aSOFRE AS SOFRE_ATUAL, d.aID_INDICE AS ID_INDICE_ATUAL, d.aMES_BASE AS MES_BASE_ATUAL,
               d.aULTIMO_MES AS ULTIMO_MES_INDICE, d.ACAO, d.TRAVADA, d.MENSAGEM,
               @Sucesso AS SUCESSO_GERAL, @Mensagem AS MENSAGEM_GERAL, @IdDados AS ID_REAJUSTE_DADOS, @Oferece AS OFERECE_ATUALIZAR,
               CASE WHEN @IdRj IS NOT NULL THEN @MesRj END AS MES_ULTIMO_INDICE, @PedeMotivo AS PEDE_MOTIVO, @TotalDepois AS TOTAL_DEPOIS, @QtdValor AS QTD_VALOR_MUDA
        FROM #D d
        ORDER BY d.DT_VENCIMENTO, d.NUMERO;

        DROP TABLE IF EXISTS #D;
        DROP TABLE IF EXISTS #J;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        SET @Nulo = NULL;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = @Nulo;
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, CAST(NULL AS SMALLINT) AS NUMERO, CAST(NULL AS SMALLINT) AS QTD_PARCELAS, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS VARCHAR(10)) AS SITUACAO_PARCELA,
               CAST(NULL AS DECIMAL(18,2)) AS VALOR_ANTES, CAST(NULL AS DECIMAL(18,2)) AS VALOR_DEPOIS, CAST(NULL AS DECIMAL(18,2)) AS DIFERENCA,
               CAST(N'' AS NVARCHAR(30)) AS TIPO_PARCELA, CAST(NULL AS DECIMAL(18,2)) AS VALOR_CONTRATO, CAST(NULL AS INT) AS NUMERO_CONTRATO, CAST(NULL AS INT) AS TOTAL_CONTRATO,
               CAST(NULL AS DECIMAL(18,6)) AS NUMERO_INDICE_BASE, CAST(NULL AS DECIMAL(18,8)) AS FATOR, CAST(NULL AS BIT) AS TINHA_DADOS, CAST(NULL AS BIT) AS SOFRE_ATUAL, CAST(NULL AS INT) AS ID_INDICE_ATUAL, CAST(NULL AS DATE) AS MES_BASE_ATUAL,
               CAST(NULL AS DATE) AS ULTIMO_MES_INDICE, CAST('IGUAL' AS VARCHAR(8)) AS ACAO, CAST(0 AS BIT) AS TRAVADA, CAST(N'' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS BIT) AS SUCESSO_GERAL, CAST(N'Não foi possível gravar os dados de reajuste. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM_GERAL,
               CAST(NULL AS INT) AS ID_REAJUSTE_DADOS, CAST(0 AS BIT) AS OFERECE_ATUALIZAR, CAST(NULL AS DATE) AS MES_ULTIMO_INDICE, CAST(0 AS BIT) AS PEDE_MOTIVO, CAST(NULL AS DECIMAL(18,2)) AS TOTAL_DEPOIS, 0 AS QTD_VALOR_MUDA;
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #D;
            DROP TABLE IF EXISTS #J;
        END;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Tela_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga dos parâmetros que cada tela usa (P50b-2a)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Fonte ÚNICA do quadro "Parâmetros que esta tela usa" da ajuda
                (SIS.Tela_Parametro). Uma linha por tela ou ficha: o código
                curto e as chaves dos parâmetros, separadas por espaço.
                Regras:
                  - tela, ficha ou parâmetro novo: acrescentar AQUI, no mesmo
                    pacote. O teste das telas acusa a chave que está num campo
                    (data-parametro) e falta no quadro da tela;
                  - entram também os parâmetros sem campo próprio e os das
                    rotinas ligadas à tela (ex.: aviso do livro caixa);
                  - o número não é escrito aqui: vem de SIS.Parametro.NUMERO;
                  - a carga deixa a tabela igual à lista (inclui o que falta e
                    tira o que saiu) e PARA com erro se houver código de tela
                    ou parâmetro que não existe.
                No MASTER, vai depois das cargas do código das telas e do
                número dos parâmetros (montar_master, ESPECIAL 9.87).

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).
    v1.1 (21/12/2026) - AM-a: FIN-0010 (Arquivo morto).
    v1.2 (21/12/2026) - AM-b: FIN-0010 com os parâmetros do menu Saídas.
    v1.3 (21/12/2026) - AM-c1: FIN-0010 com FIN_ARQ_MORTO_MAX_RETORNAR.
    v1.4 (22/12/2026) - B2b: COB-0001 (Boletos).
    v1.5 (22/12/2026) - B2c: COB-0001 com COBR_BOLETO_PDF_MAX.
    v1.6 (23/12/2026) - B3c: COB-0001 com COBR_REMESSA_HORA_LIMITE.
    v1.7 (23/12/2026) - B4d2a: BCO-0007 com BANCO_CONCILIA_SOMA_MAX.
    v1.8 (23/12/2026) - R27c: FIN-0004 e FIN-0007 com FIN_REAJUSTE_CONTAS_VENDA.
    v1.9 (23/12/2026) - B5b: COB-0002 (Convênios de cobrança).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

SET XACT_ABORT ON;
DROP TABLE IF EXISTS #Uso;
SELECT DISTINCT v.CODIGO_CURTO, CAST(LTRIM(RTRIM(s.value)) AS VARCHAR(60)) AS CHAVE
INTO #Uso
FROM (VALUES
        -- Cadastros
        (CAST('CAD-0001' AS VARCHAR(10)), CAST('SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS' AS VARCHAR(MAX))),   -- Empresas
        ('CAD-0002', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'CONSULTA_TEMPO_LIMITE_SEG ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da empresa
        ('CAD-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE PARCEIRO_ROTULO_PLURAL SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Parceiros
        ('CAD-0004', 'CEP_CACHE_DIAS CEP_CONSULTA_ATIVA CEP_URL_PRINCIPAL CEP_URL_RESERVA CNPJ_CONSULTA_ATIVA CNPJ_URL '
            + 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE CONSULTA_TEMPO_LIMITE_SEG PARCEIRO_ROTULO SELETOR_LIMITE '
            + 'FIN_LISTA_OCULTA_SO_CONTABIL ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ficha do parceiro
        ('CAD-0006', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Centros de custo
        ('CAD-0007', 'CENTRO_ENCERRADO_BLOQUEIA SELETOR_LIMITE ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha do centro de custo
        ('CAD-0008', 'FIN_PEND_SEM_NF_DIAS LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Plano de contas
        ('CAD-0009', 'CALENDARIO_ANO_INICIAL CALENDARIO_ANOS_FRENTE CALENDARIO_AVISO_ANOS CALENDARIO_AVISO_GRUPO '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Feriados
        ('CAD-0010', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Índices
        -- Cobrança
        ('COB-0001', 'COBR_BOLETO_AVISO_GOLPE COBR_BOLETO_PDF_MAX COBR_REMESSA_HORA_LIMITE FIN_LISTA_POR_PAGINA'),   -- Boletos
        ('COB-0002', 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC'),   -- Convênios de cobrança
        -- Financeiro
        ('FIN-0001', 'AGENDA_ATUALIZAR_MIN AGENDA_PERIODO_MAX_DIAS FIN_DOCS_AVISO_GRUPO FIN_DOCS_VALIDADE_DIAS FIN_PEND_SEM_NF_DIAS FIN_LISTA_POR_PAGINA INICIO_ANOS_PADRAO '
            + 'INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Agenda (tela inicial)
        ('FIN-0002', 'SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DIAS_FUTURO '
            + 'FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a pagar
        ('FIN-0003', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC '
            + 'FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA '
            + 'FIN_BAIXA_MOVIMENTO_UNICO_FORMAS FIN_BAIXA_MULTA_PERC FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_LISTA_DIAS_A_VENCER FIN_LISTA_OCULTA_CANCELADAS FIN_LISTA_OCULTA_SO_CONTABIL FIN_LISTA_POR_PAGINA '
            + 'FIN_LISTA_SITUACAO_INICIAL FIN_LISTA_VISAO_INICIAL FIN_PEND_A_PARTIR_DE FIN_PEND_RECEBER_NAO_APTO '
            + 'FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO FIN_PEND_VENCIDA_DIAS FIN_TRAVA_DATAS_ATIVA '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'FILTRO_SALVO_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas a receber
        ('FIN-0004', 'CENTRO_ENCERRADO_BLOQUEIA COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL '
            + 'COBRANCA_APTO_EXIGE_ENDERECO COBRANCA_APTO_EXIGE_TELEFONE SELETOR_LIMITE FIN_BAIXA_CALCULA_PAGAR '
            + 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_DESCONTO_LIMITE_PERC FIN_BAIXA_DIAS_FUTURO FIN_BAIXA_FORMA_PADRAO '
            + 'FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MOVIMENTO_POR_PARCELA FIN_BAIXA_MOVIMENTO_UNICO_FORMAS '
            + 'FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CONTAS_VENDA FIN_COMPETENCIA_MESES FIN_DATA_AVISO_DIAS FIN_DIAS_TOLERANCIA_MES_ANTERIOR '
            + 'FIN_DUPLIC_VALOR_DIAS FIN_EMISSAO_DIAS_FUTURO FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS FIN_REGRA_COMPETENCIA_DISTANTE FIN_REGRA_DUPLIC_DOCUMENTO FIN_REGRA_DUPLIC_VALOR '
            + 'FIN_REGRA_TIPO_CONTA FIN_REGRA_TIPO_PARCEIRO FIN_REGRA_VALOR_FORA_PADRAO FIN_REGRA_VENC_ANTES_EMISSAO '
            + 'FIN_TRAVA_DATAS_ATIVA FIN_VALOR_FORA_PADRAO_MESES FIN_VALOR_FORA_PADRAO_MIN_HIST '
            + 'FIN_VALOR_FORA_PADRAO_VEZES FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER FIN_VENCIMENTO_ANOS_FUTURO '
            + 'FIN_RECIBO_ASSINANTE FIN_RECIBO_CHEQUE_TEXTO FIN_RECIBO_EMAIL_ASSUNTO FIN_RECIBO_EMAIL_TEXTO FIN_RECIBO_RESSALVA '
            + 'ANEXO_TAMANHO_MAX_MB CALENDARIO_SABADO_EMPRESA LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS'),   -- Ficha do lançamento
        ('FIN-0005', 'FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Ocorrências mensais
        ('FIN-0006', 'SELETOR_LIMITE FIN_OCORRENCIA_AUTO_ATIVA FIN_OCORRENCIA_AUTO_DIAS_ANTES FIN_OCORRENCIA_AUTO_GRUPO '
            + 'FIN_OCORRENCIA_AUTO_MESES_FRENTE FIN_VENC_NAO_UTIL_PAGAR FIN_VENC_NAO_UTIL_RECEBER '
            + 'CALENDARIO_SABADO_EMPRESA'),   -- Ficha da ocorrência
        ('FIN-0007', 'FIN_REAJUSTE_CASAS_FATOR FIN_REAJUSTE_CONTAS_VENDA FIN_REAJUSTE_MESES_APOS_INDICE FIN_REAJUSTE_TIPO_PARCELA FIN_REAJUSTE_VENCIDAS'),   -- Reajuste das parcelas
        ('FIN-0008', 'FIN_LIVRO_AUTO_DESDE FIN_LIVRO_AVISO_GRUPO FIN_LIVRO_CAIXA_CONTABIL FIN_LIVRO_CONFERIR_MESES '
            + 'FIN_LIVRO_CONTRAPARTIDA FIN_LIVRO_CONTRAPARTIDA_SO_PADRAO FIN_LIVRO_CONTRAPARTIDA_TEXTO '
            + 'FIN_LIVRO_ENTREGA_DIA_LIMITE FIN_LIVRO_ENTREGA_GRUPO FIN_LIVRO_INCLUI_SO_CONTABIL FIN_LIVRO_MAX_DIAS '
            + 'FIN_LIVRO_MIGRADO_ATE FIN_LIVRO_MODO FIN_LIVRO_PLANILHA_ARQUIVO FIN_LIVRO_PLANILHA_COLUNAS '
            + 'FIN_LIVRO_SO_CENTRO_CONTABIL FIN_LIVRO_SUPRIMENTO FIN_LIVRO_SUPRIMENTO_FORMAS FIN_LIVRO_SUPRIMENTO_TEXTO'),   -- Livro caixa contábil
        ('FIN-0009', 'COBRANCA_APTO_EXIGE_DOCUMENTO COBRANCA_APTO_EXIGE_EMAIL COBRANCA_APTO_EXIGE_ENDERECO '
            + 'COBRANCA_APTO_EXIGE_TELEFONE FIN_PEND_A_PARTIR_DE FIN_PEND_PAGAR_SEM_ANEXO_VALOR FIN_PEND_SEM_NF_DIAS '
            + 'FIN_PEND_RECEBER_NAO_APTO FIN_PEND_SEM_CENTRO FIN_PEND_SEM_DOCUMENTO FIN_PEND_SEM_PLANO '
            + 'FIN_PEND_VENCIDA_DIAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Tipos de pendência
        ('FIN-0010', 'FIN_ARQ_MORTO_MAX_EXPORTAR FIN_ARQ_MORTO_MAX_RETORNAR FIN_LISTA_POR_PAGINA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Arquivo morto
        ('FIN-0011', 'FIN_CUSTO_MAX_DIAS FIN_CUSTO_MIGRADO_ATE FIN_CUSTO_PERMUTA_CONTAS SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Custo por empresa/obra
        ('FIN-0012', 'FIN_NF_MAX_DIAS FIN_NF_MIGRADO_ATE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Notas fiscais recebidas
        ('FIN-0013', 'FIN_BAIXA_CARENCIA_DIAS FIN_BAIXA_JUROS_MES_PERC FIN_BAIXA_MULTA_PERC FIN_REAJUSTE_CASAS_FATOR '
            + 'FIN_REAJUSTE_MESES_APOS_INDICE SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Valor atualizado
        ('FIN-0014', 'FIN_RECEITAS_INTEGRACOES SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Receitas recebidas
        ('FIN-0015', 'SELETOR_LIMITE FIN_APLIC_INTEGRACAO FIN_APLIC_PLANO_IRRF FIN_APLIC_PLANO_RENDIMENTO SAIDA_EMAIL_CONTA '
            + 'SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Aplicações financeiras
        -- Bancos
        ('BCO-0001', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Contas bancárias
        ('BCO-0002', 'SELETOR_LIMITE BANCO_SALDO_INICIAL_AVISO_GRUPO ANEXO_TAMANHO_MAX_MB LIXEIRA_ATIVA LIXEIRA_DIAS_GUARDA'),   -- Ficha da conta
        ('BCO-0003', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Bancos
        ('BCO-0004', 'SELETOR_LIMITE FIN_BAIXA_DIAS_FUTURO FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_LISTA_POR_PAGINA '
            + 'FIN_TRANSF_ENTRE_EMPRESAS FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Transferências
        ('BCO-0005', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_EXTRATO_MAX_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS '
            + 'FIN_CAIXA_FECHAMENTO_TIPOS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Extrato e saldos
        ('BCO-0006', 'BANCO_CONCILIA_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_ATRASO_DIAS FIN_CAIXA_FECHAMENTO_TIPOS '
            + 'FIN_DIAS_TOLERANCIA_MES_ANTERIOR FIN_TRAVA_DATAS_ATIVA SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS'),   -- Fechamento de caixa
        ('BCO-0007', 'SELETOR_LIMITE BANCO_CONCILIA_ATRASO_DIAS BANCO_CONCILIA_AUTOMATICA BANCO_CONCILIA_BAIXA_AUTO '
            + 'BANCO_CONCILIA_BAIXA_AUTO_DIAS BANCO_CONCILIA_BAIXA_AUTO_TIPOS BANCO_CONCILIA_BAIXA_DIAS '
            + 'BANCO_CONCILIA_BAIXA_SO_VALOR_IGUAL BANCO_CONCILIA_DIAS_TOLERANCIA BANCO_CONCILIA_SOMA_MAX BANCO_EXTRATO_MAX_DIAS '
            + 'BANCO_LIQUIDACAO_TEXTOS BANCO_OFX_PREFERE_CORRENTE BANCO_OFX_TAMANHO_MAX_KB BANCO_REGRA_LANCAR_AUTOMATICO '
            + 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS'),   -- Conciliação
        -- Sistema
        ('SIS-0004', 'MODULOS_AVISO_TELAS_NOVAS MODULOS_MOTIVO_OBRIGATORIO'),   -- Módulos e telas
        ('SIS-0008', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO SENHA_TAMANHO_MINIMO '
            + 'SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Usuários
        ('SIS-0009', 'LOGIN_COMPUTADOR_MINUTOS LOGIN_COMPUTADOR_TENTATIVAS SENHA_PROVISORIA_HORAS SENHA_PROVISORIA_PADRAO '
            + 'SENHA_TAMANHO_MINIMO SENHA_TENTATIVAS_BLOQUEIO SESSAO_MINUTOS_INATIVIDADE'),   -- Ficha do usuário
        ('SIS-0010', 'SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS SAIDA_PDF_MAX_LINHAS SENHA_PROVISORIA_HORAS'),   -- Perfis
        ('SIS-0011', 'SENHA_PROVISORIA_HORAS'),   -- Ficha do perfil
        ('SIS-0014', 'EMAIL_RODAPE_CNPJ EMPRESA_COR_PRINCIPAL EMPRESA_LOGO_EMAIL SISTEMA_NOME'),   -- Comunicados
        ('SIS-0018', 'LIXEIRA_ATIVA LIXEIRA_AVISO_DIAS LIXEIRA_AVISO_GRUPO LIXEIRA_DIAS_GUARDA LIXEIRA_LIMPEZA_ATIVA'),   -- Lixeira
        ('SIS-0019', 'NOVIDADES_AVISO_ATIVO NOVIDADES_VERSOES_MAX SAIDA_EMAIL_CONTA SAIDA_EMAIL_MAX_DESTINATARIOS '
            + 'SAIDA_PDF_MAX_LINHAS VERSAO_AVISO_EMAIL_ATIVO VERSAO_AVISO_GRUPO'),   -- Versões
        ('SIS-0020', 'BACKUP_DIAS_ALERTA_TESTE BACKUP_DIAS_MANTER BACKUP_HORAS_ALERTA_COMPLETO BACKUP_HORAS_ALERTA_LOG '
            + 'BACKUP_NUVEM_LOGS BACKUP_NUVEM_MANTER BACKUP_NUVEM_SUBPASTA BACKUP_PASTA BACKUP_PASTA_EXTERNA '
            + 'BACKUP_RESTAURACAO_MOTIVO_MINIMO EMAIL_ADMIN_ALERTA'),   -- Backups
        ('SIS-0022', 'INICIO_ANOS_PADRAO INICIO_INCLUI_PROJECAO_PADRAO INICIO_INCLUI_REALIZADO_PADRAO INICIO_PERIODO_PADRAO '
            + 'INICIO_SALDO_ACUMULADO_PADRAO INICIO_VISAO_PADRAO ENTER_PROXIMO_CAMPO_PADRAO FONTE_TAMANHO_PADRAO '
            + 'TEMA_PADRAO')    -- Minhas preferências
     ) v (CODIGO_CURTO, CHAVES)
CROSS APPLY STRING_SPLIT(v.CHAVES, ' ') s
WHERE LTRIM(RTRIM(s.value)) <> '';

DECLARE @Erro NVARCHAR(2000) = N'';

SELECT @Erro = ISNULL(STRING_AGG(CONVERT(NVARCHAR(100), x.NOME), N', '), N'')
FROM (SELECT DISTINCT u.CODIGO_CURTO AS NOME FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Item i WHERE i.CODIGO_CURTO = u.CODIGO_CURTO)
        AND NOT EXISTS (SELECT 1 FROM SIS.Item_Ficha f WHERE f.CODIGO_CURTO = u.CODIGO_CURTO)
      UNION
      SELECT DISTINCT u.CHAVE FROM #Uso u
      WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = u.CHAVE)) x;
IF @Erro <> N''
BEGIN
    DROP TABLE IF EXISTS #Uso;
    SET @Erro = N'Carga_SIS_Tela_Parametro: tela ou parâmetro que não existe: ' + @Erro;
    THROW 50001, @Erro, 1;
END;

BEGIN TRANSACTION;

DELETE t
FROM SIS.Tela_Parametro t
INNER JOIN SIS.Parametro p ON p.ID_PARAMETRO = t.ID_PARAMETRO
WHERE NOT EXISTS (SELECT 1 FROM #Uso u WHERE u.CODIGO_CURTO = t.CODIGO_CURTO AND u.CHAVE = p.CHAVE);

INSERT INTO SIS.Tela_Parametro (CODIGO_CURTO, ID_PARAMETRO, USUARIO_CRIACAO)
SELECT u.CODIGO_CURTO, p.ID_PARAMETRO, N'carga P50b'
FROM #Uso u
INNER JOIN SIS.Parametro p ON p.CHAVE = u.CHAVE
WHERE NOT EXISTS (SELECT 1 FROM SIS.Tela_Parametro t WHERE t.CODIGO_CURTO = u.CODIGO_CURTO AND t.ID_PARAMETRO = p.ID_PARAMETRO);

COMMIT TRANSACTION;

DROP TABLE IF EXISTS #Uso;
GO

PRINT N'Pacote b5b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
