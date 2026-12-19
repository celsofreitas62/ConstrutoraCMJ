/*******************************************************************************
  Pacote      : V35a - rotinas com os parametros opcionais de teste (@bRunLocal, @Hoje) passam a rodar (SIS_Rotina_Processar v1.1) e resumo diario por e-mail (SIS_Saude_Diaria_Processar, rotina SAUDE_DIARIA, SAUDE_DIARIA_*); banco continua 3.4
  Banco       : SISTEMACMJ_LOCAL (somente desenvolvimento)
  Gerado em   : 19/12/2026 pelo Claude, juntando os arquivos de sql/objetos/
                na ordem da regra 59. NÃO EDITAR ESTE ARQUIVO: corrigir o
                arquivo do objeto e gerar o pacote de novo.
  Pré-requisito: pacotes ba_a e ba_c ja rodados (banco 3.4).
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5.
                Pode rodar de novo: é idempotente.
  Depois      : rodar sql/testes/SIS/02d_Homologacao_SIS.sql e V35_Homologacao_Saude_Diaria.sql.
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
-- Arquivo: sql/objetos/SIS/SIS.SIS_Rotina_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Rotina_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Agendador das rotinas automáticas (substitui o SQL Agent, que
                o Express não tem). O serviço do sistema chama a cada minuto.
                1) Rotina presa além do TEMPO_LIMITE_MINUTOS (o serviço caiu
                   no meio): fecha a execução como ERRO e reagenda.
                2) Roda, uma de cada vez e até @Maximo, as rotinas vencidas:
                   ativas (ou pedidas em "executar agora"), não em execução,
                   com o módulo na licença e habilitado. A captura usa
                   UPDLOCK + READPAST: duas chamadas nunca rodam a mesma.
                3) Cada rotina roda com o contexto do usuário interno
                   "sistema" (a auditoria mostra "sistema" e a origem
                   "rotina:<CODIGO>"), por EXEC da procedure cadastrada em
                   SIS.Rotina (precisa existir; só aceita os parâmetros
                   opcionais de teste @bRunLocal e @Hoje, que ficam no padrão).
                4) Grava o resultado em SIS.Rotina_Execucao e em SIS.Rotina e
                   calcula a próxima execução (fn_SIS_Rotina_Proxima). Erro
                   da rotina vai também para SIS.Log_Erro e não impede as
                   outras de rodar.
                Devolve 1 linha: QTD_EXECUTADAS, QTD_ERRO, QTD_LIBERADAS
                (@Silencioso = 1: não devolve nada).
                Não roda dentro de transação aberta (nem via INSERT-EXEC):
                cada rotina precisa controlar a própria transação.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d).
    v1.1 (19/12/2026) - Achado antes da 3.5: as rotinas LIXEIRA_LIMPEZA,
                        OCORRENCIA_GERAR e LIVRO_ENTREGA_CONFERIR nunca rodavam
                        ("não pode ter parâmetros"), porque as procedures têm os
                        parâmetros opcionais de teste @bRunLocal e @Hoje (regra
                        36). Esses dois passam a ser aceitos (a rotina chama sem
                        argumento, valem os padrões); qualquer outro continua
                        recusado.

  Homologação (LOCAL):
    -- EXEC SIS.SIS_Rotina_Processar @Servidor = N'TESTE';
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Rotina_Processar]
    @Servidor  NVARCHAR(128),
    @Maximo      INT = 10,
    @Silencioso  BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @NomeProc    NVARCHAR(128) = N'[SIS].[SIS_Rotina_Processar]';
    DECLARE @EtapaAtual  VARCHAR(100)  = 'Rotinas presas';
    DECLARE @IdSistema   INT           = (SELECT u.ID_USUARIO FROM SIS.Usuario u WHERE u.LOGIN = 'sistema');
    DECLARE @Feitas      INT           = 0;
    DECLARE @Erros       INT           = 0;
    DECLARE @Liberadas   INT           = 0;
    DECLARE @IdRotina    INT;
    DECLARE @Codigo      VARCHAR(40);
    DECLARE @Proc        NVARCHAR(256);
    DECLARE @Solicitante NVARCHAR(100);
    DECLARE @IdExecucao  BIGINT;
    DECLARE @Inicio      DATETIME2(0);
    DECLARE @ObjId       INT;
    DECLARE @Sql         NVARCHAR(600);
    DECLARE @Resultado   VARCHAR(10);
    DECLARE @Msg         NVARCHAR(1000);
    DECLARE @OrigemCtx   NVARCHAR(256);
    DECLARE @Presas      TABLE (ID_ROTINA INT PRIMARY KEY);

    IF @@TRANCOUNT > 0
        THROW 50001, N'O agendador de rotinas não pode rodar dentro de uma transação.', 1;

    BEGIN TRY
        SET @Servidor = LEFT(ISNULL(@Servidor, N''), 128);
        SET @Maximo   = CASE WHEN ISNULL(@Maximo, 0) < 1 THEN 10 WHEN @Maximo > 100 THEN 100 ELSE @Maximo END;

        -- 1) Presas além do tempo limite
        BEGIN TRANSACTION;

        UPDATE r
           SET r.EM_EXECUCAO      = 0,
               r.ULTIMO_RESULTADO = 'ERRO',
               r.ULTIMA_MENSAGEM  = N'Passou do tempo limite de ' + CAST(r.TEMPO_LIMITE_MINUTOS AS NVARCHAR(10)) + N' min sem terminar (o serviço pode ter parado).',
               r.SOLICITADA_POR   = N'',
               r.PROXIMA_EXECUCAO = CASE WHEN r.ATIVA = 1 THEN SIS.fn_SIS_Rotina_Proxima(r.FREQUENCIA, r.INTERVALO_MINUTOS, r.HORARIO, r.DIAS_SEMANA, r.DIA_MES, SYSDATETIME()) END
        OUTPUT inserted.ID_ROTINA INTO @Presas (ID_ROTINA)
        FROM SIS.Rotina r WITH (UPDLOCK, READPAST, ROWLOCK)
        WHERE r.EM_EXECUCAO = 1
          AND r.DT_INICIO_EXECUCAO < DATEADD(MINUTE, -r.TEMPO_LIMITE_MINUTOS, SYSDATETIME());

        UPDATE e
           SET e.RESULTADO = 'ERRO', e.DT_FIM = SYSDATETIME(), e.MENSAGEM = N'Passou do tempo limite sem terminar.'
        FROM SIS.Rotina_Execucao e
        INNER JOIN @Presas p ON p.ID_ROTINA = e.ID_ROTINA
        WHERE e.RESULTADO = 'EXECUTANDO';

        SET @Liberadas = (SELECT COUNT(*) FROM @Presas);
        COMMIT TRANSACTION;

        -- 2) Vencidas, uma de cada vez
        WHILE @Feitas < @Maximo
        BEGIN
            SET @EtapaAtual = 'Captura';
            SET @IdRotina = NULL;

            BEGIN TRANSACTION;

            SELECT TOP (1) @IdRotina = r.ID_ROTINA, @Codigo = r.CODIGO, @Proc = r.PROCEDIMENTO, @Solicitante = r.SOLICITADA_POR
            FROM SIS.Rotina r WITH (UPDLOCK, READPAST, ROWLOCK)
            INNER JOIN SIS.Modulo m ON m.ID_MODULO = r.ID_MODULO
            WHERE r.EM_EXECUCAO = 0
              AND r.PROXIMA_EXECUCAO <= SYSDATETIME()
              AND (r.ATIVA = 1 OR r.SOLICITADA_POR <> N'')
              AND m.ATIVO = 1 AND m.LIBERADO_LICENCA = 1 AND m.HABILITADO = 1
            ORDER BY r.PROXIMA_EXECUCAO, r.ID_ROTINA;

            IF @IdRotina IS NULL
            BEGIN
                COMMIT TRANSACTION;
                BREAK;
            END;

            SET @Inicio = SYSDATETIME();
            UPDATE SIS.Rotina SET EM_EXECUCAO = 1, DT_INICIO_EXECUCAO = @Inicio WHERE ID_ROTINA = @IdRotina;

            INSERT INTO SIS.Rotina_Execucao (ID_ROTINA, ORIGEM, SOLICITANTE, SERVIDOR, DT_INICIO)
            VALUES (@IdRotina, CASE WHEN @Solicitante <> N'' THEN 'MANUAL' ELSE 'AGENDA' END, @Solicitante, @Servidor, @Inicio);
            SET @IdExecucao = SCOPE_IDENTITY();

            COMMIT TRANSACTION;

            -- 3) Execução
            SET @EtapaAtual = LEFT('Rotina ' + @Codigo, 100);
            SET @Resultado  = 'OK';
            SET @Msg        = N'';

            BEGIN TRY
                SET @OrigemCtx = N'rotina:' + @Codigo;
                EXEC SIS.SIS_Contexto_Gravar @IdUsuario = @IdSistema, @Estacao = @Servidor, @Origem = @OrigemCtx;

                SET @ObjId = OBJECT_ID(@Proc, N'P');
                IF @ObjId IS NULL
                    THROW 50001, N'A procedure cadastrada para a rotina não existe.', 1;
                IF EXISTS (SELECT 1 FROM sys.parameters p WHERE p.object_id = @ObjId AND p.name NOT IN (N'@bRunLocal', N'@Hoje'))
                    THROW 50001, N'A procedure da rotina não pode ter parâmetros.', 1;

                SET @Sql = N'EXEC ' + QUOTENAME(OBJECT_SCHEMA_NAME(@ObjId)) + N'.' + QUOTENAME(OBJECT_NAME(@ObjId)) + N';';
                EXEC sys.sp_executesql @Sql;

                IF @@TRANCOUNT > 0
                BEGIN
                    ROLLBACK TRANSACTION;
                    THROW 50001, N'A rotina terminou com uma transação aberta (desfeita).', 1;
                END;
            END TRY
            BEGIN CATCH
                IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

                SET @Resultado = 'ERRO';
                SET @Msg       = LEFT(ERROR_MESSAGE(), 1000);

                INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
                VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
            END CATCH;

            EXEC SIS.SIS_Contexto_Gravar @IdUsuario = NULL;

            -- 4) Resultado e próxima execução
            SET @EtapaAtual = 'Resultado';
            UPDATE r
               SET r.EM_EXECUCAO      = 0,
                   r.ULTIMA_EXECUCAO  = @Inicio,
                   r.ULTIMO_RESULTADO = @Resultado,
                   r.ULTIMA_MENSAGEM  = @Msg,
                   r.SOLICITADA_POR   = N'',
                   r.PROXIMA_EXECUCAO = CASE WHEN r.ATIVA = 1 THEN SIS.fn_SIS_Rotina_Proxima(r.FREQUENCIA, r.INTERVALO_MINUTOS, r.HORARIO, r.DIAS_SEMANA, r.DIA_MES, SYSDATETIME()) END
            FROM SIS.Rotina r
            WHERE r.ID_ROTINA = @IdRotina;

            UPDATE SIS.Rotina_Execucao
               SET DT_FIM = SYSDATETIME(), RESULTADO = @Resultado, MENSAGEM = @Msg
            WHERE ID_EXECUCAO = @IdExecucao;

            SET @Feitas = @Feitas + 1;
            IF @Resultado = 'ERRO' SET @Erros = @Erros + 1;
        END;

        IF ISNULL(@Silencioso, 0) = 0
            SELECT @Feitas AS QTD_EXECUTADAS, @Erros AS QTD_ERRO, @Liberadas AS QTD_LIBERADAS;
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
-- Arquivo: sql/objetos/SIS/Carga_SIS_Parametro.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Parametro]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 15/11/2026
  Descrição   : Parâmetros de fábrica da base SIS. Só insere o que falta
                (PADRAO_SQL regra 39): valor já alterado pelo administrador
                nunca é sobrescrito. VALOR_PADRAO recebe o mesmo valor de
                fábrica. Cada etapa seguinte acrescenta os seus parâmetros
                (multa, juros, régua de cobrança...) neste arquivo.
                EDITAVEL_ADMIN = 0: só o instalador muda, por script.
                Depende de Carga_SIS_Modulo.sql.

  Changelog:
    v1.0 (15/11/2026) - Criação (etapa 02a).
    v1.1 (15/11/2026) - Etapa 02b: SENHA_PBKDF2_ITERACOES.
    v1.2 (15/11/2026) - Identidade visual por cliente: pasta, logomarcas e
                        cores (valores de fábrica = CMJ).
    v1.3 (16/11/2026) - Etapa 02d: e-mail (domínio interno, minutos preso),
                        pastas de backup e de atualizações.
    v1.4 (17/11/2026) - Etapa 03c: EMAIL_LOCAL_LIBERADOS (exceção controlada do
                        banco de teste, pedido do Celso) e SISTEMA_NOME
                        (nome do sistema por cliente, pedido do Celso: SisCMJ);
                        EMAIL_LOGO_MODO, EMAIL_LOGO_ENDERECO e
                        EMAIL_LOGO_NOME_ARQUIVO (como a logomarca vai no e-mail).
    v1.5 (20/11/2026) - Etapa 03d: EMAIL_RODAPE_CNPJ (CNPJ no rodapé dos e-mails
                        a clientes e terceiros; fábrica N, pedido do Celso).
    v1.6 (20/11/2026) - Etapa 03d: LOGIN_COMPUTADOR_TENTATIVAS e
                        LOGIN_COMPUTADOR_MINUTOS (limite de tentativas por computador).
    v1.7 (20/11/2026) - Etapa 03d: BACKUP_DIAS_MANTER, BACKUP_NUVEM_MANTER e os
                        avisos de atraso (BACKUP_HORAS_ALERTA_COMPLETO/_LOG,
                        BACKUP_DIAS_ALERTA_TESTE).
    v1.8 (20/11/2026) - Etapa 03d2: BACKUP_RESTAURACAO_MOTIVO_MINIMO (restauração
                        pela tela).
    v1.9 (22/11/2026) - Etapa 04a: SENHA_PROVISORIA_PADRAO e SENHA_PROVISORIA_HORAS
                        (botão Reiniciar senha da tela de Usuários; decisão do
                        Celso de 16/11/2026, PADRAO_TELAS regra 13).
    v2.0 (22/11/2026) - Etapa 04b (P20): LIXEIRA_ATIVA, LIXEIRA_DIAS_GUARDA (90),
                        LIXEIRA_AVISO_DIAS, LIXEIRA_AVISO_GRUPO e
                        LIXEIRA_LIMPEZA_ATIVA.
    v2.1 (23/11/2026) - Etapa 04c (P22): NOVIDADES_AVISO_ATIVO,
                        NOVIDADES_VERSOES_MAX (3), VERSAO_AVISO_EMAIL_ATIVO e
                        VERSAO_AVISO_GRUPO.
    v2.2 (25/11/2026) - Etapa 04d (P12, P10): PARCEIRO_ROTULO, PARCEIRO_ROTULO_PLURAL,
                        CEP_CONSULTA_ATIVA, CEP_URL_PRINCIPAL, CEP_URL_RESERVA,
                        CEP_CACHE_DIAS, CNPJ_CONSULTA_ATIVA, CNPJ_URL,
                        CONSULTA_TEMPO_LIMITE_SEG e COBRANCA_APTO_EXIGE_*.
    v2.3 (25/11/2026) - Etapa 04e: CENTRO_ENCERRADO_BLOQUEIA (lançamento novo em
                        centro de custo encerrado: S = bloqueia, N = só avisa) e
                        SELETOR_LIMITE (máximo de linhas nas escolhas com busca).
    v2.4 (25/11/2026) - Etapa 04f2a: FILTRO_SALVO_MAX (filtros salvos por
                        usuário em cada lista).
    v2.5 (28/11/2026) - Etapa P28b (instalação de teste na CMJ): AMBIENTE
                        (PRODUCAO ou TESTE; só o instalador muda),
                        AMBIENTE_TESTE_EMAILS (para onde vão todos os e-mails
                        no ambiente de teste) e AMBIENTE_TESTE_DICAS (dicas de
                        configuração nos e-mails do teste).
    v2.6 (05/12/2026) - P30 (Sistema › Módulos e telas): MODULOS_MOTIVO_OBRIGATORIO
                        e MODULOS_AVISO_TELAS_NOVAS.
    v2.7 (05/12/2026) - P01 (feriados e dias úteis): CALENDARIO_ANO_INICIAL,
                        CALENDARIO_ANOS_FRENTE e CALENDARIO_SABADO_EMPRESA;
                        P01b: CALENDARIO_AVISO_ANOS e CALENDARIO_AVISO_GRUPO.
    v2.8 (07/12/2026) - P02f6a (backup na CMJ): BACKUP_NUVEM_SUBPASTA (subpasta por
                        período na BACKUP_PASTA_EXTERNA, padrão AAAA_MM) e
                        BACKUP_NUVEM_LOGS (copia também os logs, padrão N: o
                        completo das 23h basta para voltar; decisão do Celso);
                        retenção com a empresa: BACKUP_DIAS_MANTER, BACKUP_NUVEM_MANTER
                        e BACKUP_NUVEM_LOGS editáveis pelo administrador;
                        BACKUP_NUVEM_MANTER com padrão 31 (o último mês), conta
                        todas as subpastas (só metadados nos bancos já
                        instalados; o valor nunca é mexido).
    v2.9 (13/12/2026) - P39a (P42, menu "Saídas"): SAIDA_PDF_MAX_LINHAS,
                        SAIDA_EMAIL_MAX_DESTINATARIOS e SAIDA_EMAIL_CONTA.
    v3.0 (19/12/2026) - Versão 3.5: SAUDE_DIARIA_GRUPO (SISTEMA_AVISO) e
                        SAUDE_DIARIA_SEM_NOVIDADE (S) do resumo diário.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Parametro (CHAVE, VALOR, VALOR_PADRAO, TIPO, DESCRICAO, ID_MODULO, EDITAVEL_ADMIN)
SELECT v.CHAVE, v.VALOR, v.VALOR, v.TIPO, v.DESCRICAO, m.ID_MODULO, v.EDITAVEL_ADMIN
FROM (VALUES
        (CAST('EMAIL_TESTE' AS VARCHAR(60)), CAST(N'celsofreitas62@gmail.com' AS NVARCHAR(4000)), CAST('EMAIL' AS VARCHAR(10)),
         CAST(N'Endereço que recebe TODOS os e-mails quando o sistema roda em modo teste (banco _LOCAL).' AS NVARCHAR(400)), CAST('SIS' AS VARCHAR(10)), CAST(0 AS BIT)),
        ('EMAIL_ADMIN_ALERTA', N'', 'EMAIL',
         N'Endereço que recebe os alertas técnicos (falha no envio de e-mail, rotina com erro). Vazio = sem alerta.', 'SIS', 1),
        ('EMAIL_TENTATIVAS_MAX', N'5', 'INTEIRO',
         N'Quantas vezes o serviço tenta reenviar um e-mail com falha temporária antes de desistir.', 'SIS', 1),
        ('SENHA_TAMANHO_MINIMO', N'8', 'INTEIRO',
         N'Quantidade mínima de caracteres da senha dos usuários.', 'SIS', 1),
        ('SENHA_TENTATIVAS_BLOQUEIO', N'5', 'INTEIRO',
         N'Tentativas de senha errada seguidas até o usuário ser bloqueado.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_TENTATIVAS', N'10', 'INTEIRO',
         N'Tentativas de login erradas seguidas, de um mesmo computador (com qualquer usuário), até ele ficar em espera. Mínimo 5.', 'SIS', 1),
        ('LOGIN_COMPUTADOR_MINUTOS', N'15', 'INTEIRO',
         N'Minutos que o computador fica em espera depois de errar o login demais, e janela de contagem das tentativas.', 'SIS', 1),
        ('SESSAO_MINUTOS_INATIVIDADE', N'30', 'INTEIRO',
         N'Minutos sem uso até a sessão expirar e pedir login de novo.', 'SIS', 1),
        ('ANEXO_PASTA_RAIZ', N'C:\SistemaCMJ_Arquivos\Anexos', 'TEXTO',
         N'Pasta do servidor onde os anexos são gravados (o banco guarda só a referência).', 'SIS', 0),
        ('ANEXO_TAMANHO_MAX_MB', N'20', 'INTEIRO',
         N'Tamanho máximo de cada anexo, em MB.', 'SIS', 1),
        ('LOG_PASSO_DIAS_RETENCAO', N'90', 'INTEIRO',
         N'Dias que o log passo a passo das rotinas é guardado (mínimo 7). O log de erros não é apagado.', 'SIS', 1),
        ('SENHA_PBKDF2_ITERACOES', N'600000', 'INTEIRO',
         N'Iterações do PBKDF2-SHA256 usadas pela API ao gravar senha (mínimo aceito: 100000).', 'SIS', 0),
        ('IDENTIDADE_PASTA', N'C:\SistemaCMJ_Arquivos\Identidade', 'TEXTO',
         N'Pasta do servidor com os arquivos de identidade visual do cliente (logomarcas).', 'SIS', 0),
        ('EMPRESA_LOGO', N'logo.png', 'ARQUIVO',
         N'Logomarca vertical completa (documentos, contratos, telas grandes). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_HORIZONTAL', N'logo_horizontal.png', 'ARQUIVO',
         N'Logomarca horizontal (cabeçalho do sistema e dos relatórios). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_EMAIL', N'logo_email.png', 'ARQUIVO',
         N'Logomarca pequena do cabeçalho dos e-mails. Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_LOGO_SIMBOLO', N'logo_simbolo.png', 'ARQUIVO',
         N'Só o símbolo da logomarca (menu recolhido, ícone). Arquivo na pasta de identidade.', 'SIS', 1),
        ('EMPRESA_COR_PRINCIPAL', N'#D43414', 'COR',
         N'Cor principal do cliente: cabeçalhos do sistema, dos relatórios e dos e-mails informativos.', 'SIS', 1),
        ('EMPRESA_COR_SECUNDARIA', N'#A8A8A8', 'COR',
         N'Cor secundária do cliente (detalhes, linhas, textos de apoio).', 'SIS', 1),
        ('EMAIL_COR_ALERTA', N'#E65100', 'COR',
         N'Cor dos avisos de alerta (vencido, falha, divergência). Diferente da cor principal.', 'SIS', 1),
        ('EMAIL_COR_SUCESSO', N'#2E7D32', 'COR',
         N'Cor das confirmações (pagamento recebido, envio concluído).', 'SIS', 1),
        ('EMAIL_DOMINIO_INTERNO', N'', 'TEXTO',
         N'Domínio(s) do e-mail da empresa (ex.: cmj.com.br), separados por vírgula. Esses endereços saem pela conta interna; os demais pela externa. Vazio = todos pela interna.', 'SIS', 1),
        ('SISTEMA_NOME', N'SisCMJ', 'TEXTO',
         N'Nome do sistema mostrado nas telas, nos e-mails (rodapé e remetente) e nos relatórios. Só o administrador geral altera.', 'SIS', 0),
        ('EMAIL_LOGO_MODO', N'EMBUTIDA', 'TEXTO',
         N'Logomarca nos e-mails: EMBUTIDA (vai dentro do e-mail), ENDERECO (puxada do endereço público EMAIL_LOGO_ENDERECO, não aparece como anexo) ou SEM_IMAGEM (só a faixa colorida).', 'SIS', 0),
        ('EMAIL_LOGO_ENDERECO', N'', 'TEXTO',
         N'Endereço público (https://...) da logomarca, usado quando EMAIL_LOGO_MODO = ENDERECO.', 'SIS', 0),
        ('EMAIL_LOGO_NOME_ARQUIVO', N'CMJ.png', 'TEXTO',
         N'Nome com que a logomarca embutida aparece para quem recebe o e-mail (ex.: CMJ.png).', 'SIS', 0),
        ('EMAIL_LOCAL_LIBERADOS', N'', 'TEXTO',
         N'Só no banco de teste (_LOCAL): tipos de e-mail que saem para os destinatários reais em vez de irem para o EMAIL_TESTE, separados por vírgula (ex.: COMUNICADO). Vazio = todos desviados. Não tem efeito em produção.', 'SIS', 0),
        ('EMAIL_MINUTOS_PRESO', N'15', 'INTEIRO',
         N'Minutos que um e-mail pode ficar "processando" antes de voltar para a fila (serviço parou no meio). Mínimo 5.', 'SIS', 1),
        ('BACKUP_PASTA', N'C:\SistemaCMJ_Arquivos\Backup', 'TEXTO',
         N'Pasta do servidor onde ficam os backups do banco.', 'SIS', 0),
        ('BACKUP_PASTA_EXTERNA', N'', 'TEXTO',
         N'Pasta fora do servidor (disco externo ou pasta sincronizada com a nuvem) para onde os backups são copiados. Vazio = não copia.', 'SIS', 0),
        ('BACKUP_DIAS_MANTER', N'7', 'INTEIRO',
         N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados (nunca o último completo nem os logs depois dele). Decisão da empresa, conforme o espaço do disco.', 'SIS', 1),
        ('BACKUP_NUVEM_MANTER', N'31', 'INTEIRO',
         N'Quantos backups completos (um por dia) ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA), contando todas as subpastas: 31 = o último mês (padrão), 62 = dois meses. As subpastas que ficarem vazias são apagadas. Decisão da empresa, conforme o espaço da nuvem. 0 = não copia.', 'SIS', 1),
        ('BACKUP_NUVEM_SUBPASTA', N'AAAA_MM', 'TEXTO',
         N'Subpasta criada pelo sistema dentro da BACKUP_PASTA_EXTERNA para separar os backups por período: AAAA = ano, MM = mês, DD = dia (ex.: AAAA_MM = 2027_01). Vazio = tudo direto na pasta, sem subpasta.', 'SIS', 0),
        ('BACKUP_NUVEM_LOGS', N'N', 'SN',
         N'Copia também os backups do log (de hora em hora) para a BACKUP_PASTA_EXTERNA, na subpasta do período, para dar para restaurar até a última hora a partir da cópia da nuvem. N (padrão) = só o completo diário, que sozinho já volta o banco como estava naquele horário.', 'SIS', 1),
        ('BACKUP_HORAS_ALERTA_COMPLETO', N'26', 'INTEIRO',
         N'Avisa por e-mail se o último backup completo sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_HORAS_ALERTA_LOG', N'3', 'INTEIRO',
         N'Avisa por e-mail se o último backup do log (de hora em hora) sem erro tiver mais horas que isto.', 'SIS', 0),
        ('BACKUP_DIAS_ALERTA_TESTE', N'8', 'INTEIRO',
         N'Avisa por e-mail se o último teste de restauração sem erro tiver mais dias que isto.', 'SIS', 0),
        ('BACKUP_RESTAURACAO_MOTIVO_MINIMO', N'10', 'INTEIRO',
         N'Quantidade mínima de letras do motivo obrigatório ao pedir uma restauração de backup pela tela.', 'SIS', 0),
        ('ATUALIZACAO_PASTA', N'C:\SistemaCMJ_Arquivos\Atualizacoes', 'TEXTO',
         N'Pasta do servidor onde ficam os pacotes de atualização e o certificado usados pela tela Instalação e manutenção.', 'SIS', 0),
        ('EMAIL_RODAPE_CNPJ', N'N', 'SN',
         N'Mostrar o CNPJ da empresa no rodapé dos e-mails enviados a clientes e terceiros (S/N).', 'SIS', 1),
        ('CIDADE_PADRAO', N'Poços de Caldas', 'TEXTO',
         N'Cidade sugerida nos cadastros e nos documentos.', 'CAD', 1),
        ('SENHA_PROVISORIA_PADRAO', N'@12345', 'TEXTO',
         N'Senha provisória dada pelo botão Reiniciar senha da tela de Usuários. O usuário é obrigado a trocá-la no primeiro acesso.', 'SIS', 0),
        ('SENHA_PROVISORIA_HORAS', N'24', 'INTEIRO',
         N'Horas que a senha provisória vale. Passado esse tempo sem o usuário trocar, o login recusa e é preciso reiniciar a senha de novo. 0 = não vence. Não vale para o administrador geral.', 'SIS', 1),
        ('LIXEIRA_ATIVA', N'S', 'SN',
         N'S = o botão Excluir das telas manda o registro para a lixeira (recuperável). N = a lixeira fica desligada e só é possível desativar.', 'SIS', 1),
        ('LIXEIRA_DIAS_GUARDA', N'90', 'INTEIRO',
         N'Dias que um registro excluído fica na lixeira antes de ser apagado de vez (mínimo 1). Cada tela pode ter prazo próprio na configuração das tabelas; vazio = vale este.', 'SIS', 1),
        ('LIXEIRA_AVISO_DIAS', N'1', 'INTEIRO',
         N'Com quantos dias de antecedência o e-mail avisa o que será apagado de vez da lixeira. 0 = sem aviso.', 'SIS', 1),
        ('LIXEIRA_AVISO_GRUPO', N'LIXEIRA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do que será apagado da lixeira (tela Grupos de e-mail).', 'SIS', 1),
        ('LIXEIRA_LIMPEZA_ATIVA', N'S', 'SN',
         N'S = a rotina diária apaga de vez o que passou do prazo da lixeira. N = nada é apagado (o aviso continua saindo).', 'SIS', 1),
        ('NOVIDADES_AVISO_ATIVO', N'S', 'SN',
         N'S = depois de cada atualização, cada usuário vê uma vez a janela "O que há de novo" com as notas da versão. N = não mostra (as notas continuam em Sistema › Versões).', 'SIS', 1),
        ('NOVIDADES_VERSOES_MAX', N'3', 'INTEIRO',
         N'Quantas versões, no máximo, a janela "O que há de novo" mostra de uma vez (as mais novas); as outras ficam em Sistema › Versões.', 'SIS', 1),
        ('VERSAO_AVISO_EMAIL_ATIVO', N'S', 'SN',
         N'S = cada atualização concluída manda a nota da versão por e-mail ao grupo do parâmetro VERSAO_AVISO_GRUPO. N = não manda.', 'SIS', 1),
        ('VERSAO_AVISO_GRUPO', N'VERSAO_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe a nota da versão depois de cada atualização (tela Grupos de e-mail).', 'SIS', 1),
        ('PARCEIRO_ROTULO', N'Parceiro', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (singular). Ex.: Parceiro.', 'CAD', 0),
        ('PARCEIRO_ROTULO_PLURAL', N'Parceiros', 'TEXTO',
         N'Nome do cadastro de pessoas nas telas e menus (plural). Ex.: Parceiros.', 'CAD', 0),
        ('CEP_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CEP, o servidor consulta o endereço na internet (ViaCEP; reserva BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CEP_URL_PRINCIPAL', N'https://viacep.com.br/ws/{cep}/json/', 'TEXTO',
         N'Endereço da consulta principal de CEP ({cep} = 8 dígitos). Formato de resposta do ViaCEP.', 'CAD', 0),
        ('CEP_URL_RESERVA', N'https://brasilapi.com.br/api/cep/v1/{cep}', 'TEXTO',
         N'Endereço da consulta de CEP usada quando a principal falha ({cep} = 8 dígitos). Formato da BrasilAPI. Vazio = sem reserva.', 'CAD', 0),
        ('CEP_CACHE_DIAS', N'180', 'INTEIRO',
         N'Dias que um endereço consultado fica guardado antes de consultar de novo na internet.', 'CAD', 1),
        ('CNPJ_CONSULTA_ATIVA', N'S', 'SN',
         N'S = ao digitar o CNPJ, o servidor consulta razão social, nome fantasia, endereço e situação na Receita (BrasilAPI). N = digitação manual.', 'CAD', 1),
        ('CNPJ_URL', N'https://brasilapi.com.br/api/cnpj/v1/{cnpj}', 'TEXTO',
         N'Endereço da consulta de CNPJ ({cnpj} = 14 caracteres). Formato da BrasilAPI.', 'CAD', 0),
        ('CONSULTA_TEMPO_LIMITE_SEG', N'8', 'INTEIRO',
         N'Segundos de espera de cada consulta na internet (CEP, CNPJ) antes de desistir e deixar digitar à mão.', 'CAD', 0),
        ('COBRANCA_APTO_EXIGE_DOCUMENTO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CPF ou CNPJ válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_ENDERECO', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige CEP, logradouro, número, bairro, cidade e UF.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_EMAIL', N'S', 'SN',
         N'Cadastro apto para cobrança (boleto): exige e-mail principal (ou de cobrança) válido.', 'CAD', 1),
        ('COBRANCA_APTO_EXIGE_TELEFONE', N'N', 'SN',
         N'Cadastro apto para cobrança (boleto): exige celular ou telefone.', 'CAD', 1),
        ('CENTRO_ENCERRADO_BLOQUEIA', N'S', 'SN',
         N'Lançamento novo com data depois do encerramento do centro de custo (obra entregue): S = bloqueia; N = só avisa.', 'CAD', 1),
        ('SELETOR_LIMITE', N'50', 'INTEIRO',
         N'Máximo de linhas mostradas nas escolhas com busca (conta do plano, centro de custo, conta bancária).', 'CAD', 0),
        ('FILTRO_SALVO_MAX', N'20', 'INTEIRO',
         N'Quantos filtros salvos cada usuário pode ter em cada lista (ex.: "Vencidos da CMJ" em Contas a receber).', 'SIS', 1),
        ('AMBIENTE', N'PRODUCAO', 'TEXTO',
         N'PRODUCAO = sistema oficial. TESTE = instalação de teste (homologação): faixa "AMBIENTE DE TESTE" em todas as telas e todos os e-mails desviados para AMBIENTE_TESTE_EMAILS, com "[TESTE]" no assunto. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_EMAILS', N'', 'TEXTO',
         N'Só no AMBIENTE = TESTE: endereços que recebem TODOS os e-mails do sistema, no lugar dos destinatários reais (separados por ponto e vírgula). Vazio = vale o EMAIL_TESTE. Só o instalador muda, por script.', 'SIS', 0),
        ('AMBIENTE_TESTE_DICAS', N'S', 'SN',
         N'Só no AMBIENTE = TESTE: S = cada e-mail traz no topo para quem iria em produção e as dicas do que pode ser configurado nele. N = só o aviso de teste.', 'SIS', 1),
        ('MODULOS_MOTIVO_OBRIGATORIO', N'S', 'SN',
         N'Tela Sistema › Módulos e telas: S = ligar, desligar ou deixar só para teste exige o motivo (fica no histórico). N = motivo opcional.', 'SIS', 0),
        ('MODULOS_AVISO_TELAS_NOVAS', N'S', 'SN',
         N'S = o administrador geral vê o aviso "telas novas esperando liberação" (telas que chegaram desligadas numa versão nova). N = sem aviso.', 'SIS', 0),
        ('CALENDARIO_ANO_INICIAL', N'2000', 'INTEIRO',
         N'Calendário de dias úteis: primeiro ano guardado pronto (datas antes dele são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_ANOS_FRENTE', N'15', 'INTEIRO',
         N'Calendário de dias úteis: quantos anos depois do atual ficam guardados prontos (datas depois são calculadas na hora). Só o instalador muda, por script.', 'SIS', 0),
        ('CALENDARIO_SABADO_EMPRESA', N'N', 'SN',
         N'S = a empresa tem expediente no sábado (calendário EMPRESA). N = sábado não é dia útil. O calendário BANCO nunca considera o sábado útil.', 'SIS', 1),
        ('CALENDARIO_AVISO_ANOS', N'5', 'INTEIRO',
         N'Calendário de dias úteis: avisa por e-mail (rotina mensal) e na tela de Feriados quando o calendário pronto tiver menos que estes anos à frente. 0 = não avisa.', 'SIS', 1),
        ('CALENDARIO_AVISO_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Grupo de e-mail que recebe o aviso do calendário de dias úteis (falha da rotina ou calendário curto).', 'SIS', 1),
        ('SAIDA_PDF_MAX_LINHAS', N'3000', 'INTEIRO',
         N'Menu Saídas: máximo de linhas num PDF ou numa impressão. Acima disso o sistema pede para usar o Excel ou filtrar mais (PDF muito grande demora e ninguém lê).', 'SIS', 1),
        ('SAIDA_EMAIL_MAX_DESTINATARIOS', N'10', 'INTEIRO',
         N'Menu Saídas: máximo de destinatários (Para + Cópia) num envio por e-mail.', 'SIS', 1),
        ('SAIDA_EMAIL_CONTA', N'INTERNA', 'TEXTO',
         N'Menu Saídas: conta de e-mail que envia os arquivos (INTERNA ou EXTERNA, as contas da configuração do e-mail).', 'SIS', 0),
        ('SAUDE_DIARIA_GRUPO', N'SISTEMA_AVISO', 'TEXTO',
         N'Resumo diário do sistema (rotina SAUDE_DIARIA, 07:30): grupo de e-mail que recebe (erros, rotinas, e-mails com erro e conciliação pendente).', 'SIS', 1),
        ('SAUDE_DIARIA_SEM_NOVIDADE', N'S', 'SN',
         N'Resumo diário do sistema: S = manda todo dia, mesmo sem erro ("tudo certo"); N = só quando houver erro.', 'SIS', 1)
     ) v (CHAVE, VALOR, TIPO, DESCRICAO, MODULO, EDITAVEL_ADMIN)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Parametro p WHERE p.CHAVE = v.CHAVE);
GO

-- v2.8: nos bancos já instalados, retenção do backup fica com a empresa (editável pelo administrador)
-- e o padrão da nuvem passa a 31 (o último mês). O VALOR nunca é mexido (regra 39): só metadados.
UPDATE SIS.Parametro
   SET EDITAVEL_ADMIN = 1
 WHERE CHAVE IN ('BACKUP_DIAS_MANTER', 'BACKUP_NUVEM_MANTER', 'BACKUP_NUVEM_LOGS')
   AND EDITAVEL_ADMIN = 0;
UPDATE SIS.Parametro
   SET DESCRICAO = N'Quantos backups completos (um por dia) ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA), contando todas as subpastas: 31 = o último mês (padrão), 62 = dois meses. As subpastas que ficarem vazias são apagadas. Decisão da empresa, conforme o espaço da nuvem. 0 = não copia.', VALOR_PADRAO = N'31'
 WHERE CHAVE = 'BACKUP_NUVEM_MANTER'
   AND (VALOR_PADRAO <> N'31' OR DESCRICAO <> N'Quantos backups completos (um por dia) ficam na pasta da nuvem (BACKUP_PASTA_EXTERNA), contando todas as subpastas: 31 = o último mês (padrão), 62 = dois meses. As subpastas que ficarem vazias são apagadas. Decisão da empresa, conforme o espaço da nuvem. 0 = não copia.');
UPDATE SIS.Parametro
   SET DESCRICAO = N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados (nunca o último completo nem os logs depois dele). Decisão da empresa, conforme o espaço do disco.'
 WHERE CHAVE = 'BACKUP_DIAS_MANTER'
   AND DESCRICAO = N'Dias de backup guardados na pasta do servidor (completos e do log); os mais antigos são apagados.';
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/SIS.SIS_Saude_Diaria_Processar.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : [SIS].[SIS_Saude_Diaria_Processar]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 19/12/2026
  Descrição   : Rotina agendada SAUDE_DIARIA (todo dia às 07:30; sugestão do
                Claude aprovada pelo Celso para a virada de 21/12/2026): um
                e-mail por dia para o grupo SAUDE_DIARIA_GRUPO (padrão
                SISTEMA_AVISO: o administrador geral e a administradora do
                sistema) com o que aconteceu nas últimas 24 horas:
                  - erros registrados (SIS.Log_Erro), por rotina/tela;
                  - rotinas que terminaram com erro;
                  - e-mails que não saíram (ERRO);
                  - conciliação: linhas do extrato pendentes por conta que
                    concilia (só depois do saldo inicial) e as baixas
                    automáticas do dia anterior.
                Assunto com "tudo certo" ou "atenção". SAUDE_DIARIA_SEM_NOVIDADE
                = N: sem erro nenhum, não manda. @Hoje e @bRunLocal só para
                teste (regra 36; no LOCAL a chave do e-mail não se repete).
  Changelog:
    v1.0 (19/12/2026) - Criação (antes da versão 3.5).
  Homologação (LOCAL): ver sql/testes/SIS/V35_Homologacao_Saude_Diaria.sql.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE [SIS].[SIS_Saude_Diaria_Processar]
    @bRunLocal  BIT  = NULL,
    @Hoje       DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET @bRunLocal = ISNULL(@bRunLocal, CASE WHEN DB_NAME() LIKE '%[_]LOCAL' THEN 1 ELSE 0 END);
    SET @Hoje      = ISNULL(@Hoje, CAST(SYSDATETIME() AS DATE));

    DECLARE @NomeProc   NVARCHAR(128) = N'[SIS].[SIS_Saude_Diaria_Processar]';
    DECLARE @EtapaAtual VARCHAR(100)  = 'Levantamento';
    DECLARE @Sistema    NVARCHAR(100) = ISNULL(SIS.fn_SIS_Parametro('SISTEMA_NOME'), N'SisCMJ');
    DECLARE @SemNovidade BIT = CASE WHEN UPPER(ISNULL(SIS.fn_SIS_Parametro('SAUDE_DIARIA_SEM_NOVIDADE'), N'S')) = N'N' THEN 0 ELSE 1 END;
    DECLARE @Ate        DATETIME2(0)  = CASE WHEN @Hoje = CAST(SYSDATETIME() AS DATE) THEN SYSDATETIME() ELSE DATEADD(DAY, 1, CAST(@Hoje AS DATETIME2(0))) END;
    DECLARE @De         DATETIME2(0)  = DATEADD(HOUR, -24, @Ate);
    DECLARE @Grupo VARCHAR(30), @Para NVARCHAR(MAX), @Texto NVARCHAR(MAX), @Corpo NVARCHAR(MAX), @Assunto NVARCHAR(400), @Chave NVARCHAR(200), @IdEmail BIGINT;
    DECLARE @QtdErros INT = 0, @QtdRotinas INT = 0, @QtdEmails INT = 0, @QtdPend INT = 0, @QtdAuto INT = 0;
    DECLARE @TabErros NVARCHAR(MAX), @TabRotinas NVARCHAR(MAX), @TabPend NVARCHAR(MAX);

    BEGIN TRY
        SELECT @QtdErros = COUNT(*) FROM SIS.Log_Erro WITH (NOLOCK) WHERE DT_ERRO >= @De AND DT_ERRO < @Ate;
        SELECT @TabErros = STRING_AGG(CAST(N'<tr><td>' + SIS.fn_SIS_Texto_HTML(x.ROTINA) + N'</td><td align="right">' + CAST(x.QTD AS NVARCHAR(10))
                                           + N'</td><td>' + SIS.fn_SIS_Texto_HTML(LEFT(x.MSG, 200)) + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                           WITHIN GROUP (ORDER BY x.QTD DESC, x.ROTINA)
        FROM (SELECT TOP 10 LEFT(ISNULL(e.ROTINA, N''), 150) AS ROTINA, COUNT(*) AS QTD,
                     (SELECT TOP 1 e2.MENSAGEM FROM SIS.Log_Erro e2 WITH (NOLOCK)
                      WHERE ISNULL(e2.ROTINA, N'') = ISNULL(e.ROTINA, N'') AND e2.DT_ERRO >= @De AND e2.DT_ERRO < @Ate ORDER BY e2.DT_ERRO DESC) AS MSG
              FROM SIS.Log_Erro e WITH (NOLOCK)
              WHERE e.DT_ERRO >= @De AND e.DT_ERRO < @Ate
              GROUP BY e.ROTINA
              ORDER BY COUNT(*) DESC) x;

        SELECT @QtdRotinas = COUNT(*) FROM SIS.Rotina_Execucao x WITH (NOLOCK) WHERE x.RESULTADO = 'ERRO' AND x.DT_INICIO >= @De AND x.DT_INICIO < @Ate;
        SELECT @TabRotinas = STRING_AGG(CAST(N'<li>' + SIS.fn_SIS_Texto_HTML(r.NOME) + N': ' + CAST(z.QTD AS NVARCHAR(10)) + N' vez(es)</li>' AS NVARCHAR(MAX)), N'')
        FROM (SELECT x.ID_ROTINA, COUNT(*) AS QTD FROM SIS.Rotina_Execucao x WITH (NOLOCK)
              WHERE x.RESULTADO = 'ERRO' AND x.DT_INICIO >= @De AND x.DT_INICIO < @Ate GROUP BY x.ID_ROTINA) z
        INNER JOIN SIS.Rotina r WITH (NOLOCK) ON r.ID_ROTINA = z.ID_ROTINA;

        SELECT @QtdEmails = COUNT(*) FROM SIS.Email_Fila f WITH (NOLOCK) WHERE f.STATUS = 'ERRO' AND f.DT_CRIACAO >= @De AND f.DT_CRIACAO < @Ate;

        SET @EtapaAtual = 'Conciliação';
        SELECT @QtdPend = ISNULL(SUM(z.QTD), 0),
               @TabPend = STRING_AGG(CAST(N'<tr><td>' + SIS.fn_SIS_Texto_HTML(z.CONTA) + N'</td><td align="right">' + CAST(z.QTD AS NVARCHAR(10))
                                          + N'</td><td>' + CONVERT(NVARCHAR(10), z.MAIS_ANTIGA, 103) + N'</td></tr>' AS NVARCHAR(MAX)), N'')
                          WITHIN GROUP (ORDER BY z.QTD DESC)
        FROM (SELECT c.DESCRICAO AS CONTA, COUNT(*) AS QTD, MIN(l.DT_LANCAMENTO) AS MAIS_ANTIGA
              FROM BANCO.Extrato_Linha l WITH (NOLOCK)
              INNER JOIN BANCO.Conta c WITH (NOLOCK) ON c.ID_CONTA = l.ID_CONTA
              WHERE l.SITUACAO = 'PENDENTE' AND c.CONCILIA = 1 AND c.ATIVO = 1
                AND (c.DT_SALDO_INICIAL IS NULL OR l.DT_LANCAMENTO >= c.DT_SALDO_INICIAL)
              GROUP BY c.DESCRICAO) z;
        SELECT @QtdAuto = COUNT(*) FROM BANCO.Extrato_Linha l WITH (NOLOCK)
        WHERE l.BAIXA_AUTO = 1 AND l.SITUACAO = 'CONCILIADA' AND l.DT_SITUACAO >= @De AND l.DT_SITUACAO < @Ate;

        IF @SemNovidade = 0 AND @QtdErros + @QtdRotinas + @QtdEmails = 0
            RETURN;

        SET @EtapaAtual = 'E-mail';
        SET @Grupo = CONVERT(VARCHAR(30), LTRIM(RTRIM(ISNULL(SIS.fn_SIS_Parametro('SAUDE_DIARIA_GRUPO'), N''))));
        SET @Para  = CASE WHEN @Grupo = '' THEN N'' ELSE SIS.fn_SIS_Emails_Do_Grupo(@Grupo) END;
        IF @Para = N''
        BEGIN
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, 0, N'Resumo diário não enviado: o grupo de e-mail do parâmetro SAUDE_DIARIA_GRUPO está vazio ou sem destinatário.', 0, SYSDATETIME());
            RETURN;
        END;

        SET @Texto = N'<p>Resumo das últimas 24 horas (de ' + CONVERT(NVARCHAR(10), @De, 103) + N' ' + LEFT(CONVERT(NVARCHAR(8), @De, 108), 5)
                   + N' a ' + CONVERT(NVARCHAR(10), @Ate, 103) + N' ' + LEFT(CONVERT(NVARCHAR(8), @Ate, 108), 5) + N').</p>'
                   + N'<ul><li><b>Erros registrados:</b> ' + CAST(@QtdErros AS NVARCHAR(10)) + N'</li>'
                   + N'<li><b>Rotinas com erro:</b> ' + CAST(@QtdRotinas AS NVARCHAR(10)) + N'</li>'
                   + N'<li><b>E-mails que não saíram:</b> ' + CAST(@QtdEmails AS NVARCHAR(10)) + N'</li>'
                   + N'<li><b>Baixas automáticas na conciliação:</b> ' + CAST(@QtdAuto AS NVARCHAR(10)) + N'</li>'
                   + N'<li><b>Linhas do extrato pendentes de conciliar:</b> ' + CAST(@QtdPend AS NVARCHAR(10)) + N'</li></ul>'
                   + CASE WHEN @QtdErros > 0 THEN N'<p><b>Erros por rotina ou tela</b> (os 10 mais frequentes; detalhe em Sistema › Log de erros):</p>'
                          + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Onde</th><th>Vezes</th><th>Último erro</th></tr>'
                          + ISNULL(@TabErros, N'') + N'</table>' ELSE N'' END
                   + CASE WHEN @QtdRotinas > 0 THEN N'<p><b>Rotinas com erro</b> (Sistema › Rotinas):</p><ul>' + ISNULL(@TabRotinas, N'') + N'</ul>' ELSE N'' END
                   + CASE WHEN @QtdEmails > 0 THEN N'<p><b>E-mails com erro</b>: confira em Sistema › E-mails enviados e reenvie.</p>' ELSE N'' END
                   + CASE WHEN @QtdPend > 0 THEN N'<p><b>Conciliação pendente por conta</b> (Bancos › Conciliação):</p>'
                          + N'<table cellpadding="6" cellspacing="0" border="1" style="border-collapse:collapse"><tr><th>Conta</th><th>Linhas</th><th>Mais antiga</th></tr>'
                          + ISNULL(@TabPend, N'') + N'</table>' ELSE N'' END
                   + N'<p>Este resumo sai todo dia às 07:30 (rotina SAUDE_DIARIA). Para mandar só quando houver erro, use SAUDE_DIARIA_SEM_NOVIDADE = N.</p>';
        SET @Corpo   = SIS.fn_SIS_Email_HTML(N'Resumo diário do sistema', CASE WHEN @QtdErros + @QtdRotinas + @QtdEmails > 0 THEN 'ALERTA' ELSE 'SUCESSO' END,
                                             @Texto, @NomeProc, @Grupo, 0);
        SET @Assunto = LEFT(@Sistema + N' - Resumo diário de ' + CONVERT(NVARCHAR(10), @Hoje, 103) + N': '
                            + CASE WHEN @QtdErros + @QtdRotinas + @QtdEmails > 0
                                   THEN N'atenção (' + CAST(@QtdErros AS NVARCHAR(10)) + N' erro(s))' ELSE N'tudo certo' END, 400);
        SET @Chave   = N'SAUDE_DIARIA_' + CONVERT(NVARCHAR(8), @Hoje, 112)
                     + CASE WHEN @bRunLocal = 1 THEN N'_' + CONVERT(NVARCHAR(30), SYSDATETIME(), 126) ELSE N'' END;
        EXEC SIS.SIS_Email_Enfileirar @Para = @Para, @Assunto = @Assunto, @CorpoHTML = @Corpo, @Tipo = 'SAUDE_DIARIA',
             @Origem = @NomeProc, @ChaveOrigem = @Chave, @Grupo = @Grupo, @IdEmail = @IdEmail OUTPUT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> -1
            INSERT INTO SIS.Log_Erro (ROTINA, ETAPA, NUMERO_ERRO, MENSAGEM, LINHA, DT_ERRO)
            VALUES (@NomeProc, @EtapaAtual, ERROR_NUMBER(), ERROR_MESSAGE(), ERROR_LINE(), SYSDATETIME());
        THROW;
    END CATCH;
END;
GO

-- =============================================================================
-- Arquivo: sql/objetos/SIS/Carga_SIS_Rotina.sql
-- =============================================================================
/*******************************************************************************
  Objeto      : carga inicial de [SIS].[Rotina]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 16/11/2026
  Descrição   : Rotinas automáticas da base SIS. Só insere o que falta
                (regra 39): agenda já mudada pela tela não é desfeita.
                Cada etapa seguinte acrescenta aqui as rotinas do seu módulo
                (ex.: avisos de vencimento, retorno do banco), com a
                procedure sem parâmetros que a rotina chama.
                A próxima execução é calculada na inclusão.

  Changelog:
    v1.0 (16/11/2026) - Criação (etapa 02d): limpeza do log passo a passo e
                        liberação de e-mails presos.
    v1.1 (22/11/2026) - Etapa 04b (P20): LIXEIRA_LIMPEZA (limpeza e aviso da
                        lixeira, todo dia às 06:40).
    v1.2 (05/12/2026) - P01b: CALENDARIO_ESTENDER (todo dia 1º às 05:20: estende
                        o calendário de dias úteis e avisa se ficar curto).
    v1.3 (06/12/2026) - P02e1: OCORRENCIA_GERAR (todo dia às 05:40: geração
                        automática das ocorrências mensais; só age com
                        FIN_OCORRENCIA_AUTO_ATIVA = S).
    v1.4 (06/12/2026) - P33b2: LIVRO_ENTREGA_CONFERIR (todo dia às 06:15:
                        avisa se alguma entrega do livro caixa contábil ficou
                        desatualizada).
    v1.5 (19/12/2026) - Versão 3.5: SAUDE_DIARIA (todo dia às 07:30: resumo
                        diário por e-mail de erros, rotinas, e-mails e
                        conciliação pendente).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

INSERT INTO SIS.Rotina (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, ID_MODULO, FREQUENCIA, INTERVALO_MINUTOS, HORARIO, DIAS_SEMANA, DIA_MES,
                        TEMPO_LIMITE_MINUTOS, ATIVA, PROXIMA_EXECUCAO, USUARIO_CRIACAO)
SELECT v.CODIGO, v.NOME, v.DESCRICAO, v.PROCEDIMENTO, m.ID_MODULO, v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES,
       v.LIMITE, 1, SIS.fn_SIS_Rotina_Proxima(v.FREQUENCIA, v.INTERVALO, v.HORARIO, v.DIAS, v.DIA_MES, SYSDATETIME()), N'instalacao'
FROM (VALUES
        (CAST('LOG_LIMPEZA' AS VARCHAR(40)), CAST(N'Limpeza do log passo a passo' AS NVARCHAR(80)),
         CAST(N'Apaga o log passo a passo das rotinas mais antigo que o parâmetro LOG_PASSO_DIAS_RETENCAO. O log de erros não é apagado.' AS NVARCHAR(400)),
         CAST(N'SIS.SIS_Log_Limpar_Processar' AS NVARCHAR(256)), CAST('SIS' AS VARCHAR(10)), CAST('DIARIA' AS VARCHAR(10)),
         CAST(0 AS INT), CAST('03:10' AS TIME(0)), CAST('' AS VARCHAR(20)), CAST(0 AS TINYINT), CAST(60 AS INT)),
        ('EMAIL_PRESOS', N'Liberar e-mails presos',
         N'Devolve para a fila os e-mails que ficaram "processando" (o serviço parou no meio do envio), conforme o parâmetro EMAIL_MINUTOS_PRESO.',
         N'SIS.SIS_Email_Presos_Liberar', 'SIS', 'MINUTOS', 10, '00:00', '', 0, 10),
        ('LIXEIRA_LIMPEZA', N'Lixeira: limpeza e aviso',
         N'Apaga de vez o que passou do prazo da lixeira (LIXEIRA_DIAS_GUARDA ou o prazo da tela) e avisa por e-mail o que será apagado nos próximos LIXEIRA_AVISO_DIAS dia(s).',
         N'SIS.SIS_Lixeira_Processar', 'SIS', 'DIARIA', 0, '06:40', '', 0, 30),
        ('CALENDARIO_ESTENDER', N'Calendário: estender',
         N'Refaz o calendário de dias úteis (anda sozinho um ano a cada virada de ano) e avisa por e-mail (CALENDARIO_AVISO_GRUPO) se falhar ou se ficar com menos de CALENDARIO_AVISO_ANOS anos à frente.',
         N'SIS.SIS_Calendario_Processar', 'SIS', 'MENSAL', 0, '05:20', '', 1, 10),
        ('OCORRENCIA_GERAR', N'Ocorrências mensais: gerar',
         N'Lança sozinha as ocorrências mensais marcadas "geração automática" (FIN_OCORRENCIA_AUTO_DIAS_ANTES dias antes da virada, FIN_OCORRENCIA_AUTO_MESES_FRENTE mês à frente) e avisa por e-mail (FIN_OCORRENCIA_AUTO_GRUPO). Só age com FIN_OCORRENCIA_AUTO_ATIVA = S.',
         N'FIN.FIN_Ocorrencia_Automatica_Processar', 'FIN', 'DIARIA', 0, '05:40', '', 0, 30),
        ('LIVRO_ENTREGA_CONFERIR', N'Livro caixa: conferir entregas',
         N'Confere se alguma entrega do livro caixa contábil dos últimos FIN_LIVRO_CONFERIR_MESES meses ficou desatualizada (lançamento alterado depois de entregue) e avisa por e-mail (FIN_LIVRO_AVISO_GRUPO), uma vez por entrega.',
         N'FIN.FIN_Livro_Entrega_Conferir_Processar', 'FIN', 'DIARIA', 0, '06:15', '', 0, 30),
        ('SAUDE_DIARIA', N'Resumo diário do sistema',
         N'Manda por e-mail (SAUDE_DIARIA_GRUPO) o resumo das últimas 24 horas: erros registrados, rotinas com erro, e-mails que não saíram, baixas automáticas e linhas do extrato pendentes de conciliar.',
         N'SIS.SIS_Saude_Diaria_Processar', 'SIS', 'DIARIA', 0, '07:30', '', 0, 10)
     ) v (CODIGO, NOME, DESCRICAO, PROCEDIMENTO, MODULO, FREQUENCIA, INTERVALO, HORARIO, DIAS, DIA_MES, LIMITE)
INNER JOIN SIS.Modulo m ON m.CODIGO = v.MODULO
WHERE NOT EXISTS (SELECT 1 FROM SIS.Rotina r WHERE r.CODIGO = v.CODIGO);
GO

PRINT N'Pacote v35a concluído sem erro.';
GO

SET NOEXEC OFF;
GO
