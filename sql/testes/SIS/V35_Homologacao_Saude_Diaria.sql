/*******************************************************************************
  Teste       : Versão 3.5 - resumo diário do sistema (SIS_Saude_Diaria_Processar,
                rotina SAUDE_DIARIA, parâmetros SAUDE_DIARIA_*) e rotinas com os
                parâmetros opcionais de teste (SIS_Rotina_Processar v1.1).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 19/12/2026 (v1.0). Roda no LOCAL ou no ensaio. Não muda nada
                (ROLLBACK no fim).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(100), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @Antes INT, @Assunto NVARCHAR(400), @Corpo NVARCHAR(MAX);

INSERT @r SELECT N'procedure, rotina e parâmetros', N'1|DIARIA 07:30|SISTEMA_AVISO|S',
       CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id = OBJECT_ID('SIS.SIS_Saude_Diaria_Processar')) AS NVARCHAR(5))
       + N'|' + ISNULL((SELECT FREQUENCIA + N' ' + LEFT(CONVERT(NVARCHAR(8), HORARIO, 108), 5) FROM SIS.Rotina WHERE CODIGO = 'SAUDE_DIARIA'), N'-')
       + N'|' + ISNULL((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'SAUDE_DIARIA_GRUPO'), N'-')
       + N'|' + ISNULL((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'SAUDE_DIARIA_SEM_NOVIDADE'), N'-');
INSERT @r SELECT N'rotinas com @bRunLocal/@Hoje aceitas; outro parâmetro não', N'0',
       CAST((SELECT COUNT(*) FROM SIS.Rotina r CROSS APPLY (SELECT OBJECT_ID(r.PROCEDIMENTO, N'P') AS ID) o
             WHERE r.ATIVA = 1 AND EXISTS (SELECT 1 FROM sys.parameters p WHERE p.object_id = o.ID AND p.name NOT IN (N'@bRunLocal', N'@Hoje'))) AS NVARCHAR(5));

BEGIN TRAN;
UPDATE SIS.Parametro SET VALOR = N'SISTEMA_AVISO' WHERE CHAVE = 'SAUDE_DIARIA_GRUPO';
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'SAUDE_DIARIA_SEM_NOVIDADE';
INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO) VALUES (N'[TESTE].[V35_Saude]', 'teste', 1, N'Erro de teste <b>com tag</b>', 1, SYSDATETIME());
SET @Antes = (SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'SAUDE_DIARIA');
EXEC SIS.SIS_Saude_Diaria_Processar @bRunLocal = 1;
SELECT TOP 1 @Assunto = f.ASSUNTO, @Corpo = f.CORPO_HTML FROM SIS.Email_Fila f WHERE f.TIPO = 'SAUDE_DIARIA' ORDER BY f.ID_EMAIL DESC;
INSERT @r SELECT N'com erro: um e-mail de atenção', N'1|S', CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'SAUDE_DIARIA') - @Antes AS NVARCHAR(5))
       + N'|' + CASE WHEN @Assunto LIKE N'%atenção%' THEN N'S' ELSE ISNULL(@Assunto, N'-') END;
INSERT @r SELECT N'corpo: erros contados e texto do erro escapado (no LOCAL pode ficar fora dos 10 mais)', N'S|0',
       CASE WHEN @Corpo LIKE N'%Erros registrados:</b> [1-9]%' THEN N'S' ELSE N'N' END
       + N'|' + CAST(CHARINDEX(N'<b>com tag', ISNULL(@Corpo, N'')) AS NVARCHAR(10));

UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'SAUDE_DIARIA_SEM_NOVIDADE';
SET @Antes = (SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'SAUDE_DIARIA');
EXEC SIS.SIS_Saude_Diaria_Processar @bRunLocal = 1, @Hoje = '2000-01-02';
INSERT @r SELECT N'sem novidade e parâmetro N: não manda', N'0', CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'SAUDE_DIARIA') - @Antes AS NVARCHAR(5));
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'SAUDE_DIARIA_SEM_NOVIDADE';
EXEC SIS.SIS_Saude_Diaria_Processar @bRunLocal = 1, @Hoje = '2000-01-02';
SELECT TOP 1 @Assunto = f.ASSUNTO FROM SIS.Email_Fila f WHERE f.TIPO = 'SAUDE_DIARIA' ORDER BY f.ID_EMAIL DESC;
INSERT @r SELECT N'sem novidade e parâmetro S: "tudo certo"', N'1|S', CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE TIPO = 'SAUDE_DIARIA') - @Antes AS NVARCHAR(5))
       + N'|' + CASE WHEN @Assunto LIKE N'%tudo certo%' THEN N'S' ELSE ISNULL(@Assunto, N'-') END;
INSERT @r SELECT N'sem erro da própria rotina', N'0',
       CAST((SELECT COUNT(*) FROM SIS.Log_Erro WHERE ROTINA = N'[SIS].[SIS_Saude_Diaria_Processar]' AND DT_ERRO >= DATEADD(MINUTE, -2, SYSDATETIME())) AS NVARCHAR(5));
ROLLBACK;
SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO <> OBTIDO THEN 1 ELSE 0 END) AS FALHAS FROM @r;
