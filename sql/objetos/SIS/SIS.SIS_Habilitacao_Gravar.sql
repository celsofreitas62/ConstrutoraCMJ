/*******************************************************************************
  Objeto      : [SIS].[SIS_Habilitacao_Gravar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Liga ou desliga um módulo ou uma tela para uso (pedido 5 do
                Celso; tela Sistema › Módulos e telas, P30): @Tipo 'MODULO'
                (código do módulo, ex.: FIN) ou 'TELA' (código do item, ex.:
                BANCO_CONCILIACAO).
                Regras:
                  - não desliga o que é protegido (módulo SIS e a tela
                    "Módulos e telas"), para o administrador geral nunca se
                    trancar fora;
                  - a licença manda: não liga módulo nem tela de módulo fora
                    da licença;
                  - dependências (SIS.Modulo_Dependencia): ligar um módulo
                    exige os módulos de que ele precisa; desligar um módulo de
                    que outro ligado precisa é recusado. Com @Cascata = 1 liga
                    (ou desliga) os outros junto;
                  - @SoTeste = 1 (só tela ligada): aparece só para os usuários
                    de teste (SIS.Usuario.TESTADOR) e para o nível 2;
                  - motivo obrigatório (parâmetro MODULOS_MOTIVO_OBRIGATORIO);
                    fica na linha (MOTIVO_HABILITACAO) e na auditoria;
                  - desligar só esconde: nenhum dado é apagado;
                  - cada mudança vai para SIS.Habilitacao_Historico (aba
                    Histórico), além da auditoria;
                  - tela nova ainda não revisada (DT_HABILITACAO vazia) pode
                    ser "mantida desligada": grava o motivo e sai do aviso de
                    telas novas.
                @Conferir = 1: não grava; devolve o que vai acontecer
                (AFETADOS em JSON, QTD_USUARIOS que perdem acesso) para a tela
                pedir a confirmação.
                Permissão: SIS_MODULO / ALTERAR (só o administrador geral).
                Devolve 1 linha: SUCESSO, MENSAGEM, PRECISA_CONFIRMAR,
                QTD_USUARIOS, AFETADOS (JSON: TIPO, CODIGO, NOME, EFEITO).

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02c).
    v1.1 (05/12/2026) - P30: licença conferida ao ligar, dependências entre
                        módulos (com cascata), só para teste, motivo
                        obrigatório, prévia (@Conferir), revisão de tela nova
                        ("manter desligada") e usuários afetados.
    v1.2 (06/12/2026) - DROP das #temp no CATCH só com XACT_STATE() <> -1 (regra
                        19; a transação condenada não aceita escrita).

  Homologação (LOCAL): ver sql/testes/SIS/P30_Homologacao_Modulos.sql.
    -- EXEC SIS.SIS_Habilitacao_Gravar @IdUsuario = 2, @Tipo = 'MODULO', @Codigo = 'BANCO', @Habilitado = 0, @Conferir = 1;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Habilitacao_Gravar]
    @IdUsuario   INT,
    @Tipo        VARCHAR(10),
    @Codigo      VARCHAR(40),
    @Habilitado  BIT,
    @SoTeste     BIT           = 0,
    @Motivo      NVARCHAR(400) = N'',
    @Cascata     BIT           = 0,
    @Conferir    BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc     NVARCHAR(128) = N'[SIS].[SIS_Habilitacao_Gravar]';
    DECLARE @EtapaAtual   VARCHAR(100)  = 'Validação';
    DECLARE @Recusa       NVARCHAR(400) = N'';
    DECLARE @Usuario      NVARCHAR(100);
    DECLARE @Agora        DATETIME2(0)  = SYSDATETIME();
    DECLARE @IdModulo     INT;
    DECLARE @IdItem       INT;
    DECLARE @NomeAlvo     NVARCHAR(80)  = N'';
    DECLARE @ModuloLic    BIT           = 0;
    DECLARE @ModuloHab    BIT           = 0;
    DECLARE @ModuloNome   NVARCHAR(60)  = N'';
    DECLARE @HabAtual     BIT           = 0;
    DECLARE @SoTesteAtual BIT           = 0;
    DECLARE @Revisado     BIT           = 1;
    DECLARE @QtdCascata   INT           = 0;
    DECLARE @ListaCascata NVARCHAR(400) = N'';
    DECLARE @QtdUsuarios  INT           = 0;
    DECLARE @Afetados     NVARCHAR(MAX) = N'[]';
    DECLARE @Mensagem     NVARCHAR(400) = N'';
    DECLARE @Linhas       INT           = 0;
    DECLARE @MotivoJunto  NVARCHAR(400);
    DECLARE @Saida TABLE (TIPO VARCHAR(10), CODIGO VARCHAR(40), NOME NVARCHAR(100), HAB_ANTES BIT, HAB_DEPOIS BIT,
                          TESTE_ANTES BIT, TESTE_DEPOIS BIT, MOTIVO NVARCHAR(400));

    BEGIN TRY
        DROP TABLE IF EXISTS #Mudanca;
        CREATE TABLE #Mudanca
        (
            TIPO       VARCHAR(10)   NOT NULL,
            ID         INT           NOT NULL,
            CODIGO     VARCHAR(40)   NOT NULL,
            NOME       NVARCHAR(80)  NOT NULL,
            HABILITADO BIT           NOT NULL,
            SO_TESTE   BIT           NOT NULL,
            PRINCIPAL  BIT           NOT NULL,
            EFEITO     NVARCHAR(200) NOT NULL
        );

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_MODULO', 'ALTERAR') = 0
            SET @Recusa = N'Você não tem permissão para ligar ou desligar módulos e telas.';

        SET @Usuario    = SIS.fn_SIS_Usuario_Login(@IdUsuario);
        SET @Tipo       = UPPER(LTRIM(RTRIM(ISNULL(@Tipo, ''))));
        SET @Codigo     = UPPER(LTRIM(RTRIM(ISNULL(@Codigo, ''))));
        SET @Habilitado = ISNULL(@Habilitado, 0);
        SET @SoTeste    = CASE WHEN @Tipo = 'TELA' AND @Habilitado = 1 THEN ISNULL(@SoTeste, 0) ELSE 0 END;
        SET @Motivo     = LTRIM(RTRIM(ISNULL(@Motivo, N'')));
        SET @Cascata    = ISNULL(@Cascata, 0);
        SET @Conferir   = ISNULL(@Conferir, 0);

        IF @Recusa = N'' AND @Tipo NOT IN ('MODULO', 'TELA')
            SET @Recusa = N'Informe se é módulo ou tela.';

        IF @Recusa = N'' AND @Tipo = 'MODULO'
            SELECT @IdModulo = m.ID_MODULO, @NomeAlvo = m.NOME, @ModuloLic = m.LIBERADO_LICENCA, @ModuloHab = m.HABILITADO,
                   @ModuloNome = m.NOME, @HabAtual = m.HABILITADO, @Revisado = CASE WHEN m.DT_HABILITACAO IS NULL THEN 0 ELSE 1 END
            FROM SIS.Modulo m
            WHERE m.CODIGO = @Codigo AND m.ATIVO = 1;

        IF @Recusa = N'' AND @Tipo = 'TELA'
            SELECT @IdItem = i.ID_ITEM, @IdModulo = m.ID_MODULO, @NomeAlvo = i.NOME, @ModuloLic = m.LIBERADO_LICENCA,
                   @ModuloHab = m.HABILITADO, @ModuloNome = m.NOME, @HabAtual = i.HABILITADO, @SoTesteAtual = i.SO_TESTE,
                   @Revisado = CASE WHEN i.DT_HABILITACAO IS NULL THEN 0 ELSE 1 END
            FROM SIS.Item i
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = i.ID_MODULO
            WHERE i.CODIGO = @Codigo AND i.TIPO = 'TELA' AND i.ATIVO = 1;

        IF @Recusa = N'' AND @IdModulo IS NULL
            SET @Recusa = CASE WHEN @Tipo = 'MODULO' THEN N'Módulo não encontrado.' ELSE N'Tela não encontrada.' END;

        IF @Recusa = N'' AND ((@Tipo = 'MODULO' AND @Codigo = 'SIS') OR (@Tipo = 'TELA' AND @Codigo = 'SIS_MODULO'))
           AND (@Habilitado = 0 OR @SoTeste = 1)
            SET @Recusa = N'Este item é protegido: não pode ser desligado nem ficar só para teste.';

        IF @Recusa = N'' AND @Habilitado = 1 AND @ModuloLic = 0
            SET @Recusa = N'O módulo ' + @ModuloNome + N' não está na licença: não pode ser ligado.';

        IF @Recusa = N'' AND @Conferir = 0 AND @Motivo = N'' AND SIS.fn_SIS_Parametro_SN('MODULOS_MOTIVO_OBRIGATORIO') = 1
            SET @Recusa = N'Informe o motivo (fica no histórico).';

        IF @Recusa <> N''
        BEGIN
            SELECT CAST(0 AS BIT) AS SUCESSO, CAST(@Recusa AS NVARCHAR(400)) AS MENSAGEM, CAST(0 AS BIT) AS PRECISA_CONFIRMAR,
                   CAST(0 AS INT) AS QTD_USUARIOS, CAST(N'[]' AS NVARCHAR(MAX)) AS AFETADOS;
            DROP TABLE IF EXISTS #Mudanca;
            RETURN;
        END;

        SET @EtapaAtual = 'Montagem das mudanças';
        INSERT INTO #Mudanca (TIPO, ID, CODIGO, NOME, HABILITADO, SO_TESTE, PRINCIPAL, EFEITO)
        VALUES (@Tipo, ISNULL(@IdItem, @IdModulo), @Codigo, @NomeAlvo, @Habilitado, @SoTeste, 1,
                CASE WHEN @Habilitado = @HabAtual AND @SoTeste = @SoTesteAtual THEN N'Continua como está'
                     WHEN @Habilitado = 0 THEN N'Desligado'
                     WHEN @SoTeste = 1 THEN N'Ligado só para teste'
                     ELSE N'Ligado para todos' END);

        -- Ligar módulo: módulos de que ele precisa (em cadeia) e que estão desligados
        IF @Tipo = 'MODULO' AND @Habilitado = 1
        BEGIN
            WITH Req AS
            (
                SELECT d.ID_MODULO_REQUERIDO AS ID_MODULO, 1 AS NIVEL
                FROM SIS.Modulo_Dependencia d WHERE d.ID_MODULO = @IdModulo AND d.ATIVO = 1
                UNION ALL
                SELECT d.ID_MODULO_REQUERIDO, r.NIVEL + 1
                FROM Req r INNER JOIN SIS.Modulo_Dependencia d ON d.ID_MODULO = r.ID_MODULO AND d.ATIVO = 1
                WHERE r.NIVEL < 10
            )
            INSERT INTO #Mudanca (TIPO, ID, CODIGO, NOME, HABILITADO, SO_TESTE, PRINCIPAL, EFEITO)
            SELECT DISTINCT 'MODULO', m.ID_MODULO, m.CODIGO, m.NOME, CAST(1 AS BIT), CAST(0 AS BIT), CAST(0 AS BIT),
                   CASE WHEN m.LIBERADO_LICENCA = 0 THEN N'Fora da licença' ELSE N'Ligado junto (é necessário)' END
            FROM Req r
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = r.ID_MODULO
            WHERE m.HABILITADO = 0 AND m.ATIVO = 1;

            IF EXISTS (SELECT 1 FROM #Mudanca x WHERE x.EFEITO = N'Fora da licença')
            BEGIN
                SELECT CAST(0 AS BIT) AS SUCESSO,
                       CAST(N'Não dá para ligar: precisa de módulo fora da licença (' +
                            ISNULL(STUFF((SELECT N', ' + x.NOME FROM #Mudanca x WHERE x.EFEITO = N'Fora da licença' FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'') + N').' AS NVARCHAR(400)) AS MENSAGEM,
                       CAST(0 AS BIT) AS PRECISA_CONFIRMAR, CAST(0 AS INT) AS QTD_USUARIOS, CAST(N'[]' AS NVARCHAR(MAX)) AS AFETADOS;
                DROP TABLE IF EXISTS #Mudanca;
                RETURN;
            END;
        END;

        -- Desligar módulo: módulos ligados que precisam dele (em cadeia)
        IF @Tipo = 'MODULO' AND @Habilitado = 0
        BEGIN
            WITH Dep AS
            (
                SELECT d.ID_MODULO, 1 AS NIVEL
                FROM SIS.Modulo_Dependencia d WHERE d.ID_MODULO_REQUERIDO = @IdModulo AND d.ATIVO = 1
                UNION ALL
                SELECT d.ID_MODULO, r.NIVEL + 1
                FROM Dep r INNER JOIN SIS.Modulo_Dependencia d ON d.ID_MODULO_REQUERIDO = r.ID_MODULO AND d.ATIVO = 1
                WHERE r.NIVEL < 10
            )
            INSERT INTO #Mudanca (TIPO, ID, CODIGO, NOME, HABILITADO, SO_TESTE, PRINCIPAL, EFEITO)
            SELECT DISTINCT 'MODULO', m.ID_MODULO, m.CODIGO, m.NOME, CAST(0 AS BIT), CAST(0 AS BIT), CAST(0 AS BIT), N'Desligado junto (precisa deste)'
            FROM Dep r
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = r.ID_MODULO
            WHERE m.HABILITADO = 1 AND m.ATIVO = 1 AND m.CODIGO <> 'SIS';
        END;

        SELECT @QtdCascata = COUNT(*) FROM #Mudanca x WHERE x.PRINCIPAL = 0;
        SET @ListaCascata = ISNULL(STUFF((SELECT N', ' + x.NOME FROM #Mudanca x WHERE x.PRINCIPAL = 0 ORDER BY x.NOME
                                          FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(400)'), 1, 2, N''), N'');

        -- Usuários que perdem o acesso (hoje veem alguma tela que vai sumir para eles)
        SET @EtapaAtual = 'Usuários afetados';
        SELECT @QtdUsuarios = COUNT(DISTINCT v.ID_USUARIO)
        FROM SIS.vw_SIS_Permissao_Efetiva v
        INNER JOIN SIS.Usuario u ON u.ID_USUARIO = v.ID_USUARIO
        INNER JOIN SIS.Perfil  p ON p.ID_PERFIL  = u.ID_PERFIL
        WHERE v.ACAO_CODIGO = 'VER'
          AND (   v.ID_MODULO IN (SELECT x.ID FROM #Mudanca x WHERE x.TIPO = 'MODULO' AND x.HABILITADO = 0)
               OR (@Tipo = 'TELA' AND v.ID_ITEM = @IdItem AND (@Habilitado = 0 OR (@SoTeste = 1 AND u.TESTADOR = 0 AND p.NIVEL_ADMIN < 2))));

        SET @Afetados = ISNULL((SELECT x.TIPO, x.CODIGO, x.NOME, x.EFEITO, x.PRINCIPAL
                                FROM #Mudanca x ORDER BY x.PRINCIPAL DESC, x.NOME
                                FOR JSON PATH), N'[]');

        SET @Mensagem =
            CASE WHEN @Habilitado = @HabAtual AND @SoTeste = @SoTesteAtual AND @QtdCascata = 0
                 THEN CASE WHEN @Revisado = 0 THEN N'Fica como está; a tela sai do aviso de telas novas.' ELSE N'Nenhuma alteração.' END
                 WHEN @Habilitado = 1 AND @QtdCascata > 0 THEN N'Para ligar ' + @NomeAlvo + N' é preciso ligar junto: ' + @ListaCascata + N'.'
                 WHEN @Habilitado = 0 AND @QtdCascata > 0 THEN N'Desligar ' + @NomeAlvo + N' desliga junto: ' + @ListaCascata + N'.'
                 WHEN @Habilitado = 0 THEN @NomeAlvo + N' deixa de aparecer no menu. Nenhum dado é apagado.'
                 WHEN @SoTeste = 1 THEN @NomeAlvo + N' aparece só para os usuários de teste e o administrador geral.'
                 ELSE @NomeAlvo + N' aparece para quem tem permissão no perfil.' END
            + CASE WHEN @Habilitado = 1 AND @Tipo = 'TELA' AND @ModuloHab = 0
                   THEN N' Atenção: o módulo ' + @ModuloNome + N' está desligado; a tela só aparece quando ele for ligado.' ELSE N'' END
            + CASE WHEN @QtdUsuarios > 0 THEN N' ' + CONVERT(NVARCHAR(10), @QtdUsuarios) + N' usuário(s) perdem o acesso.' ELSE N'' END;

        -- Prévia, ou cascata sem a confirmação
        IF @Conferir = 1 OR (@QtdCascata > 0 AND @Cascata = 0)
        BEGIN
            SELECT CAST(CASE WHEN @Conferir = 1 THEN 1 ELSE 0 END AS BIT) AS SUCESSO,
                   CAST(LEFT(@Mensagem, 400) AS NVARCHAR(400)) AS MENSAGEM,
                   CAST(CASE WHEN @QtdCascata > 0 OR @QtdUsuarios > 0 THEN 1 ELSE 0 END AS BIT) AS PRECISA_CONFIRMAR,
                   CAST(@QtdUsuarios AS INT) AS QTD_USUARIOS,
                   CAST(@Afetados AS NVARCHAR(MAX)) AS AFETADOS;
            DROP TABLE IF EXISTS #Mudanca;
            RETURN;
        END;

        SET @EtapaAtual = 'Gravação';
        SET @MotivoJunto = LEFT(N'Junto com ' + @NomeAlvo + N': ' + @Motivo, 400);

        BEGIN TRANSACTION;

            UPDATE m
               SET m.HABILITADO = x.HABILITADO,
                   m.MOTIVO_HABILITACAO = CASE WHEN x.PRINCIPAL = 1 THEN @Motivo ELSE @MotivoJunto END,
                   m.DT_HABILITACAO = @Agora, m.USUARIO_HABILITACAO = @Usuario,
                   m.DT_ALTERACAO = @Agora, m.USUARIO_ALTERACAO = @Usuario
            OUTPUT 'MODULO', inserted.CODIGO, inserted.NOME, deleted.HABILITADO, inserted.HABILITADO, CAST(0 AS BIT), CAST(0 AS BIT), inserted.MOTIVO_HABILITACAO
              INTO @Saida (TIPO, CODIGO, NOME, HAB_ANTES, HAB_DEPOIS, TESTE_ANTES, TESTE_DEPOIS, MOTIVO)
            FROM SIS.Modulo m
            INNER JOIN #Mudanca x ON x.TIPO = 'MODULO' AND x.ID = m.ID_MODULO
            WHERE m.HABILITADO <> x.HABILITADO OR m.DT_HABILITACAO IS NULL;
            SET @Linhas = @@ROWCOUNT;

            UPDATE i
               SET i.HABILITADO = x.HABILITADO, i.SO_TESTE = x.SO_TESTE,
                   i.MOTIVO_HABILITACAO = @Motivo,
                   i.DT_HABILITACAO = @Agora, i.USUARIO_HABILITACAO = @Usuario,
                   i.DT_ALTERACAO = @Agora, i.USUARIO_ALTERACAO = @Usuario
            OUTPUT 'TELA', inserted.CODIGO, inserted.NOME, deleted.HABILITADO, inserted.HABILITADO, deleted.SO_TESTE, inserted.SO_TESTE, inserted.MOTIVO_HABILITACAO
              INTO @Saida (TIPO, CODIGO, NOME, HAB_ANTES, HAB_DEPOIS, TESTE_ANTES, TESTE_DEPOIS, MOTIVO)
            FROM SIS.Item i
            INNER JOIN #Mudanca x ON x.TIPO = 'TELA' AND x.ID = i.ID_ITEM
            WHERE i.HABILITADO <> x.HABILITADO OR i.SO_TESTE <> x.SO_TESTE OR i.DT_HABILITACAO IS NULL;
            SET @Linhas = @Linhas + @@ROWCOUNT;

            INSERT INTO SIS.Habilitacao_Historico (DT_OPERACAO, USUARIO, TIPO, CODIGO, NOME, ACAO, MOTIVO, JUNTO_COM)
            SELECT @Agora, ISNULL(@Usuario, N''), s.TIPO, s.CODIGO, s.NOME,
                   CASE WHEN s.HAB_ANTES = 1 AND s.HAB_DEPOIS = 0 THEN 'DESLIGOU'
                        WHEN s.HAB_ANTES = 0 AND s.HAB_DEPOIS = 1 THEN CASE WHEN s.TESTE_DEPOIS = 1 THEN 'LIGOU_TESTE' ELSE 'LIGOU' END
                        WHEN s.TESTE_ANTES = 0 AND s.TESTE_DEPOIS = 1 THEN 'SO_TESTE'
                        WHEN s.TESTE_ANTES = 1 AND s.TESTE_DEPOIS = 0 THEN 'LIBEROU_TODOS'
                        ELSE 'REVISOU' END,
                   @Motivo,
                   CASE WHEN s.CODIGO = @Codigo AND s.TIPO = @Tipo THEN N'' ELSE LEFT(@NomeAlvo, 80) END
            FROM @Saida s;

        COMMIT TRANSACTION;

        SELECT CAST(1 AS BIT) AS SUCESSO,
               CAST(CASE WHEN @Linhas = 0 THEN N'Nenhuma alteração.'
                         ELSE LEFT(N'Gravado. ' + @Mensagem, 400) END AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS BIT) AS PRECISA_CONFIRMAR,
               CAST(@QtdUsuarios AS INT) AS QTD_USUARIOS,
               CAST(@Afetados AS NVARCHAR(MAX)) AS AFETADOS;

        DROP TABLE IF EXISTS #Mudanca;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        IF XACT_STATE() <> -1
        BEGIN
            DROP TABLE IF EXISTS #Mudanca;
        END;

        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível gravar a habilitação. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(0 AS BIT) AS PRECISA_CONFIRMAR, CAST(0 AS INT) AS QTD_USUARIOS, CAST(N'[]' AS NVARCHAR(MAX)) AS AFETADOS;
    END CATCH;
END;
GO
