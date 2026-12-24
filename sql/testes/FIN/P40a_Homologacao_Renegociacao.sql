/*******************************************************************************
  Teste       : P40a - renegociação de parcelas a receber, com juros: a conta da
                sala 207 (valores da Renata), reajuste, receitas recebidas, livro
                caixa, boleto, renegociar de novo, desfazer e permissões
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0). Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(150), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(900));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @bx TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_MOVIMENTO BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @es TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, QTD INT, VALOR DECIMAL(18,2), PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @rr TABLE (E INT, EMPRESA NVARCHAR(150), CNPJ VARCHAR(14), REG NVARCHAR(60), P INT, CLIENTE NVARCHAR(150), DOC VARCHAR(14), QP INT, QB INT, PARC DECIMAL(18,2), JM DECIMAL(18,2), TOTAL DECIMAL(18,2));
DECLARE @tl TABLE (IP BIGINT, L BIGINT, N INT, Q INT, V DATE, VALOR DECIMAL(18,2), SALDO DECIMAL(18,2), TIPO NVARCHAR(30), H NVARCHAR(200), C NVARCHAR(150), ESC BIT, VENC BIT, MOTIVO NVARCHAR(200));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @SoVe INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'claude.sover');
DECLARE @Hoje DATE = SYSDATETIME(), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @E INT, @K INT, @C INT, @C2 INT, @CC INT, @PL INT, @PD INT, @Ix INT = (SELECT ID_INDICE FROM CAD.Indice WHERE CODIGO = 'INCC-M'), @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748');
DECLARE @L BIGINT, @P BIGINT, @LS BIGINT, @S1 BIGINT, @S2 BIGINT, @S3 BIGINT, @PO BIGINT, @LP BIGINT, @PP BIGINT, @LN BIGINT, @LN2 BIGINT, @N1 BIGINT, @N2 BIGINT, @N3 BIGINT, @Rn INT, @Rn2 INT, @J NVARCHAR(400), @JI NVARCHAR(MAX);
DECLARE @Ok BIT, @Msg NVARCHAR(400), @Pe BIT, @Av NVARCHAR(MAX), @Pr NVARCHAR(MAX), @B BIGINT, @X INT = YEAR(SYSDATETIME()), @Mes TINYINT = MONTH(SYSDATETIME()), @Nb DECIMAL(18,6) = 3757.029489;
DECLARE @Conf NVARCHAR(400) = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO,BAIXA_REPETIDA', @Venc DATE = DATEADD(DAY, 10, SYSDATETIME());

INSERT @r SELECT N'parâmetros nº 231 e 232', N'FIN_RENEGOCIACAO=S|FIN_RENEGOCIACAO_MAX_PARCELAS=60', STRING_AGG(CONCAT(CHAVE, '=', VALOR_PADRAO), '|') WITHIN GROUP (ORDER BY NUMERO) FROM SIS.Parametro WHERE NUMERO IN (231, 232);
INSERT @r SELECT N'ação só em contas a receber, sem nenhum perfil comum', N'FIN_RECEBER|0', CONCAT((SELECT STRING_AGG(i.CODIGO, ',') FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO WHERE a.CODIGO = 'RENEGOCIAR'), '|',
       (SELECT COUNT(*) FROM SIS.Perfil_Permissao pp JOIN SIS.Perfil p ON p.ID_PERFIL = pp.ID_PERFIL AND p.NIVEL_ADMIN = 0 JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = pp.ID_ITEM_ACAO JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO WHERE a.CODIGO = 'RENEGOCIAR'));

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('FIN_RECEBER', 'FIN_PAGAR', 'FIN_REAJUSTE', 'FIN_RECEITAS_RECEBIDAS', 'COBR_CONVENIO', 'COBR_BOLETO');
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE IN ('FIN_RENEGOCIACAO', 'FIN_REAJUSTE_VENCIDAS');
UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'FIN_BAIXA_CARENCIA_DIAS';
UPDATE SIS.Parametro SET VALOR = N'2' WHERE CHAVE = 'FIN_BAIXA_MULTA_PERC';
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_BAIXA_JUROS_MES_PERC';
UPDATE FIN.Reajuste SET SITUACAO = 'DESFEITO' WHERE SITUACAO = 'APLICADO';
DELETE FROM CAD.Indice_Valor WHERE ID_INDICE = @Ix AND MES IN ('2026-09-01', '2026-11-01');
INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, NUMERO_INDICE, ORIGEM) VALUES (@Ix, '2026-09-01', 4502.55, 'OFICIAL'), (@Ix, '2026-11-01', 4531.86, 'OFICIAL');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, CIDADE, UF, LOGRADOURO, NUMERO, BAIRRO, CEP, LIVRO_CONTABIL) VALUES (N'Empresa P40 Ltda', '11222333000181', N'Poços de Caldas', 'MG', N'Rua Um', N'10', N'Centro', '37701000', 1); SET @E = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, FORNECEDOR, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente P40', '52998224725', 1, 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C, 'EMAIL', N'cliente@exemplo.com.br', 1, 1);
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Outro P40', '11144477735', 1, 1); SET @C2 = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99840', 'OBRA', N'Obra P40', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PL = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
SET @PD = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'DESPESA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
-- a parcela anual da sala 207
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL) VALUES ('R', @E, @CC, @C, @PL, '2023-10-01', '2023-10-01', N'Anual - Sala 207', 23968.67); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 1, '2026-10-25', 23968.67); SET @P = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE, SOFRE_REAJUSTE, TIPO_PARCELA, NUMERO_PARCELA, QTD_PARCELAS, ULTIMO_MES_INDICE, ULTIMO_FATOR) VALUES (@P, @Ix, '2023-10-01', @Nb, 20000, 1, N'Anual', 3, 3, '2026-09-01', 1.19843350);
-- conta sem reajuste, 3 parcelas de 1.000, a 1ª recebida em parte (400)
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL) VALUES ('R', @E, @CC, @C, @PL, DATEADD(DAY, -100, @Hoje), DATEFROMPARTS(YEAR(DATEADD(DAY, -100, @Hoje)), MONTH(DATEADD(DAY, -100, @Hoje)), 1), N'Sem reajuste', 3000); SET @LS = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LS, 1, 3, DATEADD(DAY, 20, @Hoje), 1000), (@LS, 2, 3, DATEADD(DAY, 50, @Hoje), 1000), (@LS, 3, 3, DATEADD(DAY, 80, @Hoje), 1000);
SELECT @S1 = MAX(CASE WHEN NUMERO = 1 THEN ID_PARCELA END), @S2 = MAX(CASE WHEN NUMERO = 2 THEN ID_PARCELA END), @S3 = MAX(CASE WHEN NUMERO = 3 THEN ID_PARCELA END) FROM FIN.Parcela WHERE ID_LANCAMENTO = @LS;
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL) VALUES ('R', @E, @CC, @C2, @PL, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1), N'De outro', 500); SET @LP = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 1, 1, DATEADD(DAY, 60, @Hoje), 500); SET @PO = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_CENTRO_CUSTO, ID_PESSOA, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, HISTORICO, VALOR_TOTAL) VALUES ('P', @E, @CC, @C, @PD, @Hoje, DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1), N'A pagar', 500); SET @LP = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@LP, 1, 1, DATEADD(DAY, 60, @Hoje), 500); SET @PP = SCOPE_IDENTITY();

-- 1) Recusas
SET @J = CONCAT('[', @P, ']');
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @DtCalculo = '2026-11-21', @QtdParcelas = 3, @PrimeiroVencimento = '2026-11-25', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'empresa sem conta bancária: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'A empresa não tem conta bancária%' THEN 'S' ELSE @Msg END);
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi P40', 'CORRENTE', @Banco, '12345', '6'); SET @K = SCOPE_IDENTITY();
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = N'[]', @PrimeiroVencimento = @Venc, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'nenhuma parcela: recusa', N'0|Marque pelo menos uma parcela para renegociar.', CONCAT(@Ok, '|', @Msg);
DECLARE @J2 NVARCHAR(400) = CONCAT('[', @PP, ']');
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J2, @PrimeiroVencimento = @Venc, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'conta a pagar: recusa', N'0|Só contas a receber podem ser renegociadas.', CONCAT(@Ok, '|', @Msg);
SET @J2 = CONCAT('[', @S1, ',', @PO, ']');
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J2, @PrimeiroVencimento = @Venc, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'de clientes diferentes: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'As parcelas marcadas não são da mesma compra%' THEN 'S' ELSE @Msg END);
SET @J2 = CONCAT('[', @S1, ',', @P, ']');
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J2, @PrimeiroVencimento = @Venc, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'com e sem reajuste juntas: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'As parcelas marcadas não são da mesma compra%' THEN 'S' ELSE @Msg END);
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @QtdParcelas = 61, @PrimeiroVencimento = @Venc, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'mais vezes que o parâmetro: recusa', N'0|Informe em quantas vezes, de 1 a 60.', CONCAT(@Ok, '|', @Msg);
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @DtCalculo = '2026-11-21', @QtdParcelas = 2, @PrimeiroVencimento = '2026-11-20', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'vencimento antes da data do cálculo: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'O primeiro vencimento não pode ser antes%' THEN 'S' ELSE @Msg END);
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @DtCalculo = '2026-11-21', @QtdParcelas = 2, @Vencimentos = N'["2026-12-25","2026-12-20"]', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'vencimentos fora de ordem: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'Os vencimentos precisam estar em ordem%' THEN 'S' ELSE @Msg END);
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_RENEGOCIACAO';
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @PrimeiroVencimento = @Venc, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'parâmetro desligado: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'A renegociação está desligada%' THEN 'S' ELSE @Msg END);
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_RENEGOCIACAO';

-- 2) Sala 207: os valores da Renata
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @DtCalculo = '2026-11-21', @QtdParcelas = 3, @PrimeiroVencimento = '2026-11-25', @SemResultado = 1,
     @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @PendenteSaida = @Pe OUTPUT, @AvisosSaida = @Av OUTPUT, @PreviaSaida = @Pr OUTPUT;
INSERT @r SELECT N'prévia: total com multa 479,37 e juros 215,72; nada gravado', N'1|S|0', CONCAT(@Ok, '|', CASE WHEN @Msg = N'23.968,67 em aberto, mais 695,09 de multa e juros, em 3 vez(es): total 24.663,76.' THEN 'S' ELSE @Msg END, '|', (SELECT COUNT(*) FROM FIN.Renegociacao_Origem WHERE ID_PARCELA = @P));
INSERT @r SELECT N'prévia: 7.989,56 + 231,70 = 8.221,26 em 25/11, 25/12 e 25/01; a última com os centavos', N'2026-11-25 7989.56 231.70 8221.26|2026-12-25 7989.56 231.70 8221.26|2027-01-25 7989.55 231.69 8221.24',
       STRING_AGG(CONCAT(vencimento, ' ', principal, ' ', encargos, ' ', valor), '|') WITHIN GROUP (ORDER BY numero) FROM OPENJSON(@Pr) WITH (numero INT, vencimento VARCHAR(10), principal DECIMAL(18,2), encargos DECIMAL(18,2), valor DECIMAL(18,2));
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @DtCalculo = '2026-11-21', @QtdParcelas = 3, @PrimeiroVencimento = '2020-01-01', @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT;
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @DtCalculo = '2026-11-21', @QtdParcelas = 3, @PrimeiroVencimento = '2026-11-25', @Juros = 100, @SomenteConferir = 0, @AvisosConfirmados = N'VENC_PASSADO', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'juros mudados sem motivo: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'Multa ou juros diferentes do calculado%' THEN 'S' ELSE @Msg END);
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @DtCalculo = '2026-11-21', @QtdParcelas = 3, @PrimeiroVencimento = '2026-11-25', @TotalPrevia = 1, @SomenteConferir = 0, @AvisosConfirmados = N'VENC_PASSADO', @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'total diferente do da prévia: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'Alguma parcela mudou%' THEN 'S' ELSE @Msg END);
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @DtCalculo = '2026-11-21', @QtdParcelas = 3, @PrimeiroVencimento = '2026-11-25', @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @PendenteSaida = @Pe OUTPUT, @AvisosSaida = @Av OUTPUT;
INSERT @r SELECT N'primeiro vencimento já passado: pede confirmação', N'0|1|S', CONCAT(@Ok, '|', @Pe, '|', CASE WHEN @Av LIKE N'%VENC_PASSADO%' AND @Av NOT LIKE N'%ENCARGO_AJUSTADO%' THEN 'S' ELSE @Msg + @Av END);
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J, @DtCalculo = '2026-11-21', @QtdParcelas = 3, @PrimeiroVencimento = '2026-11-25', @TotalPrevia = 24663.76, @SomenteConferir = 0, @AvisosConfirmados = N'VENC_PASSADO', @SemResultado = 1,
     @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdSaida = @Rn OUTPUT, @IdLancamentoSaida = @LN OUTPUT, @AvisosSaida = @Av OUTPUT;
INSERT @r SELECT N'gravar', CONCAT(N'1|Renegociação nº ', @Rn, N' gravada: 3 vez(es), total 24.663,76. As parcelas novas estão no lançamento nº ', @LN, N'.'), CONCAT(@Ok, '|', @Msg, CASE WHEN @Ok = 0 THEN @Av END);
SELECT @N1 = MAX(CASE WHEN NUMERO = 1 THEN ID_PARCELA END), @N2 = MAX(CASE WHEN NUMERO = 2 THEN ID_PARCELA END), @N3 = MAX(CASE WHEN NUMERO = 3 THEN ID_PARCELA END) FROM FIN.Parcela WHERE ID_LANCAMENTO = @LN;
INSERT @r SELECT N'a antiga: encerrada, sem dinheiro na conta', N'PAGA|0.00|0.00|0', CONCAT(p.SITUACAO, '|', p.SALDO, '|', (SELECT SUM(VALOR_LIQUIDO) FROM FIN.Baixa WHERE ID_PARCELA = @P), '|', (SELECT COUNT(*) FROM BANCO.Movimento WHERE ID_CONTA = @K)) FROM FIN.Parcela p WHERE p.ID_PARCELA = @P;
INSERT @r SELECT N'as novas: mesmo cliente, empresa, obra e conta, com a origem', N'ACORDO|24663.76|S|3|Renegociação - Anual - Sala 207', CONCAT(l.ORIGEM, '|', l.VALOR_TOTAL, '|', CASE WHEN l.ID_PESSOA = @C AND l.ID_EMPRESA = @E AND l.ID_CENTRO_CUSTO = @CC AND l.ID_PLANO_CONTA = @PL AND l.ID_ORIGEM = @L THEN 'S' END, '|',
       (SELECT COUNT(*) FROM FIN.Parcela WHERE ID_LANCAMENTO = @LN AND SITUACAO = 'ABERTA'), '|', l.HISTORICO) FROM FIN.Lancamento l WHERE l.ID_LANCAMENTO = @LN;
INSERT @r SELECT N'valor do contrato dividido, mesma data-base', N'20000.00|1|Anual 1/3', CONCAT(SUM(r.VALOR_BASE), '|', MAX(CASE WHEN r.MES_BASE = '2023-10-01' AND r.NUMERO_INDICE_BASE = @Nb AND r.ULTIMO_MES_INDICE = '2026-09-01' THEN 1 ELSE 0 END), '|', MIN(CONCAT(r.TIPO_PARCELA, ' ', r.NUMERO_PARCELA, '/', r.QTD_PARCELAS)))
FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela p ON p.ID_PARCELA = r.ID_PARCELA WHERE p.ID_LANCAMENTO = @LN;
EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = '2026-11-01', @IdEmpresa = @E, @SomenteConferir = 0, @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
INSERT @r SELECT N'INCC-M de novembro: 8.041,57 + 231,70 = 8.273,27', N'8273.27|8273.27|S', CONCAT(MAX(CASE WHEN NUMERO = 1 THEN VALOR END), '|', MAX(CASE WHEN NUMERO = 2 THEN VALOR END), '|', CASE WHEN SUM(VALOR) = (SELECT VALOR_TOTAL FROM FIN.Lancamento WHERE ID_LANCAMENTO = @LN) THEN 'S' END, CASE WHEN @Ok = 0 THEN @Msg END) FROM FIN.Parcela WHERE ID_LANCAMENTO = @LN;

-- 3) Travas da antiga e das novas
SET @B = (SELECT ID_BAIXA FROM FIN.Renegociacao_Origem WHERE ID_RENEGOCIACAO = @Rn);
INSERT @es EXEC FIN.FIN_Baixa_Estornar @IdUsuario = @Geral, @IdBaixa = @B, @Motivo = N'teste P40';
INSERT @r SELECT N'estornar a baixa da antiga: recusa e diz o caminho', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Esta parcela foi renegociada%Desfazer renegociação.' THEN 'S' ELSE MENSAGEM END) FROM @es; DELETE @es;
INSERT @g EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @Geral, @IdLancamento = @L, @IdPessoa = @C2, @Motivo = N'teste P40';
INSERT @r SELECT N'corrigir o parceiro da antiga: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Este lançamento tem parcela na renegociação%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @rr EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Ano = @X, @Mes = @Mes;
INSERT @r SELECT N'receitas recebidas e livro caixa: nada entrou ainda', N'0|0.00', CONCAT(COUNT(*), '|', (SELECT CAST(ISNULL(SUM(VALOR), 0) AS DECIMAL(18,2)) FROM FIN.fn_FIN_Livro_Linhas(@E, @Hoje, 'INTEGRADOS', N'Caixa contábil', 1, 1))) FROM @rr; DELETE @rr;

-- 4) Receber: primeiro os encargos
SET @JI = CONCAT('[{"idParcela":', @N2, ',"principal":100}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @JI, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'receber 100 da 2ª', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @bx; DELETE @bx;
INSERT @rr EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Ano = @X, @Mes = @Mes;
INSERT @r SELECT N'os 100 são todos encargos', N'0.00|100.00|100.00', CONCAT(PARC, '|', JM, '|', TOTAL) FROM @rr; DELETE @rr;
SET @JI = CONCAT('[{"idParcela":', @N2, ',"principal":8173.27}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @JI, @AvisosConfirmados = @Conf; DELETE @bx;
INSERT @rr EXEC FIN.FIN_Receitas_Recebidas_Listar @IdUsuario = @Geral, @IdEmpresa = @E, @Ano = @X, @Mes = @Mes;
INSERT @r SELECT N'a 2ª quitada: 8.041,57 de parcela e 231,70 de juros', N'8041.57|231.70|8273.27|PAGA', CONCAT(PARC, '|', JM, '|', TOTAL, '|', (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @N2)) FROM @rr; DELETE @rr;
EXEC FIN.FIN_Renegociacao_Desfazer @IdUsuario = @Geral, @IdRenegociacao = @Rn, @Motivo = N'teste P40', @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'desfazer com parcela nova recebida: recusa', N'0|Uma das parcelas novas já tem recebimento: estorne antes.', CONCAT(@Ok, '|', @Msg);

-- 5) Valor atualizado: os encargos não são corrigidos
UPDATE FIN.Parcela_Reajuste SET ULTIMO_MES_INDICE = '2026-09-01' WHERE ID_PARCELA = @N3;
UPDATE FIN.Parcela SET VALOR = 8221.24 WHERE ID_PARCELA = @N3;
UPDATE FIN.Lancamento SET VALOR_TOTAL = (SELECT SUM(VALOR) FROM FIN.Parcela WHERE ID_LANCAMENTO = @LN) WHERE ID_LANCAMENTO = @LN;
DECLARE @va TABLE (IP BIGINT, N INT, Q INT, T NVARCHAR(30), V DATE, VALOR DECIMAL(18,2), BX DECIMAL(18,2), SALDO DECIMAL(18,2), SR BIT, IX VARCHAR(20), MP DATE, PP NVARCHAR(20), MD DATE, FATOR DECIMAL(18,8), CORR DECIMAL(18,2), DIF DECIMAL(18,2), DIAS INT, MULTA DECIMAL(18,2), JUROS DECIMAL(18,2), TOTAL DECIMAL(18,2),
                   OBS NVARCHAR(120), DC DATE, MPE DECIMAL(9,4), JP DECIMAL(9,4), C NVARCHAR(150), H NVARCHAR(200), CE NVARCHAR(100), E NVARCHAR(150));
INSERT @va EXEC FIN.FIN_Valor_Atualizado_Listar @IdUsuario = @Geral, @IdLancamento = @LN, @DtCalculo = '2026-12-24', @SoVencidas = 0;
INSERT @r SELECT N'valor atualizado da 3ª: corrige só o principal', N'8221.24|S', CONCAT(SALDO, '|', CASE WHEN CORR = ROUND((SALDO - 231.69) * FATOR, 2) + 231.69 AND FATOR > 1 THEN 'S' ELSE CONCAT(CORR, ' ', FATOR) END) FROM @va WHERE IP = @N3;

-- 6) Renegociar de novo: os encargos antigos continuam encargos
SET @J2 = CONCAT('[', @N3, ']');
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J2, @DtCalculo = @Hoje, @QtdParcelas = 2, @PrimeiroVencimento = @Venc, @Multa = 0, @Juros = 0, @Motivo = N'acordo com o cliente', @SomenteConferir = 0, @SemResultado = 1,
     @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdSaida = @Rn2 OUTPUT, @IdLancamentoSaida = @LN2 OUTPUT, @AvisosSaida = @Av OUTPUT;
INSERT @r SELECT N'renegociar a 3ª em 2 vezes, sem multa nem juros', N'1|231.69|7989.55|231.69|S', CONCAT(@Ok, CASE WHEN @Ok = 0 THEN @Msg + @Av END, '|', n.ENCARGOS_ANTERIORES, '|', SUM(x.PRINCIPAL), '|', SUM(x.ENCARGOS), '|', (SELECT CASE WHEN ID_ORIGEM = @L THEN 'S' END FROM FIN.Lancamento WHERE ID_LANCAMENTO = @LN2))
FROM FIN.Renegociacao n JOIN FIN.Renegociacao_Parcela x ON x.ID_RENEGOCIACAO = n.ID_RENEGOCIACAO WHERE n.ID_RENEGOCIACAO = @Rn2 GROUP BY n.ENCARGOS_ANTERIORES;
INSERT @r SELECT N'valor do contrato da 3ª segue inteiro', N'6666.66', CONCAT(SUM(r.VALOR_BASE), '') FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela p ON p.ID_PARCELA = r.ID_PARCELA WHERE p.ID_LANCAMENTO = @LN2;
EXEC FIN.FIN_Renegociacao_Desfazer @IdUsuario = @Geral, @IdRenegociacao = @Rn, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'desfazer a primeira com a segunda ativa: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'Uma das parcelas novas já foi renegociada de novo%' THEN 'S' ELSE @Msg END);
EXEC FIN.FIN_Renegociacao_Desfazer @IdUsuario = @Geral, @IdRenegociacao = @Rn2, @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'desfazer sem motivo: recusa', N'0|Informe o motivo (pelo menos 5 letras).', CONCAT(@Ok, '|', @Msg);
EXEC FIN.FIN_Renegociacao_Desfazer @IdUsuario = @Geral, @IdRenegociacao = @Rn2, @Motivo = N'teste P40', @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'desfazer a segunda: a 3ª volta como estava, as novas saem', N'1|ABERTA|8221.24|CANCELADO|2|DESFEITA', CONCAT(@Ok, CASE WHEN @Ok = 0 THEN @Msg END, '|', p.SITUACAO, '|', p.SALDO, '|', (SELECT SITUACAO FROM FIN.Lancamento WHERE ID_LANCAMENTO = @LN2), '|',
       (SELECT COUNT(*) FROM FIN.Parcela WHERE ID_LANCAMENTO = @LN2 AND SITUACAO = 'CANCELADA'), '|', (SELECT SITUACAO FROM FIN.Renegociacao WHERE ID_RENEGOCIACAO = @Rn2)) FROM FIN.Parcela p WHERE p.ID_PARCELA = @N3;
EXEC FIN.FIN_Renegociacao_Desfazer @IdUsuario = @Geral, @IdRenegociacao = @Rn2, @Motivo = N'teste P40', @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'desfazer de novo: recusa', N'0|Esta renegociação já foi desfeita.', CONCAT(@Ok, '|', @Msg);

-- 7) Saldo de parcela recebida em parte, várias parcelas e datas escolhidas
SET @JI = CONCAT('[{"idParcela":', @S1, ',"principal":400}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @JI, @AvisosConfirmados = @Conf; DELETE @bx;
INSERT @tl EXEC FIN.FIN_Renegociacao_Parcela_Listar @IdUsuario = @Geral, @IdParcela = @S1;
INSERT @r SELECT N'lista: as 3 da mesma conta, a pedida marcada', N'3|1|2600.00', CONCAT(COUNT(*), '|', SUM(CAST(ESC AS INT)), '|', SUM(SALDO)) FROM @tl; DELETE @tl;
SET @J2 = CONCAT('[', @S1, ',', @S2, ']');
DECLARE @V2 NVARCHAR(200) = CONCAT('["', CONVERT(VARCHAR(10), DATEADD(DAY, 5, @Hoje), 23), '","', CONVERT(VARCHAR(10), DATEADD(DAY, 90, @Hoje), 23), '"]');
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J2, @QtdParcelas = 2, @Vencimentos = @V2, @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT, @IdSaida = @Rn2 OUTPUT, @IdLancamentoSaida = @LN2 OUTPUT, @AvisosSaida = @Av OUTPUT;
INSERT @r SELECT N'saldo de 600 mais 1.000, em 2, nas datas escolhidas, sem dados de reajuste', N'1|1600.00|S|0', CONCAT(@Ok, CASE WHEN @Ok = 0 THEN @Msg + @Av END, '|', SUM(p.VALOR), '|', CASE WHEN MIN(p.DT_VENCIMENTO) = DATEADD(DAY, 5, @Hoje) AND MAX(p.DT_VENCIMENTO) = DATEADD(DAY, 90, @Hoje) THEN 'S' END, '|', COUNT(r.ID_PARCELA))
FROM FIN.Parcela p LEFT JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = p.ID_PARCELA WHERE p.ID_LANCAMENTO = @LN2;
INSERT @r SELECT N'conferência diária: nada de errado nesses lançamentos', N'0', CONCAT(COUNT(*), MAX(f.REGRA + f.DESCRICAO)) FROM FIN.fn_FIN_Conferencia_Achados(@Hoje) f WHERE f.ID_EMPRESA = @E OPTION (RECOMPILE);

-- 8) Boleto: na antiga trava a renegociação; na nova, o desfazer
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje);
DECLARE @m TABLE (ID_PARCELA BIGINT, ID_BOLETO BIGINT, SITUACAO VARCHAR(8), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), CLIENTE NVARCHAR(150), PARCELA SMALLINT, QTD_PARCELAS SMALLINT,
                  DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), NOSSO_NUMERO VARCHAR(11), LINHA_DIGITAVEL VARCHAR(47), SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400));
DECLARE @Lista NVARCHAR(100) = N'[' + CONVERT(NVARCHAR(20), @S3) + N',' + (SELECT CONVERT(NVARCHAR(20), MAX(ID_PARCELA)) FROM FIN.Parcela WHERE ID_LANCAMENTO = @LN2) + N']';
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @Lista, @SomenteConferir = 0;
INSERT @r SELECT N'emitir boleto da parcela nova, um só, com o valor inteiro', N'2|S', CONCAT(SUM(CASE WHEN ID_BOLETO IS NOT NULL THEN 1 ELSE 0 END), '|', CASE WHEN MIN(VALOR) = 800 THEN 'S' ELSE MAX(MENSAGEM + MENSAGEM_GERAL) END) FROM @m;
SET @J2 = CONCAT('[', @S3, ']');
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J2, @QtdParcelas = 2, @PrimeiroVencimento = @Venc, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'parcela com boleto valendo: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'A parcela que vence em % tem o boleto % valendo%' THEN 'S' ELSE @Msg END);
EXEC FIN.FIN_Renegociacao_Desfazer @IdUsuario = @Geral, @IdRenegociacao = @Rn2, @Motivo = N'teste P40', @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
INSERT @r SELECT N'desfazer com boleto na nova: recusa', N'0|S', CONCAT(@Ok, '|', CASE WHEN @Msg LIKE N'Uma das parcelas novas tem boleto valendo%' THEN 'S' ELSE @Msg END);
INSERT INTO COBR.Boleto_Site (ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, PARCELA, VALOR, DT_VENCIMENTO, ATIVO) SELECT ID_PARCELA, ID_LANCAMENTO, @E, NUMERO, VALOR, DT_VENCIMENTO, 1 FROM FIN.Parcela WHERE ID_PARCELA = @N1;
SET @J2 = CONCAT('[', @N1, ']');
EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @Geral, @Parcelas = @J2, @QtdParcelas = 2, @PrimeiroVencimento = @Venc, @SomenteConferir = 0, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @PendenteSaida = @Pe OUTPUT, @AvisosSaida = @Av OUTPUT;
INSERT @r SELECT N'boleto do site: pede confirmação', N'0|1|S', CONCAT(@Ok, '|', @Pe, '|', CASE WHEN @Av LIKE N'%BOLETO_SITE%' THEN 'S' ELSE @Av END);

-- 9) Permissão
IF @SoVe IS NOT NULL
BEGIN
    EXEC FIN.FIN_Renegociacao_Gravar @IdUsuario = @SoVe, @Parcelas = @J2, @PrimeiroVencimento = @Venc, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'quem só vê: não renegocia', N'0|Você não tem permissão para renegociar contas a receber.', CONCAT(@Ok, '|', @Msg);
    EXEC FIN.FIN_Renegociacao_Desfazer @IdUsuario = @SoVe, @IdRenegociacao = @Rn, @SemResultado = 1, @SucessoSaida = @Ok OUTPUT, @MensagemSaida = @Msg OUTPUT;
    INSERT @r SELECT N'quem só vê: não desfaz', N'0|Você não tem permissão para desfazer renegociações.', CONCAT(@Ok, '|', @Msg);
END;
EXEC FIN.FIN_Renegociacao_Listar @IdUsuario = @Geral, @IdLancamento = @L;
IF @@TRANCOUNT > 0 ROLLBACK;

INSERT @r SELECT N'nenhum erro registrado', N'0', CONCAT(COUNT(*), MAX(ROTINA + N' ' + ETAPA + N': ' + MENSAGEM)) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT COUNT(*) AS TESTES, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
GO
