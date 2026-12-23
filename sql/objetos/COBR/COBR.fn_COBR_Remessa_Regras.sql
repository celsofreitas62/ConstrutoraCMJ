/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Remessa_Regras]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 23/12/2026
  Descrição   : Regra única do que se pode fazer com uma remessa já gerada (B3c), usada pela lista, pelo
                "Já enviei" e pelo desfazer. Uma linha por remessa:
                MOTIVO_MARCAR   vazio = pode marcar como enviada; senão, por que não. Exige que o
                                arquivo tenha sido baixado e que as anteriores já tenham ido (o
                                Sicredi quer a sequência em ordem).
                MOTIVO_DESFAZER vazio = pode desfazer: só a última, antes do "Já enviei" e sem
                                resposta do banco.
                LEMBRETE        gerada e ainda não enviada, com o limite do dia (parâmetro
                                COBR_REMESSA_HORA_LIMITE; valor estranho vale 19:30) e o próximo
                                dia em que o banco processa (calendário BANCO).
                ATRASADA        1 = passou do limite do dia em que devia ter ido (gerada depois do limite: o dia
                                útil seguinte).
                @Agora: data e hora da conferência.
  Changelog:
    v1.0 (23/12/2026) - Criação (B3c).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Remessa_Regras]
(
    @Agora  DATETIME2(0)
)
RETURNS TABLE
AS
RETURN
(
    SELECT r.ID_REMESSA,
           CAST(CASE WHEN r.SITUACAO = 'DESFEITA' THEN N'Esta remessa foi desfeita: o arquivo não vale mais.'
                     WHEN r.SITUACAO = 'ENVIADA'  THEN e.TEXTO
                     WHEN a.NUMERO IS NOT NULL    THEN N'Marque antes a remessa nº ' + CONVERT(NVARCHAR(10), a.NUMERO) + N': o Sicredi exige os arquivos em ordem.'
                     WHEN d.QTD = 0               THEN N'O arquivo ainda não foi baixado: baixe, envie pelo Sicredi Internet e depois marque.'
                     ELSE N'' END AS NVARCHAR(400)) AS MOTIVO_MARCAR,
           CAST(CASE WHEN r.SITUACAO = 'DESFEITA' THEN N'Esta remessa já foi desfeita.'
                     WHEN r.SITUACAO = 'ENVIADA'  THEN e.TEXTO + N' Não dá mais para desfazer: cancele os boletos, e a baixa vai na próxima remessa.'
                     WHEN p.NUMERO IS NOT NULL    THEN N'Só a última remessa pode ser desfeita: desfaça antes a nº ' + CONVERT(NVARCHAR(10), p.NUMERO) + N'.'
                     WHEN ISNULL(n.ULTIMO_NUMERO, 0) <> r.NUMERO THEN N'A numeração das remessas foi ajustada depois desta: não dá para desfazer.'
                     WHEN b.RESPONDIDOS > 0       THEN N'O banco já respondeu boletos desta remessa: ela foi enviada. Marque como enviada.'
                     ELSE N'' END AS NVARCHAR(400)) AS MOTIVO_DESFAZER,
           CAST(CASE WHEN r.SITUACAO <> 'GERADA' THEN N''
                     ELSE CASE WHEN r.DT_ARQUIVO < h.HOJE THEN N'Gerada em ' + CONVERT(NVARCHAR(10), r.DT_ARQUIVO, 103) + N' e ainda não marcada como enviada. ' ELSE N'Ainda não marcada como enviada. ' END
                        + CASE WHEN r.HOMOLOGACAO = 1 THEN N'É arquivo de homologação: não vale como cobrança.'
                               WHEN u.PROCESSA = h.HOJE THEN N'Envie pelo Sicredi Internet até as ' + l.TEXTO + N' para o banco processar hoje.'
                               ELSE N'Enviada agora, o banco só processa em ' + CONVERT(NVARCHAR(10), u.PROCESSA, 103) + N'.' END
                        + CASE WHEN r.HOMOLOGACAO = 0 AND b.VENCIDOS > 0 THEN N' Boletos novos que já venceram: ' + CONVERT(NVARCHAR(10), b.VENCIDOS) + N'. Se o arquivo não foi ao banco, desfaça a remessa.' ELSE N'' END
                     END AS NVARCHAR(400)) AS LEMBRETE,
           CAST(CASE WHEN r.SITUACAO = 'GERADA' AND r.HOMOLOGACAO = 0
                      AND @Agora > DATEADD(MINUTE, DATEDIFF(MINUTE, CAST('00:00' AS TIME(0)), l.HORA), CAST(SIS.fn_SIS_Dia_Util_Ajustar(CASE WHEN CAST(r.DT_CRIACAO AS TIME(0)) > l.HORA THEN DATEADD(DAY, 1, r.DT_ARQUIVO) ELSE r.DT_ARQUIVO END, 'BANCO', 'PROXIMO') AS DATETIME2(0))) THEN 1 ELSE 0 END AS BIT) AS ATRASADA,
           d.QTD AS QTD_DOWNLOADS, d.ULTIMO AS DT_ULTIMO_DOWNLOAD
    FROM COBR.Remessa r
    CROSS APPLY (SELECT CAST(@Agora AS DATE) AS HOJE) h
    CROSS APPLY (SELECT ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_REMESSA_HORA_LIMITE')), CAST('19:30' AS TIME(0))) AS HORA) l0
    CROSS APPLY (SELECT l0.HORA, REPLACE(CONVERT(NVARCHAR(5), l0.HORA, 108), N':', N'h') AS TEXTO) l
    CROSS APPLY (SELECT SIS.fn_SIS_Dia_Util_Ajustar(CASE WHEN CAST(@Agora AS TIME(0)) > l.HORA THEN DATEADD(DAY, 1, h.HOJE) ELSE h.HOJE END, 'BANCO', 'PROXIMO') AS PROCESSA) u
    CROSS APPLY (SELECT N'A remessa nº ' + CONVERT(NVARCHAR(10), r.NUMERO) + N' já foi marcada como enviada em ' + ISNULL(CONVERT(NVARCHAR(10), r.DT_ENVIO, 103) + N' às ' + CONVERT(NVARCHAR(5), r.DT_ENVIO, 108), N'')
                      + N' por ' + ISNULL(r.USUARIO_ENVIO, N'') + N'.' AS TEXTO) e
    LEFT JOIN COBR.Remessa_Numero n ON n.ID_CONVENIO = r.ID_CONVENIO AND n.HOMOLOGACAO = r.HOMOLOGACAO
    OUTER APPLY (SELECT MIN(x.NUMERO) AS NUMERO FROM COBR.Remessa x
                 WHERE x.ID_CONVENIO = r.ID_CONVENIO AND x.HOMOLOGACAO = r.HOMOLOGACAO AND x.SITUACAO = 'GERADA' AND x.NUMERO < r.NUMERO) a
    OUTER APPLY (SELECT MAX(x.NUMERO) AS NUMERO FROM COBR.Remessa x
                 WHERE x.ID_CONVENIO = r.ID_CONVENIO AND x.HOMOLOGACAO = r.HOMOLOGACAO AND x.SITUACAO <> 'DESFEITA' AND x.NUMERO > r.NUMERO) p
    CROSS APPLY (SELECT COUNT(*) AS QTD, MAX(w.DT_CRIACAO) AS ULTIMO FROM COBR.Remessa_Download w WHERE w.ID_REMESSA = r.ID_REMESSA) d
    CROSS APPLY (SELECT ISNULL(SUM(q.VENCIDO), 0) AS VENCIDOS,
                        ISNULL(SUM(CASE WHEN i.MOVIMENTO = '02' AND t.SITUACAO = 'BAIXADO' THEN 1
                                        WHEN i.MOVIMENTO = '01' AND t.SITUACAO IN ('REGISTRADO', 'RECUSADO', 'BAIXADO') THEN 1
                                        WHEN i.MOVIMENTO = '01' AND g.QTD > 0 THEN 1 ELSE 0 END), 0) AS RESPONDIDOS
                 FROM COBR.Remessa_Item i INNER JOIN COBR.Boleto t ON t.ID_BOLETO = i.ID_BOLETO
                 CROSS APPLY (SELECT COUNT(*) AS QTD FROM COBR.Boleto_Historico y WHERE y.ID_BOLETO = i.ID_BOLETO AND y.SITUACAO_DEPOIS = 'REGISTRADO') g
                 CROSS APPLY (SELECT CASE WHEN i.MOVIMENTO = '01' AND t.DT_VENCIMENTO < h.HOJE THEN 1 ELSE 0 END AS VENCIDO) q
                 WHERE i.ID_REMESSA = r.ID_REMESSA AND i.ATIVO = 1) b
);
GO
