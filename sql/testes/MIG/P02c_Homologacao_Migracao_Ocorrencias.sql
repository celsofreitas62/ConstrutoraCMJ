/*******************************************************************************
  Teste       : P02c - migração das ocorrências mensais do Access (conferência da carga
                e de rodar de novo sem duplicar)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 05/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL depois de
                sql/local/P02c_Migracao_Ocorrencias_LOCAL.sql com @Executar = 1.
                v1.1 (06/12/2026, P02c2): respostas da Renata aplicadas (3 encerradas,
                4 mudadas para o centro 68 com a conta do centro, 25 com valor
                estimado); coluna VALOR_ESTIMADO na lista da migração.
  Observação  : a parte que roda a migração de novo é desfeita com ROLLBACK.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(150), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @Ate DATE = (SELECT TOP 1 DATEFROMPARTS(TRY_CONVERT(INT, UltimoAnoGerado), TRY_CONVERT(INT, UltimoMesGerado), 1) FROM MIG.Access_Ocorrencias_AnoMes
                     WHERE TRY_CONVERT(INT, UltimoAnoGerado) BETWEEN 2000 AND 2100 ORDER BY TRY_CONVERT(INT, UltimoAnoGerado) DESC, TRY_CONVERT(INT, UltimoMesGerado) DESC);
DECLARE @Adm INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY 1);
DECLARE @Ok BIT, @Msg NVARCHAR(400), @Antes INT;

INSERT @r SELECT N'todas as ocorrências do Access no sistema (uma por número)', N'S|S',
       CASE WHEN (SELECT COUNT(*) FROM FIN.Ocorrencia WHERE CODIGO_ACCESS IS NOT NULL) = (SELECT COUNT(*) FROM MIG.Access_Ocorrencias) THEN N'S' ELSE N'N' END + N'|'
     + CASE WHEN NOT EXISTS (SELECT CODIGO_ACCESS FROM FIN.Ocorrencia WHERE CODIGO_ACCESS IS NOT NULL GROUP BY CODIGO_ACCESS HAVING COUNT(*) > 1) THEN N'S' ELSE N'N' END;
INSERT @r SELECT N'mês já gerado pelo Access gravado em todas', N'0',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE CODIGO_ACCESS IS NOT NULL AND COMPETENCIA_INICIO <= @Ate AND ISNULL(COMPETENCIA_ACCESS_ATE, '19000101') <> @Ate) AS NVARCHAR(5));
INSERT @r SELECT N'valores batem com o Access (débito a pagar, crédito a receber)', N'0',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia o JOIN MIG.Access_Ocorrencias a ON TRY_CONVERT(INT, a.NumMovimento) = o.CODIGO_ACCESS
             WHERE o.VALOR <> CASE o.TIPO WHEN 'P' THEN TRY_CONVERT(DECIMAL(18,2), a.ValorDebito) ELSE TRY_CONVERT(DECIMAL(18,2), a.ValorCredito) END) AS NVARCHAR(5));
INSERT @r SELECT N'respostas da CMJ: 3 encerradas pela conferência (Daniel e uma retenção)', N'3|3',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE SITUACAO = 'ENCERRADA' AND MOTIVO_SITUACAO LIKE N'Conferência da CMJ%') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE SITUACAO = 'ENCERRADA' AND CODIGO_ACCESS IN (1076, 1077, 1024)) AS NVARCHAR(5));
INSERT @r SELECT N'respostas da CMJ: 4 mudadas para o centro 68, ativas, com conta e empresa do centro', N'4',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia o JOIN CAD.Centro_Custo c ON c.ID_CENTRO_CUSTO = o.ID_CENTRO_CUSTO
             JOIN BANCO.Conta k ON k.ID_CONTA = o.ID_CONTA_PREVISTA
             WHERE o.CODIGO_ACCESS IN (1040, 1041, 970, 971) AND c.CODIGO = '68' AND o.SITUACAO = 'ATIVA'
               AND o.ID_EMPRESA = c.ID_EMPRESA AND k.ID_EMPRESA = c.ID_EMPRESA) AS NVARCHAR(5));
INSERT @r SELECT N'respostas da CMJ: 25 com valor estimado; ativas no total', N'25|132',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE CODIGO_ACCESS IS NOT NULL AND VALOR_ESTIMADO = 1) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE CODIGO_ACCESS IS NOT NULL AND SITUACAO = 'ATIVA') AS NVARCHAR(5));
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Adm, @CompetenciaDe = @Ate, @SomenteConferir = 1, @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
INSERT @r SELECT N'o mês já gerado pelo Access não gera de novo', N'1|S', CAST(@Ok AS NVARCHAR(1)) + N'|' + CASE WHEN @Msg LIKE N'Nada a gerar%' THEN N'S' ELSE N'N' END;

BEGIN TRAN;
SET @Antes = (SELECT COUNT(*) FROM FIN.Ocorrencia);
CREATE TABLE #x (NUM_ACCESS INT, ID_OCORRENCIA INT, STATUS VARCHAR(10), MOTIVO NVARCHAR(400), AVISO NVARCHAR(400), TIPO CHAR(1), DESCRICAO NVARCHAR(80),
                 PARCEIRO NVARCHAR(200), VALOR DECIMAL(18,2), DIA TINYINT, CENTRO_CUSTO NVARCHAR(300), PLANO_CONTA NVARCHAR(300), CONTA_PREVISTA NVARCHAR(200),
                 DOCUMENTO NVARCHAR(40), COMPLEMENTO NVARCHAR(200), INICIO DATE, ACCESS_ATE DATE, ALTERADA_NO_SISTEMA BIT, VALOR_ESTIMADO BIT, QTD_INCLUIDAS INT, QTD_ATUALIZADAS INT);
INSERT #x EXEC MIG.MIG_Ocorrencias_Processar @Executar = 1;
INSERT @r SELECT N'rodar a migração de novo: nada novo, nada em dobro', N'0|0',
       CAST((SELECT MAX(QTD_INCLUIDAS) FROM #x) AS NVARCHAR(5)) + N'|' + CAST((SELECT COUNT(*) FROM FIN.Ocorrencia) - @Antes AS NVARCHAR(5));
DROP TABLE #x;
ROLLBACK;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
