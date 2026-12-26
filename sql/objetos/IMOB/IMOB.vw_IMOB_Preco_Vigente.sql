/*******************************************************************************
  Objeto      : [IMOB].[vw_IMOB_Preco_Vigente]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Preço em vigor de cada unidade. Fonte única para a ficha, o espelho e Vendas. A unidade
                vendida depois da tabela continua aqui: quem chama olha a situação dela.

  Changelog:
    v1.0 (26/12/2026) - Criação (I4a).

  Homologação (LOCAL):
    -- SELECT * FROM IMOB.vw_IMOB_Preco_Vigente;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER VIEW [IMOB].[vw_IMOB_Preco_Vigente]
AS
SELECT i.ID_UNIDADE, t.ID_EMPREENDIMENTO, t.ID_TABELA_PRECO, t.MES_BASE, t.DT_VIGENCIA, i.PRECO,
       ISNULL(cp.ID_CONDICAO, co.ID_CONDICAO) AS ID_CONDICAO, CAST(CASE WHEN cp.ID_CONDICAO IS NULL THEN 0 ELSE 1 END AS BIT) AS CONDICAO_PROPRIA
FROM IMOB.Tabela_Preco t
INNER JOIN IMOB.Tabela_Preco_Item i ON i.ID_TABELA_PRECO = t.ID_TABELA_PRECO
LEFT  JOIN IMOB.Condicao cp ON cp.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND cp.ID_UNIDADE = i.ID_UNIDADE
LEFT  JOIN IMOB.Condicao co ON co.ID_TABELA_PRECO = t.ID_TABELA_PRECO AND co.ID_UNIDADE IS NULL
WHERE t.SITUACAO = 'VIGENTE';
GO
