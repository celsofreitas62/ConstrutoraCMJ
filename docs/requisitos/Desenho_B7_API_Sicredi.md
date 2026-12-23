# B7 – Boleto pela API do Sicredi (desenho aprovado)

23/12/2026. Situação: **APROVADO pelo Celso em 23/12/2026, 20h05** (a divisão e as sete regras). **B7a FEITO no LOCAL** (23/12/2026, 20h30).

**Decidido pelo Celso (23/12/2026, 20h07)**: a API é o canal principal; o CNAB 240 fica de reserva. A solicitação já foi enviada ao Sicredi, e a equipe técnica do banco vai passar os detalhes de testes: ajustar o que for preciso quando chegarem.

Fonte: documentação oficial em https://developers.sicredi.com.br (guias da API Cobrança e referência dos endereços), lida em 23/12/2026 por resumo automático de cada página. O manual em PDF v4.0 não foi localizado. Conferir cada campo na página original antes de programar.

## O que muda
Só o caminho até o banco. O boleto, as telas, o PDF, o e-mail e a baixa são os mesmos do CNAB 240. Cada empresa usa um canal por vez, escolhido em Convênios de cobrança (COB-0002).

| | CNAB 240 (pronto) | API (B7) |
|---|---|---|
| Registrar | gerar o arquivo e levar ao site | na hora, ao emitir |
| QR Code PIX | no retorno | na resposta do banco |
| Pagamentos | importar o retorno | consulta automática |
| Baixa pedida | na próxima remessa | na hora; confirmada por consulta |

## Divisão
| Módulo | O que entrega |
|---|---|
| **B7a** (feito) | Banco: fila de pedidos ao Sicredi, regras de envio e de repetição, parâmetros (a partir do nº 209), testes |
| **B7b** | Conexão: login, guarda das credenciais, simulador do Sicredi para testar sem o banco, botão "Testar conexão" |
| **B7c** | Registrar o boleto, com linha digitável e QR Code; resposta incerta é consultada antes de repetir |
| **B7d** | Pedir a baixa e confirmar com o banco |
| **B7e** | Consulta dos pagamentos e baixa no contas a receber, pelo mesmo caminho do retorno |
| **B7f** | Telas, avisos, ajudas e testes finais |

## Regras aprovadas
1. **Emitir já registra**: na empresa que usa a API, a confirmação da emissão manda o boleto ao Sicredi. Recusa mostra o motivo e libera a parcela.
2. **Sem resposta certa, não repete às cegas**: o boleto fica "Aguardando o banco"; o sistema consulta pelo nosso número e só manda de novo se ele não existir lá.
3. **Pagamentos baixam sozinhos**: consulta de hora em hora em horário comercial (parâmetro), repetindo os últimos dias. Baixa sozinho só o que fecha certo, na data do crédito; o resto vai para a lista de pendentes que a Renata já terá na tela Boletos.
4. **Troca de canal**: só sem boleto a caminho do banco. O boleto já emitido segue até o fim no canal em que nasceu. Se a API parar, a empresa passa para o CNAB 240, e os boletos novos saem por arquivo.
5. **Credenciais** só no servidor, protegidas pelo Windows, digitadas pelo Celso. Nunca no banco de dados, nas telas, no Git ou no log.
6. **Banco LOCAL nunca fala com o Sicredi de verdade**: só com o simulador ou o ambiente de testes deles.
7. **Falha seguida** (parâmetro) avisa por e-mail o Celso e a Renata.

Sem webhook: exigiria abrir o servidor da CMJ para a internet.

## Achados na documentação
- **Boleto com QR Code**: se forem enviadas as datas de início da multa e dos juros, o Sicredi registra **sem QR Code e sem avisar**. Vamos mandar sem as datas e conferir por consulta se o banco conta como a CMJ quer (a partir do dia seguinte ao vencimento). Se sair sem QR Code, avisar.
- **Validade do QR Code depois do vencimento** é informada no registro (dias): vira parâmetro. Importa para a segunda via; depende do prazo de baixa automática (item 8g do painel da Renata).
- A lista de pagos por dia não documenta multa, juros nem data do crédito. Por isso cada pago é consultado também pelo nosso número: a consulta traz multa, juros e a **previsão** de crédito. Confirmar no uso real se a previsão bate com o extrato.
- O pedido de baixa é aceito na hora e concluído depois: o boleto só muda para "Baixado" quando a consulta confirmar.
- O login vale cerca de 5 minutos e é renovado pelo sistema. Não precisa de certificado digital.
- Limites do banco: 20 registros e 15 consultas por segundo.
- O ambiente de testes devolve dados prontos nas consultas: não prova o pagamento. A prova final é um boleto real de valor baixo (B8).
- A busca por seu número só alcança 48 horas; a consulta principal será pelo nosso número, que é gerado pelo SisCMJ.

## O que depende de fora (não trava B7a a B7f, que usam o simulador)
1. **Cooperativa** (itens 8d e 8f do painel da Renata): contratar a Cobrança na modalidade API para Orion, Opera e Music, assinar o termo e habilitar o boleto com PIX.
2. **Celso**: conta no Portal do Desenvolvedor do Sicredi, criar a aplicação (API de Cobrança e API de Autenticação de Parceiros) e abrir o chamado que libera a chave de testes e a de produção.
3. **Usuário master do Internet Banking**, em cada uma das três contas: Cobrança › Código de Acesso › Gerar. Quem gera passa direto ao Celso, sem escrever em documento nem na conversa.
4. **Confirmar com a cooperativa**: bytes 2 e 3 do nosso número livres (item 8b; a documentação não fala de dois canais juntos), e se a consulta de pagos traz também os boletos feitos no site.
