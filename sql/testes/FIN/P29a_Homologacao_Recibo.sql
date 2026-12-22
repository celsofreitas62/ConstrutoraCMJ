/*******************************************************************************
  Teste       : P29a - recibo de recebimento (banco)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(120), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(600));

-- 1) valor por extenso
INSERT @r (CASO, ESPERADO, OBTIDO)
SELECT N'extenso ' + CONVERT(NVARCHAR(30), v.V), v.E, SIS.fn_SIS_Valor_Extenso(v.V)
FROM (VALUES (CAST(0 AS DECIMAL(18,2)), N'zero reais'), (0.01, N'um centavo'), (0.50, N'cinquenta centavos'), (1, N'um real'), (1.01, N'um real e um centavo'),
             (2, N'dois reais'), (16, N'dezesseis reais'), (21, N'vinte e um reais'), (100, N'cem reais'), (101, N'cento e um reais'), (999.99, N'novecentos e noventa e nove reais e noventa e nove centavos'),
             (1000, N'mil reais'), (1100, N'mil e cem reais'), (1005, N'mil e cinco reais'), (2500, N'dois mil e quinhentos reais'),
             (1234.56, N'mil duzentos e trinta e quatro reais e cinquenta e seis centavos'),
             (65931.98, N'sessenta e cinco mil novecentos e trinta e um reais e noventa e oito centavos'),
             (100000, N'cem mil reais'), (1000000, N'um milhão de reais'), (2000000.10, N'dois milhões de reais e dez centavos'), (1000001, N'um milhão e um reais'),
             (1200000, N'um milhão e duzentos mil reais'), (1234567, N'um milhão, duzentos e trinta e quatro mil quinhentos e sessenta e sete reais'),
             (3000000000, N'três bilhões de reais'), (-1, N''), (NULL, N'')) v (V, E);

-- 2) recibo
DECLARE @c TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), AVISO NVARCHAR(400), ID_RECIBO BIGINT, NUMERO VARCHAR(20), VIA INT, DT_EMISSAO DATE, DT_PAGAMENTO DATE, FORMA VARCHAR(12),
                  VALOR DECIMAL(18,2), VALOR_EXTENSO NVARCHAR(600), ID_EMPRESA INT, EMPRESA_NOME NVARCHAR(150), EMPRESA_CNPJ VARCHAR(20), EMPRESA_ENDERECO NVARCHAR(400), CIDADE NVARCHAR(70),
                  ID_PESSOA INT, PESSOA_NOME NVARCHAR(150), PESSOA_CPF_CNPJ VARCHAR(20), RESSALVA NVARCHAR(1000), ASSINANTE NVARCHAR(150), CHEQUE_TEXTO NVARCHAR(400), ITENS NVARCHAR(MAX),
                  EMAIL_PARA NVARCHAR(2000), EMAIL_ASSUNTO NVARCHAR(400), EMAIL_TEXTO NVARCHAR(4000));   -- P29d
DECLARE @b TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_MOVIMENTO BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @e TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD_BAIXAS INT, VALOR DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1), @A NVARCHAR(4) = CONVERT(NVARCHAR(4), YEAR(SYSDATETIME()));
DECLARE @E1 INT, @E2 INT, @K INT, @C1 INT, @C2 INT, @L1 BIGINT, @L2 BIGINT, @L3 BIGINT, @L4 BIGINT, @L5 BIGINT, @LP BIGINT,
        @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @P4 BIGINT, @P5 BIGINT, @P6 BIGINT, @PP BIGINT, @J NVARCHAR(MAX), @B1 BIGINT, @B2 BIGINT, @B3 BIGINT, @B4 BIGINT, @B5 BIGINT, @B6 BIGINT, @BP BIGINT, @R1 BIGINT, @Lote BIGINT;
DECLARE @Conf NVARCHAR(400) = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO';

INSERT @r SELECT N'parâmetros 194 a 196', N'3', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Parametro WHERE CHAVE LIKE 'FIN[_]RECIBO[_]%' AND NUMERO BETWEEN 194 AND 196;

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_BAIXA_MOVIMENTO_POR_PARCELA';
UPDATE SIS.Parametro SET VALOR = N'Só as parcelas acima.' WHERE CHAVE = 'FIN_RECIBO_RESSALVA';
UPDATE SIS.Parametro SET VALOR = N'Sujeito à compensação.' WHERE CHAVE = 'FIN_RECIBO_CHEQUE_TEXTO';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, CIDADE, UF) VALUES (N'Empresa P29 Um Ltda', '11222333000181', N'Poços de Caldas', 'MG'); SET @E1 = SCOPE_IDENTITY();
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ) VALUES (N'Empresa P29 Dois Ltda', '45723174000110'); SET @E2 = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO) VALUES (@E1, N'Caixa P29', 'CAIXA'); SET @K = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Cliente P29 A', '52998224725', 1, 1); SET @C1 = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CLIENTE, FORNECEDOR, ATIVO) VALUES ('F', N'Cliente P29 B', 1, 1, 1); SET @C2 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, DOCUMENTO) VALUES ('R', @E1, @C1, @Hoje, @Mes, 300, N'Apto 101', N'CT 1'); SET @L1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L1, 1, 2, @Hoje, 100); SET @P1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L1, 2, 2, DATEADD(DAY, 30, @Hoje), 200); SET @P2 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E1, @C2, @Hoje, @Mes, 50, N'Sala 2'); SET @L2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L2, 1, 1, @Hoje, 50); SET @P3 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E1, @C1, @Hoje, @Mes, 1000, N'Cheque'); SET @L3 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L3, 1, 1, @Hoje, 1000); SET @P4 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO, INTEGRACAO) VALUES ('R', @E1, @C1, @Hoje, @Mes, 10, N'Só contábil', 'SO_CONTABIL'); SET @L4 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L4, 1, 1, @Hoje, 10); SET @P5 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E2, @C1, @Hoje, @Mes, 70, N'Outra empresa'); SET @L5 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L5, 1, 1, @Hoje, 70); SET @P6 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('P', @E1, @C2, @Hoje, @Mes, 5, N'A pagar'); SET @LP = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 1, 1, @Hoje, 5); SET @PP = SCOPE_IDENTITY();

-- um recebimento só: 2 parcelas do cliente A (a 2ª parcial, a 1ª com juros), 1 do cliente B e 1 da outra empresa
SET @J = CONCAT(N'[{"idParcela":', @P1, N',"principal":100,"juros":3.5,"desconto":1},{"idParcela":', @P2, N',"principal":150},{"idParcela":', @P3, N',"principal":50},{"idParcela":', @P6, N',"principal":70}]');
INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'preparo: baixa em lote', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @b; SELECT @Lote = ID_LOTE FROM @b; DELETE @b;
SELECT @B1 = MAX(CASE WHEN ID_PARCELA = @P1 THEN ID_BAIXA END), @B2 = MAX(CASE WHEN ID_PARCELA = @P2 THEN ID_BAIXA END), @B3 = MAX(CASE WHEN ID_PARCELA = @P3 THEN ID_BAIXA END), @B6 = MAX(CASE WHEN ID_PARCELA = @P6 THEN ID_BAIXA END) FROM FIN.Baixa WHERE ID_LOTE = @Lote;

INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B1, @SomenteConferir = 1;
INSERT @r SELECT N'conferência: sem número, 2 parcelas, nada gravado', N'1||1|252.50|2|0', CONCAT(SUCESSO, '|', NUMERO, '|', VIA, '|', VALOR, '|', (SELECT COUNT(*) FROM OPENJSON(ITENS)), '|', (SELECT COUNT(*) FROM FIN.Recibo WHERE ID_EMPRESA = @E1)) FROM @c; DELETE @c;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B2;
INSERT @r SELECT N'emissão: nº 1, valor recebido, por extenso', N'1|000001/' + @A + N'|1|252.50|duzentos e cinquenta e dois reais e cinquenta centavos', CONCAT(SUCESSO, '|', NUMERO, '|', VIA, '|', VALOR, '|', VALOR_EXTENSO) FROM @c;
INSERT @r SELECT N'dados: empresa, cidade, cliente, CPF, ressalva', N'Empresa P29 Um Ltda|11.222.333/0001-81|Poços de Caldas/MG|Cliente P29 A|529.982.247-25|Só as parcelas acima.|', CONCAT(EMPRESA_NOME, '|', EMPRESA_CNPJ, '|', CIDADE, '|', PESSOA_NOME, '|', PESSOA_CPF_CNPJ, '|', RESSALVA, '|', CHEQUE_TEXTO, AVISO) FROM @c;
INSERT @r SELECT N'itens: juros, desconto e parcial', N'1/2 100.00 3.50 1.00 102.50 false;2/2 150.00 0.00 0.00 150.00 true',
       (SELECT STRING_AGG(CONCAT(j.parcela, '/', j.qtdParcelas, ' ', j.principal, ' ', j.acrescimo, ' ', j.desconto, ' ', j.recebido, ' ', j.parcial), ';')
        FROM @c c CROSS APPLY OPENJSON(c.ITENS) WITH (parcela INT, qtdParcelas INT, principal DECIMAL(18,2), acrescimo DECIMAL(18,2), desconto DECIMAL(18,2), recebido DECIMAL(18,2), parcial NVARCHAR(5)) j);
SELECT @R1 = ID_RECIBO FROM @c; DELETE @c;

UPDATE CAD.Pessoa SET NOME = N'Nome mudado' WHERE ID_PESSOA = @C1;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B1, @Acao = 'ENVIAR';
INSERT @r SELECT N'2ª via: mesmo número e dados do dia da emissão', N'000001/' + @A + N'|2|Cliente P29 A|252.50|2', CONCAT(NUMERO, '|', VIA, '|', PESSOA_NOME, '|', VALOR, '|', (SELECT COUNT(*) FROM OPENJSON(ITENS))) FROM @c; DELETE @c;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B3;
INSERT @r SELECT N'outro cliente do mesmo lote: recibo dele, nº 2', N'000002/' + @A + N'|50.00|Cliente P29 B', CONCAT(NUMERO, '|', VALOR, '|', PESSOA_NOME) FROM @c; DELETE @c;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B6;
INSERT @r SELECT N'outra empresa: sequência própria e aviso da cidade', N'000001/' + @A + N'|70.00|S', CONCAT(NUMERO, '|', VALOR, '|', CASE WHEN AVISO LIKE N'Falta a cidade%' THEN 'S' ELSE AVISO END) FROM @c; DELETE @c;

-- parceiro corrigido depois da emissão
UPDATE FIN.Lancamento SET ID_PESSOA = @C1 WHERE ID_LANCAMENTO = @L2;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B3;
INSERT @r SELECT N'cliente corrigido: cancela o nº 2 e sai o nº 3', N'000003/' + @A + N'|1|50.00|Nome mudado|CANCELADO', CONCAT(NUMERO, '|', VIA, '|', VALOR, '|', PESSOA_NOME, '|', (SELECT SITUACAO FROM FIN.Recibo WHERE ID_EMPRESA = @E1 AND NUMERO = 2)) FROM @c; DELETE @c;

-- estorno de uma das duas parcelas
INSERT @e EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Geral, @IdBaixa = @B1, @Motivo = N'teste P29';
INSERT @r SELECT N'estorno: recibo cancelado com motivo', N'1|CANCELADO|Baixa estornada.', CONCAT((SELECT SUCESSO FROM @e), '|', SITUACAO, '|', MOTIVO_CANCELAMENTO) FROM FIN.Recibo WHERE ID_RECIBO = @R1;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B1;
INSERT @r SELECT N'baixa estornada: recusa', N'0|Este recebimento foi estornado: não tem recibo.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @c; DELETE @c;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B2;
INSERT @r SELECT N'a que sobrou ganha recibo novo; número não volta', N'000004/' + @A + N'|1|150.00', CONCAT(NUMERO, '|', VIA, '|', VALOR) FROM @c; DELETE @c;
INSERT @r SELECT N'estorno não mexe nos outros recibos', N'2', CAST(COUNT(*) AS NVARCHAR(5)) FROM FIN.Recibo WHERE ID_EMPRESA = @E1 AND SITUACAO = 'EMITIDO';

-- cheque
SET @J = CONCAT(N'[{"idParcela":', @P4, N',"principal":1000}]');
INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'CHEQUE', @Itens = @J, @AvisosConfirmados = @Conf; SELECT @B4 = ID FROM @b; DELETE @b;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B4;
INSERT @r SELECT N'cheque não compensado: aviso', N'CHEQUE|Sujeito à compensação.|mil reais', CONCAT(FORMA, '|', CHEQUE_TEXTO, '|', VALOR_EXTENSO) FROM @c; DELETE @c;
UPDATE FIN.Baixa SET COMPENSADO = 1, DT_COMPENSACAO = @Hoje WHERE ID_BAIXA = @B4;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B4;
INSERT @r SELECT N'cheque compensado: 2ª via sem o aviso', N'2|', CONCAT(VIA, '|', CHEQUE_TEXTO) FROM @c; DELETE @c;

-- recusas
SET @J = CONCAT(N'[{"idParcela":', @P5, N',"principal":10}]');
INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @Conf; SELECT @B5 = ID FROM @b; DELETE @b;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B5;
INSERT @r SELECT N'só contábil: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Lançamento só contábil%' THEN 'S' ELSE MENSAGEM END) FROM @c; DELETE @c;
SET @J = CONCAT(N'[{"idParcela":', @PP, N',"principal":5}]');
INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @Conf; SELECT @BP = ID FROM @b; DELETE @b;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @BP;
INSERT @r SELECT N'conta a pagar: recusa', N'0|O recibo é só para contas a receber.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @c; DELETE @c;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = -1, @IdBaixa = @B4;
INSERT @r SELECT N'sem permissão: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Você não tem permissão%' THEN 'S' ELSE MENSAGEM END) FROM @c; DELETE @c;
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
