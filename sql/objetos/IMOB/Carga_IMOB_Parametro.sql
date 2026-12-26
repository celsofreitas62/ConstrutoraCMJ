/*******************************************************************************
  Objeto      : carga dos parâmetros do módulo Imóveis em [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 25/12/2026
  Descrição   : Só insere o que falta (regra 39): nunca sobrescreve o valor que a CMJ alterou.
                Parâmetro NOVO: pôr também o número no fim da Carga_SIS_Parametro_Numero.sql
                (P50), no mesmo pacote.

  Changelog:
    v1.0 (25/12/2026) - Criação (I2).
    v1.1 (26/12/2026) - I4a: tabela de preços (nº 238 a 241).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaParametro;
SELECT v.CHAVE, v.VALOR, v.TIPO, v.DESCRICAO, v.NIVEL, v.OPCOES
INTO #CargaParametro
FROM (VALUES
        (CAST('IMOB_SEM_REGISTRO' AS VARCHAR(60)), CAST(N'AVISO' AS NVARCHAR(4000)), CAST('TEXTO' AS VARCHAR(10)),
         CAST(N'Imóveis: pôr a obra à venda sem o número do registro da incorporação no cartório. AVISO = avisa e deixa confirmar; BLOQUEIO = não deixa; NAO = não confere.' AS NVARCHAR(400)), 1, CAST(N'AVISO;BLOQUEIO;NAO' AS NVARCHAR(400))),
        ('IMOB_FRACAO_TOLERANCIA', N'0.20', 'DECIMAL',
         N'Imóveis: diferença aceita, em pontos percentuais, entre a soma das frações ideais da obra e 100% (o contrato arredonda cada uma em 2 casas).', 1, N''),
        ('IMOB_AREA_TOLERANCIA', N'0.05', 'DECIMAL',
         N'Imóveis: diferença aceita, em m², entre a área total da unidade e a soma das partes.', 1, N''),
        ('IMOB_LOTE_MAX', N'300', 'INTEIRO',
         N'Imóveis: máximo de unidades ou de vagas incluídas de uma vez. Protege contra erro de digitação.', 1, N''),
        ('IMOB_PRECO_ARREDONDAMENTO', N'0.01', 'DECIMAL',
         N'Imóveis: arredondamento do preço reajustado, em R$, para o múltiplo mais próximo. 0.01 = centavos; 100 = de cem em cem reais. Dá para mudar em cada reajuste.', 1, N''),
        ('IMOB_PRECO_VARIACAO_MAX', N'20', 'DECIMAL',
         N'Imóveis: variação do preço, em %, sobre a tabela em vigor, acima da qual o sistema avisa antes de pôr a tabela nova em vigor. Protege contra erro de digitação. 0 = não avisa.', 1, N''),
        ('IMOB_REAJUSTE_RESERVADA', N'N', 'SN',
         N'Imóveis: S = o reajuste da tabela de preços também muda o preço da unidade reservada; N = ela mantém o preço da reserva.', 1, N''),
        ('IMOB_TABELA_SEM_PRECO', N'AVISO', 'TEXTO',
         N'Imóveis: pôr em vigor uma tabela de preços com unidade à venda sem preço. AVISO = avisa e deixa confirmar; BLOQUEIO = não deixa; NAO = não confere.', 1, N'AVISO;BLOQUEIO;NAO')
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, NIVEL, OPCOES);

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN, NIVEL_MINIMO, OPCOES)
SELECT c.CHAVE, c.VALOR, c.VALOR, c.TIPO, c.DESCRICAO, m.ID_MODULO, 1, c.NIVEL, c.OPCOES
FROM #CargaParametro c
INNER JOIN SIS.Modulo m ON m.CODIGO = 'IMOB'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = c.CHAVE);

UPDATE p
   SET p.NIVEL_MINIMO = c.NIVEL, p.OPCOES = c.OPCOES, p.DESCRICAO = c.DESCRICAO, p.VALOR_PADRAO = c.VALOR
FROM SIS.Parametro p
INNER JOIN #CargaParametro c ON c.CHAVE = p.CHAVE
WHERE p.NIVEL_MINIMO <> c.NIVEL OR p.OPCOES <> c.OPCOES OR p.DESCRICAO <> c.DESCRICAO OR p.VALOR_PADRAO <> c.VALOR;

DROP TABLE IF EXISTS #CargaParametro;
GO
