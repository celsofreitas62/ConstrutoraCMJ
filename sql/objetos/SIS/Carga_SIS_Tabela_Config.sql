/*******************************************************************************
  Objeto      : carga de [SIS].[Tabela_Config] e do grupo de e-mail da lixeira
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 22/11/2026
  Descrição   : Configuração do desfazer e da lixeira por tabela (P20,
                docs/requisitos/Lixeira_Desfazer.md). Inclui o que falta e
                acerta a parte técnica (filhas, campos, descrição) das que já
                existem; o prazo próprio (DIAS_GUARDA) é da CMJ e nunca é
                mudado por aqui.
                Grupo de e-mail LIXEIRA_AVISO (aviso do que será apagado):
                nasce com o e-mail interno do sistema; a CMJ ajusta na tela
                Grupos de e-mail.
                Idempotente.
  Changelog:
    v1.0 (22/11/2026) - Criação (etapa 04b).
    v1.1 (25/11/2026) - Etapa 04d: CAD.Pessoa_Tipo (filha da Pessoa) e CAD.Parceiro_Tipo.
    v1.2 (25/11/2026) - Etapa 04f: FIN.Lancamento (lixeira, parcelas vão junto,
                        trava própria FIN_Lancamento_Trava_Conferir: só manual,
                        sem baixa, mês fechado de conta contábil) e FIN.Parcela
                        (desfazer; inclusão de parcela não é desfeita).
                        PROC_VALIDAR entra também pela carga.
    v1.3 (26/11/2026) - Etapa 04f2c (P27): FIN.Lancamento_Pendencia (filha
                        do lançamento) e FIN.Pendencia_Tipo (lixeira).
    v1.4 (05/12/2026) - P01b: SIS.Feriado (histórico e desfazer; sem lixeira:
                        feriado se desativa).
    v1.5 (05/12/2026) - P02a: FIN.Ocorrencia (histórico e desfazer; sem
                        lixeira: a ocorrência se encerra).
    v1.6 (06/12/2026) - P33a1: CAD.Indice, CAD.Indice_Valor e
                        FIN.Parcela_Reajuste (histórico e desfazer).
    v1.7 (21/12/2026) - P49: BANCO.Conta não desfaz SALDO_INICIAL nem
                        DT_SALDO_INICIAL pelo histórico (só pelo botão Corrigir
                        saldo inicial, que confere fechamentos e pede motivo).
    v1.8 (24/12/2026) - P53: SIS.Grupo_Email com os endereços no histórico (sem
                        desfazer: muda-se pela tela Grupos de e-mail).
    v1.9 (25/12/2026) - I2: IMOB.Empreendimento, Bloco, Unidade e Vaga (lixeira,
                        histórico e desfazer; a situação da unidade e a
                        ligação da vaga só mudam pelas telas).
    v2.0 (26/12/2026) - I4a: tabela de preços e condição de pagamento (só
                        histórico: preço não se desfaz nem se apaga, cria-se
                        outra tabela).
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DROP TABLE IF EXISTS #CargaConfig;

SELECT v.TABELA, v.DESFAZER, v.LIXEIRA, v.BLOQUEADOS, v.UNICOS, v.FILHAS, v.INCLUSAO, v.EXCLUSAO, v.DESCRICAO
INTO #CargaConfig
FROM (VALUES
        (CAST(N'CAD.Pessoa' AS NVARCHAR(256)), CAST(1 AS BIT), CAST(1 AS BIT), CAST(N'' AS NVARCHAR(1000)), CAST(N'CPF_CNPJ' AS NVARCHAR(400)),
         CAST(N'CAD.Pessoa_Contato.ID_PESSOA,CAD.Pessoa_Vinculo.ID_PESSOA,CAD.Pessoa_Dado_Bancario.ID_PESSOA,CAD.Pessoa_Tipo.ID_PESSOA' AS NVARCHAR(1000)),
         CAST('LIXEIRA' AS VARCHAR(10)), CAST('RECUSAR' AS VARCHAR(10)),
         CAST(N't.NOME + CASE WHEN t.CPF_CNPJ <> '''' THEN N'' ('' + CONVERT(NVARCHAR(20), t.CPF_CNPJ) + N'')'' ELSE N'''' END' AS NVARCHAR(1000))),
        (N'CAD.Pessoa_Contato',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(20), t.TIPO) + N'': '' + t.VALOR'),
        (N'CAD.Pessoa_Tipo',          1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Tipo '' + CAST(t.ID_PARCEIRO_TIPO AS NVARCHAR(10))'),
        (N'CAD.Parceiro_Tipo',        1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Pessoa_Vinculo',       1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Vínculo '' + CONVERT(NVARCHAR(30), t.TIPO)'),
        (N'CAD.Pessoa_Dado_Bancario', 1, 0, N'', N'', N'', 'DESATIVAR', 'RECUSAR', N'N''Conta '' + CONVERT(NVARCHAR(20), t.AGENCIA) + N'' / '' + CONVERT(NVARCHAR(30), t.CONTA)'),
        (N'CAD.Empresa',              1, 1, N'', N'CNPJ', N'', 'LIXEIRA', 'RECUSAR', N't.RAZAO_SOCIAL'),
        (N'CAD.Centro_Custo',         1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N'CONVERT(NVARCHAR(30), t.CODIGO) + N'' - '' + t.DESCRICAO'),
        (N'CAD.Plano_Grupo',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Subgrupo',       1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'CAD.Plano_Conta',          1, 1, N'', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Conta',              1, 1, N'SALDO_INICIAL,DT_SALDO_INICIAL', N'', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'BANCO.Banco',              1, 0, N'', N'', N'', 'RECUSAR', 'RECUSAR', N'CONVERT(NVARCHAR(10), t.CODIGO) + N'' - '' + t.NOME'),
        (N'SIS.Usuario',              1, 0, N'SENHA_HASH,SENHA_SALT,SENHA_ITERACOES,SENHA_ALGORITMO,DT_SENHA,TROCAR_SENHA,TENTATIVAS_ERRADAS,DT_ULTIMO_LOGIN,BLOQUEADO,DT_BLOQUEIO,INTERNO',
         N'', N'SIS.Usuario_Permissao.ID_USUARIO', 'DESATIVAR', 'RECUSAR', N'CONVERT(NVARCHAR(100), t.LOGIN) + N'' - '' + t.NOME'),
        (N'SIS.Usuario_Permissao',    1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'SIS.Perfil',               1, 0, N'NIVEL_ADMIN', N'', N'SIS.Perfil_Permissao.ID_PERFIL', 'DESATIVAR', 'RECUSAR', N't.NOME'),
        (N'SIS.Perfil_Permissao',     1, 0, N'', N'', N'', 'APAGAR', 'REINSERIR', N'N''Permissão '' + CAST(t.ID_ITEM_ACAO AS NVARCHAR(10))'),
        (N'FIN.Lancamento',           1, 1, N'TIPO,ORIGEM,ID_ORIGEM,ID_LOTE,CODIGO_ACCESS,ORIGEM_ACCESS,ID_PEDIDO_COMPRA', N'', N'FIN.Parcela.ID_LANCAMENTO,FIN.Lancamento_Pendencia.ID_LANCAMENTO', 'LIXEIRA', 'RECUSAR',
         N'CASE t.TIPO WHEN ''P'' THEN N''A pagar '' ELSE N''A receber '' END + CASE WHEN t.DOCUMENTO <> N'''' THEN N''doc. '' + t.DOCUMENTO + N'' - '' ELSE N'''' END + t.HISTORICO + N'' ('' + CONVERT(NVARCHAR(30), t.VALOR_TOTAL) + N'')'''),
        (N'FIN.Parcela',              1, 0, N'VALOR_BAIXADO,SITUACAO,ID_LANCAMENTO,CODIGO_ACCESS,ID_LOTE', N'', N'', 'RECUSAR', 'RECUSAR',
         N'N''Parcela '' + CONVERT(NVARCHAR(5), t.NUMERO) + N''/'' + CONVERT(NVARCHAR(5), t.QTD_PARCELAS) + N'' venc. '' + CONVERT(NVARCHAR(10), t.DT_VENCIMENTO, 103)')
        ,(N'FIN.Lancamento_Pendencia', 1, 0, N'ID_LANCAMENTO,ORIGEM', N'', N'', 'DESATIVAR', 'RECUSAR',
         N'N''Pendência '' + CASE t.SITUACAO WHEN ''RESOLVIDA'' THEN N''resolvida'' ELSE N''aberta'' END + N'' (tipo '' + CAST(t.ID_PENDENCIA_TIPO AS NVARCHAR(10)) + N'')'''),
        (N'FIN.Pendencia_Tipo',       1, 1, N'SISTEMA', N'CODIGO', N'', 'LIXEIRA', 'RECUSAR', N't.DESCRICAO'),
        (N'SIS.Feriado',              1, 0, N'SISTEMA,CODIGO', N'', N'', 'DESATIVAR', 'RECUSAR', N't.DESCRICAO'),
        (N'FIN.Ocorrencia',           1, 0, N'TIPO,FREQUENCIA,COMPETENCIA_INICIO,ULTIMA_COMPETENCIA,QTD_GERADAS,CODIGO_ACCESS', N'', N'', 'RECUSAR', 'RECUSAR',
         N'CASE t.TIPO WHEN ''P'' THEN N''A pagar: '' ELSE N''A receber: '' END + t.DESCRICAO'),
        (N'CAD.Indice',               1, 0, N'CODIGO,SISTEMA', N'CODIGO', N'', 'RECUSAR', 'RECUSAR', N'CONVERT(NVARCHAR(20), t.CODIGO) + N'' - '' + t.NOME'),
        (N'CAD.Indice_Valor',         1, 0, N'ID_INDICE,MES', N'', N'', 'RECUSAR', 'RECUSAR', N'N''Índice de '' + RIGHT(CONVERT(NVARCHAR(10), t.MES, 103), 7)'),
        (N'FIN.Parcela_Reajuste',     1, 0, N'ID_PARCELA,GRUPO_ACCESS', N'', N'', 'RECUSAR', 'RECUSAR', N'N''Reajuste da parcela '' + CONVERT(NVARCHAR(20), t.ID_PARCELA)'),
        (N'SIS.Grupo_Email',          0, 0, N'CODIGO', N'CODIGO', N'SIS.Grupo_Email_Destinatario.ID_GRUPO_EMAIL', 'RECUSAR', 'RECUSAR', N't.NOME'),
        (N'IMOB.Empreendimento',      1, 1, N'ID_CENTRO_CUSTO,SITUACAO', N'', N'IMOB.Bloco.ID_EMPREENDIMENTO', 'LIXEIRA', 'RECUSAR', N't.NOME'),
        (N'IMOB.Bloco',               1, 1, N'ID_EMPREENDIMENTO', N'', N'', 'LIXEIRA', 'RECUSAR', N't.NOME'),
        (N'IMOB.Unidade',             1, 1, N'ID_EMPREENDIMENTO,SITUACAO,ID_LOTE,CODIGO_ACCESS', N'', N'IMOB.Unidade_Situacao.ID_UNIDADE', 'LIXEIRA', 'RECUSAR', N'IMOB.fn_IMOB_Unidade_Nome(t.TIPO, t.NUMERO)'),
        (N'IMOB.Vaga',                1, 1, N'ID_EMPREENDIMENTO,ID_UNIDADE,ID_LOTE', N'', N'', 'LIXEIRA', 'RECUSAR', N'N''Vaga '' + CONVERT(NVARCHAR(10), t.NUMERO)'),
        (N'IMOB.Tabela_Preco',        0, 0, N'', N'', N'IMOB.Tabela_Preco_Item.ID_TABELA_PRECO,IMOB.Condicao.ID_TABELA_PRECO', 'RECUSAR', 'RECUSAR', N'N''Tabela de preços '' + RIGHT(CONVERT(NVARCHAR(10), t.MES_BASE, 103), 7)'),
        (N'IMOB.Tabela_Preco_Item',   0, 0, N'', N'', N'', 'RECUSAR', 'RECUSAR', N'N''Preço da unidade '' + CONVERT(NVARCHAR(10), t.ID_UNIDADE)'),
        (N'IMOB.Condicao',            0, 0, N'', N'', N'IMOB.Condicao_Item.ID_CONDICAO', 'RECUSAR', 'RECUSAR', N'N''Condição de pagamento'''),
        (N'IMOB.Condicao_Item',       0, 0, N'', N'', N'', 'RECUSAR', 'RECUSAR', N'IMOB.fn_IMOB_Condicao_Tipo_Nome(t.TIPO)')
     ) v (TABELA, DESFAZER, LIXEIRA, BLOQUEADOS, UNICOS, FILHAS, INCLUSAO, EXCLUSAO, DESCRICAO);

INSERT INTO SIS.Tabela_Config (TABELA, PERMITE_DESFAZER, PERMITE_LIXEIRA, CAMPOS_BLOQUEADOS, CAMPOS_UNICOS, TABELAS_FILHAS, DESFAZER_INCLUSAO, DESFAZER_EXCLUSAO, DESCRICAO_SQL, USUARIO_CRIACAO)
SELECT c.TABELA, c.DESFAZER, c.LIXEIRA, c.BLOQUEADOS, c.UNICOS, c.FILHAS, c.INCLUSAO, c.EXCLUSAO, c.DESCRICAO, N'instalacao'
FROM #CargaConfig c
WHERE OBJECT_ID(c.TABELA, N'U') IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM SIS.Tabela_Config t WHERE t.TABELA = c.TABELA);

UPDATE t
   SET t.PERMITE_DESFAZER = c.DESFAZER, t.PERMITE_LIXEIRA = c.LIXEIRA, t.CAMPOS_BLOQUEADOS = c.BLOQUEADOS, t.CAMPOS_UNICOS = c.UNICOS,
       t.TABELAS_FILHAS = c.FILHAS, t.DESFAZER_INCLUSAO = c.INCLUSAO, t.DESFAZER_EXCLUSAO = c.EXCLUSAO, t.DESCRICAO_SQL = c.DESCRICAO,
       t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN #CargaConfig c ON c.TABELA = t.TABELA
WHERE t.PERMITE_DESFAZER <> c.DESFAZER OR t.PERMITE_LIXEIRA <> c.LIXEIRA OR t.CAMPOS_BLOQUEADOS <> c.BLOQUEADOS OR t.CAMPOS_UNICOS <> c.UNICOS
   OR t.TABELAS_FILHAS <> c.FILHAS OR t.DESFAZER_INCLUSAO <> c.INCLUSAO OR t.DESFAZER_EXCLUSAO <> c.EXCLUSAO OR t.DESCRICAO_SQL <> c.DESCRICAO;

UPDATE t
   SET t.PROC_VALIDAR = v.PROC_VALIDAR, t.DT_ALTERACAO = SYSDATETIME(), t.USUARIO_ALTERACAO = N'instalacao'
FROM SIS.Tabela_Config t
INNER JOIN (VALUES (CAST(N'FIN.Lancamento' AS NVARCHAR(256)), CAST(N'FIN.FIN_Lancamento_Trava_Conferir' AS NVARCHAR(256))),
                   (N'FIN.Parcela', N'FIN.FIN_Lancamento_Trava_Conferir'),
                   (N'IMOB.Unidade', N'IMOB.IMOB_Unidade_Trava_Conferir'), (N'IMOB.Vaga', N'IMOB.IMOB_Unidade_Trava_Conferir')) v (TABELA, PROC_VALIDAR) ON v.TABELA = t.TABELA
WHERE t.PROC_VALIDAR <> v.PROC_VALIDAR;

DROP TABLE IF EXISTS #CargaConfig;
GO

INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'LIXEIRA_AVISO', N'Aviso da lixeira', N'Recebem o aviso diário do que será apagado de vez da lixeira (Sistema › Lixeira).', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'LIXEIRA_AVISO');

INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
SELECT g.ID_GRUPO_EMAIL, N'construtora.m.judice@gmail.com', N'Administração do sistema', N'instalacao'
FROM SIS.Grupo_Email g
WHERE g.CODIGO = 'LIXEIRA_AVISO'
  AND NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email_Destinatario d WHERE d.ID_GRUPO_EMAIL = g.ID_GRUPO_EMAIL);
GO

-- P25a: grupo que recebe a conferência diária dos lançamentos (só a administração; a CMJ ajusta na tela Grupos de e-mail)
INSERT INTO SIS.Grupo_Email (CODIGO, NOME, DESCRICAO, USUARIO_CRIACAO)
SELECT 'CONFERENCIA_DIARIA', N'Conferência diária', N'Recebem os casos novos da conferência diária dos lançamentos (Financeiro › Conferência diária).', N'instalacao'
WHERE NOT EXISTS (SELECT 1 FROM SIS.Grupo_Email g WHERE g.CODIGO = 'CONFERENCIA_DIARIA');

IF @@ROWCOUNT = 1   -- só quando o grupo nasce: endereço retirado depois não volta
    INSERT INTO SIS.Grupo_Email_Destinatario (ID_GRUPO_EMAIL, EMAIL, NOME, USUARIO_CRIACAO)
    SELECT g.ID_GRUPO_EMAIL, N'construtora.m.judice@gmail.com', N'Administração do sistema', N'instalacao'
    FROM SIS.Grupo_Email g
    WHERE g.CODIGO = 'CONFERENCIA_DIARIA';
GO
