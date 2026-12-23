/*******************************************************************************
  Teste       : B3c - boleto Sicredi, remessa CNAB 240: baixar, "Já enviei", desfazer e lembrete
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(600));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, NUMERO INT, ARQUIVO VARCHAR(12), QTD_ENTRADAS INT, QTD_BAIXAS INT, VALOR_ENTRADAS DECIMAL(18,2), HOMOLOGACAO BIT);
DECLARE @a TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ARQUIVO VARCHAR(12), CONTEUDO VARCHAR(MAX), HASH_SHA256 VARCHAR(64));
DECLARE @j TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);
DECLARE @l TABLE (ORDEM INT IDENTITY(1,1), ID_REMESSA BIGINT, ID_CONVENIO INT, ID_EMPRESA INT, EMPRESA NVARCHAR(200), HOMOLOGACAO BIT, NUMERO INT, ARQUIVO VARCHAR(12), SITUACAO VARCHAR(12), MOTIVO_SITUACAO NVARCHAR(400),
       QTD_ENTRADAS INT, QTD_BAIXAS INT, VALOR_ENTRADAS DECIMAL(18,2), DT_CRIACAO DATETIME2(0), USUARIO_CRIACAO NVARCHAR(100), DT_ENVIO DATETIME2(0), USUARIO_ENVIO NVARCHAR(100), QTD_DOWNLOADS INT, DT_ULTIMO_DOWNLOAD DATETIME2(0),
       LEMBRETE NVARCHAR(400), ATRASADA BIT, PODE_BAIXAR_ARQUIVO BIT, PODE_MARCAR BIT, MOTIVO_MARCAR NVARCHAR(400), PODE_DESFAZER BIT, MOTIVO_DESFAZER NVARCHAR(400), QTD_TOTAL INT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @E INT, @K INT, @V INT, @C INT, @R1 BIGINT, @R2 BIGINT, @R3 BIGINT, @H BIGINT, @T VARCHAR(MAX), @N INT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');

INSERT @r SELECT N'parâmetro 201 com 19:30', N'201|19:30', CONCAT(NUMERO, '|', VALOR_PADRAO) FROM SIS.Parametro WHERE CHAVE = 'COBR_REMESSA_HORA_LIMITE';

BEGIN TRAN;
UPDATE SIS.Parametro SET VALOR = N'19:30' WHERE CHAVE = 'COBR_REMESSA_HORA_LIMITE';
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Construções e Incorporações B3c Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B3c', 'CORRENTE', @Banco, '12.345', '6'); SET @K = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente B3c', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, CHAVE_PIX) VALUES (@K, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje, '123e4567-e89b-12d3-a456-426614174000'); SET @V = SCOPE_IDENTITY();
INSERT @j EXEC COBR.COBR_Remessa_Numero_Ajustar @IdUsuario = @Geral, @IdConvenio = @V, @UltimoNumero = 50; DELETE @j;

-- 1 a 3: novos; 4: registrado no banco, com baixa pedida; 5: homologação; 6: novo, só na segunda remessa
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, HIBRIDO,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF,
       CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -9200 - s.SEQ, -1, @E, @C, 'CNAB240', s.H, s.SITUACAO, n.NN, s.SEQ, 6, @Hoje, n.D, 100, 1, 2, 1, 'DMI', '0999', '11', '12345', N'Empresa B3c', '11222333000181', N'Rua Um, 10', N'Cliente B3c', '52998224725', N'Rua Dois, 20',
       '37701004', N'Andradas', 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM (VALUES (1, 'EMITIDO', 0), (2, 'EMITIDO', 0), (3, 'EMITIDO', 0), (4, 'BAIXA_PEDIDA', 0), (5, 'EMITIDO', 1), (6, 'CANCELADO', 0)) s (SEQ, SITUACAO, H)
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 2, s.SEQ) AS NN, DATEADD(DAY, 30, @Hoje) AS D) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', 100, n.D) c;

INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V, @QtdEntradas = 3, @QtdBaixas = 1, @ValorEntradas = 300; SELECT @R1 = ID FROM @g; DELETE @g;
SELECT @T = CONTEUDO FROM COBR.Remessa_Arquivo WHERE ID_REMESSA = @R1;

-- recusas
INSERT @a EXEC COBR.COBR_Remessa_Arquivo_Obter @IdUsuario = -1, @IdRemessa = @R1;
INSERT @r SELECT N'baixar sem permissão: não entrega nada', N'0|Você não tem permissão para enviar boletos ao banco.|0', CONCAT(SUCESSO, '|', MENSAGEM, '|', DATALENGTH(CONTEUDO)) FROM @a; DELETE @a;
INSERT @j EXEC COBR.COBR_Remessa_Enviada_Gravar @IdUsuario = -1, @IdRemessa = @R1;
INSERT @j EXEC COBR.COBR_Remessa_Desfazer @IdUsuario = -1, @IdRemessa = @R1, @Motivo = N'teste do B3c';
INSERT @r SELECT N'marcar e desfazer sem permissão', N'0|2', CONCAT(SUM(CONVERT(INT, SUCESSO)), '|', SUM(CASE WHEN MENSAGEM LIKE N'Você não tem permissão%' THEN 1 ELSE 0 END)) FROM @j; DELETE @j;
INSERT @j EXEC COBR.COBR_Remessa_Enviada_Gravar @IdUsuario = @Geral, @IdRemessa = -1;
INSERT @j EXEC COBR.COBR_Remessa_Desfazer @IdUsuario = @Geral, @IdRemessa = -1, @Motivo = N'teste do B3c';
INSERT @r SELECT N'remessa que não existe', N'0|2', CONCAT(SUM(CONVERT(INT, SUCESSO)), '|', SUM(CASE WHEN MENSAGEM = N'Remessa não encontrada.' THEN 1 ELSE 0 END)) FROM @j; DELETE @j;
INSERT @j EXEC COBR.COBR_Remessa_Enviada_Gravar @IdUsuario = @Geral, @IdRemessa = @R1;
INSERT @r SELECT N'"Já enviei" sem ter baixado o arquivo', N'0|O arquivo ainda não foi baixado: baixe, envie pelo Sicredi Internet e depois marque.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @j; DELETE @j;
INSERT @j EXEC COBR.COBR_Remessa_Desfazer @IdUsuario = @Geral, @IdRemessa = @R1, @Motivo = N' abc ';
INSERT @r SELECT N'desfazer sem motivo', N'0|Informe o motivo (pelo menos 5 letras).', CONCAT(SUCESSO, '|', MENSAGEM) FROM @j; DELETE @j;

-- baixar: sempre o mesmo arquivo
INSERT @a EXEC COBR.COBR_Remessa_Arquivo_Obter @IdUsuario = @Geral, @IdRemessa = @R1;
INSERT @a EXEC COBR.COBR_Remessa_Arquivo_Obter @IdUsuario = @Geral, @IdRemessa = @R1;
INSERT @r SELECT N'baixar duas vezes: idêntico ao gerado, sem aviso, com registro', N'2|2|2|2', CONCAT(SUM(CONVERT(INT, SUCESSO)), '|', SUM(CASE WHEN CONTEUDO = @T AND DATALENGTH(CONTEUDO) = DATALENGTH(@T) THEN 1 ELSE 0 END), '|', SUM(CASE WHEN MENSAGEM = N'' THEN 1 ELSE 0 END),
       '|', (SELECT COUNT(*) FROM COBR.Remessa_Download WHERE ID_REMESSA = @R1)) FROM @a; DELETE @a;

-- desfazer: boleto 2 já tinha virado pedido de baixa; boleto 3 já foi encerrado
UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_CONVENIO = @V AND PARCELA = 2;
UPDATE COBR.Boleto SET SITUACAO = 'LIQUIDADO'    WHERE ID_CONVENIO = @V AND PARCELA = 3;
INSERT @j EXEC COBR.COBR_Remessa_Desfazer @IdUsuario = @Geral, @IdRemessa = @R1, @Motivo = N'teste do B3c';
INSERT @r SELECT N'desfazer: mensagem com o arquivo a apagar', CONCAT(N'1|Remessa nº 51 desfeita. Prontos para a próxima: 1 boleto novo e 1 pedido de baixa. Cancelados, porque a baixa já estava pedida: 1. Apague o arquivo ', (SELECT ARQUIVO FROM COBR.Remessa WHERE ID_REMESSA = @R1), N' que foi baixado: ele não vale mais.'), CONCAT(SUCESSO, '|', MENSAGEM) FROM @j; DELETE @j;
INSERT @r SELECT N'cada boleto no lugar certo', N'1:EMITIDO,2:CANCELADO,3:LIQUIDADO,4:BAIXA_PEDIDA,5:EMITIDO,6:CANCELADO', STRING_AGG(CONCAT(PARCELA, ':', SITUACAO), ',') WITHIN GROUP (ORDER BY PARCELA) FROM COBR.Boleto WHERE ID_CONVENIO = @V;
INSERT @r SELECT N'número devolvido, itens soltos, motivo guardado', N'50|0|DESFEITA|teste do B3c', CONCAT((SELECT ULTIMO_NUMERO FROM COBR.Remessa_Numero WHERE ID_CONVENIO = @V AND HOMOLOGACAO = 0), '|', (SELECT COUNT(*) FROM COBR.Remessa_Item WHERE ID_REMESSA = @R1 AND ATIVO = 1), '|', SITUACAO, '|', MOTIVO_SITUACAO) FROM COBR.Remessa WHERE ID_REMESSA = @R1;
INSERT @r SELECT N'linha do tempo do boleto', N'S', CASE WHEN h.MOTIVO LIKE N'Remessa nº 51 (%) desfeita: teste do B3c' THEN 'S' ELSE h.MOTIVO END FROM COBR.Boleto_Historico h JOIN COBR.Boleto b ON b.ID_BOLETO = h.ID_BOLETO WHERE b.ID_CONVENIO = @V AND b.PARCELA = 1 AND h.SITUACAO_ANTES = 'ENVIADO';
INSERT @a EXEC COBR.COBR_Remessa_Arquivo_Obter @IdUsuario = @Geral, @IdRemessa = @R1;
INSERT @r SELECT N'arquivo de remessa desfeita não sai', N'0|Esta remessa foi desfeita: o arquivo não vale mais.|0', CONCAT(SUCESSO, '|', MENSAGEM, '|', DATALENGTH(CONTEUDO)) FROM @a; DELETE @a;
INSERT @j EXEC COBR.COBR_Remessa_Enviada_Gravar @IdUsuario = @Geral, @IdRemessa = @R1;
INSERT @j EXEC COBR.COBR_Remessa_Desfazer @IdUsuario = @Geral, @IdRemessa = @R1, @Motivo = N'teste do B3c';
INSERT @r SELECT N'desfeita: não marca nem desfaz de novo', N'0|2', CONCAT(SUM(CONVERT(INT, SUCESSO)), '|', SUM(CASE WHEN MENSAGEM LIKE N'Esta remessa % desfeita%' THEN 1 ELSE 0 END)) FROM @j; DELETE @j;

-- gerar de novo: mesmo número, outra extensão; depois a segunda, para a ordem
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V; SELECT @R2 = ID FROM @g;
INSERT @r SELECT N'gerar de novo: nº 51 outra vez, extensão 002, o boleto e a baixa', N'1|51|.002|1|1', CONCAT(SUCESSO, '|', NUMERO, '|', RIGHT(ARQUIVO, 4), '|', QTD_ENTRADAS, '|', QTD_BAIXAS) FROM @g; DELETE @g;
UPDATE COBR.Boleto SET SITUACAO = 'EMITIDO' WHERE ID_CONVENIO = @V AND PARCELA = 6;
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V; SELECT @R3 = ID, @N = NUMERO FROM @g; DELETE @g;
INSERT @j EXEC COBR.COBR_Remessa_Desfazer @IdUsuario = @Geral, @IdRemessa = @R2, @Motivo = N'teste do B3c';
INSERT @r SELECT N'desfazer: só a última', N'0|Só a última remessa pode ser desfeita: desfaça antes a nº 52.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @j; DELETE @j;
INSERT @a EXEC COBR.COBR_Remessa_Arquivo_Obter @IdUsuario = @Geral, @IdRemessa = @R3; DELETE @a;
INSERT @j EXEC COBR.COBR_Remessa_Enviada_Gravar @IdUsuario = @Geral, @IdRemessa = @R3;
INSERT @r SELECT N'"Já enviei" fora de ordem', N'0|Marque antes a remessa nº 51: o Sicredi exige os arquivos em ordem.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @j; DELETE @j;

INSERT @l EXEC COBR.COBR_Remessa_Listar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'lista: da mais nova para a mais antiga', N'52:GERADA:1:0:1,51:GERADA:1:0:0,51:DESFEITA:0:0:0', STRING_AGG(CONCAT(NUMERO, ':', SITUACAO, ':', PODE_BAIXAR_ARQUIVO, ':', PODE_MARCAR, ':', PODE_DESFAZER), ',') WITHIN GROUP (ORDER BY ORDEM) FROM @l; DELETE @l;
INSERT @l EXEC COBR.COBR_Remessa_Listar @IdUsuario = @Geral, @IdConvenio = @V, @SoPendentes = 1;
INSERT @r SELECT N'lembrete: só as que faltam enviar, a mais antiga primeiro', N'51,52|2|2', CONCAT(STRING_AGG(CONVERT(VARCHAR(10), NUMERO), ',') WITHIN GROUP (ORDER BY ORDEM), '|', MAX(QTD_TOTAL), '|', SUM(CASE WHEN LEMBRETE LIKE N'Ainda não marcada como enviada. %' THEN 1 ELSE 0 END)) FROM @l; DELETE @l;

-- "Já enviei"
INSERT @a EXEC COBR.COBR_Remessa_Arquivo_Obter @IdUsuario = @Geral, @IdRemessa = @R2; DELETE @a;
INSERT @j EXEC COBR.COBR_Remessa_Enviada_Gravar @IdUsuario = @Geral, @IdRemessa = @R2;
INSERT @r SELECT N'"Já enviei"', N'1|Remessa nº 51 marcada como enviada. Falta o retorno do banco.|ENVIADA|S', CONCAT(j.SUCESSO, '|', j.MENSAGEM, '|', r.SITUACAO, '|', CASE WHEN r.DT_ENVIO IS NOT NULL AND r.USUARIO_ENVIO <> N'' THEN 'S' ELSE 'N' END) FROM @j j JOIN COBR.Remessa r ON r.ID_REMESSA = @R2; DELETE @j;
INSERT @j EXEC COBR.COBR_Remessa_Enviada_Gravar @IdUsuario = @Geral, @IdRemessa = @R2;
INSERT @j EXEC COBR.COBR_Remessa_Desfazer @IdUsuario = @Geral, @IdRemessa = @R2, @Motivo = N'teste do B3c';
INSERT @r SELECT N'enviada: não marca de novo nem desfaz', N'0|2', CONCAT(SUM(CONVERT(INT, SUCESSO)), '|', SUM(CASE WHEN MENSAGEM LIKE N'A remessa nº 51 já foi marcada como enviada em %' THEN 1 ELSE 0 END)) FROM @j; DELETE @j;
INSERT @a EXEC COBR.COBR_Remessa_Arquivo_Obter @IdUsuario = @Geral, @IdRemessa = @R2;
INSERT @r SELECT N'baixar a já enviada: sai com aviso', N'1|Esta remessa já foi enviada: não mande o arquivo de novo.|S', CONCAT(SUCESSO, '|', MENSAGEM, '|', CASE WHEN CONTEUDO = (SELECT CONTEUDO FROM COBR.Remessa_Arquivo WHERE ID_REMESSA = @R2) THEN 'S' ELSE 'N' END) FROM @a; DELETE @a;

-- travas do desfazer que não são da ordem
UPDATE COBR.Remessa_Numero SET ULTIMO_NUMERO = 60 WHERE ID_CONVENIO = @V AND HOMOLOGACAO = 0;
INSERT @r SELECT N'numeração ajustada depois', N'A numeração das remessas foi ajustada depois desta: não dá para desfazer.', MOTIVO_DESFAZER FROM COBR.fn_COBR_Remessa_Regras(SYSDATETIME()) WHERE ID_REMESSA = @R3;
UPDATE COBR.Remessa_Numero SET ULTIMO_NUMERO = 52 WHERE ID_CONVENIO = @V AND HOMOLOGACAO = 0;
UPDATE COBR.Boleto SET SITUACAO = 'REGISTRADO' WHERE ID_CONVENIO = @V AND PARCELA = 6;
INSERT @r SELECT N'banco já respondeu', N'O banco já respondeu boletos desta remessa: ela foi enviada. Marque como enviada.', MOTIVO_DESFAZER FROM COBR.fn_COBR_Remessa_Regras(SYSDATETIME()) WHERE ID_REMESSA = @R3;
UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_CONVENIO = @V AND PARCELA = 6;
INSERT @r SELECT N'banco já respondeu, mesmo com a baixa pedida depois', N'O banco já respondeu boletos desta remessa: ela foi enviada. Marque como enviada.', MOTIVO_DESFAZER FROM COBR.fn_COBR_Remessa_Regras(SYSDATETIME()) WHERE ID_REMESSA = @R3;

-- lembrete com data marcada: quarta 23/12/2026; sexta 25 é Natal
UPDATE COBR.Remessa SET DT_ARQUIVO = '2026-12-23', DT_CRIACAO = '2026-12-23T10:00:00', SEQUENCIA_DIA = 900 WHERE ID_REMESSA = @R3;
INSERT @r SELECT N'lembrete: ' + v.CASO, v.ESPERADO, CONCAT(f.ATRASADA, '|', f.LEMBRETE)
FROM (VALUES (N'no dia, antes do limite', CAST('2026-12-23T19:30:00' AS DATETIME2(0)), N'0|Ainda não marcada como enviada. Envie pelo Sicredi Internet até as 19h30 para o banco processar hoje.'),
             (N'no dia, depois do limite', '2026-12-23T19:30:01', N'1|Ainda não marcada como enviada. Enviada agora, o banco só processa em 24/12/2026.'),
             (N'no feriado', '2026-12-25T09:00:00', N'1|Gerada em 23/12/2026 e ainda não marcada como enviada. Enviada agora, o banco só processa em 28/12/2026.')) v (CASO, AGORA, ESPERADO)
CROSS APPLY COBR.fn_COBR_Remessa_Regras(v.AGORA) f WHERE f.ID_REMESSA = @R3;
UPDATE COBR.Remessa SET DT_CRIACAO = '2026-12-23T20:00:00' WHERE ID_REMESSA = @R3;
INSERT @r SELECT N'gerada depois do limite: só atrasa no dia seguinte', N'0|1', CONCAT((SELECT CONVERT(INT, ATRASADA) FROM COBR.fn_COBR_Remessa_Regras('2026-12-23T20:05:00') WHERE ID_REMESSA = @R3), '|', (SELECT CONVERT(INT, ATRASADA) FROM COBR.fn_COBR_Remessa_Regras('2026-12-24T19:31:00') WHERE ID_REMESSA = @R3));
UPDATE SIS.Parametro SET VALOR = N'18:00' WHERE CHAVE = 'COBR_REMESSA_HORA_LIMITE';
INSERT @r SELECT N'o parâmetro muda o limite', N'S', CASE WHEN LEMBRETE LIKE N'%até as 18h00 %' THEN 'S' ELSE LEMBRETE END FROM COBR.fn_COBR_Remessa_Regras('2026-12-23T17:00:00') WHERE ID_REMESSA = @R3;
UPDATE SIS.Parametro SET VALOR = N'sem hora' WHERE CHAVE = 'COBR_REMESSA_HORA_LIMITE';
INSERT @r SELECT N'valor estranho no parâmetro vale 19h30', N'S', CASE WHEN LEMBRETE LIKE N'%até as 19h30 %' THEN 'S' ELSE LEMBRETE END FROM COBR.fn_COBR_Remessa_Regras('2026-12-23T17:00:00') WHERE ID_REMESSA = @R3;
UPDATE COBR.Boleto SET DT_VENCIMENTO = '2026-12-22' WHERE ID_CONVENIO = @V AND PARCELA = 6;
INSERT @r SELECT N'lembrete avisa boleto que venceu na espera', N'S', CASE WHEN LEMBRETE LIKE N'% Boletos novos que já venceram: 1. Se o arquivo não foi ao banco, desfaça a remessa.' THEN 'S' ELSE LEMBRETE END FROM COBR.fn_COBR_Remessa_Regras('2026-12-23T17:00:00') WHERE ID_REMESSA = @R3;

-- homologação: numeração própria, sem limite de horário; desliga o convênio e ainda dá para resolver
UPDATE COBR.Convenio SET SITUACAO = 'HOMOLOGACAO' WHERE ID_CONVENIO = @V;
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V; SELECT @H = ID FROM @g; DELETE @g;
INSERT @r SELECT N'homologação: lembrete próprio e não espera a de produção', N'0|Ainda não marcada como enviada. É arquivo de homologação: não vale como cobrança.|', CONCAT(ATRASADA, '|', LEMBRETE, '|', MOTIVO_DESFAZER) FROM COBR.fn_COBR_Remessa_Regras(SYSDATETIME()) WHERE ID_REMESSA = @H;
UPDATE COBR.Convenio SET SITUACAO = 'DESLIGADO' WHERE ID_CONVENIO = @V;
INSERT @j EXEC COBR.COBR_Remessa_Desfazer @IdUsuario = @Geral, @IdRemessa = @H, @Motivo = N'teste do B3c';
INSERT @r SELECT N'homologação: desfaz com o convênio desligado; produção não muda', N'1|0|52', CONCAT(SUCESSO, '|', (SELECT ULTIMO_NUMERO FROM COBR.Remessa_Numero WHERE ID_CONVENIO = @V AND HOMOLOGACAO = 1), '|', (SELECT ULTIMO_NUMERO FROM COBR.Remessa_Numero WHERE ID_CONVENIO = @V AND HOMOLOGACAO = 0)) FROM @j; DELETE @j;
INSERT @r SELECT N'nenhum erro técnico no caminho', N'1', CONVERT(NVARCHAR(10), @@TRANCOUNT);
IF @@TRANCOUNT > 0 ROLLBACK;

-- lista sem permissão (THROW 50001)
BEGIN TRY EXEC COBR.COBR_Remessa_Listar @IdUsuario = -1; INSERT @r VALUES (N'lista sem permissão', N'recusa', N'passou'); END TRY
BEGIN CATCH INSERT @r SELECT N'lista sem permissão', N'50001|Você não tem permissão para ver os boletos.', CONCAT(ERROR_NUMBER(), '|', ERROR_MESSAGE()); END CATCH;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
