/*******************************************************************************
  Objeto      : [FIN].[tg_FIN_Baixa_Ocorrencia]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 05/12/2026
  Descrição   : "Atualiza valor" das ocorrências mensais (P02b2; pedido do Celso
                e decisões de 05/12/2026). Quando o lançamento gerado por uma
                ocorrência com ATUALIZA_VALOR = 1 recebe uma baixa ("confirmado")
                e é o mês MAIS RECENTE dela com baixa:
                  1) o valor da ocorrência passa a ser o VALOR DO DOCUMENTO desse
                     lançamento (VALOR_TOTAL, sem juros, multa ou desconto);
                  2) os meses SEGUINTES já gerados dessa ocorrência, ainda em
                     aberto (sem baixa viva, uma parcela, mês não fechado) e que
                     ninguém alterou à mão (ALTERADO_MANUAL = 0), recebem o
                     valor novo (lançamento, parcela e VALOR_GERADO).
                Vale para qualquer caminho de baixa (tela, conciliação, retorno
                do banco). Estorno não mexe em nada. Só age em lançamento
                RECORRENTE (a migração e os manuais não são afetados).
                Automação de integridade: erro registra e relança (regra 18).

  Changelog:
    v1.0 (05/12/2026) - Criação (P02b2).
    v1.1 (22/12/2026) - B1c (P16): mês seguinte com boleto ativo não muda de valor.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER TRIGGER [FIN].[tg_FIN_Baixa_Ocorrencia]
ON [FIN].[Baixa]
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NULL AND i.VALOR_PRINCIPAL > 0) RETURN;

    DECLARE @Usuario NVARCHAR(100) = ISNULL(CONVERT(NVARCHAR(100), SESSION_CONTEXT(N'USUARIO')), SUSER_SNAME());

    BEGIN TRY
        DROP TABLE IF EXISTS #Conf;

        -- Confirmações: o mês mais recente de cada ocorrência que recebeu baixa agora
        SELECT x.ID_OCORRENCIA, x.COMPETENCIA, x.VALOR
        INTO #Conf
        FROM (SELECT g.ID_OCORRENCIA, g.COMPETENCIA, l.VALOR_TOTAL AS VALOR,
                     ROW_NUMBER() OVER (PARTITION BY g.ID_OCORRENCIA ORDER BY g.COMPETENCIA DESC) AS RN
              FROM (SELECT DISTINCT i.ID_PARCELA FROM inserted i WHERE i.ID_BAIXA_ESTORNADA IS NULL AND i.VALOR_PRINCIPAL > 0) b
              INNER JOIN FIN.Parcela p            ON p.ID_PARCELA = b.ID_PARCELA
              INNER JOIN FIN.Lancamento l         ON l.ID_LANCAMENTO = p.ID_LANCAMENTO AND l.ORIGEM = 'RECORRENTE' AND l.SITUACAO = 'ATIVO'
              INNER JOIN FIN.Ocorrencia_Geracao g ON g.ID_LANCAMENTO = l.ID_LANCAMENTO AND g.SITUACAO = 'ATIVA'
              INNER JOIN FIN.Ocorrencia o         ON o.ID_OCORRENCIA = g.ID_OCORRENCIA AND o.ATUALIZA_VALOR = 1 AND o.SITUACAO <> 'ENCERRADA'
              WHERE NOT EXISTS (SELECT 1
                                FROM FIN.Ocorrencia_Geracao g2
                                INNER JOIN FIN.Parcela p2 ON p2.ID_LANCAMENTO = g2.ID_LANCAMENTO
                                WHERE g2.ID_OCORRENCIA = g.ID_OCORRENCIA AND g2.SITUACAO = 'ATIVA'
                                  AND g2.COMPETENCIA > g.COMPETENCIA AND p2.VALOR_BAIXADO > 0)) x
        WHERE x.RN = 1;

        IF NOT EXISTS (SELECT 1 FROM #Conf) BEGIN DROP TABLE IF EXISTS #Conf; RETURN; END;

        -- 1) Valor da ocorrência (só o que muda)
        UPDATE o
           SET o.VALOR = c.VALOR, o.DT_ALTERACAO = SYSDATETIME(), o.USUARIO_ALTERACAO = @Usuario
        FROM FIN.Ocorrencia o
        INNER JOIN #Conf c ON c.ID_OCORRENCIA = o.ID_OCORRENCIA
        WHERE o.VALOR <> c.VALOR AND c.VALOR > 0;

        -- 2) Meses seguintes ainda em aberto e não alterados à mão
        DROP TABLE IF EXISTS #Atual;
        SELECT g.ID_OCORRENCIA_GERACAO, g.ID_LANCAMENTO, c.VALOR
        INTO #Atual
        FROM #Conf c
        INNER JOIN FIN.Ocorrencia_Geracao g ON g.ID_OCORRENCIA = c.ID_OCORRENCIA AND g.SITUACAO = 'ATIVA'
                                           AND g.COMPETENCIA > c.COMPETENCIA AND g.ALTERADO_MANUAL = 0
        INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = g.ID_LANCAMENTO AND l.SITUACAO = 'ATIVO'
        WHERE c.VALOR > 0
          AND l.VALOR_TOTAL <> c.VALOR
          AND (SELECT COUNT(*) FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SITUACAO <> 'CANCELADA') = 1
          AND NOT EXISTS (SELECT 1 FROM FIN.Parcela p CROSS APPLY FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) bv WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO)
          AND NOT EXISTS (SELECT 1 FROM COBR.fn_COBR_Lancamento_Boletos(l.ID_LANCAMENTO))   -- P16: mês com boleto ativo fica como está
          AND NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado m WHERE m.ID_EMPRESA = l.ID_EMPRESA AND m.MES = l.DT_COMPETENCIA AND m.FECHADO = 1);

        IF EXISTS (SELECT 1 FROM #Atual)
        BEGIN
            UPDATE l SET l.VALOR_TOTAL = a.VALOR, l.DT_ALTERACAO = SYSDATETIME(), l.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Lancamento l INNER JOIN #Atual a ON a.ID_LANCAMENTO = l.ID_LANCAMENTO
            WHERE l.VALOR_TOTAL <> a.VALOR;

            UPDATE p SET p.VALOR = a.VALOR, p.DT_ALTERACAO = SYSDATETIME(), p.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Parcela p INNER JOIN #Atual a ON a.ID_LANCAMENTO = p.ID_LANCAMENTO
            WHERE p.SITUACAO <> 'CANCELADA' AND p.VALOR <> a.VALOR;

            UPDATE g SET g.VALOR_GERADO = a.VALOR, g.DT_ALTERACAO = SYSDATETIME(), g.USUARIO_ALTERACAO = @Usuario
            FROM FIN.Ocorrencia_Geracao g INNER JOIN #Atual a ON a.ID_OCORRENCIA_GERACAO = g.ID_OCORRENCIA_GERACAO
            WHERE g.VALOR_GERADO <> a.VALOR;
        END;

        DROP TABLE IF EXISTS #Atual;
        DROP TABLE IF EXISTS #Conf;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() = 1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (N'[FIN].[tg_FIN_Baixa_Ocorrencia]', N'Atualiza valor', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
