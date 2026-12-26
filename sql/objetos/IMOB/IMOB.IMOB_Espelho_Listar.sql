/*******************************************************************************
  Objeto      : [IMOB].[IMOB_Espelho_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 26/12/2026
  Descrição   : Tela Espelho de vendas: as unidades em uso de uma obra, ou de todas as obras em uso,
                na ordem do prédio, com a situação, desde quando e o preço em vigor. Serve ao mapa
                e à posição das vendas.
                DT_SITUACAO: quando a situação atual foi registrada no sistema.
                PRECO, PRECO_M2, MES_BASE e ID_TABELA_PRECO: vazios para quem não vê a tabela de
                preços e na unidade vendida ou permutada (mesma regra da ficha da unidade).
                Permissão: VER em Espelho de vendas. Padrão "Listar": THROW 50001.

  Changelog:
    v1.0 (26/12/2026) - Criação (I5).

  Homologação (LOCAL):
    -- EXEC IMOB.IMOB_Espelho_Listar @IdUsuario = 2;
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [IMOB].[IMOB_Espelho_Listar]
    @IdUsuario         INT,
    @IdEmpreendimento  INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[IMOB].[IMOB_Espelho_Listar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Permissão';
    DECLARE @VePreco    BIT           = 0;

    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_ESPELHO', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver o espelho de vendas.', 1;
        SET @VePreco = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'IMOB_TABELA_PRECO', 'VER');

        SET @EtapaAtual = 'Consulta';
        SELECT u.ID_UNIDADE, u.ID_EMPREENDIMENTO, u.EMPREENDIMENTO, u.ID_BLOCO, u.BLOCO, u.TIPO, u.NUMERO, u.NUMERO_UNIDADE, u.NOME,
               u.PAVIMENTO, u.PAVIMENTO_NOME, u.SITUACAO, u.SITUACAO_NOME, s.DT_SITUACAO, u.DORMITORIOS, u.AREA_PRIVATIVA, u.VAGAS,
               p.ID_TABELA_PRECO, p.MES_BASE, p.PRECO, CAST(p.PRECO / NULLIF(u.AREA_PRIVATIVA, 0) AS DECIMAL(18,2)) AS PRECO_M2,
               u.DT_CRIACAO, u.DT_ALTERACAO
        FROM IMOB.vw_IMOB_Unidade u WITH (NOLOCK)
        INNER JOIN IMOB.Empreendimento e WITH (NOLOCK) ON e.ID_EMPREENDIMENTO = u.ID_EMPREENDIMENTO AND e.DT_EXCLUSAO IS NULL
        LEFT  JOIN IMOB.vw_IMOB_Preco_Vigente p WITH (NOLOCK) ON p.ID_UNIDADE = u.ID_UNIDADE AND @VePreco = 1 AND u.SITUACAO NOT IN ('VENDIDA', 'PERMUTADA')
        OUTER APPLY (SELECT MAX(h.DT_CRIACAO) AS DT_SITUACAO FROM IMOB.Unidade_Situacao h WITH (NOLOCK) WHERE h.ID_UNIDADE = u.ID_UNIDADE) s
        WHERE u.NA_LIXEIRA = 0
          AND u.ATIVO = 1
          AND (u.ID_EMPREENDIMENTO = @IdEmpreendimento OR (@IdEmpreendimento IS NULL AND e.ATIVO = 1))
        ORDER BY u.EMPREENDIMENTO, u.ID_EMPREENDIMENTO, u.BLOCO_ORDEM, u.BLOCO, u.PAVIMENTO, u.TIPO, TRY_CONVERT(INT, u.NUMERO), u.NUMERO;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;

        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());

        THROW 50001, N'Não foi possível carregar o espelho de vendas. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO
