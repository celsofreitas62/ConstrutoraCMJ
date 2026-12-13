/*******************************************************************************
  Objeto      : [SIS].[SIS_Saida_Destinatarios_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 13/12/2026
  Descrição   : Sugestões de destinatários da janela "Enviar por e-mail" do
                menu "Saídas" (P42, conversa P39). O usuário escolhe na lista
                ou digita qualquer endereço; a lista só ajuda:
                  - USUARIO : usuários ativos do sistema com e-mail;
                  - GRUPO   : grupos de e-mail ativos (vai o endereço de todos
                              os destinatários ativos do grupo);
                  - CONTATO : e-mails ativos do parceiro aberto na tela
                              (@IdPessoa; ex.: extrato do fornecedor).
                Exige VER e ENVIAR na tela (@Tela = caminho do menu).
                Devolve: TIPO, NOME, EMAIL, DETALHE (lista vazia se não pode).
  Changelog:
    v1.0 (13/12/2026) - Criação (P39a).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Saida_Destinatarios_Listar @IdUsuario = 2, @Tela = 'fin/livro-caixa.html', @IdPessoa = NULL;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Saida_Destinatarios_Listar]
    @IdUsuario  INT,
    @Tela       VARCHAR(200),
    @IdPessoa   INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Saida_Destinatarios_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @Item       VARCHAR(40);
    DECLARE @Pode       BIT = 0;

    BEGIN TRY
        SET @Tela = LOWER(LTRIM(RTRIM(ISNULL(@Tela, ''))));

        SELECT TOP (1) @Item = i.CODIGO
        FROM SIS.Item i WITH (NOLOCK)
        WHERE i.TIPO = 'TELA' AND i.ATIVO = 1 AND LOWER(i.CAMINHO) = @Tela
        ORDER BY i.ID_ITEM;

        IF @Item IS NOT NULL
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'VER') = 1
           AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, @Item, 'ENVIAR') = 1
            SET @Pode = 1;

        SET @EtapaAtual = 'Lista';
        SELECT CAST(t.TIPO AS VARCHAR(10)) AS TIPO, CAST(t.NOME AS NVARCHAR(120)) AS NOME,
               CAST(t.EMAIL AS NVARCHAR(2000)) AS EMAIL, CAST(t.DETALHE AS NVARCHAR(200)) AS DETALHE
        FROM (
            SELECT 'CONTATO' AS TIPO, 1 AS ORDEM,
                   CASE WHEN c.NOME_CONTATO <> N'' THEN c.NOME_CONTATO + N' (' + p.NOME + N')' ELSE p.NOME END AS NOME,
                   LTRIM(RTRIM(c.VALOR)) AS EMAIL,
                   CASE WHEN c.RECEBE_COBRANCA = 1 THEN N'Contato do parceiro (cobrança)' WHEN c.PRINCIPAL = 1 THEN N'Contato principal do parceiro'
                        ELSE N'Contato do parceiro' END AS DETALHE
            FROM CAD.Pessoa_Contato c WITH (NOLOCK)
            INNER JOIN CAD.Pessoa p WITH (NOLOCK) ON p.ID_PESSOA = c.ID_PESSOA
            WHERE @Pode = 1 AND @IdPessoa IS NOT NULL AND c.ID_PESSOA = @IdPessoa
              AND c.ATIVO = 1 AND c.TIPO = 'EMAIL' AND SIS.fn_SIS_Email_Valido(c.VALOR) = 1
            UNION ALL
            SELECT 'USUARIO', 2, u.NOME, LTRIM(RTRIM(u.EMAIL)), N'Usuário do sistema'
            FROM SIS.Usuario u WITH (NOLOCK)
            WHERE @Pode = 1 AND u.ATIVO = 1 AND u.INTERNO = 0 AND SIS.fn_SIS_Email_Valido(u.EMAIL) = 1
            UNION ALL
            SELECT 'GRUPO', 3, N'Grupo: ' + g.NOME, ISNULL(SIS.fn_SIS_Emails_Do_Grupo(g.CODIGO), N''), LEFT(g.DESCRICAO, 200)
            FROM SIS.Grupo_Email g WITH (NOLOCK)
            WHERE @Pode = 1 AND g.ATIVO = 1
        ) t
        WHERE t.EMAIL <> N''
        ORDER BY t.ORDEM, t.NOME;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
