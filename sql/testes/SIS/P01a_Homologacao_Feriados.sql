/*******************************************************************************
  Teste       : P01a - Feriados e dias úteis (SIS.Feriado, SIS.Calendario, Páscoa,
                dia útil, ajustar, somar, vencimento, trigger do calendário)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 05/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER.
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @AnoFim INT = YEAR(SYSDATETIME()) + SIS.fn_SIS_Parametro_Inteiro('CALENDARIO_ANOS_FRENTE');
DECLARE @Copia TABLE (DT DATE PRIMARY KEY, UB BIT, UE BIT);
DECLARE @q INT, @Erro NVARCHAR(400);

-- 0) Estrutura e carga
INSERT @r SELECT N'tabelas, funções, procedure e triggers', N'2|6|1|2',
       CAST((SELECT COUNT(*) FROM sys.tables t WHERE t.object_id IN (OBJECT_ID(N'SIS.Feriado'), OBJECT_ID(N'SIS.Calendario'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.objects o WHERE o.object_id IN (OBJECT_ID(N'SIS.fn_SIS_Pascoa'), OBJECT_ID(N'SIS.fn_SIS_Feriado_Datas'), OBJECT_ID(N'SIS.fn_SIS_Dia_Util'),
                                                                     OBJECT_ID(N'SIS.fn_SIS_Dia_Util_Ajustar'), OBJECT_ID(N'SIS.fn_SIS_Dia_Util_Somar'), OBJECT_ID(N'FIN.fn_FIN_Vencimento_Ajustar'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.procedures p WHERE p.object_id = OBJECT_ID(N'SIS.SIS_Calendario_Gerar')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM sys.triggers t WHERE t.parent_id = OBJECT_ID(N'SIS.Feriado')) AS NVARCHAR(5));
INSERT @r SELECT N'feriados de fábrica e municipais carregados', N'14|2',
       CAST((SELECT COUNT(*) FROM SIS.Feriado WHERE SISTEMA = 1 AND CODIGO <> '') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Feriado WHERE CODIGO LIKE 'POCOS[_]%') AS NVARCHAR(5));
INSERT @r SELECT N'parâmetros CALENDARIO_* e FIN_VENC_NAO_UTIL_*', N'3|2',
       CAST((SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE IN ('CALENDARIO_ANO_INICIAL', 'CALENDARIO_ANOS_FRENTE', 'CALENDARIO_SABADO_EMPRESA')) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE IN ('FIN_VENC_NAO_UTIL_PAGAR', 'FIN_VENC_NAO_UTIL_RECEBER') AND OPCOES = N'PROXIMO;ANTERIOR;MANTER') AS NVARCHAR(5));
INSERT @r SELECT N'calendário contínuo de 01/01/2000 até 31/12 do ano + 15', N'2000-01-01|' + CONVERT(NVARCHAR(10), DATEFROMPARTS(@AnoFim, 12, 31), 23) + N'|S',
       (SELECT CONVERT(NVARCHAR(10), MIN(DT), 23) + N'|' + CONVERT(NVARCHAR(10), MAX(DT), 23) + N'|'
             + CASE WHEN COUNT(*) = DATEDIFF(DAY, MIN(DT), MAX(DT)) + 1 THEN N'S' ELSE N'N' END FROM SIS.Calendario);
INSERT @r SELECT N'domingo = 1 no DIA_SEMANA (06/12/2026)', N'1', CAST((SELECT DIA_SEMANA FROM SIS.Calendario WHERE DT = '2026-12-06') AS NVARCHAR(2));

-- 1) Páscoa
INSERT @r SELECT N'Páscoa 2000, 2019, 2024, 2025', N'2000-04-23|2019-04-21|2024-03-31|2025-04-20',
       CONVERT(NVARCHAR(10), SIS.fn_SIS_Pascoa(2000), 23) + N'|' + CONVERT(NVARCHAR(10), SIS.fn_SIS_Pascoa(2019), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Pascoa(2024), 23) + N'|' + CONVERT(NVARCHAR(10), SIS.fn_SIS_Pascoa(2025), 23);
INSERT @r SELECT N'Páscoa 2026, 2027, 2038, 2090', N'2026-04-05|2027-03-28|2038-04-25|2090-04-16',
       CONVERT(NVARCHAR(10), SIS.fn_SIS_Pascoa(2026), 23) + N'|' + CONVERT(NVARCHAR(10), SIS.fn_SIS_Pascoa(2027), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Pascoa(2038), 23) + N'|' + CONVERT(NVARCHAR(10), SIS.fn_SIS_Pascoa(2090), 23);

-- 2) Móveis 2026 (calendário BANCO)
INSERT @r SELECT N'Carnaval seg/ter, Cinzas útil, Paixão, Corpus Christi 2026', N'0|0|1|0|0',
       CAST(SIS.fn_SIS_Dia_Util('2026-02-16', 'BANCO') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2026-02-17', 'BANCO') AS NVARCHAR(1)) + N'|'
     + CAST(SIS.fn_SIS_Dia_Util('2026-02-18', 'BANCO') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2026-04-03', 'BANCO') AS NVARCHAR(1)) + N'|'
     + CAST(SIS.fn_SIS_Dia_Util('2026-06-04', 'BANCO') AS NVARCHAR(1));

-- 3) Fixos e municipais
INSERT @r SELECT N'Natal, Finados, 06/11 e 13/05 de 2026 não úteis', N'0|0|0|0',
       CAST(SIS.fn_SIS_Dia_Util('2026-12-25', 'BANCO') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2026-11-02', 'BANCO') AS NVARCHAR(1)) + N'|'
     + CAST(SIS.fn_SIS_Dia_Util('2026-11-06', 'BANCO') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2026-05-13', 'EMPRESA') AS NVARCHAR(1));
INSERT @r SELECT N'20/11: útil em 2023, feriado em 2024', N'1|0',
       CAST(SIS.fn_SIS_Dia_Util('2023-11-20', 'BANCO') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2024-11-20', 'BANCO') AS NVARCHAR(1));
INSERT @r SELECT N'31/12/2026: banco fecha, empresa trabalha', N'0|1',
       CAST(SIS.fn_SIS_Dia_Util('2026-12-31', 'BANCO') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2026-12-31', 'EMPRESA') AS NVARCHAR(1));
INSERT @r SELECT N'nome do feriado no calendário (25/12/2026)', N'Natal', (SELECT FERIADO FROM SIS.Calendario WHERE DT = '2026-12-25');
INSERT @r SELECT N'sábado 05/12/2026 (banco e empresa), quinta 03/12 útil', N'0|0|1',
       CAST(SIS.fn_SIS_Dia_Util('2026-12-05', 'BANCO') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2026-12-05', 'EMPRESA') AS NVARCHAR(1)) + N'|'
     + CAST(SIS.fn_SIS_Dia_Util('2026-12-03', 'BANCO') AS NVARCHAR(1));
INSERT @r SELECT N'data nula não é útil', N'0', CAST(SIS.fn_SIS_Dia_Util(NULL, 'BANCO') AS NVARCHAR(1));

-- 4) Ajustar
INSERT @r SELECT N'ajustar 25/12/2026: próximo, anterior, manter', N'2026-12-28|2026-12-24|2026-12-25',
       CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Ajustar('2026-12-25', 'BANCO', 'PROXIMO'), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Ajustar('2026-12-25', 'BANCO', 'ANTERIOR'), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Ajustar('2026-12-25', 'BANCO', 'MANTER'), 23);
INSERT @r SELECT N'ajustar dia útil não muda; 31/12 banco vai a 04/01/2027', N'2026-12-23|2027-01-04|2026-12-31',
       CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Ajustar('2026-12-23', 'BANCO', 'PROXIMO'), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Ajustar('2026-12-31', 'BANCO', 'PROXIMO'), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Ajustar('2026-12-31', 'EMPRESA', 'PROXIMO'), 23);

-- 5) Somar
INSERT @r SELECT N'somar +1, -1, +3 e 0 dias úteis', N'2026-12-28|2026-12-24|2026-12-29|2026-12-23',
       CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Somar('2026-12-24', 1, 'BANCO'), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Somar('2026-12-28', -1, 'BANCO'), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Somar('2026-12-23', 3, 'BANCO'), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Somar('2026-12-23', 0, 'BANCO'), 23);
INSERT @r SELECT N'somar 20 dias úteis = contagem pelo calendário', N'S',
       CASE WHEN SIS.fn_SIS_Dia_Util_Somar('2026-11-30', 20, 'BANCO')
               = (SELECT DT FROM (SELECT DT, ROW_NUMBER() OVER (ORDER BY DT) AS RN FROM SIS.Calendario WHERE DT > '2026-11-30' AND UTIL_BANCO = 1) x WHERE RN = 20)
            THEN N'S' ELSE N'N' END;

-- 6) Fora da faixa do calendário (calculado na hora)
INSERT @r SELECT N'2090: Natal e Carnaval não úteis; 26/12 útil', N'0|0|1',
       CAST(SIS.fn_SIS_Dia_Util('2090-12-25', 'BANCO') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2090-02-27', 'BANCO') AS NVARCHAR(1)) + N'|'
     + CAST(SIS.fn_SIS_Dia_Util('2090-12-26', 'BANCO') AS NVARCHAR(1));
INSERT @r SELECT N'2090: ajustar e somar fora da faixa', N'2090-12-26|2090-12-22',
       CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Ajustar('2090-12-25', 'BANCO', 'PROXIMO'), 23) + N'|'
     + CONVERT(NVARCHAR(10), SIS.fn_SIS_Dia_Util_Somar('2090-12-26', -1, 'BANCO'), 23);

-- 7) Vencimento (parâmetros FIN_VENC_NAO_UTIL_*)
INSERT @r SELECT N'vencimento domingo 15/11/2026, pagar e receber', N'2026-11-16|2026-11-16',
       CONVERT(NVARCHAR(10), FIN.fn_FIN_Vencimento_Ajustar('2026-11-15', 'P'), 23) + N'|' + CONVERT(NVARCHAR(10), FIN.fn_FIN_Vencimento_Ajustar('2026-11-15', 'R'), 23);

BEGIN TRAN;
-- 8) Cálculo na hora = calendário gravado (2026 inteiro, os dois calendários)
INSERT @Copia SELECT DT, UTIL_BANCO, UTIL_EMPRESA FROM SIS.Calendario WHERE ANO = 2026;
DELETE SIS.Calendario WHERE ANO = 2026;
INSERT @r SELECT N'cálculo na hora igual ao calendário (365 dias de 2026)', N'365|0',
       CAST((SELECT COUNT(*) FROM @Copia) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM @Copia c WHERE SIS.fn_SIS_Dia_Util(c.DT, 'BANCO') <> c.UB OR SIS.fn_SIS_Dia_Util(c.DT, 'EMPRESA') <> c.UE) AS NVARCHAR(5));
EXEC SIS.SIS_Calendario_Gerar @QtdAlterados = @q OUTPUT;
INSERT @r SELECT N'gerar de novo repõe só o que faltava', N'365', CAST(@q AS NVARCHAR(5));
EXEC SIS.SIS_Calendario_Gerar @QtdAlterados = @q OUTPUT;
INSERT @r SELECT N'gerar sem mudança não grava nada', N'0', CAST(@q AS NVARCHAR(5));

-- 9) Parâmetros mudados
UPDATE SIS.Parametro SET VALOR = N'ANTERIOR' WHERE CHAVE = 'FIN_VENC_NAO_UTIL_PAGAR';
INSERT @r SELECT N'pagar com ANTERIOR; receber continua PROXIMO', N'2026-11-13|2026-11-16',
       CONVERT(NVARCHAR(10), FIN.fn_FIN_Vencimento_Ajustar('2026-11-15', 'P'), 23) + N'|' + CONVERT(NVARCHAR(10), FIN.fn_FIN_Vencimento_Ajustar('2026-11-15', 'R'), 23);
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'CALENDARIO_SABADO_EMPRESA';
EXEC SIS.SIS_Calendario_Gerar;
INSERT @r SELECT N'sábado útil na empresa, nunca no banco', N'1|0',
       CAST(SIS.fn_SIS_Dia_Util('2026-12-05', 'EMPRESA') AS NVARCHAR(1)) + N'|' + CAST(SIS.fn_SIS_Dia_Util('2026-12-05', 'BANCO') AS NVARCHAR(1));

-- 10) Trigger: feriado novo refaz o calendário na hora
INSERT INTO SIS.Feriado (DESCRICAO, TIPO, DT_FERIADO, ABRANGENCIA, BANCO_FECHA, EMPRESA_FECHA)
VALUES (N'teste P01 recesso', 'DATA', '2026-12-23', 'EMPRESA', 0, 1);
INSERT @r SELECT N'recesso da empresa: empresa fecha, banco abre', N'1|0|1',
       (SELECT CAST(CAST(UTIL_BANCO AS INT) AS NVARCHAR(1)) + N'|' + CAST(CAST(UTIL_EMPRESA AS INT) AS NVARCHAR(1)) FROM SIS.Calendario WHERE DT = '2026-12-23') + N'|'
     + CASE WHEN EXISTS (SELECT 1 FROM SIS.Calendario WHERE DT = '2026-12-23' AND FERIADO LIKE N'%teste P01%') THEN N'1' ELSE N'0' END;
UPDATE SIS.Feriado SET ATIVO = 0 WHERE DESCRICAO = N'teste P01 recesso';
INSERT @r SELECT N'feriado desativado volta a ser útil', N'1', (SELECT CAST(CAST(UTIL_EMPRESA AS INT) AS NVARCHAR(1)) FROM SIS.Calendario WHERE DT = '2026-12-23');
UPDATE SIS.Feriado SET ATIVO = 0 WHERE CODIGO = 'NATAL';
INSERT @r SELECT N'Natal de fábrica desativado: 25/12 útil', N'1', CAST(SIS.fn_SIS_Dia_Util('2026-12-25', 'BANCO') AS NVARCHAR(1));
INSERT @r SELECT N'auditoria registrou o feriado', N'S',
       CASE WHEN EXISTS (SELECT 1 FROM SIS.Auditoria a WHERE a.TABELA LIKE N'%Feriado%' AND a.DT_OPERACAO >= DATEADD(MINUTE, -5, SYSDATETIME())) THEN N'S' ELSE N'N' END;

-- 11) Regras da tabela
SET @Erro = N'';
BEGIN TRY
    INSERT INTO SIS.Feriado (DESCRICAO, TIPO, DIA, MES) VALUES (N'teste P01 29/02', 'FIXO', 29, 2);
END TRY
BEGIN CATCH
    SET @Erro = N'recusado';
END CATCH;
INSERT @r SELECT N'fixo em 29/02 é recusado', N'recusado', @Erro;
SET @Erro = N'';
BEGIN TRY
    INSERT INTO SIS.Feriado (DESCRICAO, TIPO, DIA, MES, DT_FERIADO) VALUES (N'teste P01 misto', 'FIXO', 1, 3, '2026-03-01');
END TRY
BEGIN CATCH
    SET @Erro = N'recusado';
END CATCH;
INSERT @r SELECT N'fixo com data única junto é recusado', N'recusado', @Erro;
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0|1|N|2026|0',
       CAST((SELECT COUNT(*) FROM SIS.Feriado WHERE DESCRICAO LIKE N'teste P01%') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Feriado WHERE CODIGO = 'NATAL' AND ATIVO = 1) AS NVARCHAR(5)) + N'|'
     + (SELECT CAST(VALOR AS NVARCHAR(5)) FROM SIS.Parametro WHERE CHAVE = 'CALENDARIO_SABADO_EMPRESA') + N'|'
     + CAST((SELECT MIN(ANO) FROM SIS.Calendario WHERE ANO = 2026) AS NVARCHAR(5)) + N'|'
     + CAST(SIS.fn_SIS_Dia_Util('2026-12-25', 'BANCO') AS NVARCHAR(1));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
