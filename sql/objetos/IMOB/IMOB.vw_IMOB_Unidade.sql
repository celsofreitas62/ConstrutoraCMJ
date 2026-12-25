/*******************************************************************************
  Objeto      : [IMOB].[vw_IMOB_Unidade]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Unidade com os nomes da obra, do bloco, do pavimento e da situação e as vagas
                dela. Fonte única das listas, da ficha e do espelho de vendas. Inclui as
                desativadas e as da lixeira (quem chama filtra).

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.vw_IMOB_Unidade;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [IMOB].[vw_IMOB_Unidade]
AS
SELECT u.ID_UNIDADE, u.ID_EMPREENDIMENTO, e.NOME AS EMPREENDIMENTO, e.ID_CENTRO_CUSTO, cc.CODIGO AS CENTRO_CODIGO, cc.ID_EMPRESA,
       u.ID_BLOCO, ISNULL(b.NOME, N'') AS BLOCO, ISNULL(b.ORDEM, 0) AS BLOCO_ORDEM,
       u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, IMOB.fn_IMOB_Unidade_Nome(u.TIPO, u.NUMERO) AS NOME,
       u.PAVIMENTO, IMOB.fn_IMOB_Pavimento_Nome(u.PAVIMENTO) AS PAVIMENTO_NOME,
       u.SITUACAO, IMOB.fn_IMOB_Situacao_Nome(u.SITUACAO) AS SITUACAO_NOME,
       u.DORMITORIOS, u.SUITES, u.BANHEIROS, u.COMODOS,
       u.AREA_PRIVATIVA, u.AREA_PRIVATIVA_PADRAO, u.AREA_PRIVATIVA_DIFERENTE, u.AREA_VARANDA, u.AREA_GARAGEM, u.AREA_COMUM, u.AREA_TOTAL, u.AREA_DESCOBERTA,
       u.FRACAO_IDEAL, u.FRACAO_TERRENO, u.MATRICULA, u.CONFRONTACOES, u.DESCRICAO_CONTRATO, u.OBSERVACAO,
       ISNULL(v.QTD, 0) AS QTD_VAGAS, ISNULL(v.VAGAS, N'') AS VAGAS,
       u.ID_LOTE, u.CODIGO_ACCESS, u.ATIVO, CAST(CASE WHEN u.DT_EXCLUSAO IS NULL THEN 0 ELSE 1 END AS BIT) AS NA_LIXEIRA,
       u.DT_CRIACAO, u.USUARIO_CRIACAO, u.DT_ALTERACAO, ISNULL(u.USUARIO_ALTERACAO, N'') AS USUARIO_ALTERACAO
FROM IMOB.Unidade u
INNER JOIN IMOB.Empreendimento e ON e.ID_EMPREENDIMENTO = u.ID_EMPREENDIMENTO
INNER JOIN CAD.Centro_Custo cc   ON cc.ID_CENTRO_CUSTO = e.ID_CENTRO_CUSTO
LEFT  JOIN IMOB.Bloco b          ON b.ID_BLOCO = u.ID_BLOCO
OUTER APPLY (SELECT COUNT(*) AS QTD, STRING_AGG(CONVERT(NVARCHAR(MAX), g.NUMERO), N', ') WITHIN GROUP (ORDER BY TRY_CONVERT(INT, g.NUMERO), g.NUMERO) AS VAGAS
             FROM IMOB.Vaga g WHERE g.ID_UNIDADE = u.ID_UNIDADE AND g.DT_EXCLUSAO IS NULL) v;
GO
