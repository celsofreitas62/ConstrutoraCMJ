/*******************************************************************************
  Script      : B7e - teste do começo ao fim: boletos inventados, registrados pelo serviço, pagos no
                simulador, consultados (Infra/SicrediPagamentos.cs) e baixados no contas a receber
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026. SÓ NO LOCAL, com o rodar.cmd aberto, depois do B2c_Ligar_Cobranca_LOCAL.sql
                e do R24_Conta_Das_Telas_LOCAL.sql. Leva uns 6 minutos. O beneficiário 96001 paga
                sozinho todo boleto registrado (Infra/SicrediSimulador.cs). Liga a API só durante o
                teste, sem aviso por e-mail; no fim estorna as baixas, apaga os boletos e os
                pagamentos daqui e volta os parâmetros.
*******************************************************************************/
IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
    THROW 50001, N'Este script só roda no SISTEMACMJ_LOCAL.', 1;
IF NOT EXISTS (SELECT 1 FROM SIS.Modulo WHERE CODIGO = 'COBR' AND HABILITADO = 1)
    THROW 50001, N'Ligue antes a Cobrança: sql/local/B2c_Ligar_Cobranca_LOCAL.sql.', 1;
IF EXISTS (SELECT 1 FROM COBR.Api_Pedido WHERE STATUS IN ('PENDENTE', 'PROCESSANDO'))
    THROW 50001, N'Há outros pedidos na fila da API: resolva antes, para este teste não mandar por engano.', 1;
IF EXISTS (SELECT 1 FROM COBR.Retorno_Item WHERE ACAO = 'PAGAR' AND SITUACAO = 'PENDENTE')
    THROW 50001, N'Há pagamentos de boleto esperando a baixa: resolva antes, para este teste não baixar por engano.', 1;
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(900), OBTIDO NVARCHAR(900));
DECLARE @p TABLE (CHAVE VARCHAR(60), VALOR NVARCHAR(4000));
DECLARE @x TABLE (ID_BAIXA BIGINT);
DECLARE @Hoje DATE = SYSDATETIME(), @Ini DATETIME2(0) = SYSDATETIME(), @Marca DATETIME2(0), @Fim BIT, @Base INT = DATEDIFF(SECOND, CONVERT(DATE, SYSDATETIME()), SYSDATETIME());
DECLARE @E INT, @K INT, @V INT, @C INT, @CC INT, @PL INT, @L BIGINT, @IdBaixa BIGINT;
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
SELECT @E = ID_EMPRESA FROM BANCO.Conta WHERE DESCRICAO = N'Conta das telas R24';
IF @E IS NULL THROW 50001, N'Rode antes o sql/local/R24_Conta_Das_Telas_LOCAL.sql.', 1;
INSERT @p SELECT CHAVE, VALOR FROM SIS.Parametro WHERE CHAVE LIKE 'COBR[_]API[_]%';

