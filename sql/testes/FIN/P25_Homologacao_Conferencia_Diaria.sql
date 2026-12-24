/*******************************************************************************
  Teste       : P25 - conferência diária dos lançamentos: o que cada regra acha e
                o que ela deixa passar de propósito, casos novos, resolvidos,
                ignorados e reabertos, e-mail só do que é novo, permissões.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL.
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(400));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD INT);
DECLARE @a TABLE (REGRA VARCHAR(20), ID_REGISTRO BIGINT);
DECLARE @Adm INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'celso'), @Ver INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'claude.sover');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME()), @Lanc BIGINT, @Parc BIGINT, @L1 BIGINT, @P1 BIGINT, @L2 BIGINT, @P2 BIGINT, @B1 BIGINT, @B2 BIGINT, @Conta INT, @Emp INT;
DECLARE @N INT, @Ab INT, @Caso BIGINT, @Ids NVARCHAR(MAX), @Antes INT, @Assunto NVARCHAR(400), @Corpo NVARCHAR(MAX), @LancAntes BIGINT, @Amanha DATE;
SET @Amanha = DATEADD(DAY, 1, @Hoje);

INSERT @r SELECT N'tela FIN-0017 com 6 ações', N'FIN-0017|6', (SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'FIN_CONFERENCIA') + N'|' + CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM WHERE i.CODIGO = 'FIN_CONFERENCIA') AS NVARCHAR(5));
INSERT @r SELECT N'parâmetros nº 220 a 229', N'10', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Parametro WHERE CHAVE LIKE 'FIN[_]CONF[_]%' AND NUMERO BETWEEN 220 AND 229;
INSERT @r SELECT N'13 regras, todas com parâmetro que existe', N'13|13', CONCAT(COUNT(*), N'|', COUNT(p.CHAVE)) FROM FIN.fn_FIN_Conferencia_Regras() f LEFT JOIN SIS.Parametro p ON p.CHAVE = f.PARAMETRO;
INSERT @r SELECT N'rotina às 07:10, com o grupo no parâmetro', N'DIARIA 07:10 FIN_CONF_AVISO_GRUPO', FREQUENCIA + N' ' + LEFT(CONVERT(NVARCHAR(8), HORARIO, 108), 5) + N' ' + AVISO_PARAMETRO FROM SIS.Rotina WHERE CODIGO = 'CONFERENCIA_DIARIA';
INSERT @r SELECT N'e-mail só para a administração (o Celso não está no grupo)', N'0', CAST(CHARINDEX(N'celsofreitas', SIS.fn_SIS_Emails_Do_Grupo('CONFERENCIA_DIARIA')) AS NVARCHAR(5));

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO = 'FIN_CONFERENCIA';
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE LIKE 'FIN[_]CONF[_]%';
DELETE FROM FIN.Conferencia_Caso;

-- modelo: conta a pagar em aberto, de uma parcela só, sem nada de errado
SELECT TOP 1 @Lanc = l.ID_LANCAMENTO, @Parc = p.ID_PARCELA, @Emp = l.ID_EMPRESA
FROM FIN.Lancamento l INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO
WHERE l.TIPO = 'P' AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND l.ID_PESSOA IS NOT NULL AND l.ID_CENTRO_CUSTO IS NOT NULL AND l.INTEGRACAO = 'COMPLETA' AND p.QTD_PARCELAS = 1 AND p.SITUACAO = 'ABERTA' AND p.VALOR > 10
  AND p.DT_VENCIMENTO >= l.DT_EMISSAO AND NOT EXISTS (SELECT 1 FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) f WHERE f.ID_REGISTRO IN (l.ID_LANCAMENTO, p.ID_PARCELA))
ORDER BY l.ID_LANCAMENTO DESC;
SELECT TOP 1 @Conta = ID_CONTA FROM BANCO.Conta WHERE ATIVO = 1 AND TIPO = 'CORRENTE' AND ID_EMPRESA = @Emp ORDER BY ID_CONTA;
SET @Conta = ISNULL(@Conta, (SELECT MIN(ID_CONTA) FROM BANCO.Conta WHERE ATIVO = 1 AND TIPO = 'CORRENTE'));
EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = N'teste', @QtdNovos = @N OUTPUT, @QtdAbertos = @Ab OUTPUT;
INSERT @r SELECT N'1ª rodada: tudo novo, igual aos achados', N'S|S', CONCAT(CASE WHEN @N = @Ab THEN N'S' ELSE N'N' END, N'|', CASE WHEN @Ab = (SELECT COUNT(*) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje)) THEN N'S' ELSE N'N' END);
EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = N'teste', @QtdNovos = @N OUTPUT, @QtdAbertos = @Ab OUTPUT;
INSERT @r SELECT N'2ª rodada sem mudança: nada novo', N'0', CAST(@N AS NVARCHAR(10));

-- cópia fiel do modelo
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DOCUMENTO, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL, INTEGRACAO)
SELECT TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DOCUMENTO, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL, INTEGRACAO FROM FIN.Lancamento WHERE ID_LANCAMENTO = @Lanc;
SET @L1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) SELECT @L1, 1, 1, DT_VENCIMENTO, VALOR FROM FIN.Parcela WHERE ID_PARCELA = @Parc;
SET @P1 = SCOPE_IDENTITY();
INSERT @r SELECT N'conta repetida: acha a cópia, e só ela', N'1|1', CONCAT(COUNT(*), N'|', SUM(CASE WHEN ID_REGISTRO = @P1 AND LINK LIKE '%tipo=P&id=' + CONVERT(VARCHAR(20), @L1) AND DESCRICAO LIKE N'%igual à do lançamento nº ' + CONVERT(NVARCHAR(20), @Lanc) + N'%' THEN 1 ELSE 0 END))
FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE REGRA = 'CONTA_REPETIDA' AND ID_REGISTRO IN (@Parc, @P1);
UPDATE FIN.Lancamento SET HISTORICO = N'Outra sala' WHERE ID_LANCAMENTO = @L1;
INSERT @r SELECT N'histórico diferente: não é repetida', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE REGRA = 'CONTA_REPETIDA' AND ID_REGISTRO = @P1;
UPDATE l SET l.HISTORICO = m.HISTORICO FROM FIN.Lancamento l INNER JOIN FIN.Lancamento m ON m.ID_LANCAMENTO = @Lanc WHERE l.ID_LANCAMENTO = @L1;
INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL) VALUES (N'FIN.Lancamento', @L1, 'DUPLIC_VALOR', 'AVISO');
INSERT @r SELECT N'aviso já confirmado ao gravar: não repete', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE REGRA = 'CONTA_REPETIDA' AND ID_REGISTRO = @P1;

-- datas e totais
UPDATE FIN.Parcela SET DT_VENCIMENTO = '2057-04-30' WHERE ID_PARCELA = @P1;
UPDATE FIN.Lancamento SET VALOR_TOTAL = VALOR_TOTAL + 1 WHERE ID_LANCAMENTO = @L1;
UPDATE FIN.Lancamento SET ID_EMPRESA = (SELECT MIN(e.ID_EMPRESA) FROM CAD.Empresa e WHERE e.ID_EMPRESA <> @Emp) WHERE ID_LANCAMENTO = @L1;
INSERT @r SELECT N'ano 2057, soma das parcelas e empresa da obra', N'EMPRESA_CENTRO,SOMA_PARCELAS,VENC_LONGE', STRING_AGG(CAST(REGRA AS NVARCHAR(30)), N',') WITHIN GROUP (ORDER BY REGRA) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE (REGRA = 'VENC_LONGE' AND ID_REGISTRO = @P1) OR (REGRA IN ('SOMA_PARCELAS', 'EMPRESA_CENTRO') AND ID_REGISTRO = @L1);
UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'FIN_CONF_VENC_ANOS';
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_CONF_TOTAIS';
INSERT @r SELECT N'regras desligadas: não acham', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE ID_REGISTRO IN (@L1, @P1) AND REGRA IN ('VENC_LONGE', 'SOMA_PARCELAS', 'EMPRESA_CENTRO');
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE IN ('FIN_CONF_VENC_ANOS', 'FIN_CONF_TOTAIS');
UPDATE l SET l.ID_EMPRESA = @Emp, l.VALOR_TOTAL = m.VALOR_TOTAL FROM FIN.Lancamento l INNER JOIN FIN.Lancamento m ON m.ID_LANCAMENTO = @Lanc WHERE l.ID_LANCAMENTO = @L1;
UPDATE FIN.Parcela SET DT_VENCIMENTO = (SELECT DATEADD(DAY, -1, DT_EMISSAO) FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L1) WHERE ID_PARCELA = @P1;
INSERT @r SELECT N'vencimento antes da emissão', N'VENC_EMISSAO', ISNULL(STRING_AGG(CAST(REGRA AS NVARCHAR(30)), N','), N'-') FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE ID_REGISTRO IN (@L1, @P1) AND REGRA NOT IN ('PAGTO_REPETIDO', 'SEM_MOVIMENTO', 'DATA_FUTURA', 'TRANSF_DOBRO', 'MOV_DIFERENTE');
UPDATE p SET p.DT_VENCIMENTO = m.DT_VENCIMENTO FROM FIN.Parcela p INNER JOIN FIN.Parcela m ON m.ID_PARCELA = @Parc WHERE p.ID_PARCELA = @P1;

-- baixas: repetida, sem movimento, futura
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL) VALUES (@P1, @Hoje, @Conta, 'PIX', 1.00);
SET @B1 = (SELECT MAX(ID_BAIXA) FROM FIN.Baixa WHERE ID_PARCELA = @P1);
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL) VALUES (@P1, @Hoje, @Conta, 'PIX', 1.00);
SET @B2 = (SELECT MAX(ID_BAIXA) FROM FIN.Baixa WHERE ID_PARCELA = @P1);
DELETE @a; INSERT @a SELECT REGRA, ID_REGISTRO FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE ID_REGISTRO IN (@B1, @B2) AND REGRA IN ('PAGTO_REPETIDO', 'SEM_MOVIMENTO', 'DATA_FUTURA');
INSERT @r SELECT N'baixa repetida: só a segunda; as duas sem movimento', N'1|2|0', CONCAT((SELECT COUNT(*) FROM @a WHERE REGRA = 'PAGTO_REPETIDO' AND ID_REGISTRO = @B2), N'|', (SELECT COUNT(*) FROM @a WHERE REGRA = 'SEM_MOVIMENTO'), N'|', (SELECT COUNT(*) FROM @a WHERE REGRA = 'DATA_FUTURA'));
UPDATE FIN.Lancamento SET INTEGRACAO = 'SO_CONTABIL' WHERE ID_LANCAMENTO = @L1;
INSERT @r SELECT N'só contábil não precisa de movimento', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE ID_REGISTRO IN (@B1, @B2) AND REGRA = 'SEM_MOVIMENTO';
UPDATE FIN.Baixa SET DT_PAGAMENTO = @Amanha WHERE ID_BAIXA = @B1;
INSERT @r SELECT N'data futura', N'DATA_FUTURA', ISNULL(STRING_AGG(CAST(REGRA AS NVARCHAR(30)), N','), N'-') FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE ID_REGISTRO = @B1 AND REGRA IN ('PAGTO_REPETIDO', 'SEM_MOVIMENTO', 'DATA_FUTURA');

-- o caso guardado: novo, resolvido, volta, ignorado, muda depois de ignorado
EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = N'teste', @QtdNovos = @N OUTPUT, @QtdAbertos = @Ab OUTPUT;
SELECT @Caso = ID_CONFERENCIA_CASO FROM FIN.Conferencia_Caso WHERE REGRA = 'DATA_FUTURA' AND ID_REGISTRO = @B1 AND SITUACAO = 'ABERTO';
INSERT @r SELECT N'caso novo guardado como aberto', N'S', CASE WHEN @Caso IS NOT NULL AND @N >= 1 THEN N'S' ELSE N'N' END;
UPDATE FIN.Baixa SET FORMA = 'CHEQUE', COMPENSADO = 0 WHERE ID_BAIXA = @B1;
EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = N'teste';
INSERT @r SELECT N'cheque pré-datado não conta: caso sai sozinho', N'RESOLVIDO|1', CONCAT(SITUACAO, N'|', CASE WHEN DT_RESOLVIDO IS NOT NULL AND RESOLUCAO <> N'' THEN 1 ELSE 0 END) FROM FIN.Conferencia_Caso WHERE ID_CONFERENCIA_CASO = @Caso;
UPDATE FIN.Baixa SET FORMA = 'PIX', COMPENSADO = 1 WHERE ID_BAIXA = @B1;
EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = N'teste';
INSERT @r SELECT N'voltou: reabre o mesmo caso, para avisar de novo', N'ABERTO|1', CONCAT(SITUACAO, N'|', CASE WHEN DT_AVISO IS NULL AND DT_RESOLVIDO IS NULL THEN 1 ELSE 0 END) FROM FIN.Conferencia_Caso WHERE ID_CONFERENCIA_CASO = @Caso;

SET @Ids = N'[' + CONVERT(NVARCHAR(20), @Caso) + N']';
INSERT @g EXEC FIN.FIN_Conferencia_Gravar @IdUsuario = @Adm, @Acao = 'IGNORAR', @Ids = @Ids;
INSERT @r SELECT N'ignorar sem motivo: recusa', N'0|1', CONCAT(SUCESSO, N'|', CASE WHEN MENSAGEM LIKE N'Informe o motivo%' THEN 1 ELSE 0 END) FROM @g; DELETE @g;
SET @Ids = N'[' + CONVERT(NVARCHAR(20), @Caso) + N',-1]';
INSERT @g EXEC FIN.FIN_Conferencia_Gravar @IdUsuario = @Adm, @Acao = 'IGNORAR', @Ids = @Ids, @Motivo = N'Teste P25';
INSERT @r SELECT N'um caso que não pode: nada muda', N'0|ABERTO', CONCAT(SUCESSO, N'|', (SELECT SITUACAO FROM FIN.Conferencia_Caso WHERE ID_CONFERENCIA_CASO = @Caso)) FROM @g; DELETE @g;
SET @Ids = N'[' + CONVERT(NVARCHAR(20), @Caso) + N']';
INSERT @g EXEC FIN.FIN_Conferencia_Gravar @IdUsuario = @Adm, @Acao = 'IGNORAR', @Ids = @Ids, @Motivo = N'Teste P25';
EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = N'teste';
INSERT @r SELECT N'ignorado com motivo: não volta na rodada seguinte', N'1|IGNORADO|celso|Teste P25|1', CONCAT((SELECT SUCESSO FROM @g), N'|', SITUACAO, N'|', USUARIO_IGNORADO, N'|', MOTIVO_IGNORADO, N'|', (SELECT COUNT(*) FROM SIS.Aviso_Confirmado WHERE TABELA = N'FIN.Conferencia_Caso' AND ID_REGISTRO = @Caso AND CODIGO_REGRA = 'CONF_IGNORAR')) FROM FIN.Conferencia_Caso WHERE ID_CONFERENCIA_CASO = @Caso; DELETE @g;
UPDATE FIN.Baixa SET DT_PAGAMENTO = DATEADD(DAY, 400, @Hoje) WHERE ID_BAIXA = @B1;
EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = N'teste';
INSERT @r SELECT N'ignorado e depois mudou a data: volta a aparecer', N'ABERTO|', CONCAT(SITUACAO, N'|', MOTIVO_IGNORADO) FROM FIN.Conferencia_Caso WHERE ID_CONFERENCIA_CASO = @Caso;
INSERT @g EXEC FIN.FIN_Conferencia_Gravar @IdUsuario = @Adm, @Acao = 'IGNORAR', @Ids = @Ids, @Motivo = N'Teste P25'; DELETE @g;
INSERT @g EXEC FIN.FIN_Conferencia_Gravar @IdUsuario = @Adm, @Acao = 'REABRIR', @Ids = @Ids;
INSERT @r SELECT N'reabrir o ignorado', N'1|ABERTO', CONCAT(SUCESSO, N'|', (SELECT SITUACAO FROM FIN.Conferencia_Caso WHERE ID_CONFERENCIA_CASO = @Caso)) FROM @g; DELETE @g;

-- mês fechado
UPDATE FIN.Baixa SET DT_PAGAMENTO = @Amanha WHERE ID_BAIXA = @B1;
EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = N'teste';
UPDATE FIN.Mes_Fechado SET FECHADO = 1 WHERE ID_EMPRESA = @Emp AND MES = DATEFROMPARTS(YEAR(@Amanha), MONTH(@Amanha), 1);
INSERT FIN.Mes_Fechado (ID_EMPRESA, MES, FECHADO) SELECT @Emp, DATEFROMPARTS(YEAR(@Amanha), MONTH(@Amanha), 1), 1 WHERE NOT EXISTS (SELECT 1 FROM FIN.Mes_Fechado WHERE ID_EMPRESA = @Emp AND MES = DATEFROMPARTS(YEAR(@Amanha), MONTH(@Amanha), 1));
EXEC FIN.FIN_Conferencia_Executar @Origem = 'MANUAL', @Usuario = N'teste';
INSERT @r SELECT N'mês fechado: sai, dizendo por quê', N'RESOLVIDO|O mês foi fechado.', CONCAT(SITUACAO, N'|', RESOLUCAO) FROM FIN.Conferencia_Caso WHERE ID_CONFERENCIA_CASO = @Caso;
UPDATE FIN.Mes_Fechado SET FECHADO = 0 WHERE ID_EMPRESA = @Emp;

-- e-mail (fica na fila só dentro desta transação)
SET @LancAntes = (SELECT CHECKSUM_AGG(CHECKSUM(ID_PARCELA, VALOR, VALOR_BAIXADO, SITUACAO, DT_VENCIMENTO)) FROM FIN.Parcela);
SET @Antes = (SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'CONFERENCIA_DIARIA');
EXEC FIN.FIN_Conferencia_Processar @bRunLocal = 0;
SELECT TOP 1 @Assunto = ASSUNTO, @Corpo = CORPO_HTML FROM SIS.Email_Fila WHERE TIPO = 'CONFERENCIA_DIARIA' ORDER BY ID_EMAIL DESC;
INSERT @r SELECT N'e-mail com os casos novos, um só, e todos marcados', N'1|S|0', CONCAT((SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'CONFERENCIA_DIARIA') - @Antes, N'|', CASE WHEN @Assunto LIKE N'%Conferência diária de%caso(s) novo(s)%' AND @Corpo LIKE N'%data futura%' AND @Corpo LIKE N'%FIN-0017%' THEN N'S' ELSE N'N' END, N'|', (SELECT COUNT(*) FROM FIN.Conferencia_Caso WHERE SITUACAO = 'ABERTO' AND DT_AVISO IS NULL));
EXEC FIN.FIN_Conferencia_Processar @bRunLocal = 0;
INSERT @r SELECT N'sem caso novo: não manda de novo', N'1', CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'CONFERENCIA_DIARIA') - @Antes AS NVARCHAR(5));
UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'FIN_CONF_AVISO_GRUPO';
UPDATE FIN.Conferencia_Caso SET DT_AVISO = NULL;
EXEC FIN.FIN_Conferencia_Processar @bRunLocal = 0;
INSERT @r SELECT N'parâmetro do grupo vazio: confere e não manda', N'1', CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'CONFERENCIA_DIARIA') - @Antes AS NVARCHAR(5));
INSERT @r SELECT N'a conferência não muda parcela nenhuma', N'S', CASE WHEN @LancAntes = (SELECT CHECKSUM_AGG(CHECKSUM(ID_PARCELA, VALOR, VALOR_BAIXADO, SITUACAO, DT_VENCIMENTO)) FROM FIN.Parcela) THEN N'S' ELSE N'N' END;

-- conferir agora e permissões
INSERT @g EXEC FIN.FIN_Conferencia_Gravar @IdUsuario = @Adm, @Acao = 'CONFERIR';
INSERT @r SELECT N'conferir agora pela tela', N'1|MANUAL|celso', CONCAT(SUCESSO, N'|', (SELECT TOP 1 ORIGEM + N'|' + USUARIO FROM FIN.Conferencia_Rodada ORDER BY ID_CONFERENCIA_RODADA DESC)) FROM @g; DELETE @g;
IF @Ver IS NOT NULL
BEGIN
    INSERT @g EXEC FIN.FIN_Conferencia_Gravar @IdUsuario = @Ver, @Acao = 'IGNORAR', @Ids = @Ids, @Motivo = N'Teste P25';
    INSERT @g EXEC FIN.FIN_Conferencia_Gravar @IdUsuario = @Ver, @Acao = 'CONFERIR';
    INSERT @r SELECT N'quem só vê: não ignora nem confere', N'0|2', CONCAT(SUM(CAST(SUCESSO AS INT)), N'|', SUM(CASE WHEN MENSAGEM LIKE N'Você não tem permissão%' THEN 1 ELSE 0 END)) FROM @g; DELETE @g;
END;
-- transferências, saldo e movimento (com os dados da migração, de novembro em diante)
DECLARE @T BIGINT, @M BIGINT, @P3 BIGINT;
UPDATE SIS.Parametro SET VALOR = N'2026-11-01' WHERE CHAVE = 'FIN_CONF_A_PARTIR_DE';
SELECT @T = MAX(ID_REGISTRO) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE REGRA = 'TRANSF_DOBRO';
SELECT TOP 1 @M = m.ID_MOVIMENTO FROM BANCO.Movimento m WHERE m.TIPO = 'BAIXA' AND m.DT_MOVIMENTO >= '2026-11-01' AND m.CONCILIADO = 0 AND EXISTS (SELECT 1 FROM FIN.Baixa b WHERE b.ID_MOVIMENTO = m.ID_MOVIMENTO) ORDER BY m.ID_MOVIMENTO;
SELECT TOP 1 @P3 = p.ID_PARCELA FROM FIN.Parcela p INNER JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = p.ID_LANCAMENTO WHERE p.SITUACAO = 'ABERTA' AND p.SALDO > 0 AND l.SITUACAO = 'ATIVO' AND l.ATIVO = 1 AND l.DT_EXCLUSAO IS NULL AND p.ID_PARCELA <> @P1 ORDER BY p.ID_PARCELA;
IF @T IS NOT NULL
BEGIN
    INSERT @r SELECT N'transferência em dobro: abre a transferência certa', N'S', CASE WHEN LINK LIKE '%destacar=' + CONVERT(VARCHAR(20), @T) THEN N'S' ELSE N'N' END FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE REGRA = 'TRANSF_DOBRO' AND ID_REGISTRO = @T;
    UPDATE BANCO.Movimento SET VALOR = VALOR * 1.5 WHERE ID_TRANSFERENCIA = @T;
    INSERT @r SELECT N'valor diferente do dia: não é em dobro', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) WHERE REGRA = 'TRANSF_DOBRO' AND ID_REGISTRO = @T;
    UPDATE BANCO.Movimento SET SITUACAO = 'ESTORNADO' WHERE ID_MOVIMENTO = (SELECT MIN(ID_MOVIMENTO) FROM BANCO.Movimento WHERE ID_TRANSFERENCIA = @T);
END;
UPDATE BANCO.Movimento SET VALOR = VALOR + 1 WHERE ID_MOVIMENTO = @M;
UPDATE FIN.Parcela SET SITUACAO = 'PAGA' WHERE ID_PARCELA = @P3;
INSERT @r SELECT N'transferência pela metade, movimento e saldo que não batem', CASE WHEN @T IS NULL THEN N'2' ELSE N'3' END, CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje)
WHERE (REGRA = 'TRANSF_INCOMPLETA' AND ID_REGISTRO = @T) OR (REGRA = 'MOV_DIFERENTE' AND ID_REGISTRO = @M) OR (REGRA = 'SALDO_PARCELA' AND ID_REGISTRO = @P3);
IF @@TRANCOUNT > 0 ROLLBACK;

INSERT @r SELECT N'nenhum erro registrado pela conferência', N'0', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%FIN_Conferencia[_]%' AND DT_ERRO >= DATEADD(MINUTE, -3, SYSDATETIME());
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TESTES, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
GO
