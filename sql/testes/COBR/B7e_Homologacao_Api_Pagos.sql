/*******************************************************************************
  Teste       : B7e - boletos pagos informados pela API do Sicredi: hora da consulta, gravação pelo
                caminho do retorno e baixa no contas a receber
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem fala com o banco.
                Com o serviço e o simulador: sql/local/B7e_Pagos_Do_Comeco_Ao_Fim_LOCAL.sql.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(200), ESPERADO NVARCHAR(900), OBTIDO NVARCHAR(900));
DECLARE @s TABLE (SEQ INT PRIMARY KEY, SITUACAO VARCHAR(12), VALOR DECIMAL(18,2), VENC DATE, CANAL VARCHAR(10), ID_PARCELA BIGINT, ID_BOLETO BIGINT, NN CHAR(9));
DECLARE @c TABLE (ID_CONVENIO INT, ID_REQUISICAO UNIQUEIDENTIFIER, AMBIENTE VARCHAR(10), COOPERATIVA CHAR(4), POSTO CHAR(2), BENEFICIARIO CHAR(5), DIA_FINAL DATE, DIA_INICIAL DATE, DIRETOS VARCHAR(600));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD_NOVOS INT, QTD_PAGOS INT, VALOR_PAGOS DECIMAL(18,2), QTD_CONFERIR INT, QTD_DE_FORA INT, QTD_ESPERA INT);
DECLARE @f TABLE (SUCESSO BIT, FALHAS INT);
DECLARE @n TABLE (NN VARCHAR(20));
DECLARE @Hoje DATE = SYSDATETIME(), @Req UNIQUEIDENTIFIER, @Dez DATETIME2(0), @J NVARCHAR(MAX), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0), @Mail BIGINT = ISNULL((SELECT MAX(ID_EMAIL) FROM SIS.Email_Fila), 0);
DECLARE @E INT, @K INT, @V INT, @C1 INT, @CC INT, @PL INT, @L BIGINT, @RC BIGINT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
SET @Dez = DATEADD(HOUR, 10, CONVERT(DATETIME2(0), @Hoje));

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_TRAVA_DATAS_ATIVA';
UPDATE SIS.Parametro SET VALOR = N'3' WHERE CHAVE IN ('BANCO_CONCILIA_DIAS_TOLERANCIA', 'COBR_API_FALHAS_AVISO');
UPDATE SIS.Parametro SET VALOR = VALOR_PADRAO WHERE CHAVE LIKE 'COBR[_]API[_]PAGOS[_]%' OR CHAVE = 'COBR_API_LIGADA';
UPDATE COBR.Convenio SET SITUACAO = 'DESLIGADO';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B7e Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B7e', 'CORRENTE', @Banco, '12.345', '6'); SET @K = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Cliente B7e', '52998224725', 1, 1); SET @C1 = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99871', 'OBRA', N'Obra B7e', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PL = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, CANAL, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K, '0999', '11', '12345', 'API', 'PRODUCAO', 'DMI', @Hoje); SET @V = SCOPE_IDENTITY();

INSERT @s (SEQ, SITUACAO, VALOR, VENC, CANAL) VALUES (1, 'REGISTRADO', 101, DATEADD(DAY, 10, @Hoje), 'API'), (2, 'REGISTRADO', 1000, DATEADD(DAY, -10, @Hoje), 'API'), (3, 'REGISTRADO', 103, @Hoje, 'API'), (4, 'BAIXA_PEDIDA', 104, @Hoje, 'API'),
 (5, 'REGISTRADO', 105, @Hoje, 'API'), (6, 'REGISTRADO', 106, @Hoje, 'API'), (7, 'REGISTRADO', 107, @Hoje, 'API'), (8, 'REGISTRADO', 108, @Hoje, 'CNAB240'), (9, 'REGISTRADO', 109, @Hoje, 'API'), (10, 'REGISTRADO', 110, @Hoje, 'API'),
 (11, 'REGISTRADO', 111, @Hoje, 'API'), (12, 'REGISTRADO', 112, @Hoje, 'API');
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) SELECT 'R', @E, @C1, @CC, @PL, DATEADD(DAY, -30, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -30, @Hoje)), MONTH(DATEADD(DAY, -30, @Hoje)), 1), SUM(VALOR) + 50, N'Apto B7e' FROM @s; SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) SELECT @L, SEQ, 13, VENC, VALOR FROM @s UNION ALL SELECT @L, 13, 13, DATEADD(DAY, -10, @Hoje), 50;
UPDATE s SET s.ID_PARCELA = p.ID_PARCELA FROM @s s JOIN FIN.Parcela p ON p.ID_LANCAMENTO = @L AND p.NUMERO = s.SEQ;
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO,
       BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, s.ID_PARCELA, @L, @E, @C1, s.CANAL, 'REGISTRADO', n.NN, s.SEQ, 13, DATEADD(DAY, -30, @Hoje), s.VENC, s.VALOR, 2, 1, 'DMI', '0999', '11', '12345', N'Empresa B7e', '11222333000181', N'Rua Um, 10', N'Cliente B7e', '52998224725', N'Rua Dois, 20',
       '37701004', N'Poços de Caldas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM @s s CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 3, s.SEQ) AS NN) n CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', s.VALOR, s.VENC) c;
UPDATE s SET s.ID_BOLETO = b.ID_BOLETO, s.NN = b.NOSSO_NUMERO FROM @s s JOIN COBR.Boleto b ON b.ID_CONVENIO = @V AND b.PARCELA = s.SEQ;
UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_BOLETO = (SELECT ID_BOLETO FROM @s WHERE SEQ = 4);
-- 9: o dinheiro já entrou pelo extrato. 8: já veio no arquivo de retorno
INSERT INTO FIN.Baixa (ID_PARCELA, DT_PAGAMENTO, ID_CONTA, FORMA, VALOR_PRINCIPAL) SELECT ID_PARCELA, @Hoje, @K, 'PIX', 109 FROM @s WHERE SEQ = 9;
UPDATE COBR.Boleto SET SITUACAO = 'REGISTRADO' WHERE ID_BOLETO = (SELECT ID_BOLETO FROM @s WHERE SEQ = 9) AND SITUACAO <> 'REGISTRADO';
INSERT INTO COBR.Retorno (ID_CONVENIO, NUMERO, DT_GERACAO, HASH_SHA256) VALUES (@V, 7, @Hoje, REPLICATE('E', 64)); SET @RC = SCOPE_IDENTITY();
INSERT INTO COBR.Retorno_Item (ID_RETORNO, LINHA, MOVIMENTO, MOTIVOS, NOSSO_NUMERO, SEU_NUMERO, USO_EMPRESA, DT_VENCIMENTO, VALOR, PAGADOR_CPF_CNPJ, PAGADOR_NOME, TARIFA, ACRESCIMO, DESCONTO, ABATIMENTO, IOF, VALOR_PAGO, VALOR_LIQUIDO, OUTRAS_DESPESAS, OUTROS_CREDITOS,
       DT_OCORRENCIA, DT_CREDITO, PIX_URL, PIX_TXID, ID_BOLETO, ACAO, CODIGO, MENSAGEM, AVISO, MULTA, JUROS)
SELECT @RC, 3, '06', '', NN, '', '', VENC, VALOR, '', N'', 0, 0, 0, 0, 0, VALOR, VALOR, 0, 0, DATEADD(DAY, -1, @Hoje), DATEADD(DAY, 5, @Hoje), '', '', ID_BOLETO, 'PAGAR', '', N'Pago.', N'', 0, 0 FROM @s WHERE SEQ = 8;

---------------------------------------------------------------------
-- Hora da consulta
---------------------------------------------------------------------
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Dez;
INSERT @r SELECT N'API desligada (de fábrica): não consulta', N'0', COUNT(*) FROM @c;
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'COBR_API_LIGADA';
DECLARE @Cedo DATETIME2(0) = DATEADD(MINUTE, -181, @Dez), @Tarde DATETIME2(0) = DATEADD(MINUTE, 601, @Dez);
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Cedo;
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Tarde;
INSERT @r SELECT N'06h59 e 20h01: fora do horário', N'0', COUNT(*) FROM @c;
UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'COBR_API_PAGOS_MINUTOS';
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Dez;
INSERT @r SELECT N'0 minutos: não consulta', N'0', COUNT(*) FROM @c;
UPDATE SIS.Parametro SET VALOR = N'60' WHERE CHAVE = 'COBR_API_PAGOS_MINUTOS';
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Dez;
INSERT @r SELECT N'primeira consulta: 5 dias para trás, no simulador', CONCAT(@V, '|SIMULADOR|0999|11|12345|-5|0|'), CONCAT(ID_CONVENIO, '|', AMBIENTE, '|', COOPERATIVA, '|', POSTO, '|', BENEFICIARIO, '|', DATEDIFF(DAY, @Hoje, DIA_INICIAL), '|', DATEDIFF(DAY, @Hoje, DIA_FINAL), '|', DIRETOS) FROM @c;
SELECT @Req = ID_REQUISICAO FROM @c; DELETE @c;
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Dez;
INSERT @r SELECT N'já capturado: ninguém pega de novo', N'0', COUNT(*) FROM @c;

---------------------------------------------------------------------
-- Gravar
---------------------------------------------------------------------
SET @J = (SELECT x.NN AS nossoNumero, x.SEU AS seuNumero, x.TIPO AS tipo, x.PAGO AS pago, x.VALOR AS valor, x.VALOR + x.MULTA + x.JUROS AS valorPago, x.JUROS AS juros, x.MULTA AS multa, 0 AS desconto, 0 AS abatimento, x.CREDITO AS credito, x.DETALHE AS valorDetalhe,
                 x.VENC AS vencimento, '52998224725' AS documento, N'CLIENTE B7E' AS nome
          FROM (SELECT s.SEQ, s.NN, CONVERT(VARCHAR(15), s.ID_BOLETO) AS SEU, CASE s.SEQ WHEN 1 THEN N'PIX' ELSE N'COMPE' END AS TIPO, CASE s.SEQ WHEN 7 THEN DATEADD(DAY, -4, @Hoje) WHEN 8 THEN DATEADD(DAY, -1, @Hoje) ELSE @Hoje END AS PAGO, s.VALOR,
                       CASE s.SEQ WHEN 2 THEN 20 ELSE 0 END AS MULTA, CASE s.SEQ WHEN 2 THEN 3.33 ELSE 0 END AS JUROS,
                       CASE WHEN s.SEQ IN (6, 7) THEN NULL WHEN s.SEQ = 3 THEN DATEADD(DAY, 1, @Hoje) ELSE @Hoje END AS CREDITO, CASE s.SEQ WHEN 5 THEN 100.00 WHEN 1 THEN 101.00 END AS DETALHE, CASE s.SEQ WHEN 10 THEN DATEADD(DAY, 1, s.VENC) ELSE s.VENC END AS VENC
                FROM @s s WHERE s.SEQ <= 11
                UNION ALL SELECT 11.5, NN, '', N'COMPE', @Hoje, VALOR, 0, 0, @Hoje, NULL, VENC FROM @s WHERE SEQ = 11
                UNION ALL SELECT 13, '261000167', '116', N'REDE', @Hoje, 50, 1, 0.17, @Hoje, NULL, DATEADD(DAY, -10, @Hoje)) x ORDER BY x.SEQ FOR JSON PATH);
INSERT @n EXEC COBR.COBR_Api_Pagos_Novos @IdConvenio = @V, @Itens = @J;
INSERT @r SELECT N'novos para consultar no banco, sem repetir', N'12', COUNT(*) FROM @n; DELETE @n;
DECLARE @Outra UNIQUEIDENTIFIER = NEWID();
INSERT @g EXEC COBR.COBR_Api_Pagos_Gravar @IdConvenio = @V, @IdRequisicao = @Outra, @Itens = @J;
INSERT @r SELECT N'captura que não vale mais: não grava', N'0|0', CONCAT(CONVERT(INT, SUCESSO), '|', (SELECT COUNT(*) FROM COBR.Retorno WHERE ID_CONVENIO = @V AND ORIGEM = 'API')) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Api_Pagos_Gravar @IdConvenio = @V, @IdRequisicao = @Req, @Itens = @J;
INSERT @r SELECT N'contagem da gravação', N'1|12|5|1442.33|4|1|1', CONCAT(CONVERT(INT, SUCESSO), '|', QTD_NOVOS, '|', QTD_PAGOS, '|', VALOR_PAGOS, '|', QTD_CONFERIR, '|', QTD_DE_FORA, '|', QTD_ESPERA) FROM @g; DELETE @g;
INSERT @r SELECT N'o que fazer com cada um', N'1:PAGAR::PENDENTE,2:PAGAR::PENDENTE,3:PAGAR::PENDENTE,4:PAGAR::PENDENTE,5:CONFERIR:VALOR_NAO_FECHA:PENDENTE,7:CONFERIR:SEM_DATA:PENDENTE,8:INFORMAR:JA_FEITO:INFORMATIVO,9:INFORMAR:JA_BAIXADA:INFORMATIVO,10:CONFERIR:DADOS_NAO_BATEM:PENDENTE,11:PAGAR::PENDENTE,11:CONFERIR:PAGO_DUAS_VEZES:PENDENTE,0:DE_FORA::PENDENTE',
       STRING_AGG(CONCAT(ISNULL(b.PARCELA, 0), ':', i.ACAO, ':', i.CODIGO, ':', i.SITUACAO), ',') WITHIN GROUP (ORDER BY i.LINHA) FROM COBR.Retorno_Item i JOIN COBR.Retorno t ON t.ID_RETORNO = i.ID_RETORNO LEFT JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE t.ID_CONVENIO = @V AND t.ORIGEM = 'API';
INSERT @r SELECT N'um registro por dia, com nome e totais', CONCAT(N'1|consulta da API de ', CONVERT(NCHAR(10), @Hoje, 103), N'|12|2143.50'), CONCAT(COUNT(*), '|', MAX(NOME), '|', MAX(QTD_TITULOS), '|', MAX(VALOR_PAGO)) FROM COBR.Retorno WHERE ID_CONVENIO = @V AND ORIGEM = 'API';
INSERT @r SELECT N'nada mudou no contas a receber ainda; só o já recebido encerra', N'9', STRING_AGG(PARCELA, ',') WITHIN GROUP (ORDER BY PARCELA) FROM COBR.Boleto WHERE ID_CONVENIO = @V AND SITUACAO = 'LIQUIDADO';
INSERT @r SELECT N'boleto de fora: multa e juros do banco, sem dividir de novo', N'1.00|0.17|', CONCAT(f.MULTA, '|', f.JUROS, '|', f.CODIGO) FROM COBR.Retorno_Item i CROSS APPLY COBR.fn_COBR_Retorno_De_Fora_Item(i.ID_RETORNO_ITEM, @Hoje) f JOIN COBR.Retorno t ON t.ID_RETORNO = i.ID_RETORNO WHERE t.ID_CONVENIO = @V AND i.ACAO = 'DE_FORA';
INSERT @r SELECT N'pago com crédito futuro aparece no boleto', N'S', CASE WHEN MAX(p.TEXTO) LIKE N'O banco já informou o pagamento.%' THEN 'S' END FROM @s s CROSS APPLY COBR.fn_COBR_Boleto_Pago_Pendente(s.ID_BOLETO) p WHERE s.SEQ = 3;

INSERT @g EXEC COBR.COBR_Api_Pagos_Gravar @IdConvenio = @V, @IdRequisicao = @Req, @Itens = @J;
INSERT @r SELECT N'a mesma lista de novo: nada entra em dobro', N'0|1|12', CONCAT(QTD_NOVOS, '|', QTD_ESPERA, '|', (SELECT COUNT(*) FROM COBR.Retorno_Item i JOIN COBR.Retorno t ON t.ID_RETORNO = i.ID_RETORNO WHERE t.ID_CONVENIO = @V AND t.ORIGEM = 'API')) FROM @g; DELETE @g;
INSERT @n EXEC COBR.COBR_Api_Pagos_Novos @IdConvenio = @V, @Itens = @J;
INSERT @r SELECT N'só o que espera o crédito é consultado de novo', (SELECT NN FROM @s WHERE SEQ = 6), STRING_AGG(NN, ',') FROM @n; DELETE @n;

---------------------------------------------------------------------
-- Baixa
---------------------------------------------------------------------
EXEC COBR.COBR_Retorno_Credito_Processar;
INSERT @r SELECT N'baixados: na data do crédito, com multa e juros', N'1:101.00:0.00:0.00,2:1023.33:20.00:3.33,4:104.00:0.00:0.00,11:111.00:0.00:0.00', STRING_AGG(CONCAT(p.NUMERO, ':', b.VALOR_LIQUIDO, ':', b.MULTA, ':', b.JUROS), ',') WITHIN GROUP (ORDER BY p.NUMERO)
FROM FIN.Baixa b JOIN FIN.Parcela p ON p.ID_PARCELA = b.ID_PARCELA WHERE p.ID_LANCAMENTO = @L AND b.FORMA = 'BOLETO' AND b.DT_PAGAMENTO = @Hoje;
INSERT @r SELECT N'boletos encerrados, também o que tinha a baixa pedida', N'1,2,4,9,11', STRING_AGG(PARCELA, ',') WITHIN GROUP (ORDER BY PARCELA) FROM COBR.Boleto WHERE ID_CONVENIO = @V AND SITUACAO = 'LIQUIDADO';
INSERT @r SELECT N'pedido de baixa que esperava foi cancelado', N'CANCELADO', p.STATUS FROM COBR.Api_Pedido p JOIN @s s ON s.ID_BOLETO = p.ID_BOLETO WHERE s.SEQ = 4 AND p.TIPO = 'BAIXAR';
INSERT @r SELECT N'motivo no boleto diz de onde veio', N'S', CASE WHEN MOTIVO_SITUACAO LIKE N'Consulta da API de %: Pago em %' THEN 'S' ELSE MOTIVO_SITUACAO END FROM COBR.Boleto WHERE ID_BOLETO = (SELECT ID_BOLETO FROM @s WHERE SEQ = 1);
INSERT @r SELECT N'crédito de amanhã continua esperando', N'PENDENTE|REGISTRADO', CONCAT(i.SITUACAO, '|', b.SITUACAO) FROM COBR.Retorno_Item i JOIN COBR.Boleto b ON b.ID_BOLETO = i.ID_BOLETO WHERE b.ID_BOLETO = (SELECT ID_BOLETO FROM @s WHERE SEQ = 3);
INSERT @r SELECT N'o arquivo de retorno do mesmo pagamento não vira pago em dobro', N'INFORMAR|JA_FEITO', CONCAT(f.ACAO, '|', f.CODIGO) FROM @s s CROSS APPLY COBR.fn_COBR_Retorno_Pagamento(s.ID_BOLETO, @K, 'CNAB', 0, 101, 0, 0, 101, 101, @Hoje, @Hoje, 1, @Hoje, 3) f WHERE s.SEQ = 1;
INSERT @r SELECT N'outro valor é outro pagamento: conferir', N'CONFERIR|PAGO_DUAS_VEZES', CONCAT(f.ACAO, '|', f.CODIGO) FROM @s s CROSS APPLY COBR.fn_COBR_Retorno_Pagamento(s.ID_BOLETO, @K, 'CNAB', 0, 101, 2, 0, 103, 103, DATEADD(DAY, 20, @Hoje), DATEADD(DAY, 20, @Hoje), 1, @Hoje, 3) f WHERE s.SEQ = 1;

---------------------------------------------------------------------
-- Fim da consulta, falhas e boleto que a lista não trouxe
---------------------------------------------------------------------
INSERT @f EXEC COBR.COBR_Api_Pagos_Concluir @IdConvenio = @V, @IdRequisicao = @Outra, @Resultado = 'OK', @Agora = @Dez;
INSERT @r SELECT N'fim de outra captura não vale', N'0', CONVERT(INT, SUCESSO) FROM @f; DELETE @f;
INSERT @f EXEC COBR.COBR_Api_Pagos_Concluir @IdConvenio = @V, @IdRequisicao = @Req, @Resultado = 'OK', @Agora = @Dez;
INSERT @r SELECT N'deu certo: próxima em 60 minutos', N'60|0|0', CONCAT(DATEDIFF(MINUTE, @Dez, DT_PROXIMA), '|', FALHAS, '|', DATEDIFF(DAY, @Hoje, DIA_CERTO)) FROM COBR.Api_Pagos WHERE ID_CONVENIO = @V; DELETE @f;
UPDATE COBR.Api_Pagos SET DT_PROXIMA = '20000101', DIA_CERTO = DATEADD(DAY, -12, @Hoje) WHERE ID_CONVENIO = @V;
INSERT INTO COBR.Api_Pedido (ID_BOLETO, TIPO, STATUS) SELECT ID_BOLETO, 'BAIXAR', 'CONCLUIDO' FROM @s WHERE SEQ = 12;
INSERT INTO COBR.Api_Pedido_Log (ID_API_PEDIDO, TENTATIVA, ACAO, RESULTADO, DT_CRIACAO) VALUES (SCOPE_IDENTITY(), 1, 'CONSULTAR', 'LIQUIDADO', DATEADD(DAY, -5, @Dez));
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Dez;
INSERT @r SELECT N'parado 12 dias: volta 12 dias; e traz o pago que a lista não mostrou', CONCAT('-12|', (SELECT NN FROM @s WHERE SEQ = 12)), CONCAT(DATEDIFF(DAY, @Hoje, DIA_INICIAL), '|', DIRETOS) FROM @c;
SELECT @Req = ID_REQUISICAO FROM @c; DELETE @c;
SET @J = (SELECT NN AS nossoNumero, DATEADD(DAY, -5, @Hoje) AS pago, VALOR AS valor, VALOR AS valorPago, @Hoje AS credito, VALOR AS valorDetalhe, VENC AS vencimento, CAST(1 AS BIT) AS direto FROM @s WHERE SEQ = 12 FOR JSON PATH);
INSERT @g EXEC COBR.COBR_Api_Pagos_Gravar @IdConvenio = @V, @IdRequisicao = @Req, @Itens = @J;
INSERT @g EXEC COBR.COBR_Api_Pagos_Gravar @IdConvenio = @V, @IdRequisicao = @Req, @Itens = @J;
INSERT @r SELECT N'pago direto entra uma vez só', N'1', SUM(QTD_NOVOS) FROM @g; DELETE @g;
INSERT @f EXEC COBR.COBR_Api_Pagos_Concluir @IdConvenio = @V, @IdRequisicao = @Req, @Resultado = 'INCERTO', @Mensagem = N'Sem resposta', @Agora = @Dez;
INSERT @f EXEC COBR.COBR_Api_Pagos_Concluir @IdConvenio = @V, @IdRequisicao = @Req, @Resultado = 'INCERTO', @Mensagem = N'Sem resposta', @Agora = @Dez;
INSERT @r SELECT N'duas falhas: espera 20 minutos, sem e-mail, e não perde o dia certo', N'20|2|-12|0', CONCAT(DATEDIFF(MINUTE, @Dez, DT_PROXIMA), '|', FALHAS, '|', DATEDIFF(DAY, @Hoje, DIA_CERTO), '|', (SELECT COUNT(*) FROM SIS.Email_Fila WHERE ID_EMAIL > @Mail AND TIPO = 'BOLETO_API')) FROM COBR.Api_Pagos WHERE ID_CONVENIO = @V;
INSERT @f EXEC COBR.COBR_Api_Pagos_Concluir @IdConvenio = @V, @IdRequisicao = @Req, @Resultado = 'INCERTO', @Mensagem = N'Sem resposta', @Agora = @Dez;
INSERT @f EXEC COBR.COBR_Api_Pagos_Concluir @IdConvenio = @V, @IdRequisicao = @Req, @Resultado = 'INCERTO', @Mensagem = N'Sem resposta', @Agora = @Dez;
INSERT @r SELECT N'na terceira, um e-mail no dia', N'1', COUNT(*) FROM SIS.Email_Fila WHERE ID_EMAIL > @Mail AND TIPO = 'BOLETO_API' AND ASSUNTO LIKE N'%Falha ao consultar boletos pagos%';
INSERT @f EXEC COBR.COBR_Api_Pagos_Concluir @IdConvenio = @V, @IdRequisicao = @Req, @Resultado = 'SEM_LOGIN', @Mensagem = N'Chave', @Agora = @Dez;
INSERT @r SELECT N'login recusado: 10 minutos e o aviso do login', N'10|4|1', CONCAT(DATEDIFF(MINUTE, @Dez, DT_PROXIMA), '|', FALHAS, '|', (SELECT COUNT(*) FROM SIS.Email_Fila WHERE ID_EMAIL > @Mail AND TIPO = 'BOLETO_API' AND ASSUNTO LIKE N'%Login no Sicredi%')) FROM COBR.Api_Pagos WHERE ID_CONVENIO = @V;
-- voltou para o CNAB 240: continua enquanto houver boleto da API valendo
UPDATE COBR.Convenio SET CANAL = 'CNAB240' WHERE ID_CONVENIO = @V; UPDATE COBR.Api_Pagos SET DT_PROXIMA = '20000101' WHERE ID_CONVENIO = @V; DELETE @c;
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Dez;
INSERT @r SELECT N'de volta ao CNAB 240, com boleto da API valendo: ainda consulta', N'1', COUNT(*) FROM @c; DELETE @c;
UPDATE COBR.Boleto SET SITUACAO = 'CANCELADO' WHERE ID_CONVENIO = @V AND SITUACAO = 'REGISTRADO'; UPDATE COBR.Api_Pagos SET DT_PROXIMA = '20000101' WHERE ID_CONVENIO = @V;
INSERT @c EXEC COBR.COBR_Api_Pagos_Capturar @Agora = @Dez;
INSERT @r SELECT N'sem nenhum: para', N'0', COUNT(*) FROM @c;

INSERT @r SELECT N'nenhum erro técnico registrado', N'', ISNULL(STRING_AGG(CONCAT(ROTINA, ':', MENSAGEM), '; '), N'') FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND (ROTINA LIKE N'%COBR%' OR ROTINA LIKE N'%FIN%');
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
