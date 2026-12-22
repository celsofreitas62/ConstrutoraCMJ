/*******************************************************************************
  Pacote      : B3b - boleto Sicredi, remessa CNAB 240: geracao do arquivo e conferidor (COBR_Remessa_Gerar, fn_COBR_Remessa_Linhas, fn_COBR_Remessa_Conferir, fn_COBR_Remessa_Boletos v1.1); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 22/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b3a ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B3b_Homologacao_Remessa_Gerar.sql, testes/remessa/conferir_remessa.py na saida dele, B3a, B1b e B2c.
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
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Remessa_Boletos.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Remessa_Boletos]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Regra única do que entra na próxima remessa de um convênio (B3a), usada pela
                prévia e pela geração do arquivo (B3b).
                Candidatos (canal CNAB 240): EMITIDO = entrada (01); BAIXA_PEDIDA sem pedido de
                baixa valendo = baixa (02). CODIGO vazio = entra; senão, MENSAGEM diz por quê.
                AVISO = entra, mas convém olhar.
                @Homologacao: 1 = só os de homologação; 0 = só os de verdade.
                NOME, ENDERECO e CIDADE já saem como vão no arquivo (40, 40 e 15 letras).
  Changelog:
    v1.0 (22/12/2026) - Criação (B3a).
    v1.1 (22/12/2026) - B3b: CNPJ com letras fica de fora (o arquivo só aceita números).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Remessa_Boletos]
(
    @IdConvenio   INT,
    @Homologacao  BIT,
    @Hoje         DATE
)
RETURNS TABLE
AS
RETURN
(
    SELECT b.ID_BOLETO, m.MOVIMENTO, k.CODIGO,
           CAST(CASE k.CODIGO
                    WHEN 'OUTRO_AMBIENTE'      THEN CASE WHEN b.HOMOLOGACAO = 1 THEN N'Boleto de homologação: não vai para o banco de verdade. Cancele e emita outro.'
                                                         ELSE N'Boleto de verdade: não vai no arquivo de homologação.' END
                    WHEN 'VENCIDO'             THEN N'Venceu em ' + CONVERT(NVARCHAR(10), b.DT_VENCIMENTO, 103) + N' sem ir ao banco: cancele e emita outro com vencimento novo.'
                    WHEN 'SEM_CHAVE_PIX'       THEN N'Boleto com QR Code PIX, mas o convênio está sem a chave PIX (Cobrança › Convênios de cobrança).'
                    WHEN 'ENCARGO_DECIMAIS'    THEN N'Multa ou juros com mais de 2 casas decimais: o Sicredi só aceita 2. Acerte no convênio, cancele e emita outro.'
                    WHEN 'PAGADOR_INVALIDO'    THEN N'Nome, endereço ou cidade do cliente sem nenhuma letra que o banco aceite: acerte o cadastro, cancele e emita outro.'
                    WHEN 'DOCUMENTO_LETRAS'    THEN N'CNPJ do cliente com letras: o arquivo do Sicredi só aceita números. Fale com a cooperativa.'
                    WHEN 'ENTRADA_NAO_ENVIADA' THEN N'O registro deste boleto está na remessa nº ' + CONVERT(NVARCHAR(10), en.NUMERO) + N', que ainda não foi marcada como enviada. A baixa só vai depois.'
                    ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM,
           CAST(CASE WHEN k.CODIGO <> '' OR m.MOVIMENTO <> '01' THEN N''
                     ELSE LTRIM(CASE WHEN b.DT_VENCIMENTO = @Hoje THEN N'Vence hoje. ' ELSE N'' END
                              + CASE WHEN LEN(t.NOME) > 40     THEN N'Nome cortado no banco: ' + RTRIM(LEFT(t.NOME, 40)) + N'. ' ELSE N'' END
                              + CASE WHEN LEN(t.ENDERECO) > 40 THEN N'Endereço cortado no banco: ' + RTRIM(LEFT(t.ENDERECO, 40)) + N'. ' ELSE N'' END
                              + CASE WHEN LEN(t.CIDADE) > 15   THEN N'Cidade cortada no banco: ' + RTRIM(LEFT(t.CIDADE, 15)) + N'. ' ELSE N'' END) END AS NVARCHAR(400)) AS AVISO,
           CAST(RTRIM(LEFT(t.NOME, 40)) AS VARCHAR(40)) AS NOME, CAST(RTRIM(LEFT(t.ENDERECO, 40)) AS VARCHAR(40)) AS ENDERECO, CAST(RTRIM(LEFT(t.CIDADE, 15)) AS VARCHAR(15)) AS CIDADE
    FROM COBR.Boleto b
    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
    CROSS APPLY (SELECT CAST(CASE b.SITUACAO WHEN 'EMITIDO' THEN '01' ELSE '02' END AS CHAR(2)) AS MOVIMENTO) m
    CROSS APPLY (SELECT COBR.fn_COBR_Texto_Cnab(b.PAGADOR_NOME, NULL) AS NOME, COBR.fn_COBR_Texto_Cnab(b.PAGADOR_ENDERECO, NULL) AS ENDERECO,
                        COBR.fn_COBR_Texto_Cnab(b.PAGADOR_CIDADE, NULL) AS CIDADE) t
    OUTER APPLY (SELECT TOP (1) r.NUMERO
                 FROM COBR.Remessa_Item i INNER JOIN COBR.Remessa r ON r.ID_REMESSA = i.ID_REMESSA
                 WHERE i.ID_BOLETO = b.ID_BOLETO AND i.MOVIMENTO = '01' AND i.ATIVO = 1 AND r.SITUACAO = 'GERADA'
                 ORDER BY r.ID_REMESSA DESC) en
    CROSS APPLY (SELECT CAST(CASE WHEN b.HOMOLOGACAO <> @Homologacao THEN 'OUTRO_AMBIENTE'
                                  WHEN m.MOVIMENTO = '02' AND en.NUMERO IS NOT NULL THEN 'ENTRADA_NAO_ENVIADA'
                                  WHEN m.MOVIMENTO = '02' THEN ''
                                  WHEN b.DT_VENCIMENTO < @Hoje THEN 'VENCIDO'
                                  WHEN b.HIBRIDO = 1 AND v.CHAVE_PIX = '' THEN 'SEM_CHAVE_PIX'
                                  WHEN b.MULTA_PERC <> ROUND(b.MULTA_PERC, 2) OR b.JUROS_MES_PERC <> ROUND(b.JUROS_MES_PERC, 2) THEN 'ENCARGO_DECIMAIS'
                                  WHEN b.PAGADOR_CPF_CNPJ LIKE '%[^0-9]%' OR LEN(b.PAGADOR_CPF_CNPJ) NOT IN (11, 14) THEN 'DOCUMENTO_LETRAS'
                                  WHEN t.NOME = '' OR t.ENDERECO = '' OR t.CIDADE = '' THEN 'PAGADOR_INVALIDO'
                                  ELSE '' END AS VARCHAR(40)) AS CODIGO) k
    WHERE b.ID_CONVENIO = @IdConvenio
      AND b.CANAL = 'CNAB240'
      AND (b.SITUACAO = 'EMITIDO'
           OR (b.SITUACAO = 'BAIXA_PEDIDA'
               AND NOT EXISTS (SELECT 1 FROM COBR.Remessa_Item x WHERE x.ID_BOLETO = b.ID_BOLETO AND x.MOVIMENTO = '02' AND x.ATIVO = 1)))
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Remessa_Linhas.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Remessa_Linhas]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Linhas do arquivo de remessa CNAB 240 (manual do Sicredi v2.9, capítulo 8), montadas
                a partir de COBR.Remessa e COBR.Remessa_Item (B3b). Cada linha tem 240 posições.
                Ordem: header do arquivo, header do lote, detalhes, trailer do lote, trailer do arquivo.
                Entrada (01): segmentos P e Q, R só com multa, Y04 só com QR Code PIX.
                Baixa (02): segmentos P e Q.
                Boleto emitido e entregue por nós (códigos 2 e 2), sem protesto (3 e 00).
                Juros: 2 = taxa mensal; sem juros, 3 (o manual fala em 0 e em 3: ver na homologação).
                Juros e multa contam do dia seguinte ao vencimento: data maior tira o QR Code.
                Usada só na geração: o que vale depois é o texto guardado em COBR.Remessa_Arquivo.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3b).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Remessa_Linhas]
(
    @IdRemessa  BIGINT
)
RETURNS TABLE
AS
RETURN
(
    WITH H AS
    (
        SELECT RIGHT('000000' + CONVERT(VARCHAR(10), r.NUMERO), 6) AS NUMERO,
               REPLACE(CONVERT(CHAR(10), r.DT_ARQUIVO, 103), '/', '') AS DATA,
               REPLACE(CONVERT(CHAR(8), r.DT_CRIACAO, 108), ':', '') AS HORA,
               RIGHT(REPLICATE('0', 15) + e.CNPJ, 15) AS CNPJ,
               '0' + v.COOPERATIVA AS AGENCIA,
               RIGHT(REPLICATE('0', 12) + REPLACE(REPLACE(c.NUMERO, '-', ''), '.', ''), 12) + CAST(c.NUMERO_DV AS CHAR(1)) AS CONTA,
               CAST(COBR.fn_COBR_Texto_Cnab(e.RAZAO_SOCIAL, 30) AS CHAR(30)) AS NOME,
               CAST(v.CHAVE_PIX AS CHAR(77)) AS CHAVE_PIX
        FROM COBR.Remessa r
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = r.ID_CONVENIO
        INNER JOIN BANCO.Conta c   ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = c.ID_EMPRESA
        WHERE r.ID_REMESSA = @IdRemessa
    ),
    D AS
    (
        SELECT ROW_NUMBER() OVER (ORDER BY i.ID_REMESSA_ITEM, s.ORDEM) AS SEQ, s.SEGMENTO, s.RESTO
        FROM COBR.Remessa_Item i
        INNER JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO
        CROSS JOIN H h
        CROSS APPLY (SELECT REPLACE(CONVERT(CHAR(10), DATEADD(DAY, 1, b.DT_VENCIMENTO), 103), '/', '') AS DIA_SEGUINTE) x
        CROSS APPLY
        (
            SELECT 1 AS ORDEM, 'P' AS SEGMENTO,
                   ' ' + i.MOVIMENTO + h.AGENCIA + ' ' + h.CONTA + ' '                                               -- 015 a 037
                 + b.NOSSO_NUMERO + SPACE(11)                                                                        -- 038 a 057
                 + '1' + '1' + '1' + '2' + '2'                                                                       -- 058 a 062 carteira, com registro, tradicional, emite, entrega
                 + CAST(b.SEU_NUMERO AS CHAR(15))                                                                    -- 063 a 077
                 + REPLACE(CONVERT(CHAR(10), b.DT_VENCIMENTO, 103), '/', '')                                         -- 078 a 085
                 + RIGHT(REPLICATE('0', 15) + CONVERT(VARCHAR(20), CONVERT(BIGINT, b.VALOR * 100)), 15)              -- 086 a 100
                 + '00000' + ' '                                                                                     -- 101 a 106
                 + CASE b.ESPECIE WHEN 'DMI' THEN '03' WHEN 'DSI' THEN '05' WHEN 'NP' THEN '12' WHEN 'RC' THEN '17' WHEN 'ND' THEN '19' ELSE '99' END   -- 107 a 108
                 + CASE b.ACEITE WHEN 1 THEN 'A' ELSE 'N' END                                                        -- 109
                 + REPLACE(CONVERT(CHAR(10), b.DT_EMISSAO, 103), '/', '')                                            -- 110 a 117
                 + CASE WHEN b.JUROS_MES_PERC > 0
                        THEN '2' + x.DIA_SEGUINTE + RIGHT(REPLICATE('0', 15) + CONVERT(VARCHAR(20), CONVERT(BIGINT, ROUND(b.JUROS_MES_PERC * 100, 0))), 15)
                        ELSE '3' + REPLICATE('0', 23) END                                                            -- 118 a 141
                 + REPLICATE('0', 54)                                                                                -- 142 a 195 desconto, IOF e abatimento
                 + CAST(b.SEU_NUMERO AS CHAR(25))                                                                    -- 196 a 220 volta igual no retorno
                 + '3' + '00' + '1' + '000' + '09' + REPLICATE('0', 10) + ' ' AS RESTO                               -- 221 a 240
            UNION ALL
            SELECT 2, 'Q',
                   ' ' + i.MOVIMENTO                                                                                 -- 015 a 017
                 + CASE LEN(b.PAGADOR_CPF_CNPJ) WHEN 11 THEN '1' ELSE '2' END                                        -- 018
                 + RIGHT(REPLICATE('0', 15) + b.PAGADOR_CPF_CNPJ, 15)                                                -- 019 a 033
                 + CAST(COBR.fn_COBR_Texto_Cnab(b.PAGADOR_NOME, 40) AS CHAR(40))                                     -- 034 a 073
                 + CAST(COBR.fn_COBR_Texto_Cnab(b.PAGADOR_ENDERECO, 40) AS CHAR(40)) + SPACE(15)                     -- 074 a 128
                 + b.PAGADOR_CEP                                                                                     -- 129 a 136
                 + CAST(COBR.fn_COBR_Texto_Cnab(b.PAGADOR_CIDADE, 15) AS CHAR(15)) + UPPER(b.PAGADOR_UF)             -- 137 a 153
                 + '0' + SPACE(55) + '000' + SPACE(28)                                                               -- 154 a 240 sem beneficiário final
            UNION ALL
            SELECT 3, 'R',
                   ' ' + i.MOVIMENTO + REPLICATE('0', 48)                                                            -- 015 a 065 descontos 2 e 3
                 + '2' + x.DIA_SEGUINTE + RIGHT(REPLICATE('0', 15) + CONVERT(VARCHAR(20), CONVERT(BIGINT, ROUND(b.MULTA_PERC * 100, 0))), 15)   -- 066 a 089
                 + SPACE(110) + REPLICATE('0', 29) + SPACE(2) + '0' + SPACE(9)                                       -- 090 a 240
            WHERE i.MOVIMENTO = '01' AND b.MULTA_PERC > 0
            UNION ALL
            SELECT 4, 'Y',
                   ' ' + i.MOVIMENTO + '04' + SPACE(62) + h.CHAVE_PIX + SPACE(82)                                    -- 015 a 240 TXID em branco: o Sicredi cria
            WHERE i.MOVIMENTO = '01' AND b.HIBRIDO = 1
        ) s
        WHERE i.ID_REMESSA = @IdRemessa
    ),
    T AS (SELECT COUNT(*) AS QTD FROM D)
    SELECT CAST(1 AS INT) AS LINHA,
           CAST('74800000' + SPACE(9) + '2' + RIGHT(h.CNPJ, 14) + SPACE(20) + h.AGENCIA + ' ' + h.CONTA + ' ' + h.NOME + CAST('SICREDI' AS CHAR(30)) + SPACE(10)
                + '1' + h.DATA + h.HORA + h.NUMERO + '081' + '01600' + SPACE(69) AS VARCHAR(300)) AS TEXTO
    FROM H h
    UNION ALL
    SELECT 2, CAST('74800011' + 'R' + '01' + SPACE(2) + '040' + ' ' + '2' + h.CNPJ + SPACE(20) + h.AGENCIA + ' ' + h.CONTA + ' ' + h.NOME + SPACE(80)
                   + '00' + h.NUMERO + h.DATA + '00000000' + SPACE(33) AS VARCHAR(300))
    FROM H h
    UNION ALL
    SELECT CAST(d.SEQ + 2 AS INT), CAST('74800013' + RIGHT('00000' + CONVERT(VARCHAR(10), d.SEQ), 5) + d.SEGMENTO + d.RESTO AS VARCHAR(300))
    FROM D d
    UNION ALL
    SELECT t.QTD + 3, CAST('74800015' + SPACE(9) + RIGHT('000000' + CONVERT(VARCHAR(10), t.QTD + 2), 6) + REPLICATE('0', 92) + SPACE(125) AS VARCHAR(300))
    FROM T t
    UNION ALL
    SELECT t.QTD + 4, CAST('74899999' + SPACE(9) + '000001' + RIGHT('000000' + CONVERT(VARCHAR(10), t.QTD + 4), 6) + '000000' + SPACE(205) AS VARCHAR(300))
    FROM T t
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Remessa_Conferir.sql
-- =============================================================================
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

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Remessa_Gerar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Remessa_Gerar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Gera o arquivo de remessa CNAB 240 de um convênio (B3b, desenho aprovado pelo Celso
                em 22/12/2026). Entra o que a prévia mostrou (fn_COBR_Remessa_Boletos); o ambiente
                vem do convênio, e homologação nunca vai junto com produção.
                Tudo ou nada: número da remessa, boletos (EMITIDO vira ENVIADO), itens e o texto do
                arquivo são gravados juntos. Antes de confirmar, a fn_COBR_Remessa_Conferir lê o
                arquivo pronto; com qualquer problema, nada fica gravado e o número não é gasto.
                @QtdEntradas, @QtdBaixas e @ValorEntradas: os totais da prévia que a pessoa viu. Se
                a lista mudou, recusa. NULL = não compara.
                Nome do arquivo: beneficiário + mês (1 a 9, O, N, D) + dia + extensão 001 a 999, que
                não se repete no dia nem depois de desfazer.
                Permissão: ENVIAR em COBR_BOLETO.
                Devolve 1 linha: SUCESSO, MENSAGEM, ID, NUMERO, ARQUIVO, QTD_ENTRADAS, QTD_BAIXAS,
                VALOR_ENTRADAS, HOMOLOGACAO.
  Changelog:
    v1.0 (22/12/2026) - Criação (B3b).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Remessa_Gerar @IdUsuario = 2, @IdConvenio = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Remessa_Gerar]
    @IdUsuario      INT,
    @IdConvenio     INT,
    @QtdEntradas    INT           = NULL,
    @QtdBaixas      INT           = NULL,
    @ValorEntradas  DECIMAL(18,2) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[COBR].[COBR_Remessa_Gerar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @Hoje         DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Homologa     BIT           = 0;
    DECLARE @Beneficiario CHAR(5);
    DECLARE @Entradas     INT           = 0;
    DECLARE @Baixas       INT           = 0;
    DECLARE @Valor        DECIMAL(18,2) = 0;
    DECLARE @Numero       INT;
    DECLARE @Sequencia    INT;
    DECLARE @Arquivo      VARCHAR(12)   = '';
    DECLARE @IdRemessa    BIGINT;
    DECLARE @Conteudo     VARCHAR(MAX);
    DECLARE @Linhas       INT;
    DECLARE @Problema     NVARCHAR(400);
    DECLARE @B TABLE (ID_BOLETO BIGINT NOT NULL PRIMARY KEY, MOVIMENTO CHAR(2) NOT NULL, VALOR DECIMAL(18,2) NOT NULL, NOME VARCHAR(40) NOT NULL, DT_VENCIMENTO DATE NOT NULL);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- convênio travado: ninguém emite, numera nem gera outra remessa dele até o fim
        SELECT @Homologa = CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END, @Beneficiario = v.BENEFICIARIO
        FROM COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) WHERE v.ID_CONVENIO = @IdConvenio;

        SET @Recusa = COBR.fn_COBR_Remessa_Recusa(@IdUsuario, @IdConvenio);

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Escolher os boletos';
            -- trava os candidatos antes de aplicar a regra: ninguém cancela no meio
            INSERT INTO @B (ID_BOLETO, MOVIMENTO, VALOR, NOME, DT_VENCIMENTO)
            SELECT b.ID_BOLETO, '', b.VALOR, '', b.DT_VENCIMENTO
            FROM COBR.Boleto b WITH (UPDLOCK, HOLDLOCK) WHERE b.ID_CONVENIO = @IdConvenio AND b.SITUACAO IN ('EMITIDO', 'BAIXA_PEDIDA');

            UPDATE x SET x.MOVIMENTO = f.MOVIMENTO, x.NOME = f.NOME
            FROM @B x INNER JOIN COBR.fn_COBR_Remessa_Boletos(@IdConvenio, @Homologa, @Hoje) f ON f.ID_BOLETO = x.ID_BOLETO AND f.CODIGO = '';
            DELETE FROM @B WHERE MOVIMENTO = '';

            SELECT @Entradas = ISNULL(SUM(CASE x.MOVIMENTO WHEN '01' THEN 1 ELSE 0 END), 0), @Baixas = ISNULL(SUM(CASE x.MOVIMENTO WHEN '02' THEN 1 ELSE 0 END), 0),
                   @Valor = ISNULL(SUM(CASE x.MOVIMENTO WHEN '01' THEN x.VALOR ELSE 0 END), 0)
            FROM @B x;

            IF @Entradas + @Baixas = 0
                SET @Recusa = N'Não há nada para enviar ao banco: veja a prévia.';
            IF @Recusa = N'' AND (ISNULL(@QtdEntradas, @Entradas) <> @Entradas OR ISNULL(@QtdBaixas, @Baixas) <> @Baixas OR ISNULL(@ValorEntradas, @Valor) <> @Valor)
                SET @Recusa = N'A lista mudou desde a prévia: confira de novo antes de gerar.';
            IF @Recusa = N'' AND @Entradas * 4 + @Baixas * 2 > 99999
                SET @Recusa = N'São boletos demais para um arquivo só.';   -- a sequência dos registros tem 5 posições
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Numeração';
            SELECT @Sequencia = ISNULL(MAX(r.SEQUENCIA_DIA), 0) + 1 FROM COBR.Remessa r WITH (UPDLOCK, HOLDLOCK) WHERE r.BENEFICIARIO = @Beneficiario AND r.DT_ARQUIVO = @Hoje;

            INSERT INTO COBR.Remessa_Numero (ID_CONVENIO, HOMOLOGACAO, ULTIMO_NUMERO, USUARIO_CRIACAO)
            SELECT @IdConvenio, @Homologa, 0, @Usuario
            WHERE NOT EXISTS (SELECT 1 FROM COBR.Remessa_Numero n WITH (UPDLOCK, HOLDLOCK) WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa);

            SELECT @Numero = n.ULTIMO_NUMERO + 1 FROM COBR.Remessa_Numero n WITH (UPDLOCK, HOLDLOCK) WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa;

            IF @Sequencia > 999 OR @Numero > 999999
                SET @Recusa = N'A numeração das remessas chegou ao limite. Fale com o suporte.';
        END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            UPDATE n SET n.ULTIMO_NUMERO = @Numero, n.DT_ALTERACAO = @Agora, n.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Remessa_Numero n WHERE n.ID_CONVENIO = @IdConvenio AND n.HOMOLOGACAO = @Homologa;

            SET @Arquivo = @Beneficiario + SUBSTRING('123456789OND', MONTH(@Hoje), 1) + RIGHT('0' + CONVERT(VARCHAR(2), DAY(@Hoje)), 2) + '.' + RIGHT('00' + CONVERT(VARCHAR(3), @Sequencia), 3);

            INSERT INTO COBR.Remessa (ID_CONVENIO, HOMOLOGACAO, NUMERO, BENEFICIARIO, DT_ARQUIVO, SEQUENCIA_DIA, ARQUIVO, QTD_ENTRADAS, QTD_BAIXAS, VALOR_ENTRADAS, DT_CRIACAO, USUARIO_CRIACAO)
            VALUES (@IdConvenio, @Homologa, @Numero, @Beneficiario, @Hoje, @Sequencia, @Arquivo, @Entradas, @Baixas, @Valor, @Agora, @Usuario);
            SET @IdRemessa = CONVERT(BIGINT, SCOPE_IDENTITY());

            INSERT INTO COBR.Remessa_Item (ID_REMESSA, ID_BOLETO, MOVIMENTO, USUARIO_CRIACAO)
            SELECT @IdRemessa, x.ID_BOLETO, x.MOVIMENTO, @Usuario FROM @B x ORDER BY x.MOVIMENTO, x.NOME, x.DT_VENCIMENTO, x.ID_BOLETO;

            SET @EtapaAtual = 'Montar o arquivo';
            SELECT @Conteudo = STRING_AGG(CAST(l.TEXTO + CHAR(13) + CHAR(10) AS VARCHAR(MAX)), '') WITHIN GROUP (ORDER BY l.LINHA), @Linhas = COUNT(*)
            FROM COBR.fn_COBR_Remessa_Linhas(@IdRemessa) l;

            SET @EtapaAtual = 'Conferir o arquivo';
            SELECT TOP (1) @Problema = N'Remessa reprovada na conferência, linha ' + CONVERT(NVARCHAR(10), f.LINHA) + N': ' + f.PROBLEMA
            FROM COBR.fn_COBR_Remessa_Conferir(@Conteudo, @IdRemessa) f ORDER BY f.LINHA;
            IF @Problema IS NOT NULL
                THROW 50001, @Problema, 1;

            SET @EtapaAtual = 'Guardar o arquivo';
            INSERT INTO COBR.Remessa_Arquivo (ID_REMESSA, CONTEUDO, QTD_LINHAS, HASH_SHA256, USUARIO_CRIACAO)
            VALUES (@IdRemessa, @Conteudo, @Linhas, CONVERT(CHAR(64), HASHBYTES('SHA2_256', @Conteudo), 2), @Usuario);

            UPDATE b SET b.SITUACAO = 'ENVIADO', b.MOTIVO_SITUACAO = N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' (' + @Arquivo + N').', b.DT_ALTERACAO = @Agora, b.USUARIO_ALTERACAO = @Usuario
            FROM COBR.Boleto b INNER JOIN @B x ON x.ID_BOLETO = b.ID_BOLETO
            WHERE x.MOVIMENTO = '01' AND b.SITUACAO = 'EMITIDO';
            IF @@ROWCOUNT <> @Entradas
                THROW 50001, N'Quantidade de boletos marcados diferente da conferida.', 1;
        END;
        COMMIT TRANSACTION;   -- na recusa, nada foi gravado

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Recusa = N'' THEN N'Remessa nº ' + CONVERT(NVARCHAR(10), @Numero) + N' gerada (' + @Arquivo + N'): ' + CONVERT(NVARCHAR(10), @Entradas)
                              + CASE @Entradas WHEN 1 THEN N' boleto novo e ' ELSE N' boletos novos e ' END + CONVERT(NVARCHAR(10), @Baixas)
                              + CASE @Baixas WHEN 1 THEN N' pedido de baixa.' ELSE N' pedidos de baixa.' END + N' Falta enviar pelo Sicredi Internet.'
                         ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM,
               @IdRemessa AS ID, CASE WHEN @Recusa = N'' THEN @Numero END AS NUMERO, @Arquivo AS ARQUIVO, @Entradas AS QTD_ENTRADAS, @Baixas AS QTD_BAIXAS, @Valor AS VALOR_ENTRADAS, @Homologa AS HOMOLOGACAO;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Problema IS NOT NULL THEN N'O arquivo não passou na conferência e não foi gerado. Nada mudou; o erro foi registrado para análise.'
                         ELSE N'Não foi possível gerar a remessa. Nada foi gravado; o erro foi registrado para análise.' END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(NULL AS BIGINT) AS ID, CAST(NULL AS INT) AS NUMERO, CAST('' AS VARCHAR(12)) AS ARQUIVO, CAST(0 AS INT) AS QTD_ENTRADAS, CAST(0 AS INT) AS QTD_BAIXAS,
               CAST(0 AS DECIMAL(18,2)) AS VALOR_ENTRADAS, @Homologa AS HOMOLOGACAO;
    END CATCH;
END;
GO

PRINT N'Pacote b3b concluído sem erro.';
GO

SET NOEXEC OFF;
GO
