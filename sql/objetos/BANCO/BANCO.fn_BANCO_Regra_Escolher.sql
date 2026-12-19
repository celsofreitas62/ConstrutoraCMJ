/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Regra_Escolher]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026
  Descrição   : A regra de classificação que vale para uma linha do extrato
                (etapa 04i4b): ativa e não excluída, mesmo sinal (D débito, C
                crédito), da conta da linha ou de todas as contas, com o
                texto-chave IGUAL ou CONTEM o trecho. Desempate: IGUAL antes
                de CONTEM, regra da conta antes da geral, trecho mais longo,
                mais usada, mais nova. Devolve 0 ou 1 linha.
                Fonte única para a ficha, a lista, o lançamento em lote e o
                lançamento automático. Function em linha.
  Changelog:
    v1.0 (02/12/2026) - Criação (etapa 04i4b).
    v1.1 (19/12/2026) - R09 (M8b): devolve ID_CONTA_TRANSFERENCIA (regra do
                        tipo transferência).
  Homologação (LOCAL):
    -- SELECT * FROM BANCO.fn_BANCO_Regra_Escolher(1);
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Regra_Escolher] (@IdExtratoLinha BIGINT)
RETURNS TABLE
AS
RETURN
    SELECT TOP 1 r.ID_REGRA, r.ID_CONTA, r.SINAL, r.CONDICAO, r.TEXTO, r.ID_PESSOA, r.ID_CENTRO_CUSTO, r.ID_PLANO_CONTA,
           r.HISTORICO, r.FORMA, r.LANCAR_AUTOMATICO, r.ORIGEM, r.QTD_USOS, k.CHAVE AS TEXTO_CHAVE,
           r.ID_CONTA_TRANSFERENCIA
    FROM BANCO.Extrato_Linha l WITH (NOLOCK)
    CROSS APPLY (SELECT BANCO.fn_BANCO_Texto_Chave(l.HISTORICO) AS CHAVE) k
    INNER JOIN BANCO.Regra_Classificacao r WITH (NOLOCK)
            ON r.SINAL = CASE WHEN l.VALOR < 0 THEN 'D' ELSE 'C' END
           AND r.ATIVO = 1 AND r.DT_EXCLUSAO IS NULL
           AND (r.ID_CONTA IS NULL OR r.ID_CONTA = l.ID_CONTA)
           AND ((r.CONDICAO = 'IGUAL' AND r.TEXTO = k.CHAVE) OR (r.CONDICAO = 'CONTEM' AND CHARINDEX(r.TEXTO, k.CHAVE) > 0))
    WHERE l.ID_EXTRATO_LINHA = @IdExtratoLinha
      AND k.CHAVE <> N''
    ORDER BY CASE r.CONDICAO WHEN 'IGUAL' THEN 0 ELSE 1 END, CASE WHEN r.ID_CONTA IS NULL THEN 1 ELSE 0 END,
             LEN(r.TEXTO) DESC, r.QTD_USOS DESC, r.ID_REGRA DESC;
GO
