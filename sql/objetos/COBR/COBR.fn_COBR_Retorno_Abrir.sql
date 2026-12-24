/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Abrir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Confere o arquivo de retorno inteiro antes de olhar os títulos (B4a). Regra única da prévia
                e da gravação. Devolve sempre 1 linha; MENSAGEM vazia = pode seguir.
                Recusa: sem permissão (IMPORTAR em COBR_BOLETO), vazio, CNAB 400, remessa, outro
                banco, incompleto, campo ilegível, empresa sem convênio, arquivo já processado
                (mesmo texto ou mesmo número).
                A empresa vem do arquivo (CNPJ, cooperativa e conta ou beneficiário), não da tela.
                AVISO: falta retorno no meio da sequência do banco, ou o arquivo é antigo.
                HOMOLOGACAO = situação do convênio hoje. Convênio desligado também lê: o banco pode
                responder depois.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Abrir]
(
    @IdUsuario  INT,
    @Conteudo   VARCHAR(MAX)
)
RETURNS @R TABLE (MENSAGEM NVARCHAR(400) NOT NULL, AVISO NVARCHAR(400) NOT NULL, ID_CONVENIO INT NULL, HOMOLOGACAO BIT NOT NULL, NUMERO INT NOT NULL, DT_GERACAO DATETIME2(0) NULL,
                  QTD_LINHAS INT NOT NULL, QTD_TITULOS INT NOT NULL, HASH_SHA256 CHAR(64) NOT NULL)