BEGIN TRY
    SELECT @K = ID_CONTA FROM BANCO.Conta WHERE DESCRICAO = N'Conta do teste B7e';
    IF @K IS NULL
    BEGIN
        INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) SELECT @E, N'Conta do teste B7e', 'CORRENTE', b.ID_BANCO, '96001', '5' FROM BANCO.Banco b WHERE b.CODIGO = '748';
        SET @K = SCOPE_IDENTITY();
    END;
    SELECT @V = ID_CONVENIO FROM COBR.Convenio WHERE ID_CONTA = @K;
    IF @V IS NULL
    BEGIN
        INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, ESPECIE, DT_HOMOLOGACAO) VALUES (@K, '0996', '14', '96001', 'API', 'DMI', @Hoje);
        SET @V = SCOPE_IDENTITY();
    END;
    SELECT @C = ID_PESSOA FROM CAD.Pessoa WHERE NOME = N'Ana do teste B7e';
    IF @C IS NULL
    BEGIN
        INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Ana do teste B7e', '11144477735', 1, 1);
        SET @C = SCOPE_IDENTITY();
    END;
    SELECT TOP (1) @L = l.ID_LANCAMENTO FROM FIN.Lancamento l WHERE l.ID_PESSOA = @C AND l.HISTORICO = N'Teste B7e' AND l.ATIVO = 1 AND (SELECT COUNT(*) FROM FIN.Parcela p WHERE p.ID_LANCAMENTO = l.ID_LANCAMENTO AND p.SALDO = p.VALOR) = 3 ORDER BY l.ID_LANCAMENTO DESC;
    IF @L IS NULL
    BEGIN
        SELECT TOP (1) @CC = ID_CENTRO_CUSTO FROM CAD.Centro_Custo WHERE ID_EMPRESA = @E AND ATIVO = 1 ORDER BY ID_CENTRO_CUSTO;
        SELECT TOP (1) @PL = v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 AND v.CODIGO NOT LIKE '20.1.01%' ORDER BY v.ID_PLANO_CONTA;
        INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @CC, @PL, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1), 1836.02, N'Teste B7e');
        SET @L = SCOPE_IDENTITY();
        INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 3, @Hoje, 611), (@L, 2, 3, @Hoje, 612.02), (@L, 3, 3, @Hoje, 613);
    END;
    UPDATE FIN.Parcela SET DT_VENCIMENTO = DATEADD(DAY, 30, @Hoje) WHERE ID_LANCAMENTO = @L;
    UPDATE COBR.Convenio SET SITUACAO = 'PRODUCAO' WHERE ID_CONVENIO = @V;
    -- a consulta dos pagos espera até os boletos estarem prontos
    DELETE FROM COBR.Api_Pagos WHERE ID_CONVENIO = @V;
    INSERT INTO COBR.Api_Pagos (ID_CONVENIO, DT_PROXIMA) VALUES (@V, DATEADD(DAY, 1, @Ini));
    UPDATE SIS.Parametro SET VALOR = CASE CHAVE WHEN 'COBR_API_AVISO_GRUPO' THEN N'' WHEN 'COBR_API_LIGADA' THEN N'S' WHEN 'COBR_API_PAGOS_INICIO' THEN N'00:00' WHEN 'COBR_API_PAGOS_FIM' THEN N'23:59' WHEN 'COBR_API_PAGOS_MINUTOS' THEN N'60' ELSE VALOR END
    WHERE CHAVE LIKE 'COBR[_]API[_]%';
    INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO,
           BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
    SELECT @V, p.ID_PARCELA, @L, @E, @C, 'API', 'EMITIDO', n.NN, p.NUMERO, 3, @Hoje, p.DT_VENCIMENTO, p.VALOR, 'DMI', '0996', '14', '96001', N'Empresa do teste B7e Ltda', '11222333000181', N'Rua Um, 10', N'Ana do teste B7e', '11144477735',
           N'Rua Dois, 20', '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
    FROM FIN.Parcela p CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0996', '14', '96001', YEAR(@Hoje), 3, @Base + p.NUMERO) AS NN) n CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0996', '14', '96001', p.VALOR, p.DT_VENCIMENTO) c
    WHERE p.ID_LANCAMENTO = @L;

    SELECT @Fim = 0, @Marca = SYSDATETIME();
    WHILE @Fim = 0 AND SYSDATETIME() < DATEADD(MINUTE, 4, @Marca)
    BEGIN
        WAITFOR DELAY '00:00:03';
        IF (SELECT COUNT(*) FROM COBR.Boleto WHERE ID_CONVENIO = @V AND SITUACAO = 'REGISTRADO') = 3 SET @Fim = 1;
    END;
    INSERT @r SELECT N'os três registrados pelo serviço', N'1', CONVERT(INT, @Fim);

    -- 3: alguém pede a baixa de um boleto que o cliente já pagou
    UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_CONVENIO = @V AND PARCELA = 3;
    SELECT @Fim = 0, @Marca = SYSDATETIME();
    WHILE @Fim = 0 AND SYSDATETIME() < DATEADD(MINUTE, 4, @Marca)
    BEGIN
        WAITFOR DELAY '00:00:03';
        UPDATE p SET p.PROXIMA_TENTATIVA = SYSDATETIME() FROM COBR.Api_Pedido p INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V AND p.STATUS = 'PENDENTE' AND p.PROXIMA_TENTATIVA > SYSDATETIME();
        IF EXISTS (SELECT 1 FROM COBR.Api_Pedido p INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V AND p.TIPO = 'BAIXAR' AND p.STATUS = 'CONCLUIDO') SET @Fim = 1;
    END;
    INSERT @r SELECT N'pago antes da baixa: o pedido termina e o boleto espera o pagamento', N'O boleto foi pago antes da baixa.|BAIXA_PEDIDA', CONCAT(p.MENSAGEM, '|', b.SITUACAO) FROM COBR.Boleto b INNER JOIN COBR.Api_Pedido p ON p.ID_BOLETO = b.ID_BOLETO AND p.TIPO = 'BAIXAR' WHERE b.ID_CONVENIO = @V AND b.PARCELA = 3;

    -- consulta dos pagos, duas vezes
    DECLARE @Vez INT = 1;
    WHILE @Vez <= 2
    BEGIN
        UPDATE COBR.Api_Pagos SET DT_PROXIMA = '20000101', DT_ULTIMA_CERTA = NULL WHERE ID_CONVENIO = @V;
        SELECT @Fim = 0, @Marca = SYSDATETIME();
        WHILE @Fim = 0 AND SYSDATETIME() < DATEADD(MINUTE, 3, @Marca)
        BEGIN
            WAITFOR DELAY '00:00:03';
            IF EXISTS (SELECT 1 FROM COBR.Api_Pagos WHERE ID_CONVENIO = @V AND DT_ULTIMA_CERTA IS NOT NULL) SET @Fim = 1;
        END;
        INSERT @r SELECT CONCAT(N'consulta dos pagos nº ', @Vez, N' feita, sem falha'), N'1|0', CONCAT(CONVERT(INT, @Fim), '|', (SELECT FALHAS FROM COBR.Api_Pagos WHERE ID_CONVENIO = @V));
        INSERT @r SELECT CONCAT(N'pagamentos gravados, uma vez cada (', @Vez, N')'), N'1:PAGAR:APLICADO,2:PAGAR:PENDENTE,3:PAGAR:APLICADO',
               STRING_AGG(CONCAT(b.PARCELA, ':', i.ACAO, ':', i.SITUACAO), ',') WITHIN GROUP (ORDER BY b.PARCELA) FROM COBR.Retorno_Item i INNER JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE b.ID_CONVENIO = @V;
        INSERT @r SELECT CONCAT(N'baixas no contas a receber, na data do crédito (', @Vez, N')'), N'1:611.00:BOLETO,3:613.00:BOLETO',
               STRING_AGG(CONCAT(p.NUMERO, ':', x.VALOR_LIQUIDO, ':', x.FORMA), ',') WITHIN GROUP (ORDER BY p.NUMERO) FROM FIN.Parcela p CROSS APPLY FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) v INNER JOIN FIN.Baixa x ON x.ID_BAIXA = v.ID_BAIXA
        WHERE p.ID_LANCAMENTO = @L AND x.DT_PAGAMENTO = @Hoje;
        SET @Vez += 1;
    END;
    INSERT @r SELECT N'boletos no fim', N'1:LIQUIDADO,2:REGISTRADO,3:LIQUIDADO', STRING_AGG(CONCAT(PARCELA, ':', SITUACAO), ',') WITHIN GROUP (ORDER BY PARCELA) FROM COBR.Boleto WHERE ID_CONVENIO = @V;
    INSERT @r SELECT N'nenhum erro técnico registrado', N'0', CONVERT(NVARCHAR(5), COUNT(*)) FROM SIS.Log_Erro WHERE (ROTINA LIKE N'%COBR%' OR ROTINA LIKE N'%FIN_Baixa%' OR ROTINA = N'API Sicredi') AND DT_ERRO >= @Ini;
