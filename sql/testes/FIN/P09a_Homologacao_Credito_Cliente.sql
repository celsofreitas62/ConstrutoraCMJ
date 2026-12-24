/*******************************************************************************
  Teste       : P09a - pagamento a maior: gerar o crédito do cliente na baixa,
                usar, desfazer, estornar o recebimento, livro caixa, receitas,
                recibo, reajuste, corrigir parceiro e permissões
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0). Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(150), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(900));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @bx TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_MOVIMENTO BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @es TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD INT, VALOR DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @li TABLE (ID_CREDITO INT, DT DATE, VALOR DECIMAL(18,2), USADO DECIMAL(18,2), SALDO DECIMAL(18,2), QTD_USOS INT, SITUACAO VARCHAR(10), RELACAO VARCHAR(10), E INT, EMPRESA NVARCHAR(150), P INT, CLIENTE NVARCHAR(150), DOC VARCHAR(14),
                   L BIGINT, LO BIGINT, PO INT, QPO INT, H NVARCHAR(200), CENTRO NVARCHAR(150), CONTA NVARCHAR(150), FORMA VARCHAR(12), U NVARCHAR(100), DTC DATETIME2(0), PODE BIT, QTD INT);
DECLARE @us TABLE (ID INT, IC INT, DT DATE, VALOR DECIMAL(18,2), SITUACAO VARCHAR(10), IB BIGINT, IP BIGINT, L BIGINT, N INT, Q INT, V DATE, H NVARCHAR(200), U NVARCHAR(100), DTC DATETIME2(0), DD DATETIME2(0), UD NVARCHAR(100), PODE BIT);
DECLARE @pa TABLE (IP BIGINT, L BIGINT, N INT, Q INT, V DATE, VALOR DECIMAL(18,2), SALDO DECIMAL(18,2), DOC NVARCHAR(40), H NVARCHAR(200), CENTRO NVARCHAR(150), MOTIVO NVARCHAR(200));
DECLARE @rr TABLE (E INT, EMPRESA NVARCHAR(150), CNPJ VARCHAR(14), REG NVARCHAR(60), P INT, CLIENTE NVARCHAR(150), DOC VARCHAR(14), QP INT, QB INT, PARC DECIMAL(18,2), JM DECIMAL(18,2), TOTAL DECIMAL(18,2));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @SoVe INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'claude.sover');
DECLARE @Hoje DATE = SYSDATETIME(), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0), @Ontem DATE = DATEADD(DAY, -1, SYSDATETIME());
DECLARE @E INT, @E2 INT, @K INT, @C INT, @C2 INT, @CC INT, @CC2 INT, @PL INT, @PD INT, @L BIGINT, @L2 BIGINT, @LV BIGINT, @LP BIGINT, @J NVARCHAR(MAX), @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748'), @Ix INT = (SELECT ID_INDICE FROM CAD.Indice WHERE CODIGO = 'INCC-M');
DECLARE @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @P4 BIGINT, @PV BIGINT, @PO BIGINT, @Cr INT, @Cr2 INT, @B1 BIGINT, @BU BIGINT, @Mv BIGINT, @Ok BIT, @Msg NVARCHAR(400), @Pe BIT, @Av NVARCHAR(MAX), @Enc DECIMAL(18,2), @X INT, @Livro DECIMAL(18,2);
DECLARE @Conf NVARCHAR(400) = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO,DATA_CONFIRMAR,DUPLIC_VALOR,DUPLIC_DOCUMENTO,VENC_ANTES_EMISSAO,COMPETENCIA_DISTANTE,VALOR_FORA_PADRAO,TIPO_PARCEIRO,TIPO_CONTA', @ConfC NVARCHAR(400);
SET @ConfC = @Conf + N',CREDITO_GERAR';

INSERT @r SELECT N'tela FIN-0018 e parâmetro nº 230', N'FIN-0018|230|S', CONCAT((SELECT CODIGO_CURTO FROM SIS.Item WHERE CODIGO = 'FIN_CREDITO'), '|', NUMERO, '|', VALOR_PADRAO) FROM SIS.Parametro WHERE CHAVE = 'FIN_CREDITO_CLIENTE';

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('FIN_RECEBER', 'FIN_PAGAR', 'FIN_REAJUSTE', 'FIN_CREDITO', 'FIN_RECEITAS_RECEBIDAS');
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_CREDITO_CLIENTE';
UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'FIN_BAIXA_CARENCIA_DIAS';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, CIDADE, UF, LIVRO_CONTABIL) VALUES (N'Empresa P09 Ltda', '11222333000181', N'Poços de Caldas', 'MG', 1); SET @E = SCOPE_IDENTITY();
SET @E2 = (SELECT MIN(ID_EMPRESA) FROM CAD.Empresa WHERE ID_EMPRESA <> @E);
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi P09', 'CORRENTE', @Banco, '12345', '6'); SET @K = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, FORNECEDOR, ATIVO) VALUES ('F', N'Cliente P09', '52998224725', 1, 1, 1); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Outro P09', '11144477735', 1, 1); SET @C2 = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99809', 'OBRA', N'Obra P09', @E, 1); SET @CC = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99808', 'OBRA', N'Obra P09 outra', @E2, 1); SET @CC2 = SCOPE_IDENTITY();
SET @PL = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
SET @PD = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'DESPESA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
-- venda com 4 parcelas de 1.000; uma vencida; uma de outro cliente; uma de outra empresa; uma a pagar
SET @J = (SELECT CONVERT(VARCHAR(10), DATEADD(DAY, 30 * n.N, @Hoje), 23) AS vencimento, CAST(1000 AS DECIMAL(18,2)) AS valor FROM (VALUES (1), (2), (3), (4)) n (N) ORDER BY n.N FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @Tipo = 'R', @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 9', @ValorTotal = 4000, @Parcelas = @J, @AvisosConfirmados = @Conf;
SET @L = (SELECT ID FROM @g WHERE SUCESSO = 1); INSERT @r SELECT N'preparo: venda', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @g; DELETE @g;
SELECT @P1 = MAX(CASE WHEN NUMERO = 1 THEN ID_PARCELA END), @P2 = MAX(CASE WHEN NUMERO = 2 THEN ID_PARCELA END), @P3 = MAX(CASE WHEN NUMERO = 3 THEN ID_PARCELA END), @P4 = MAX(CASE WHEN NUMERO = 4 THEN ID_PARCELA END) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L;
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL) VALUES ('R', @E, @CC, @C, @PL, DATEADD(DAY, -90, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -90, @Hoje)), MONTH(DATEADD(DAY, -90, @Hoje)), 1), N'Vencida', 1000); SET @LV = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LV, 1, 1, DATEADD(DAY, -60, @Hoje), 1000); SET @PV = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL) VALUES ('R', @E, @CC, @C2, @PL, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1), N'De outro cliente', 1000); SET @L2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L2, 1, 1, DATEADD(DAY, 60, @Hoje), 1000); SET @PO = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL) VALUES ('P', @E, @CC, @C, @PD, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1), N'A pagar', 1000); SET @LP = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 1, 1, DATEADD(DAY, 60, @Hoje), 1000);

-- 1) Recusas ao gerar
SET @J = CONCAT('[{"idParcela":', @P1, ',"principal":1000,"credito":250},{"idParcela":', @P2, ',"principal":1000}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC;
INSERT @r SELECT N'duas parcelas com crédito: recusa', N'0|Para gerar crédito, receba uma parcela por vez.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @bx; DELETE @bx;
SET @J = CONCAT('[{"idParcela":', @P1, ',"principal":900,"credito":250}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC;
INSERT @r SELECT N'parcela não quitada: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Só há crédito quando a parcela fica quitada%' THEN 'S' ELSE MENSAGEM END) FROM @bx; DELETE @bx;
SET @J = CONCAT('[{"idParcela":', @P1, ',"principal":1000,"desconto":10,"credito":250}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC;
INSERT @r SELECT N'desconto com crédito: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Não dá para dar desconto%' THEN 'S' ELSE MENSAGEM END) FROM @bx; DELETE @bx;
SET @J = CONCAT('[{"idParcela":', @P1, ',"principal":1000,"credito":-1}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC;
INSERT @r SELECT N'crédito negativo: recusa', N'0', CONCAT(SUCESSO, CASE WHEN SUCESSO = 1 THEN MENSAGEM END) FROM @bx; DELETE @bx;
SET @J = CONCAT('[{"idParcela":', (SELECT ID_PARCELA FROM FIN.Parcela WHERE ID_LANCAMENTO = @LP), ',"principal":1000,"credito":250}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC;
INSERT @r SELECT N'conta a pagar: recusa', N'0|Crédito por pagamento a maior é só para contas a receber.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @bx; DELETE @bx;
SET @J = CONCAT('[{"idParcela":', @PV, ',"principal":1000,"credito":250}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC;
INSERT @r SELECT N'atraso sem juros e multa: recusa, encargos primeiro', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'A parcela está em atraso: o que sobra paga primeiro%' THEN 'S' ELSE MENSAGEM END) FROM @bx; DELETE @bx;
SELECT @Enc = s.JUROS + s.MULTA FROM FIN.fn_FIN_Baixa_Sugerir(@PV, @Hoje, NULL) s;
SET @J = (SELECT @PV AS idParcela, 1000 AS principal, s.JUROS AS juros, s.MULTA AS multa, 250 AS credito FROM FIN.fn_FIN_Baixa_Sugerir(@PV, @Hoje, NULL) s FOR JSON PATH);
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC, @SomenteConferir = 1;
INSERT @r SELECT N'atraso com os encargos do dia: pode', N'1|0|S', CONCAT(SUCESSO, '|', PENDENTE, CASE WHEN SUCESSO = 0 THEN MENSAGEM END, '|', CASE WHEN @Enc > 0 THEN 'S' END) FROM @bx; DELETE @bx;
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_CREDITO_CLIENTE';
SET @J = CONCAT('[{"idParcela":', @P1, ',"principal":1000,"credito":250}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC;
INSERT @r SELECT N'parâmetro desligado: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'O crédito do cliente está desligado%' THEN 'S' ELSE MENSAGEM END) FROM @bx; DELETE @bx;
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_CREDITO_CLIENTE';

-- 2) Gerar
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'sem confirmar a sobra: não grava, mostra o aviso', N'0|1|S|0', CONCAT(SUCESSO, '|', PENDENTE, '|', CASE WHEN AVISOS LIKE N'%CREDITO_GERAR%passa da parcela em 250,00%Cliente P09%' THEN 'S' ELSE AVISOS END, '|', (SELECT COUNT(*) FROM FIN.Baixa WHERE ID_PARCELA = @P1)) FROM @bx; DELETE @bx;
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @Documento = N'P09', @AvisosConfirmados = @ConfC;
SELECT @B1 = ID, @Mv = ID_MOVIMENTO FROM @bx; SET @Cr = (SELECT ID_CREDITO FROM FIN.Credito WHERE ID_BAIXA_ORIGEM = @B1);
INSERT @r SELECT N'confirmado: grava e diz o crédito', CONCAT(N'1|Recebimento gravado. Crédito nº ', @Cr, N' do cliente: 250,00.'), CONCAT(SUCESSO, '|', MENSAGEM) FROM @bx; DELETE @bx;
INSERT @r SELECT N'um movimento só, pelo total; parcela paga com o valor de sempre', N'1|1250.00|PAGA|1000.00|1000.00', CONCAT((SELECT COUNT(*) FROM BANCO.Movimento WHERE ID_CONTA = @K), '|', (SELECT VALOR FROM BANCO.Movimento WHERE ID_MOVIMENTO = @Mv), '|', SITUACAO, '|', VALOR, '|', VALOR_BAIXADO) FROM FIN.Parcela WHERE ID_PARCELA = @P1;
INSERT @r SELECT N'crédito num lançamento próprio, já pago, do mesmo cliente, empresa, obra e conta', N'250.00|250.00|ATIVO|CREDITO|PAGA|S',
       CONCAT(v.VALOR, '|', v.SALDO, '|', v.SITUACAO, '|', l.ORIGEM, '|', p.SITUACAO, '|', CASE WHEN l.ID_PESSOA = @C AND l.ID_EMPRESA = @E AND l.ID_CENTRO_CUSTO = @CC AND l.ID_PLANO_CONTA = @PL AND l.ID_ORIGEM = @L THEN 'S' END)
FROM FIN.vw_FIN_Credito v JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = v.ID_LANCAMENTO JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO WHERE v.ID_CREDITO = @Cr;
INSERT @r SELECT N'livro caixa: 1.250,00 no dia (integrado e real)', N'1250.00|1250.00', CONCAT((SELECT SUM(VALOR) FROM FIN.fn_FIN_Livro_Linhas(@E, @Hoje, 'INTEGRADOS', N'Caixa contábil', 1, 1)), '|', (SELECT SUM(VALOR) FROM FIN.fn_FIN_Livro_Linhas(@E, @Hoje, 'REAL', N'Caixa contábil', 1, 1)));
SET @X = YEAR(@Hoje); DECLARE @Mes TINYINT = MONTH(@Hoje);
INSERT @rr EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Ano = @X, @Mes = @Mes;
INSERT @r SELECT N'receitas recebidas: 1.250,00', N'1|1250.00', CONCAT(COUNT(*), '|', SUM(TOTAL)) FROM @rr; DELETE @rr;

-- 3) Usar
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @P4, @Valor = 100, @SomenteConferir = 1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @PendenteSaida = @Pe OUTPUT, @AvisosSaida = @Av OUTPUT;
INSERT @r SELECT N'prévia do uso: pode, nada gravado', N'1|0|0', CONCAT(@Ok, '|', @Pe, '|', (SELECT COUNT(*) FROM FIN.Credito_Uso WHERE ID_CREDITO = @Cr), CASE WHEN @Ok = 0 OR @Pe = 1 THEN @Msg + @Av END);
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @P4, @Valor = 251, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'mais que o saldo do crédito: recusa', N'0|O valor passa do saldo do crédito (250,00).', CONCAT(@Ok, '|', @Msg);
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @PO, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'parcela de outro cliente: recusa', N'0|O crédito é de outro cliente.', CONCAT(@Ok, '|', @Msg);
UPDATE FIN.Lancamento SET ID_PESSOA = @C, ID_EMPRESA = @E2, ID_CENTRO_CUSTO = @CC2 WHERE ID_LANCAMENTO = @L2;
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @PO, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'parcela de outra empresa: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'O crédito é de outra empresa%' THEN 'S' ELSE @Msg END);
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @P4, @DtUso = @Ontem, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'data antes do crédito: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'A data do uso não pode ser anterior%' THEN 'S' ELSE @Msg END);
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @P1, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'parcela já paga: recusa', N'0|Esta parcela não tem saldo em aberto.', CONCAT(@Ok, '|', @Msg);
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @P4, @Valor = 100, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdBaixaSaida = @BU OUTPUT, @AvisosSaida = @Av OUTPUT;
INSERT @r SELECT N'usar 100 na parcela 4', CONCAT(N'1|Crédito usado: 100,00 abatidos da parcela. Restam 150,00 no crédito nº ', @Cr, N'.'), CONCAT(@Ok, '|', @Msg, CASE WHEN @Ok = 0 THEN @Av END);
INSERT @r SELECT N'parcela 4 com 900 em aberto, sem movimento novo na conta', N'PARCIAL|900.00|1000.00|1', CONCAT(SITUACAO, '|', SALDO, '|', VALOR, '|', (SELECT COUNT(*) FROM BANCO.Movimento WHERE ID_CONTA = @K)) FROM FIN.Parcela WHERE ID_PARCELA = @P4;
INSERT @r SELECT N'livro caixa e saldo: o uso não entra de novo', N'1250.00|1250.00', CONCAT((SELECT SUM(VALOR) FROM FIN.fn_FIN_Livro_Linhas(@E, @Hoje, 'INTEGRADOS', N'Caixa contábil', 1, 1)), '|', (SELECT SUM(VALOR) FROM BANCO.Movimento WHERE ID_CONTA = @K));
INSERT @rr EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Ano = @X, @Mes = @Mes;
INSERT @r SELECT N'receitas recebidas depois do uso: continua 1.250,00', N'1250.00', CONCAT(SUM(TOTAL), '') FROM @rr; DELETE @rr;

-- 4) Reajuste: pelo valor cheio, o crédito abate do resultado (P48)
INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, SOFRE_REAJUSTE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS)
SELECT @P4, @Ix, DATEFROMPARTS(YEAR(DATEADD(MONTH, -3, @Hoje)), MONTH(DATEADD(MONTH, -3, @Hoje)), 1), 1000, 1000, 1, N'Mensal', 4, 4;
DECLARE @M1 DATE = DATEFROMPARTS(YEAR(DATEADD(MONTH, -1, @Hoje)), MONTH(DATEADD(MONTH, -1, @Hoje)), 1);
UPDATE FIN.Reajuste SET SITUACAO = 'DESFEITO' WHERE SITUACAO = 'APLICADO';
DELETE FROM CAD.Indice_Valor WHERE ID_INDICE = @Ix AND MES = @M1;
INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, NUMERO_INDICE, ORIGEM) VALUES (@Ix, @M1, 1010, 'OFICIAL');
EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = @M1, @IdEmpresa = @E, @SomenteConferir = 0, @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
INSERT @r SELECT N'reajuste de 1%: 1.010,00 menos o crédito de 100,00', N'1010.00|910.00', CONCAT(VALOR, '|', SALDO, CASE WHEN @Ok = 0 THEN @Msg END) FROM FIN.Parcela WHERE ID_PARCELA = @P4;

-- 5) Boleto valendo e boleto do site
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje);
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, VALOR, DT_VENCIMENTO, ATIVO) SELECT ID_PARCELA, @L, @E, NUMERO, VALOR, DT_VENCIMENTO, 1 FROM FIN.Parcela WHERE ID_PARCELA = @P3;
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @P3, @Valor = 50, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @PendenteSaida = @Pe OUTPUT, @AvisosSaida = @Av OUTPUT;
INSERT @r SELECT N'boleto do site: pede confirmação', N'0|1|S', CONCAT(@Ok, '|', @Pe, '|', CASE WHEN @Av LIKE N'%BOLETO_SITE%' THEN 'S' ELSE @Msg END);
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @P3, @Valor = 50, @AvisosConfirmados = N'BOLETO_SITE', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'boleto do site confirmado: usa', N'1|950.00', CONCAT(@Ok, CASE WHEN @Ok = 0 THEN @Msg END, '|', SALDO) FROM FIN.Parcela WHERE ID_PARCELA = @P3;

-- 6) Listas
INSERT @li EXEC FIN.FIN_Credito_Listar @IdUsuario = @Geral, @Busca = N'529.982.247-25';
INSERT @r SELECT N'lista: com saldo, achado pelo CPF', N'1|150.00|100.00|2|1', CONCAT(COUNT(*), '|', MAX(USADO), '|', MAX(SALDO), '|', MAX(QTD_USOS), '|', MAX(CAST(PODE AS INT))) FROM @li WHERE ID_CREDITO = @Cr; DELETE @li;
INSERT @li EXEC FIN.FIN_Credito_Listar @IdUsuario = @Geral, @IdLancamento = @L;
INSERT @r SELECT N'na ficha da venda: gerado nela', N'1|GERADO', CONCAT(COUNT(*), '|', MAX(RELACAO)) FROM @li; DELETE @li;
INSERT @li EXEC FIN.FIN_Credito_Listar @IdUsuario = @Geral, @IdLancamento = @LV;
INSERT @r SELECT N'na ficha de outra conta do cliente: disponível', N'1|DISPONIVEL', CONCAT(COUNT(*), '|', MAX(RELACAO)) FROM @li; DELETE @li;
INSERT @us EXEC FIN.FIN_Credito_Uso_Listar @IdUsuario = @Geral, @IdCredito = @Cr;
INSERT @r SELECT N'usos do crédito', N'2|150.00|2', CONCAT(COUNT(*), '|', SUM(VALOR), '|', SUM(CAST(PODE AS INT))) FROM @us; DELETE @us;
INSERT @pa EXEC FIN.FIN_Credito_Parcela_Listar @IdUsuario = @Geral, @IdCredito = @Cr;
INSERT @r SELECT N'parcelas que podem receber: as 4 em aberto do cliente nesta empresa', N'4|0|0', CONCAT(COUNT(*), '|', SUM(CASE WHEN L = @L2 THEN 1 ELSE 0 END), '|', SUM(CASE WHEN MOTIVO <> N'' THEN 1 ELSE 0 END)) FROM @pa; DELETE @pa;

-- 7) Estornos
INSERT @es EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Geral, @IdBaixa = @B1, @Motivo = N'teste P09';
INSERT @r SELECT N'estornar o recebimento com crédito usado: recusa e diz onde', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'O crédito nº ' + CONVERT(NVARCHAR(10), @Cr) + N' deste recebimento já foi usado (100,00, lançamento nº ' + CONVERT(NVARCHAR(20), @L) + N')%' THEN 'S' ELSE MENSAGEM END) FROM @es; DELETE @es;
INSERT @g EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @C2, @Motivo = N'teste P09';
INSERT @r SELECT N'corrigir parceiro com crédito usado: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'O crédito nº % já foi usado%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @es EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Geral, @IdBaixa = @BU, @Motivo = N'teste P09';
INSERT @r SELECT N'desfazer o uso: volta para o crédito e a parcela reabre', N'1|DESFEITO|200.00|1010.00', CONCAT((SELECT SUCESSO FROM @es), (SELECT CASE WHEN SUCESSO = 0 THEN MENSAGEM END FROM @es), '|', (SELECT SITUACAO FROM FIN.Credito_Uso WHERE ID_BAIXA = @BU), '|', (SELECT SALDO FROM FIN.vw_FIN_Credito WHERE ID_CREDITO = @Cr), '|', (SELECT SALDO FROM FIN.Parcela WHERE ID_PARCELA = @P4)); DELETE @es;
SET @BU = (SELECT ID_BAIXA FROM FIN.Credito_Uso WHERE ID_PARCELA = @P3);
INSERT @es EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Geral, @IdBaixa = @BU, @Motivo = N'teste P09'; DELETE @es;
INSERT @g EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @C2, @Motivo = N'teste P09';
INSERT @r SELECT N'corrigir parceiro sem uso: o crédito acompanha', N'1|S', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM END, '|', (SELECT CASE WHEN ID_PESSOA = @C2 THEN 'S' END FROM FIN.vw_FIN_Credito WHERE ID_CREDITO = @Cr)) FROM @g; DELETE @g;
INSERT @es EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Geral, @IdBaixa = @B1, @SomenteConferir = 1;
INSERT @r SELECT N'prévia do estorno: diz que o crédito sai junto, sem falar em lote', N'1|2|1250.00|S', CONCAT(SUCESSO, '|', QTD, '|', VALOR, '|', CASE WHEN AVISOS LIKE N'%CREDITO_SAI%' AND AVISOS NOT LIKE N'%ESTORNO_LOTE%' THEN 'S' ELSE AVISOS END) FROM @es; DELETE @es;
INSERT @es EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Geral, @IdBaixa = @B1, @Motivo = N'teste P09';
INSERT @r SELECT N'estornar o recebimento: crédito, lançamento dele e saldo da conta', N'1|ESTORNADO|0.00|CANCELADO|CANCELADA|0.00|ABERTA', CONCAT((SELECT SUCESSO FROM @es), (SELECT CASE WHEN SUCESSO = 0 THEN MENSAGEM END FROM @es), '|', v.SITUACAO, '|', v.SALDO, '|', l.SITUACAO, '|', p.SITUACAO, '|', (SELECT SUM(VALOR) FROM BANCO.Movimento WHERE ID_CONTA = @K), '|', (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @P1))
FROM FIN.vw_FIN_Credito v JOIN FIN.Lancamento l ON l.ID_LANCAMENTO = v.ID_LANCAMENTO JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO WHERE v.ID_CREDITO = @Cr; DELETE @es;
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr, @IdParcela = @P4, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'crédito estornado não pode ser usado', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'Este crédito não vale mais%' THEN 'S' ELSE @Msg END);

-- 8) Usar tudo quita a parcela; boleto valendo recusa
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC; DELETE @bx;
SET @J = CONCAT('[{"idParcela":', @P2, ',"principal":1000,"credito":5000}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @ConfC;
SET @Cr2 = (SELECT ID_CREDITO FROM FIN.Credito WHERE ID_BAIXA_ORIGEM = (SELECT ID FROM @bx)); DELETE @bx;
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr2, @IdParcela = @P4, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'valor vazio: usa o saldo da parcela e ela fica paga', N'1|PAGA|3990.00', CONCAT(@Ok, CASE WHEN @Ok = 0 THEN @Msg END, '|', SITUACAO, '|', (SELECT SALDO FROM FIN.vw_FIN_Credito WHERE ID_CREDITO = @Cr2)) FROM FIN.Parcela WHERE ID_PARCELA = @P4;
UPDATE CAD.Pessoa SET CEP = '37701004', LOGRADOURO = N'Rua Dois', NUMERO = N'20', BAIRRO = N'Centro', CIDADE = N'Poços de Caldas', UF = 'MG' WHERE ID_PESSOA = @C2;
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C2, 'EMAIL', N'cliente@exemplo.com.br', 1, 1);
UPDATE COBR.Boleto_Site SET ATIVO = 0, DT_RETIRADA = SYSDATETIME() WHERE ID_PARCELA = @P3;
DECLARE @m TABLE (ID_PARCELA BIGINT, ID_BOLETO BIGINT, SITUACAO VARCHAR(8), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), CLIENTE NVARCHAR(150), PARCELA SMALLINT, QTD_PARCELAS SMALLINT,
                  DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), NOSSO_NUMERO VARCHAR(11), LINHA_DIGITAVEL VARCHAR(47), SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400));
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO');
UPDATE CAD.Empresa SET LOGRADOURO = N'Rua Um', NUMERO = N'10', BAIRRO = N'Centro', CEP = '37701000' WHERE ID_EMPRESA = @E;
DECLARE @Lista NVARCHAR(100) = N'[' + CONVERT(NVARCHAR(20), @P3) + N']';
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @Lista, @SomenteConferir = 0;
EXEC FIN.FIN_Credito_Usar @IdUsuario = @Geral, @IdCredito = @Cr2, @IdParcela = @P3, @Valor = 10, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'parcela com boleto valendo: recusa', N'1|0|S', CONCAT((SELECT COUNT(*) FROM COBR.Boleto WHERE ID_PARCELA = @P3), (SELECT CASE WHEN ID_BOLETO IS NULL THEN CONCAT(MENSAGEM, MENSAGEM_GERAL) END FROM @m), '|', @Ok, '|', CASE WHEN @Msg LIKE N'A parcela tem o boleto % valendo%' THEN 'S' ELSE @Msg END);
INSERT @r SELECT N'conferência diária: nada de errado nesses lançamentos', N'0', CONCAT(COUNT(*), MAX(f.REGRA + f.DESCRICAO)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) f WHERE f.ID_EMPRESA = @E AND f.REGRA NOT IN ('VENC_EMISSAO', 'PAGTO_REPETIDO') OPTION (RECOMPILE);
IF @SoVe IS NOT NULL
BEGIN
    EXEC FIN.FIN_Credito_Usar @IdUsuario = @SoVe, @IdCredito = @Cr2, @IdParcela = @P3, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'quem só vê: não usa', N'0|Você não tem permissão para baixar contas a receber.', CONCAT(@Ok, '|', @Msg);
END;
IF @@TRANCOUNT > 0 ROLLBACK;

INSERT @r SELECT N'nenhum erro registrado', N'0', CONCAT(COUNT(*), MAX(ROTINA + N': ' + MENSAGEM)) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro AND (ROTINA LIKE N'%Credito%' OR ROTINA LIKE N'%FIN_Baixa%');
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT COUNT(*) AS TESTES, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
GO
