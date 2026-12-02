/*******************************************************************************
  Script      : 04i5 - habilitar a Conciliação no banco de TESTE da CMJ
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 02/12/2026 (etapa 04i5; sugestão aprovada pelo Celso: levar a
                versão 2.9 ao teste da CMJ para a Renata testar a conciliação)
  Descrição   : Roda no SERVIDOR DA CMJ, no banco SISTEMACMJ, DEPOIS de
                atualizar para a versão 2.9 pelo atualizar.cmd. A tela
                Bancos › Conciliação nasce desligada na instalação (até existir
                a tela Sistema › Módulos e telas, P30); este script só a liga.
                As permissões já vieram com a 2.9 (quem altera Contas a pagar
                recebe as da Conciliação). Só roda no ambiente de TESTE e com o
                banco na 2.9. Pode rodar de novo (só acerta).
  Depois      : no sistema, Cadastros › Contas bancárias: em cada conta do
                Sicredi que a Renata vai testar, marcar "Concilia pelo extrato"
                e escolher o "Parceiro padrão na conciliação" (o próprio banco).
                A lista no fim mostra como estão as contas.
  Como rodar  : SSMS > Arquivo > Abrir > este arquivo > F5 (o próprio script
                entra no banco SISTEMACMJ). Conferir o resultado no fim.
*******************************************************************************/
USE [SISTEMACMJ];
GO
IF DB_NAME() <> N'SISTEMACMJ'
   OR ISNULL(SIS.fn_SIS_Parametro('AMBIENTE'), N'') <> N'TESTE'
   OR NOT EXISTS (SELECT 1 FROM SIS.Versao_Banco WHERE VERSAO = '2.9')
BEGIN
    RAISERROR(N'Este script só roda no banco SISTEMACMJ em ambiente de TESTE já atualizado para a versão 2.9. Nada foi feito.', 16, 1);
    SET NOEXEC ON;
END;
GO
SET NOCOUNT ON;
UPDATE SIS.Item SET HABILITADO = 1, DT_ALTERACAO = SYSDATETIME(), USUARIO_ALTERACAO = N'instalacao'
WHERE CODIGO = 'BANCO_CONCILIACAO' AND HABILITADO = 0;

SELECT CODIGO, NOME, HABILITADO FROM SIS.Item WHERE CODIGO = 'BANCO_CONCILIACAO';

SELECT c.ID_CONTA, c.DESCRICAO, c.AGENCIA, c.NUMERO, c.NUMERO_DV,
       CASE WHEN c.CONCILIA = 1 THEN N'sim' ELSE N'não' END AS CONCILIA,
       ISNULL(p.NOME, N'(sem parceiro padrão)') AS PARCEIRO_PADRAO
FROM BANCO.Conta c
LEFT JOIN CAD.Pessoa p ON p.ID_PESSOA = c.ID_PESSOA_PADRAO
WHERE c.ATIVO = 1 AND c.TIPO NOT IN ('CAIXA', 'PERMUTA')
ORDER BY c.DESCRICAO;
GO
SET NOEXEC OFF;
GO
