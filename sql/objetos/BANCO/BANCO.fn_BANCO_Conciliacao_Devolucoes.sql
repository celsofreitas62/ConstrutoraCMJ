/*******************************************************************************
  Objeto      : [BANCO].[fn_BANCO_Conciliacao_Devolucoes]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 30/11/2026
  Descrição   : Devolução do banco em par (etapa 04i2b, sugestão aprovada em
                30/11/2026): duas linhas PENDENTES da mesma conta com o mesmo
                valor e sinais trocados (uma saída e a volta dela, ex.: débito
                devolvido, PIX estornado pelo banco), a volta no mesmo dia ou
                até @Tolerancia dias depois. A tela sugere ignorar as duas
                juntas, com um motivo só (BANCO_Conciliacao_Situacao_Gravar,
                ação IGNORAR com as duas linhas).
                Só entra o par único dos dois lados e só linhas que não têm
                movimento candidato no sistema (se têm, a pessoa decide
                conciliando).
                Function em linha (entra no plano de quem chama).
  Changelog:
    v1.0 (30/11/2026) - Criação (etapa 04i2b).

  Homologação (LOCAL): ver sql/testes/BANCO/04i2_Homologacao_Conciliacao.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [BANCO].[fn_BANCO_Conciliacao_Devolucoes] (@IdConta INT, @Tolerancia INT)
RETURNS TABLE
AS
RETURN
    WITH Livre AS
    (
        SELECT l.ID_EXTRATO_LINHA, l.DT_LANCAMENTO, l.VALOR
        FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        WHERE l.ID_CONTA = @IdConta
          AND l.SITUACAO = 'PENDENTE'
          AND NOT EXISTS (SELECT 1 FROM BANCO.fn_BANCO_Conciliacao_Candidatos(@IdConta, @Tolerancia) c WHERE c.ID_EXTRATO_LINHA = l.ID_EXTRATO_LINHA)
    ),
    Par AS
    (
        SELECT s.ID_EXTRATO_LINHA AS ID_SAIDA, v.ID_EXTRATO_LINHA AS ID_VOLTA, v.VALOR,
               DIAS = DATEDIFF(DAY, s.DT_LANCAMENTO, v.DT_LANCAMENTO)
        FROM Livre s
        INNER JOIN Livre v
                ON v.VALOR = -s.VALOR
               AND v.VALOR > 0
               AND v.DT_LANCAMENTO BETWEEN s.DT_LANCAMENTO AND DATEADD(DAY, ISNULL(@Tolerancia, 0), s.DT_LANCAMENTO)
    )
    SELECT p.ID_SAIDA AS ID_EXTRATO_LINHA_SAIDA, p.ID_VOLTA AS ID_EXTRATO_LINHA_VOLTA, p.VALOR, p.DIAS
    FROM Par p
    WHERE NOT EXISTS (SELECT 1 FROM Par x WHERE x.ID_SAIDA = p.ID_SAIDA AND x.ID_VOLTA <> p.ID_VOLTA)
      AND NOT EXISTS (SELECT 1 FROM Par y WHERE y.ID_VOLTA = p.ID_VOLTA AND y.ID_SAIDA <> p.ID_SAIDA);
GO
