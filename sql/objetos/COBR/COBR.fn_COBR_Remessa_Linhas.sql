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
