/*******************************************************************************
  Teste       : PF3 - permissões: usuário que só pode ver não grava nada; anexo,
                histórico e exclusão de lançamento só pela tela dele (contas a
                pagar ou a receber).
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 24/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL.
  Observação  : não muda nada (cada caso é desfeito com ROLLBACK).
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(120), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(400));
DECLARE @U INT = (SELECT ID_USUARIO FROM SIS.Usuario WHERE LOGIN = 'teste.tela04a'), @P INT;
DECLARE @LP BIGINT = (SELECT TOP 1 l.ID_LANCAMENTO FROM FIN.Lancamento l INNER JOIN FIN.Parcela p ON p.ID_LANCAMENTO = l.ID_LANCAMENTO WHERE l.TIPO = 'P' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL AND p.SITUACAO = 'ABERTA' ORDER BY l.ID_LANCAMENTO DESC);
DECLARE @LR BIGINT = (SELECT TOP 1 l.ID_LANCAMENTO FROM FIN.Lancamento l WHERE l.TIPO = 'R' AND l.SITUACAO = 'ATIVO' AND l.DT_EXCLUSAO IS NULL ORDER BY l.ID_LANCAMENTO DESC);

INSERT @r SELECT N'registro: conta a pagar pela tela dela', N'1', SIS.fn_SIS_Item_Tem_Registro('FIN_PAGAR', 'FIN.Lancamento', @LP);
INSERT @r SELECT N'registro: conta a pagar pela tela de receber', N'0', SIS.fn_SIS_Item_Tem_Registro('FIN_RECEBER', 'FIN.Lancamento', @LP);
INSERT @r SELECT N'registro: conta a receber pela tela dela', N'1', SIS.fn_SIS_Item_Tem_Registro('FIN_RECEBER', 'FIN.Lancamento', @LR);
INSERT @r SELECT N'registro: conta a receber pela tela de pagar', N'0', SIS.fn_SIS_Item_Tem_Registro('FIN_PAGAR', 'FIN.Lancamento', @LR);
INSERT @r SELECT N'registro: tabela de outra tela', N'0', SIS.fn_SIS_Item_Tem_Registro('CAD_PESSOA', 'FIN.Lancamento', @LP);
INSERT @r SELECT N'registro: parceiro', N'1', SIS.fn_SIS_Item_Tem_Registro('CAD_PESSOA', 'CAD.Pessoa', 1);

IF @U IS NOT NULL
BEGIN
    DECLARE @Casos TABLE (O INT IDENTITY, ACOES NVARCHAR(200), CASO NVARCHAR(120), ESPERADO NVARCHAR(200), CMD NVARCHAR(MAX));
    INSERT @Casos (ACOES, CASO, ESPERADO, CMD) VALUES
    -- só VER em tudo: nenhuma gravação passa
    (N'VER', N'só ver: cancelar lançamento', N'%não tem permissão%', N'DECLARE @x TABLE (S BIT, M NVARCHAR(400), I BIGINT); INSERT @x EXEC FIN.FIN_Lancamento_Cancelar @U, @LP, N''teste teste'';'),
    (N'VER', N'só ver: excluir lançamento', N'%não tem permissão%', N'DECLARE @x TABLE (S BIT, M NVARCHAR(400), I BIGINT, D DATE); INSERT @x EXEC SIS.SIS_Lixeira_Excluir @U, ''FIN_PAGAR'', N''FIN.Lancamento'', @LP, N''teste teste'';'),
    (N'VER', N'só ver: corrigir parceiro', N'%administrador%', N'DECLARE @x TABLE (S BIT, M NVARCHAR(400), I BIGINT, P BIT, A NVARCHAR(MAX)); INSERT @x EXEC FIN.FIN_Lancamento_Parceiro_Corrigir @IdUsuario = @U, @IdLancamento = @LP, @IdPessoa = 1689, @Motivo = N''teste teste'';'),
    (N'VER', N'só ver: incluir lançamento', N'%não tem permissão%', N'DECLARE @x TABLE (S BIT, M NVARCHAR(400), I BIGINT, P BIT, A NVARCHAR(MAX)); INSERT @x EXEC FIN.FIN_Lancamento_Gravar @IdUsuario = @U, @Tipo = ''P'', @Historico = N''x'';'),
    (N'VER', N'só ver: transferir', N'%não tem permissão%', N'DECLARE @x TABLE (S BIT, M NVARCHAR(400), I BIGINT, L BIGINT, P BIT, A NVARCHAR(MAX)); INSERT @x EXEC FIN.FIN_Transferencia_Gravar @IdUsuario = @U, @DtTransferencia = ''20261224'', @IdContaOrigem = 1, @IdContaDestino = 2, @Valor = 1;'),
    -- todas as ações, mas cada lançamento só pela tela dele
    (N'*', N'excluir conta a pagar pela tela de receber', N'%não exclui esse tipo%', N'DECLARE @x TABLE (S BIT, M NVARCHAR(400), I BIGINT, D DATE); INSERT @x EXEC SIS.SIS_Lixeira_Excluir @U, ''FIN_RECEBER'', N''FIN.Lancamento'', @LP, N''teste teste'';'),
    (N'*', N'histórico da conta a pagar pela tela de receber', N'%não mostra histórico%', N'EXEC SIS.SIS_Historico_Listar @U, ''FIN_RECEBER'', N''FIN.Lancamento'', @LP;'),
    (N'*', N'anexos da conta a pagar pela tela de receber', N'%não mostra anexos%', N'EXEC SIS.SIS_Anexo_Listar @U, ''FIN_RECEBER'', N''FIN.Lancamento'', @LP;');

    DECLARE @O INT = 1, @Ac NVARCHAR(200), @Ca NVARCHAR(120), @Es NVARCHAR(200), @Cm NVARCHAR(MAX), @Msg NVARCHAR(400);
    WHILE @O <= (SELECT MAX(O) FROM @Casos)
    BEGIN
        SELECT @Ac = ACOES, @Ca = CASO, @Es = ESPERADO, @Cm = CMD, @Msg = NULL FROM @Casos WHERE O = @O;
        IF @Cm LIKE N'DECLARE%' SET @Cm += N' SELECT @Msg = CONCAT(S, N''|'', M) FROM @x;';
        BEGIN TRAN;
        INSERT INTO SIS.Perfil (NOME, DESCRICAO, NIVEL_ADMIN) VALUES (N'Teste PF3', N'teste', 0);
        SET @P = SCOPE_IDENTITY();
        INSERT INTO SIS.Perfil_Permissao (ID_PERFIL, ID_ITEM_ACAO)
        SELECT @P, ia.ID_ITEM_ACAO FROM SIS.Item_Acao ia INNER JOIN SIS.Acao a ON a.ID_ACAO = ia.ID_ACAO WHERE @Ac = N'*' OR a.CODIGO = @Ac;
        UPDATE SIS.Usuario SET ID_PERFIL = @P WHERE ID_USUARIO = @U;
        DELETE FROM SIS.Usuario_Permissao WHERE ID_USUARIO = @U;
        BEGIN TRY
            EXEC sys.sp_executesql @Cm, N'@U INT, @LP BIGINT, @LR BIGINT, @Msg NVARCHAR(400) OUTPUT', @U, @LP, @LR, @Msg OUTPUT;
        END TRY
        BEGIN CATCH
            SET @Msg = N'0|' + ERROR_MESSAGE();
        END CATCH;
        IF @@TRANCOUNT > 0 ROLLBACK;
        INSERT @r SELECT @Ca, N'recusado', CASE WHEN @Msg LIKE N'0|' + @Es THEN N'recusado' ELSE ISNULL(@Msg, N'(nada)') END;
        SET @O += 1;
    END;
END;

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHOU' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TESTES, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
GO
