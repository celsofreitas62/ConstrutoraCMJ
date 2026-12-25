/*******************************************************************************
  Objeto      : [IMOB].[fn_IMOB_Empreendimento_Conferencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Regra 7 do desenho: o que não fecha no cadastro da obra. Uma linha por achado;
                nenhuma linha = tudo certo. NIVEL: PENDENCIA (acertar) ou INFORMA.
                Só unidades e vagas ativas, fora da lixeira. Tolerâncias em parâmetro:
                IMOB_FRACAO_TOLERANCIA (soma das frações) e IMOB_AREA_TOLERANCIA (m²).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.fn_IMOB_Empreendimento_Conferencia(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [IMOB].[fn_IMOB_Empreendimento_Conferencia] (@IdEmpreendimento INT)
RETURNS TABLE
AS
RETURN
WITH U AS
(
    SELECT u.* FROM IMOB.Unidade u WHERE u.ID_EMPREENDIMENTO = @IdEmpreendimento AND u.ATIVO = 1 AND u.DT_EXCLUSAO IS NULL
),
V AS
(
    SELECT v.* FROM IMOB.Vaga v WHERE v.ID_EMPREENDIMENTO = @IdEmpreendimento AND v.ATIVO = 1 AND v.DT_EXCLUSAO IS NULL
),
T AS
(
    SELECT COUNT(*) AS QTD, SUM(u.FRACAO_IDEAL) AS FRACAO, SUM(CASE WHEN u.FRACAO_IDEAL IS NULL THEN 1 ELSE 0 END) AS SEM_FRACAO,
           SUM(CASE WHEN u.NUMERO_UNIDADE = '' THEN 1 ELSE 0 END) AS SEM_NUMERO
    FROM U u
),
P AS
(
    SELECT SIS.fn_SIS_Parametro_Decimal('IMOB_FRACAO_TOLERANCIA') AS TOL_FRACAO, SIS.fn_SIS_Parametro_Decimal('IMOB_AREA_TOLERANCIA') AS TOL_AREA
)
SELECT CAST(x.CODIGO AS VARCHAR(20)) AS CODIGO, CAST(x.NIVEL AS VARCHAR(10)) AS NIVEL, CAST(x.MENSAGEM AS NVARCHAR(400)) AS MENSAGEM, x.QTD, x.ORDEM
FROM (
    SELECT 'SEM_REGISTRO' AS CODIGO, 'PENDENCIA' AS NIVEL, N'Obra à venda sem o número do registro da incorporação no cartório.' AS MENSAGEM, 1 AS QTD, 10 AS ORDEM
    FROM IMOB.Empreendimento e WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.SITUACAO = 'A_VENDA' AND e.REGISTRO_INCORPORACAO = N''
    UNION ALL
    SELECT 'QTD_UNIDADES', 'PENDENCIA', N'A obra tem ' + CONVERT(NVARCHAR(6), e.QTD_UNIDADES_PREVISTA) + N' unidades e o cadastro tem ' + CONVERT(NVARCHAR(6), t.QTD) + N'.',
           ABS(e.QTD_UNIDADES_PREVISTA - t.QTD), 20
    FROM IMOB.Empreendimento e CROSS JOIN T t WHERE e.ID_EMPREENDIMENTO = @IdEmpreendimento AND e.QTD_UNIDADES_PREVISTA <> t.QTD
    UNION ALL
    SELECT 'FRACAO_SOMA', 'PENDENCIA', N'As frações ideais somam ' + REPLACE(CONVERT(NVARCHAR(20), CAST(t.FRACAO AS DECIMAL(12,4))), N'.', N',') + N'%, e não 100%.', 1, 30
    FROM T t CROSS JOIN P p WHERE (t.SEM_FRACAO = 0 AND ABS(t.FRACAO - 100) > p.TOL_FRACAO) OR t.FRACAO - 100 > p.TOL_FRACAO
    UNION ALL
    SELECT 'FRACAO_FALTA', 'PENDENCIA', N'Unidades sem a fração ideal: ' + CONVERT(NVARCHAR(6), t.SEM_FRACAO) + N'.', t.SEM_FRACAO, 40
    FROM T t WHERE t.SEM_FRACAO > 0
    UNION ALL
    SELECT 'AREA_SOMA', 'PENDENCIA', LEFT(N'As áreas não fecham em: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO)), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 50
    FROM U u CROSS JOIN P p
    WHERE ABS(u.AREA_PRIVATIVA + u.AREA_COMUM - u.AREA_TOTAL) > p.TOL_AREA OR ABS(u.AREA_PRIVATIVA_PADRAO + u.AREA_PRIVATIVA_DIFERENTE - u.AREA_PRIVATIVA) > p.TOL_AREA
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'UNIDADE_REPETIDA', 'PENDENCIA', LEFT(N'Unidade com e sem o bloco, talvez repetida: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO)), N', ') WITHIN GROUP (ORDER BY u.ID_UNIDADE) + N'.', 400), COUNT(*), 60
    FROM U u WHERE u.ID_BLOCO IS NULL AND EXISTS (SELECT 1 FROM U x WHERE x.ID_BLOCO IS NOT NULL AND x.TIPO = u.TIPO AND x.NUMERO = u.NUMERO)
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'VAGA_REPETIDA', 'PENDENCIA', LEFT(N'Vaga com e sem o bloco, talvez repetida: ' + STRING_AGG(CONVERT(NVARCHAR(MAX), v.NUMERO), N', ') WITHIN GROUP (ORDER BY v.ID_VAGA) + N'.', 400), COUNT(*), 70
    FROM V v WHERE v.ID_BLOCO IS NULL AND EXISTS (SELECT 1 FROM V x WHERE x.ID_BLOCO IS NOT NULL AND x.NUMERO = v.NUMERO)
    HAVING COUNT(*) > 0
    UNION ALL
    SELECT 'SEM_NUMERO_UNIDADE', 'INFORMA', N'Unidades sem o número da unidade no registro: ' + CONVERT(NVARCHAR(6), t.SEM_NUMERO) + N'.', t.SEM_NUMERO, 80
    FROM T t WHERE t.SEM_NUMERO > 0
    UNION ALL
    SELECT 'VAGA_LIVRE', 'INFORMA', N'Vagas livres: ' + CONVERT(NVARCHAR(6), COUNT(*)) + N'.', COUNT(*), 90
    FROM V v WHERE v.ID_UNIDADE IS NULL
    HAVING COUNT(*) > 0
) x;
GO
