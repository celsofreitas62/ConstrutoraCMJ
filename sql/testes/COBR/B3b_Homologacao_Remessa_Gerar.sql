/*******************************************************************************
  Teste       : B3b - boleto Sicredi, remessa CNAB 240: geração do arquivo e conferidor
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. Não deixa nada gravado (a última prova desfaz tudo).
  Depois      : python testes/remessa/conferir_remessa.py na saída deste teste (leitor à parte,
                que não usa nada do banco).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(160), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(600));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, NUMERO INT, ARQUIVO VARCHAR(12), QTD_ENTRADAS INT, QTD_BAIXAS INT, VALOR_ENTRADAS DECIMAL(18,2), HOMOLOGACAO BIT);
DECLARE @j TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @b TABLE (SEQ INT PRIMARY KEY, SITUACAO VARCHAR(12), HOMOLOGACAO BIT, VENC INT, HIBRIDO BIT, MULTA DECIMAL(9,4), JUROS DECIMAL(9,4), ESPECIE VARCHAR(3), ACEITE BIT, VALOR DECIMAL(18,2), DOC VARCHAR(14), NOME NVARCHAR(150), ENDERECO NVARCHAR(250), CIDADE NVARCHAR(60), ID_BOLETO BIGINT);
DECLARE @x TABLE (CASO NVARCHAR(160), CONTEUDO VARCHAR(MAX), PROCURA NVARCHAR(100));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @E INT, @K INT, @V INT, @C INT, @R1 BIGINT, @R2 BIGINT, @R3 BIGINT, @M1 BIGINT, @T VARCHAR(MAX), @L INT, @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
DECLARE @Nome VARCHAR(9) = '12345' + SUBSTRING('123456789OND', MONTH(@Hoje), 1) + RIGHT('0' + CONVERT(VARCHAR(2), DAY(@Hoje)), 2) + '.', @LogAntes BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Construções e Incorporações B3b Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B3b', 'CORRENTE', @Banco, '12.345', '6'); SET @K = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO, CHAVE_PIX) VALUES (@K, '0999', '11', '12345', 'DESLIGADO', 'DMI', @Hoje, '123e4567-e89b-12d3-a456-426614174000'); SET @V = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente B3b', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();

-- recusas
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = -1, @IdConvenio = @V;
INSERT @r SELECT N'sem permissão', N'0|Você não tem permissão para enviar boletos ao banco.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'convênio desligado', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'O convênio está desligado%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
UPDATE COBR.Convenio SET SITUACAO = 'PRODUCAO' WHERE ID_CONVENIO = @V;
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'nada para enviar', N'0|Não há nada para enviar ao banco: veja a prévia.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @g; DELETE @g;
INSERT @j EXEC COBR.COBR_Remessa_Numero_Ajustar @IdUsuario = @Geral, @IdConvenio = @V, @UltimoNumero = 50;

-- boletos: cada variação do arquivo
INSERT @b (SEQ, SITUACAO, HOMOLOGACAO, VENC, HIBRIDO, MULTA, JUROS, ESPECIE, ACEITE, VALOR, DOC, NOME, ENDERECO, CIDADE) VALUES
 (1, 'EMITIDO',      0, 10, 1, 2,    1,    'DMI', 0, 1234.56,     '52998224725',    N'Ana Conceição', N'Rua Dois, 20', N'Poços de Caldas'),
 (2, 'EMITIDO',      0,  0, 0, 0,    0,    'DSI', 1, 0.01,        '11222333000181', N'Bruno & Cia Ltda', N'Av. João Pinheiro, 1º andar', N'São Paulo'),
 (3, 'EMITIDO',      0, 31, 1, 0,    1.25, 'NP',  0, 99999999.99, '52998224725',    N'Maria Aparecida da Conceição Gonçalves de Albuquerque', N'Avenida Presidente Juscelino Kubitschek de Oliveira, 1200, Apto 101', N'São João da Boa Vista'),
 (4, 'EMITIDO',      0, 10, 0, 10.4, 0,    'RC',  0, 65931.98,    '52998224725',    N'Davi', N'Rua Dois, 20', N'Andradas'),
 (5, 'EMITIDO',      0, 10, 1, 2,    1,    'ND',  0, 100,         '52998224725',    N'Eva', N'Rua Dois, 20', N'Andradas'),
 (6, 'EMITIDO',      0, 10, 0, 2,    1,    'OS',  0, 100,         '52998224725',    N'Flavio', N'Rua Dois, 20', N'Andradas'),
 (7, 'EMITIDO',      0, -1, 1, 2,    1,    'DMI', 0, 100,         '52998224725',    N'Vencido', N'Rua Dois, 20', N'Andradas'),
 (8, 'EMITIDO',      1, 10, 1, 2,    1,    'DMI', 0, 300,         '52998224725',    N'Homologação', N'Rua Dois, 20', N'Andradas'),
 (9, 'BAIXA_PEDIDA', 0, -30, 1, 2,   1,    'DMI', 0, 500,         '52998224725',    N'Baixa', N'Rua Dois, 20', N'Andradas'),
 (10, 'EMITIDO',     0, 10, 1, 2,    1,    'DMI', 0, 100,         '12ABC34501DE35', N'CNPJ com letras', N'Rua Dois, 20', N'Andradas');
INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, SITUACAO, NOSSO_NUMERO, PARCELA, QTD_PARCELAS, DT_EMISSAO, DT_VENCIMENTO, VALOR, HIBRIDO,
       MULTA_PERC, JUROS_MES_PERC, ESPECIE, ACEITE, COOPERATIVA, POSTO, BENEFICIARIO, BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF,
       CODIGO_BARRAS, LINHA_DIGITAVEL)
SELECT @V, -9100 - b.SEQ, -1, @E, @C, 'CNAB240', b.HOMOLOGACAO, b.SITUACAO, n.NN, b.SEQ, 10, DATEADD(DAY, -40, @Hoje), n.D, b.VALOR, b.HIBRIDO,
       b.MULTA, b.JUROS, b.ESPECIE, b.ACEITE, '0999', '11', '12345', N'Empresa B3b', '11222333000181', N'Rua Um, 10', b.NOME, b.DOC, b.ENDERECO, '37701004', b.CIDADE, 'MG', c.CODIGO_BARRAS, c.LINHA_DIGITAVEL
FROM @b b
CROSS APPLY (SELECT COBR.fn_COBR_Nosso_Numero('0999', '11', '12345', YEAR(@Hoje), 2, b.SEQ) AS NN, DATEADD(DAY, b.VENC, @Hoje) AS D) n
CROSS APPLY COBR.fn_COBR_Boleto_Codigo(n.NN, '0999', '11', '12345', b.VALOR, n.D) c;
UPDATE b SET b.ID_BOLETO = x.ID_BOLETO FROM @b b JOIN COBR.Boleto x ON x.ID_CONVENIO = @V AND x.ID_PARCELA = -9100 - b.SEQ;

-- a prévia que a pessoa viu mudou
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V, @QtdEntradas = 5, @QtdBaixas = 1, @ValorEntradas = 1;
INSERT @r SELECT N'lista mudou desde a prévia: recusa e não gasta número', N'0|A lista mudou desde a prévia: confira de novo antes de gerar.|50|0', CONCAT(SUCESSO, '|', MENSAGEM, '|', (SELECT ULTIMO_NUMERO FROM COBR.Remessa_Numero WHERE ID_CONVENIO = @V AND HOMOLOGACAO = 0), '|', (SELECT COUNT(*) FROM COBR.Remessa WHERE ID_CONVENIO = @V)) FROM @g; DELETE @g;

-- geração
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V, @QtdEntradas = 6, @QtdBaixas = 1, @ValorEntradas = 100067366.54;
SELECT @R1 = ID FROM @g;
INSERT @r SELECT N'gera: número, nome do arquivo, quantidades e valor', CONCAT(N'1|51|', @Nome, '001|6|1|100067366.54|0'), CONCAT(SUCESSO, '|', NUMERO, '|', ARQUIVO, '|', QTD_ENTRADAS, '|', QTD_BAIXAS, '|', VALOR_ENTRADAS, '|', HOMOLOGACAO) FROM @g;
INSERT @r SELECT N'mensagem', CONCAT(N'Remessa nº 51 gerada (', @Nome, N'001): 6 boletos novos e 1 pedido de baixa. Falta enviar pelo Sicredi Internet.'), MENSAGEM FROM @g; DELETE @g;
INSERT @r SELECT N'só os que foram viram ENVIADO', N'1:ENVIADO,2:ENVIADO,3:ENVIADO,4:ENVIADO,5:ENVIADO,6:ENVIADO,7:EMITIDO,8:EMITIDO,9:BAIXA_PEDIDA,10:EMITIDO', (SELECT STRING_AGG(CONCAT(b.SEQ, ':', x.SITUACAO), ',') WITHIN GROUP (ORDER BY b.SEQ) FROM @b b JOIN COBR.Boleto x ON x.ID_BOLETO = b.ID_BOLETO);
INSERT @r SELECT N'linha do tempo diz a remessa', CONCAT(N'Remessa nº 51 (', @Nome, N'001).'), h.MOTIVO FROM COBR.Boleto_Historico h JOIN @b b ON b.ID_BOLETO = h.ID_BOLETO WHERE b.SEQ = 1 AND h.SITUACAO_DEPOIS = 'ENVIADO';
INSERT @r SELECT N'CNPJ com letras fica de fora', N'DOCUMENTO_LETRAS', f.CODIGO FROM COBR.fn_COBR_Remessa_Boletos(@V, 0, @Hoje) f JOIN @b b ON b.ID_BOLETO = f.ID_BOLETO WHERE b.SEQ = 10;

-- arquivo: 4 linhas fixas; 1 e 5 PQRY, 2 PQ, 3 PQY, 4 e 6 PQR, baixa PQ = 21 detalhes
SELECT @T = CONTEUDO, @L = QTD_LINHAS FROM COBR.Remessa_Arquivo WHERE ID_REMESSA = @R1;
INSERT @r SELECT N'25 linhas de 240 com fim de linha', N'25|6050', CONCAT(@L, '|', DATALENGTH(@T));
INSERT @r SELECT N'código de conferência (SHA-256) bate', N'S', CASE WHEN HASH_SHA256 = CONVERT(CHAR(64), HASHBYTES('SHA2_256', CONTEUDO), 2) THEN 'S' ELSE 'N' END FROM COBR.Remessa_Arquivo WHERE ID_REMESSA = @R1;
INSERT @r SELECT N'conferidor aprova', N'0', CONVERT(NVARCHAR(10), COUNT(*)) FROM COBR.fn_COBR_Remessa_Conferir(@T, @R1);

-- o conferidor pega cada estrago (uma troca por vez)
DECLARE @P1 INT = 2 * 242;   -- começo da linha 3 (segmento P do primeiro boleto)
INSERT @x SELECT N'arquivo vazio', '', N'Tamanho%';
INSERT @x SELECT N'uma letra a menos', LEFT(@T, 6049), N'Tamanho%';
INSERT @x SELECT N'linha tirada do meio', STUFF(@T, @P1 + 1, 242, ''), N'Sequência%';
INSERT @x SELECT N'duas linhas trocadas', STUFF(STUFF(@T, @P1 + 1, 242, SUBSTRING(@T, @P1 + 243, 242)), @P1 + 243, 242, SUBSTRING(@T, @P1 + 1, 242)), N'Sequência%';
INSERT @x SELECT N'acento', STUFF(@T, @P1 + 242 + 34, 1, CHAR(199)), N'Fim de linha%';
INSERT @x SELECT N'número da remessa', STUFF(@T, 158, 6, '000050'), N'Cabeçalho%';
INSERT @x SELECT N'conta da empresa no lote', STUFF(@T, 242 + 71, 1, '9'), N'Cabeçalho%';
INSERT @x SELECT N'valor', STUFF(@T, @P1 + 100, 1, '9'), N'Título%';
INSERT @x SELECT N'letra no valor', STUFF(@T, @P1 + 100, 1, 'X'), N'Título%';
INSERT @x SELECT N'espaço em campo numérico', STUFF(@T, @P1 + 86, 1, ' '), N'Letra ou espaço%';
INSERT @x SELECT N'vencimento', STUFF(@T, @P1 + 78, 8, '01012030'), N'Título%';
INSERT @x SELECT N'nosso número', STUFF(@T, @P1 + 38, 9, '262999999'), N'Título%';
INSERT @x SELECT N'entrada virou baixa', STUFF(@T, @P1 + 16, 2, '02'), N'Boleto da remessa%';
INSERT @x SELECT N'protesto ligado', STUFF(@T, @P1 + 221, 3, '105'), N'Título%';
INSERT @x SELECT N'juros', STUFF(@T, @P1 + 141, 1, '1'), N'Título%';
INSERT @x SELECT N'CPF do cliente', STUFF(@T, @P1 + 242 + 33, 1, '9'), N'Dados do cliente%';
INSERT @x SELECT N'multa', STUFF(@T, @P1 + 484 + 89, 1, '9'), N'Multa%';
INSERT @x SELECT N'chave PIX', STUFF(@T, @P1 + 726 + 82, 1, '9'), N'Chave PIX%';
INSERT @x SELECT N'quantidade no fim', STUFF(@T, 24 * 242 + 24, 6, '000024'), N'Quantidade%';
INSERT @r SELECT N'conferidor pega: ' + x.CASO, N'S', CASE WHEN EXISTS (SELECT 1 FROM COBR.fn_COBR_Remessa_Conferir(x.CONTEUDO, @R1) f WHERE f.PROBLEMA LIKE x.PROCURA) THEN 'S'
              ELSE ISNULL((SELECT STRING_AGG(f.PROBLEMA, '; ') FROM COBR.fn_COBR_Remessa_Conferir(x.CONTEUDO, @R1) f), N'passou') END FROM @x x;

-- de novo: nada repete; boleto novo vai na próxima
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V;
INSERT @r SELECT N'gerar de novo: nada para enviar, número igual', N'0|51', CONCAT(SUCESSO, '|', (SELECT ULTIMO_NUMERO FROM COBR.Remessa_Numero WHERE ID_CONVENIO = @V AND HOMOLOGACAO = 0)) FROM @g; DELETE @g;
UPDATE COBR.Boleto SET PAGADOR_CPF_CNPJ = '52998224725' WHERE ID_BOLETO = (SELECT ID_BOLETO FROM @b WHERE SEQ = 10);
UPDATE COBR.Boleto SET SITUACAO = 'BAIXA_PEDIDA' WHERE ID_BOLETO = (SELECT ID_BOLETO FROM @b WHERE SEQ = 1);
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V;
SELECT @R2 = ID FROM @g;
INSERT @r SELECT N'segunda do dia: 52, extensão 002; baixa do nº 1 espera o envio da entrada', CONCAT(N'1|52|', @Nome, '002|1|0'), CONCAT(SUCESSO, '|', NUMERO, '|', ARQUIVO, '|', QTD_ENTRADAS, '|', QTD_BAIXAS) FROM @g; DELETE @g;
UPDATE COBR.Remessa SET SITUACAO = 'ENVIADA', DT_ENVIO = SYSDATETIME(), USUARIO_ENVIO = N'teste' WHERE ID_REMESSA = @R1;
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V;
SELECT @M1 = ID FROM @g;
INSERT @r SELECT N'entrada enviada: remessa só com a baixa, 6 linhas', CONCAT(N'1|53|0|1|0.00|6|', @Nome, '003'), CONCAT(SUCESSO, '|', NUMERO, '|', QTD_ENTRADAS, '|', QTD_BAIXAS, '|', VALOR_ENTRADAS, '|', (SELECT QTD_LINHAS FROM COBR.Remessa_Arquivo WHERE ID_REMESSA = @M1), '|', ARQUIVO) FROM @g; DELETE @g;

-- homologação: arquivo e numeração próprios
UPDATE COBR.Convenio SET SITUACAO = 'HOMOLOGACAO' WHERE ID_CONVENIO = @V;
INSERT @g EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V;
SELECT @R3 = ID FROM @g;
INSERT @r SELECT N'homologação: nº 1, só o boleto de homologação, extensão não repete no dia', CONCAT(N'1|1|', @Nome, '004|1|0|300.00|1'), CONCAT(SUCESSO, '|', NUMERO, '|', ARQUIVO, '|', QTD_ENTRADAS, '|', QTD_BAIXAS, '|', VALOR_ENTRADAS, '|', HOMOLOGACAO) FROM @g; DELETE @g;
UPDATE COBR.Convenio SET SITUACAO = 'PRODUCAO' WHERE ID_CONVENIO = @V;
INSERT @r SELECT N'todo boleto numa remessa só por instrução', N'0', CONVERT(NVARCHAR(10), COUNT(*)) FROM (SELECT i.ID_BOLETO FROM COBR.Remessa_Item i JOIN @b b ON b.ID_BOLETO = i.ID_BOLETO GROUP BY i.ID_BOLETO, i.MOVIMENTO HAVING COUNT(*) > 1) d;

-- para o leitor à parte
SELECT CONCAT('@@', r.NUMERO, CASE r.HOMOLOGACAO WHEN 1 THEN 'H' ELSE '' END, '[', SUBSTRING(a.CONTEUDO, (n.N - 1) * 242 + 1, 240), ']') AS LINHA_DO_ARQUIVO
FROM COBR.Remessa_Arquivo a JOIN COBR.Remessa r ON r.ID_REMESSA = a.ID_REMESSA
CROSS APPLY (SELECT TOP (a.QTD_LINHAS) CONVERT(INT, ROW_NUMBER() OVER (ORDER BY (SELECT NULL))) AS N FROM sys.all_columns) n
WHERE a.ID_REMESSA IN (@R1, @R2, @M1, @R3) ORDER BY a.ID_REMESSA, n.N;
SELECT CONCAT('##', b.SEQ, '|', x.ID_BOLETO, '|', x.NOSSO_NUMERO, '|', x.LINHA_DIGITAVEL, '|', FORMAT(x.DT_VENCIMENTO, 'ddMMyyyy'), '|', x.VALOR, '|', x.MULTA_PERC, '|', x.JUROS_MES_PERC, '|', x.HIBRIDO, '|', x.ESPECIE) AS BOLETO FROM @b b JOIN COBR.Boleto x ON x.ID_BOLETO = b.ID_BOLETO ORDER BY b.SEQ;

-- a última: boleto com código de barras de outro valor. A conferência reprova e a procedure desfaz tudo (inclusive a transação deste teste)
UPDATE COBR.Boleto SET SITUACAO = 'EMITIDO', VALOR = VALOR + 1, DT_VENCIMENTO = DATEADD(DAY, 20, @Hoje) WHERE ID_BOLETO = (SELECT ID_BOLETO FROM @b WHERE SEQ = 7);
BEGIN TRY EXEC COBR.COBR_Remessa_Gerar @IdUsuario = @Geral, @IdConvenio = @V; END TRY BEGIN CATCH PRINT 'esperado: a procedure desfez a transacao do teste'; END CATCH;
INSERT @r SELECT N'arquivo reprovado: nada fica gravado', N'0|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM COBR.Convenio WHERE ID_CONVENIO = @V));
INSERT @r SELECT N'arquivo reprovado: o motivo vai para o registro de erros', N'Conferir o arquivo|Remessa reprovada na conferência, linha 3: Título', (SELECT TOP 1 CONCAT(ETAPA, '|', LEFT(MENSAGEM, 49)) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @LogAntes AND ROTINA = N'[COBR].[COBR_Remessa_Gerar]' ORDER BY ID_LOG_ERRO DESC);
IF @@TRANCOUNT > 0 ROLLBACK;
DELETE FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @LogAntes AND ROTINA = N'[COBR].[COBR_Remessa_Gerar]' AND MENSAGEM LIKE N'Remessa reprovada na conferência, linha 3:%';

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
