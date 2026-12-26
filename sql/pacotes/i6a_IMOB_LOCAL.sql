/*******************************************************************************
  Pacote      : I6a - carga das unidades e vagas pela planilha (IMOB_Unidade_Carga_Gravar), com previa; banco continua 3.6
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 26/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote i5 ja rodado (banco 3.6).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/IMOB/I6a_Homologacao_Carga.sql, I2 e PF3.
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
-- Arquivo: sql/objetos/IMOB/IMOB.IMOB_Unidade_Carga_Gravar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Unidade_Carga_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Carga das unidades e das vagas de uma obra, vindas da planilha preenchida pela
                construtora (I6). Tudo ou nada, com número de lote. A mesma planilha pode voltar
                várias vezes, cada vez mais completa.
                @Unidades (JSON, uma linha por unidade): linha, bloco, tipo, numero,
                  numeroUnidade, pavimento, situacao, dormitorios, suites, banheiros, comodos,
                  areaPrivativa, areaPrivativaPadrao, areaPrivativaDiferente, areaVaranda,
                  areaGaragem, areaComum, areaTotal, areaDescoberta, fracaoIdeal, fracaoTerreno,
                  matricula, confrontacoes, vagas ("6, 7"), observacao, codigoAccess.
                @Vagas (JSON): linha, bloco, numero, local, coberta, area.
                Tipo e situação aceitam o texto da planilha ("Apartamento", "À venda"); número
                aceita vírgula. Regras:
                  - unidade que não existe entra com a situação da planilha (histórico com
                    ORIGEM CARGA); sem a situação ela FICA DE FORA, sem travar as outras;
                  - unidade que já existe é completada: célula em branco não apaga nada;
                  - a situação de quem já existe não muda por aqui (é na ficha, com motivo);
                  - em unidade vendida ou permutada, dado do contrato já preenchido não muda;
                  - bloco e vaga que não existem são criados; vaga que já é de outra unidade recusa.
                @SomenteConferir = 1 (padrão): só a prévia. Uma linha com erro, e nada entra.
                Permissão: INCLUIR, ALTERAR e SITUACAO em IMOB_UNIDADE (bloco novo: ALTERAR em
                IMOB_EMPREENDIMENTO).
                Devolve SUCESSO, MENSAGEM, QTD_NOVAS, QTD_ALTERADAS, QTD_IGUAIS, QTD_FORA,
                QTD_VAGAS, QTD_ERROS, ITENS (JSON: grupo, linha, nome, acao, situacao, detalhe)
                e ID_LOTE. ACAO: NOVA, ALTERA, IGUAL, FORA ou ERRO.

  Changelog:
    v1.0 (26/12/2026) - Criação (I6a).

  Homologação (LOCAL):
    -- sql/testes/IMOB/I6a_Homologacao_Carga.sql
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Unidade_Carga_Gravar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT,
    @Unidades          NVARCHAR(MAX),
    @Vagas             NVARCHAR(MAX) = NULL,
    @SomenteConferir   BIT           = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Unidade_Carga_Gravar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Usuario    NVARCHAR(100);
    DECLARE @Obra       NVARCHAR(100);
    DECLARE @Max INT = ISNULL(NULLIF(SIS.fn_SIS_Parametro_Inteiro('IMOB_LOTE_MAX'), 0), 300);
    DECLARE @Itens NVARCHAR(MAX) = N'[]', @Mensagem NVARCHAR(400), @Descricao NVARCHAR(400), @IdLote BIGINT;
    DECLARE @Novas INT = 0, @Alteradas INT = 0, @Iguais INT = 0, @Fora INT = 0, @QtdVagas INT = 0, @Erros INT = 0, @Total INT = 0;

    -- Como veio da planilha
    DECLARE @B TABLE (ID INT IDENTITY(1,1) PRIMARY KEY, LINHA INT NOT NULL, BLOCO NVARCHAR(MAX) NOT NULL, TIPO NVARCHAR(MAX) NOT NULL, NUMERO NVARCHAR(MAX) NOT NULL, NUMERO_UNIDADE NVARCHAR(MAX) NOT NULL,
        SITUACAO NVARCHAR(MAX) NOT NULL, PAVIMENTO NVARCHAR(MAX) NOT NULL, DORMITORIOS NVARCHAR(MAX) NOT NULL, SUITES NVARCHAR(MAX) NOT NULL, BANHEIROS NVARCHAR(MAX) NOT NULL, AREA_PRIVATIVA NVARCHAR(MAX) NOT NULL, AREA_PRIVATIVA_PADRAO NVARCHAR(MAX) NOT NULL, AREA_PRIVATIVA_DIFERENTE NVARCHAR(MAX) NOT NULL, AREA_VARANDA NVARCHAR(MAX) NOT NULL, AREA_GARAGEM NVARCHAR(MAX) NOT NULL, AREA_COMUM NVARCHAR(MAX) NOT NULL, AREA_TOTAL NVARCHAR(MAX) NOT NULL, AREA_DESCOBERTA NVARCHAR(MAX) NOT NULL, FRACAO_IDEAL NVARCHAR(MAX) NOT NULL, FRACAO_TERRENO NVARCHAR(MAX) NOT NULL,
        COMODOS NVARCHAR(MAX) NOT NULL, MATRICULA NVARCHAR(MAX) NOT NULL, CONFRONTACOES NVARCHAR(MAX) NOT NULL, OBSERVACAO NVARCHAR(MAX) NOT NULL, VAGAS NVARCHAR(MAX) NOT NULL, CODIGO_ACCESS NVARCHAR(MAX) NOT NULL);
    -- Já convertido. BLOCO_CHAVE: 0 = sem bloco, -1 = bloco novo
    DECLARE @U TABLE (ID INT NOT NULL PRIMARY KEY, LINHA INT NOT NULL, BLOCO NVARCHAR(400) NOT NULL, BLOCO_CHAVE INT NOT NULL, TIPO VARCHAR(12) NOT NULL, NUMERO NVARCHAR(400) NOT NULL, NUMERO_UNIDADE NVARCHAR(400) NOT NULL, SITUACAO VARCHAR(12) NOT NULL,
        PAVIMENTO SMALLINT NULL, DORMITORIOS TINYINT NULL, SUITES TINYINT NULL, BANHEIROS TINYINT NULL, AREA_PRIVATIVA DECIMAL(12,4) NULL, AREA_PRIVATIVA_PADRAO DECIMAL(12,4) NULL, AREA_PRIVATIVA_DIFERENTE DECIMAL(12,4) NULL, AREA_VARANDA DECIMAL(12,4) NULL, AREA_GARAGEM DECIMAL(12,4) NULL, AREA_COMUM DECIMAL(12,4) NULL, AREA_TOTAL DECIMAL(12,4) NULL, AREA_DESCOBERTA DECIMAL(12,4) NULL, FRACAO_IDEAL DECIMAL(9,6) NULL, FRACAO_TERRENO DECIMAL(12,4) NULL,
        COMODOS NVARCHAR(MAX) NOT NULL, MATRICULA NVARCHAR(MAX) NOT NULL, CONFRONTACOES NVARCHAR(MAX) NOT NULL, OBSERVACAO NVARCHAR(MAX) NOT NULL, CODIGO_ACCESS INT NULL,
        ID_UNIDADE INT NULL, SITUACAO_ANTES VARCHAR(12) NOT NULL DEFAULT (''), ACAO VARCHAR(10) NOT NULL DEFAULT ('NOVA'), DETALHE NVARCHAR(MAX) NOT NULL DEFAULT (N''), ERRO NVARCHAR(MAX) NOT NULL DEFAULT (N''));
    DECLARE @V TABLE (ID INT IDENTITY(1,1) PRIMARY KEY, LINHA INT NULL, BLOCO NVARCHAR(400) NOT NULL, BLOCO_CHAVE INT NOT NULL, NUMERO NVARCHAR(400) NOT NULL, LOCAL_VAGA NVARCHAR(MAX) NOT NULL, COBERTA BIT NULL, AREA DECIMAL(12,4) NULL,
        ID_U INT NULL, ID_VAGA INT NULL, UNIDADE_ANTES INT NULL, ACAO VARCHAR(10) NOT NULL DEFAULT ('NOVA'), ERRO NVARCHAR(MAX) NOT NULL DEFAULT (N''));
    DECLARE @C TABLE (ID_U INT NOT NULL, BLOCO NVARCHAR(400) NOT NULL, BLOCO_CHAVE INT NOT NULL, NUMERO NVARCHAR(400) NOT NULL);

    BEGIN TRY
        SET @SomenteConferir = ISNULL(@SomenteConferir, 1);
        SET @Vagas = ISNULL(NULLIF(@Vagas, N''), N'[]');

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'INCLUIR') = 0 OR SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'ALTERAR') = 0
           OR SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_UNIDADE', 'SITUACAO') = 0
            SET @Recusa = N'Você não tem permissão para carregar unidades.';
        ELSE IF ISNULL(ISJSON(@Unidades), 0) = 0 OR ISJSON(@Vagas) = 0
            SET @Recusa = N'Não foi possível ler a planilha.';

        IF @Recusa = N'' AND @SomenteConferir = 0 BEGIN TRANSACTION;
        IF @Recusa = N''
        BEGIN
            -- Trava a obra na gravação: duas cargas juntas não passam pela mesma conferência
            IF @SomenteConferir = 0
                SELECT @Obra = e.NOME FROM IMOB.Empreendimento e WITH (UPDLOCK, HOLDLOCK) WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1;
            ELSE
                SELECT @Obra = e.NOME FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.ATIVO = 1;
            IF @Obra IS NULL SET @Recusa = N'Escolha um empreendimento ativo.';
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Leitura da planilha';
            INSERT INTO @B (LINHA, BLOCO, TIPO, NUMERO, NUMERO_UNIDADE, SITUACAO, PAVIMENTO, DORMITORIOS, SUITES, BANHEIROS, AREA_PRIVATIVA, AREA_PRIVATIVA_PADRAO, AREA_PRIVATIVA_DIFERENTE, AREA_VARANDA, AREA_GARAGEM, AREA_COMUM, AREA_TOTAL, AREA_DESCOBERTA, FRACAO_IDEAL, FRACAO_TERRENO, COMODOS, MATRICULA, CONFRONTACOES, OBSERVACAO, VAGAS, CODIGO_ACCESS)
            SELECT ISNULL(TRY_CONVERT(INT, j.LINHA), 0), LTRIM(RTRIM(ISNULL(j.BLOCO, N''))), LTRIM(RTRIM(ISNULL(j.TIPO, N''))), UPPER(LTRIM(RTRIM(ISNULL(j.NUMERO, N'')))), UPPER(LTRIM(RTRIM(ISNULL(j.NUMERO_UNIDADE, N'')))), LTRIM(RTRIM(ISNULL(j.SITUACAO, N''))),
               LTRIM(RTRIM(ISNULL(j.PAVIMENTO, N''))),
               LTRIM(RTRIM(ISNULL(j.DORMITORIOS, N''))),
               LTRIM(RTRIM(ISNULL(j.SUITES, N''))),
               LTRIM(RTRIM(ISNULL(j.BANHEIROS, N''))),
               LTRIM(RTRIM(ISNULL(j.AREA_PRIVATIVA, N''))),
               LTRIM(RTRIM(ISNULL(j.AREA_PRIVATIVA_PADRAO, N''))),
               LTRIM(RTRIM(ISNULL(j.AREA_PRIVATIVA_DIFERENTE, N''))),
               LTRIM(RTRIM(ISNULL(j.AREA_VARANDA, N''))),
               LTRIM(RTRIM(ISNULL(j.AREA_GARAGEM, N''))),
               LTRIM(RTRIM(ISNULL(j.AREA_COMUM, N''))),
               LTRIM(RTRIM(ISNULL(j.AREA_TOTAL, N''))),
               LTRIM(RTRIM(ISNULL(j.AREA_DESCOBERTA, N''))),
               LTRIM(RTRIM(ISNULL(j.FRACAO_IDEAL, N''))),
               LTRIM(RTRIM(ISNULL(j.FRACAO_TERRENO, N''))),
               LTRIM(RTRIM(ISNULL(j.COMODOS, N''))), LTRIM(RTRIM(ISNULL(j.MATRICULA, N''))), LTRIM(RTRIM(ISNULL(j.CONFRONTACOES, N''))), LTRIM(RTRIM(ISNULL(j.OBSERVACAO, N''))), LTRIM(RTRIM(ISNULL(j.VAGAS, N''))), LTRIM(RTRIM(ISNULL(j.CODIGO_ACCESS, N'')))
            FROM OPENJSON(@Unidades) WITH
             (LINHA NVARCHAR(MAX) '$.linha', BLOCO NVARCHAR(MAX) '$.bloco', TIPO NVARCHAR(MAX) '$.tipo', NUMERO NVARCHAR(MAX) '$.numero', NUMERO_UNIDADE NVARCHAR(MAX) '$.numeroUnidade', SITUACAO NVARCHAR(MAX) '$.situacao',
              PAVIMENTO NVARCHAR(MAX) '$.pavimento',
              DORMITORIOS NVARCHAR(MAX) '$.dormitorios',
              SUITES NVARCHAR(MAX) '$.suites',
              BANHEIROS NVARCHAR(MAX) '$.banheiros',
              AREA_PRIVATIVA NVARCHAR(MAX) '$.areaPrivativa',
              AREA_PRIVATIVA_PADRAO NVARCHAR(MAX) '$.areaPrivativaPadrao',
              AREA_PRIVATIVA_DIFERENTE NVARCHAR(MAX) '$.areaPrivativaDiferente',
              AREA_VARANDA NVARCHAR(MAX) '$.areaVaranda',
              AREA_GARAGEM NVARCHAR(MAX) '$.areaGaragem',
              AREA_COMUM NVARCHAR(MAX) '$.areaComum',
              AREA_TOTAL NVARCHAR(MAX) '$.areaTotal',
              AREA_DESCOBERTA NVARCHAR(MAX) '$.areaDescoberta',
              FRACAO_IDEAL NVARCHAR(MAX) '$.fracaoIdeal',
              FRACAO_TERRENO NVARCHAR(MAX) '$.fracaoTerreno',
              COMODOS NVARCHAR(MAX) '$.comodos', MATRICULA NVARCHAR(MAX) '$.matricula', CONFRONTACOES NVARCHAR(MAX) '$.confrontacoes', OBSERVACAO NVARCHAR(MAX) '$.observacao', VAGAS NVARCHAR(MAX) '$.vagas', CODIGO_ACCESS NVARCHAR(MAX) '$.codigoAccess') j;
            SELECT @Total = COUNT(*) FROM @B;
            SET @Recusa = CASE WHEN @Total = 0 AND NOT EXISTS (SELECT 1 FROM OPENJSON(@Vagas)) THEN N'A planilha não tem nenhuma unidade preenchida.'
                               WHEN @Total > @Max THEN N'São ' + CONVERT(NVARCHAR(10), @Total) + N' unidades; o limite é ' + CONVERT(NVARCHAR(10), @Max) + N' de cada vez (parâmetro IMOB_LOTE_MAX).'
                               WHEN (SELECT COUNT(*) FROM OPENJSON(@Vagas)) > @Max THEN N'As vagas passam do limite de ' + CONVERT(NVARCHAR(10), @Max) + N' de cada vez (parâmetro IMOB_LOTE_MAX).' ELSE N'' END;
        END;

        IF @Recusa <> N''
        BEGIN
            IF @SomenteConferir = 0 AND @@TRANCOUNT > 0 COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(SIS.fn_SIS_Parametro_Numerar(@Recusa) AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_NOVAS, 0 AS QTD_ALTERADAS, 0 AS QTD_IGUAIS, 0 AS QTD_FORA, 0 AS QTD_VAGAS, 0 AS QTD_ERROS, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        -- Vírgula decimal, "Térreo", "1º" e "3,69%" como a pessoa escreve
        UPDATE b
           SET b.PAVIMENTO = CASE WHEN b.PAVIMENTO COLLATE Latin1_General_CI_AI = N'terreo' THEN N'0' ELSE REPLACE(REPLACE(b.PAVIMENTO, N'º', N''), N'°', N'') END,
               b.AREA_PRIVATIVA = CASE WHEN b.AREA_PRIVATIVA LIKE N'%,%' THEN REPLACE(REPLACE(b.AREA_PRIVATIVA, N'.', N''), N',', N'.') ELSE b.AREA_PRIVATIVA END,
               b.AREA_PRIVATIVA_PADRAO = CASE WHEN b.AREA_PRIVATIVA_PADRAO LIKE N'%,%' THEN REPLACE(REPLACE(b.AREA_PRIVATIVA_PADRAO, N'.', N''), N',', N'.') ELSE b.AREA_PRIVATIVA_PADRAO END,
               b.AREA_PRIVATIVA_DIFERENTE = CASE WHEN b.AREA_PRIVATIVA_DIFERENTE LIKE N'%,%' THEN REPLACE(REPLACE(b.AREA_PRIVATIVA_DIFERENTE, N'.', N''), N',', N'.') ELSE b.AREA_PRIVATIVA_DIFERENTE END,
               b.AREA_VARANDA = CASE WHEN b.AREA_VARANDA LIKE N'%,%' THEN REPLACE(REPLACE(b.AREA_VARANDA, N'.', N''), N',', N'.') ELSE b.AREA_VARANDA END,
               b.AREA_GARAGEM = CASE WHEN b.AREA_GARAGEM LIKE N'%,%' THEN REPLACE(REPLACE(b.AREA_GARAGEM, N'.', N''), N',', N'.') ELSE b.AREA_GARAGEM END,
               b.AREA_COMUM = CASE WHEN b.AREA_COMUM LIKE N'%,%' THEN REPLACE(REPLACE(b.AREA_COMUM, N'.', N''), N',', N'.') ELSE b.AREA_COMUM END,
               b.AREA_TOTAL = CASE WHEN b.AREA_TOTAL LIKE N'%,%' THEN REPLACE(REPLACE(b.AREA_TOTAL, N'.', N''), N',', N'.') ELSE b.AREA_TOTAL END,
               b.AREA_DESCOBERTA = CASE WHEN b.AREA_DESCOBERTA LIKE N'%,%' THEN REPLACE(REPLACE(b.AREA_DESCOBERTA, N'.', N''), N',', N'.') ELSE b.AREA_DESCOBERTA END,
               b.FRACAO_IDEAL = CASE WHEN b.FRACAO_IDEAL LIKE N'%,%' THEN REPLACE(REPLACE(b.FRACAO_IDEAL, N'.', N''), N',', N'.') ELSE b.FRACAO_IDEAL END,
               b.FRACAO_TERRENO = CASE WHEN b.FRACAO_TERRENO LIKE N'%,%' THEN REPLACE(REPLACE(b.FRACAO_TERRENO, N'.', N''), N',', N'.') ELSE b.FRACAO_TERRENO END
        FROM @B b;
        UPDATE b SET b.FRACAO_IDEAL = LTRIM(RTRIM(REPLACE(b.FRACAO_IDEAL, N'%', N''))) FROM @B b;

        INSERT INTO @U (ID, LINHA, BLOCO, BLOCO_CHAVE, TIPO, NUMERO, NUMERO_UNIDADE, SITUACAO, PAVIMENTO, DORMITORIOS, SUITES, BANHEIROS, AREA_PRIVATIVA, AREA_PRIVATIVA_PADRAO, AREA_PRIVATIVA_DIFERENTE, AREA_VARANDA, AREA_GARAGEM, AREA_COMUM, AREA_TOTAL, AREA_DESCOBERTA, FRACAO_IDEAL, FRACAO_TERRENO, COMODOS, MATRICULA, CONFRONTACOES, OBSERVACAO, CODIGO_ACCESS)
        SELECT b.ID, b.LINHA, LEFT(b.BLOCO, 400), CASE WHEN b.BLOCO = N'' THEN 0 ELSE ISNULL(x.ID_BLOCO, -1) END,
               CASE b.TIPO COLLATE Latin1_General_CI_AI WHEN N'apartamento' THEN 'APARTAMENTO' WHEN N'apto' THEN 'APARTAMENTO' WHEN N'apto.' THEN 'APARTAMENTO' WHEN N'sala' THEN 'SALA' WHEN N'loja' THEN 'LOJA' WHEN N'casa' THEN 'CASA' WHEN N'lote' THEN 'LOTE' ELSE '' END,
               LEFT(b.NUMERO, 400), LEFT(b.NUMERO_UNIDADE, 400),
               CASE b.SITUACAO COLLATE Latin1_General_CI_AI WHEN N'disponivel' THEN 'DISPONIVEL' WHEN N'a venda' THEN 'DISPONIVEL' WHEN N'reservada' THEN 'RESERVADA' WHEN N'vendida' THEN 'VENDIDA' WHEN N'permutada' THEN 'PERMUTADA' WHEN N'fora de venda' THEN 'FORA_VENDA' WHEN N'fora_venda' THEN 'FORA_VENDA' ELSE '' END,
               TRY_CONVERT(SMALLINT, NULLIF(b.PAVIMENTO, N'')),
               TRY_CONVERT(TINYINT, NULLIF(b.DORMITORIOS, N'')),
               TRY_CONVERT(TINYINT, NULLIF(b.SUITES, N'')),
               TRY_CONVERT(TINYINT, NULLIF(b.BANHEIROS, N'')),
               TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(b.AREA_PRIVATIVA, N''))),
               TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(b.AREA_PRIVATIVA_PADRAO, N''))),
               TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(b.AREA_PRIVATIVA_DIFERENTE, N''))),
               TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(b.AREA_VARANDA, N''))),
               TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(b.AREA_GARAGEM, N''))),
               TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(b.AREA_COMUM, N''))),
               TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(b.AREA_TOTAL, N''))),
               TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(b.AREA_DESCOBERTA, N''))),
               TRY_CONVERT(DECIMAL(9,6), TRY_CONVERT(FLOAT, NULLIF(b.FRACAO_IDEAL, N''))),
               TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(b.FRACAO_TERRENO, N''))),
               b.COMODOS, b.MATRICULA, b.CONFRONTACOES, b.OBSERVACAO, TRY_CONVERT(INT, NULLIF(b.CODIGO_ACCESS, N''))
        FROM @B b LEFT JOIN IMOB.Bloco x ON x.ID_EMPREENDIMENTO = @IdEmpreendimento AND x.NOME = b.BLOCO;

        UPDATE u SET u.ID_UNIDADE = t.ID_UNIDADE, u.SITUACAO_ANTES = t.SITUACAO, u.ACAO = 'IGUAL'
        FROM @U u INNER JOIN IMOB.Unidade t ON t.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(t.ID_BLOCO, 0) = u.BLOCO_CHAVE AND t.TIPO = u.TIPO AND t.NUMERO = u.NUMERO;
        UPDATE u SET u.ACAO = 'FORA', u.DETALHE = N'Fica de fora: falta a situação.'
        FROM @U u INNER JOIN @B b ON b.ID = u.ID WHERE u.ID_UNIDADE IS NULL AND b.SITUACAO = N'';

        SET @EtapaAtual = 'Conferência das unidades';
        UPDATE u
           SET u.ERRO = CONCAT(
                 CASE WHEN u.NUMERO = N'' THEN N'Falta o número. ' WHEN LEN(u.NUMERO) > 20 THEN N'Número com mais de 20 letras. ' END,
                 CASE WHEN LEN(u.NUMERO_UNIDADE) > 10 THEN N'Número da unidade com mais de 10 letras. ' END,
                 CASE WHEN u.TIPO = '' THEN N'Tipo: use apartamento, sala, loja, casa ou lote. ' END,
                 CASE WHEN b.SITUACAO <> N'' AND u.SITUACAO = '' THEN N'Situação: use disponível, reservada, vendida, permutada ou fora de venda. ' END,
                 CASE WHEN LEN(b.BLOCO) > 40 THEN N'Bloco com mais de 40 letras. ' END,
                 CASE WHEN EXISTS (SELECT 1 FROM IMOB.Bloco x WHERE x.ID_BLOCO = u.BLOCO_CHAVE AND x.ATIVO = 0) THEN N'O bloco está desativado ou na lixeira. ' END,
                 CASE WHEN n.CAMPOS IS NOT NULL THEN N'Número que não dá para ler em: ' + n.CAMPOS + N'. ' END,
                 CASE WHEN u.PAVIMENTO NOT BETWEEN -99 AND 999 THEN N'Pavimento: de -99 a 999. ' END,
                 CASE WHEN u.SUITES > u.DORMITORIOS THEN N'As suítes já contam nos dormitórios: não podem ser mais do que eles. ' END,
                 CASE WHEN u.AREA_PRIVATIVA < 0 OR u.AREA_PRIVATIVA_PADRAO < 0 OR u.AREA_PRIVATIVA_DIFERENTE < 0 OR u.AREA_VARANDA < 0 OR u.AREA_GARAGEM < 0 OR u.AREA_COMUM < 0 OR u.AREA_TOTAL < 0 OR u.AREA_DESCOBERTA < 0 OR u.FRACAO_TERRENO < 0 THEN N'A área não pode ser negativa. ' END,
                 CASE WHEN u.FRACAO_IDEAL <= 0 OR u.FRACAO_IDEAL > 100 THEN N'A fração ideal é um percentual maior que 0 e até 100. ' END,
                 CASE WHEN LEN(u.COMODOS) > 1000 THEN N'Cômodos: no máximo 1000 letras. ' 
                 WHEN LEN(u.MATRICULA) > 40 THEN N'Matrícula: no máximo 40 letras. ' 
                 WHEN LEN(u.CONFRONTACOES) > 1000 THEN N'Confrontações: no máximo 1000 letras. ' 
                 WHEN LEN(u.OBSERVACAO) > 1000 THEN N'Observação: no máximo 1000 letras. ' END,
                 CASE WHEN EXISTS (SELECT 1 FROM @U y WHERE y.ID <> u.ID AND y.BLOCO = u.BLOCO AND y.TIPO = u.TIPO AND y.NUMERO = u.NUMERO AND u.NUMERO <> N'') THEN N'A unidade está repetida na planilha. ' END,
                 CASE WHEN EXISTS (SELECT 1 FROM @U y WHERE y.ID <> u.ID AND y.BLOCO = u.BLOCO AND y.NUMERO_UNIDADE = u.NUMERO_UNIDADE AND u.NUMERO_UNIDADE <> N'') THEN N'O número da unidade está repetido na planilha. ' END,
                 CASE WHEN u.NUMERO_UNIDADE <> N'' AND EXISTS (SELECT 1 FROM IMOB.Unidade t WHERE t.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(t.ID_BLOCO, 0) = u.BLOCO_CHAVE AND t.NUMERO_UNIDADE = u.NUMERO_UNIDADE AND t.ID_UNIDADE <> ISNULL(u.ID_UNIDADE, 0))
                      THEN N'O número da unidade já é de outra unidade desta obra (veja também a lixeira). ' END,
                 CASE WHEN EXISTS (SELECT 1 FROM IMOB.Unidade t WHERE t.ID_UNIDADE = u.ID_UNIDADE AND t.ATIVO = 0) THEN N'A unidade está desativada ou na lixeira: reative antes. ' END,
                 CASE WHEN u.ID_UNIDADE IS NOT NULL AND u.SITUACAO <> '' AND u.SITUACAO <> u.SITUACAO_ANTES
                      THEN N'No sistema está ' + LOWER(IMOB.fn_IMOB_Situacao_Nome(u.SITUACAO_ANTES)) + N': mude a situação na ficha da unidade, com o motivo. ' END)
        FROM @U u INNER JOIN @B b ON b.ID = u.ID
        OUTER APPLY (SELECT STRING_AGG(c.ROTULO, N', ') WITHIN GROUP (ORDER BY c.ORDEM) AS CAMPOS
                     FROM (VALUES
                          (0, N'pavimento', b.PAVIMENTO, CASE WHEN u.PAVIMENTO IS NULL THEN 0 ELSE 1 END),
                          (1, N'dormitórios', b.DORMITORIOS, CASE WHEN u.DORMITORIOS IS NULL THEN 0 ELSE 1 END),
                          (2, N'suítes', b.SUITES, CASE WHEN u.SUITES IS NULL THEN 0 ELSE 1 END),
                          (3, N'banheiros', b.BANHEIROS, CASE WHEN u.BANHEIROS IS NULL THEN 0 ELSE 1 END),
                          (4, N'área privativa', b.AREA_PRIVATIVA, CASE WHEN u.AREA_PRIVATIVA IS NULL THEN 0 ELSE 1 END),
                          (5, N'área privativa padrão', b.AREA_PRIVATIVA_PADRAO, CASE WHEN u.AREA_PRIVATIVA_PADRAO IS NULL THEN 0 ELSE 1 END),
                          (6, N'área privativa diferente', b.AREA_PRIVATIVA_DIFERENTE, CASE WHEN u.AREA_PRIVATIVA_DIFERENTE IS NULL THEN 0 ELSE 1 END),
                          (7, N'área da varanda', b.AREA_VARANDA, CASE WHEN u.AREA_VARANDA IS NULL THEN 0 ELSE 1 END),
                          (8, N'área da garagem', b.AREA_GARAGEM, CASE WHEN u.AREA_GARAGEM IS NULL THEN 0 ELSE 1 END),
                          (9, N'área comum', b.AREA_COMUM, CASE WHEN u.AREA_COMUM IS NULL THEN 0 ELSE 1 END),
                          (10, N'área total', b.AREA_TOTAL, CASE WHEN u.AREA_TOTAL IS NULL THEN 0 ELSE 1 END),
                          (11, N'área descoberta', b.AREA_DESCOBERTA, CASE WHEN u.AREA_DESCOBERTA IS NULL THEN 0 ELSE 1 END),
                          (12, N'fração ideal', b.FRACAO_IDEAL, CASE WHEN u.FRACAO_IDEAL IS NULL THEN 0 ELSE 1 END),
                          (13, N'fração do terreno', b.FRACAO_TERRENO, CASE WHEN u.FRACAO_TERRENO IS NULL THEN 0 ELSE 1 END),
                          (99, N'código do Access', b.CODIGO_ACCESS, CASE WHEN u.CODIGO_ACCESS IS NULL THEN 0 ELSE 1 END)) c (ORDEM, ROTULO, VEIO, LIDO)
                     WHERE c.VEIO <> N'' AND c.LIDO = 0) n;

        -- O que muda em quem já existe
        UPDATE u
           SET u.ACAO = CASE WHEN d.MUDA IS NULL THEN u.ACAO ELSE 'ALTERA' END, u.DETALHE = ISNULL(N'Completa ou altera: ' + d.MUDA + N'.', N''),
               u.ERRO = CONCAT(u.ERRO, CASE WHEN u.SITUACAO_ANTES IN ('VENDIDA', 'PERMUTADA') AND d.CONTRATO IS NOT NULL THEN N'A unidade está ' + LOWER(IMOB.fn_IMOB_Situacao_Nome(u.SITUACAO_ANTES)) + N' e o contrato foi feito com os dados do sistema (' + d.CONTRATO + N'): altere na ficha, com o motivo. ' END)
        FROM @U u INNER JOIN IMOB.Unidade t ON t.ID_UNIDADE = u.ID_UNIDADE
        CROSS APPLY (SELECT STRING_AGG(CASE WHEN c.MUDOU = 1 THEN c.ROTULO END, N', ') WITHIN GROUP (ORDER BY c.ORDEM) AS MUDA,
                            STRING_AGG(CASE WHEN c.MUDOU = 1 AND c.TRAVA = 1 THEN c.ROTULO END, N', ') WITHIN GROUP (ORDER BY c.ORDEM) AS CONTRATO
                     FROM (VALUES
                      (1, N'número da unidade', CASE WHEN u.NUMERO_UNIDADE <> '' AND u.NUMERO_UNIDADE <> t.NUMERO_UNIDADE THEN 1 ELSE 0 END, CASE WHEN t.NUMERO_UNIDADE <> '' THEN 1 ELSE 0 END),
                      (2, N'pavimento', CASE WHEN u.PAVIMENTO <> t.PAVIMENTO OR (u.PAVIMENTO IS NOT NULL AND t.PAVIMENTO IS NULL) THEN 1 ELSE 0 END, 0),
                      (3, N'dormitórios', CASE WHEN u.DORMITORIOS <> t.DORMITORIOS OR (u.DORMITORIOS IS NOT NULL AND t.DORMITORIOS IS NULL) THEN 1 ELSE 0 END, 0),
                      (4, N'suítes', CASE WHEN u.SUITES <> t.SUITES OR (u.SUITES IS NOT NULL AND t.SUITES IS NULL) THEN 1 ELSE 0 END, 0),
                      (5, N'banheiros', CASE WHEN u.BANHEIROS <> t.BANHEIROS OR (u.BANHEIROS IS NOT NULL AND t.BANHEIROS IS NULL) THEN 1 ELSE 0 END, 0),
                      (6, N'área privativa', CASE WHEN u.AREA_PRIVATIVA <> t.AREA_PRIVATIVA OR (u.AREA_PRIVATIVA IS NOT NULL AND t.AREA_PRIVATIVA IS NULL) THEN 1 ELSE 0 END, CASE WHEN t.AREA_PRIVATIVA IS NOT NULL THEN 1 ELSE 0 END),
                      (7, N'área privativa padrão', CASE WHEN u.AREA_PRIVATIVA_PADRAO <> t.AREA_PRIVATIVA_PADRAO OR (u.AREA_PRIVATIVA_PADRAO IS NOT NULL AND t.AREA_PRIVATIVA_PADRAO IS NULL) THEN 1 ELSE 0 END, CASE WHEN t.AREA_PRIVATIVA_PADRAO IS NOT NULL THEN 1 ELSE 0 END),
                      (8, N'área privativa diferente', CASE WHEN u.AREA_PRIVATIVA_DIFERENTE <> t.AREA_PRIVATIVA_DIFERENTE OR (u.AREA_PRIVATIVA_DIFERENTE IS NOT NULL AND t.AREA_PRIVATIVA_DIFERENTE IS NULL) THEN 1 ELSE 0 END, CASE WHEN t.AREA_PRIVATIVA_DIFERENTE IS NOT NULL THEN 1 ELSE 0 END),
                      (9, N'área da varanda', CASE WHEN u.AREA_VARANDA <> t.AREA_VARANDA OR (u.AREA_VARANDA IS NOT NULL AND t.AREA_VARANDA IS NULL) THEN 1 ELSE 0 END, 0),
                      (10, N'área da garagem', CASE WHEN u.AREA_GARAGEM <> t.AREA_GARAGEM OR (u.AREA_GARAGEM IS NOT NULL AND t.AREA_GARAGEM IS NULL) THEN 1 ELSE 0 END, 0),
                      (11, N'área comum', CASE WHEN u.AREA_COMUM <> t.AREA_COMUM OR (u.AREA_COMUM IS NOT NULL AND t.AREA_COMUM IS NULL) THEN 1 ELSE 0 END, CASE WHEN t.AREA_COMUM IS NOT NULL THEN 1 ELSE 0 END),
                      (12, N'área total', CASE WHEN u.AREA_TOTAL <> t.AREA_TOTAL OR (u.AREA_TOTAL IS NOT NULL AND t.AREA_TOTAL IS NULL) THEN 1 ELSE 0 END, CASE WHEN t.AREA_TOTAL IS NOT NULL THEN 1 ELSE 0 END),
                      (13, N'área descoberta', CASE WHEN u.AREA_DESCOBERTA <> t.AREA_DESCOBERTA OR (u.AREA_DESCOBERTA IS NOT NULL AND t.AREA_DESCOBERTA IS NULL) THEN 1 ELSE 0 END, CASE WHEN t.AREA_DESCOBERTA IS NOT NULL THEN 1 ELSE 0 END),
                      (14, N'fração ideal', CASE WHEN u.FRACAO_IDEAL <> t.FRACAO_IDEAL OR (u.FRACAO_IDEAL IS NOT NULL AND t.FRACAO_IDEAL IS NULL) THEN 1 ELSE 0 END, CASE WHEN t.FRACAO_IDEAL IS NOT NULL THEN 1 ELSE 0 END),
                      (15, N'fração do terreno', CASE WHEN u.FRACAO_TERRENO <> t.FRACAO_TERRENO OR (u.FRACAO_TERRENO IS NOT NULL AND t.FRACAO_TERRENO IS NULL) THEN 1 ELSE 0 END, CASE WHEN t.FRACAO_TERRENO IS NOT NULL THEN 1 ELSE 0 END),
                      (20, N'cômodos', CASE WHEN u.COMODOS <> N'' AND u.COMODOS <> t.COMODOS THEN 1 ELSE 0 END, 0),
                      (21, N'matrícula', CASE WHEN u.MATRICULA <> N'' AND u.MATRICULA <> t.MATRICULA THEN 1 ELSE 0 END, 0),
                      (22, N'confrontações', CASE WHEN u.CONFRONTACOES <> N'' AND u.CONFRONTACOES <> t.CONFRONTACOES THEN 1 ELSE 0 END, 0),
                      (23, N'observação', CASE WHEN u.OBSERVACAO <> N'' AND u.OBSERVACAO <> t.OBSERVACAO THEN 1 ELSE 0 END, 0),
                      (30, N'código do Access', CASE WHEN u.CODIGO_ACCESS IS NOT NULL AND t.CODIGO_ACCESS IS NULL THEN 1 ELSE 0 END, 0)) c (ORDEM, ROTULO, MUDOU, TRAVA)) d;

        SET @EtapaAtual = 'Conferência das vagas';
        INSERT INTO @V (LINHA, BLOCO, BLOCO_CHAVE, NUMERO, LOCAL_VAGA, COBERTA, AREA, ERRO)
        SELECT ISNULL(TRY_CONVERT(INT, j.LINHA), 0), LEFT(k.BLOCO, 400), CASE WHEN k.BLOCO = N'' THEN 0 ELSE ISNULL(x.ID_BLOCO, -1) END,
               LEFT(CASE WHEN k.NUMERO <> N'' AND k.NUMERO NOT LIKE N'%[^0-9]%' AND LEN(k.NUMERO) <= 9 THEN CONVERT(NVARCHAR(20), CONVERT(INT, k.NUMERO)) ELSE k.NUMERO END, 400),
               LTRIM(RTRIM(ISNULL(j.LOCAL_VAGA, N''))), k.COBERTA, TRY_CONVERT(DECIMAL(12,4), TRY_CONVERT(FLOAT, NULLIF(k.AREA, N''))),
               CONCAT(CASE WHEN k.NUMERO = N'' THEN N'Falta o número da vaga. ' END,
                      CASE WHEN k.COBERTA IS NULL AND ISNULL(j.COBERTA, N'') <> N'' THEN N'Coberta: use Sim ou Não. ' END,
                      CASE WHEN k.AREA <> N'' AND ISNULL(TRY_CONVERT(FLOAT, k.AREA), 0) <= 0 THEN N'A área tem de ser um número maior que zero. ' END,
                      CASE WHEN LEN(k.BLOCO) > 40 THEN N'Bloco com mais de 40 letras. ' END,
                      CASE WHEN LEN(j.LOCAL_VAGA) > 60 THEN N'Local com mais de 60 letras. ' END,
                      CASE WHEN x.ATIVO = 0 THEN N'O bloco está desativado ou na lixeira. ' END)
        FROM OPENJSON(@Vagas) WITH (LINHA NVARCHAR(MAX) '$.linha', BLOCO NVARCHAR(MAX) '$.bloco', NUMERO NVARCHAR(MAX) '$.numero', LOCAL_VAGA NVARCHAR(MAX) '$.local', COBERTA NVARCHAR(MAX) '$.coberta', AREA NVARCHAR(MAX) '$.area') j
        CROSS APPLY (SELECT LTRIM(RTRIM(ISNULL(j.BLOCO, N''))) AS BLOCO, UPPER(LTRIM(RTRIM(ISNULL(j.NUMERO, N'')))) AS NUMERO,
                            CASE WHEN j.AREA LIKE N'%,%' THEN REPLACE(REPLACE(j.AREA, N'.', N''), N',', N'.') ELSE LTRIM(RTRIM(ISNULL(j.AREA, N''))) END AS AREA,
                            CAST(CASE LTRIM(RTRIM(ISNULL(j.COBERTA, N''))) COLLATE Latin1_General_CI_AI WHEN N'sim' THEN 1 WHEN N's' THEN 1 WHEN N'true' THEN 1 WHEN N'1' THEN 1 WHEN N'nao' THEN 0 WHEN N'n' THEN 0 WHEN N'false' THEN 0 WHEN N'0' THEN 0 END AS BIT) AS COBERTA) k
        LEFT JOIN IMOB.Bloco x ON x.ID_EMPREENDIMENTO = @IdEmpreendimento AND x.NOME = k.BLOCO;

        -- Vagas citadas na coluna Vagas da unidade: a do bloco dela, se houver; senão, a da obra
        INSERT INTO @C (ID_U, BLOCO, BLOCO_CHAVE, NUMERO)
        SELECT DISTINCT u.ID, CASE WHEN r.DO_BLOCO = 1 THEN u.BLOCO ELSE N'' END, CASE WHEN r.DO_BLOCO = 1 THEN u.BLOCO_CHAVE ELSE 0 END, m.NUMERO
        FROM @U u INNER JOIN @B b ON b.ID = u.ID
        CROSS APPLY STRING_SPLIT(REPLACE(REPLACE(REPLACE(REPLACE(b.VAGAS, N';', N','), N'/', N','), N' e ', N','), NCHAR(10), N','), N',') s
        CROSS APPLY (SELECT UPPER(LTRIM(RTRIM(s.value))) AS TEXTO) p
        CROSS APPLY (SELECT LEFT(CASE WHEN p.TEXTO NOT LIKE N'%[^0-9]%' AND LEN(p.TEXTO) <= 9 THEN CONVERT(NVARCHAR(20), CONVERT(INT, p.TEXTO)) ELSE p.TEXTO END, 400) AS NUMERO) m
        CROSS APPLY (SELECT CASE WHEN u.BLOCO <> N'' AND (EXISTS (SELECT 1 FROM @V v WHERE v.BLOCO = u.BLOCO AND v.NUMERO = m.NUMERO)
                                                          OR EXISTS (SELECT 1 FROM IMOB.Vaga v WHERE v.ID_BLOCO = u.BLOCO_CHAVE AND v.NUMERO = m.NUMERO)) THEN 1 ELSE 0 END AS DO_BLOCO) r
        WHERE p.TEXTO <> N'' AND u.ACAO <> 'FORA';
        INSERT INTO @V (LINHA, BLOCO, BLOCO_CHAVE, NUMERO, LOCAL_VAGA)
        SELECT DISTINCT NULL, c.BLOCO, c.BLOCO_CHAVE, c.NUMERO, N'' FROM @C c WHERE NOT EXISTS (SELECT 1 FROM @V v WHERE v.BLOCO = c.BLOCO AND v.NUMERO = c.NUMERO);
        UPDATE v SET v.ID_U = c.ID_U FROM @V v INNER JOIN (SELECT BLOCO, NUMERO, MIN(ID_U) AS ID_U FROM @C GROUP BY BLOCO, NUMERO) c ON c.BLOCO = v.BLOCO AND c.NUMERO = v.NUMERO;
        UPDATE v SET v.ID_VAGA = t.ID_VAGA, v.UNIDADE_ANTES = t.ID_UNIDADE,
                     v.ACAO = CASE WHEN (v.ID_U IS NOT NULL AND t.ID_UNIDADE IS NULL) OR (v.LOCAL_VAGA <> N'' AND v.LOCAL_VAGA <> t.LOCAL_VAGA) OR v.COBERTA <> t.COBERTA OR (v.AREA IS NOT NULL AND v.AREA <> ISNULL(t.AREA, 0)) THEN 'ALTERA' ELSE 'IGUAL' END,
                     v.ERRO = CONCAT(v.ERRO, CASE WHEN t.ATIVO = 0 THEN N'A vaga está desativada ou na lixeira: reative antes. ' END,
                                             CASE WHEN v.ID_U IS NOT NULL AND t.ID_UNIDADE <> ISNULL(u.ID_UNIDADE, 0) THEN N'A vaga já é da unidade ' + IMOB.fn_IMOB_Unidade_Nome(o.TIPO, o.NUMERO) + N': deixe-a livre antes de passar para outra. ' END)
        FROM @V v
        CROSS APPLY (SELECT TOP 1 x.* FROM IMOB.Vaga x WHERE x.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(x.ID_BLOCO, 0) = v.BLOCO_CHAVE
                       AND (x.NUMERO = v.NUMERO OR (v.NUMERO NOT LIKE N'%[^0-9]%' AND TRY_CONVERT(BIGINT, x.NUMERO) = TRY_CONVERT(BIGINT, v.NUMERO))) ORDER BY CASE WHEN x.NUMERO = v.NUMERO THEN 0 ELSE 1 END, x.ID_VAGA) t
        LEFT JOIN @U u ON u.ID = v.ID_U LEFT JOIN IMOB.Unidade o ON o.ID_UNIDADE = t.ID_UNIDADE
        WHERE v.NUMERO <> N'';
        UPDATE v
           SET v.ERRO = CONCAT(v.ERRO, CASE WHEN LEN(v.NUMERO) > 10 THEN N'Número da vaga com mais de 10 letras. ' END,
                     CASE WHEN EXISTS (SELECT 1 FROM @V y WHERE y.ID <> v.ID AND y.BLOCO = v.BLOCO AND y.NUMERO = v.NUMERO AND v.NUMERO <> N'') THEN N'A vaga está repetida na planilha. ' END,
                     CASE WHEN (SELECT COUNT(*) FROM @C c WHERE c.BLOCO = v.BLOCO AND c.NUMERO = v.NUMERO) > 1 THEN N'A vaga está em mais de uma unidade da planilha. ' END)
        FROM @V v;
        UPDATE v SET v.ACAO = 'ERRO' FROM @V v WHERE v.ERRO <> N'';
        UPDATE u SET u.ACAO = 'ERRO' FROM @U u WHERE u.ERRO <> N'';

        IF (EXISTS (SELECT 1 FROM @U u WHERE u.BLOCO_CHAVE = -1 AND u.ACAO <> 'FORA') OR EXISTS (SELECT 1 FROM @V v WHERE v.BLOCO_CHAVE = -1))
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_EMPREENDIMENTO', 'ALTERAR') = 0
            SET @Recusa = N'A planilha traz bloco novo e você não tem permissão para incluir blocos (tela Empreendimentos).';

        SELECT @Novas = ISNULL(SUM(CASE WHEN ACAO = 'NOVA' THEN 1 ELSE 0 END), 0), @Alteradas = ISNULL(SUM(CASE WHEN ACAO = 'ALTERA' THEN 1 ELSE 0 END), 0), @Iguais = ISNULL(SUM(CASE WHEN ACAO = 'IGUAL' THEN 1 ELSE 0 END), 0),
               @Fora = ISNULL(SUM(CASE WHEN ACAO = 'FORA' THEN 1 ELSE 0 END), 0), @Erros = ISNULL(SUM(CASE WHEN ACAO = 'ERRO' THEN 1 ELSE 0 END), 0) FROM @U;
        SELECT @QtdVagas = ISNULL(SUM(CASE WHEN ACAO IN ('NOVA', 'ALTERA') THEN 1 ELSE 0 END), 0), @Erros = @Erros + ISNULL(SUM(CASE WHEN ACAO = 'ERRO' THEN 1 ELSE 0 END), 0) FROM @V;

        SET @Itens = ISNULL((SELECT x.grupo, x.linha, x.nome, x.acao, x.situacao, x.detalhe
            FROM (SELECT 'UNIDADE' AS grupo, u.LINHA AS linha, CONCAT(NULLIF(u.BLOCO, N'') + N', ', IMOB.fn_IMOB_Unidade_Nome(u.TIPO, LEFT(u.NUMERO, 20))) AS nome, u.ACAO AS acao,
                         CASE WHEN u.SITUACAO <> '' OR u.SITUACAO_ANTES <> '' THEN IMOB.fn_IMOB_Situacao_Nome(COALESCE(NULLIF(u.SITUACAO, ''), u.SITUACAO_ANTES)) ELSE N'' END AS situacao,
                         LTRIM(RTRIM(CASE WHEN u.ERRO <> N'' THEN u.ERRO ELSE u.DETALHE END)) AS detalhe, 1 AS GR, u.ID AS ORDEM FROM @U u
                  UNION ALL
                  SELECT 'VAGA', v.LINHA, CONCAT(NULLIF(v.BLOCO, N'') + N', ', N'Vaga ' + v.NUMERO), v.ACAO, N'',
                         LTRIM(RTRIM(CASE WHEN v.ERRO <> N'' THEN v.ERRO WHEN u.ID IS NOT NULL THEN N'Da unidade ' + IMOB.fn_IMOB_Unidade_Nome(u.TIPO, LEFT(u.NUMERO, 20)) + N'.' WHEN v.UNIDADE_ANTES IS NULL THEN N'Livre.' ELSE N'' END)), 2, v.ID FROM @V v LEFT JOIN @U u ON u.ID = v.ID_U) x
            ORDER BY x.GR, x.ORDEM FOR JSON PATH, INCLUDE_NULL_VALUES), N'[]');

        SET @Mensagem = CASE
            WHEN @Recusa <> N'' THEN @Recusa
            WHEN @Erros > 0 THEN N'Nada foi gravado. Linhas a corrigir na planilha: ' + CONVERT(NVARCHAR(10), @Erros) + N'.'
            ELSE CONCAT(CASE WHEN @SomenteConferir = 1 THEN N'Prévia: ' ELSE N'Carga gravada: ' END, @Novas, N' unidades novas, ', @Alteradas, N' completadas ou alteradas, ', @Iguais, N' sem mudança, ', @Fora, N' de fora (falta a situação); vagas: ', @QtdVagas, N'.') END;

        IF @Recusa <> N'' OR @Erros > 0 OR @SomenteConferir = 1 OR @Novas + @Alteradas + @QtdVagas = 0
        BEGIN
            IF @SomenteConferir = 0 AND @@TRANCOUNT > 0 COMMIT TRANSACTION;   -- nada foi gravado: só solta a trava
            IF @SomenteConferir = 0 AND @Recusa = N'' AND @Erros = 0 SET @Mensagem = N'Não há nada novo para gravar.';
            SELECT CAST(CASE WHEN @Recusa = N'' AND @Erros = 0 AND @SomenteConferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO, CAST(@Mensagem AS NVARCHAR(400)) AS MENSAGEM, @Novas AS QTD_NOVAS, @Alteradas AS QTD_ALTERADAS, @Iguais AS QTD_IGUAIS, @Fora AS QTD_FORA,
                   @QtdVagas AS QTD_VAGAS, @Erros AS QTD_ERROS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @Usuario = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
        SET @Descricao = LEFT(N'Carga da planilha de unidades: ' + @Obra, 400);
        SET @Total = @Novas + @Alteradas + @QtdVagas;
        EXEC SIS.SIS_Lote_Gerar @IdUsuario = @IdUsuario, @Origem = 'IMOB_CARGA', @Descricao = @Descricao, @TabelaReferencia = N'IMOB.Empreendimento', @IdReferencia = @IdEmpreendimento, @IdLote = @IdLote OUTPUT;

        INSERT INTO IMOB.Bloco (ID_EMPREENDIMENTO, NOME, ORDEM, USUARIO_CRIACAO)
        SELECT @IdEmpreendimento, x.BLOCO, ISNULL((SELECT MAX(b.ORDEM) FROM IMOB.Bloco b WHERE b.ID_EMPREENDIMENTO = @IdEmpreendimento), 0) + ROW_NUMBER() OVER (ORDER BY x.BLOCO), @Usuario
        FROM (SELECT u.BLOCO FROM @U u WHERE u.BLOCO_CHAVE = -1 AND u.ACAO <> 'FORA' UNION SELECT v.BLOCO FROM @V v WHERE v.BLOCO_CHAVE = -1) x;
        UPDATE u SET u.BLOCO_CHAVE = b.ID_BLOCO FROM @U u INNER JOIN IMOB.Bloco b ON b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.NOME = u.BLOCO WHERE u.BLOCO_CHAVE = -1;
        UPDATE v SET v.BLOCO_CHAVE = b.ID_BLOCO FROM @V v INNER JOIN IMOB.Bloco b ON b.ID_EMPREENDIMENTO = @IdEmpreendimento AND b.NOME = v.BLOCO WHERE v.BLOCO_CHAVE = -1;

        INSERT INTO IMOB.Unidade (ID_EMPREENDIMENTO, ID_BLOCO, TIPO, NUMERO, NUMERO_UNIDADE, SITUACAO, PAVIMENTO, DORMITORIOS, SUITES, BANHEIROS, AREA_PRIVATIVA, AREA_PRIVATIVA_PADRAO, AREA_PRIVATIVA_DIFERENTE, AREA_VARANDA, AREA_GARAGEM, AREA_COMUM, AREA_TOTAL, AREA_DESCOBERTA, FRACAO_IDEAL, FRACAO_TERRENO,
                                  COMODOS, MATRICULA, CONFRONTACOES, OBSERVACAO, CODIGO_ACCESS, ID_LOTE, USUARIO_CRIACAO)
        SELECT @IdEmpreendimento, NULLIF(u.BLOCO_CHAVE, 0), u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, u.SITUACAO, u.PAVIMENTO, u.DORMITORIOS, u.SUITES, u.BANHEIROS, u.AREA_PRIVATIVA, u.AREA_PRIVATIVA_PADRAO, u.AREA_PRIVATIVA_DIFERENTE, u.AREA_VARANDA, u.AREA_GARAGEM, u.AREA_COMUM, u.AREA_TOTAL, u.AREA_DESCOBERTA, u.FRACAO_IDEAL, u.FRACAO_TERRENO,
               u.COMODOS, u.MATRICULA, u.CONFRONTACOES, u.OBSERVACAO, u.CODIGO_ACCESS, @IdLote, @Usuario
        FROM @U u WHERE u.ACAO = 'NOVA' ORDER BY u.ID;
        UPDATE u SET u.ID_UNIDADE = t.ID_UNIDADE
        FROM @U u INNER JOIN IMOB.Unidade t ON t.ID_EMPREENDIMENTO = @IdEmpreendimento AND ISNULL(t.ID_BLOCO, 0) = u.BLOCO_CHAVE AND t.TIPO = u.TIPO AND t.NUMERO = u.NUMERO WHERE u.ACAO = 'NOVA';
        INSERT INTO IMOB.Unidade_Situacao (ID_UNIDADE, SITUACAO, MOTIVO, ORIGEM, USUARIO_CRIACAO)
        SELECT u.ID_UNIDADE, u.SITUACAO, N'Carga da planilha (lote ' + CONVERT(NVARCHAR(20), @IdLote) + N')', 'CARGA', @Usuario FROM @U u WHERE u.ACAO = 'NOVA';

        UPDATE t
           SET t.NUMERO_UNIDADE = CASE WHEN u.NUMERO_UNIDADE <> N'' THEN u.NUMERO_UNIDADE ELSE t.NUMERO_UNIDADE END,
                       t.PAVIMENTO = ISNULL(u.PAVIMENTO, t.PAVIMENTO),
                       t.DORMITORIOS = ISNULL(u.DORMITORIOS, t.DORMITORIOS),
                       t.SUITES = ISNULL(u.SUITES, t.SUITES),
                       t.BANHEIROS = ISNULL(u.BANHEIROS, t.BANHEIROS),
                       t.AREA_PRIVATIVA = ISNULL(u.AREA_PRIVATIVA, t.AREA_PRIVATIVA),
                       t.AREA_PRIVATIVA_PADRAO = ISNULL(u.AREA_PRIVATIVA_PADRAO, t.AREA_PRIVATIVA_PADRAO),
                       t.AREA_PRIVATIVA_DIFERENTE = ISNULL(u.AREA_PRIVATIVA_DIFERENTE, t.AREA_PRIVATIVA_DIFERENTE),
                       t.AREA_VARANDA = ISNULL(u.AREA_VARANDA, t.AREA_VARANDA),
                       t.AREA_GARAGEM = ISNULL(u.AREA_GARAGEM, t.AREA_GARAGEM),
                       t.AREA_COMUM = ISNULL(u.AREA_COMUM, t.AREA_COMUM),
                       t.AREA_TOTAL = ISNULL(u.AREA_TOTAL, t.AREA_TOTAL),
                       t.AREA_DESCOBERTA = ISNULL(u.AREA_DESCOBERTA, t.AREA_DESCOBERTA),
                       t.FRACAO_IDEAL = ISNULL(u.FRACAO_IDEAL, t.FRACAO_IDEAL),
                       t.FRACAO_TERRENO = ISNULL(u.FRACAO_TERRENO, t.FRACAO_TERRENO),
                       t.COMODOS = CASE WHEN u.COMODOS <> N'' THEN u.COMODOS ELSE t.COMODOS END,
                       t.MATRICULA = CASE WHEN u.MATRICULA <> N'' THEN u.MATRICULA ELSE t.MATRICULA END,
                       t.CONFRONTACOES = CASE WHEN u.CONFRONTACOES <> N'' THEN u.CONFRONTACOES ELSE t.CONFRONTACOES END,
                       t.OBSERVACAO = CASE WHEN u.OBSERVACAO <> N'' THEN u.OBSERVACAO ELSE t.OBSERVACAO END,
                       t.CODIGO_ACCESS = ISNULL(t.CODIGO_ACCESS, u.CODIGO_ACCESS), t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Unidade t INNER JOIN @U u ON u.ID_UNIDADE = t.ID_UNIDADE WHERE u.ACAO = 'ALTERA';

        INSERT INTO IMOB.Vaga (ID_EMPREENDIMENTO, ID_BLOCO, NUMERO, LOCAL_VAGA, COBERTA, AREA, ID_UNIDADE, ID_LOTE, USUARIO_CRIACAO)
        SELECT @IdEmpreendimento, NULLIF(v.BLOCO_CHAVE, 0), v.NUMERO, v.LOCAL_VAGA, ISNULL(v.COBERTA, 1), v.AREA, u.ID_UNIDADE, @IdLote, @Usuario
        FROM @V v LEFT JOIN @U u ON u.ID = v.ID_U WHERE v.ACAO = 'NOVA' ORDER BY v.ID;
        UPDATE t
           SET t.LOCAL_VAGA = CASE WHEN v.LOCAL_VAGA <> N'' THEN v.LOCAL_VAGA ELSE t.LOCAL_VAGA END, t.COBERTA = ISNULL(v.COBERTA, t.COBERTA), t.AREA = ISNULL(v.AREA, t.AREA),
               t.ID_UNIDADE = ISNULL(u.ID_UNIDADE, t.ID_UNIDADE), t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = @Usuario
        FROM IMOB.Vaga t INNER JOIN @V v ON v.ID_VAGA = t.ID_VAGA LEFT JOIN @U u ON u.ID = v.ID_U WHERE v.ACAO = 'ALTERA';

        EXEC SIS.SIS_Lote_Concluir @IdLote = @IdLote, @QtdRegistros = @Total;
        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO, CAST(LEFT(@Mensagem + N' Lote ' + CONVERT(NVARCHAR(20), @IdLote) + N'.', 400) AS NVARCHAR(400)) AS MENSAGEM, @Novas AS QTD_NOVAS, @Alteradas AS QTD_ALTERADAS, @Iguais AS QTD_IGUAIS, @Fora AS QTD_FORA,
               @QtdVagas AS QTD_VAGAS, 0 AS QTD_ERROS, CAST(@Itens AS NVARCHAR(MAX)) AS ITENS, @IdLote AS ID_LOTE;
    END TRY
    BEGIN CATCH
        IF @SomenteConferir = 0 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC sys.sp_set_session_context @key = N'ID_LOTE', @value = NULL;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível carregar a planilha. Nada foi gravado. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, 0 AS QTD_NOVAS, 0 AS QTD_ALTERADAS, 0 AS QTD_IGUAIS, 0 AS QTD_FORA,
               0 AS QTD_VAGAS, 0 AS QTD_ERROS, CAST(N'[]' AS NVARCHAR(MAX)) AS ITENS, CAST(NULL AS BIGINT) AS ID_LOTE;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.rl_sistemacmj_api.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : papel [rl_sistemacmj_api]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Papel do banco usado pelo login da API e do serviço do
                sistema (CLAUDE.md seção 2): só EXECUTA procedures e
                functions dos schemas do sistema; não lê nem grava tabela
                direto (as procedures fazem isso por encadeamento de dono).
                Proteções a mais:
                  - DENY de INSERT/UPDATE/DELETE em SIS.Auditoria (além da
                    trigger de proteção);
                  - DENY de EXECUTE no gerador de triggers (só instalação);
                  - DENY de EXECUTE no registro de atualização (só o atualizar.cmd);
                  - DENY de EXECUTE nas procedures internas da lixeira e do
                    desfazer (só chamadas por dentro, pelas procedures das
                    telas, com EXECUTE AS OWNER).
                O login e o usuário do banco (ex.: sistemacmj_api) são
                criados na instalação do servidor (instalador / MASTER), que
                também coloca o usuário neste papel: a senha nunca fica em
                arquivo do projeto.
                Idempotente: pode rodar de novo.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (22/11/2026) - DENY em SIS_Atualizacao_Registrar (etapa 03h).
    v1.2 (22/11/2026) - Etapa 04b (P20): DENY nas procedures internas da
                        lixeira e do desfazer.
    v1.3 (25/11/2026) - Etapa 04f: DENY na trava própria do lançamento
                        (FIN_Lancamento_Trava_Conferir).
    v1.4 (30/11/2026) - Etapa 04i2a: DENY no motor da conciliação automática
                        (BANCO_Conciliacao_Auto_Aplicar).
    v1.5 (25/12/2026) - I2: DENY na trava própria das unidades e vagas.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF DATABASE_PRINCIPAL_ID(N'rl_sistemacmj_api') IS NULL
    CREATE ROLE [rl_sistemacmj_api] AUTHORIZATION [dbo];
GO

DECLARE @Sql NVARCHAR(MAX) = N'';

SELECT @Sql = @Sql + N'GRANT EXECUTE ON SCHEMA::' + QUOTENAME(s.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.schemas s
WHERE s.name IN (N'SIS', N'CAD', N'BANCO', N'IMOB', N'VENDA', N'FIN', N'COBR', N'OBRA', N'GER', N'COMP');

EXEC sys.sp_executesql @Sql;
GO

DENY INSERT, UPDATE, DELETE ON [SIS].[Auditoria] TO [rl_sistemacmj_api];
DENY EXECUTE ON [SIS].[SIS_Auditoria_Trigger_Gerar] TO [rl_sistemacmj_api];
IF OBJECT_ID(N'[SIS].[SIS_Atualizacao_Registrar]', N'P') IS NOT NULL
    DENY EXECUTE ON [SIS].[SIS_Atualizacao_Registrar] TO [rl_sistemacmj_api];
GO

DECLARE @Internas NVARCHAR(MAX) = N'';
SELECT @Internas = @Internas + N'DENY EXECUTE ON ' + QUOTENAME(OBJECT_SCHEMA_NAME(o.object_id)) + N'.' + QUOTENAME(o.name) + N' TO [rl_sistemacmj_api];' + NCHAR(13) + NCHAR(10)
FROM sys.objects o
WHERE o.type = 'P'
  AND o.object_id IN (OBJECT_ID(N'[SIS].[SIS_Lixeira_Marcar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Apagar]'), OBJECT_ID(N'[SIS].[SIS_Lixeira_Referencias]'),
                      OBJECT_ID(N'[SIS].[SIS_Tabela_Trava_Conferir]'), OBJECT_ID(N'[SIS].[SIS_Historico_Desfazer_Montar]'),
                      OBJECT_ID(N'[FIN].[FIN_Lancamento_Trava_Conferir]'), OBJECT_ID(N'[BANCO].[BANCO_Conciliacao_Auto_Aplicar]'),
                      OBJECT_ID(N'[IMOB].[IMOB_Unidade_Trava_Conferir]'));
EXEC sys.sp_executesql @Internas;
GO

PRINT N'Pacote i6a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
