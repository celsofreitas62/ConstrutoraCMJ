/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Capturar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Usada só pelo serviço (B7e; regra 3 aprovada pelo Celso em 23/12/2026): o próximo convênio
                que está na hora de perguntar ao Sicredi o que foi pago. Sem linha = nenhum agora.
                Entra o convênio em PRODUCAO no canal API e também o que voltou para o CNAB 240 mas
                ainda tem boleto da API valendo. Homologação não entra (os pagamentos de lá são prontos).
                Hora: parâmetros COBR_API_PAGOS_MINUTOS (0 = não consulta; mínimo 15), _INICIO e _FIM.
                DIA_INICIAL: COBR_API_PAGOS_DIAS atrás ou, se ficou parado mais que isso, o último dia
                certo (até 60 dias).
                DIRETOS: boletos que uma consulta de pedido já mostrou pagos há mais de 4 dias e que a
                lista do dia não trouxe; são consultados um a um. Separados por vírgula.
                @Agora só para teste.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7e).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Capturar]
    @Servidor  NVARCHAR(128) = N'',
    @Agora     DATETIME2(0)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Capturar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Parâmetros';
    DECLARE @Minutos    INT  = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_MINUTOS'), 60);
    DECLARE @Dias       INT  = ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_DIAS'), 5);
    DECLARE @Inicio     TIME(0) = ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_API_PAGOS_INICIO')), '07:00');
    DECLARE @Fim        TIME(0) = ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_API_PAGOS_FIM')), '20:00');
    DECLARE @Ambiente   VARCHAR(10) = COBR.fn_COBR_Api_Ambiente(0);
    DECLARE @IdConvenio INT, @Hoje DATE;

    BEGIN TRY
        SET @Agora = ISNULL(@Agora, SYSDATETIME());
        SET @Hoje  = CONVERT(DATE, @Agora);
        SET @Dias  = CASE WHEN @Dias < 1 THEN 1 WHEN @Dias > 30 THEN 30 ELSE @Dias END;
        IF @Minutos <= 0 OR SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA') = 0 OR @Ambiente NOT IN ('PRODUCAO', 'SIMULADOR')
           OR CONVERT(TIME(0), @Agora) NOT BETWEEN @Inicio AND @Fim
           OR NOT EXISTS (SELECT 1 FROM SIS.Modulo m WHERE m.CODIGO = 'COBR' AND m.HABILITADO = 1)
            RETURN;

        SET @EtapaAtual = 'Captura';
        BEGIN TRANSACTION;
        INSERT INTO COBR.Api_Pagos (ID_CONVENIO)
        SELECT v.ID_CONVENIO FROM COBR.Convenio v
        WHERE v.CANAL = 'API' AND v.SITUACAO = 'PRODUCAO' AND NOT EXISTS (SELECT 1 FROM COBR.Api_Pagos a WITH (UPDLOCK, HOLDLOCK) WHERE a.ID_CONVENIO = v.ID_CONVENIO);

        SELECT TOP (1) @IdConvenio = a.ID_CONVENIO
        FROM COBR.Api_Pagos a WITH (UPDLOCK, READPAST, ROWLOCK)
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = a.ID_CONVENIO
        WHERE a.DT_PROXIMA <= @Agora
          AND ((v.CANAL = 'API' AND v.SITUACAO = 'PRODUCAO')
               OR EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_CONVENIO = v.ID_CONVENIO AND b.CANAL = 'API' AND b.HOMOLOGACAO = 0 AND b.SITUACAO IN ('ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')))
        ORDER BY a.DT_PROXIMA, a.ID_CONVENIO;

        UPDATE a SET a.ID_REQUISICAO = NEWID(), a.DT_CAPTURA = @Agora, a.SERVIDOR = LEFT(ISNULL(@Servidor, N''), 128), a.DT_PROXIMA = DATEADD(MINUTE, 30, @Agora), a.DT_ALTERACAO = @Agora
        FROM COBR.Api_Pagos a WHERE a.ID_CONVENIO = @IdConvenio;
        COMMIT TRANSACTION;

        SET @EtapaAtual = 'Retorno';
        SELECT v.ID_CONVENIO, a.ID_REQUISICAO, @Ambiente AS AMBIENTE, v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, @Hoje AS DIA_FINAL,
               CASE WHEN a.DIA_CERTO < d.DESDE THEN CASE WHEN a.DIA_CERTO < DATEADD(DAY, -60, @Hoje) THEN DATEADD(DAY, -60, @Hoje) ELSE a.DIA_CERTO END ELSE d.DESDE END AS DIA_INICIAL,
               CAST(ISNULL((SELECT STRING_AGG(x.NOSSO_NUMERO, ',') FROM
                            (SELECT TOP (50) b.NOSSO_NUMERO FROM COBR.Boleto b
                             WHERE b.ID_CONVENIO = v.ID_CONVENIO AND b.CANAL = 'API' AND b.HOMOLOGACAO = 0 AND b.SITUACAO IN ('ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA')
                               AND EXISTS (SELECT 1 FROM COBR.Api_Pedido p INNER JOIN COBR.Api_Pedido_Log l ON l.ID_API_PEDIDO = p.ID_API_PEDIDO
                                           WHERE p.ID_BOLETO = b.ID_BOLETO AND l.RESULTADO = 'LIQUIDADO' AND l.DT_CRIACAO < DATEADD(DAY, -4, @Agora))
                               AND NOT EXISTS (SELECT 1 FROM COBR.Retorno_Item i WHERE i.ID_BOLETO = b.ID_BOLETO AND i.VALOR_PAGO > 0)
                             ORDER BY b.ID_BOLETO) x), '') AS VARCHAR(600)) AS DIRETOS
        FROM COBR.Api_Pagos a
        INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = a.ID_CONVENIO
        CROSS APPLY (SELECT DATEADD(DAY, -@Dias, @Hoje) AS DESDE) d
        WHERE a.ID_CONVENIO = @IdConvenio;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO
