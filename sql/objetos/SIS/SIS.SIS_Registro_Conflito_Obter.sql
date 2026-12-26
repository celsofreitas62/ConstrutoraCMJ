/*******************************************************************************
  Objeto      : [SIS].[SIS_Registro_Conflito_Obter]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : PF2 (pente fino da 3.6): dois usuários no mesmo registro. A ficha
                manda a data da última alteração que ela leu (cabeçalho
                X-Registro-Lido); se o registro mudou depois disso, devolve
                CONFLITO = 1 com quem mudou e quando, e a tela pergunta antes de
                gravar por cima. Só consulta. Chamada pela API
                (Infra/ConflitoMiddleware.cs) antes da gravação.
                @Registro: LANCAMENTO, OCORRENCIA, PARCEIRO, EMPRESA, CENTRO,
                CONTA, PLANO_1, PLANO_2 ou PLANO_3 (nível do plano de contas),
                EMPREENDIMENTO, UNIDADE, VAGA ou TABELA_PRECO.
                @Lido: DT_ALTERACAO lida (sem alteração = DT_CRIACAO).
                Registro não encontrado ou nome desconhecido: CONFLITO = 0 (quem
                grava dá a resposta certa).
                Devolve 1 linha: CONFLITO, MENSAGEM.
  Changelog:
    v1.0 (24/12/2026) - Criação (PF2).
    v1.1 (25/12/2026) - I2: EMPREENDIMENTO, UNIDADE e VAGA.
    v1.2 (26/12/2026) - I4a: TABELA_PRECO.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Registro_Conflito_Obter @Registro = 'PARCEIRO', @IdRegistro = 1689, @Lido = '2026-01-01';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Registro_Conflito_Obter]
    @Registro    VARCHAR(20),
    @IdRegistro  BIGINT,
    @Lido        DATETIME2(0)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Atual   DATETIME2(0);
    DECLARE @Login   NVARCHAR(100);
    DECLARE @Quem    NVARCHAR(150);

    IF @Registro = 'LANCAMENTO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM FIN.Lancamento t WHERE t.ID_LANCAMENTO = @IdRegistro;
    ELSE IF @Registro = 'OCORRENCIA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM FIN.Ocorrencia t WHERE t.ID_OCORRENCIA = @IdRegistro;
    ELSE IF @Registro = 'PARCEIRO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Pessoa t WHERE t.ID_PESSOA = @IdRegistro;
    ELSE IF @Registro = 'EMPRESA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Empresa t WHERE t.ID_EMPRESA = @IdRegistro;
    ELSE IF @Registro = 'CENTRO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Centro_Custo t WHERE t.ID_CENTRO_CUSTO = @IdRegistro;
    ELSE IF @Registro = 'CONTA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM BANCO.Conta t WHERE t.ID_CONTA = @IdRegistro;
    ELSE IF @Registro = 'PLANO_1'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Grupo t WHERE t.ID_PLANO_GRUPO = @IdRegistro;
    ELSE IF @Registro = 'PLANO_2'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Subgrupo t WHERE t.ID_PLANO_SUBGRUPO = @IdRegistro;
    ELSE IF @Registro = 'PLANO_3'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM CAD.Plano_Conta t WHERE t.ID_PLANO_CONTA = @IdRegistro;
    ELSE IF @Registro = 'EMPREENDIMENTO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Empreendimento t WHERE t.ID_EMPREENDIMENTO = @IdRegistro;
    ELSE IF @Registro = 'UNIDADE'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Unidade t WHERE t.ID_UNIDADE = @IdRegistro;
    ELSE IF @Registro = 'VAGA'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Vaga t WHERE t.ID_VAGA = @IdRegistro;
    ELSE IF @Registro = 'TABELA_PRECO'
        SELECT @Atual = ISNULL(t.DT_ALTERACAO, t.DT_CRIACAO), @Login = ISNULL(t.USUARIO_ALTERACAO, t.USUARIO_CRIACAO) FROM IMOB.Tabela_Preco t WHERE t.ID_TABELA_PRECO = @IdRegistro;

    SELECT @Quem = u.NOME FROM SIS.Usuario u WHERE u.LOGIN = @Login;

    SELECT CAST(CASE WHEN @Atual > @Lido THEN 1 ELSE 0 END AS BIT) AS CONFLITO,
           CAST(CASE WHEN @Atual > @Lido
                     THEN N'Depois que você abriu esta ficha, ela foi alterada por ' + COALESCE(@Quem, @Login, N'outra pessoa') + N' em ' + FORMAT(@Atual, 'dd/MM/yyyy') + N' às ' + FORMAT(@Atual, 'HH:mm')
                          + N'. Se você gravar por cima, as mudanças feitas nesse meio tempo podem se perder.'
                     ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM;
END;
GO
