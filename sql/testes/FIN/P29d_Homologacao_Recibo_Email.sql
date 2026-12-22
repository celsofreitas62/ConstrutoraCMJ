/*******************************************************************************
  Teste       : P29d - recibo por e-mail ao cliente (banco)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 22/12/2026. Não deixa nada gravado (ROLLBACK no fim) nem manda e-mail.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (N INT IDENTITY(1,1), CASO NVARCHAR(120), ESPERADO NVARCHAR(600), OBTIDO NVARCHAR(1000));
DECLARE @c TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), AVISO NVARCHAR(400), ID_RECIBO BIGINT, NUMERO VARCHAR(20), VIA INT, DT_EMISSAO DATE, DT_PAGAMENTO DATE, FORMA VARCHAR(12),
                  VALOR DECIMAL(18,2), VALOR_EXTENSO NVARCHAR(600), ID_EMPRESA INT, EMPRESA_NOME NVARCHAR(150), EMPRESA_CNPJ VARCHAR(20), EMPRESA_ENDERECO NVARCHAR(400), CIDADE NVARCHAR(70),
                  ID_PESSOA INT, PESSOA_NOME NVARCHAR(150), PESSOA_CPF_CNPJ VARCHAR(20), RESSALVA NVARCHAR(1000), ASSINANTE NVARCHAR(150), CHEQUE_TEXTO NVARCHAR(400), ITENS NVARCHAR(MAX),
                  EMAIL_PARA NVARCHAR(2000), EMAIL_ASSUNTO NVARCHAR(400), EMAIL_TEXTO NVARCHAR(4000));
DECLARE @b TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID BIGINT, ID_MOVIMENTO BIGINT, ID_LOTE BIGINT, PENDENTE BIT, AVISOS NVARCHAR(MAX));
DECLARE @s TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID_SAIDA BIGINT, ID_EMAIL BIGINT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Hoje DATE = SYSDATETIME(), @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1), @D NVARCHAR(10) = CONVERT(NVARCHAR(10), SYSDATETIME(), 103);
DECLARE @E1 INT, @K INT, @C1 INT, @L1 BIGINT, @P1 BIGINT, @B1 BIGINT, @J NVARCHAR(MAX), @Fila INT, @Saidas INT, @Tela VARCHAR(200) = 'fin/lancamentos.html?tipo=R';

INSERT @r SELECT N'parâmetros 197 e 198', N'2', CAST(COUNT(*) AS NVARCHAR(5)) FROM SIS.Parametro WHERE CHAVE LIKE 'FIN[_]RECIBO[_]EMAIL[_]%' AND NUMERO IN (197, 198);

BEGIN TRAN;
UPDATE SIS.Modulo SET HABILITADO = 1 WHERE CODIGO IN ('CAD', 'BANCO', 'FIN');
UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO IN ('FIN_PAGAR', 'FIN_RECEBER');
UPDATE SIS.Parametro SET VALOR = N'Recibo {DATA} - {EMPRESA}' WHERE CHAVE = 'FIN_RECIBO_EMAIL_ASSUNTO';
UPDATE SIS.Parametro SET VALOR = N'Olá {CLIENTE},|recebemos {VALOR}.' WHERE CHAVE = 'FIN_RECIBO_EMAIL_TEXTO';
INSERT INTO CAD.Empresa (RAZAO_SOCIAL, CNPJ, CIDADE, UF, RODAPE_EMAIL) VALUES (N'Empresa P29d Ltda', '11222333000181', N'Poços de Caldas', 'MG', N'Fale com a obra'); SET @E1 = SCOPE_IDENTITY();
INSERT INTO BANCO.Conta (ID_EMPRESA, DESCRICAO, TIPO) VALUES (@E1, N'Caixa P29d', 'CAIXA'); SET @K = SCOPE_IDENTITY();
INSERT INTO CAD.Pessoa (TIPO_PESSOA, NOME, CPF_CNPJ, CLIENTE, ATIVO) VALUES ('F', N'Cliente P29d', '52998224725', 1, 1); SET @C1 = SCOPE_IDENTITY();
INSERT INTO FIN.Lancamento (TIPO, ID_EMPRESA, ID_PESSOA, DT_EMISSAO, DT_COMPETENCIA, VALOR_TOTAL, HISTORICO) VALUES ('R', @E1, @C1, @Hoje, @Mes, 1234.56, N'Apto 101'); SET @L1 = SCOPE_IDENTITY();
INSERT INTO FIN.Parcela (ID_LANCAMENTO, NUMERO, QTD_PARCELAS, DT_VENCIMENTO, VALOR) VALUES (@L1, 1, 1, @Hoje, 1234.56); SET @P1 = SCOPE_IDENTITY();
SET @J = CONCAT(N'[{"idParcela":', @P1, N',"principal":1234.56}]');
INSERT @b EXEC FIN.FIN_Baixa_Gravar @IdUsuario = @Geral, @DtPagamento = @Hoje, @IdConta = @K, @Forma = 'PIX', @Itens = @J, @AvisosConfirmados = N'CONTA_OUTRA_EMPRESA,PAGTO_ANTES_EMISSAO';
SELECT @B1 = ID FROM @b;
INSERT @r SELECT N'preparo: baixa', N'1', CONCAT(SUCESSO, CASE WHEN SUCESSO = 0 THEN MENSAGEM + AVISOS END) FROM @b;

-- destinatário sugerido
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B1, @Acao = 'ENVIAR', @SomenteConferir = 1;
INSERT @r SELECT N'cliente sem e-mail: destinatário vazio, assunto e texto prontos', N'1||Recibo ' + @D + N' - Empresa P29d Ltda|Olá Cliente P29d,' + NCHAR(10) + N'recebemos ' + SIS.fn_SIS_Formatar_Moeda(1234.56) + N'.',
       CONCAT(SUCESSO, '|', EMAIL_PARA, '|', EMAIL_ASSUNTO, '|', EMAIL_TEXTO) FROM @c; DELETE @c;
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR) VALUES (@C1, 'EMAIL', N'um@x.com'), (@C1, 'EMAIL', N'dois@x.com');
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B1, @Acao = 'ENVIAR', @SomenteConferir = 1;
INSERT @r SELECT N'sem cobrança e sem principal: o primeiro', N'um@x.com', EMAIL_PARA FROM @c; DELETE @c;
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, PRINCIPAL) VALUES (@C1, 'EMAIL', N'principal@x.com', 1);
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B1, @Acao = 'ENVIAR', @SomenteConferir = 1;
INSERT @r SELECT N'sem cobrança: o principal', N'principal@x.com', EMAIL_PARA FROM @c; DELETE @c;
INSERT INTO CAD.Pessoa_Contato (ID_PESSOA, TIPO, VALOR, RECEBE_COBRANCA, ATIVO) VALUES (@C1, 'EMAIL', N'cob1@x.com', 1, 1), (@C1, 'EMAIL', N'cob2@x.com', 1, 1), (@C1, 'EMAIL', N'velho@x.com', 1, 0);
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B1, @Acao = 'ENVIAR', @SomenteConferir = 1;
INSERT @r SELECT N'com cobrança: todos os ativos que recebem cobrança', N'cob1@x.com; cob2@x.com', EMAIL_PARA FROM @c; DELETE @c;
INSERT @c EXEC FIN.FIN_Recibo_Emitir @IdUsuario = @Geral, @IdBaixa = @B1, @Acao = 'IMPRIMIR', @SomenteConferir = 1;
INSERT @r SELECT N'imprimir não traz dados de e-mail', N'1|||', CONCAT(SUCESSO, '|', EMAIL_PARA, '|', EMAIL_ASSUNTO, '|', EMAIL_TEXTO) FROM @c; DELETE @c;

-- conferir antes de emitir
SELECT @Fila = COUNT(*) FROM SIS.Email_Fila; SELECT @Saidas = COUNT(*) FROM SIS.Saida;
INSERT @s EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = @Tela, @Acao = 'ENVIAR', @Formato = 'PDF', @Titulo = N'Recibo', @Para = N'errado', @SomenteConferir = 1;
INSERT @r SELECT N'conferir: endereço inválido recusa', N'0|S', CONCAT(SUCESSO, '|', CASE WHEN MENSAGEM LIKE N'%"errado"%' THEN 'S' ELSE MENSAGEM END) FROM @s; DELETE @s;
INSERT @s EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = @Tela, @Acao = 'ENVIAR', @Formato = 'PDF', @Titulo = N'Recibo', @Para = N'cob1@x.com', @SomenteConferir = 1;
INSERT @r SELECT N'conferir: aceita e não grava nada', N'1|0|0', CONCAT(SUCESSO, '|', (SELECT COUNT(*) FROM SIS.Email_Fila) - @Fila, '|', (SELECT COUNT(*) FROM SIS.Saida) - @Saidas) FROM @s; DELETE @s;
INSERT @s EXEC SIS.SIS_Saida_Gravar @IdUsuario = -1, @Tela = @Tela, @Acao = 'ENVIAR', @Formato = 'PDF', @Titulo = N'Recibo', @Para = N'cob1@x.com', @SomenteConferir = 1;
INSERT @r SELECT N'conferir: sem permissão recusa', N'0', CAST(SUCESSO AS NVARCHAR(1)) FROM @s; DELETE @s;

-- e-mail ao cliente
INSERT @s EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = @Tela, @Acao = 'ENVIAR', @Formato = 'PDF', @Titulo = N'Recibo nº 1', @Filtros = N'Empresa: filtro interno', @QtdLinhas = 1,
     @Arquivo = N'Recibo_1.pdf', @Caminho = N'C:\nao\existe\Recibo_1.pdf', @Para = N'cob1@x.com', @Assunto = N'Recibo', @Mensagem = N'Olá <Cliente>', @IdEmpresa = @E1, @AoCliente = 1, @Severidade = 'SUCESSO';
INSERT @r SELECT N'cliente: mensagem, anexo e contatos; sem tela, filtros, linhas e quem enviou', N'1|mensagem anexo contatos |1',
       CONCAT(s.SUCESSO, '|', CASE WHEN f.CORPO_HTML LIKE N'%Olá &lt;Cliente&gt;%' THEN 'mensagem ' END, CASE WHEN f.CORPO_HTML LIKE N'%Recibo[_]1.pdf%' THEN 'anexo ' END,
              CASE WHEN f.CORPO_HTML LIKE N'%Fale com a obra%' THEN 'contatos ' END, CASE WHEN f.CORPO_HTML LIKE N'%filtro interno%' THEN 'FILTROS ' END,
              CASE WHEN f.CORPO_HTML LIKE N'%Enviado por%' THEN 'ENVIADO ' END, CASE WHEN f.CORPO_HTML LIKE N'%(1 linha)%' THEN 'LINHAS ' END, '|',
              (SELECT COUNT(*) FROM SIS.Email_Fila_Anexo a WHERE a.ID_EMAIL = s.ID_EMAIL))
FROM @s s LEFT JOIN SIS.Email_Fila f ON f.ID_EMAIL = s.ID_EMAIL;
INSERT @r SELECT N'saída registrada com o filtro e o destinatário', N'Empresa: filtro interno|Para: cob1@x.com', CONCAT(x.FILTROS, '|', x.DESTINATARIOS) FROM @s s JOIN SIS.Saida x ON x.ID_SAIDA = s.ID_SAIDA; DELETE @s;
INSERT @s EXEC SIS.SIS_Saida_Gravar @IdUsuario = @Geral, @Tela = @Tela, @Acao = 'ENVIAR', @Formato = 'PDF', @Titulo = N'Lista', @Filtros = N'Empresa: filtro interno', @QtdLinhas = 1,
     @Arquivo = N'a.pdf', @Caminho = N'C:\nao\existe\a.pdf', @Para = N'cob1@x.com';
INSERT @r SELECT N'menu Saídas continua como era', N'1|S', CONCAT(s.SUCESSO, '|', CASE WHEN f.CORPO_HTML LIKE N'%(1 linha)%filtro interno%Enviado por%' THEN 'S' ELSE 'N' END) FROM @s s LEFT JOIN SIS.Email_Fila f ON f.ID_EMAIL = s.ID_EMAIL; DELETE @s;
INSERT @r SELECT N'transação do teste continua aberta', N'1', CAST(@@TRANCOUNT AS NVARCHAR(5));
IF @@TRANCOUNT > 0 ROLLBACK;

SELECT N, CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r ORDER BY N;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ISNULL(OBTIDO, N'?') <> ESPERADO THEN 1 ELSE 0 END) AS FALHOU FROM @r;
