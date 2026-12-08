# Guia da Renata – o que fazer e conferir na virada

<!-- Fonte única do guia (P33b3, pedido do Celso em 06/12/2026). Cada etapa que
     criar algo que a Renata precisa fazer ou conferir na virada acrescenta uma
     linha aqui e gera o .docx de novo:
       python docs/virada/gerar_guia_virada.py <raiz do projeto>
     Formato das linhas: "- [quem] texto" (quem = Renata, Celso, Renata e Celso,
     CMJ). Onde fica a tela: use "Menu › Tela". -->

Para: Renata (administradora do sistema). A "virada" é o dia em que a CMJ deixa o Access e passa a usar o SisCMJ oficialmente. Este guia junta tudo o que você precisa fazer ou conferir antes, no dia e logo depois. Marque cada item quando fizer e anote o que achar na coluna da direita. Na dúvida, fale com o Celso antes de mexer.

## Antes da virada

- [Renata] Responder e devolver o questionário do reajuste das parcelas de venda (`CashBookCMJ\Reajuste_INCC\Perguntas_Reajuste_INCC_CMJ_P33a.docx`).
- [Renata] Responder e devolver o questionário do livro caixa contábil (`CashBookCMJ\Livro_Caixa\Perguntas_Livro_Caixa_CMJ_P33b.docx`), com o nome e o e-mail do contador (ou do escritório de contabilidade) que recebe o livro.
- [Renata] Corrigir no Access a data da venda 13514 (está 30/04/2057), para a migração do dia já trazer a data certa.
- [Renata] Dar ao Celso os saldos de abertura do livro caixa de cada empresa (e de cada conta, se o contador usar por conta), na data combinada com o contador.

## No dia da virada

- [Renata] Informar o saldo de cada conta bancária e de cada caixa no dia da virada, igual ao extrato do banco (Bancos › Contas bancárias, em cada conta).
- [Renata] Cadastrar o e-mail do contador no grupo de e-mail CONTABILIDADE (Sistema › E-mails › Grupos de e-mail). É para esse grupo que o sistema manda o livro caixa contábil com a planilha anexada. Conferir: o e-mail está escrito certo e o grupo está ativo.
- [Renata] Conferir os saldos de abertura do livro caixa (Financeiro › Livro caixa contábil, aba Saldos de abertura): um por empresa (ou por conta), com a data e o valor que o contador passou.
- [Renata] Conferir os e-mails dos grupos de avisos do sistema (Sistema › E-mails › Grupos de e-mail): "Avisos do sistema" (SISTEMA_AVISO), aviso da lixeira (LIXEIRA_AVISO) e aviso de versão nova (VERSAO_AVISO). Devem estar o seu e o do Celso (ou os que a CMJ escolher).
- [Renata e Celso] Ligar a geração automática das ocorrências mensais (Sistema › Parâmetros de uso, FIN_OCORRENCIA_AUTO_ATIVA = S). Só no dia da virada: antes disso o Access ainda lança as contas do mês e ficaria em dobro.
- [Renata e Celso] Decidir a data a partir da qual as pendências automáticas dos lançamentos passam a valer (Sistema › Parâmetros de uso, FIN_PEND_A_PARTIR_DE): a data da virada (só o que for lançado no SisCMJ) ou 01/01/2022 (todo o movimento migrado).

## Na primeira semana depois da virada

- [Renata] Mostrar aos usuários o código de cada tela (em cinza ao lado do caminho, por exemplo FIN-0008) e pedir que informem esse código ao pedir uma melhoria ou avisar um problema; mostrar também a busca do topo, que abre a tela pelo código ou pelo nome. Avisar que o Enter passa para o próximo campo, como no Access (quem preferir desliga em ⚙ Minhas preferências › Digitação).

- [Renata] Enviar um livro caixa de teste ao contador (Financeiro › Livro caixa contábil, aba Entregas, botão "Registrar / enviar ao contador" › "Enviar por e-mail pelo sistema") e confirmar com ele que recebeu o e-mail e conseguiu abrir a planilha.
- [Renata] Conferir o primeiro e-mail da geração automática das ocorrências mensais (resumo do que foi lançado ou aviso das recusadas) e se as contas do mês apareceram em Contas a pagar.
- [Renata] Trabalhar a lista "Pendências de cadastro" dos parceiros (Cadastros › Parceiros): endereços sem número, e-mail para boleto e outros dados que faltam.
- [Renata] Conferir os lançamentos com a pendência "Veio da migração – conferir" (Contas a pagar / a receber, filtro Pendência).
- [Renata] Reajuste das parcelas: no primeiro reajuste feito no sistema, comparar alguns valores com a conta manual. Se os centavos não baterem, mudar as casas do fator no parâmetro `FIN_REAJUSTE_CASAS_FATOR` (hoje 8; ex.: 4) ou as casas do número-índice em Cadastros › Índices de reajuste › Configurar índice (hoje 4).
- [Renata] Livro caixa: conferir no livro de novembro o que são as transferências manuais do "Caixa contábil" (em Orion e Opera elas somam negativo) e se os saldos batem com os do Access de 31/10/2026 (Construtora 1.259.769,69; Holding 178.210,07; Orion 1.993.227,48; Opera 1.709.872,97; Music 0).
