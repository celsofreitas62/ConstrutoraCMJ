/*******************************************************************************
  Teste       : P50 - número único dos parâmetros (SIS.Parametro.NUMERO, carga,
                lista, número nos e-mails)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 21/12/2026. Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK). O 1º resultado mostra o próximo número livre,
                para o parâmetro novo.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(300), OBTIDO NVARCHAR(400));
DECLARE @l TABLE (ID_PARAMETRO INT, NUMERO INT, CHAVE VARCHAR(60), VALOR NVARCHAR(4000), VALOR_PADRAO NVARCHAR(4000), TIPO VARCHAR(10), DESCRICAO NVARCHAR(400),
                  ID_MODULO INT, MODULO_CODIGO VARCHAR(20), MODULO_NOME NVARCHAR(100), EDITAVEL_ADMIN BIT, NIVEL_MINIMO TINYINT, OPCOES NVARCHAR(400),
                  DT_ALTERACAO DATETIME2(0), USUARIO_ALTERACAO NVARCHAR(100), ORDEM INT IDENTITY(1,1));
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @N INT, @Erro NVARCHAR(400);

SELECT MAX(NUMERO) + 1 AS PROXIMO_NUMERO_LIVRE FROM SIS.Parametro;

INSERT @r SELECT N'nenhum parâmetro sem número', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM SIS.Parametro WHERE NUMERO = 0;
INSERT @r SELECT N'nenhum número repetido', N'0', CAST(COUNT(*) - COUNT(DISTINCT NUMERO) AS NVARCHAR(10)) FROM SIS.Parametro;
INSERT @r SELECT N'números fixos (primeiro e último de cada módulo na criação)', N'1|16|17|118|119|188',
       CONCAT((SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'CENTRO_ENCERRADO_BLOQUEIA'), '|', (SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'SELETOR_LIMITE'), '|',
              (SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'AGENDA_ATUALIZAR_MIN'), '|', (SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'INICIO_VISAO_PADRAO'), '|',
              (SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'AMBIENTE'), '|', (SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'VERSAO_AVISO_GRUPO'));
INSERT @r SELECT N'índice único do número', N'1', CAST(COUNT(*) AS NVARCHAR(5)) FROM sys.indexes WHERE object_id = OBJECT_ID('SIS.Parametro') AND name = 'UX_Parametro_NUMERO' AND is_unique = 1;
INSERT @r SELECT N'a carga não ficou no histórico dos parâmetros', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM SIS.Auditoria WHERE TABELA = N'SIS.Parametro' AND CAMPO = N'NUMERO';

-- lista
INSERT @l EXEC SIS.SIS_Parametro_Listar @IdUsuario = @Geral;
INSERT @r SELECT N'lista: todos, com número', (SELECT CAST(COUNT(*) AS NVARCHAR(10)) FROM SIS.Parametro), CAST(COUNT(*) AS NVARCHAR(10)) FROM @l WHERE NUMERO > 0;
INSERT @r SELECT N'lista: em ordem de número dentro do módulo', N'0', CAST(COUNT(*) AS NVARCHAR(10)) FROM @l a JOIN @l b ON b.ORDEM > a.ORDEM AND b.ID_MODULO = a.ID_MODULO AND b.NUMERO < a.NUMERO;
DELETE @l;
SET @N = (SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'SENHA_TAMANHO_MINIMO');
DECLARE @T NVARCHAR(100) = CONVERT(NVARCHAR(10), @N);
INSERT @l EXEC SIS.SIS_Parametro_Listar @IdUsuario = @Geral, @Texto = @T;
INSERT @r SELECT N'lista: acha pelo número', N'1', CAST(COUNT(*) AS NVARCHAR(10)) FROM @l WHERE CHAVE = 'SENHA_TAMANHO_MINIMO';

-- número nos textos
INSERT @r SELECT N'texto: um parâmetro com ponto colado', CONCAT(N'parâmetro nº ', @N, N' – SENHA_TAMANHO_MINIMO.'), SIS.fn_SIS_Parametro_Numerar(N'parâmetro SENHA_TAMANHO_MINIMO.');
INSERT @r SELECT N'texto: nome contido em outro não confunde',
       CONCAT(N'(nº ', (SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'EMPRESA_LOGO'), N' – EMPRESA_LOGO, nº ', (SELECT NUMERO FROM SIS.Parametro WHERE CHAVE = 'EMPRESA_LOGO_EMAIL'), N' – EMPRESA_LOGO_EMAIL)'),
       SIS.fn_SIS_Parametro_Numerar(N'(EMPRESA_LOGO, EMPRESA_LOGO_EMAIL)');
INSERT @r SELECT N'texto: palavra comum e nome que não existe ficam iguais', N'o ambiente  de NAO_EXISTE;', SIS.fn_SIS_Parametro_Numerar(N'o ambiente  de NAO_EXISTE;');
INSERT @r SELECT N'texto: NULL e vazio', N'|', SIS.fn_SIS_Parametro_Numerar(NULL) + N'|' + SIS.fn_SIS_Parametro_Numerar(N'');

BEGIN TRAN;
UPDATE SIS.Parametro SET VALOR = N'TESTE' WHERE CHAVE = 'AMBIENTE';
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'AMBIENTE_TESTE_DICAS';
INSERT @r SELECT N'e-mail: a dica cita o número', N'S',
       CASE WHEN SIS.fn_SIS_Email_Aviso_Teste(N'a@b.com.br', 'LIXEIRA_AVISO', '') LIKE N'%nº ' + (SELECT CONVERT(NVARCHAR(10), NUMERO) FROM SIS.Parametro WHERE CHAVE = 'LIXEIRA_AVISO_DIAS') + N' – LIXEIRA[_]AVISO[_]DIAS%' THEN N'S' ELSE N'N' END;
ROLLBACK;

-- número repetido é recusado pelo banco
BEGIN TRAN;
SET @Erro = N'aceitou';
BEGIN TRY
    UPDATE SIS.Parametro SET NUMERO = 1 WHERE CHAVE = 'SENHA_TAMANHO_MINIMO';
END TRY
BEGIN CATCH
    SET @Erro = CASE WHEN ERROR_NUMBER() IN (2601, 2627) THEN N'recusou' ELSE ERROR_MESSAGE() END;
END CATCH;
IF @@TRANCOUNT > 0 ROLLBACK;
INSERT @r VALUES (N'número repetido: o banco recusa', N'recusou', @Erro);

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT SUM(CASE WHEN ESPERADO = OBTIDO THEN 1 ELSE 0 END) AS OK, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHOU FROM @r;
