/*******************************************************************************
  Teste       : R27a - dados de reajuste na venda nova (gravar com prévia,
                atualizar pelo último índice, valor protegido, corrigir com
                motivo, desfazer) e FIN_Lancamento_Gravar v1.6
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 23/12/2026. Não deixa nada gravado (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(150), ESPERADO NVARCHAR(400), OBTIDO NVARCHAR(900));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @bx TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_MOVIMENTO BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @m TABLE (ID_PARCELA BIGINT, ID_BOLETO BIGINT, SITUACAO VARCHAR(8), CODIGO VARCHAR(40), MENSAGEM NVARCHAR(400), CLIENTE NVARCHAR(150), PARCELA SMALLINT, QTD_PARCELAS SMALLINT,
                  DT_VENCIMENTO DATE, VALOR DECIMAL(18,2), NOSSO_NUMERO VARCHAR(11), LINHA_DIGITAVEL VARCHAR(47), SUCESSO_GERAL BIT, MENSAGEM_GERAL NVARCHAR(400));
DECLARE @d TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), QTD INT, QTD2 INT);
DECLARE @p TABLE (ID_PARCELA BIGINT, NUMERO SMALLINT, QTD_PARCELAS SMALLINT, DT_VENCIMENTO DATE, SITUACAO_PARCELA VARCHAR(10), VALOR_ANTES DECIMAL(18,2), VALOR_DEPOIS DECIMAL(18,2), DIFERENCA DECIMAL(18,2),
                  TIPO_PARCELA NVARCHAR(30), VALOR_CONTRATO DECIMAL(18,2), NUMERO_CONTRATO INT, TOTAL_CONTRATO INT, NUMERO_INDICE_BASE DECIMAL(18,6), FATOR DECIMAL(18,8), TINHA_DADOS BIT, SOFRE_ATUAL BIT,
                  ID_INDICE_ATUAL INT, MES_BASE_ATUAL DATE, ULTIMO_MES_INDICE DATE, ACAO VARCHAR(8), TRAVADA BIT, MENSAGEM NVARCHAR(400), OK BIT, MSG NVARCHAR(400), ID_DADOS INT, OFERECE BIT, MES_ULTIMO DATE, PEDE_MOTIVO BIT, TOTAL_DEPOIS DECIMAL(18,2), QTD_VALOR INT);
DECLARE @li TABLE (ID INT, SOFRE BIT, INDICE VARCHAR(20), MES_BASE DATE, QTD INT, QTD_VALOR INT, V1 DECIMAL(18,2), V2 DECIMAL(18,2), MES_USADO DATE, MOTIVO NVARCHAR(400), SITUACAO VARCHAR(10), MOTIVO_D NVARCHAR(400), DT_D DATETIME2(0), USU_D NVARCHAR(100), LOTE BIGINT, DT DATETIME2(0), USU NVARCHAR(100));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1), @UltErro BIGINT = ISNULL((SELECT MAX(ID_LOG_ERRO) FROM SIS.Log_Erro), 0);
DECLARE @M3 DATE = DATEADD(MONTH, -3, @Mes), @M2 DATE = DATEADD(MONTH, -2, @Mes), @M1 DATE = DATEADD(MONTH, -1, @Mes);
DECLARE @E INT, @K1 INT, @C INT, @CC INT, @PL INT, @L BIGINT, @L2 BIGINT, @LP BIGINT, @J NVARCHAR(MAX), @Base NVARCHAR(MAX), @Banco INT = (SELECT ID_BANCO FROM BANCO.Banco WHERE CODIGO = '748'),
        @Ix INT = (SELECT ID_INDICE FROM CAD.Indice WHERE CODIGO = 'INCC-M'), @Rj INT, @Ok BIT, @Msg NVARCHAR(400), @Q INT, @D1 INT, @D2 INT, @D3 INT, @P1 BIGINT, @P5 BIGINT, @P6 BIGINT, @Q1 BIGINT, @Q2 BIGINT, @Q3 BIGINT, @Q4 BIGINT, @Q5 BIGINT;
DECLARE @Conf NVARCHAR(400) = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO,ENCARGO_AJUSTADO,DATA_CONFIRMAR,DUPLIC_VALOR,DUPLIC_DOCUMENTO,VENC_ANTES_EMISSAO,COMPETENCIA_DISTANTE,VALOR_FORA_PADRAO,TIPO_PARCEIRO,TIPO_CONTA';
DECLARE @t TABLE (N INT);

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN', 'COBR');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('COBR_CONVENIO', 'COBR_BOLETO', 'FIN_RECEBER', 'FIN_PAGAR', 'FIN_REAJUSTE');
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_REAJUSTE_MESES_APOS_INDICE';
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_REAJUSTE_VENCIDAS';
UPDATE SIS.Parametro SET VALOR = N'8' WHERE CHAVE = 'FIN_REAJUSTE_CASAS_FATOR';
UPDATE FIN.Reajuste SET SITUACAO = 'DESFEITO' WHERE SITUACAO = 'APLICADO';
DELETE v FROM CAD.Indice_Valor v WHERE v.ID_INDICE = @Ix AND v.MES IN (@M3, @M2, @M1, @Mes);
INSERT INTO CAD.Indice_Valor (ID_INDICE, MES, NUMERO_INDICE, ORIGEM) VALUES (@Ix, @M3, 1000, 'OFICIAL'), (@Ix, @M2, 1005, 'OFICIAL'), (@Ix, @M1, 1010, 'OFICIAL');
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF, CEP) VALUES (N'Empresa R27a Ltda', '11222333000181', N'Rua Um', N'10', N'Centro', N'Poços de Caldas', 'MG', '37701000'); SET @E = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, ID_BANCO, NUMERO, NUMERO_DV) VALUES (@E, N'Sicredi R27a', 'CORRENTE', @Banco, '12345', '6'); SET @K1 = SCOPE_IDENTITY();
INSERT INTO COBR.Convenio (ID_CONTA, COOPERATIVA, POSTO, BENEFICIARIO, SITUACAO, ESPECIE, DT_HOMOLOGACAO) VALUES (@K1, '0999', '11', '12345', 'PRODUCAO', 'DMI', @Hoje);
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO, CEP, LOGRADOURO, NUMERO, BAIRRO, CIDADE, UF) VALUES ('F', N'Cliente R27a', '52998224725', 1, 1, '37701004', N'Rua Dois', N'20', N'Centro', N'Poços de Caldas', 'MG'); SET @C = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL, ATIVO) VALUES (@C, 'EMAIL', N'cliente@exemplo.com.br', 1, 1);
INSERT INTO CAD.Centro_Custo (CODIGO, TIPO, DESCRICAO, ID_EMPRESA, ATIVO) VALUES ('99827', 'OBRA', N'Obra R27a', @E, 1); SET @CC = SCOPE_IDENTITY();
SET @PL = (SELECT TOP 1 v.ID_PLANO_CONTA FROM CAD.vw_CAD_Plano_Conta v WHERE v.TIPO = 'RECEITA' AND v.ATIVO_EFETIVO = 1 ORDER BY v.ID_PLANO_CONTA);
SET @J = (SELECT CONVERT(VARCHAR(10), DATEADD(DAY, 10 + 30 * n.N, @Hoje), 23) AS vencimento, CAST(1000 AS DECIMAL(18,2)) AS valor FROM (VALUES (0), (1), (2), (3), (4), (5)) n (N) ORDER BY n.N FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @Tipo = 'R', @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 25 - Obra', @ValorTotal = 6000, @Parcelas = @J, @AvisosConfirmados = @Conf;
SET @L = (SELECT ID FROM @g WHERE SUCESSO = 1);
INSERT @r SELECT N'preparo: venda nova com 6 parcelas', N'6', CONCAT((SELECT COUNT(*) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L), (SELECT CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END FROM @g)); DELETE @g;
SELECT @P1 = MAX(CASE WHEN NUMERO = 1 THEN ID_PARCELA END), @P5 = MAX(CASE WHEN NUMERO = 5 THEN ID_PARCELA END), @P6 = MAX(CASE WHEN NUMERO = 6 THEN ID_PARCELA END) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L;

-- 1) Prévia e recusas
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L;
INSERT @r SELECT N'abrir a janela: pede a data-base e já traz a lista preenchida', N'0|Informe o mês da data-base.|6|Mensal|6000.00|1/6 a 6/6',
       CONCAT(MAX(CONVERT(INT, OK)), '|', MAX(MSG), '|', COUNT(*), '|', MAX(TIPO_PARCELA), '|', SUM(VALOR_CONTRATO), '|', MIN(CONCAT(NUMERO_CONTRATO, '/', TOTAL_CONTRATO)), ' a ', MAX(CONCAT(NUMERO_CONTRATO, '/', TOTAL_CONTRATO))) FROM @p; DELETE @p;
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = -1, @IdLancamento = @L, @MesBase = @M3;
INSERT @r SELECT N'sem permissão: recusa, sem lista', N'0|S|1|S', CONCAT(MAX(CONVERT(INT, OK)), '|', CASE WHEN MAX(MSG) LIKE N'Você não tem permissão%' THEN 'S' ELSE MAX(MSG) END, '|', COUNT(*), '|', CASE WHEN MAX(ID_PARCELA) IS NULL THEN 'S' END) FROM @p; DELETE @p;
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = '1991-05-01';
INSERT @r SELECT N'data-base sem índice cadastrado: recusa e diz qual', N'0|O INCC-M de 05/1991 ainda não foi cadastrado (Cadastros › Índices de reajuste).', CONCAT(MAX(CONVERT(INT, OK)), '|', MAX(MSG)) FROM @p; DELETE @p;
SET @J = CONCAT('[{"id":', @P1, ',"numero":9,"total":4}]');
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M3, @Parcelas = @J;
INSERT @r SELECT N'nº maior que o total: recusa', N'0|S', CONCAT(MAX(CONVERT(INT, OK)), '|', CASE WHEN MAX(MSG) LIKE N'Parcela 1: confira o nº%' THEN 'S' ELSE MAX(MSG) END) FROM @p; DELETE @p;
SET @J = CONCAT('[{"id":', @P1, '},{"id":', @P1, '}]');
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M3, @Parcelas = @J;
INSERT @r SELECT N'parcela repetida: recusa', N'0|S', CONCAT(MAX(CONVERT(INT, OK)), '|', CASE WHEN MAX(MSG) LIKE N'Parcela repetida%' THEN 'S' ELSE MAX(MSG) END) FROM @p; DELETE @p;
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M3, @Parcelas = N'[{"id":-5}]';
INSERT @r SELECT N'parcela de outro lançamento: recusa', N'0|S', CONCAT(MAX(CONVERT(INT, OK)), '|', CASE WHEN MAX(MSG) LIKE N'Parcela de outro%' THEN 'S' ELSE MAX(MSG) END) FROM @p; DELETE @p;
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M3;
INSERT @r SELECT N'prévia completa: 6 a incluir, nada gravado, sem oferta (nenhum índice aplicado)', N'1|6|0|0|6 parcela(s) vão receber os dados.',
       CONCAT(MAX(CONVERT(INT, OK)), '|', SUM(CASE WHEN ACAO = 'INCLUIR' THEN 1 ELSE 0 END), '|', MAX(CONVERT(INT, OFERECE)), '|', (SELECT COUNT(*) FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.ID_LANCAMENTO = @L), '|', MAX(MSG)) FROM @p; DELETE @p;

-- 2) Gravação
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M3, @SomenteConferir = 0, @TotalPrevia = 5999;
INSERT @r SELECT N'total diferente da prévia: recusa', N'0|S', CONCAT(MAX(CONVERT(INT, OK)), '|', CASE WHEN MAX(MSG) LIKE N'Alguma parcela mudou%' THEN 'S' ELSE MAX(MSG) END) FROM @p; DELETE @p;
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M3, @SomenteConferir = 0, @TotalPrevia = 6000;
SET @D1 = (SELECT MAX(ID_DADOS) FROM @p);
INSERT @r SELECT N'grava: dados nas 6, valor igual, sem último índice, num lote', N'1|6|6000.00|0|6',
       CONCAT((SELECT MAX(CONVERT(INT, OK)) FROM @p), '|', COUNT(*), '|', SUM(x.VALOR), '|', COUNT(r.ULTIMO_MES_INDICE), '|',
              (SELECT l.QTD_REGISTROS FROM FIN.Reajuste_Dados g JOIN SIS.Lote l ON l.ID_LOTE = g.ID_LOTE WHERE g.ID_REAJUSTE_DADOS = @D1 AND l.ORIGEM = 'REAJUSTE_DADOS'))
FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.ID_LANCAMENTO = @L AND r.SOFRE_REAJUSTE = 1 AND r.ID_INDICE = @Ix AND r.MES_BASE = @M3 AND r.NUMERO_INDICE_BASE = 1000 AND r.VALOR_BASE = 1000 AND r.TIPO_PARCELA = N'Mensal'; DELETE @p;
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M3, @SomenteConferir = 0;
INSERT @r SELECT N'gravar de novo igual: nada mudou', N'0|Nada mudou: as parcelas já têm estes dados.', CONCAT(MAX(CONVERT(INT, OK)), '|', MAX(MSG)) FROM @p; DELETE @p;

-- 3) Ficha do lançamento (v1.6): os dados acompanham a parcela
SET @Base = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, CASE WHEN NUMERO = 5 THEN 1500 ELSE VALOR END AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO < 6 ORDER BY NUMERO FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @Historico = N'Mensal - Apto. 25 - Obra', @ValorTotal = 5500, @Parcelas = @Base, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'tirar parcela com dados: grava, os dados saem com ela', N'1|0|5', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END, '|', (SELECT COUNT(*) FROM FIN.Parcela_Reajuste WHERE ID_PARCELA = @P6), '|', (SELECT COUNT(*) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L)) FROM @g; DELETE @g;
INSERT @r SELECT N'as que ficam: total 5 e valor do contrato igual ao novo valor', N'5|0|1500.00', CONCAT(SUM(CASE WHEN r.QTD_PARCELAS = 5 AND r.NUMERO_PARCELA = x.NUMERO THEN 1 ELSE 0 END), '|', SUM(CASE WHEN r.VALOR_BASE <> x.VALOR THEN 1 ELSE 0 END), '|', MAX(r.VALOR_BASE)) FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.ID_LANCAMENTO = @L;
INSERT @d EXEC FIN.FIN_Reajuste_Dados_Desfazer @IdUsuario = @Geral, @IdReajusteDados = @D1, @Motivo = N'teste R27a';
INSERT @r SELECT N'desfazer depois de mexer na ficha: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'6 parcela(s) mudaram%' THEN 'S' ELSE MENSAGEM END) FROM @d; DELETE @d;

-- 4) O reajuste do mês pega a venda nova; depois disso, corrigir pede motivo
EXEC FIN.FIN_Reajuste_Aplicar @IdUsuario = @Geral, @MesIndice = @M1, @IdEmpresa = @E, @SomenteConferir = 0, @SemResultado = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @IdReajuste = @Rj OUTPUT, @QtdReajustadas = @Q OUTPUT;
INSERT @r SELECT N'reajuste do mês: as 5 parcelas da venda nova entram', N'1|5|5555.00', CONCAT(@Ok, '|', @Q, '|', (SELECT VALOR_TOTAL FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L), CASE WHEN @Ok = 0 THEN @Msg END);
SET @Base = (SELECT ID_PARCELA AS id, CONVERT(VARCHAR(10), DT_VENCIMENTO, 23) AS vencimento, VALOR AS valor FROM FIN.Parcela WHERE ID_LANCAMENTO = @L AND NUMERO < 5 ORDER BY NUMERO FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @ValorTotal = 4040, @Parcelas = @Base, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'tirar parcela já reajustada: recusa clara', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Parcela que já foi reajustada não pode ser retirada%' THEN 'S' ELSE MENSAGEM END) FROM @g; DELETE @g;
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M2, @AplicarUltimo = 1;
INSERT @r SELECT N'corrigir a data-base: prévia pede motivo e mostra o valor certo', N'1|1|1|1004.98|5527.38', CONCAT(MAX(CONVERT(INT, OK)), '|', MAX(CONVERT(INT, PEDE_MOTIVO)), '|', MAX(CONVERT(INT, OFERECE)), '|', MIN(VALOR_DEPOIS), '|', SUM(VALOR_DEPOIS)) FROM @p; DELETE @p;
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M2, @AplicarUltimo = 1, @SomenteConferir = 0;
INSERT @r SELECT N'corrigir sem motivo: recusa', N'0|S', CONCAT(MAX(CONVERT(INT, OK)), '|', CASE WHEN MAX(MSG) LIKE N'%informe o motivo%' THEN 'S' ELSE MAX(MSG) END) FROM @p; DELETE @p;
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L, @MesBase = @M2, @AplicarUltimo = 1, @SomenteConferir = 0, @Motivo = N'data-base errada', @TotalPrevia = 5527.38;
SET @D2 = (SELECT MAX(ID_DADOS) FROM @p);
INSERT @r SELECT N'corrigir com motivo: valor e total do lançamento certos', N'1|5527.38|5527.38|5', CONCAT((SELECT MAX(CONVERT(INT, OK)) FROM @p), (SELECT MAX(CASE WHEN OK = 0 THEN MSG END) FROM @p), '|', SUM(x.VALOR), '|', (SELECT VALOR_TOTAL FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L), '|', SUM(CASE WHEN r.ULTIMO_MES_INDICE = @M1 AND r.MES_BASE = @M2 THEN 1 ELSE 0 END)) FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.ID_LANCAMENTO = @L; DELETE @p;
INSERT @d EXEC FIN.FIN_Reajuste_Dados_Desfazer @IdUsuario = @Geral, @IdReajusteDados = @D2;
INSERT @r SELECT N'desfazer sem motivo: recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'Informe o motivo%' THEN 'S' ELSE MENSAGEM END) FROM @d; DELETE @d;
INSERT @d EXEC FIN.FIN_Reajuste_Dados_Desfazer @IdUsuario = @Geral, @IdReajusteDados = @D2, @Motivo = N'era a certa';
INSERT @r SELECT N'desfazer a correção: volta valor, data-base e fator', N'1|5555.00|5555.00|5', CONCAT((SELECT SUCESSO FROM @d), (SELECT CASE WHEN SUCESSO = 0 THEN MENSAGEM END FROM @d), '|', SUM(x.VALOR), '|', (SELECT VALOR_TOTAL FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L), '|', SUM(CASE WHEN r.MES_BASE = @M3 AND r.NUMERO_INDICE_BASE = 1000 AND r.ULTIMO_FATOR = 1.01 THEN 1 ELSE 0 END)) FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.ID_LANCAMENTO = @L; DELETE @d;
INSERT @d EXEC FIN.FIN_Reajuste_Desfazer @IdUsuario = @Geral, @IdReajuste = @Rj, @SomenteConferir = 1;
INSERT @r SELECT N'o reajuste do mês volta a poder ser desfeito', N'1|5|0', CONCAT(SUCESSO, '|', QTD, '|', QTD2) FROM @d; DELETE @d;
INSERT @li EXEC FIN.FIN_Reajuste_Dados_Listar @IdUsuario = @Geral, @IdLancamento = @L;
INSERT @r SELECT N'histórico do lançamento: 2 gravações, a última desfeita', N'2|DESFEITO|data-base errada|era a certa', CONCAT(COUNT(*), '|', MAX(CASE WHEN ID = @D2 THEN CONCAT(SITUACAO, '|', MOTIVO, '|', MOTIVO_D) END)) FROM @li;

-- 5) Venda lançada depois do reajuste: atualizar na hora, com o valor protegido
SET @J = (SELECT CONVERT(VARCHAR(10), DATEADD(DAY, 10 + 30 * n.N, @Hoje), 23) AS vencimento, CAST(1000 AS DECIMAL(18,2)) AS valor FROM (VALUES (0), (1), (2), (3), (4)) n (N) ORDER BY n.N FOR JSON PATH);
INSERT @g EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @Geral, @Tipo = 'R', @IdCentroCusto = @CC, @IdPessoa = @C, @IdPlanoConta = @PL, @DtEmissao = @Hoje, @Historico = N'Venda do apto. 30', @ValorTotal = 5000, @Parcelas = @J, @AvisosConfirmados = @Conf;
SET @L2 = (SELECT ID FROM @g WHERE SUCESSO = 1); DELETE @g;
SELECT @Q1 = MAX(CASE WHEN NUMERO = 1 THEN ID_PARCELA END), @Q2 = MAX(CASE WHEN NUMERO = 2 THEN ID_PARCELA END), @Q3 = MAX(CASE WHEN NUMERO = 3 THEN ID_PARCELA END), @Q4 = MAX(CASE WHEN NUMERO = 4 THEN ID_PARCELA END), @Q5 = MAX(CASE WHEN NUMERO = 5 THEN ID_PARCELA END) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L2;
SET @J = CONCAT('[', @Q2, ']');
INSERT @m EXEC COBR.COBR_Boleto_Emitir @IdUsuario = @Geral, @Parcelas = @J, @SomenteConferir = 0;
SET @J = CONCAT(N'[{"idParcela":', @Q3, N',"principal":300},{"idParcela":', @Q4, N',"principal":1000}]');
INSERT @bx EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K1, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = @Conf;
INSERT @r SELECT N'preparo: um boleto, uma parcial e uma paga', N'EMITIDO|1|PARCIAL|PAGA', CONCAT((SELECT MAX(CONCAT(SITUACAO, CASE WHEN SITUACAO <> 'EMITIDO' THEN CODIGO + ' ' + MENSAGEM END)) FROM @m), '|', (SELECT CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @bx), '|', (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @Q3), '|', (SELECT SITUACAO FROM FIN.Parcela WHERE ID_PARCELA = @Q4));
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L2, @MesBase = @M3;
INSERT @r SELECT N'sem lista: só as em aberto; oferece atualizar; tipo não reconhecido fica em branco', N'1|4|1|S||0', CONCAT(MAX(CONVERT(INT, OK)), '|', COUNT(*), '|', MAX(CONVERT(INT, OFERECE)), '|', CASE WHEN MAX(MES_ULTIMO) = @M1 THEN 'S' END, '|', MAX(TIPO_PARCELA), '|', MAX(QTD_VALOR)) FROM @p; DELETE @p;
SET @J = CONCAT(N'[{"id":', @Q1, N',"tipo":"aporte 2","numero":2,"total":4},{"id":', @Q2, N'},{"id":', @Q3, N'},{"id":', @Q4, N'},{"id":', @Q5, N',"valorContrato":900}]');
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L2, @MesBase = @M3, @TipoParcela = N'mensais', @Parcelas = @J, @AplicarUltimo = 1, @SomenteConferir = 0;
SET @D3 = (SELECT MAX(ID_DADOS) FROM @p);
INSERT @r SELECT N'marcadas, com o último índice: 2 mudam, 3 protegidas', N'1|5 parcela(s) com os dados de reajuste gravados; 2 mudaram de valor com o INCC-M de ' + RIGHT(CONVERT(NVARCHAR(10), @M1, 103), 7) + N'; 3 ficam com o valor de hoje.', CONCAT(MAX(CONVERT(INT, OK)), '|', MAX(MSG)) FROM @p;
INSERT @r SELECT N'motivo de cada protegida', N'boleto|parcial|recebida', CONCAT(MAX(CASE WHEN ID_PARCELA = @Q2 AND MENSAGEM LIKE N'%boleto ativo%' THEN 'boleto' END), '|', MAX(CASE WHEN ID_PARCELA = @Q3 AND MENSAGEM LIKE N'%baixa parcial%' THEN 'parcial' END), '|', MAX(CASE WHEN ID_PARCELA = @Q4 AND MENSAGEM LIKE N'%já recebida%' THEN 'recebida' END)) FROM @p; DELETE @p;
INSERT @r SELECT N'valores: 1010, 1000, 1000, 1000, 909; os cinco com dados', N'1010.00|1000.00|1000.00|1000.00|909.00|4919.00|5', CONCAT(MAX(CASE WHEN x.ID_PARCELA = @Q1 THEN x.VALOR END), '|', MAX(CASE WHEN x.ID_PARCELA = @Q2 THEN x.VALOR END), '|', MAX(CASE WHEN x.ID_PARCELA = @Q3 THEN x.VALOR END), '|', MAX(CASE WHEN x.ID_PARCELA = @Q4 THEN x.VALOR END), '|', MAX(CASE WHEN x.ID_PARCELA = @Q5 THEN x.VALOR END), '|', (SELECT VALOR_TOTAL FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L2), '|', COUNT(r.ID_PARCELA)) FROM FIN.Parcela x LEFT JOIN FIN.Parcela_Reajuste r ON r.ID_PARCELA = x.ID_PARCELA WHERE x.ID_LANCAMENTO = @L2;
INSERT @r SELECT N'tipo e nº por parcela; o resto com o tipo da janela', N'Aporte 2 2/4|Mensal 2/5|S|N', CONCAT((SELECT CONCAT(TIPO_PARCELA, ' ', NUMERO_PARCELA, '/', QTD_PARCELAS) FROM FIN.Parcela_Reajuste WHERE ID_PARCELA = @Q1), '|', (SELECT CONCAT(TIPO_PARCELA, ' ', NUMERO_PARCELA, '/', QTD_PARCELAS) FROM FIN.Parcela_Reajuste WHERE ID_PARCELA = @Q2), '|',
       (SELECT CASE WHEN ULTIMO_MES_INDICE = @M1 THEN 'S' ELSE 'N' END FROM FIN.Parcela_Reajuste WHERE ID_PARCELA = @Q1), '|', (SELECT CASE WHEN ULTIMO_MES_INDICE IS NULL THEN 'N' ELSE 'S' END FROM FIN.Parcela_Reajuste WHERE ID_PARCELA = @Q2));
INSERT @d EXEC FIN.FIN_Reajuste_Dados_Desfazer @IdUsuario = @Geral, @IdReajusteDados = @D3, @Motivo = N'teste R27a';
INSERT @r SELECT N'desfazer: valores voltam e as parcelas ficam sem dados', N'1|5000.00|5000.00|0', CONCAT((SELECT SUCESSO FROM @d), (SELECT CASE WHEN SUCESSO = 0 THEN MENSAGEM END FROM @d), '|', (SELECT SUM(VALOR) FROM FIN.Parcela WHERE ID_LANCAMENTO = @L2), '|', (SELECT VALOR_TOTAL FROM FIN.Lancamento WHERE ID_LANCAMENTO = @L2), '|', (SELECT COUNT(*) FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela x ON x.ID_PARCELA = r.ID_PARCELA WHERE x.ID_LANCAMENTO = @L2)); DELETE @d;

-- 6) Valor fixo, mês fechado, vencida fora do reajuste e conta a pagar
SET @J = CONCAT('[{"id":', @Q5, ',"tipo":"Entrada"}]');
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L2, @SofreReajuste = 0, @MesBase = @M3, @Parcelas = @J, @AplicarUltimo = 1, @SomenteConferir = 0;
INSERT @r SELECT N'valor fixo: grava sem índice nem data-base, valor igual', N'1|0|S|1000.00', CONCAT((SELECT MAX(CONVERT(INT, OK)) FROM @p), (SELECT MAX(CASE WHEN OK = 0 THEN MSG END) FROM @p), '|', r.SOFRE_REAJUSTE, '|', CASE WHEN r.ID_INDICE IS NULL AND r.MES_BASE IS NULL THEN 'S' END, '|', x.VALOR) FROM FIN.Parcela_Reajuste r JOIN FIN.Parcela x ON x.ID_PARCELA = r.ID_PARCELA WHERE r.ID_PARCELA = @Q5; DELETE @p;
UPDATE FIN.Reajuste SET INCLUI_VENCIDAS = 0, VENCIMENTO_DE = DATEADD(DAY, 20, @Hoje) WHERE ID_REAJUSTE = @Rj;
SET @J = CONCAT('[{"id":', @Q1, '},{"id":', @Q5, '}]');
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L2, @MesBase = @M3, @Parcelas = @J, @AplicarUltimo = 1;
INSERT @r SELECT N'vence antes do último reajuste: dados sim, valor não', N'1000.00|S|1010.00', CONCAT(MAX(CASE WHEN ID_PARCELA = @Q1 THEN VALOR_DEPOIS END), '|', MAX(CASE WHEN ID_PARCELA = @Q1 AND MENSAGEM LIKE N'Vence antes de%' THEN 'S' END), '|', MAX(CASE WHEN ID_PARCELA = @Q5 THEN VALOR_DEPOIS END)) FROM @p; DELETE @p;
UPDATE CAD.Plano_Conta SET CONTABIL = 1 WHERE ID_PLANO_CONTA = @PL;
INSERT INTO FIN.Mes_Fechado (ID_EMPRESA, MES, FECHADO) VALUES (@E, @Mes, 1);
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @L2, @MesBase = @M3, @Parcelas = @J, @AplicarUltimo = 1;
INSERT @r SELECT N'mês fechado: aceita os dados, o valor não muda', N'1|0|S', CONCAT(MAX(CONVERT(INT, OK)), '|', MAX(QTD_VALOR), '|', MAX(CASE WHEN MENSAGEM LIKE N'Mês % fechado%' THEN 'S' END)) FROM @p; DELETE @p;
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, ID_CENTRO_CUSTO, ID_PLANO_CONTA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('P', @E, @C, @CC, @PL, @Hoje, @Mes, 100, N'A pagar'); SET @LP = SCOPE_IDENTITY();
INSERT @p EXEC FIN.FIN_Reajuste_Dados_Gravar @IdUsuario = @Geral, @IdLancamento = @LP, @MesBase = @M3;
INSERT @r SELECT N'conta a pagar: recusa', N'0|Dados de reajuste só existem em contas a receber.', CONCAT(MAX(CONVERT(INT, OK)), '|', MAX(MSG)) FROM @p; DELETE @p;
INSERT @r SELECT N'auditoria registra os dados com o lote', N'S', CASE WHEN EXISTS (SELECT 1 FROM SIS.Auditoria a JOIN FIN.Reajuste_Dados g ON g.ID_LOTE = a.ID_LOTE WHERE g.ID_REAJUSTE_DADOS = @D1) THEN 'S' ELSE 'N' END;
INSERT @r SELECT N'transação do teste aberta e nenhum erro técnico', N'1|0', CONCAT(@@TRANCOUNT, '|', (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, 'FALHOU' AS RESULTADO FROM @r WHERE ISNULL(OBTIDO, N'?') <> ESPERADO ORDER BY N;
SELECT N, CASO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
SELECT TOP 5 ROTINA, ETAPA, NUMERO_ERRO, LINHA, MENSAGEM FROM SIS.Log_Erro WHERE ID_LOG_ERRO > @UltErro ORDER BY ID_LOG_ERRO DESC;
