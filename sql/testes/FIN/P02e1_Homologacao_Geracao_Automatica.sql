/*******************************************************************************
  Teste       : P02e1 - geração automática das ocorrências mensais (parâmetros,
                rotina diária, janela de dias antes da virada, meses à frente,
                decisão (a): gera as que passaram e avisa as recusadas, e-mail)
  Autor       : Celso de Freitas / Refatorado: Claude
  Criação     : 06/12/2026 (v1.0). Roda no SISTEMACMJ_LOCAL e no banco do MASTER
                (precisa de um centro de custo, dois parceiros e uma conta do plano ativos).
  Observação  : não muda nada (tudo desfeito com ROLLBACK). As outras ocorrências do
                banco ficam encerradas só dentro da transação.
*******************************************************************************/
SET NOCOUNT ON;
DECLARE @r TABLE (CASO NVARCHAR(90), ESPERADO NVARCHAR(200), OBTIDO NVARCHAR(200));
DECLARE @g TABLE (SUCESSO BIT, MENSAGEM NVARCHAR(400), ID INT);
DECLARE @Geral INT = (SELECT TOP 1 u.ID_USUARIO FROM SIS.Usuario u JOIN SIS.Perfil p ON p.ID_PERFIL = u.ID_PERFIL
                      WHERE p.NIVEL_ADMIN = 2 AND u.ATIVO = 1 AND u.INTERNO = 0 AND u.BLOQUEADO = 0 ORDER BY u.ID_USUARIO);
DECLARE @Centro INT = (SELECT TOP 1 ID_CENTRO_CUSTO FROM CAD.Centro_Custo WHERE ATIVO = 1 AND DT_EXCLUSAO IS NULL ORDER BY ID_CENTRO_CUSTO);
DECLARE @PessoaA INT = (SELECT TOP 1 ID_PESSOA FROM CAD.Pessoa WHERE ATIVO = 1 AND DT_EXCLUSAO IS NULL ORDER BY ID_PESSOA);
DECLARE @PessoaB INT = (SELECT TOP 1 ID_PESSOA FROM CAD.Pessoa WHERE ATIVO = 1 AND DT_EXCLUSAO IS NULL AND ID_PESSOA <> @PessoaA ORDER BY ID_PESSOA);
DECLARE @Plano  INT = (SELECT TOP 1 ID_PLANO_CONTA FROM CAD.Plano_Conta WHERE ATIVO = 1 AND DT_EXCLUSAO IS NULL ORDER BY ID_PLANO_CONTA);
DECLARE @Mes DATE = DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1);
DECLARE @Mes1 DATE = DATEADD(MONTH, 1, @Mes), @Mes2 DATE = DATEADD(MONTH, 2, @Mes), @Ini DATE = DATEADD(MONTH, -1, @Mes);
DECLARE @Dia10 DATE = DATEADD(DAY, 9, @Mes), @Janela DATE = DATEADD(DAY, -3, DATEADD(MONTH, 1, @Mes));
DECLARE @OcA INT, @OcB INT, @OcC INT, @Email BIGINT, @Lanc BIGINT, @Erro NVARCHAR(400);
DECLARE @Proc NVARCHAR(128) = N'[FIN].[FIN_Ocorrencia_Automatica_Processar]';

INSERT @r SELECT N'estrutura: procedure, rotina diária, 4 parâmetros (N|5|1|SISTEMA_AVISO), dica do e-mail', N'1|DIARIA|N|5|1|SISTEMA_AVISO|1',
       CAST((SELECT COUNT(*) FROM sys.procedures WHERE object_id = OBJECT_ID(N'FIN.FIN_Ocorrencia_Automatica_Processar')) AS NVARCHAR(5)) + N'|'
     + ISNULL((SELECT FREQUENCIA FROM SIS.Rotina WHERE CODIGO = 'OCORRENCIA_GERAR' AND PROCEDIMENTO = N'FIN.FIN_Ocorrencia_Automatica_Processar'), N'-') + N'|'
     + ISNULL((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_ATIVA'), N'-') + N'|'
     + ISNULL((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_DIAS_ANTES'), N'-') + N'|'
     + ISNULL((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_MESES_FRENTE'), N'-') + N'|'
     + ISNULL((SELECT VALOR_PADRAO FROM SIS.Parametro WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_GRUPO'), N'-') + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Email_Tipo_Dica WHERE TIPO = 'OCORRENCIA_AUTOMATICA') AS NVARCHAR(5));

BEGIN TRAN;
UPDATE SIS.Item SET HABILITADO = 1 WHERE CODIGO IN ('FIN_OCORRENCIA', 'FIN_PAGAR', 'FIN_RECEBER');
UPDATE SIS.Modulo SET HABILITADO = 1, LIBERADO_LICENCA = 1 WHERE CODIGO IN ('CAD', 'FIN');
UPDATE FIN.Ocorrencia SET SITUACAO = 'ENCERRADA', PAUSADA_ATE = NULL, MOTIVO_SITUACAO = N'fora do teste P02e1' WHERE SITUACAO <> 'ENCERRADA';
UPDATE SIS.Parametro SET VALOR = N'5' WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_DIAS_ANTES';
UPDATE SIS.Parametro SET VALOR = N'1' WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_MESES_FRENTE';
UPDATE SIS.Parametro SET VALOR = N'SISTEMA_AVISO' WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_GRUPO';
UPDATE SIS.Parametro SET VALOR = N'N' WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_ATIVA';

INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02e1 internet', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @PessoaA, @IdPlanoConta = @Plano, @Valor = 129.90, @DiaVencimento = 10, @CompetenciaInicio = @Ini;
SET @OcA = (SELECT ID FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02e1 aluguel recebido', @Tipo = 'R', @IdCentroCusto = @Centro,
     @IdPessoa = @PessoaB, @IdPlanoConta = @Plano, @Valor = 2500.00, @DiaVencimento = 15, @CompetenciaInicio = @Ini;
SET @OcB = (SELECT ID FROM @g); DELETE @g;
INSERT @g EXEC FIN.FIN_Ocorrencia_Gravar @IdUsuario = @Geral, @Descricao = N'teste P02e1 manual', @Tipo = 'P', @IdCentroCusto = @Centro,
     @IdPessoa = @PessoaA, @IdPlanoConta = @Plano, @Valor = 50.00, @DiaVencimento = 5, @CompetenciaInicio = @Ini, @GeracaoAutomatica = 0;
SET @OcC = (SELECT ID FROM @g); DELETE @g;
INSERT @r SELECT N'três ocorrências de teste gravadas (uma sem geração automática)', N'S',
       CASE WHEN @OcA IS NOT NULL AND @OcB IS NOT NULL AND @OcC IS NOT NULL THEN N'S' ELSE N'N' END;

SET @Email = ISNULL((SELECT MAX(ID_EMAIL) FROM SIS.Email_Fila), 0);
SET @Lanc  = ISNULL((SELECT MAX(ID_LANCAMENTO) FROM FIN.Lancamento), 0);

-- 1) Desligada (nasce N): não faz nada nem na janela
EXEC FIN.FIN_Ocorrencia_Automatica_Processar @bRunLocal = 1, @Hoje = @Janela;
INSERT @r SELECT N'desligada: nada gerado, nenhum e-mail', N'0|0',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA IN (@OcA, @OcB, @OcC)) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE ID_EMAIL > @Email AND TIPO = 'OCORRENCIA_AUTOMATICA') AS NVARCHAR(5));

-- 2) Ligada, dia 10 (fora da janela): só o mês atual, sem a manual; e-mail INFO
UPDATE SIS.Parametro SET VALOR = N'S' WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_ATIVA';
EXEC FIN.FIN_Ocorrencia_Automatica_Processar @bRunLocal = 1, @Hoje = @Dia10;
INSERT @r SELECT N'dia 10: gera o mês atual das 2 automáticas, não a manual nem o mês seguinte', N'2|0|0',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA IN (@OcA, @OcB) AND COMPETENCIA = @Mes AND SITUACAO = 'ATIVA') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA = @OcC) AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA IN (@OcA, @OcB) AND COMPETENCIA = @Mes1) AS NVARCHAR(5));
INSERT @r SELECT N'lote do mês marcado "(geração automática)", usuário sistema', N'S|sistema',
       CASE WHEN EXISTS (SELECT 1 FROM FIN.Ocorrencia_Geracao g JOIN SIS.Lote l ON l.ID_LOTE = g.ID_LOTE
                         WHERE g.ID_OCORRENCIA = @OcA AND l.DESCRICAO LIKE N'%(geração automática)%') THEN N'S' ELSE N'N' END + N'|'
     + ISNULL((SELECT TOP 1 g.USUARIO_CRIACAO FROM FIN.Ocorrencia_Geracao g WHERE g.ID_OCORRENCIA = @OcA), N'-');
