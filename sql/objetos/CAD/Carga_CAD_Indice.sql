/*******************************************************************************
  Objeto      : carga de [CAD].[Indice] e [CAD].[Indice_Valor]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Índices de fábrica (P33a1): INCC-M (FGV, Dez/1992 = 1; reajuste
                durante a obra) e IGP-M (FGV; depois do habite-se, contrato,
                cláusula 7ª b). CASAS_CALCULO = 4 nos dois (v1.1; Renata, pergunta 2 do
                questionário P33a: o índice calculado leva 4 casas).
                Valores: a tabela do INCC-M 2026 enviada pela Renata em
                06/12/2026 (jan a nov, variação e número-índice, INFORMADO) e
                dez/2025 = 4.253,55 (deduzido do acumulado no ano e do grupo
                "Orion Dez2025" do Access, a confirmar). Só insere o que falta
                (regra 39): nunca sobrescreve o que a CMJ gravou.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a1).
    v1.1 (07/12/2026) - P02f3a: CASAS_CALCULO = 4 (o número-índice que o sistema calcula,
                        como a Renata calcula à mão; questionário P33a, pergunta 2).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO CAD.Indice (CODIGO, NOME, FONTE, CASAS_CALCULO, OBSERVACAO, SISTEMA, USUARIO_CRIACAO)
SELECT v.CODIGO, v.NOME, v.FONTE, v.CASAS, v.OBS, 1, N'instalacao'
FROM (VALUES
        ('INCC-M', N'INCC-M (Índice Nacional de Custo da Construção - Mercado)', N'FGV - IBRE', CAST(4 AS TINYINT),
         N'Número-índice Dez/1992 = 1. Reajuste das parcelas durante a obra (contrato, cláusula 7ª a).'),
        ('IGP-M', N'IGP-M (Índice Geral de Preços - Mercado)', N'FGV - IBRE', CAST(4 AS TINYINT),
         N'Reajuste depois da certidão de construção (habite-se), continuando o reajuste anterior (contrato, cláusula 7ª b).')
     ) v (CODIGO, NOME, FONTE, CASAS, OBS)
WHERE NOT EXISTS (SELECT 1 FROM CAD.Indice i WHERE i.CODIGO = v.CODIGO);

INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, VARIACAO_PERC, NUMERO_INDICE, ORIGEM, OBSERVACAO, USUARIO_CRIACAO)
SELECT i.ID_INDICE, v.MES, v.VAR, v.NUM, 'INFORMADO', v.OBS, N'instalacao'
FROM CAD.Indice i
CROSS JOIN (VALUES
        (CAST('2025-12-01' AS DATE), CAST(NULL AS DECIMAL(9,4)), CAST(4253.55 AS DECIMAL(18,6)), N'Deduzido (acumulado no ano de 2026 e grupo "Orion Dez2025" do Access); confirmar com a tabela da FGV.'),
        ('2026-01-01', 0.63, 4280.34, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-02-01', 0.34, 4294.90, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-03-01', 0.36, 4310.36, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-04-01', 1.04, 4355.18, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-05-01', 0.77, 4388.72, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-06-01', 0.85, 4426.02, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-07-01', 0.62, 4453.47, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-08-01', 0.85, 4491.32, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-09-01', 0.25, 4502.55, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-10-01', 0.35, 4518.31, N'Tabela INCC-M 2026 da Renata (06/12/2026).'),
        ('2026-11-01', 0.30, 4531.86, N'Tabela INCC-M 2026 da Renata (06/12/2026).')
     ) v (MES, VAR, NUM, OBS)
WHERE i.CODIGO = 'INCC-M'
  AND NOT EXISTS (SELECT 1 FROM CAD.Indice_Valor x WHERE x.ID_INDICE = i.ID_INDICE AND x.MES = v.MES);
GO
