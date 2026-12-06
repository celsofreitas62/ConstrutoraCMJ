/*******************************************************************************
  Teste       : P33b4 - permissão da planilha e da entrega do livro caixa
                conferida no banco (FIN_Livro_Caixa_Resumo v1.1, @Acao): só
                VER não baixa a planilha (EXPORTAR) nem registra/envia
                (ENVIAR); ação inválida recusa; o administrador passa nas três.
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 06/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL.
  Observação  : não muda nada (cada caso desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(150), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @R2 TABLE (MODO VARCHAR(10), NIVEL VARCHAR(10), ID_EMPRESA INT, EMPRESA NVARCHAR(120), ID_CONTA INT, CONTA NVARCHAR(200), TIPO_CONTA VARCHAR(10),
                   SALDO_ANTERIOR DECIMAL(18,2), ENTRADAS DECIMAL(18,2), SAIDAS DECIMAL(18,2), ABERTURA DECIMAL(18,2), SALDO_FINAL DECIMAL(18,2),
                   QTD_LINHAS INT, SALDO_SISTEMA DECIMAL(18,2), SALDO_EXTRATO DECIMAL(18,2), DT_SALDO_EXTRATO DATE, DIFERENCA_SISTEMA DECIMAL(18,2),
                   DT_DE DATE, DT_ATE DATE);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
-- usuário comum (perfil nível 0); no teste fica ativo e só com VER no livro
DECLARE @Usu INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                    WHERE p.NIVEL_ADMIN = 0 AND p.ATIVO = 1 AND u.INTERNO = 0 ORDER BY u.ATIVO DESC, u.ID_USUARIO);
DECLARE @Emp INT = (SELECT TOP 1 e.ID_EMPRESA FROM CAD.Empresa e ORDER BY e.ID_EMPRESA);
DECLARE @De DATE = '2026-10-01', @Ate DATE = '2026-10-31', @Msg NVARCHAR(400), @Caso INT = 1, @Nome NVARCHAR(150), @Esp NVARCHAR(100);

INSERT @r SELECT N'estrutura: parâmetro @Acao no resumo; usuário comum para o teste', N'1|S',
       CAST((SELECT COUNT(*) FROM sys.parameters WHERE object_id = OBJECT_ID(N'FIN.FIN_Livro_Caixa_Resumo') AND name = N'@Acao') AS NVARCHAR(5))
     + N'|' + CASE WHEN @Usu IS NULL THEN N'sem usuário de perfil nível 0' ELSE N'S' END;

WHILE @Usu IS NOT NULL AND @Caso <= 7
BEGIN
    BEGIN TRAN;
    UPDATE SIS.Item SET HABILITADO = 1, SO_TESTE = 0 WHERE CODIGO = 'FIN_LIVRO_CAIXA';
    UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN', 'BANCO');
    UPDATE SIS.Usuario SET ATIVO = 1, BLOQUEADO = 0 WHERE ID_USUARIO = @Usu;
    DELETE up FROM SIS.Usuario_Permissao up
    JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = up.ID_ITEM_ACAO JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
    WHERE up.ID_USUARIO = @Usu AND i.CODIGO = 'FIN_LIVRO_CAIXA';
    INSERT INTO SIS.Usuario_Permissao (ID_USUARIO, ID_ITEM_ACAO, TIPO)
    SELECT @Usu, ia.ID_ITEM_ACAO, CASE WHEN a.CODIGO = 'VER' THEN 'C' ELSE 'R' END
    FROM SIS.Item_Acao ia JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO
    WHERE i.CODIGO = 'FIN_LIVRO_CAIXA' AND a.CODIGO IN ('VER', 'EXPORTAR', 'ENVIAR');
    SET @Msg = N'passou';
    BEGIN TRY
        IF @Caso = 1 INSERT INTO @R2 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Usu, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate;
        IF @Caso = 2 INSERT INTO @R2 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Usu, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Acao = 'EXPORTAR';
        IF @Caso = 3 INSERT INTO @R2 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Usu, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Acao = 'ENVIAR';
        IF @Caso = 4 INSERT INTO @R2 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Acao = 'XPTO';
        IF @Caso = 5 INSERT INTO @R2 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Acao = 'EXPORTAR';
        IF @Caso = 6 INSERT INTO @R2 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Geral, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Acao = 'ENVIAR';
        IF @Caso = 7 INSERT INTO @R2 EXEC FIN.FIN_Livro_Caixa_Resumo @IdUsuario = @Usu, @IdEmpresa = @Emp, @DtDe = @De, @DtAte = @Ate, @Acao = '';
    END TRY
    BEGIN CATCH
        SET @Msg = ERROR_MESSAGE();
    END CATCH;
    IF @@TRANCOUNT > 0 ROLLBACK;
    SELECT @Nome = CASE @Caso WHEN 1 THEN N'só VER: o resumo abre (ação padrão VER)'
                              WHEN 2 THEN N'só VER: planilha (EXPORTAR) recusa'
                              WHEN 3 THEN N'só VER: entrega (ENVIAR) recusa'
                              WHEN 4 THEN N'ação inválida: recusa'
                              WHEN 5 THEN N'administrador: EXPORTAR passa'
                              WHEN 6 THEN N'administrador: ENVIAR passa'
                              ELSE N'ação vazia vale VER' END,
           @Esp  = CASE @Caso WHEN 2 THEN N'Você não tem permissão para baixar a planilha%'
                              WHEN 3 THEN N'Você não tem permissão para registrar ou enviar%'
                              WHEN 4 THEN N'Ação inválida%'
                              ELSE N'passou' END;
    INSERT @r SELECT @Nome, N'S', CASE WHEN @Msg LIKE @Esp THEN N'S' ELSE @Msg END;
    SET @Caso += 1;
END;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0',
       CAST((SELECT COUNT(*) FROM SIS.Usuario_Permissao up JOIN SIS.Item_Acao ia ON ia.ID_ITEM_ACAO = up.ID_ITEM_ACAO JOIN SIS.Item i ON i.ID_ITEM = ia.ID_ITEM
             WHERE up.ID_USUARIO = @Usu AND i.CODIGO = 'FIN_LIVRO_CAIXA' AND up.DT_CRIACAO >= DATEADD(MINUTE, -5, SYSDATETIME())) AS NVARCHAR(5));

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
