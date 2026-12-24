<!-- pagina: rotinas | titulo: Rotinas automáticas | resumo: O que o sistema faz sozinho: ligar, desligar, mudar dia e horário, executar na hora e ver o histórico e quem recebe o e-mail de cada rotina. | palavras: executar agora historico execucoes duracao erro rotina rotinas agenda agendador automatico email e-mails automaticos ligar desligar horario frequencia resumo diario boletim sexta backup lixeira atrasada SIS-0005 -->

Tela **Sistema › Configuração › Rotinas automáticas** (SIS-0005), só do administrador geral. Mostra tudo o que o sistema faz sozinho.

## O que cada coluna diz

- **Situação**: Ligada, Desligada, Rodando agora, **Atrasada** (passou mais de 10 minutos da hora sem rodar) ou Não roda (o módulo dela está fora de uso).
- **Quando roda**: a agenda e a próxima vez, pela hora do servidor.
- **Última vez**: quando rodou e se deu certo. Se deu erro, aparece o motivo.
- **Quem recebe o e-mail**: os endereços de hoje e o número do parâmetro que diz o destino. **Ninguém** quer dizer que a rotina roda, mas o e-mail não sai.

A faixa vermelha no alto junta o que precisa de atenção: atrasada, com erro ou sem ninguém para receber. O filtro **Com problema** mostra só essas.

## Ligar e desligar

- **Desligar** para a rotina na hora. A agenda fica guardada e nenhum dado é apagado.
- **Ligar** volta a rodar na mesma agenda. O que ficou para trás enquanto estava desligada não é repetido.
- Pense duas vezes antes de desligar **Conferir o backup** e **Liberar e-mails presos**: sem elas, uma falha pode passar sem ninguém saber.

## Executar agora

- O botão **Executar agora** pede ao sistema para rodar a rotina uma vez, em até 1 minuto. A tela acompanha e diz se deu certo ou o motivo do erro.
- A agenda não muda. Serve também para rotina **desligada**: ela roda só desta vez e continua desligada.
- É para valer: o que a rotina faz é feito de verdade e, se houver o que avisar, o e-mail sai para quem recebe. A pergunta antes de executar mostra os endereços.
- Enquanto o pedido espera, **Desligar** cancela o pedido. Mudar a agenda não cancela.
- Se passar de alguns minutos sem rodar, veja "Se tudo aparece atrasado", no fim desta página.

## Execuções: o histórico

**Execuções**, na coluna Última vez, mostra as vezes em que aquela rotina rodou; o botão do alto da tela, as de todas. Cada linha diz quando foi, se rodou **pela agenda** ou **pedida por** alguém, quanto demorou e o resultado, com o motivo quando deu erro. Aparecem as 200 mais recentes; marque **Só as que deram erro** para achar as falhas mais antigas. O histórico é guardado por 90 dias (parâmetro `ROTINA_HISTORICO_DIAS`, mínimo 7); a rotina **Limpeza do log e do histórico das rotinas** apaga o que passou disso.

## Mudar dia e horário

Botão **Alterar**. As frequências são: a cada X minutos, todo dia, dias da semana e uma vez por mês (dia 31 = último dia do mês). O **tempo limite** é quanto a rotina pode levar: passou disso, o sistema dá como erro e marca a próxima. O **Histórico das mudanças** mostra quem mudou, quando e de quanto para quanto.

## Mudar quem recebe

O destino é um grupo de e-mail (ou um endereço, no caso do backup) escrito no parâmetro da rotina: clique no **nome do grupo** para ver ou mudar os endereços (tela Grupos de e-mail), ou no **número** ao lado para abrir o parâmetro e trocar de grupo. A prévia dos comunicados vai para o grupo de aprovação do comunicado.

## Se tudo aparece atrasado

O serviço do sistema parou, a licença não vale ou o banco está em versão diferente da do programa: nesses casos nenhuma rotina roda. Veja a página **Diagnóstico**. O registro e a consulta dos boletos na API do Sicredi têm um serviço próprio e não aparecem nesta tela.