AS
BEGIN
    DECLARE @L TABLE (N INT NOT NULL PRIMARY KEY, T CHAR(240) NOT NULL, TAMANHO INT NOT NULL, TIPO CHAR(1) NOT NULL, SEG CHAR(1) NOT NULL);
    DECLARE @Msg    NVARCHAR(400) = N'', @Aviso NVARCHAR(400) = N'';
    DECLARE @H      CHAR(240), @Qtd INT, @Titulos INT = 0, @N INT, @Numero INT = 0, @Geracao DATETIME2(0), @Convenio INT, @Homologa BIT = 0;
    DECLARE @Hash   CHAR(64) = CONVERT(CHAR(64), HASHBYTES('SHA2_256', ISNULL(@Conteudo, '')), 2);
    DECLARE @Quando DATETIME2(0), @Ultimo INT;

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0
    BEGIN
        SET @Msg = N'Você não tem permissão para importar o retorno do banco.';
        GOTO Fim;
    END;

    INSERT INTO @L (N, T, TAMANHO, TIPO, SEG)
    SELECT l.N, l.T, l.TAMANHO, SUBSTRING(l.T, 8, 1), SUBSTRING(l.T, 14, 1) FROM COBR.fn_COBR_Retorno_Linhas(@Conteudo) l;
    SELECT @Qtd = COUNT(*), @Titulos = ISNULL(SUM(CASE WHEN l.TIPO = '3' AND l.SEG = 'T' THEN 1 ELSE 0 END), 0) FROM @L l;
    SELECT @H = l.T FROM @L l WHERE l.N = 1;

    -- 1) é um retorno CNAB 240 do Sicredi?
    IF @Qtd = 0
        SET @Msg = N'O arquivo está vazio.';
    ELSE IF LEFT(@H, 9) = '02RETORNO'
        SET @Msg = N'Este retorno está no formato CNAB 400. Peça à cooperativa o retorno no CNAB 240.';
    ELSE IF LEFT(@H, 8) <> '74800000' OR SUBSTRING(@H, 143, 1) NOT IN ('1', '2')
        SET @Msg = N'Este não é um arquivo de retorno do Sicredi (CNAB 240).';
    ELSE IF SUBSTRING(@H, 143, 1) = '1'
        SET @Msg = N'Este é um arquivo de remessa, o que vai para o banco. Escolha o de retorno, que normalmente termina em .CRT.';
    IF @Msg <> N'' GOTO Fim;

    -- 2) está inteiro?
    IF NOT EXISTS (SELECT 1 FROM @L l WHERE l.N = @Qtd AND LEFT(l.T, 8) = '74899999' AND TRY_CONVERT(INT, SUBSTRING(l.T, 24, 6)) = @Qtd)
        SET @Msg = N'O arquivo está incompleto: a quantidade de linhas não confere com o fim do arquivo. Baixe de novo no Sicredi Internet.';
    ELSE
    BEGIN
        SELECT TOP (1) @N = l.N
        FROM @L l
        LEFT JOIN @L a ON a.N = l.N - 1
        LEFT JOIN @L d ON d.N = l.N + 1
        WHERE l.TAMANHO > 240 OR LEFT(l.T, 3) <> '748'
           OR (l.N BETWEEN 2 AND @Qtd - 1 AND l.TIPO NOT IN ('1', '3', '5'))
           OR (l.TIPO = '1' AND SUBSTRING(l.T, 9, 1) <> 'T')
           OR (l.TIPO = '3' AND l.SEG NOT IN ('T', 'U', 'Y'))
           OR (l.TIPO = '3' AND l.SEG = 'T' AND NOT (ISNULL(d.TIPO, '') = '3' AND ISNULL(d.SEG, '') = 'U' AND SUBSTRING(d.T, 16, 2) = SUBSTRING(l.T, 16, 2)))
           OR (l.TIPO = '3' AND l.SEG = 'U' AND NOT (ISNULL(a.TIPO, '') = '3' AND ISNULL(a.SEG, '') = 'T'))
           OR (l.TIPO = '3' AND l.SEG = 'Y' AND NOT (ISNULL(a.TIPO, '') = '3' AND ISNULL(a.SEG, '') IN ('U', 'Y')))
        ORDER BY l.N;
        IF @N IS NOT NULL
            SET @Msg = N'O arquivo está fora do padrão do Sicredi na linha ' + CONVERT(NVARCHAR(10), @N) + N'. Baixe de novo; se continuar, avise o suporte.';
    END;
    IF @Msg <> N'' GOTO Fim;

    -- 3) valores e datas legíveis (em branco vale zero)
    SELECT TOP (1) @N = l.N
    FROM @L l
    WHERE (l.TIPO = '3' AND l.SEG = 'T'
           AND (   SUBSTRING(l.T, 82, 15) LIKE '%[^0-9]%' OR (SUBSTRING(l.T, 199, 15) <> '' AND SUBSTRING(l.T, 199, 15) LIKE '%[^0-9]%')
                OR (SUBSTRING(l.T, 74, 8) NOT IN ('', '00000000') AND TRY_CONVERT(DATE, SUBSTRING(l.T, 78, 4) + SUBSTRING(l.T, 76, 2) + SUBSTRING(l.T, 74, 2), 112) IS NULL)))
       OR (l.TIPO = '3' AND l.SEG = 'U'
           AND (   EXISTS (SELECT 1 FROM (VALUES (18), (33), (48), (63), (78), (93), (108), (123)) p (P) WHERE SUBSTRING(l.T, p.P, 15) <> '' AND SUBSTRING(l.T, p.P, 15) LIKE '%[^0-9]%')
                OR (SUBSTRING(l.T, 138, 8) NOT IN ('', '00000000') AND TRY_CONVERT(DATE, SUBSTRING(l.T, 142, 4) + SUBSTRING(l.T, 140, 2) + SUBSTRING(l.T, 138, 2), 112) IS NULL)
                OR (SUBSTRING(l.T, 146, 8) NOT IN ('', '00000000') AND TRY_CONVERT(DATE, SUBSTRING(l.T, 150, 4) + SUBSTRING(l.T, 148, 2) + SUBSTRING(l.T, 146, 2), 112) IS NULL)))
    ORDER BY l.N;
    SET @Numero  = ISNULL(TRY_CONVERT(INT, SUBSTRING(@H, 158, 6)), 0);
    SET @Geracao = TRY_CONVERT(DATETIME2(0), SUBSTRING(@H, 148, 4) + '-' + SUBSTRING(@H, 146, 2) + '-' + SUBSTRING(@H, 144, 2) + 'T'
                               + SUBSTRING(@H, 152, 2) + ':' + SUBSTRING(@H, 154, 2) + ':' + SUBSTRING(@H, 156, 2), 126);
    IF @N IS NULL AND (@Numero < 1 OR @Geracao IS NULL) SET @N = 1;
    IF @N IS NOT NULL
    BEGIN
        SET @Msg = N'Há número ou data que não dá para ler na linha ' + CONVERT(NVARCHAR(10), @N) + N' do arquivo. Baixe de novo; se continuar, avise o suporte.';
        GOTO Fim;
    END;

    -- 4) de quem é
    SELECT TOP (1) @Convenio = v.ID_CONVENIO, @Homologa = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END
    FROM COBR.Convenio v
    INNER JOIN BANCO.Conta c ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN CAD.Empresa e ON e.ID_EMPRESA = c.ID_EMPRESA
    CROSS APPLY (SELECT CASE WHEN TRY_CONVERT(BIGINT, SUBSTRING(@H, 59, 12)) = TRY_CONVERT(BIGINT, REPLACE(REPLACE(c.NUMERO, '-', ''), '.', '')) THEN 1 ELSE 0 END AS PELA_CONTA) x
    WHERE TRY_CONVERT(BIGINT, SUBSTRING(@H, 19, 14)) = TRY_CONVERT(BIGINT, e.CNPJ)
      AND TRY_CONVERT(INT, SUBSTRING(@H, 53, 5)) = TRY_CONVERT(INT, v.COOPERATIVA)
      AND (x.PELA_CONTA = 1 OR TRY_CONVERT(BIGINT, SUBSTRING(@H, 59, 12)) = TRY_CONVERT(BIGINT, v.BENEFICIARIO))
    ORDER BY x.PELA_CONTA DESC, v.ID_CONVENIO;
    IF @Convenio IS NULL
    BEGIN
        SET @Msg = N'O arquivo é de uma conta sem convênio de cobrança no SisCMJ: ' + ISNULL(NULLIF(LTRIM(RTRIM(SUBSTRING(@H, 73, 30))), ''), 'sem nome')
                 + N', CNPJ ' + SUBSTRING(@H, 19, 14) + N', conta ' + ISNULL(CONVERT(NVARCHAR(20), TRY_CONVERT(BIGINT, SUBSTRING(@H, 59, 12))), N'?') + N'.';
        GOTO Fim;
    END;

    -- 5) já veio?
    SELECT TOP (1) @Quando = r.DT_CRIACAO FROM COBR.Retorno r
    WHERE r.HASH_SHA256 = @Hash OR (r.ID_CONVENIO = @Convenio AND r.HOMOLOGACAO = @Homologa AND r.ORIGEM = 'CNAB' AND r.NUMERO = @Numero) ORDER BY r.ID_RETORNO;
    IF @Quando IS NOT NULL
    BEGIN
        SET @Msg = N'O retorno nº ' + CONVERT(NVARCHAR(10), @Numero) + N' já foi processado em ' + CONVERT(NVARCHAR(10), @Quando, 103) + N' às ' + CONVERT(NVARCHAR(5), @Quando, 108) + N'.';
        GOTO Fim;
    END;

    -- 6) falta algum no meio?
    SELECT @Ultimo = MAX(r.NUMERO) FROM COBR.Retorno r WHERE r.ID_CONVENIO = @Convenio AND r.HOMOLOGACAO = @Homologa AND r.ORIGEM = 'CNAB';
    IF @Numero > @Ultimo + 1
        SET @Aviso = CASE WHEN @Numero = @Ultimo + 2 THEN N'Falta o retorno nº ' + CONVERT(NVARCHAR(10), @Ultimo + 1)
                          ELSE N'Faltam os retornos nº ' + CONVERT(NVARCHAR(10), @Ultimo + 1) + N' a ' + CONVERT(NVARCHAR(10), @Numero - 1) END
                   + N': baixe no Sicredi Internet, que guarda por 90 dias.';
    ELSE IF @Numero < @Ultimo
        SET @Aviso = N'Este arquivo é anterior ao último processado (nº ' + CONVERT(NVARCHAR(10), @Ultimo) + N').';

Fim:
    INSERT INTO @R (MENSAGEM, AVISO, ID_CONVENIO, HOMOLOGACAO, NUMERO, DT_GERACAO, QTD_LINHAS, QTD_TITULOS, HASH_SHA256)
    VALUES (@Msg, @Aviso, @Convenio, ISNULL(@Homologa, 0), @Numero, @Geracao, ISNULL(@Qtd, 0), @Titulos, @Hash);
    RETURN;
END;
GO
