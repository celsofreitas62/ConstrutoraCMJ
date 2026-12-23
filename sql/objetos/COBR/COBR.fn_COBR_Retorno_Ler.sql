/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Retorno_Ler]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Lê os títulos de um arquivo de retorno CNAB 240 (manual do Sicredi v2.9, itens 9.4 a 9.6),
                uma linha por segmento T, com os valores do U e o PIX do Y04 (B4a). Só lê: não
                consulta boleto nem decide nada. Chamar depois da fn_COBR_Retorno_Abrir, que confere
                se o arquivo está inteiro e se os campos são legíveis.
                NOSSO_NUMERO: 9 dígitos, venha o campo alinhado à esquerda ou com zeros na frente.
  Changelog:
    v1.0 (23/12/2026) - Criação (B4a).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Retorno_Ler]
(
    @Conteudo  VARCHAR(MAX)
)
RETURNS @Titulos TABLE
(
        LINHA              INT            NOT NULL PRIMARY KEY,
        MOVIMENTO          CHAR(2)        NOT NULL,
        MOTIVOS            VARCHAR(10)    NOT NULL,
        NOSSO_NUMERO       VARCHAR(20)    NOT NULL,
        SEU_NUMERO         VARCHAR(15)    NOT NULL,
        USO_EMPRESA        VARCHAR(25)    NOT NULL,
        DT_VENCIMENTO      DATE           NULL,
        VALOR              DECIMAL(18,2)  NOT NULL,
        PAGADOR_CPF_CNPJ   VARCHAR(14)    NOT NULL,
        PAGADOR_NOME       NVARCHAR(40)   NOT NULL,
        TARIFA             DECIMAL(18,2)  NOT NULL,
        ACRESCIMO          DECIMAL(18,2)  NOT NULL,
        DESCONTO           DECIMAL(18,2)  NOT NULL,
        ABATIMENTO         DECIMAL(18,2)  NOT NULL,
        IOF                DECIMAL(18,2)  NOT NULL,
        VALOR_PAGO         DECIMAL(18,2)  NOT NULL,
        VALOR_LIQUIDO      DECIMAL(18,2)  NOT NULL,
        OUTRAS_DESPESAS    DECIMAL(18,2)  NOT NULL,
        OUTROS_CREDITOS    DECIMAL(18,2)  NOT NULL,
        DT_OCORRENCIA      DATE           NULL,
        DT_CREDITO         DATE           NULL,
        PIX_URL            VARCHAR(77)    NOT NULL,
        PIX_TXID           VARCHAR(35)    NOT NULL
)
AS
BEGIN
    DECLARE @L TABLE (N INT NOT NULL PRIMARY KEY, T CHAR(240) NOT NULL, SEG CHAR(1) NOT NULL, BLOCO INT NOT NULL);

    INSERT INTO @L (N, T, SEG, BLOCO)
    SELECT l.N, l.T, SUBSTRING(l.T, 14, 1), ISNULL(MAX(CASE WHEN SUBSTRING(l.T, 14, 1) = 'T' THEN l.N END) OVER (ORDER BY l.N ROWS UNBOUNDED PRECEDING), 0)
    FROM COBR.fn_COBR_Retorno_Linhas(@Conteudo) l
    WHERE SUBSTRING(l.T, 8, 1) = '3';

    INSERT INTO @Titulos (LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA,
                          ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS, DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID)
    SELECT t.N, SUBSTRING(t.T, 16, 2), RTRIM(SUBSTRING(t.T, 214, 10)),
           CASE WHEN LEN(n.NN) = 20 AND LEFT(n.NN, 11) = REPLICATE('0', 11) THEN RIGHT(n.NN, 9)
                WHEN LEN(n.NN) = 20 AND RIGHT(n.NN, 11) = REPLICATE('0', 11) THEN LEFT(n.NN, 9) ELSE n.NN END,
           LTRIM(RTRIM(SUBSTRING(t.T, 59, 15))), LTRIM(RTRIM(SUBSTRING(t.T, 106, 25))),
           TRY_CONVERT(DATE, SUBSTRING(t.T, 78, 4) + SUBSTRING(t.T, 76, 2) + SUBSTRING(t.T, 74, 2), 112),
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(t.T, 82, 15)), 0) / 100.0,
           LTRIM(RTRIM(CASE SUBSTRING(t.T, 133, 1) WHEN '1' THEN SUBSTRING(t.T, 138, 11) WHEN '2' THEN SUBSTRING(t.T, 135, 14) ELSE '' END)),
           LTRIM(RTRIM(SUBSTRING(t.T, 149, 40))),
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(t.T, 199, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 18, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 33, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 48, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 63, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 78, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 93, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 108, 15)), 0) / 100.0,
           ISNULL(TRY_CONVERT(BIGINT, SUBSTRING(u.T, 123, 15)), 0) / 100.0,
           TRY_CONVERT(DATE, SUBSTRING(u.T, 142, 4) + SUBSTRING(u.T, 140, 2) + SUBSTRING(u.T, 138, 2), 112),
           TRY_CONVERT(DATE, SUBSTRING(u.T, 150, 4) + SUBSTRING(u.T, 148, 2) + SUBSTRING(u.T, 146, 2), 112),
           ISNULL(LTRIM(RTRIM(SUBSTRING(y.T, 82, 77))), ''), ISNULL(LTRIM(RTRIM(SUBSTRING(y.T, 159, 35))), '')
    FROM @L t
    CROSS APPLY (SELECT LTRIM(RTRIM(SUBSTRING(t.T, 38, 20))) AS NN) n
    LEFT JOIN @L u ON u.N = t.N + 1 AND u.SEG = 'U'
    OUTER APPLY (SELECT TOP (1) x.T FROM @L x WHERE x.BLOCO = t.N AND x.SEG = 'Y' AND SUBSTRING(x.T, 18, 2) = '04' ORDER BY x.N) y
    WHERE t.SEG = 'T';

    RETURN;
END;
GO
