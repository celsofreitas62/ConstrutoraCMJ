/*******************************************************************************
  Objeto      : [SIS].[SIS_Tela_Parametro_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 21/12/2026
  Descrição   : Parâmetros que uma tela usa, para o quadro da ajuda dela
                (P50b-2a). Qualquer usuário recebe a lista, nunca o valor:
                  - CAMINHO: tela em que ELE pode abrir o parâmetro (a mesma
                    regra da SIS_Parametro_Numero_Listar); vazio = sem link;
                  - DESCRICAO: dos parâmetros de uso (NIVEL_MINIMO 1), para
                    todos; dos do administrador geral, só para quem os vê
                    (para os outros vem vazia e a tela mostra só o número).
                Código desconhecido ou tela sem parâmetro: lista vazia.
                Padrão "Listar": THROW 50001 com mensagem amigável.

  Changelog:
    v1.0 (21/12/2026) - Criação (P50b-2a).

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Tela_Parametro_Listar @IdUsuario = 2, @CodigoTela = 'FIN-0004';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Tela_Parametro_Listar]
    @IdUsuario  INT,
    @CodigoTela VARCHAR(10)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Tela_Parametro_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @VeTodos    BIT           = 0;
    DECLARE @VeUso      BIT           = 0;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_PARAMETRO', 'VER') = 1
            SET @VeTodos = 1;
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'SIS_PARAMETRO_USO', 'VER') = 1 AND SIS.fn_SIS_Usuario_Nivel_Admin(@IdUsuario) >= 1
            SET @VeUso = 1;

        SET @EtapaAtual = 'Consulta';
        SELECT p.NUMERO,
               p.CHAVE,
               CAST(CASE WHEN @VeTodos = 1 OR p.NIVEL_MINIMO = 1 THEN p.DESCRICAO ELSE N'' END AS NVARCHAR(400)) AS DESCRICAO,
               CAST(CASE WHEN @VeTodos = 1 THEN 'sis/parametros.html'
                         WHEN @VeUso = 1 AND p.NIVEL_MINIMO = 1 THEN 'sis/parametros.html?uso=1'
                         ELSE '' END AS VARCHAR(200)) AS CAMINHO
        FROM SIS.Tela_Parametro t WITH (NOLOCK)
        INNER JOIN SIS.Parametro p WITH (NOLOCK) ON p.ID_PARAMETRO = t.ID_PARAMETRO
        WHERE t.CODIGO_CURTO = UPPER(LTRIM(RTRIM(ISNULL(@CodigoTela, ''))))
          AND p.NUMERO > 0
        ORDER BY p.NUMERO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar os parâmetros desta tela. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
