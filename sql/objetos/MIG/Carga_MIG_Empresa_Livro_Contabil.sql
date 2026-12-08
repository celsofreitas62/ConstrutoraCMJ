/*******************************************************************************
  Objeto      : carga de [CAD].[Empresa].LIVRO_CONTABIL (migração da CMJ)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 08/12/2026
  Descrição   : Empresas da CMJ que vão para a contabilidade e controlam saldo
                contábil (livro caixa contábil), decisão do Celso de 07/12/2026
                com as respostas da Renata (questionário P33b): Construtora
                Marcilio Judice, Holding Judice e Filhos, Orion, Opera e Music =
                1; as demais = 0. Pelo CNPJ. Depois a administradora muda na
                ficha da empresa. Idempotente.
  Changelog:
    v1.0 (08/12/2026) - Criação (P02f3e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

UPDATE e
   SET e.LIVRO_CONTABIL = CASE WHEN e.CNPJ IN ('25686528000197', '27546995000147', '52095394000102', '56304064000130', '68542803000101') THEN 1 ELSE 0 END
FROM CAD.Empresa e
WHERE e.LIVRO_CONTABIL <> CASE WHEN e.CNPJ IN ('25686528000197', '27546995000147', '52095394000102', '56304064000130', '68542803000101') THEN 1 ELSE 0 END;
GO
