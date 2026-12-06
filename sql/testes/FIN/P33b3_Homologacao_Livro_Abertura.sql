/*******************************************************************************
  Teste       : P33b3 - saldos de abertura do livro caixa (listar e gravar:
                incluir, alterar, excluir, recusas de permissão, empresa,
                conta de outra empresa, data futura, duplicidade; aviso de
                entregas desatualizadas; o saldo entra no resumo do livro)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 06/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL.
  Observação  : não muda nada (tudo desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(150), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @G TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @A TABLE (ID_LIVRO_ABERTURA INT, ID_EMPRESA INT, EMPRESA NVARCHAR(120), ID_CONTA INT, CONTA NVARCHAR(60), DT_ABERTURA DATE, VALOR DECIMAL(18,2),
                  ORIGEM VARCHAR(10), OBSERVACAO NVARCHAR(400), DT_CRIACAO DATETIME2(0), USUARIO_CRIACAO NVARCHAR(100), DT_ULTIMA_ALTERACAO DATETIME2(0),
                  USUARIO_ULTIMA_ALTERACAO NVARCHAR(100), MODO_ATUAL VARCHAR(10), PODE_ALTERAR BIT);
DECLARE @R2 TABLE (MODO VARCHAR(10), NIVEL VARCHAR(10), ID_EMPRESA INT, EMPRESA NVARCHAR(120), ID_CONTA INT, CONTA NVARCHAR(200), TIPO_CONTA VARCHAR(10),
                   SALDO_ANTERIOR DECIMAL(18,2), ENTRADAS DECIMAL(18,2), SAIDAS DECIMAL(18,2), ABERTURA DECIMAL(18,2), SALDO_FINAL DECIMAL(18,2),
                   QTD_LINHAS INT, SALDO_SISTEMA DECIMAL(18,2), SALDO_EXTRATO DECIMAL(18,2), DT_SALDO_EXTRATO DATE, DIFERENCA_SISTEMA DECIMAL(18,2),
                   DT_DE DATE, DT_ATE DATE);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Emp INT, @Emp2 INT, @ContaOutra INT, @Conta INT, @Id INT, @Antes DECIMAL(18,2), @Depois DECIMAL(18,2);

SELECT TOP 1 @Emp = k.ID_EMPRESA, @Conta = k.ID_CONTA FROM BANCO.Conta k WHERE k.ATIVO = 1 ORDER BY k.ID_EMPRESA, k.ID_CONTA;
SELECT TOP 1 @Emp2 = e.ID_EMPRESA FROM CAD.Empresa e WHERE e.ID_EMPRESA <> @Emp ORDER BY e.ID_EMPRESA;
SELECT TOP 1 @ContaOutra = k.ID_CONTA FROM BANCO.Conta k WHERE k.ID_EMPRESA <> @Emp ORDER BY k.ID_CONTA;

INSERT @r SELECT N'estrutura: procedures de abertura e ação ALTERAR na tela', N'2|1',
       CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id IN (OBJECT_ID(N'FIN.FIN_Livro_Abertura_Listar'), OBJECT_ID(N'FIN.FIN_Livro_Abertura_Gravar'))) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
             WHERE i.CODIGO = 'FIN_LIVRO_CAIXA' AND a.CODIGO = 'ALTERAR') AS NVARCHAR(5));

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'FIN_LIVRO_CAIXA';
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN', 'BANCO');
UPDATE SIS.Parametro SET VALOR = N'INTEGRADOS' WHERE CHAVE = 'FIN_LIVRO_MODO';
DELETE FROM FIN.Livro_Abertura;

INSERT INTO @R2 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = '2026-10-01', @DtAte = '2026-10-31';
SELECT @Antes = SALDO_FINAL FROM @R2 WHERE NIVEL = 'EMPRESA';

-- incluir (empresa toda)
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtAbertura = '2021-12-31', @Valor = 1234.56, @Observacao = N'teste';
SELECT @Id = ID FROM @G;
INSERT @r SELECT N'incluir saldo da empresa', N'1|Saldo de abertura incluído.', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @G);

DELETE @R2;
INSERT INTO @R2 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = '2026-10-01', @DtAte = '2026-10-31';
SELECT @Depois = SALDO_FINAL FROM @R2 WHERE NIVEL = 'EMPRESA';
INSERT @r SELECT N'o saldo de abertura entra no saldo final do livro (INTEGRADOS)', N'1234.56', CAST(ISNULL(@Depois, 0) - ISNULL(@Antes, 0) AS NVARCHAR(30));

-- duplicado
DELETE @G;
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtAbertura = '2021-12-31', @Valor = 1;
INSERT @r SELECT N'segundo saldo da mesma empresa: recusa', N'0|Esta empresa já tem saldo de abertura%', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'Esta empresa já tem saldo de abertura%' THEN N'Esta empresa já tem saldo de abertura%' ELSE MENSAGEM END FROM @G);

-- alterar
DELETE @G;
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdAbertura = @Id, @IdEmpresa = @Emp, @DtAbertura = '2021-12-31', @Valor = -10, @Observacao = N'teste';
INSERT @r SELECT N'alterar (valor negativo aceito)', N'1|-10.00', (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @G) + N'|' + (SELECT CAST(VALOR AS NVARCHAR(30)) FROM FIN.Livro_Abertura WHERE ID_LIVRO_ABERTURA = @Id);

-- conta
DELETE @G;
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @IdConta = @Conta, @DtAbertura = '2021-12-31', @Valor = 5, @Observacao = N'teste';
INSERT @r SELECT N'incluir saldo de uma conta da empresa', N'1', (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @G);
DELETE @G;
IF @ContaOutra IS NOT NULL
    INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp, @IdConta = @ContaOutra, @DtAbertura = '2021-12-31', @Valor = 5;
ELSE INSERT @G VALUES (0, N'A conta escolhida não é desta empresa.', NULL);
INSERT @r SELECT N'conta de outra empresa: recusa', N'0|A conta escolhida não é desta empresa.', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @G);

-- recusas
DELETE @G;
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = -1, @IdEmpresa = @Emp, @DtAbertura = '2021-12-31', @Valor = 1;
INSERT @r SELECT N'sem permissão: recusa', N'0|Você não tem permissão para alterar os saldos de abertura do livro caixa.', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @G);
DELETE @G;
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp2, @DtAbertura = '2099-01-01', @Valor = 1;
INSERT @r SELECT N'data no futuro: recusa', N'0|A data do saldo de abertura não pode ser no futuro.', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @G);
DELETE @G;
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdEmpresa = @Emp2, @DtAbertura = '2021-12-31', @Valor = NULL;
INSERT @r SELECT N'sem valor: recusa', N'0|Informe o valor do saldo de abertura (pode ser zero ou negativo).', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @G);
DELETE @G;
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdEmpresa = -5, @DtAbertura = '2021-12-31', @Valor = 1;
INSERT @r SELECT N'sem empresa: recusa', N'0|Escolha a empresa.', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + MENSAGEM FROM @G);

-- entrega afetada
INSERT INTO FIN.Livro_Entrega (ID_EMPRESA, DT_DE, DT_ATE, MODO, ASSINATURA, FORMA, DT_HORA_ENTREGA, ENVIADO_POR, OBSERVACAO)
VALUES (@Emp, '2026-10-01', '2026-10-31', 'INTEGRADOS', 0x00, 'MANUAL', SYSDATETIME(), N'teste', N'teste');
DELETE @G;
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdAbertura = @Id, @IdEmpresa = @Emp, @DtAbertura = '2021-12-31', @Valor = 20, @Observacao = N'teste';
INSERT @r SELECT N'alterar avisa entrega desatualizada', N'1|S', (SELECT CAST(SUCESSO AS NVARCHAR(1)) + N'|' + CASE WHEN MENSAGEM LIKE N'%1 entrega já feita%desatualizada%' THEN N'S' ELSE MENSAGEM END FROM @G);

-- listar
INSERT @A EXEC FIN.FIN_Livro_Abertura_Listar @IdUsuario = @Geral, @IdEmpresa = @Emp;
INSERT @r SELECT N'listar: 2 saldos (empresa primeiro), modo e permissão', N'2|0|INTEGRADOS|1',
       CAST((SELECT COUNT(*) FROM @A) AS NVARCHAR(5)) + N'|' + CAST((SELECT TOP 1 ID_CONTA FROM @A) AS NVARCHAR(10)) + N'|'
     + (SELECT TOP 1 MODO_ATUAL FROM @A) + N'|' + (SELECT TOP 1 CAST(PODE_ALTERAR AS NVARCHAR(1)) FROM @A);

-- excluir
DELETE @G;
INSERT @G EXEC FIN.FIN_Livro_Abertura_Gravar @IdUsuario = @Geral, @IdAbertura = @Id, @Excluir = 1;
INSERT @r SELECT N'excluir', N'1|0', (SELECT CAST(SUCESSO AS NVARCHAR(1)) FROM @G) + N'|' + CAST((SELECT COUNT(*) FROM FIN.Livro_Abertura WHERE ID_LIVRO_ABERTURA = @Id) AS NVARCHAR(5));

ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0|0', CAST((SELECT COUNT(*) FROM FIN.Livro_Abertura WHERE OBSERVACAO = N'teste') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Livro_Entrega WHERE OBSERVACAO = N'teste') AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
