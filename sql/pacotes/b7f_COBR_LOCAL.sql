/*******************************************************************************
  Pacote      : B7f - boleto pela API do Sicredi: pedidos parados, situacao da consulta dos pagos e Consultar agora na tela Boletos (COBR_Api_Pedido_Listar, COBR_Api_Pagos_Listar, _Agora, fn_COBR_Api_Pagos_Convenios, COBR_Boleto_Emitir v1.4); banco continua 3.5
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 24/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacote b7e ja rodado (banco 3.5).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/COBR/B7f_Homologacao_Api_Tela.sql, B1b, B5c2, B7a, B7e e as telas (com o rodar.cmd reaberto).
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
-- Arquivo: sql/objetos/COBR/COBR.fn_COBR_Api_Pagos_Convenios.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[fn_COBR_Api_Pagos_Convenios]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Convênios em que o sistema pergunta ao Sicredi o que foi pago (B7e e B7f): os que estão em
                PRODUCAO no canal API e os que voltaram para o CNAB 240 mas ainda têm boleto da API valendo.
                Fonte única da COBR_Api_Pagos_Capturar, _Listar e _Agora.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7f).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER FUNCTION [COBR].[fn_COBR_Api_Pagos_Convenios] ()
RETURNS TABLE
AS
RETURN
(
    SELECT v.ID_CONVENIO
    FROM COBR.Convenio v
    WHERE (v.CANAL = 'API' AND v.SITUACAO = 'PRODUCAO')
       OR EXISTS (SELECT 1 FROM COBR.Boleto b WHERE b.ID_CONVENIO = v.ID_CONVENIO AND b.CANAL = 'API' AND b.HOMOLOGACAO = 0 AND b.SITUACAO IN ('ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA'))
);
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pagos_Capturar.sql
-- =============================================================================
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
    v1.1 (24/12/2026) - B7f: os convênios vêm da fn_COBR_Api_Pagos_Convenios (mesma regra).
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
        WHERE a.DT_PROXIMA <= @Agora
          AND EXISTS (SELECT 1 FROM COBR.fn_COBR_Api_Pagos_Convenios() q WHERE q.ID_CONVENIO = a.ID_CONVENIO)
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

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pagos_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Situação da consulta dos boletos pagos na API do Sicredi (B7f), uma linha por convênio, para a
                tela Boletos (COB-0001). Nenhuma linha = nenhuma empresa usa a API em produção.
                ESTADO: DESLIGADA (COBR_API_LIGADA em N ou COBR_API_PAGOS_MINUTOS em 0), CONSULTANDO, FALHA
                (a última não deu certo: MENSAGEM diz por quê), NUNCA ou CERTA.
                Permissão: VER em COBR_BOLETO; PODE_CONSULTAR exige IMPORTAR.
                @Agora só para teste.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7f).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Listar]
    @IdUsuario  INT,
    @Agora      DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Listar]';
    DECLARE @Ligada   BIT = CASE WHEN SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA') = 1 AND ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_MINUTOS'), 60) > 0 THEN 1 ELSE 0 END;
    DECLARE @Consulta BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR');

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SET @Agora = ISNULL(@Agora, SYSDATETIME());

        SELECT v.ID_CONVENIO, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, c.DESCRICAO AS CONTA, k.ESTADO, a.DT_ULTIMA_CERTA, ISNULL(a.FALHAS, 0) AS FALHAS,
               ISNULL(a.MENSAGEM, N'') AS MENSAGEM, CASE WHEN k.ESTADO <> 'DESLIGADA' AND a.DT_PROXIMA > @Agora THEN a.DT_PROXIMA END AS DT_PROXIMA,
               a.ID_REQUISICAO, CAST(CASE WHEN @Consulta = 1 AND k.ESTADO NOT IN ('DESLIGADA', 'CONSULTANDO') THEN 1 ELSE 0 END AS BIT) AS PODE_CONSULTAR
        FROM COBR.fn_COBR_Api_Pagos_Convenios() q
        INNER JOIN COBR.Convenio v WITH (NOLOCK) ON v.ID_CONVENIO = q.ID_CONVENIO
        INNER JOIN BANCO.Conta c   WITH (NOLOCK) ON c.ID_CONTA = v.ID_CONTA
        INNER JOIN CAD.Empresa e   WITH (NOLOCK) ON e.ID_EMPRESA = c.ID_EMPRESA
        LEFT  JOIN COBR.Api_Pagos a WITH (NOLOCK) ON a.ID_CONVENIO = v.ID_CONVENIO
        -- na captura, DT_ALTERACAO = DT_CAPTURA; a conclusão muda DT_PROXIMA e, se deu certo, DT_ULTIMA_CERTA
        CROSS APPLY (SELECT CASE WHEN @Ligada = 0 THEN 'DESLIGADA'
                                 WHEN a.DT_CAPTURA > DATEADD(MINUTE, -5, @Agora) AND a.DT_ALTERACAO = a.DT_CAPTURA AND a.DT_PROXIMA = DATEADD(MINUTE, 30, a.DT_CAPTURA)
                                      AND ISNULL(a.DT_ULTIMA_CERTA, '19000101') < a.DT_CAPTURA THEN 'CONSULTANDO'
                                 WHEN ISNULL(a.MENSAGEM, N'') <> N'' OR a.FALHAS > 0 THEN 'FALHA'
                                 WHEN a.DT_ULTIMA_CERTA IS NULL THEN 'NUNCA'
                                 ELSE 'CERTA' END AS ESTADO) k
        ORDER BY EMPRESA, c.DESCRICAO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível ver a consulta dos boletos pagos. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pagos_Agora.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pagos_Agora]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Botão "Consultar agora" (B7f): pede a consulta dos boletos pagos de um convênio sem esperar a
                hora marcada. Só adianta a DT_PROXIMA; quem pergunta ao banco é o serviço
                (Infra/SicrediPagamentos.cs). Fora do horário dos parâmetros COBR_API_PAGOS_INICIO e _FIM, recusa.
                Permissão: IMPORTAR em COBR_BOLETO. Devolve 1 linha: SUCESSO, MENSAGEM, ID.
                @Agora só para teste.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7f).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pagos_Agora]
    @IdUsuario   INT,
    @IdConvenio  INT,
    @Agora       DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Api_Pagos_Agora]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Recusa     NVARCHAR(400) = N'';
    DECLARE @Inicio     TIME(0) = ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_API_PAGOS_INICIO')), '07:00');
    DECLARE @Fim        TIME(0) = ISNULL(TRY_CONVERT(TIME(0), SIS.fn_SIS_Parametro('COBR_API_PAGOS_FIM')), '20:00');

    BEGIN TRY
        SET @Agora = ISNULL(@Agora, SYSDATETIME());
        SET @Recusa = CASE WHEN SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'IMPORTAR') = 0 THEN N'Você não tem permissão para consultar os boletos pagos.'
                           WHEN NOT EXISTS (SELECT 1 FROM COBR.fn_COBR_Api_Pagos_Convenios() q WHERE q.ID_CONVENIO = @IdConvenio) THEN N'Esta empresa não usa a API do Sicredi em produção.'
                           WHEN SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA') = 0 OR ISNULL(SIS.fn_SIS_Parametro_Inteiro('COBR_API_PAGOS_MINUTOS'), 60) <= 0
                                THEN N'A consulta dos boletos pagos está desligada (parâmetros COBR_API_LIGADA e COBR_API_PAGOS_MINUTOS).'
                           WHEN CONVERT(TIME(0), @Agora) NOT BETWEEN @Inicio AND @Fim
                                THEN N'O sistema só consulta os boletos pagos das ' + CONVERT(NVARCHAR(5), @Inicio, 108) + N' às ' + CONVERT(NVARCHAR(5), @Fim, 108) + N'. Nenhum pagamento se perde: eles entram na próxima consulta.'
                           ELSE N'' END;

        IF @Recusa = N''
        BEGIN
            SET @EtapaAtual = 'Gravação';
            BEGIN TRANSACTION;
            INSERT INTO COBR.Api_Pagos (ID_CONVENIO)
            SELECT @IdConvenio WHERE NOT EXISTS (SELECT 1 FROM COBR.Api_Pagos a WITH (UPDLOCK, HOLDLOCK) WHERE a.ID_CONVENIO = @IdConvenio);
            UPDATE a SET a.DT_PROXIMA = @Agora
            FROM COBR.Api_Pagos a WHERE a.ID_CONVENIO = @IdConvenio AND a.DT_PROXIMA > @Agora;
            COMMIT TRANSACTION;
        END;

        SELECT CAST(CASE WHEN @Recusa = N'' THEN 1 ELSE 0 END AS BIT) AS SUCESSO, CAST(CASE WHEN @Recusa = N'' THEN N'Consulta pedida.' ELSE @Recusa END AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT CAST(0 AS BIT) AS SUCESSO, CAST(N'Não foi possível pedir a consulta. O erro foi registrado para análise.' AS NVARCHAR(400)) AS MENSAGEM, @IdConvenio AS ID;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Api_Pedido_Listar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Api_Pedido_Listar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 24/12/2026
  Descrição   : Pedidos à API do Sicredi que ainda não terminaram (B7f), para a tela Boletos (COB-0001): os
                parados primeiro. @IdBoleto limita a um boleto (janela do boleto).
                ESTADO: PARADO (espera alguém), SEM_LOGIN (o sistema não entra no Sicredi), TENTANDO
                (falhou e tenta de novo sozinho), CONFIRMANDO (baixa aceita, falta o banco concluir),
                ENVIANDO, DESLIGADA (parâmetro COBR_API_LIGADA em N) ou ESPERANDO. TEXTO: a frase para a tela.
                No máximo 200 linhas; QTD_TOTAL e QTD_PARADOS contam todas.
                Permissão: VER em COBR_BOLETO; PODE_REENVIAR exige ENVIAR.
  Changelog:
    v1.0 (24/12/2026) - Criação (B7f).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Api_Pedido_Listar]
    @IdUsuario  INT,
    @IdBoleto   BIGINT = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @NomeProc NVARCHAR(128) = N'[COBR].[COBR_Api_Pedido_Listar]';
    DECLARE @Ligada   BIT = SIS.fn_SIS_Parametro_SN('COBR_API_LIGADA');
    DECLARE @Reenvia  BIT = SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'ENVIAR');

    IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'VER') = 0
        THROW 50001, N'Você não tem permissão para ver os boletos.', 1;

    BEGIN TRY
        SELECT TOP (200) p.ID_API_PEDIDO, p.ID_BOLETO, p.TIPO, k.ESTADO,
               CAST(CASE k.ESTADO
                         WHEN 'PARADO'      THEN CASE WHEN p.MENSAGEM = N'' THEN N'O pedido parou.' ELSE p.MENSAGEM END
                         WHEN 'SEM_LOGIN'   THEN p.MENSAGEM
                         WHEN 'TENTANDO'    THEN p.MENSAGEM
                         WHEN 'CONFIRMANDO' THEN N'O Sicredi aceitou a baixa. Falta ele concluir.'
                         WHEN 'ENVIANDO'    THEN N'Falando com o Sicredi agora.'
                         WHEN 'DESLIGADA'   THEN N'A comunicação com o Sicredi está desligada: o pedido espera.'
                         ELSE N'Vai ao Sicredi em instantes.' END AS NVARCHAR(400)) AS TEXTO,
               p.TENTATIVAS, CASE WHEN p.STATUS = 'PENDENTE' AND k.ESTADO <> 'DESLIGADA' THEN p.PROXIMA_TENTATIVA END AS DT_PROXIMA, ISNULL(p.DT_ALTERACAO, p.DT_CRIACAO) AS DT_ULTIMA,
               b.NOSSO_NUMERO_TEXTO, b.PAGADOR_NOME AS CLIENTE, ISNULL(NULLIF(e.NOME_FANTASIA, N''), e.RAZAO_SOCIAL) AS EMPRESA, b.DT_VENCIMENTO, b.VALOR, b.HOMOLOGACAO,
               CAST(CASE WHEN p.STATUS = 'ERRO' AND @Reenvia = 1 THEN 1 ELSE 0 END AS BIT) AS PODE_REENVIAR,
               COUNT(*) OVER () AS QTD_TOTAL, SUM(CASE WHEN p.STATUS = 'ERRO' THEN 1 ELSE 0 END) OVER () AS QTD_PARADOS
        FROM COBR.Api_Pedido p WITH (NOLOCK)
        INNER JOIN COBR.Boleto b WITH (NOLOCK) ON b.ID_BOLETO = p.ID_BOLETO
        INNER JOIN CAD.Empresa e WITH (NOLOCK) ON e.ID_EMPRESA = b.ID_EMPRESA
        OUTER APPLY (SELECT TOP (1) l.RESULTADO FROM COBR.Api_Pedido_Log l WITH (NOLOCK) WHERE l.ID_API_PEDIDO = p.ID_API_PEDIDO ORDER BY l.ID_API_PEDIDO_LOG DESC) u
        CROSS APPLY (SELECT CASE WHEN p.STATUS = 'ERRO' THEN 'PARADO'
                                 WHEN p.STATUS = 'PROCESSANDO' THEN 'ENVIANDO'
                                 WHEN @Ligada = 0 THEN 'DESLIGADA'
                                 WHEN u.RESULTADO = 'SEM_LOGIN' AND p.MENSAGEM <> N'' THEN 'SEM_LOGIN'
                                 WHEN u.RESULTADO IN ('INCERTO', 'NAO_ENVIADO', 'PRESO') AND p.TENTATIVAS > 0 AND p.MENSAGEM <> N'' THEN 'TENTANDO'
                                 WHEN p.TIPO = 'BAIXAR' AND p.DT_ACEITE IS NOT NULL THEN 'CONFIRMANDO'
                                 ELSE 'ESPERANDO' END AS ESTADO) k
        WHERE p.STATUS IN ('PENDENTE', 'PROCESSANDO', 'ERRO')
          AND (@IdBoleto IS NULL OR p.ID_BOLETO = @IdBoleto)
        ORDER BY CASE k.ESTADO WHEN 'PARADO' THEN 0 WHEN 'SEM_LOGIN' THEN 1 WHEN 'TENTANDO' THEN 2 ELSE 3 END, p.ID_API_PEDIDO;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, 'Consulta', ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW 50001, N'Não foi possível listar os pedidos ao Sicredi. O erro foi registrado para análise.', 1;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/COBR/COBR.COBR_Boleto_Emitir.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [COBR].[COBR_Boleto_Emitir]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/12/2026
  Descrição   : Emite boletos Sicredi de uma ou várias parcelas a receber (B1b, desenho
                aprovado pelo Celso em 22/12/2026). @Parcelas: JSON com os números das
                parcelas, ex.: [101,102].
                @SomenteConferir = 1 (padrão): só a prévia, nada é gravado.
                Na gravação saem todas as que estão em ordem, de uma vez (tudo ou
                nada); as outras ficam de fora com o motivo.
                Valor = saldo em aberto da parcela. O convênio é o da empresa do
                lançamento (o da conta prevista da parcela tem preferência).
                RECUSA: conta a pagar, cancelada, na lixeira, previsão, só contábil, sem
                saldo, vencida, sem cliente, boleto ativo na parcela, empresa sem
                convênio ligado ou sem CNPJ e endereço, cadastro do cliente irregular
                (P10; CPF/CNPJ, CEP, endereço, cidade e UF são sempre exigidos, porque o
                Sicredi recusa sem eles).
                AVISO (sai só com o código em @AvisosConfirmados): REAJUSTE_PENDENTE =
                falta aplicar o índice que vale para o mês do vencimento (com boleto
                ativo a parcela fica fora do reajuste).
                Permissão: INCLUIR em COBR_BOLETO.
                Devolve uma linha por parcela, com SUCESSO_GERAL e MENSAGEM_GERAL.
  Changelog:
    v1.0 (22/12/2026) - Criação (B1b).
    v1.1 (23/12/2026) - B5a: RECUSA BOLETO_NO_SITE (parcela com a marca "Boleto feito no
                        site do Sicredi"), para o cliente não receber dois boletos.
    v1.2 (23/12/2026) - B5c2: @QtdPrevia e @TotalPrevia (o que a pessoa viu na prévia): se
                        mudou, recusa tudo. NULL não compara; a API sempre manda.
    v1.3 (23/12/2026) - B6a: convênio sem instrução própria usa a do parâmetro
                        COBR_BOLETO_INSTRUCAO (fica gravada no boleto).
    v1.4 (24/12/2026) - B7f: a mensagem diz o próximo passo de cada canal (remessa ou API).

  Homologação (LOCAL):
    -- EXEC COBR.COBR_Boleto_Emitir @IdUsuario = 2, @Parcelas = N'[1]';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [COBR].[COBR_Boleto_Emitir]
    @IdUsuario         INT,
    @Parcelas          NVARCHAR(MAX),
    @AvisosConfirmados NVARCHAR(1000) = NULL,
    @SomenteConferir   BIT            = 1,
    @QtdPrevia         INT            = NULL,
    @TotalPrevia       DECIMAL(18,2)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc   NVARCHAR(128) = N'[COBR].[COBR_Boleto_Emitir]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Validação';
    DECLARE @Msg        NVARCHAR(400) = N'';
    DECLARE @Sucesso    BIT           = 0;
    DECLARE @Usuario    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Usuario_Login(@IdUsuario), N'sistema');
    DECLARE @Hoje       DATE          = CONVERT(DATE, SYSDATETIME());
    DECLARE @Ano        SMALLINT      = YEAR(SYSDATETIME());
    DECLARE @MesesApos  INT           = ISNULL(SIS.fn_SIS_Parametro_Inteiro('FIN_REAJUSTE_MESES_APOS_INDICE'), 1);
    DECLARE @Multa      DECIMAL(9,4)  = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_MULTA_PERC'), 0);
    DECLARE @Juros      DECIMAL(9,4)  = ISNULL(SIS.fn_SIS_Parametro_Decimal('FIN_BAIXA_JUROS_MES_PERC'), 0);
    DECLARE @Instrucao  NVARCHAR(400) = LEFT(LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('COBR_BOLETO_INSTRUCAO'), N''))), 400);
    DECLARE @Qtd        INT;

    CREATE TABLE #B (ID_PARCELA BIGINT NOT NULL PRIMARY KEY, ID_LANCAMENTO BIGINT NULL, ID_EMPRESA INT NULL, ID_PESSOA INT NULL, ID_CONVENIO INT NULL,
                     PARCELA SMALLINT NULL, QTD_PARCELAS SMALLINT NULL, DT_VENCIMENTO DATE NULL, VALOR DECIMAL(18,2) NULL, DOCUMENTO NVARCHAR(40) NULL,
                     REFERENTE NVARCHAR(200) NULL, CLIENTE NVARCHAR(150) NULL, SITUACAO VARCHAR(8) NOT NULL DEFAULT ('OK'), CODIGO VARCHAR(40) NOT NULL DEFAULT (''),
                     MENSAGEM NVARCHAR(400) NOT NULL DEFAULT (N''), NOSSO_NUMERO CHAR(9) NULL, ID_BOLETO BIGINT NULL);
    CREATE TABLE #N (ID_CONVENIO INT NOT NULL PRIMARY KEY, BYTE_GERACAO TINYINT NOT NULL, QTD INT NOT NULL, ANTERIOR INT NOT NULL DEFAULT (0));

    BEGIN TRY
        SET @SomenteConferir   = ISNULL(@SomenteConferir, 1);
        SET @AvisosConfirmados = UPPER(ISNULL(@AvisosConfirmados, N''));

        IF SIS.fn_SIS_Tem_Permissao(@IdUsuario, 'COBR_BOLETO', 'INCLUIR') = 0
            SET @Msg = N'Você não tem permissão para emitir boletos.';
        IF @Msg = N'' AND ISJSON(ISNULL(@Parcelas, N'')) = 0
            SET @Msg = N'Escolha pelo menos uma parcela.';

        IF @Msg = N''
        BEGIN
            INSERT INTO #B (ID_PARCELA)
            SELECT DISTINCT TRY_CONVERT(BIGINT, j.[value]) FROM OPENJSON(@Parcelas) j WHERE TRY_CONVERT(BIGINT, j.[value]) IS NOT NULL;
            IF @@ROWCOUNT = 0
                SET @Msg = N'Escolha pelo menos uma parcela.';
        END;

        IF @Msg = N''
        BEGIN
            BEGIN TRANSACTION;   -- trava as parcelas: dois cliques não geram dois boletos

            SET @EtapaAtual = 'Montar os boletos';
            UPDATE b
               SET b.ID_LANCAMENTO = l.ID_LANCAMENTO, b.ID_EMPRESA = l.ID_EMPRESA, b.ID_PESSOA = l.ID_PESSOA, b.PARCELA = p.NUMERO, b.QTD_PARCELAS = p.QTD_PARCELAS,
                   b.DT_VENCIMENTO = p.DT_VENCIMENTO, b.VALOR = p.SALDO, b.DOCUMENTO = l.DOCUMENTO, b.CLIENTE = pe.NOME, b.ID_CONVENIO = v.ID_CONVENIO,
                   b.REFERENTE = LEFT(COALESCE(NULLIF(l.HISTORICO, N''), pc.DESCRICAO, N'') + CASE WHEN ISNULL(cc.DESCRICAO, N'') <> N'' THEN N' - ' + cc.DESCRICAO ELSE N'' END, 200),
                   b.SITUACAO = CASE WHEN r.CODIGO <> '' THEN 'RECUSA' ELSE 'OK' END, b.CODIGO = r.CODIGO, b.MENSAGEM = r.MENSAGEM
            FROM #B b
            INNER JOIN FIN.Parcela p WITH (UPDLOCK, HOLDLOCK) ON p.ID_PARCELA = b.ID_PARCELA
            INNER JOIN FIN.Lancamento l     ON l.ID_LANCAMENTO = p.ID_LANCAMENTO
            INNER JOIN CAD.Empresa e        ON e.ID_EMPRESA = l.ID_EMPRESA
            LEFT  JOIN CAD.Pessoa pe        ON pe.ID_PESSOA = l.ID_PESSOA
            LEFT  JOIN CAD.Plano_Conta pc   ON pc.ID_PLANO_CONTA = l.ID_PLANO_CONTA
            LEFT  JOIN CAD.Centro_Custo cc  ON cc.ID_CENTRO_CUSTO = l.ID_CENTRO_CUSTO
            OUTER APPLY (SELECT TOP (1) x.ID_CONVENIO
                         FROM COBR.Convenio x INNER JOIN BANCO.Conta c ON c.ID_CONTA = x.ID_CONTA
                         WHERE c.ID_EMPRESA = l.ID_EMPRESA AND c.ATIVO = 1 AND c.DT_EXCLUSAO IS NULL AND x.SITUACAO <> 'DESLIGADO'
                         ORDER BY CASE WHEN x.ID_CONTA = p.ID_CONTA_PREVISTA THEN 0 ELSE 1 END, x.ID_CONVENIO) v
            OUTER APPLY (SELECT TOP (1) a.NOSSO_NUMERO_TEXTO FROM COBR.Boleto a WHERE a.ID_PARCELA = p.ID_PARCELA AND a.SITUACAO IN ('EMITIDO', 'ENVIADO', 'REGISTRADO', 'BAIXA_PEDIDA') ORDER BY a.ID_BOLETO DESC) ja
            LEFT JOIN COBR.Boleto_Site st ON st.ID_PARCELA = p.ID_PARCELA AND st.ATIVO = 1
            OUTER APPLY CAD.fn_CAD_Pessoa_Pendencia_Cobranca(l.ID_PESSOA) ap
            OUTER APPLY CAD.fn_CAD_Documento_Checar(pe.CPF_CNPJ) dp
            OUTER APPLY CAD.fn_CAD_Documento_Checar(e.CNPJ) de
            CROSS APPLY (SELECT CAST(CASE WHEN l.TIPO <> 'R' THEN 'A_PAGAR'
                                          WHEN l.SITUACAO = 'CANCELADO' OR p.SITUACAO = 'CANCELADA' OR l.DT_EXCLUSAO IS NOT NULL THEN 'CANCELADA'
                                          WHEN l.PREVISAO = 1 THEN 'PREVISAO'
                                          WHEN l.INTEGRACAO = 'SO_CONTABIL' THEN 'SO_CONTABIL'
                                          WHEN ja.NOSSO_NUMERO_TEXTO IS NOT NULL THEN 'JA_TEM_BOLETO'
                                          WHEN st.ID_BOLETO_SITE IS NOT NULL THEN 'BOLETO_NO_SITE'
                                          WHEN p.SALDO <= 0 THEN 'SEM_SALDO'
                                          WHEN p.SALDO > 99999999.99 THEN 'VALOR_ALTO'
                                          WHEN p.DT_VENCIMENTO < @Hoje THEN 'VENCIDA'
                                          WHEN v.ID_CONVENIO IS NULL THEN 'SEM_CONVENIO'
                                          WHEN de.VALIDO = 0 OR LEN(e.CNPJ) <> 14 OR e.LOGRADOURO = N'' OR e.CIDADE = N'' OR LEN(e.UF) <> 2 THEN 'EMPRESA_INCOMPLETA'
                                          WHEN l.ID_PESSOA IS NULL THEN 'SEM_CLIENTE'
                                          WHEN ap.APTO = 0 THEN 'CADASTRO_IRREGULAR'
                                          WHEN dp.VALIDO = 0 OR LEN(pe.CEP) <> 8 OR pe.LOGRADOURO = N'' OR pe.CIDADE = N'' OR LEN(pe.UF) <> 2 THEN 'CADASTRO_MINIMO'
                                          ELSE '' END AS VARCHAR(40)) AS CODIGO) k
            CROSS APPLY (SELECT k.CODIGO, CAST(CASE k.CODIGO
                                    WHEN 'A_PAGAR'            THEN N'Boleto é só para contas a receber.'
                                    WHEN 'CANCELADA'          THEN N'A parcela ou o lançamento está cancelado ou na lixeira.'
                                    WHEN 'PREVISAO'           THEN N'O lançamento é uma previsão: tire a marca de previsão antes.'
                                    WHEN 'SO_CONTABIL'        THEN N'Lançamento só contábil não gera boleto.'
                                    WHEN 'JA_TEM_BOLETO'      THEN N'A parcela já tem o boleto ' + ja.NOSSO_NUMERO_TEXTO + N'.'
                                    WHEN 'BOLETO_NO_SITE'     THEN N'A parcela já tem boleto feito no site do Sicredi' + CASE WHEN st.NOSSO_NUMERO <> '' THEN N' (' + st.NOSSO_NUMERO + N')' ELSE N'' END
                                                                   + N'. Para emitir pelo SisCMJ, cancele o do site e tire a marca na ficha do lançamento (Boleto do site).'
                                    WHEN 'SEM_SALDO'          THEN N'A parcela não tem saldo em aberto.'
                                    WHEN 'VALOR_ALTO'         THEN N'O valor passa do limite do boleto (R$ 99.999.999,99).'
                                    WHEN 'VENCIDA'            THEN N'A parcela já venceu: o banco não registra boleto com vencimento passado.'
                                    WHEN 'SEM_CONVENIO'       THEN N'A empresa não tem convênio de cobrança ligado (Cobrança › Convênios de cobrança).'
                                    WHEN 'EMPRESA_INCOMPLETA' THEN N'Preencha CNPJ, endereço, cidade e UF da empresa (Cadastros › Empresas).'
                                    WHEN 'SEM_CLIENTE'        THEN N'O lançamento está sem o cliente.'
                                    WHEN 'CADASTRO_IRREGULAR' THEN N'Cadastro do cliente irregular para boleto: ' + ISNULL(ap.PENDENCIA, N'') + N'.'
                                    WHEN 'CADASTRO_MINIMO'    THEN N'O Sicredi exige CPF/CNPJ válido, CEP, endereço, cidade e UF do cliente.'
                                    ELSE N'' END AS NVARCHAR(400)) AS MENSAGEM) r;

            UPDATE #B SET SITUACAO = 'RECUSA', CODIGO = 'NAO_ENCONTRADA', MENSAGEM = N'Parcela não encontrada.' WHERE ID_LANCAMENTO IS NULL;

            -- reajuste que vale para o mês do vencimento ainda não aplicado (com boleto ativo a parcela fica fora do reajuste)
            UPDATE b
               SET b.SITUACAO = CASE WHEN EXISTS (SELECT 1 FROM STRING_SPLIT(@AvisosConfirmados, N',') s WHERE LTRIM(RTRIM(s.value)) = N'REAJUSTE_PENDENTE') THEN 'OK' ELSE 'AVISO' END,
                   b.CODIGO = 'REAJUSTE_PENDENTE',
                   b.MENSAGEM = N'Falta aplicar o ' + ix.CODIGO + N' de ' + RIGHT(CONVERT(NVARCHAR(10), m.MES, 103), 7)
                              + N', que vale para este vencimento. Com o boleto emitido, a parcela fica fora do reajuste.'
            FROM #B b
            INNER JOIN FIN.Parcela_Reajuste pr ON pr.ID_PARCELA = b.ID_PARCELA AND pr.SOFRE_REAJUSTE = 1
            INNER JOIN CAD.Indice ix           ON ix.ID_INDICE = pr.ID_INDICE
            CROSS APPLY (SELECT DATEADD(MONTH, -@MesesApos, DATEFROMPARTS(YEAR(b.DT_VENCIMENTO), MONTH(b.DT_VENCIMENTO), 1)) AS MES) m
            WHERE b.SITUACAO = 'OK'
              AND ISNULL(pr.ULTIMO_MES_INDICE, '19000101') < m.MES
              AND ISNULL(pr.MES_BASE, '19000101') < m.MES
              AND NOT EXISTS (SELECT 1 FROM FIN.Reajuste rj WHERE rj.ID_INDICE = pr.ID_INDICE AND rj.SITUACAO = 'APLICADO' AND rj.MES_INDICE >= m.MES
                                AND (rj.ID_EMPRESA IS NULL OR rj.ID_EMPRESA = b.ID_EMPRESA));

            SET @Qtd = (SELECT COUNT(*) FROM #B WHERE SITUACAO = 'OK');

            IF @SomenteConferir = 0
               AND (@QtdPrevia <> @Qtd OR @TotalPrevia <> (SELECT ISNULL(SUM(b.VALOR), 0) FROM #B b WHERE b.SITUACAO = 'OK'))
                SET @Msg = N'As parcelas mudaram depois da conferência. Nada foi emitido: confira de novo.';

            IF @SomenteConferir = 0 AND @Qtd > 0 AND @Msg = N''
            BEGIN
                SET @EtapaAtual = 'Nosso número';
                INSERT INTO #N (ID_CONVENIO, BYTE_GERACAO, QTD)
                SELECT v.ID_CONVENIO, CASE v.CANAL WHEN 'API' THEN v.BYTE_API ELSE v.BYTE_CNAB END, COUNT(*)
                FROM #B b INNER JOIN COBR.Convenio v WITH (UPDLOCK, HOLDLOCK) ON v.ID_CONVENIO = b.ID_CONVENIO
                WHERE b.SITUACAO = 'OK'
                GROUP BY v.ID_CONVENIO, v.CANAL, v.BYTE_API, v.BYTE_CNAB;

                -- o convênio está travado: ninguém mais numera nele até o fim desta gravação
                INSERT INTO COBR.Nosso_Numero (ID_CONVENIO, ANO, BYTE_GERACAO, ULTIMO_NUMERO, USUARIO_CRIACAO)
                SELECT n.ID_CONVENIO, @Ano, n.BYTE_GERACAO, 0, @Usuario
                FROM #N n
                WHERE NOT EXISTS (SELECT 1 FROM COBR.Nosso_Numero x WITH (UPDLOCK, HOLDLOCK) WHERE x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO);

                UPDATE n SET n.ANTERIOR = x.ULTIMO_NUMERO
                FROM #N n INNER JOIN COBR.Nosso_Numero x WITH (UPDLOCK, HOLDLOCK) ON x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO;

                IF EXISTS (SELECT 1 FROM #N WHERE ANTERIOR + QTD > 99999)
                    SET @Msg = N'O nosso número deste ano acabou neste byte: troque o byte de geração no convênio.';
                ELSE
                BEGIN
                    UPDATE x SET x.ULTIMO_NUMERO = n.ANTERIOR + n.QTD, x.DT_ALTERACAO = SYSDATETIME(), x.USUARIO_ALTERACAO = @Usuario
                    FROM COBR.Nosso_Numero x INNER JOIN #N n ON x.ID_CONVENIO = n.ID_CONVENIO AND x.ANO = @Ano AND x.BYTE_GERACAO = n.BYTE_GERACAO;

                    UPDATE b SET b.NOSSO_NUMERO = COBR.fn_COBR_Nosso_Numero(v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, @Ano, n.BYTE_GERACAO, n.ANTERIOR + o.SEQ)
                    FROM #B b
                    INNER JOIN (SELECT y.ID_PARCELA, ROW_NUMBER() OVER (PARTITION BY y.ID_CONVENIO ORDER BY y.DT_VENCIMENTO, y.ID_PARCELA) AS SEQ FROM #B y WHERE y.SITUACAO = 'OK') o ON o.ID_PARCELA = b.ID_PARCELA
                    INNER JOIN #N n            ON n.ID_CONVENIO = b.ID_CONVENIO
                    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO;

                    SET @EtapaAtual = 'Gravação';
                    INSERT INTO COBR.Boleto (ID_CONVENIO, ID_PARCELA, ID_LANCAMENTO, ID_EMPRESA, ID_PESSOA, CANAL, HOMOLOGACAO, NOSSO_NUMERO, DOCUMENTO, PARCELA, QTD_PARCELAS, REFERENTE,
                                             DT_EMISSAO, DT_VENCIMENTO, VALOR, MULTA_PERC, JUROS_MES_PERC, ESPECIE, ACEITE, HIBRIDO, INSTRUCAO, COOPERATIVA, POSTO, BENEFICIARIO,
                                             BENEFICIARIO_NOME, BENEFICIARIO_CNPJ, BENEFICIARIO_ENDERECO, PAGADOR_NOME, PAGADOR_CPF_CNPJ, PAGADOR_ENDERECO, PAGADOR_BAIRRO,
                                             PAGADOR_CEP, PAGADOR_CIDADE, PAGADOR_UF, CODIGO_BARRAS, LINHA_DIGITAVEL, USUARIO_CRIACAO)
                    SELECT b.ID_CONVENIO, b.ID_PARCELA, b.ID_LANCAMENTO, b.ID_EMPRESA, b.ID_PESSOA, v.CANAL, CASE v.SITUACAO WHEN 'HOMOLOGACAO' THEN 1 ELSE 0 END, b.NOSSO_NUMERO,
                           ISNULL(b.DOCUMENTO, N''), b.PARCELA, b.QTD_PARCELAS, ISNULL(b.REFERENTE, N''), @Hoje, b.DT_VENCIMENTO, b.VALOR,
                           ISNULL(v.MULTA_PERC, @Multa), ISNULL(v.JUROS_MES_PERC, @Juros), v.ESPECIE, v.ACEITE, v.HIBRIDO, ISNULL(NULLIF(LTRIM(RTRIM(v.INSTRUCAO)), N''), @Instrucao), v.COOPERATIVA, v.POSTO, v.BENEFICIARIO,
                           e.RAZAO_SOCIAL, e.CNPJ,
                           LEFT(e.LOGRADOURO + CASE WHEN e.NUMERO <> N'' THEN N', ' + e.NUMERO ELSE N'' END + CASE WHEN e.COMPLEMENTO <> N'' THEN N', ' + e.COMPLEMENTO ELSE N'' END
                                + CASE WHEN e.BAIRRO <> N'' THEN N' - ' + e.BAIRRO ELSE N'' END + N' - ' + e.CIDADE + N'/' + e.UF, 400),
                           pe.NOME, pe.CPF_CNPJ,
                           LEFT(pe.LOGRADOURO + CASE WHEN pe.NUMERO <> N'' THEN N', ' + pe.NUMERO ELSE N'' END + CASE WHEN pe.COMPLEMENTO <> N'' THEN N', ' + pe.COMPLEMENTO ELSE N'' END, 250),
                           pe.BAIRRO, pe.CEP, pe.CIDADE, pe.UF, c.CODIGO_BARRAS, c.LINHA_DIGITAVEL, @Usuario
                    FROM #B b
                    INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO
                    INNER JOIN CAD.Empresa e   ON e.ID_EMPRESA = b.ID_EMPRESA
                    INNER JOIN CAD.Pessoa pe   ON pe.ID_PESSOA = b.ID_PESSOA
                    CROSS APPLY COBR.fn_COBR_Boleto_Codigo(b.NOSSO_NUMERO, v.COOPERATIVA, v.POSTO, v.BENEFICIARIO, b.VALOR, b.DT_VENCIMENTO) c
                    WHERE b.SITUACAO = 'OK'
                    ORDER BY b.ID_CONVENIO, b.NOSSO_NUMERO;

                    IF @@ROWCOUNT <> @Qtd
                        THROW 50001, N'Quantidade de boletos gravados diferente da conferida.', 1;

                    UPDATE b SET b.ID_BOLETO = x.ID_BOLETO, b.SITUACAO = 'EMITIDO'
                    FROM #B b INNER JOIN COBR.Boleto x ON x.ID_CONVENIO = b.ID_CONVENIO AND x.NOSSO_NUMERO = b.NOSSO_NUMERO;

                    INSERT INTO SIS.Aviso_Confirmado (TABELA, ID_REGISTRO, CODIGO_REGRA, NIVEL, MENSAGEM, MOTIVO, ID_REFERENCIA, ID_USUARIO, USUARIO_CRIACAO)
                    SELECT N'COBR.Boleto', b.ID_BOLETO, b.CODIGO, 'AVISO', b.MENSAGEM, N'', b.ID_PARCELA, @IdUsuario, @Usuario
                    FROM #B b WHERE b.SITUACAO = 'EMITIDO' AND b.CODIGO <> '';
                END;
            END;
            COMMIT TRANSACTION;

            IF @Msg = N''
                SELECT @Sucesso = CASE WHEN @Qtd > 0 THEN 1 ELSE 0 END,
                       @Msg = CASE WHEN @Qtd = 0 THEN N'Nenhum boleto pode ser emitido: veja o motivo de cada parcela.'
                                   WHEN @SomenteConferir = 1 THEN CONVERT(NVARCHAR(10), @Qtd) + N' boleto(s) prontos para emitir.'
                                   ELSE CONVERT(NVARCHAR(10), @Qtd) + N' boleto(s) emitido(s).' END
                            + CASE WHEN @Qtd > 0 AND EXISTS (SELECT 1 FROM #B WHERE SITUACAO IN ('RECUSA', 'AVISO'))
                                   THEN N' ' + CONVERT(NVARCHAR(10), (SELECT COUNT(*) FROM #B WHERE SITUACAO IN ('RECUSA', 'AVISO'))) + N' de fora: veja o motivo.' ELSE N'' END
                            + CASE WHEN @SomenteConferir = 0 AND EXISTS (SELECT 1 FROM #B b INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO WHERE b.SITUACAO = 'EMITIDO' AND v.CANAL = 'API')
                                   THEN N' O sistema já está registrando no Sicredi, pela API: acompanhe a situação na lista.' ELSE N'' END
                            + CASE WHEN @SomenteConferir = 0 AND EXISTS (SELECT 1 FROM #B b INNER JOIN COBR.Convenio v ON v.ID_CONVENIO = b.ID_CONVENIO WHERE b.SITUACAO = 'EMITIDO' AND v.CANAL <> 'API')
                                   THEN N' O próximo passo é a remessa.' ELSE N'' END
                            + CASE WHEN @SomenteConferir = 0 AND @Qtd > 0 THEN N' O cliente só pode pagar depois que o banco registrar.' ELSE N'' END;
        END;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
        VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        SELECT @Sucesso = 0, @Msg = N'Não foi possível emitir os boletos. Nada foi gravado; o erro foi registrado para análise.';
        SELECT CAST(NULL AS BIGINT) AS ID_PARCELA, CAST(NULL AS BIGINT) AS ID_BOLETO, CAST('ERRO' AS VARCHAR(8)) AS SITUACAO, CAST('' AS VARCHAR(40)) AS CODIGO, CAST(N'' AS NVARCHAR(400)) AS MENSAGEM,
               CAST(N'' AS NVARCHAR(150)) AS CLIENTE, CAST(NULL AS SMALLINT) AS PARCELA, CAST(NULL AS SMALLINT) AS QTD_PARCELAS, CAST(NULL AS DATE) AS DT_VENCIMENTO, CAST(NULL AS DECIMAL(18,2)) AS VALOR,
               CAST('' AS VARCHAR(11)) AS NOSSO_NUMERO, CAST('' AS VARCHAR(47)) AS LINHA_DIGITAVEL, @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL;
        RETURN;
    END CATCH;

    IF NOT EXISTS (SELECT 1 FROM #B) INSERT INTO #B (ID_PARCELA, SITUACAO) VALUES (0, 'RECUSA');
    SELECT NULLIF(b.ID_PARCELA, 0) AS ID_PARCELA, b.ID_BOLETO, b.SITUACAO, b.CODIGO, b.MENSAGEM, ISNULL(b.CLIENTE, N'') AS CLIENTE, b.PARCELA, b.QTD_PARCELAS, b.DT_VENCIMENTO, b.VALOR,
           ISNULL(x.NOSSO_NUMERO_TEXTO, '') AS NOSSO_NUMERO, CAST(ISNULL(x.LINHA_DIGITAVEL, '') AS VARCHAR(47)) AS LINHA_DIGITAVEL, @Sucesso AS SUCESSO_GERAL, @Msg AS MENSAGEM_GERAL
    FROM #B b LEFT JOIN COBR.Boleto x ON x.ID_BOLETO = b.ID_BOLETO
    ORDER BY CASE b.SITUACAO WHEN 'RECUSA' THEN 0 WHEN 'AVISO' THEN 1 ELSE 2 END, b.CLIENTE, b.DT_VENCIMENTO, b.ID_PARCELA;
END;
GO

PRINT N'Pacote b7f concluído sem erro.';
GO

SET NOEXEC OFF;
GO
