/*******************************************************************************
  Objeto      : carga do de-para do arquivo morto (FIN.Arquivo_Morto)
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : AM-c1: preenche em FIN.Arquivo_Morto o que o "Retornar ao
                movimento" precisa e que só a migração sabe (schema MIG):
                obra/centro de custo, parceiro, conta do plano e conta bancária
                do cadastro novo, integração contábil e TIPO_LINHA:
                  TITULO        conta a pagar ou a receber (pode voltar);
                  CONTRAPARTIDA linha das contas "Creditos" e "Debitos";
                  PAGTO_LOTE    saída do banco pelo total de um pagamento em
                                lote (os títulos do lote são as outras linhas;
                                lote sem título nenhum = a linha é o título);
                  TRANSFERENCIA movimento entre contas (grupo 1 do plano do
                                Access, "Movimento Contas": suprimento de caixa,
                                depósito...; também fica fora do custo);
                  RESUMO        "Sd Acum".
                Título pago em lote: ID_CONTA = o banco que pagou o lote.
                Só preenche linha ainda sem TIPO_LINHA (idempotente). Sem o
                schema MIG no banco, só separa os resumos e os títulos.
                Nova carga do arquivo morto pela migração: rodar de novo.

  Changelog:
    v1.0 (21/12/2026) - Criação (AM-c1).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
SET XACT_ABORT ON;

IF OBJECT_ID(N'MIG.Movimento', N'U') IS NOT NULL AND OBJECT_ID(N'MIG.DePara_Centro', N'U') IS NOT NULL AND OBJECT_ID(N'MIG.DePara_Plano', N'U') IS NOT NULL
   AND EXISTS (SELECT 1 FROM FIN.Arquivo_Morto a WHERE a.TIPO_LINHA = '')
BEGIN
    DROP TABLE IF EXISTS #Lote;

    -- pagamento em lote: o banco que pagou (só quando é um só)
    SELECT m.UNIDADE, MIN(k.ID_CONTA) AS ID_CONTA
    INTO #Lote
    FROM MIG.Movimento m
    INNER JOIN BANCO.Conta k ON k.CODIGO_ACCESS = m.CONTA
    WHERE m.UNIDADE LIKE 'L:%' AND m.TIPO_CONTA = 'BCO' AND m.LADO = 'D'
    GROUP BY m.UNIDADE
    HAVING COUNT(DISTINCT k.ID_CONTA) = 1;

    -- lotes que têm pelo menos um título
    DROP TABLE IF EXISTS #ComTitulo;
    SELECT DISTINCT m.UNIDADE INTO #ComTitulo
    FROM MIG.Movimento m
    WHERE m.UNIDADE LIKE 'L:%' AND m.TIPO_CONTA = 'LOTE' AND m.LADO = 'D';

    UPDATE a
       SET a.TIPO_LINHA      = CASE WHEN a.DOCUMENTO = N'Sd Acum' THEN 'RESUMO'
                                    WHEN m.TIPO_CONTA IN ('CRED', 'DEB') THEN 'CONTRAPARTIDA'
                                    WHEN m.UNIDADE LIKE 'L:%' AND m.TIPO_CONTA IN ('BCO', 'NA') AND m.LADO = 'D' AND t.UNIDADE IS NOT NULL THEN 'PAGTO_LOTE'
                                    WHEN m.PLANO1 = 1 THEN 'TRANSFERENCIA'
                                    ELSE 'TITULO' END,
           a.ID_CENTRO_CUSTO = COALESCE(dp.ID_CENTRO_CUSTO, dc.ID_CENTRO_CUSTO),
           a.ID_EMPRESA      = COALESCE(cc.ID_EMPRESA, dc.ID_EMPRESA),
           a.ID_PESSOA       = p.ID_PESSOA,
           a.ID_PLANO_CONTA  = dp.ID_PLANO_CONTA,
           a.ID_CONTA        = CASE WHEN m.TIPO_CONTA = 'BCO' THEN k.ID_CONTA WHEN m.TIPO_CONTA = 'LOTE' THEN l.ID_CONTA END,
           a.INTEGRACAO      = CASE WHEN m.SOMENTE_INTEGRACAO = 1 THEN 'SO_CONTABIL' WHEN m.INTEGRACAO = 1 THEN 'COMPLETA' ELSE 'NENHUMA' END
    FROM FIN.Arquivo_Morto a
    INNER JOIN MIG.Movimento m     ON m.ORIGEM = a.ORIGEM_ACCESS AND m.NUM = a.CODIGO_ACCESS
    LEFT  JOIN MIG.DePara_Centro dc ON dc.CODIGO_VINCULADA = m.EMP_VINCULADA
    LEFT  JOIN MIG.DePara_Plano dp  ON dp.PLANO3_ACCESS = m.PLANO3
    LEFT  JOIN CAD.Centro_Custo cc  ON cc.ID_CENTRO_CUSTO = dp.ID_CENTRO_CUSTO
    LEFT  JOIN CAD.Pessoa p         ON p.CODIGO_ACCESS = m.PARCEIRO AND m.PARCEIRO > 1
    LEFT  JOIN BANCO.Conta k        ON k.CODIGO_ACCESS = m.CONTA
    LEFT  JOIN #Lote l              ON l.UNIDADE = m.UNIDADE
    LEFT  JOIN #ComTitulo t         ON t.UNIDADE = m.UNIDADE
    WHERE a.TIPO_LINHA = '';

    DROP TABLE IF EXISTS #Lote;
    DROP TABLE IF EXISTS #ComTitulo;
END;
GO

UPDATE a
   SET a.TIPO_LINHA = CASE WHEN a.DOCUMENTO = N'Sd Acum' THEN 'RESUMO' ELSE 'TITULO' END
FROM FIN.Arquivo_Morto a
WHERE a.TIPO_LINHA = '';
GO