END TRY
BEGIN CATCH
    INSERT @r SELECT N'erro no teste', N'', CONCAT(ERROR_LINE(), N': ', ERROR_MESSAGE());
END CATCH;

-- volta tudo: desliga, espera o que estiver no meio, estorna as baixas e apaga só o que é daqui
UPDATE s SET s.VALOR = p.VALOR FROM SIS.Parametro s INNER JOIN @p p ON p.CHAVE = s.CHAVE WHERE s.CHAVE <> 'COBR_API_AVISO_GRUPO';
SET @Marca = SYSDATETIME();
WHILE EXISTS (SELECT 1 FROM COBR.Api_Pedido p INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V AND p.STATUS = 'PROCESSANDO') AND SYSDATETIME() < DATEADD(MINUTE, 2, @Marca) WAITFOR DELAY '00:00:02';
UPDATE s SET s.VALOR = p.VALOR FROM SIS.Parametro s INNER JOIN @p p ON p.CHAVE = s.CHAVE WHERE s.CHAVE = 'COBR_API_AVISO_GRUPO';
INSERT @x SELECT v.ID_BAIXA FROM FIN.Parcela p CROSS APPLY FIN.fn_FIN_Parcela_Baixa_Viva(p.ID_PARCELA) v WHERE p.ID_LANCAMENTO = @L;
WHILE EXISTS (SELECT 1 FROM @x)
BEGIN
    SELECT TOP (1) @IdBaixa = ID_BAIXA FROM @x;
    EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Geral, @IdBaixa = @IdBaixa, @Motivo = N'Fim do teste B7e';
    DELETE FROM @x WHERE ID_BAIXA = @IdBaixa;