INSERT @r SELECT N'e-mail de resumo (INFO) para o grupo SISTEMA_AVISO', N'1|S|S',
       CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE ID_EMAIL > @Email AND TIPO = 'OCORRENCIA_AUTOMATICA') AS NVARCHAR(5)) + N'|'
     + ISNULL((SELECT TOP 1 CASE WHEN ASSUNTO LIKE N'%Ocorrências mensais geradas (2)%' AND GRUPO = 'SISTEMA_AVISO' THEN N'S' ELSE ASSUNTO END
               FROM SIS.Email_Fila WHERE ID_EMAIL > @Email AND TIPO = 'OCORRENCIA_AUTOMATICA'), N'-') + N'|'
     + ISNULL((SELECT TOP 1 CASE WHEN CORPO_HTML LIKE N'%Ocorrências mensais › Lotes%' THEN N'S' ELSE N'N' END
               FROM SIS.Email_Fila WHERE ID_EMAIL > @Email AND TIPO = 'OCORRENCIA_AUTOMATICA'), N'-');
SET @Email = ISNULL((SELECT MAX(ID_EMAIL) FROM SIS.Email_Fila), 0);

-- 3) Rodar de novo no mesmo dia: nada em dobro, nenhum e-mail
EXEC FIN.FIN_Ocorrencia_Automatica_Processar @bRunLocal = 1, @Hoje = @Dia10;
INSERT @r SELECT N'de novo no mesmo dia: nada em dobro, nenhum e-mail', N'2|0',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA IN (@OcA, @OcB) AND SITUACAO = 'ATIVA') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE ID_EMAIL > @Email AND TIPO = 'OCORRENCIA_AUTOMATICA') AS NVARCHAR(5));

-- 4) Parceiro de B desativado, 3 dias antes da virada (janela de 5): gera A do mês seguinte, deixa B de fora e avisa
UPDATE CAD.Pessoa SET ATIVO = 0 WHERE ID_PESSOA = @PessoaB;
BEGIN TRY
    EXEC FIN.FIN_Ocorrencia_Automatica_Processar @bRunLocal = 1, @Hoje = @Janela;
    SET @Erro = N'';
END TRY
BEGIN CATCH
    SET @Erro = ERROR_MESSAGE();
END CATCH;
INSERT @r SELECT N'janela, decisão (a): gera A do mês seguinte, B recusada fica de fora, sem erro', N'1|0|',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA = @OcA AND COMPETENCIA = @Mes1 AND SITUACAO = 'ATIVA') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA = @OcB AND COMPETENCIA = @Mes1) AS NVARCHAR(5)) + N'|' + @Erro;
INSERT @r SELECT N'e-mail de ALERTA com a recusada e o motivo', N'1|S|S',
       CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE ID_EMAIL > @Email AND TIPO = 'OCORRENCIA_AUTOMATICA') AS NVARCHAR(5)) + N'|'
     + ISNULL((SELECT TOP 1 CASE WHEN ASSUNTO LIKE N'%precisa de atenção%' THEN N'S' ELSE ASSUNTO END
               FROM SIS.Email_Fila WHERE ID_EMAIL > @Email AND TIPO = 'OCORRENCIA_AUTOMATICA'), N'-') + N'|'
     + ISNULL((SELECT TOP 1 CASE WHEN CORPO_HTML LIKE N'%teste P02e1 aluguel recebido%' AND CORPO_HTML LIKE N'%parceiro escolhido está desativado%' THEN N'S' ELSE N'N' END
               FROM SIS.Email_Fila WHERE ID_EMAIL > @Email AND TIPO = 'OCORRENCIA_AUTOMATICA'), N'-');
