/*******************************************************************************
  Objeto      : registro da versão do banco em [SIS].[Versao_Banco]
  Autor       : Celso de Freitas
  Refatorado  : Claude
  Criação     : 20/11/2026
  Descrição   : ÚLTIMA instrução do MASTER (depois da finalização): grava a
                versão que acabou de ser instalada. É a ÚNICA fonte da versão do
                banco: o montar_master.py lê o número daqui para o cabeçalho
                do MASTER, e a API exige o mesmo número
                (Infra/VersaoBanco.cs, VersaoExigida).
                REGRA: toda mudança que vai para o MASTER sobe este número e o
                da API juntos.
                Em banco de desenvolvimento (_LOCAL) grava com ORIGEM
                PACOTE_LOCAL. Rodar de novo grava outra linha (histórico).

  Changelog:
    v1.0 (20/11/2026) - Criação (etapa 03d): versão 1.1 do banco.
    Versões do banco: 1.1 (20/11/2026) limite de login por computador e versão;
                      1.2 (20/11/2026) primeiro acesso da instalação;
                      1.3 (20/11/2026) SIS_Registro_Existe (anexos com o login da API);
                      1.4 (20/11/2026) fn_SIS_Usuario_Id (licença gravada pela API);
                      1.5 (20/11/2026) backup do servidor (SIS.Backup, avisos de atraso).
                      1.6 (20/11/2026) restauração de backup pela tela (SIS.Backup_Restauracao).
                      1.7 (22/11/2026) ajuda exclusiva do administrador geral (SIS_Ajuda_Geral_Obter, tela SIS_AJUDA_GERAL).
                      1.8 (22/11/2026) atualização em um clique (SIS.Atualizacao, SIS_Atualizacao_Registrar).
                      1.9 (22/11/2026) telas de Usuários e Perfis (senha provisória que vence, perfis Financeiro e Consulta).
                      2.0 (22/11/2026) histórico padrão: desfazer pela auditoria e lixeira (P20, etapa 04b).
                      2.1 (23/11/2026) telas da lixeira, do histórico e da auditoria (P20, etapa 04b2).
                      2.2 (25/11/2026) versões e aviso O que há de novo (P22, etapas 04c e 04c2).
                      2.3 (25/11/2026) Parceiros: tipos, CEP/CNPJ, pendências de cobrança e anexos (P10, P12; etapas 04d e 04d2).
                      2.4 (25/11/2026) empresas, contas bancárias, bancos, centros de custo, plano de contas em árvore e escolha com busca (P11; etapa 04e).
                      2.5 (26/11/2026) contas a pagar e a receber, pendências dos lançamentos (P17, P27), movimentação do Parceiro e parâmetros de uso (etapas 04f a 04f2e).
                      2.6 (27/11/2026) baixa e estorno, transferências, extrato e saldos, fechamento de caixa; baixa estornada não trava o lançamento (etapas 04g a 04g5).
                      2.7 (27/11/2026) agenda financeira na tela inicial (lista e calendário), Minhas preferências, tamanho das letras e tema claro/escuro (P03, P04, P06; etapas 04h a 04h4).
                      2.8 (28/11/2026) instalação de teste na CMJ: ambiente de teste (faixa, e-mails desviados com dicas de configuração) e referência da venda do Access nos lançamentos migrados (P28; etapas P28b a P28d).
                      2.9 (02/12/2026) conciliação pelo OFX: importar o extrato, conciliação automática com sugestões, confirmar/desfazer/ignorar, lançar pela linha e regras de classificação aprendidas (etapas 04i a 04i5).
                      3.0 (05/12/2026) tela Sistema › Módulos e telas: ligar e desligar com motivo e histórico, dependências entre módulos, tela só para usuários de teste e aviso de telas novas (P30).
                      3.1 (08/12/2026) feriados, ocorrências mensais, índices e reajuste, livro caixa contábil, código das telas, Enter, backup por mês (P02f).
                      3.2 (12/12/2026) ajustes do teste da Renata: integração na ficha, vencimento em dia útil, livro caixa igual ao Access desde 31/10, suprimento e reajuste (P02g).
                      3.3 (13/12/2026) custo por empresa/obra e menu Saídas (imprimir, PDF, Excel, e-mail) em todas as listas (P39, P42).
                      3.4 (15/12/2026) versão da virada: custo por plano com receitas, notas fiscais recebidas, valor atualizado, só contábil fora das listas, colunas do livro, reajuste com crédito abatido, telas de senha (P44).
                      3.5 (19/12/2026) versão da virada: melhorias da Renata (conciliação: baixar pela linha, transferência, juntar linhas, baixa automática; receitas recebidas; aplicações financeiras; livro), resumo diário e rotinas automáticas.
                      3.6 (24/12/2026) boleto Sicredi pela API, recibo, fechamento contábil, conferência diária, crédito do cliente, renegociação com juros, dados de reajuste, arquivo morto, saldo inicial corrigível, cheque em trânsito, número dos parâmetros, rotinas automáticas, grupos de e-mail e pente fino.
*******************************************************************************/
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DECLARE @Versao VARCHAR(20) = '3.6';
INSERT INTO SIS.Versao_Banco (VERSAO, ORIGEM)
VALUES (@Versao, CASE WHEN DB_NAME() LIKE N'%[_]LOCAL' THEN 'PACOTE_LOCAL' ELSE 'MASTER' END);
PRINT N'Versão do banco registrada: ' + @Versao;
GO
