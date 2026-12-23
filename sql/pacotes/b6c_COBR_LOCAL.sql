/*******************************************************************************
  Pacote      : B6c - segunda via atualizada do boleto vencido: multa e juros do dia na janela, no PDF e no e-mail (fn_COBR_Boleto_Segunda_Via, fn_COBR_Segunda_Via_Data_Recusa, COBR_Boleto_Obter v1.4, COBR_Boleto_Impressao_Listar v1.3, COBR_Boleto_Email_Listar v1.1); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 23/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b6b ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B6c_Homologacao_Segunda_Via.sql, B6a, B6b, B2b, B2c, B1b, B5c1, B5c2 e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Segunda_Via_Data_Recusa.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Segunda_Via_Data_Recusa]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : A data escolhida para o pagamento da segunda via serve (B6c)? Vale de hoje até
                um ano (limite técnico, contra erro de digitação). NULL = hoje. '' = pode.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Segunda_Via_Data_Recusa] (@Data DATE)
RETURNS NVARCHAR(200)
AS
BEGIN
    DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
    RETURN CASE WHEN @Data IS NULL THEN N''
                WHEN @Data < @Hoje THEN N'A data do pagamento já passou: escolha a de hoje ou outra mais adiante.'
                WHEN @Data > DATEADD(YEAR, 1, @Hoje) THEN N'A data do pagamento está longe demais: escolha até ' + CONVERT(NVARCHAR(10), DATEADD(YEAR, 1, @Hoje), 103) + N'.'
                ELSE N'' END;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Boleto_Segunda_Via.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Segunda_Via]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Fonte ÚNICA da segunda via atualizada (B6c, regras 5 e 6 do desenho do B6): uma
                linha só para o boleto que o cliente pode pagar e que está vencido HOJE
                (registrado, de produção e sem pagamento informado pelo banco), com multa, juros
                e total na data do pagamento (@Data NULL = hoje). É o mesmo boleto: muda só o que
                se mostra. Conta: fn_COBR_Boleto_Encargos. A data é conferida antes, pela
                fn_COBR_Segunda_Via_Data_Recusa. Usada na janela, no PDF e no e-mail.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6c).

  Homologação (LOCAL):
    -- SELECT * FROM COBR.fn_COBR_Boleto_Segunda_Via(1, NULL);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Segunda_Via] (@IdBoleto BIGINT, @Data DATE)
RETURNS TABLE
AS
RETURN
(
    SELECT b.ID_BOLETO, e.DT_PAGAMENTO, e.DIAS_ATRASO, e.VALOR, e.MULTA, e.JUROS, e.TOTAL
    FROM COBR.Boleto b
    CROSS APPLY COBR.fn_COBR_Boleto_Encargos(b.ID_BOLETO, NULL) h
    CROSS APPLY COBR.fn_COBR_Boleto_Encargos(b.ID_BOLETO, @Data) e
    WHERE b.ID_BOLETO = @IdBoleto AND b.SITUACAO = 'REGISTRADO' AND b.HOMOLOGACAO = 0 AND h.VENCIDO = 1
      AND NOT EXISTS (SELECT 1 FROM COBR.fn_COBR_Boleto_Pago_Pendente(b.ID_BOLETO))
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Obter.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Um boleto com tudo o que a ficha e o PDF precisam (B1b) e a linha do
                tempo em JSON (HISTORICO). Permissão: VER em COBR_BOLETO (sem ela ou
                sem o boleto, não devolve linha).
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
    v1.1 (22/12/2026) - B2b: AVISO_GOLPE (parâmetro nº 199, com o nome e o CNPJ do
                        beneficiário já trocados) e REGISTRADO (o banco já aceitou).
    v1.2 (22/12/2026) - B2c: lê a vw_COBR_Boleto_Documento e devolve também SAIDAS
                        (JSON: cada impressão, download e e-mail do boleto).
    v1.3 (23/12/2026) - B5c1: EMPRESA e PAGO_PENDENTE (pago no banco e ainda não
                        baixado), para a janela da tela Boletos.
    v1.4 (23/12/2026) - B6c: @DataPagamento (NULL = hoje) e a segunda via do vencido: DT_LIMITE
                        (até quando se paga sem encargos), SEGUNDA_VIA (JSON; '' = não há) e
                        RECUSA_DATA (a data escolhida não serve).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Obter @IdUsuario = 2, @IdBoleto = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Obter]
    @IdUsuario      INT,
    @IdBoleto       BIGINT,
    @DataPagamento  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    SELECT b.ID_BOLETO, b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, b.CANAL, b.HOMOLOGACAO, b.SITUACAO,
           b.MOTIVO_SITUACAO, b.NOSSO_NUMERO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS, b.REFERENTE,
           b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR, b.MULTA_PERC, b.JUROS_MES_PERC, b.MULTA_VALOR, b.JUROS_DIA_VALOR, b.ESPECIE, b.ACEITE,
           b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME, b.BENEFICIARIO_CNPJ, b.BENEFICIARIO_ENDERECO,
           b.PAGADOR_NOME, b.PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO, b.PAGADOR_CEP, b.PAGADOR_CIDADE, b.PAGADOR_UF,
           b.CODIGO_BARRAS, b.LINHA_DIGITAVEL, b.LINHA_DIGITAVEL_TEXTO, b.PIX_COPIA_COLA, b.REGISTRADO, b.AVISO_GOLPE,
           ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, ISNULL(pg.TEXTO, N'') AS PAGO_PENDENTE,
           CAST(ISNULL((SELECT h.DT_CRIACAO AS data, h.SITUACAO_ANTES AS antes, h.SITUACAO_DEPOIS AS depois, h.MOTIVO AS motivo, h.USUARIO_CRIACAO AS usuario
                        FROM COBR.Boleto_Historico h WHERE h.ID_BOLETO = b.ID_BOLETO ORDER BY h.ID_BOLETO_HISTORICO FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS HISTORICO,
           CAST(ISNULL((SELECT s.DT_HORA AS data, s.ACAO AS acao, x.CONFERENCIA AS conferencia, s.DESTINATARIOS AS destinatarios, s.USUARIO_CRIACAO AS usuario
                        FROM COBR.Boleto_Saida x INNER JOIN SIS.Saida s ON s.ID_SAIDA = x.ID_SAIDA
                        WHERE x.ID_BOLETO = b.ID_BOLETO ORDER BY x.ID_BOLETO_SAIDA FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS SAIDAS,
           l.DT_LIMITE,
           CAST(ISNULL((SELECT v.DT_PAGAMENTO AS data, v.DIAS_ATRASO AS dias, v.VALOR AS valor, v.MULTA AS multa, v.JUROS AS juros, v.TOTAL AS total
                        FROM COBR.fn_COBR_Boleto_Segunda_Via(b.ID_BOLETO, @DataPagamento) v FOR JSON PATH, WITHOUT_ARRAY_WRAPPER), N'') AS NVARCHAR(1000)) AS SEGUNDA_VIA,
           COBR.fn_COBR_Segunda_Via_Data_Recusa(@DataPagamento) AS RECUSA_DATA
    FROM COBR.vw_COBR_Boleto_Documento b
    INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = b.ID_EMPRESA
    OUTER APPLY COBR.fn_COBR_Boleto_Pago_Pendente(b.ID_BOLETO) pg
    OUTER APPLY COBR.fn_COBR_Boleto_Encargos(b.ID_BOLETO, NULL) l
    WHERE b.ID_BOLETO = @IdBoleto
      AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 1;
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
                homologação, que saem com tarja. Regra: fn_COBR_Boleto_Saida_Regra.
                Permissão: VER e a ação em COBR_BOLETO. Limite por PDF: COBR_BOLETO_PDF_MAX.
                Devolve uma linha por boleto, com SUCESSO_GERAL e MENSAGEM_GERAL; CODIGO vazio =
                sai; AVISO = sai, mas convém olhar (vencido, híbrido sem o código PIX);
                VIA_CONFERENCIA = a página leva tarja. Pedido recusado: uma linha só.
  Changelog:
    v1.0 (22/12/2026) - Criação (B2c).
    v1.1 (23/12/2026) - B5c2: AVISO também no boleto que o banco já informou como pago e
                        que ainda não foi baixado.
    v1.2 (23/12/2026) - B6a: com ENVIAR, o já pago no banco não sai (fn_COBR_Boleto_Saida_Regra).
    v1.3 (23/12/2026) - B6c: @DataPagamento (NULL = hoje) e a segunda via do vencido, no fim das
                        colunas (SEGUNDA_VIA_*; NULL = não há) e no AVISO.

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Impressao_Listar @IdUsuario = 2, @Boletos = N'[1]', @Conferencia = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Impressao_Listar]
    @IdUsuario      INT,
    @Boletos        NVARCHAR(MAX),
    @Acao           VARCHAR(20) = 'IMPRIMIR',
    @Conferencia    BIT         = 0,
    @DataPagamento  DATE        = NULL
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
        IF @Msg = N''
            SET @Msg = COBR.fn_COBR_Segunda_Via_Data_Recusa(@DataPagamento);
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
            CROSS APPLY COBR.fn_COBR_Boleto_Saida_Regra(b.ID_BOLETO, b.SITUACAO, b.HOMOLOGACAO, @Conferencia, @Acao) r;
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
                              + CASE WHEN b.REGISTRADO = 1 AND b.HOMOLOGACAO = 0 AND b.HIBRIDO = 1 AND b.PIX_COPIA_COLA = N'' THEN N'Sai sem o QR Code PIX: o banco não devolveu o código. ' ELSE N'' END
                              + CASE WHEN sv.TOTAL IS NOT NULL THEN N'O PDF mostra o valor para pagar em ' + CONVERT(NVARCHAR(10), sv.DT_PAGAMENTO, 103) + N': ' + SIS.fn_SIS_Formatar_Moeda(sv.TOTAL) + N'.' ELSE N'' END
                    END AS NVARCHAR(400)) AS AVISO,
               CAST(CASE WHEN b.HOMOLOGACAO = 1 OR b.REGISTRADO = 0 THEN 1 ELSE 0 END AS BIT) AS VIA_CONFERENCIA,
               b.ID_EMPRESA, b.ID_PESSOA, b.HOMOLOGACAO, b.SITUACAO, b.NOSSO_NUMERO_TEXTO, b.SEU_NUMERO, b.DOCUMENTO, b.PARCELA, b.QTD_PARCELAS,
               b.REFERENTE, b.DT_EMISSAO, b.DT_VENCIMENTO, b.VALOR, b.MULTA_PERC, b.JUROS_MES_PERC, b.MULTA_VALOR, b.JUROS_DIA_VALOR, b.ESPECIE,
               b.ACEITE, b.HIBRIDO, b.INSTRUCAO, b.COOPERATIVA, b.POSTO, b.BENEFICIARIO, b.BENEFICIARIO_NOME, b.BENEFICIARIO_CNPJ,
               b.BENEFICIARIO_ENDERECO, b.PAGADOR_NOME, b.PAGADOR_CPF_CNPJ, b.PAGADOR_ENDERECO, b.PAGADOR_BAIRRO, b.PAGADOR_CEP, b.PAGADOR_CIDADE,
               b.PAGADOR_UF, b.CODIGO_BARRAS, b.LINHA_DIGITAVEL, b.PIX_COPIA_COLA, b.REGISTRADO, b.AVISO_GOLPE,
               sv.DT_PAGAMENTO AS SEGUNDA_VIA_DATA, sv.MULTA AS SEGUNDA_VIA_MULTA, sv.JUROS AS SEGUNDA_VIA_JUROS, sv.TOTAL AS SEGUNDA_VIA_TOTAL
        FROM (SELECT 1 AS X) u
        LEFT JOIN #I i ON @Msg = N''
        LEFT JOIN COBR.vw_COBR_Boleto_Documento b ON b.ID_BOLETO = i.ID_BOLETO
        OUTER APPLY COBR.fn_COBR_Boleto_Pago_Pendente(i.ID_BOLETO) pg
        OUTER APPLY COBR.fn_COBR_Boleto_Segunda_Via(i.ID_BOLETO, @DataPagamento) sv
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
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Email_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Email_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Prévia do e-mail dos boletos ao cliente (B6a, desenho aprovado pelo Celso em
                23/12/2026): UM e-mail por cliente e empresa, com todos os boletos dele. Nada é
                gravado nem enviado. @Boletos: JSON com os números, ex.: [1,2].
                Só entra o que o cliente pode pagar (fn_COBR_Boleto_Saida_Regra). Para quem:
                CAD.fn_CAD_Pessoa_Emails_Cobranca. Permissão: VER e ENVIAR em COBR_BOLETO.
                Textos: parâmetros COBR_EMAIL_ASSUNTO e COBR_EMAIL_TEXTO; quando TODOS os boletos
                do e-mail estão vencidos, os COBR_EMAIL_VENCIDO_*. Misturado usa o texto normal,
                e o vencido sai marcado na linha do vencimento.
                {VENCIMENTO}: uma data; duas "X e Y"; mais "X a Y". {VALOR}: a soma.
                Devolve uma linha por cliente e empresa, com SUCESSO_GERAL e MENSAGEM_GERAL.
                CODIGO: '' = pronto; NENHUM = nenhum boleto pode ir; ACIMA_DO_LIMITE
                (COBR_BOLETO_PDF_MAX); SEM_EMAIL = cliente sem e-mail (assunto e texto vêm
                prontos, para quem quiser digitar o endereço). BOLETOS: JSON dos que vão, na
                ordem do vencimento; FORA: JSON dos que ficam, com o motivo. Pedido recusado:
                uma linha só.
  Changelog:
    v1.0 (23/12/2026) - Criação (B6a).
    v1.1 (23/12/2026) - B6c: @DataPagamento (NULL = hoje); o vencido leva a linha "Valor para pagar
                        em" no texto, e pagarEm e pagar no JSON BOLETOS (fn_COBR_Boleto_Segunda_Via).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Email_Listar @IdUsuario = 2, @Boletos = N'[1]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Email_Listar]
    @IdUsuario      INT,
    @Boletos        NVARCHAR(MAX),
    @DataPagamento  DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128)  = N'[COBR].[COBR_Boleto_Email_Listar]';
    DECLARE @EtapaAtual   VARCHAR(100)   = 'Validação';
    DECLARE @Msg          NVARCHAR(400)  = N'';
    DECLARE @LF           NCHAR(1)       = NCHAR(10);
    DECLARE @Separa       NCHAR(2)       = NCHAR(10) + NCHAR(10);
    DECLARE @Max          INT;
    DECLARE @Clientes     INT            = 0;
    DECLARE @Prontos      INT            = 0;
    DECLARE @Assunto      NVARCHAR(4000);
    DECLARE @Texto        NVARCHAR(4000);
    DECLARE @VencAssunto  NVARCHAR(4000);
    DECLARE @VencTexto    NVARCHAR(4000);

    DROP TABLE IF EXISTS #B;
    DROP TABLE IF EXISTS #G;
    CREATE TABLE #B (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, ID_EMPRESA INT NOT NULL DEFAULT (0), ID_PESSOA INT NOT NULL DEFAULT (0), NOSSO_NUMERO VARCHAR(11) NOT NULL DEFAULT (''),
                     DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NOT NULL DEFAULT (0), VENCIDO BIT NOT NULL DEFAULT (0), CODIGO VARCHAR(40) NOT NULL DEFAULT ('NAO_ENCONTRADO'),
                     MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N'Boleto não encontrado.'), BLOCO NVARCHAR(MAX) NOT NULL DEFAULT (N''),
                     DT_PAGAMENTO DATE NULL, PAGAR DECIMAL(18,2) NULL);
    CREATE TABLE #G (ID_EMPRESA INT NOT NULL, ID_PESSOA INT NOT NULL, EMPRESA NVARCHAR(150) NOT NULL DEFAULT (N''), CLIENTE NVARCHAR(150) NOT NULL DEFAULT (N''),
                     CODIGO VARCHAR(40) NOT NULL DEFAULT (''), MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), QTD INT NOT NULL, QTD_FORA INT NOT NULL, QTD_VENCIDOS INT NOT NULL,
                     TOTAL DECIMAL(18,2) NOT NULL, VENCIMENTO NVARCHAR(40) NOT NULL DEFAULT (N''), PARA NVARCHAR(2000) NOT NULL DEFAULT (N''), PRIMARY KEY (ID_EMPRESA, ID_PESSOA));

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
            SET @Msg = N'Você não tem permissão para ver os boletos.';
        IF @Msg = N'' AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR') = 0
            SET @Msg = N'Você não tem permissão para enviar boletos por e-mail.';
        IF @Msg = N''
            SET @Msg = COBR.fn_COBR_Segunda_Via_Data_Recusa(@DataPagamento);
        IF @Msg = N'' AND ISJSON(ISNULL(@Boletos, N'')) = 1
            INSERT INTO #B (ID_BOLETO)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Boletos) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
        IF @Msg = N'' AND NOT EXISTS (SELECT 1 FROM #B)
            SET @Msg = N'Escolha pelo menos um boleto.';

        IF @Msg = N''
        BEGIN
            SET @EtapaAtual = 'Regras';
            SET @Max = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_BOLETO_PDF_MAX'), 100);

            UPDATE t
               SET t.ID_EMPRESA = b.ID_EMPRESA, t.ID_PESSOA = b.ID_PESSOA, t.NOSSO_NUMERO = b.NOSSO_NUMERO_TEXTO, t.DT_VENCIMENTO = b.DT_VENCIMENTO, t.VALOR = b.VALOR,
                   t.VENCIDO = e.VENCIDO, t.CODIGO = r.CODIGO, t.MENSAGEM = r.MENSAGEM, t.DT_PAGAMENTO = sv.DT_PAGAMENTO, t.PAGAR = sv.TOTAL,
                   t.BLOCO = N'Referente: ' + CASE WHEN b.REFERENTE <> N'' THEN b.REFERENTE + CASE WHEN b.QTD_PARCELAS > 1 THEN N' - parcela ' ELSE N'' END ELSE N'parcela ' END
                             + CASE WHEN b.QTD_PARCELAS > 1 OR b.REFERENTE = N'' THEN CONVERT(NVARCHAR(6), b.PARCELA) + N'/' + CONVERT(NVARCHAR(6), b.QTD_PARCELAS) ELSE N'' END
                             + @LF + N'Valor: ' + SIS.fn_SIS_Formatar_Moeda(b.VALOR)
                             + @LF + N'Vencimento: ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + CASE WHEN e.VENCIDO = 1 THEN N' (vencido)' ELSE N'' END
                             + CASE WHEN sv.TOTAL IS NULL THEN N''
                                    ELSE @LF + N'Valor para pagar em ' + CONVERT(NVARCHAR(10), sv.DT_PAGAMENTO, 103) + N': ' + SIS.fn_SIS_Formatar_Moeda(sv.TOTAL)
                                         + CASE WHEN sv.MULTA > 0 AND sv.JUROS > 0 THEN N' (com multa de ' + SIS.fn_SIS_Formatar_Moeda(sv.MULTA) + N' e juros de ' + SIS.fn_SIS_Formatar_Moeda(sv.JUROS) + N')'
                                                WHEN sv.MULTA > 0 THEN N' (com multa de ' + SIS.fn_SIS_Formatar_Moeda(sv.MULTA) + N')'
                                                WHEN sv.JUROS > 0 THEN N' (com juros de ' + SIS.fn_SIS_Formatar_Moeda(sv.JUROS) + N')'
                                                ELSE N'' END END
                             + @LF + N'Linha digitável: ' + b.LINHA_DIGITAVEL_TEXTO
                             + CASE WHEN b.PIX_COPIA_COLA <> N'' THEN @LF + N'PIX copia e cola: ' + b.PIX_COPIA_COLA ELSE N'' END
            FROM #B t
            INNER JOIN COBR.vw_COBR_Boleto_Documento b ON b.ID_BOLETO = t.ID_BOLETO
            CROSS APPLY COBR.fn_COBR_Boleto_Encargos(b.ID_BOLETO, NULL) e
            CROSS APPLY COBR.fn_COBR_Boleto_Saida_Regra(b.ID_BOLETO, b.SITUACAO, b.HOMOLOGACAO, 0, 'ENVIAR') r
            OUTER APPLY COBR.fn_COBR_Boleto_Segunda_Via(b.ID_BOLETO, @DataPagamento) sv;

            SET @EtapaAtual = 'Um e-mail por cliente';
            INSERT INTO #G (ID_EMPRESA, ID_PESSOA, QTD, QTD_FORA, QTD_VENCIDOS, TOTAL)
            SELECT t.ID_EMPRESA, t.ID_PESSOA, SUM(CASE WHEN t.CODIGO = '' THEN 1 ELSE 0 END), SUM(CASE WHEN t.CODIGO <> '' THEN 1 ELSE 0 END),
                   SUM(CASE WHEN t.CODIGO = '' AND t.VENCIDO = 1 THEN 1 ELSE 0 END), SUM(CASE WHEN t.CODIGO = '' THEN t.VALOR ELSE 0 END)
            FROM #B t
            GROUP BY t.ID_EMPRESA, t.ID_PESSOA;

            -- a empresa sai com a razão social: é o beneficiário que o banco mostra ao cliente
            UPDATE g SET g.EMPRESA = e.RAZAO_SOCIAL, g.CLIENTE = p.NOME, g.PARA = m.EMAILS
            FROM #G g
            INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = g.ID_EMPRESA
            INNER JOIN CAD.Pessoa p  ON p.ID_PESSOA  = g.ID_PESSOA
            CROSS APPLY CAD.fn_CAD_Pessoa_Emails_Cobranca(g.ID_PESSOA) m;

            UPDATE g SET g.VENCIMENTO = CONVERT(NVARCHAR(10), d.DE, 103) + CASE d.DATAS WHEN 1 THEN N'' WHEN 2 THEN N' e ' + CONVERT(NVARCHAR(10), d.ATE, 103) ELSE N' a ' + CONVERT(NVARCHAR(10), d.ATE, 103) END
            FROM #G g
            INNER JOIN (SELECT t.ID_EMPRESA, t.ID_PESSOA, MIN(t.DT_VENCIMENTO) AS DE, MAX(t.DT_VENCIMENTO) AS ATE, COUNT(DISTINCT t.DT_VENCIMENTO) AS DATAS
                        FROM #B t WHERE t.CODIGO = '' GROUP BY t.ID_EMPRESA, t.ID_PESSOA) d ON d.ID_EMPRESA = g.ID_EMPRESA AND d.ID_PESSOA = g.ID_PESSOA;

            UPDATE g SET g.CODIGO = k.CODIGO,
                         g.MENSAGEM = CASE k.CODIGO WHEN 'NENHUM'          THEN CASE WHEN g.QTD_FORA = 1 THEN (SELECT MAX(t.MENSAGEM) FROM #B t WHERE t.ID_EMPRESA = g.ID_EMPRESA AND t.ID_PESSOA = g.ID_PESSOA)
                                                                                     ELSE N'Nenhum dos boletos deste cliente pode ir: veja o motivo de cada um.' END
                                                    WHEN 'ACIMA_DO_LIMITE' THEN N'No máximo ' + CONVERT(NVARCHAR(10), @Max) + N' boletos por e-mail (este cliente tem ' + CONVERT(NVARCHAR(10), g.QTD) + N').'
                                                    WHEN 'SEM_EMAIL'       THEN N'Cliente sem e-mail válido no cadastro.'
                                                    ELSE N'' END
            FROM #G g
            CROSS APPLY (SELECT CASE WHEN g.QTD = 0 THEN 'NENHUM' WHEN @Max > 0 AND g.QTD > @Max THEN 'ACIMA_DO_LIMITE' WHEN g.PARA = N'' THEN 'SEM_EMAIL' ELSE '' END AS CODIGO) k;

            SELECT @Clientes = COUNT(*), @Prontos = SUM(CASE WHEN g.CODIGO = '' THEN 1 ELSE 0 END) FROM #G g;

            SET @EtapaAtual = 'Textos';
            SET @Assunto     = LTRIM(RTRIM(SIS.fn_SIS_Parametro('COBR_EMAIL_ASSUNTO')));
            SET @Texto       = LTRIM(RTRIM(SIS.fn_SIS_Parametro('COBR_EMAIL_TEXTO')));
            SET @VencAssunto = LTRIM(RTRIM(SIS.fn_SIS_Parametro('COBR_EMAIL_VENCIDO_ASSUNTO')));
            SET @VencTexto   = LTRIM(RTRIM(SIS.fn_SIS_Parametro('COBR_EMAIL_VENCIDO_TEXTO')));
            IF @Assunto = N''     SET @Assunto     = N'Boleto - {EMPRESA}';
            IF @VencAssunto = N'' SET @VencAssunto = @Assunto;
            IF @VencTexto = N''   SET @VencTexto   = @Texto;
        END;

        SET @EtapaAtual = 'Resultado';
        SELECT CAST(CASE WHEN @Msg = N'' AND @Prontos > 0 THEN 1 ELSE 0 END AS BIT) AS SUCESSO_GERAL,
               CAST(CASE WHEN @Msg <> N'' THEN @Msg
                         WHEN @Prontos = 0 AND @Clientes = 1 THEN g.MENSAGEM
                         WHEN @Prontos = 0 THEN N'Nenhum e-mail pode sair: veja o motivo de cada cliente.'
                         ELSE CONVERT(NVARCHAR(10), @Prontos) + CASE WHEN @Prontos = 1 THEN N' e-mail pronto.' ELSE N' e-mails prontos.' END
                              + CASE WHEN @Clientes > @Prontos THEN N' ' + CONVERT(NVARCHAR(10), @Clientes - @Prontos) + CASE WHEN @Clientes - @Prontos = 1 THEN N' cliente de fora: veja o motivo.' ELSE N' clientes de fora: veja o motivo.' END ELSE N'' END
                    END AS NVARCHAR(400))                                          AS MENSAGEM_GERAL,
               g.ID_EMPRESA, g.EMPRESA, g.ID_PESSOA, g.CLIENTE, g.CODIGO, g.MENSAGEM, g.QTD, g.QTD_FORA, g.QTD_VENCIDOS, g.TOTAL,
               CAST(ISNULL((SELECT t.ID_BOLETO AS id, t.NOSSO_NUMERO AS nossoNumero, t.DT_VENCIMENTO AS vencimento, t.VALOR AS valor, t.VENCIDO AS vencido, t.DT_PAGAMENTO AS pagarEm, t.PAGAR AS pagar
                            FROM #B t WHERE t.ID_EMPRESA = g.ID_EMPRESA AND t.ID_PESSOA = g.ID_PESSOA AND t.CODIGO = ''
                            ORDER BY t.DT_VENCIMENTO, t.ID_BOLETO FOR JSON PATH), N'[]') AS NVARCHAR(MAX)) AS BOLETOS,
               CAST(ISNULL((SELECT t.ID_BOLETO AS id, t.NOSSO_NUMERO AS nossoNumero, t.CODIGO AS codigo, t.MENSAGEM AS mensagem
                            FROM #B t WHERE t.ID_EMPRESA = g.ID_EMPRESA AND t.ID_PESSOA = g.ID_PESSOA AND t.CODIGO <> ''
                            ORDER BY t.ID_BOLETO FOR JSON PATH), N'[]') AS NVARCHAR(MAX))     AS FORA,
               g.PARA                                                               AS EMAIL_PARA,
               CAST(CASE WHEN g.QTD = 0 THEN N'' ELSE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(m.ASSUNTO, N'{BOLETOS}', N''), N'|', N' '), N'{VALOR}', v.VALOR), N'{VENCIMENTO}', g.VENCIMENTO),
                         N'{EMPRESA}', g.EMPRESA), N'{CLIENTE}', g.CLIENTE), 200) END AS NVARCHAR(400)) AS EMAIL_ASSUNTO,
               CAST(CASE WHEN g.QTD = 0 THEN N'' ELSE REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(CONVERT(NVARCHAR(MAX), m.TEXTO), N'|', @LF), N'{VALOR}', v.VALOR), N'{VENCIMENTO}', g.VENCIMENTO),
                         N'{EMPRESA}', g.EMPRESA), N'{CLIENTE}', g.CLIENTE), N'{BOLETOS}', ISNULL(bl.BLOCOS, N'')) END AS NVARCHAR(MAX)) AS EMAIL_TEXTO
        FROM (SELECT 1 AS X) u
        LEFT JOIN #G g ON @Msg = N''
        OUTER APPLY (SELECT CASE WHEN g.QTD > 0 AND g.QTD_VENCIDOS = g.QTD THEN @VencAssunto ELSE @Assunto END AS ASSUNTO,
                            CASE WHEN g.QTD > 0 AND g.QTD_VENCIDOS = g.QTD THEN @VencTexto   ELSE @Texto   END AS TEXTO) m
        OUTER APPLY (SELECT SIS.fn_SIS_Formatar_Moeda(g.TOTAL) AS VALOR) v
        OUTER APPLY (SELECT STRING_AGG(t.BLOCO, @Separa) WITHIN GROUP (ORDER BY t.DT_VENCIMENTO, t.ID_BOLETO) AS BLOCOS
                     FROM #B t WHERE t.ID_EMPRESA = g.ID_EMPRESA AND t.ID_PESSOA = g.ID_PESSOA AND t.CODIGO = '') bl
        ORDER BY CASE WHEN g.CODIGO = '' THEN 1 ELSE 0 END, g.CLIENTE, g.EMPRESA, g.ID_PESSOA;

        DROP TABLE IF EXISTS #B;
        DROP TABLE IF EXISTS #G;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #B;
            DROP TABLE IF EXISTS #G;
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        END;
        THROW;
    END CATCH;
END;
GO

PRINT N'Pacote b6c concluído sem erro.';
GO

SET NOEXEC OFF;
GO
