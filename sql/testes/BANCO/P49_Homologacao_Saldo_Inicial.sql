/*******************************************************************************
  Teste       : P49 - corrigir o saldo inicial de conta com movimento
                (BANCO_Conta_Saldo_Inicial_Gravar, ação SALDO_INICIAL,
                BANCO_Conta_Gravar v1.4, e-mail, desfazer bloqueado).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 21/12/2026. Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT, SALDO_ANTES DECIMAL(18,2), DATA_ANTES VARCHAR(10), SALDO_DEPOIS DECIMAL(18,2), DATA_DEPOIS VARCHAR(10),
                  HOJE_ANTES DECIMAL(18,2), HOJE_DEPOIS DECIMAL(18,2), QTD_ENTRAM INT, QTD_SAEM INT);
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @Adm INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u INNER JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                    WHERE p.NIVEL_ADMIN >= 1 AND p.ATIVO = 1 AND u.ATIVO = 1 AND u.BLOQUEADO = 0 AND u.INTERNO = 0 ORDER BY p.NIVEL_ADMIN, u.ID_USUARIO);
DECLARE @Fin INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a');
DECLARE @Hoje DATE = CONVERT(DATE, SYSDATETIME());
DECLARE @D10 DATE = DATEADD(DAY, -10, @Hoje), @D5 DATE = DATEADD(DAY, -5, @Hoje), @D20 DATE = DATEADD(DAY, -20, @Hoje), @Fut DATE = DATEADD(DAY, 1, @Hoje);
DECLARE @D15 DATE = DATEADD(DAY, -15, @Hoje), @D7 DATE = DATEADD(DAY, -7, @Hoje), @D2 DATE = DATEADD(DAY, -2, @Hoje);
DECLARE @Mes DATE = DATEFROMPARTS(YEAR(@Hoje), MONTH(@Hoje), 1);
DECLARE @E INT, @C INT, @Emails INT, @Erros INT;

INSERT @r SELECT N'objeto, ação na tela, parâmetro e dica do e-mail', N'1|1|SISTEMA_AVISO|1',
       CONCAT(CASE WHEN OBJECT_ID('BANCO.BANCO_Conta_Saldo_Inicial_Gravar') IS NULL THEN 0 ELSE 1 END, '|',
              (SELECT COUNT(*) FROM SIS.Item_Acao ia INNER JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM AND i.CODIGO = 'BANCO_CONTA' INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'SALDO_INICIAL'), '|',
              (SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'BANCO_SALDO_INICIAL_AVISO_GRUPO'), '|',
              (SELECT COUNT(*) FROM SIS.Email_Tipo_Dica WHERE TIPO = 'SALDO_INICIAL'));
INSERT @r SELECT N'a ação nasce sem nenhum perfil comum', N'0',
       CAST((SELECT COUNT(*) FROM SIS.Perfil_Permissao pp INNER JOIN SIS.Perfil p ON p.ID_PERFIL = pp.ID_PERFIL AND p.NIVEL_ADMIN = 0
             INNER JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = pp.ID_ITEM_ACAO INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO AND a.CODIGO = 'SALDO_INICIAL') AS NVARCHAR(5));
INSERT @r SELECT N'histórico não desfaz o saldo inicial', N'SALDO_INICIAL,DT_SALDO_INICIAL', (SELECT CAMPOS_BLOQUEADOS FROM SIS.Tabela_Config WHERE TABELA = N'BANCO.Conta');
SET @Erros = (SELECT COUNT(*) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%Saldo_Inicial_Gravar%');

BEGIN TRAN;
SET @E = (SELECT TOP 1 e.ID_EMPRESA FROM CAD.Empresa e WHERE e.ATIVO = 1 ORDER BY e.ID_EMPRESA);
IF @E IS NULL OR @Adm IS NULL OR @Fin IS NULL
    INSERT @r SELECT N'pré-requisitos (empresa, administrador, usuário de teste)', N'OK', N'faltando';
ELSE
BEGIN
    UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('BANCO', 'FIN', 'CAD') AND HABILITADO = 0;
    UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO = 'BANCO_CONTA' AND HABILITADO = 0;
    UPDATE SIS.Parametro SET VALOR = N'SISTEMA_AVISO' WHERE CHAVE = 'BANCO_SALDO_INICIAL_AVISO_GRUPO';
    UPDATE FIN.Mes_Fechado SET FECHADO = 0 WHERE ID_EMPRESA = @E AND FECHADO = 1;

    INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO, SALDO_INICIAL, DT_SALDO_INICIAL) VALUES (@E, N'Caixa Teste P49', 'CAIXA', 100.00, @D10);
    SET @C = SCOPE_IDENTITY();
    INSERT INTO BANCO.Movimento (ID_CONTA, DT_MOVIMENTO, VALOR, TIPO, HISTORICO) VALUES (@C, @D15, 1000.00, 'AJUSTE', N'P49 antes'), (@C, @D7, 20.00, 'AJUSTE', N'P49 a'), (@C, @D2, -5.00, 'AJUSTE', N'P49 b');

    -- a gravação normal continua travada e aponta o botão
    INSERT @g EXEC BANCO.BANCO_Conta_Gravar @IdUsuario = @Adm, @IdConta = @C, @IdEmpresa = @E, @Descricao = N'Caixa Teste P49', @Tipo = 'CAIXA', @SaldoInicial = 200, @DtSaldoInicial = @D10;
    INSERT @r SELECT N'gravação normal: continua travada e aponta o botão', N'0/S', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%Corrigir saldo inicial%' THEN 'S' ELSE MENSAGEM END) FROM @g);

    -- recusas
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Fin, @C, 200, @D10, N'Teste do P49', 0;
    INSERT @r SELECT N'usuário comum: recusa', N'0/S', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%permissão%' THEN 'S' ELSE MENSAGEM END) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, -1, 200, @D10, N'Teste do P49', 0;
    INSERT @r SELECT N'conta que não existe: recusa', N'0/Conta não encontrada.', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', MENSAGEM) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 200, NULL, N'Teste do P49', 0;
    INSERT @r SELECT N'sem data: recusa', N'0/Informe a data do saldo inicial.', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', MENSAGEM) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 200, @Fut, N'Teste do P49', 0;
    INSERT @r SELECT N'data futura: recusa', N'0/A data do saldo inicial não pode ser futura.', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', MENSAGEM) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 100, @D10, N'Teste do P49', 0;
    INSERT @r SELECT N'igual ao atual: recusa', N'0/S', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'%nada a corrigir%' THEN 'S' ELSE MENSAGEM END) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 200, @D10, N'abc', 0;
    INSERT @r SELECT N'sem motivo: recusa', N'0/S', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'Informe o motivo%' THEN 'S' ELSE MENSAGEM END) FROM @s); DELETE @s;

    -- prévia: valor, data mais nova e data mais antiga
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 200, @D10, NULL, 1;
    INSERT @r SELECT N'prévia, só o valor: saldo de hoje antes e depois', N'1/115.00/215.00/0/0', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', HOJE_ANTES, '/', HOJE_DEPOIS, '/', QTD_ENTRAM, '/', QTD_SAEM) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 200, @D5, NULL, 1;
    INSERT @r SELECT N'prévia, data mais nova: um movimento sai do saldo', N'1/115.00/195.00/0/1', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', HOJE_ANTES, '/', HOJE_DEPOIS, '/', QTD_ENTRAM, '/', QTD_SAEM) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 0, @D20, NULL, 1;
    INSERT @r SELECT N'prévia, data mais antiga: um movimento entra no saldo', N'1/115.00/1015.00/1/0', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', HOJE_ANTES, '/', HOJE_DEPOIS, '/', QTD_ENTRAM, '/', QTD_SAEM) FROM @s); DELETE @s;
    INSERT @r SELECT N'prévia não grava', N'100.00', (SELECT CAST(SALDO_INICIAL AS NVARCHAR(20)) FROM BANCO.Conta WHERE ID_CONTA = @C);

    -- caixa fechado e mês fechado
    INSERT INTO BANCO.Caixa_Fechamento (ID_CONTA, DT_FECHAMENTO, SALDO_SISTEMA, SALDO_CONTADO, SITUACAO) VALUES (@C, @D2, 115, 115, 'FECHADO');
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 200, @D10, N'Teste do P49', 0;
    INSERT @r SELECT N'caixa fechado depois da data: recusa', N'0/S', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'O caixa desta conta está fechado até%' THEN 'S' ELSE MENSAGEM END) FROM @s); DELETE @s;
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 200, @Hoje, N'Teste do P49', 0;
    INSERT @r SELECT N'caixa fechado, nova data depois do fechamento: recusa (muda o que foi conferido)', N'0', (SELECT CAST(CAST(SUCESSO AS INT) AS NVARCHAR(1)) FROM @s); DELETE @s;
    DELETE FROM BANCO.Caixa_Fechamento WHERE ID_CONTA = @C;
    UPDATE FIN.Mes_Fechado SET FECHADO = 1 WHERE ID_EMPRESA = @E AND MES = @Mes;
    IF @@ROWCOUNT = 0 INSERT INTO FIN.Mes_Fechado (ID_EMPRESA, MES) VALUES (@E, @Mes);
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 200, @D10, N'Teste do P49', 1;
    INSERT @r SELECT N'mês fechado depois da data: recusa já na prévia', N'0/S', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', CASE WHEN MENSAGEM LIKE N'O mês % está fechado%' THEN 'S' ELSE MENSAGEM END) FROM @s); DELETE @s;
    UPDATE FIN.Mes_Fechado SET FECHADO = 0 WHERE ID_EMPRESA = @E AND MES = @Mes;

    -- gravação
    SET @Emails = (SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'SALDO_INICIAL');
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 250.55, @D5, N'Extrato do banco conferido <P49>', 0;
    INSERT @r SELECT N'gravação', N'1/Saldo inicial corrigido.', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', MENSAGEM) FROM @s);
    INSERT @r SELECT N'saldo de hoje igual ao da prévia e ao da função do saldo', N'245.55/245.55',
           (SELECT CONCAT((SELECT HOJE_DEPOIS FROM @s), '/', f.SALDO) FROM BANCO.fn_BANCO_Conta_Saldo(@C, @Hoje) f); DELETE @s;
    INSERT @r SELECT N'motivo registrado com antes e depois', N'S',
           (SELECT CASE WHEN COUNT(*) = 1 AND MAX(MENSAGEM) LIKE N'Saldo inicial de 100,00 em % para 250,55 em %' AND MAX(MOTIVO) LIKE N'Extrato do banco%' THEN 'S' ELSE CONCAT(COUNT(*), ' ', MAX(MENSAGEM)) END
            FROM SIS.Aviso_Confirmado WHERE TABELA = N'BANCO.Conta' AND ID_REGISTRO = @C AND CODIGO_REGRA = 'SALDO_INICIAL');
    INSERT @r SELECT N'auditoria: valor e data', N'2',
           CAST((SELECT COUNT(DISTINCT CAMPO) FROM SIS.Auditoria WHERE TABELA = N'BANCO.Conta' AND ID_REGISTRO = @C AND OPERACAO = 'A' AND CAMPO IN (N'SALDO_INICIAL', N'DT_SALDO_INICIAL')) AS NVARCHAR(5));
    INSERT @r SELECT N'e-mail na fila, com o motivo escapado', N'1/S',
           CONCAT((SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'SALDO_INICIAL') - @Emails, '/',
                  (SELECT TOP 1 CASE WHEN CORPO_HTML LIKE N'%&lt;P49&gt;%' AND CORPO_HTML LIKE N'%250,55%' THEN 'S' ELSE 'N' END FROM SIS.Email_Fila WHERE TIPO = 'SALDO_INICIAL' ORDER BY ID_EMAIL DESC));

    -- parâmetro vazio: grava sem e-mail
    UPDATE SIS.Parametro SET VALOR = N'' WHERE CHAVE = 'BANCO_SALDO_INICIAL_AVISO_GRUPO';
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 0, @D5, N'Zerar no teste', 0;
    INSERT @r SELECT N'grupo vazio: grava sem e-mail; saldo zero aceito', N'1/1',
           CONCAT((SELECT CAST(SUCESSO AS INT) FROM @s), '/', (SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'SALDO_INICIAL') - @Emails); DELETE @s;

    -- conta sem data (todo o movimento conta)
    UPDATE BANCO.Conta SET DT_SALDO_INICIAL = NULL WHERE ID_CONTA = @C;
    INSERT @s EXEC BANCO.BANCO_Conta_Saldo_Inicial_Gravar @Adm, @C, 10, @D10, N'Teste do P49', 0;
    INSERT @r SELECT N'conta que estava sem data', N'1/1015.00/25.00/0/1', (SELECT CONCAT(CAST(SUCESSO AS INT), '/', HOJE_ANTES, '/', HOJE_DEPOIS, '/', QTD_ENTRAM, '/', QTD_SAEM) FROM @s); DELETE @s;

    INSERT @r SELECT N'sem erro registrado', N'0', CAST((SELECT COUNT(*) FROM SIS.Log_Erro WHERE ROTINA LIKE N'%Saldo_Inicial_Gravar%') - @Erros AS NVARCHAR(5));
END;
IF @@TRANCOUNT > 0 ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
