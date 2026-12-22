/*******************************************************************************
  Teste       : B1c - boleto Sicredi: travas do P16 e recebimento por fora
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. Não deixa nada gravado (ROLLBACK no fim).
  A trava direta no banco (THROW na trigger) desfaz a transação: é conferida
  no fim, num bloco próprio.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(120), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(600));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @cn TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT);
DECLARE @bx TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_MOVIMENTO BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @m TABLE (ID_PARCELA BIGINT, ID_BOLETO BIGINT, SITUACAO VARCHAR(8), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), CLIENTE NVARCHAR(150), PARCELA SMALLINT, QTD_PARCELAS SMALLINT,
                  DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), NOSSO_NUMERO VARCHAR(11), LINHA_DIGITAVEL VARCHAR(47), SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400));
DECLARE @d TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD INT, QTD2 INT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
DECLARE @E INT, @K1 INT, @KX INT, @C INT, @C2 INT, @CC INT, @CC2 INT, @PL INT, @L BIGINT, @P1 BIGINT, @P2 BIGINT, @P3 BIGINT, @P4 BIGINT, @P5 BIGINT, @J NVARCHAR(MAX), @B1 BIGINT, @B2 BIGINT, @B3 BIGINT, @B4 BIGINT,
        @Msg NVARCHAR(400), @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748'), @Ix INT = (SELECT ID_INDICE FROM CAD.Indice WHERE CODIGO = 'INCC-M'), @Rj INT, @Lote BIGINT;
DECLARE @Conf NVARCHAR(400) = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO,DATA_CONFIRMAR,DUPLIC_VALOR,DUPLIC_DOCUMENTO,VENC_ANTES_EMISSAO,COMPETENCIA_DISTANTE,VALOR_FORA_PADRAO,TIPO_PARCEIRO,TIPO_CONTA';

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER', 'FIN_PAGAR', 'FIN_REAJUSTE');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa B1c Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi B1c', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K1, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje);
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente B1c', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C, 'EMAIL', N'cliente@exemplo.com.br', 1, 1);
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CLIENTE, ATIVO) VALUES ('F', N'Outro cliente B1c', 1, 1); SET @C2 = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99801', 'OBRA', N'Obra B1c', @E, 1); SET @CC = SCOPE_IDENTITY();
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99802', 'OBRA', N'Obra B1c dois', @E, 1); SET @CC2 = SCOPE_IDENTITY();
SET @PL = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E, @C, @CC, @PL, @Hoje, @Mes, 5000, N'Apto 101'); SET @L = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 1, 5, DATEADD(DAY, 10, @Hoje), 1000); SET @P1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 2, 5, DATEADD(DAY, 40, @Hoje), 1000); SET @P2 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 3, 5, DATEADD(DAY, 70, @Hoje), 1000); SET @P3 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 4, 5, DATEADD(DAY, 100, @Hoje), 1000); SET @P4 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L, 5, 5, DATEADD(DAY, 130, @Hoje), 1000); SET @P5 = SCOPE_IDENTITY();
SET @J = CONCAT('[', @P1, ',', @P2, ',', @P3, ',', @P4, ']');
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0;
SELECT @B1 = MAX(CASE WHEN ID_PARCELA = @P1 THEN ID_BOLETO END), @B2 = MAX(CASE WHEN ID_PARCELA = @P2 THEN ID_BOLETO END), @B3 = MAX(CASE WHEN ID_PARCELA = @P3 THEN ID_BOLETO END), @B4 = MAX(CASE WHEN ID_PARCELA = @P4 THEN ID_BOLETO END) FROM @m;
INSERT @r SELECT N'preparo: 4 boletos', N'4', CAST(COUNT(ID_BOLETO) AS NVARCHAR(5)) FROM @m; DELETE @m;
UPDATE COBR.Boleto SET SITUACAO = 'REGISTRADO', MOTIVO_SITUACAO = N'Aceito pelo banco.' WHERE ID_BOLETO IN (@B2, @B3);

-- alterar pela ficha (só conferência: a recusa é a mesma da gravação)
DECLARE @Base NVARCHAR(MAX) = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, VALOR AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L ORDER BY NUMERO FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @Historico = N'Apto 101', @Observacao = N'Observação livre', @ValorTotal = 5000, @Parcelas = @Base, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'observação muda com boleto ativo', N'1|Observação livre', CONCAT(g.SUCESSO, '|', CASE WHEN g.SUCESSO = 1 THEN (SELECT OBSERVACAO FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L) ELSE g.MENSAGEM + g.AVISOS END) FROM @g g; DELETE @g;
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC2, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @Historico = N'Apto 101', @ValorTotal = 5000, @Parcelas = @Base, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'centro de custo da mesma empresa muda', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @g; DELETE @g;
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC2, @IdPessoa = @C2, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @ValorTotal = 5000, @Parcelas = @Base, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'trocar o cliente: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'A parcela 1/5 tem o boleto %cancele o boleto%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
SET @J = REPLACE(JSON_MODIFY(JSON_MODIFY(@Base, '$[0].valor', 900), '$[4].valor', 1100), '\/', '/');
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC2, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @ValorTotal = 5000, @Parcelas = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'mudar o valor da parcela com boleto: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'A parcela 1/5 tem o boleto %' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
SET @J = JSON_MODIFY(@Base, '$[1].vencimento', CONVERT(VARCHAR(10), DATEADD(DAY, 41, @Hoje), 23));
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC2, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @ValorTotal = 5000, @Parcelas = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'mudar o vencimento, boleto no banco: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'A parcela 2/5 tem o boleto %já foi ao banco: peça a baixa%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
SET @J = JSON_MODIFY(@Base, '$[4].vencimento', CONVERT(VARCHAR(10), DATEADD(DAY, 131, @Hoje), 23));
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC2, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @ValorTotal = 5000, @Parcelas = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'parcela sem boleto muda', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @g; DELETE @g;
INSERT @cn EXEC FIN.FIN_Lancamento_Cancelar @IdUsuario = @Geral, @IdLancamento = @L, @Motivo = N'teste B1c';
INSERT @r SELECT N'cancelar o lançamento: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'A parcela %boleto%' THEN 'S' ELSE MENSAGEM END) FROM @cn; DELETE @cn;
EXEC FIN.FIN_Lancamento_Trava_Conferir @Tabela = N'FIN.Lancamento', @IdRegistro = @L, @Operacao = 'LIXEIRA', @Mensagem = @Msg OUTPUT;
INSERT @r SELECT N'lixeira: recusa', N'S', CASE WHEN @Msg LIKE N'A parcela %boleto%' THEN N'S' ELSE @Msg END;
EXEC FIN.FIN_Lancamento_Trava_Conferir @Tabela = N'FIN.Parcela', @IdRegistro = @P5, @Operacao = 'DESFAZER', @Mensagem = @Msg OUTPUT;
INSERT @r SELECT N'desfazer na parcela sem boleto: pode', N'', @Msg;

-- reajuste
INSERT INTO FIN.Parcela_Reajuste (ID_PARCELA, ID_INDICE, MES_BASE, NUMERO_INDICE_BASE, VALOR_BASE) VALUES (@P4, @Ix, DATEADD(MONTH, -3, @Mes), 1000, 1000), (@P5, @Ix, DATEADD(MONTH, -3, @Mes), 1000, 1000);
UPDATE FIN.Reajuste SET SITUACAO = 'DESFEITO' WHERE ID_INDICE = @Ix AND SITUACAO = 'APLICADO' AND MES_INDICE >= DATEADD(MONTH, -1, @Mes);
IF EXISTS (SELECT 1 FROM CAD.Indice_Valor WHERE ID_INDICE = @Ix AND MES = DATEADD(MONTH, -1, @Mes)) UPDATE CAD.Indice_Valor SET NUMERO_INDICE = 1010 WHERE ID_INDICE = @Ix AND MES = DATEADD(MONTH, -1, @Mes);
ELSE INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, NUMERO_INDICE) VALUES (@Ix, DATEADD(MONTH, -1, @Mes), 1010);
DECLARE @MesIx DATE = DATEADD(MONTH, -1, @Mes), @Ok BIT, @Q INT;
EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = @MesIx, @IdEmpresa = @E, @SomenteConferir = 0, @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @IdReajuste = @Rj OUTPUT, @QtdReajustadas = @Q OUTPUT;
INSERT @r SELECT N'reajuste: com boleto fica de fora, sem boleto muda', N'1|1|1000.00|1010.00', CONCAT(@Ok, '|', @Q, '|', (SELECT VALOR FROM FIN.Parcela WHERE ID_PARCELA = @P4), '|', (SELECT VALOR FROM FIN.Parcela WHERE ID_PARCELA = @P5), CASE WHEN @Ok = 0 THEN @Msg END);
SET @J = CONCAT('[', @P5, ']');
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0, @AvisosConfirmados = N'REAJUSTE_PENDENTE';
INSERT @r SELECT N'boleto pelo valor reajustado', N'EMITIDO|1010.00', CONCAT(SITUACAO, '|', VALOR, CASE WHEN SITUACAO <> 'EMITIDO' THEN MENSAGEM END) FROM @m; DELETE @m;
INSERT @d EXEC FIN.FIN_Reajuste_Desfazer @IdUsuario = @Geral, @IdReajuste = @Rj, @Motivo = N'teste B1c';
INSERT @r SELECT N'desfazer o reajuste com boleto: recusa', N'0|1 parcela(s) deste reajuste têm boleto ativo: não dá para desfazer.', CONCAT(SUCESSO, '|', MENSAGEM) FROM @d; DELETE @d;

-- recebimento por fora do boleto
SET @J = CONCAT(N'[{"idParcela":', @P1, N',"principal":1000},{"idParcela":', @P2, N',"principal":1000}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K1, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'baixa por PIX avisa antes, sem gravar', N'0|1|2|REGISTRADO', CONCAT(SUCESSO, '|', PENDENTE, '|', (SELECT COUNT(*) FROM OPENJSON(AVISOS) WITH (codigo NVARCHAR(40)) WHERE codigo = 'BOLETO_ATIVO'), '|', (SELECT SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = @B2)) FROM @bx; DELETE @bx;
SET @Conf = @Conf + N',BOLETO_ATIVO';
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K1, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'confirmada: não enviado cancela, no banco pede a baixa', N'1|CANCELADO|BAIXA_PEDIDA', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END, '|', (SELECT SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = @B1), '|', (SELECT SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = @B2)) FROM @bx; DELETE @bx;
INSERT @r SELECT N'motivo na linha do tempo', N'Parcela recebida por fora do boleto (PIX).', (SELECT TOP 1 MOTIVO FROM COBR.Boleto_Historico WHERE ID_BOLETO = @B2 ORDER BY ID_BOLETO_HISTORICO DESC);
SET @J = CONCAT(N'[{"idParcela":', @P3, N',"principal":1000}]'); SET @Conf = REPLACE(@Conf, N',BOLETO_ATIVO', N'');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K1, @Forma = 'BOLETO', @Itens = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'baixa com a forma Boleto: sem aviso, liquidado', N'1|LIQUIDADO', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END, '|', (SELECT SITUACAO FROM COBR.Boleto WHERE ID_BOLETO = @B3)) FROM @bx; DELETE @bx;
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));

-- última defesa: alteração direta no banco
DECLARE @Erro NVARCHAR(400);
BEGIN TRY
    UPDATE FIN.Parcela SET VALOR = VALOR + 1 WHERE ID_PARCELA = @P4; SET @Erro = N'passou';
END TRY BEGIN CATCH SET @Erro = CONVERT(NVARCHAR(10), ERROR_NUMBER()); END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r SELECT N'trava no banco: valor da parcela', N'50016', @Erro;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
