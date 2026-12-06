/*******************************************************************************
  Pacote      : P33a3 - telas Indices de reajuste e Reajuste das parcelas de venda: CAD_Indice_Listar; banco continua 3.0
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 06/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote p33a2 já rodado.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/local/P33a3_Habilitar_Indices_Reajuste_LOCAL.sql e os testes das telas.
*******************************************************************************/
USE [SISTEMACMJ_LOCAL];
GO

IF DB_NAME() <> N'SISTEMACMJ_LOCAL'
BEGIN
    RAISERROR(N'Banco errado: este pacote só roda no SISTEMACMJ_LOCAL. Nada foi executado.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/CAD/CAD.CAD_Indice_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [CAD].[CAD_Indice_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 06/12/2026
  Descrição   : Índices de reajuste ativos (P33a3, telas Índices e Reajuste):
                código, nome, fonte, casas do cálculo, o último mês cadastrado e
                o número-índice dele, e o próximo mês que falta.
                Permissão: VER em CAD_INDICE ou em FIN_REAJUSTE.
                Padrão "Listar": THROW 50001.
  Changelog:
    v1.0 (06/12/2026) - Criação (P33a3).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [CAD].[CAD_Indice_Listar]
    @IdUsuario  INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @NomeProc NVARCHAR(128) = N'[CAD].[CAD_Indice_Listar]';
    BEGIN TRY
        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'CAD_INDICE', 'VER') = 0 AND SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'FIN_REAJUSTE', 'VER') = 0
            THROW 50001, N'Você não tem permissão para ver os índices.', 1;

        SELECT i.ID_INDICE, i.CODIGO, i.NOME, i.FONTE, i.CASAS_CALCULO, i.OBSERVACAO,
               u.MES AS ULTIMO_MES, u.NUMERO_INDICE AS ULTIMO_NUMERO, u.ORIGEM AS ULTIMA_ORIGEM,
               CASE WHEN u.MES IS NULL THEN NULL ELSE DATEADD(MONTH, 1, u.MES) END AS PROXIMO_MES,
               (SELECT COUNT(*) FROM FIN.Parcela_Reajuste r WITH (NOLOCK) WHERE r.ID_INDICE = i.ID_INDICE AND r.SOFRE_REAJUSTE = 1) AS QTD_PARCELAS
        FROM CAD.Indice i WITH (NOLOCK)
        OUTER APPLY (SELECT TOP (1) v.MES, v.NUMERO_INDICE, v.ORIGEM FROM CAD.Indice_Valor v WITH (NOLOCK)
                     WHERE v.ID_INDICE = i.ID_INDICE ORDER BY v.MES DESC) u
        WHERE i.ATIVO = 1
        ORDER BY i.ID_INDICE;
    END TRY
    BEGIN CATCH
        IF ERROR_NUMBER() = 50001 THROW;
        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível carregar os índices. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

PRINT N'Pacote p33a3 concluído sem erro.';
GO

SET NOEXEC OFF;
GO