END;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
DELETE i FROM COBR.Retorno_Item i INNER JOIN COBR.Retorno r ON r.ID_RETORNO = i.ID_RETORNO WHERE r.ID_CONVENIO = @V;
DELETE FROM COBR.Retorno WHERE ID_CONVENIO = @V;
DELETE FROM COBR.Api_Pagos WHERE ID_CONVENIO = @V;
DELETE l FROM COBR.Api_Pedido_Log l INNER JOIN COBR.Api_Pedido p ON p.ID_API_PEDIDO = l.ID_API_PEDIDO INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V;
DELETE p FROM COBR.Api_Pedido p INNER JOIN COBR.Boleto b ON b.ID_BOLETO = p.ID_BOLETO WHERE b.ID_CONVENIO = @V;
DELETE h FROM COBR.Boleto_Historico h INNER JOIN COBR.Boleto b ON b.ID_BOLETO = h.ID_BOLETO WHERE b.ID_CONVENIO = @V;
DELETE FROM COBR.Boleto WHERE ID_CONVENIO = @V;
UPDATE COBR.Convenio SET SITUACAO = 'DESLIGADO' WHERE ID_CONVENIO = @V;
COMMIT TRANSACTION;
INSERT @r SELECT N'nada ficou para trás: parcelas em aberto, sem boleto, parâmetros como estavam', N'3|0|0', CONCAT((SELECT COUNT(*) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND SALDO = VALOR), '|', (SELECT COUNT(*) FROM COBR.Boleto WHERE ID_CONVENIO = @V), '|',
       (SELECT COUNT(*) FROM SIS.Parametro s INNER JOIN @p p ON p.CHAVE = s.CHAVE WHERE ISNULL(s.VALOR, N'?') <> ISNULL(p.VALOR, N'?')));

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
