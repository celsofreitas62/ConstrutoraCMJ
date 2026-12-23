/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Boleto_Filtro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Filtros da tela Boletos (COB-0001), sem a situação: fonte única da lista e do
                resumo, para os quadros do alto sempre baterem com a lista.
                @CampoData: VENCIMENTO ou EMISSAO. @Ambiente: PRODUCAO, HOMOLOGACAO ou TODOS.
                @Busca: parte do cliente, documento ou referente; valor exato; ou número (nosso
                número com ou sem pontuação, nº do lançamento, CPF/CNPJ, linha digitável ou
                código de barras inteiros).
                VENCIDO = 1: ainda vale, sem baixa pedida, e o vencimento já passou.
  Changelog:
    v1.0 (23/12/2026) - Criação (B5c1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Boleto_Filtro]
(
    @IdEmpresa  INT,
    @CampoData  VARCHAR(12),
    @De         DATE,
    @Ate        DATE,
    @Ambiente   VARCHAR(12),
    @Busca      NVARCHAR(100),
    @Hoje       DATE
)
RETURNS TABLE
AS
RETURN
(
    SELECT b.ID_BOLETO, b.ID_EMPRESA, b.SITUACAO, b.HOMOLOGACAO, b.VALOR, b.DT_EMISSAO, b.DT_VENCIMENTO, b.PAGADOR_NOME,
           CAST(CASE WHEN b.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO') AND b.DT_VENCIMENTO < @Hoje AND pg.TEXTO IS NULL THEN 1 ELSE 0 END AS BIT) AS VENCIDO,
           ISNULL(pg.TEXTO, N'') AS PAGO_PENDENTE
    FROM COBR.Boleto b WITH (NOLOCK)
    CROSS APPLY (SELECT LTRIM(RTRIM(ISNULL(@Busca, N''))) AS TERMO) t
    CROSS APPLY (SELECT N'%' + REPLACE(REPLACE(REPLACE(t.TERMO, N'[', N'[[]'), N'%', N'[%]'), N'_', N'[_]') + N'%' AS PARTE,
                        REPLACE(REPLACE(REPLACE(REPLACE(t.TERMO, N'/', N''), N'-', N''), N'.', N''), N' ', N'') AS SO_NUMERO,
                        TRY_CONVERT(DECIMAL(18,2), REPLACE(REPLACE(t.TERMO, N'.', N''), N',', N'.')) AS VALOR) k
    CROSS APPLY (SELECT CASE WHEN k.SO_NUMERO <> N'' AND k.SO_NUMERO NOT LIKE N'%[^0-9]%' THEN CONVERT(VARCHAR(100), k.SO_NUMERO) ELSE '' END AS NUMERO) n
    OUTER APPLY COBR.fn_COBR_Boleto_Pago_Pendente(b.ID_BOLETO) pg
    WHERE (@IdEmpresa IS NULL OR b.ID_EMPRESA = @IdEmpresa)
      AND (@De  IS NULL OR CASE @CampoData WHEN 'EMISSAO' THEN b.DT_EMISSAO ELSE b.DT_VENCIMENTO END >= @De)
      AND (@Ate IS NULL OR CASE @CampoData WHEN 'EMISSAO' THEN b.DT_EMISSAO ELSE b.DT_VENCIMENTO END <= @Ate)
      AND (@Ambiente = 'TODOS' OR b.HOMOLOGACAO = CASE @Ambiente WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END)
      AND (   t.TERMO = N''
           OR b.PAGADOR_NOME COLLATE Latin1_General_CI_AI LIKE k.PARTE
           OR b.REFERENTE    COLLATE Latin1_General_CI_AI LIKE k.PARTE
           OR b.DOCUMENTO    COLLATE Latin1_General_CI_AI LIKE k.PARTE
           OR b.VALOR = k.VALOR
           OR (LEN(n.NUMERO) BETWEEN 3 AND 9 AND b.NOSSO_NUMERO LIKE '%' + n.NUMERO + '%')
           OR (LEN(n.NUMERO) BETWEEN 1 AND 18 AND b.ID_LANCAMENTO = TRY_CONVERT(BIGINT, n.NUMERO))
           OR (LEN(n.NUMERO) IN (11, 14) AND b.PAGADOR_CPF_CNPJ = n.NUMERO)
           OR (LEN(n.NUMERO) = 47 AND b.LINHA_DIGITAVEL = n.NUMERO)
           OR (LEN(n.NUMERO) = 44 AND b.CODIGO_BARRAS = n.NUMERO))
);
GO
