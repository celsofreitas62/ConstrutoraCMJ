/*******************************************************************************
  Pacote      : P02f3e - empresas da CMJ no livro caixa contabil (LIVRO_CONTABIL pelo CNPJ); so migracao
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 08/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p02f3 ja rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : conferir CAD.Empresa.LIVRO_CONTABIL (5 empresas = 1).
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
-- Arquivo: sql/objetos/MIG/Carga_MIG_Empresa_Livro_Contabil.sql
-- =============================================================================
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

PRINT N'Pacote p02f3e_mig concluído sem erro.';
GO

SET NOEXEC OFF;
GO
