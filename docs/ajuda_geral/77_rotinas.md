<!-- pagina: rotinas | titulo: Rotinas automáticas | resumo: O que o sistema faz sozinho: ligar, desligar, mudar dia e horário e ver quem recebe o e-mail de cada rotina. | palavras: rotina rotinas agenda agendador automatico email e-mails automaticos ligar desligar horario frequencia resumo diario boletim sexta backup lixeira atrasada SIS-0005 -->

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

## Mudar dia e horário

Botão **Alterar**. As frequências são: a cada X minutos, todo dia, dias da semana e uma vez por mês (dia 31 = último dia do mês). O **tempo limite** é quanto a rotina pode levar: passou disso, o sistema dá como erro e marca a próxima. O **Histórico das mudanças** mostra quem mudou, quando e de quanto para quanto.

## Mudar quem recebe

O destino é um grupo de e-mail (ou um endereço, no caso do backup) escrito no parâmetro da rotina: clique no número ao lado do grupo para abrir o parâmetro. A prévia dos comunicados vai para o grupo de aprovação do comunicado.

## Se tudo aparece atrasado

O serviço do sistema parou, a licença não vale ou o banco está em versão diferente da do programa: nesses casos nenhuma rotina roda. Veja a página **Diagnóstico**. O registro e a consulta dos boletos na API do Sicredi têm um serviço próprio e não aparecem nesta tela.
