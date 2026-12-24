/*******************************************************************************
  Script      : B7c2 e B7d - teste do começo ao fim: boletos inventados, registrados e baixados pelo
                serviço do sistema que está rodando (Infra/SicrediFila.cs) no simulador
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026. SÓ NO LOCAL, com o rodar.cmd aberto e depois do
                B5c2_Emissao_Das_Telas_LOCAL.sql (usa a empresa e o convênio dele).
                Leva até 16 minutos. Liga a API só durante o teste, sem aviso por e-mail,
                e no fim apaga os boletos daqui e volta os parâmetros. Cada beneficiário
                provoca um erro do simulador (lista em Infra/SicrediSimulador.cs).
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
IF EXISTS (SELECT 1 FROM COBR.Api_Pedido WHERE STATUS IN ('PENDENTE', 'PROCESSANDO'))
    THROW 50001, N'Há outros pedidos na fila da API: resolva antes, para este teste não mandar por engano.', 1;
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(1000), OBTIDO NVARCHAR(1000));
DECLARE @b TABLE (SEQ INT PRIMARY KEY, ID BIGINT);
DECLARE @V INT, @E INT, @C INT, @Ini DATETIME2(0) = SYSDATETIME(), @Hoje DATE = SYSDATETIME(), @Base INT = DATEDIFF(SECOND, CONVERT(DATE, SYSDATETIME()), SYSDATETIME()), @Fim BIT = 0, @Ini2 DATETIME2(0);
DECLARE @Ligada NVARCHAR(4000), @Grupo NVARCHAR(4000);
SELECT @V = v.ID_CONVENIO, @E = k.ID_EMPRESA FROM COBR.Convenio v INNER JOIN BANCO.Conta k ON k.ID_CONTA = v.ID_CONTA WHERE k.DESCRICAO = N'Conta das telas B5c2';
SELECT @C = ID_PESSOA FROM CAD.Pessoa WHERE NOME = N'Maria das telas B5c2';
IF @V IS NULL OR @C IS NULL THROW 50001, N'Rode antes o B5c2_Emissao_Das_Telas_LOCAL.sql.', 1;
SELECT @Ligada = VALOR FROM SIS.Parametro WHERE CHAVE = 'COBR_API_LIGADA';
SELECT @Grupo = VALOR FROM SIS.Parametro WHERE CHAVE = 'COBR_API_AVISO_GRUPO';

BEGIN TRY
    UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'COBR_API_AVISO_GRUPO';
    UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'COBR_API_LIGADA';
    INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO,
           BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
    SELECT @V, -9500 - s.SEQ, -1, @E, @C, 'API', CASE s.SEQ WHEN 8 THEN 'REGISTRADO' ELSE 'EMITIDO' END, n.NN, s.SEQ, 16, @Hoje, s.VENC, 1234.56, 'DMI', '0995', '15', s.BENEF,
           N'Empresa das telas B5c2 Ltda', '99887755000117', N'Rua Um, 10', N'Maria das telas B5c2', '11144477735', N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
    FROM (VALUES (1, '99995', DATEADD(DAY, 30, @Hoje)), (2, '98422', DATEADD(DAY, 30, @Hoje)), (3, '98504', DATEADD(DAY, 30, @Hoje)), (4, '98500', DATEADD(DAY, 30, @Hoje)), (5, '99401', DATEADD(DAY, 30, @Hoje)),
                 (6, '99995', DATEADD(DAY, -1, @Hoje)), (7, '98999', DATEADD(DAY, 30, @Hoje)), (8, '99995', DATEADD(DAY, 30, @Hoje)), (9, '98429', DATEADD(DAY, 30, @Hoje)), (10, '98200', DATEADD(DAY, 30, @Hoje)),
                 (11, '99995', DATEADD(DAY, 30, @Hoje)), (12, '97202', DATEADD(DAY, 30, @Hoje)), (13, '97504', DATEADD(DAY, 30, @Hoje)), (14, '97422', DATEADD(DAY, 30, @Hoje)), (15, '97500', DATEADD(DAY, 30, @Hoje)), (16, '97999', DATEADD(DAY, 30, @Hoje))) s (SEQ, BENEF, VENC)
    CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0995', '15', s.BENEF, YEAR(@Hoje), 9, @Base + s.SEQ) AS NN) n
    CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0995', '15', s.BENEF, 1234.56, s.VENC) c;
    INSERT @b SELECT PARCELA, ID_BOLETO FROM COBR.Boleto WHERE ID_CONVENIO = @V AND ID_PARCELA BETWEEN -9516 AND -9501;
    UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_BOLETO = (SELECT ID FROM @b WHERE SEQ = 8);

    WHILE @Fim = 0 AND SYSDATETIME() < DATEADD(MINUTE, 8, @Ini)
    BEGIN
        WAITFOR DELAY '00:00:05';
        -- não espera os minutos entre uma tentativa e outra
        UPDATE p SET p.PROXIMA_TENTATIVA = SYSDATETIME() FROM COBR.Api_Pedido p INNER JOIN @b b ON b.ID = p.ID_BOLETO
        WHERE p.STATUS = 'PENDENTE' AND p.PROXIMA_TENTATIVA > SYSDATETIME() AND ((b.SEQ IN (3, 4, 7, 9, 10) AND p.TENTATIVAS = 1) OR b.SEQ = 5);
        IF NOT EXISTS (SELECT 1 FROM COBR.Api_Pedido p INNER JOIN @b b ON b.ID = p.ID_BOLETO WHERE p.TIPO = 'REGISTRAR' AND (p.STATUS = 'PROCESSANDO'
               OR (b.SEQ IN (1, 2, 3, 6, 7, 10, 11, 12, 13, 14, 15, 16) AND p.STATUS = 'PENDENTE') OR (b.SEQ = 4 AND p.TENTATIVAS < 3) OR (b.SEQ = 9 AND p.TENTATIVAS < 2)
               OR (b.SEQ = 5 AND NOT EXISTS (SELECT 1 FROM COBR.Api_Pedido_Log l WHERE l.ID_API_PEDIDO = p.ID_API_PEDIDO))))
            SET @Fim = 1;
    END;

    INSERT @r SELECT N'o serviço atendeu todos os registros dentro do prazo', N'1', CONVERT(NVARCHAR(5), @Fim);

    -- B7d: baixa dos registrados 11 a 16 (o 8 já esperava)
    INSERT @r SELECT N'seis registrados para baixar', N'6', CONVERT(NVARCHAR(5), COUNT(*)) FROM COBR.Boleto o INNER JOIN @b b ON b.ID = o.ID_BOLETO WHERE b.SEQ >= 11 AND o.SITUACAO = 'REGISTRADO';
    UPDATE o SET o.SITUACAO = 'BAIXA_PEDIDA' FROM COBR.Boleto o INNER JOIN @b b ON b.ID = o.ID_BOLETO WHERE b.SEQ >= 11 AND o.SITUACAO = 'REGISTRADO';
    SELECT @Fim = 0, @Ini2 = SYSDATETIME();
    WHILE @Fim = 0 AND SYSDATETIME() < DATEADD(MINUTE, 8, @Ini2)
    BEGIN
        WAITFOR DELAY '00:00:05';
        UPDATE p SET p.PROXIMA_TENTATIVA = SYSDATETIME() FROM COBR.Api_Pedido p INNER JOIN @b b ON b.ID = p.ID_BOLETO
        WHERE p.TIPO = 'BAIXAR' AND p.STATUS = 'PENDENTE' AND p.PROXIMA_TENTATIVA > SYSDATETIME() AND (SELECT COUNT(*) FROM COBR.Api_Pedido_Log l WHERE l.ID_API_PEDIDO = p.ID_API_PEDIDO) = 1;
        IF NOT EXISTS (SELECT 1 FROM COBR.Api_Pedido p INNER JOIN @b b ON b.ID = p.ID_BOLETO WHERE p.TIPO = 'BAIXAR'
                       AND (p.STATUS = 'PROCESSANDO' OR (SELECT COUNT(*) FROM COBR.Api_Pedido_Log l WHERE l.ID_API_PEDIDO = p.ID_API_PEDIDO) < CASE b.SEQ WHEN 15 THEN 3 ELSE 2 END))
            SET @Fim = 1;
    END;
    INSERT @r SELECT N'o serviço atendeu todas as baixas dentro do prazo', N'1', CONVERT(NVARCHAR(5), @Fim);
    INSERT @r
    SELECT x.CASO, x.ESPERADO, CONCAT(o.SITUACAO, N'|', p.STATUS, N'|', p.TENTATIVAS, N'|', (SELECT STRING_AGG(CONCAT(l.ACAO, N':', l.RESULTADO, N':', l.HTTP_STATUS), N',') WITHIN GROUP (ORDER BY l.ID_API_PEDIDO_LOG) FROM COBR.Api_Pedido_Log l WHERE l.ID_API_PEDIDO = p.ID_API_PEDIDO))
    FROM (VALUES (1, N'registrado de primeira', N'REGISTRADO|CONCLUIDO|1|REGISTRAR:REGISTRADO:201'),
                 (2, N'recusado pelo banco', N'RECUSADO|RECUSADO|1|REGISTRAR:RECUSADO:422'),
                 (3, N'registrou e demorou: consulta e acha', N'REGISTRADO|CONCLUIDO|2|REGISTRAR:INCERTO:504,CONSULTAR:EM_CARTEIRA:200'),
                 (4, N'erro do banco: consulta, não acha e só então manda de novo', N'ENVIADO|PENDENTE|3|REGISTRAR:INCERTO:500,CONSULTAR:NAO_EXISTE:404,REGISTRAR:INCERTO:500'),
                 (5, N'login recusado: espera, sem gastar tentativa nem encher o log', N'ENVIADO|PENDENTE|0|REGISTRAR:SEM_LOGIN:401'),
                 (6, N'vencido: recusado aqui, sem ir ao banco', N'RECUSADO|RECUSADO|1|REGISTRAR:RECUSADO:0'),
                 (7, N'nunca respondeu: consulta e acha', N'REGISTRADO|CONCLUIDO|2|REGISTRAR:INCERTO:0,CONSULTAR:EM_CARTEIRA:200'),
                 (8, N'baixa do que o banco não tem: confere, para e avisa', N'BAIXA_PEDIDA|ERRO|2|BAIXAR:RECUSADO:400,CONSULTAR:NAO_EXISTE:404'),
                 (9, N'muitos pedidos: não chegou, manda de novo sem consultar', N'ENVIADO|PENDENTE|2|REGISTRAR:NAO_ENVIADO:429,REGISTRAR:NAO_ENVIADO:429'),
                 (10, N'resposta que não se entende: consulta e acha', N'REGISTRADO|CONCLUIDO|2|REGISTRAR:INCERTO:201,CONSULTAR:EM_CARTEIRA:200'),
                 (11, N'baixa aceita e confirmada pela consulta', N'BAIXADO|CONCLUIDO|1|BAIXAR:ACEITO:202,CONSULTAR:BAIXADO:200'),
                 (12, N'baixa aceita que o banco não conclui: segue esperando', N'BAIXA_PEDIDA|PENDENTE|0|BAIXAR:ACEITO:202,CONSULTAR:EM_CARTEIRA:200'),
                 (13, N'baixou e demorou: a consulta confirma, sem pedir de novo', N'BAIXADO|CONCLUIDO|2|BAIXAR:INCERTO:504,CONSULTAR:BAIXADO:200'),
                 (14, N'baixa recusada: confere, para e avisa', N'BAIXA_PEDIDA|ERRO|2|BAIXAR:RECUSADO:422,CONSULTAR:EM_CARTEIRA:200'),
                 (15, N'erro do banco: consulta, ainda vale e só então pede de novo', N'BAIXA_PEDIDA|PENDENTE|3|BAIXAR:INCERTO:500,CONSULTAR:EM_CARTEIRA:200,BAIXAR:INCERTO:500'),
                 (16, N'nunca respondeu: a consulta confirma', N'BAIXADO|CONCLUIDO|2|BAIXAR:INCERTO:0,CONSULTAR:BAIXADO:200')) x (SEQ, CASO, ESPERADO)
    INNER JOIN @b b ON b.SEQ = x.SEQ INNER JOIN COBR.Boleto o ON o.ID_BOLETO = b.ID
    INNER JOIN COBR.Api_Pedido p ON p.ID_BOLETO = b.ID AND p.TIPO = CASE WHEN x.SEQ = 8 OR x.SEQ >= 11 THEN 'BAIXAR' ELSE 'REGISTRAR' END
    ORDER BY x.SEQ;
    INSERT @r SELECT N'QR Code PIX gravado nos quatro registrados', N'4', CONVERT(NVARCHAR(5), COUNT(*)) FROM COBR.Boleto o INNER JOIN @b b ON b.ID = o.ID_BOLETO WHERE o.SITUACAO = 'REGISTRADO' AND o.PIX_COPIA_COLA LIKE N'%SIMULADOR%' + o.NOSSO_NUMERO;
    INSERT @r SELECT N'motivo da recusa no boleto', N'Sicredi: CEP do pagador não localizado.', MOTIVO_SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = (SELECT ID FROM @b WHERE SEQ = 2);
    INSERT @r SELECT N'nenhum erro técnico registrado', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM SIS.Log_Erro WHERE (ROTINA LIKE N'%Api%Pedido%' OR ROTINA LIKE N'%Api_Registro%' OR ROTINA = N'API Sicredi') AND DT_ERRO >= @Ini;
END TRY
BEGIN CATCH
    INSERT @r SELECT N'erro no teste', N'', CONCAT(ERROR_LINE(), N': ', ERROR_MESSAGE());
END CATCH;

-- volta tudo: primeiro desliga, espera o que estiver no meio, depois apaga só o que é daqui
UPDATE SIS.Parametro SET VALOR = @Ligada WHERE CHAVE = 'COBR_API_LIGADA';
SET @Ini = SYSDATETIME();
WHILE EXISTS (SELECT 1 FROM COBR.Api_Pedido p INNER JOIN @b b ON b.ID = p.ID_BOLETO WHERE p.STATUS = 'PROCESSANDO') AND SYSDATETIME() < DATEADD(MINUTE, 2, @Ini) WAITFOR DELAY '00:00:02';
UPDATE SIS.Parametro SET VALOR = @Grupo WHERE CHAVE = 'COBR_API_AVISO_GRUPO';
SET XACT_ABORT ON;
BEGIN TRANSACTION;
DELETE l FROM COBR.Api_Pedido_Log l INNER JOIN COBR.Api_Pedido p ON p.ID_API_PEDIDO = l.ID_API_PEDIDO INNER JOIN @b b ON b.ID = p.ID_BOLETO;
DELETE p FROM COBR.Api_Pedido p INNER JOIN @b b ON b.ID = p.ID_BOLETO;
DELETE h FROM COBR.Boleto_Historico h INNER JOIN @b b ON b.ID = h.ID_BOLETO;
DELETE o FROM COBR.Boleto o INNER JOIN @b b ON b.ID = o.ID_BOLETO;
COMMIT TRANSACTION;
INSERT @r SELECT N'nada ficou para trás, parâmetros como estavam', N'0|1|1', CONCAT((SELECT COUNT(*) FROM COBR.Boleto WHERE ID_PARCELA BETWEEN -9516 AND -9501), N'|', (SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE = 'COBR_API_LIGADA' AND ISNULL(VALOR, N'?') = ISNULL(@Ligada, N'?')), N'|',
       (SELECT COUNT(*) FROM SIS.Parametro WHERE CHAVE = 'COBR_API_AVISO_GRUPO' AND ISNULL(VALOR, N'?') = ISNULL(@Grupo, N'?')));

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
