/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Remessa_Conferir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Conferidor do arquivo de remessa (B3b). Não usa a fn_COBR_Remessa_Linhas: lê o texto
                pronto, posição por posição, e compara com os boletos, o convênio e o código de
                barras. Nenhuma linha devolvida = arquivo certo. A geração só grava o arquivo que
                passa aqui. LINHA 0 = problema do arquivo inteiro.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3b).

  Homologação:
    -- SELECT f.* FROM COBR.Remessa_Arquivo a CROSS APPLY COBR.fn_COBR_Remessa_Conferir(a.CONTEUDO, a.ID_REMESSA) f;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Remessa_Conferir]
(
    @Conteudo   VARCHAR(MAX),
    @IdRemessa  BIGINT
)
RETURNS @Problemas TABLE (LINHA INT NOT NULL, PROBLEMA NVARCHAR(200) NOT NULL)
AS
BEGIN
    DECLARE @L TABLE (N INT NOT NULL PRIMARY KEY, T CHAR(240) NOT NULL, FIM VARCHAR(2) NOT NULL);
    DECLARE @S TABLE (N INT NOT NULL PRIMARY KEY, SEG CHAR(1) NOT NULL, MOV CHAR(2) NOT NULL, BLOCO INT NOT NULL, ID_BOLETO BIGINT NULL);
    DECLARE @Tamanho INT = ISNULL(DATALENGTH(@Conteudo), 0);
    DECLARE @Qtd     INT = ISNULL(DATALENGTH(@Conteudo), 0) / 242;

    -- sem tamanho certo, as posições não valem nada: para aqui
    IF @Tamanho % 242 <> 0 OR @Qtd < 6
    BEGIN
        INSERT INTO @Problemas (LINHA, PROBLEMA) VALUES (0, N'Tamanho do arquivo não fecha em linhas de 240 posições.');
        RETURN;
    END;

    WITH A AS (SELECT v.N FROM (VALUES (0), (1), (2), (3), (4), (5), (6), (7), (8), (9)) v (N)),
         B AS (SELECT a.N FROM A a CROSS JOIN A b CROSS JOIN A c),
         C AS (SELECT TOP (@Qtd) CONVERT(INT, ROW_NUMBER() OVER (ORDER BY (SELECT NULL))) AS N FROM B a CROSS JOIN B b)
    INSERT INTO @L (N, T, FIM)
    SELECT c.N, SUBSTRING(@Conteudo, CONVERT(BIGINT, c.N - 1) * 242 + 1, 240), SUBSTRING(@Conteudo, CONVERT(BIGINT, c.N - 1) * 242 + 241, 2) FROM C c;

    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT l.N, N'Fim de linha fora do lugar ou caractere que o banco não aceita.' FROM @L l
    WHERE l.FIM <> CHAR(13) + CHAR(10) OR l.T LIKE '%[^ -~]%' COLLATE Latin1_General_BIN2;

    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT l.N, N'Início da linha (banco, lote e tipo) errado.' FROM @L l
    WHERE SUBSTRING(l.T, 1, 8) <> CASE WHEN l.N = 1 THEN '74800000' WHEN l.N = 2 THEN '74800011' WHEN l.N = @Qtd THEN '74899999' WHEN l.N = @Qtd - 1 THEN '74800015' ELSE '74800013' END;

    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT l.N, N'Sequência do registro errada.' FROM @L l
    WHERE l.N BETWEEN 3 AND @Qtd - 2 AND SUBSTRING(l.T, 9, 5) <> RIGHT('00000' + CONVERT(VARCHAR(10), l.N - 2), 5);

    -- campo numérico só com números: branco ou letra o banco recusa
    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT l.N, N'Letra ou espaço em campo que só aceita números.' FROM @L l
    CROSS APPLY (SELECT CASE WHEN l.N = 1 THEN SUBSTRING(l.T, 18, 15) + SUBSTRING(l.T, 53, 5) + SUBSTRING(l.T, 59, 13) + SUBSTRING(l.T, 143, 29)
                             WHEN l.N = 2 THEN SUBSTRING(l.T, 18, 16) + SUBSTRING(l.T, 54, 5) + SUBSTRING(l.T, 60, 13) + SUBSTRING(l.T, 184, 24)
                             WHEN l.N = @Qtd - 1 THEN SUBSTRING(l.T, 18, 98)
                             WHEN l.N = @Qtd THEN SUBSTRING(l.T, 18, 18)
                             ELSE CASE SUBSTRING(l.T, 14, 1)
                                      WHEN 'P' THEN SUBSTRING(l.T, 16, 7) + SUBSTRING(l.T, 24, 13) + SUBSTRING(l.T, 38, 9) + SUBSTRING(l.T, 58, 5) + SUBSTRING(l.T, 78, 28) + SUBSTRING(l.T, 107, 2)
                                                  + SUBSTRING(l.T, 110, 86) + SUBSTRING(l.T, 221, 19)
                                      WHEN 'Q' THEN SUBSTRING(l.T, 16, 18) + SUBSTRING(l.T, 129, 8) + SUBSTRING(l.T, 154, 1) + SUBSTRING(l.T, 210, 3)
                                      WHEN 'R' THEN SUBSTRING(l.T, 16, 74) + SUBSTRING(l.T, 200, 29) + SUBSTRING(l.T, 231, 1)
                                      ELSE SUBSTRING(l.T, 16, 4) END END AS NUMEROS) x
    WHERE x.NUMEROS LIKE '%[^0-9]%';

    -- cabeçalhos e totais
    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT l.N, N'Cabeçalho não bate com a empresa, a conta, a data ou o número da remessa.'
    FROM COBR.Remessa r
    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
    INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
    INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
    INNER JOIN @L l            ON l.N IN (1, 2)
    CROSS APPLY (SELECT CASE l.N WHEN 1 THEN 0 ELSE 1 END AS D) d   -- do CNPJ ao nome, o lote anda uma posição
    WHERE r.ID_REMESSA = @IdRemessa
      AND 1 = CASE WHEN (    SUBSTRING(l.T, 18, 1) = '2'
               AND TRY_CONVERT(BIGINT, SUBSTRING(l.T, 19, 14 + d.D)) = TRY_CONVERT(BIGINT, e.CNPJ)
               AND TRY_CONVERT(INT, SUBSTRING(l.T, 53 + d.D, 5)) = CONVERT(INT, v.COOPERATIVA)
               AND TRY_CONVERT(BIGINT, SUBSTRING(l.T, 59 + d.D, 12)) = TRY_CONVERT(BIGINT, REPLACE(REPLACE(c.NUMERO, '-', ''), '.', ''))
               AND SUBSTRING(l.T, 71 + d.D, 1) = c.NUMERO_DV
               AND SUBSTRING(l.T, 73 + d.D, 30) <> ''
               AND TRY_CONVERT(INT, CASE l.N WHEN 1 THEN SUBSTRING(l.T, 158, 6) ELSE SUBSTRING(l.T, 184, 8) END) = r.NUMERO
               AND CASE l.N WHEN 1 THEN SUBSTRING(l.T, 144, 8) ELSE SUBSTRING(l.T, 192, 8) END = FORMAT(r.DT_ARQUIVO, 'ddMMyyyy')
               AND CASE l.N WHEN 1 THEN SUBSTRING(l.T, 143, 1) + SUBSTRING(l.T, 164, 8) ELSE SUBSTRING(l.T, 9, 3) + SUBSTRING(l.T, 14, 3) + SUBSTRING(l.T, 200, 8) END
                   = CASE l.N WHEN 1 THEN '108101600' ELSE 'R0104000000000' END) THEN 0 ELSE 1 END;

    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT l.N, N'Quantidade de registros do fim do arquivo errada.' FROM @L l
    WHERE (l.N = @Qtd - 1 AND ISNULL(TRY_CONVERT(INT, SUBSTRING(l.T, 18, 6)), -1) <> @Qtd - 2)
       OR (l.N = @Qtd AND (SUBSTRING(l.T, 18, 6) <> '000001' OR ISNULL(TRY_CONVERT(INT, SUBSTRING(l.T, 24, 6)), -1) <> @Qtd));

    -- detalhes: cada segmento P abre um boleto; o que vem depois é dele
    INSERT INTO @S (N, SEG, MOV, BLOCO)
    SELECT l.N, SUBSTRING(l.T, 14, 1), SUBSTRING(l.T, 16, 2), ISNULL(MAX(CASE WHEN SUBSTRING(l.T, 14, 1) = 'P' THEN l.N END) OVER (ORDER BY l.N ROWS UNBOUNDED PRECEDING), 0)
    FROM @L l WHERE l.N BETWEEN 3 AND @Qtd - 2;

    UPDATE s SET s.ID_BOLETO = TRY_CONVERT(BIGINT, RTRIM(SUBSTRING(p.T, 63, 15))) FROM @S s INNER JOIN @L p ON p.N = s.BLOCO;

    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT 0, N'Boleto da remessa que falta no arquivo, está repetido, sobra ou foi com a instrução trocada.'
    WHERE EXISTS (SELECT 1
                  FROM (SELECT i.ID_BOLETO, i.MOVIMENTO FROM COBR.Remessa_Item i WHERE i.ID_REMESSA = @IdRemessa) i
                  FULL JOIN (SELECT s.ID_BOLETO, s.MOV, COUNT(*) AS QTD FROM @S s WHERE s.SEG = 'P' GROUP BY s.ID_BOLETO, s.MOV) p ON p.ID_BOLETO = i.ID_BOLETO AND p.MOV = i.MOVIMENTO
                  WHERE i.ID_BOLETO IS NULL OR p.MOV IS NULL OR p.QTD <> 1);

    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT p.N, N'Segmentos do boleto errados (P e Q sempre; R com multa; Y04 com QR Code PIX).'
    FROM @S p
    INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO
    CROSS APPLY (SELECT STRING_AGG(x.SEG, '') WITHIN GROUP (ORDER BY x.N) AS SEGS, MIN(x.MOV) AS M1, MAX(x.MOV) AS M2 FROM @S x WHERE x.BLOCO = p.N) g
    WHERE p.SEG = 'P'
      AND (g.M1 <> g.M2 OR g.SEGS <> 'PQ' + CASE WHEN p.MOV = '01' AND b.MULTA_PERC > 0 THEN 'R' ELSE '' END + CASE WHEN p.MOV = '01' AND b.HIBRIDO = 1 THEN 'Y' ELSE '' END);

    -- valor e nosso número também contra o código de barras: o banco e o papel têm de dizer o mesmo
    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT l.N, N'Título não bate com o boleto (conta, número, vencimento, valor, espécie, emissão ou juros).'
    FROM @S s
    INNER JOIN @L l            ON l.N = s.N
    INNER JOIN COBR.Boleto b   ON b.ID_BOLETO = s.ID_BOLETO
    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
    INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
    WHERE s.SEG = 'P'
      AND 1 = CASE WHEN (    TRY_CONVERT(INT, SUBSTRING(l.T, 18, 5)) = CONVERT(INT, b.COOPERATIVA)
               AND TRY_CONVERT(BIGINT, SUBSTRING(l.T, 24, 12)) = TRY_CONVERT(BIGINT, REPLACE(REPLACE(c.NUMERO, '-', ''), '.', '')) AND SUBSTRING(l.T, 36, 1) = c.NUMERO_DV
               AND SUBSTRING(l.T, 38, 20) = SUBSTRING(b.CODIGO_BARRAS, 22, 9)
               AND SUBSTRING(l.T, 58, 5) = '11122'
               AND SUBSTRING(l.T, 78, 8) = FORMAT(b.DT_VENCIMENTO, 'ddMMyyyy')
               AND TRY_CONVERT(BIGINT, SUBSTRING(l.T, 86, 15)) = CONVERT(BIGINT, SUBSTRING(b.CODIGO_BARRAS, 10, 10))
               AND TRY_CONVERT(BIGINT, SUBSTRING(l.T, 86, 15)) / 100.0 = b.VALOR
               AND SUBSTRING(l.T, 107, 2) = (SELECT m.COD FROM (VALUES ('DMI', '03'), ('DSI', '05'), ('NP', '12'), ('RC', '17'), ('ND', '19'), ('OS', '99')) m (ESPECIE, COD) WHERE m.ESPECIE = b.ESPECIE)
               AND SUBSTRING(l.T, 109, 1) = IIF(b.ACEITE = 1, 'A', 'N')
               AND SUBSTRING(l.T, 110, 8) = FORMAT(b.DT_EMISSAO, 'ddMMyyyy')
               AND TRY_CONVERT(BIGINT, SUBSTRING(l.T, 127, 15)) / 100.0 = b.JUROS_MES_PERC
               AND SUBSTRING(l.T, 118, 9) = IIF(b.JUROS_MES_PERC > 0, '2' + FORMAT(DATEADD(DAY, 1, b.DT_VENCIMENTO), 'ddMMyyyy'), '300000000')
               AND SUBSTRING(l.T, 142, 54) = REPLICATE('0', 54)
               AND SUBSTRING(l.T, 221, 9) = '300100009') THEN 0 ELSE 1 END;

    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT l.N, N'Dados do cliente não batem com o boleto ou estão incompletos.'
    FROM @S s
    INNER JOIN @L l          ON l.N = s.N
    INNER JOIN COBR.Boleto b ON b.ID_BOLETO = s.ID_BOLETO
    WHERE s.SEG = 'Q'
      AND 1 = CASE WHEN (    SUBSTRING(l.T, 18, 1) = IIF(LEN(b.PAGADOR_CPF_CNPJ) = 11, '1', '2') AND LEN(b.PAGADOR_CPF_CNPJ) IN (11, 14)
               AND TRY_CONVERT(BIGINT, SUBSTRING(l.T, 19, 15)) = TRY_CONVERT(BIGINT, b.PAGADOR_CPF_CNPJ)
               AND LEFT(LTRIM(SUBSTRING(l.T, 34, 40)), 1) <> '' AND LEFT(LTRIM(SUBSTRING(l.T, 74, 40)), 1) <> '' AND LTRIM(SUBSTRING(l.T, 137, 15)) <> ''
               AND SUBSTRING(l.T, 129, 8) = b.PAGADOR_CEP AND SUBSTRING(l.T, 129, 8) NOT LIKE '%[^0-9]%'
               AND SUBSTRING(l.T, 152, 2) = b.PAGADOR_UF AND SUBSTRING(l.T, 154, 1) = '0') THEN 0 ELSE 1 END;

    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT l.N, IIF(s.SEG = 'R', N'Multa não bate com o boleto.', N'Chave PIX não bate com o convênio.')
    FROM @S s
    INNER JOIN @L l            ON l.N = s.N
    INNER JOIN COBR.Boleto b   ON b.ID_BOLETO = s.ID_BOLETO
    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
    WHERE (s.SEG = 'R' AND 1 = CASE WHEN (SUBSTRING(l.T, 66, 9) = '2' + FORMAT(DATEADD(DAY, 1, b.DT_VENCIMENTO), 'ddMMyyyy') AND TRY_CONVERT(BIGINT, SUBSTRING(l.T, 75, 15)) / 100.0 = b.MULTA_PERC) THEN 0 ELSE 1 END)
       OR (s.SEG = 'Y' AND 1 = CASE WHEN (SUBSTRING(l.T, 18, 2) = '04' AND v.CHAVE_PIX <> '' AND SUBSTRING(l.T, 82, 77) = v.CHAVE_PIX AND SUBSTRING(l.T, 159, 82) = '') THEN 0 ELSE 1 END);

    INSERT INTO @Problemas (LINHA, PROBLEMA)
    SELECT 0, N'Totais do arquivo diferentes dos totais da remessa.'
    FROM COBR.Remessa r
    CROSS APPLY (SELECT ISNULL(SUM(IIF(s.MOV = '01', 1, 0)), 0) AS ENTRADAS, ISNULL(SUM(IIF(s.MOV = '02', 1, 0)), 0) AS BAIXAS,
                        ISNULL(SUM(IIF(s.MOV = '01', TRY_CONVERT(BIGINT, SUBSTRING(l.T, 86, 15)), 0)), 0) / 100.0 AS VALOR
                 FROM @S s INNER JOIN @L l ON l.N = s.N WHERE s.SEG = 'P') t
    WHERE r.ID_REMESSA = @IdRemessa AND (t.ENTRADAS <> r.QTD_ENTRADAS OR t.BAIXAS <> r.QTD_BAIXAS OR t.VALOR <> r.VALOR_ENTRADAS);

    RETURN;
END;
GO