SET @Email = ISNULL((SELECT MAX(ID_EMAIL) FROM SIS.Email_Fila), 0);

-- 5) MESES_FRENTE = 0 na janela: só o mês atual (já gerado) => nada, nenhum e-mail
UPDATE SIS.Parametro SET VALOR = N'0' WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_MESES_FRENTE';
EXEC FIN.FIN_Ocorrencia_Automatica_Processar @bRunLocal = 1, @Hoje = @Janela;
INSERT @r SELECT N'0 meses à frente: só o mês atual (nada novo, nenhum e-mail)', N'3|0',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia_Geracao WHERE ID_OCORRENCIA IN (@OcA, @OcB) AND SITUACAO = 'ATIVA') AS NVARCHAR(5)) + N'|'
     + CAST((SELECT COUNT(*) FROM SIS.Email_Fila WHERE ID_EMAIL > @Email AND TIPO = 'OCORRENCIA_AUTOMATICA') AS NVARCHAR(5));

-- 6) Geração manual continua tudo-ou-nada (B ainda recusada no mês seguinte)
DECLARE @Ok BIT, @Msg NVARCHAR(400), @Qtd INT;
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @CompetenciaDe = @Mes1, @CompetenciaAte = @Mes1, @IdOcorrencia = @OcB, @SomenteConferir = 0, @SemResultado = 1,
     @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT, @QtdGerados = @Qtd OUTPUT;
INSERT @r SELECT N'manual com recusa: nada gerado, mensagem tudo ou nada', N'0|0|S',
       CAST(@Ok AS NVARCHAR(1)) + N'|' + CAST(@Qtd AS NVARCHAR(5)) + N'|' + CASE WHEN @Msg LIKE N'%tudo ou nada%' THEN N'S' ELSE @Msg END;

-- 7) Geração manual com IgnorarRecusados na prévia: conta à parte as recusadas
EXEC FIN.FIN_Ocorrencia_Gerar @IdUsuario = @Geral, @CompetenciaDe = @Mes1, @CompetenciaAte = @Mes2, @IdOcorrencia = NULL,
     @SomenteConferir = 1, @SemResultado = 1, @IgnorarRecusados = 1, @Sucesso = @Ok OUTPUT, @Mensagem = @Msg OUTPUT;
INSERT @r SELECT N'prévia ignorando recusadas: diz quantas ficam de fora', N'1|S',
       CAST(@Ok AS NVARCHAR(1)) + N'|' + CASE WHEN @Msg LIKE N'%recusado(s) ficam de fora%' THEN N'S' ELSE @Msg END;
ROLLBACK;

INSERT @r SELECT N'nada ficou gravado (ROLLBACK)', N'0|N',
       CAST((SELECT COUNT(*) FROM FIN.Ocorrencia WHERE DESCRICAO LIKE N'teste P02e1%') AS NVARCHAR(5)) + N'|'
     + ISNULL((SELECT VALOR FROM SIS.Parametro WHERE CHAVE = 'FIN_OCORRENCIA_AUTO_ATIVA'), N'-');

SELECT CASO, ESPERADO, OBTIDO, CASE WHEN ESPERADO = OBTIDO THEN 'OK' ELSE 'FALHA' END AS RESULTADO FROM @r;
SELECT COUNT(*) AS TOTAL, SUM(CASE WHEN ESPERADO = OBTIDO THEN 0 ELSE 1 END) AS FALHAS FROM @r;
