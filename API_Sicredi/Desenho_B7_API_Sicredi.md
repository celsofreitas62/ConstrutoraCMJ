# B7 – Boleto pela API do Sicredi (desenho aprovado)

23/12/2026. Situação: **APROVADO pelo Celso em 23/12/2026, 20h05** (a divisão e as sete regras). **B7a a B7g FEITOS no LOCAL** (até 24/12/2026). Falta o B8 (homologação), que depende do banco.

**Decidido pelo Celso (24/12/2026, 11h47)**: a API é o único canal da CMJ; o CNAB 240 não fica de reserva (muda a decisão de 23/12). A solicitação já foi enviada ao Sicredi, e a equipe técnica do banco vai passar os detalhes de testes: ajustar o que for preciso quando chegarem.

Fonte: documentação oficial em https://developers.sicredi.com.br (guias da API Cobrança e referência dos endereços), lida em 23/12/2026 por resumo automático de cada página. O manual em PDF v4.0 (jun/2026) foi localizado no B7b2: https://www.sicredi.com.br/media/produtos/filer_public/2026/06/26/media_produtos_filer_public_2026_06_26_manual_da_api_da_cobranca_-_40.pdf (lidos o login, no B7b2, e o cadastro e a consulta por nosso número, no B7c1; a baixa, seção 7.4, no B7d; os liquidados por dia, seção 7.19, e a consulta 7.18 de novo, no B7e). Conferir cada campo na página original antes de programar.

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
| **B7b1** (feito) | Guarda das credenciais no servidor (`instalacao\configurar_sicredi.cmd`) |
| **B7b2** (feito) | Login, renovação automática e simulador do Sicredi, com erros de propósito |
| **B7b3** (feito) | Botão "Testar conexão" em Convênios (COB-0002), ajuda e testes finais |
| **B7c1** (feito) | Montar o pedido do registro, falar com o banco (registrar e consultar) e entender a resposta; simulador do boleto |
| **B7c2** (feito) | Serviço próprio da fila: liga a captura, registra ao emitir e consulta antes de repetir; aviso de login recusado; teste do começo ao fim |
| **B7d** (feito) | Pedir a baixa e confirmar com o banco |
| **B7e** (feito) | Consulta dos pagamentos e baixa no contas a receber, pelo mesmo caminho do retorno |
| **B7f** (feito) | Telas, avisos, ajudas e testes finais |

## Regras aprovadas
1. **Emitir já registra**: na empresa que usa a API, a confirmação da emissão manda o boleto ao Sicredi. Recusa mostra o motivo e libera a parcela.
2. **Sem resposta certa, não repete às cegas**: o boleto fica "Aguardando o banco"; o sistema consulta pelo nosso número e só manda de novo se ele não existir lá.
3. **Pagamentos baixam sozinhos**: consulta de hora em hora em horário comercial (parâmetro), repetindo os últimos dias. Baixa sozinho só o que fecha certo, na data do crédito; o resto vai para a lista de pendentes que a Renata já terá na tela Boletos.
4. **Troca de canal**: só sem boleto a caminho do banco. O boleto já emitido segue até o fim no canal em que nasceu. Se a API parar, os boletos esperam na fila (mudou no B7g: antes, a empresa passaria para o CNAB 240, o que o Sicredi não aceita no mesmo beneficiário).
5. **Credenciais** só no servidor, protegidas pelo Windows, digitadas pelo Celso. Nunca no banco de dados, nas telas, no Git ou no log.
6. **Banco LOCAL nunca fala com o Sicredi de verdade**: só com o simulador ou o ambiente de testes deles.
7. **Falha seguida** (parâmetro) avisa por e-mail o Celso e a Renata.

## Decidido na análise do B7b (Celso, 23/12/2026, 20h36)
- **B7b em três partes** (B7b1 a B7b3, tabela acima).
- **A fila só é capturada a partir do B7c**: `COBR_Api_Pedido_Capturar` marca o boleto como ENVIADO; antes de existir o registro, ele ficaria "enviado" sem ter saído.
- **Serviço próprio para a API**, separado do `Agendador.cs`: demora do Sicredi não atrasa e-mails nem rotinas.
- **Login recusado (401)**: para e avisa, sem repetir sozinho. A documentação não diz se o banco bloqueia.
- **Trava do notebook**: o ensaio também se chama SISTEMACMJ; sem o arquivo de credenciais daquele computador, nada sai. No desenvolvimento, só o simulador.

## Endereços e login (documentação oficial, lida em 23/12/2026)
- Login: `https://api-parceiro.sicredi.com.br/auth/openapi/token`; testes: `https://api-parceiro.sicredi.com.br/sb/auth/openapi/token`.
- Boleto: `https://api-parceiro.sicredi.com.br/cobranca/boleto/v1/`; testes: com `/sb/` antes de `cobranca`.
- Cabeçalhos do login: `x-api-key`, `context: COBRANCA`, `Content-Type: application/x-www-form-urlencoded`. Corpo: `grant_type=password`, `username` = beneficiário (5) + cooperativa (4), `password` = código de acesso, `scope=cobranca`.
- Renovar com `grant_type=refresh_token`. Os prazos (exemplo: 300 s e 1800 s) vêm na resposta: usar os da resposta, nunca fixos.
- Nas operações: `Authorization: Bearer`, `x-api-key`, `cooperativa`, `posto`, `codigoBeneficiario` (sempre como texto, por causa do zero à esquerda).
- Ambiente de testes: usuário `123456789`, senha `teste123`, cooperativa `6789`, posto `03`, beneficiário `12345` (dados públicos do manual); a chave de testes é a nossa.
- **Respostas do login** (manual, seção 7.1): 200 certo; 400 `grant_type` faltando; 401 credencial, conta ou `x-api-key` não aceita; 404 endereço errado; 504 demora no banco. O formato do erro só aparece em figura: o programa decide pelo código, e o texto só serve para saber se a recusa foi da chave. Bloqueio por tentativas: o manual não fala.

## Como ficou o login (B7b2)
- `Infra/SicrediLogin.cs`: `TokenAsync(conta)` devolve o token que vale ou um novo; `DescartarAsync(conta, token)` depois de um 401 numa operação; `EntrarDeNovoAsync(conta)` é o "Testar conexão". A conta sai sempre de `SicrediConta.De(ambiente, cooperativa, posto, beneficiário)`, que no ambiente de testes troca pela conta do manual.
- Falhas (`SicrediErro.Falha`): NaoPermitido, SemCredencial, Recusado (para até cadastrar de novo ou alguém testar a conexão), SemResposta e Banco (essas duas podem ser repetidas). Todas querem dizer que a operação **não foi enviada**.
- `Infra/SicrediSimulador.cs`: o Sicredi de mentira, dentro do programa. Erros de propósito pelo beneficiário do convênio: 99401 código de acesso recusado, 99403 chave recusada, 99429 muitos pedidos, 99500 erro do banco, 99504 demora no banco, 99200 resposta que não se entende, 99999 nunca responde.

## Como ficou o registro e a consulta (B7c1)
- **`COBR.COBR_Api_Registro_Obter(@IdPedido, @IdRequisicao)`**: devolve o corpo do pedido em JSON (CORPO). CODIGO vazio = enviar; NAO_VALE = não fazer nada; RECUSA = gravar RECUSADO com a MENSAGEM, sem falar com o banco (vencido, encargo com mais de 2 casas, CPF/CNPJ com letras, nome sem letra aceita).
- Vai: tipo (HIBRIDO ou NORMAL), nosso número, seu número, espécie, vencimento, valor, juros em percentual ao mês, multa em percentual e o pagador, com as mesmas letras do CNAB 240 e até 40 por campo. **Não vão** as datas de início da multa e dos juros.
- **Validade do QR Code**: não vai no pedido; o PIX só vale até o vencimento (B7g2; parâmetro nº 214 aposentado).
- **`Infra/SicrediBoleto.cs`**: `RegistrarAsync(conta, corpo)` e `ConsultarAsync(conta, nossoNumero)` devolvem `SicrediResposta`, com o Resultado que a `COBR_Api_Pedido_Resultado_Gravar` aceita. O token, os cabeçalhos e a renovação no 401 ficam no `SicrediLogin.OperarAsync`.

| Resposta do banco | Registro | Consulta |
|---|---|---|
| 200 ou 201 que se entende | REGISTRADO | EM_CARTEIRA, LIQUIDADO ou BAIXADO, pela situação |
| 400 ou 422 | RECUSADO, com o motivo | NAO_ENVIADO |
| 404 "não encontrado" | INCERTO | NAO_EXISTE |
| 404 sem essa frase, 401, 403, 415, 429, problema passageiro no login, sem conexão | NAO_ENVIADO | NAO_ENVIADO |
| Login recusado ou credencial faltando (B7c2) | SEM_LOGIN | SEM_LOGIN |
| Demora, conexão que caiu no meio, 5xx, outra | INCERTO | INCERTO |

- Situação REJEITADO ou desconhecida: INCERTO, e alguém confere com o banco (o manual não explica).
- **Simulador**: guarda os boletos na memória (reiniciar o programa esquece). Beneficiários com erro no registro: 98422 recusa com motivo, 98201 sem QR Code, 98200 resposta que não se entende, 98504 registra e demora, 98999 registra e nunca responde, 98500 erro sem registrar, 98429 muitos pedidos.
- **A confirmar na homologação**: o formato do texto de erro (o manual só lista as frases); o que volta para nosso número repetido; se o QR Code sai com multa e juros sem data; no exemplo do manual, o nosso número da resposta é diferente do enviado.

## Como ficou o serviço da fila (B7c2)
- `Infra/SicrediFila.cs`: roda a cada minuto e logo depois de emitir ou cancelar na tela. Um pedido por vez: cada operação pode levar 30 segundos (e mais o login), e nenhum pode passar do nº 212 (5 minutos) e ser dado como preso.
- Três falhas seguidas encerram a volta; o resto espera o minuto seguinte. Erro ou desligamento no meio do envio: INCERTO.
- **Login recusado (SEM_LOGIN)**: não gasta as tentativas do boleto, volta em 10 minutos e manda um e-mail por empresa e dia. Credencial cadastrada de novo, ou "Testar conexão", libera.
- **Baixa**: ligada no B7d.
- Desliga junto com `Agendador:Ligado = false`; nada é enviado com o parâmetro nº 209 em N.
- Teste do começo ao fim: `sql/local/B7c2_Fila_Do_Comeco_Ao_Fim_LOCAL.sql`.

## Como ficou a baixa (B7d)
- Manual, seção 7.4: `PATCH .../boletos/{nossoNumero}/baixa`, corpo vazio (`{}`), com o `codigoBeneficiario` também no cabeçalho. Resposta 202, `statusComando` MOVIMENTO_ENVIADO.
- **Aceita não é baixada**: `SicrediBoleto.BaixarAsync` devolve ACEITO, a parcela continua presa, e a fila consulta 10 minutos depois e então de hora em hora, por até 3 dias. Só a consulta com BAIXADO libera a parcela.

| Resposta do banco à baixa | Resultado | O que a fila faz |
|---|---|---|
| 202 que se entende | ACEITO | consulta até confirmar |
| 422 "já baixado", "já liquidado", "rejeitado", "negativação ou protesto"; 400 ou 404 "não encontrado" | RECUSADO | consulta: já baixado conclui; já pago espera o B7e; se continua valendo, para e avisa com o motivo |
| 422 "aguardando confirmação" do registro | NAO_ENVIADO | tenta de novo mais tarde |
| 422 "solicitação anterior em processamento", demora, 5xx, 202 que não se entende | INCERTO | consulta e só pede de novo se o boleto ainda vale |

- **Troca de CNAB 240 para API**: a baixa do boleto antigo, registrado por arquivo, continua indo por remessa. O convênio da API só aparece na janela Remessa quando há essa baixa a enviar, e o arquivo leva só baixas (`fn_COBR_Remessa_Recusa` v1.1 e `fn_COBR_Remessa_Boletos` v1.2, motivo OUTRO_CANAL).
- **Simulador**, pelo beneficiário: 97422 recusa, 97202 aceita e nunca conclui, 97200 resposta que não se entende, 97504 e 97999 aceita sem responder certo, 97500 erro sem baixar, 97429 muitos pedidos.
- **A confirmar na homologação**: quanto o banco leva para concluir a baixa (o manual não diz) e se o boleto deixa de poder ser pago já no aceite.

## Como ficaram os pagos (B7e)
- Manual, seção 7.19: `GET .../boletos/liquidados/dia?codigoBeneficiario=&dia=DD/MM/AAAA&pagina=`, até 500 por página, `hasNext` diz se há mais. Seção 7.18: a consulta do boleto pago traz `dadosLiquidacao` e `dataPrevisaoPagamento` (a data do crédito).
- **`Infra/SicrediPagamentos.cs`**: serviço separado da fila. A cada minuto vê se algum convênio está na hora: de 60 em 60 minutos, das 07:00 às 20:00, repetindo 5 dias (parâmetros nº 215 a 218). Servidor parado por mais tempo: volta até o último dia certo (no máximo 60 dias).
- Grava pelo **mesmo caminho do arquivo de retorno**: `COBR.Retorno` com ORIGEM = API (um por empresa e dia) e `COBR.Retorno_Item`. As regras do pagamento são as mesmas (`fn_COBR_Retorno_Pagamento`), e quem baixa é a rotina do crédito que já existia. O que não fecha fica nos pendentes da janela Retorno.
- **Não entra em dobro**: a mesma lista repetida, ou o arquivo de retorno do mesmo pagamento, é reconhecida.
- Boleto **pago antes da baixa** pedida: entra pela lista e baixa no contas a receber. Se a lista não o trouxer em 4 dias, é consultado sozinho.
- Pago ainda sem data de crédito: espera 2 dias; depois vai para Conferir.
- Homologação e ambiente de testes não são consultados (os dados de lá são prontos).
- Falha: tenta de novo em 10, 20, 30... até 60 minutos; na 3ª seguida (nº 211), um e-mail por empresa e dia. Nenhum pagamento se perde.
- **Simulador**, pelo beneficiário: 96001 paga sozinho o boleto registrado (valor com centavos ,02: crédito no dia seguinte), 96500, 96200 e 96999 erros na lista.
- **A confirmar na homologação e no primeiro pagamento real**: se a previsão de crédito bate com o extrato; se a primeira página é 0 ou 1 (o sistema aceita as duas); se `dadosLiquidacao.valor` é o total pago (se não for, o pago com atraso cai em Conferir); se a lista traz os boletos feitos no site; o PIX de fim de semana, que o manual diz aparecer com a data do dia útil seguinte.

## Como ficaram as telas (B7f)
- **Boletos (COB-0001) › API do Sicredi**: pedidos que ainda não terminaram e a consulta dos pagos de cada empresa. O botão só aparece se alguma empresa usa a API.
- Situação de cada pedido: Parou (espera alguém: **Reenviar**), Sem acesso ao Sicredi, Tentando de novo, Falta confirmar, Enviando, Na fila, Desligada. Só as duas primeiras pedem ação.
- **Consultar agora**: adianta a consulta dos pagos, dentro do horário dos parâmetros nº 216 e 217.
- Aviso no alto da tela quando algo parou; a mesma situação aparece na janela do boleto.
- Teste pela tela, com o simulador: seção 58 do teste das telas, preparada pelo `sql/local/B7f_Api_Das_Telas_LOCAL.sql`.

## Como ficou o "Testar conexão" (B7b3)
- Na janela do convênio (COB-0002), um botão por ambiente que o sistema pode usar: testes e produção no sistema oficial; só o simulador no notebook.
- Faz só o login, com os dados já gravados. Não grava nada e não envia boleto. Serve também para liberar o login depois de uma recusa.
- **Testes** confere só a chave de testes da empresa, porque a conta é a do manual. **Produção** confere a chave e o código de acesso da conta, e pode ser testada antes de ligar a cobrança.

Perguntas preparadas para a equipe técnica: `API_Sicredi/Perguntas_Equipe_Tecnica_Sicredi.docx`.

Sem webhook: exigiria abrir o servidor da CMJ para a internet.

## Achados na documentação
- **Boleto com QR Code**: se forem enviadas as datas de início da multa e dos juros, o Sicredi registra **sem QR Code e sem avisar**. Vamos mandar sem as datas e conferir por consulta se o banco conta como a CMJ quer (a partir do dia seguinte ao vencimento). Se sair sem QR Code, avisar.
- **Validade do QR Code depois do vencimento** é informada no registro (dias): vira parâmetro. Importa para a segunda via; depende do prazo de baixa automática (item 8g do painel da Renata).
- A lista de pagos por dia (manual 4.0) traz multa e juros, mas não a data do crédito. Por isso cada pago novo é consultado também pelo nosso número: a consulta traz a **previsão** de crédito. Confirmar no uso real se a previsão bate com o extrato.
- O pedido de baixa é aceito na hora e concluído depois: o boleto só muda para "Baixado" quando a consulta confirmar.
- O login vale cerca de 5 minutos e é renovado pelo sistema. Não precisa de certificado digital.
- Limites do banco: 20 registros e 15 consultas por segundo.
- O ambiente de testes devolve dados prontos nas consultas: não prova o pagamento. A prova final são os primeiros boletos de cliente em produção (decisão do Celso, 24/12).
- A busca por seu número só alcança 48 horas; a consulta principal será pelo nosso número, que é gerado pelo SisCMJ.

## Resposta do Sicredi (recebida em 24/12/2026)
Texto completo: `API_Sicredi/API Cobrança resposta do Sicredi.gdoc` (Google Docs do Celso). O formulário de 18 perguntas **não será respondido** por norma interna do banco (O&M); o canal é o PJ Tech (pjtech@sicredi.com.br, 51 3358-8000), citando o número do chamado.
- **Só a Opera** foi aberta (0217, posto 55, beneficiário 77315, com boleto híbrido). Orion e Music: pedir à cooperativa.
- Os dados da Opera batem com os que já temos.
- Etapas em sequência: **validação** (testes) e depois **produção**. Portal indicado no e-mail: https://sicredi.sensedia-devportal.com/pt. A documentação pública confirma que a API de Cobrança continua no portal anterior.
- **Teste em produção com boleto real**: pagar e dar baixa nos boletos usados é por nossa conta. O Celso decidiu não fazer (24/12, 12h32).
- Código de acesso: usuário master, no internet banking, um por conta.
- Webhook: oferecido no e-mail, opcional. Continua fora (exige abrir o servidor para a internet).
- A x-api-key identifica a aplicação, não o beneficiário (documentação): uma só talvez sirva às três empresas. O programa já guarda uma chave por ambiente e um código de acesso por empresa. **Confirmar com o PJ Tech.**
- **Nada a mudar no programa** por causa desta resposta.

### Perguntas curtas para o PJ Tech (no lugar do formulário)
1. Uma única aplicação (x-api-key) atende as três empresas, com CNPJs diferentes?
2. O que precisamos apresentar para liberar a chave de produção, e qual é o prazo?
3. O mesmo beneficiário pode emitir pelo site, por CNAB 240 e pela API ao mesmo tempo? Os bytes 2 e 3 do nosso número estão livres?
4. Depois do vencimento, o QR Code Pix soma multa e juros? Por quantos dias ele pode valer?
5. A consulta de liquidados por dia traz também os boletos feitos no site?

O que ficar sem resposta se confere na homologação e no primeiro boleto real.

### Respostas do PJ Tech (Paulo Mattos, 24/12/2026; imagem `Sicredi - Paulo resposta.png`)
Os efeitos no programa são leitura do Claude; **aprovados pelo Celso em 24/12, 11h47, e programados no B7g (abaixo)**.
1. **Uma aplicação por CNPJ.** Efeito: o cofre guarda uma x-api-key por ambiente; passa a guardar **uma por empresa** e por ambiente (`CofreSicredi.cs`, `SicrediLogin.cs`, `configurar_sicredi.cmd`). Só depois da Opera isso faz diferença.
2. **Chave de produção**: seguir a cartilha do banco (`Portal_do_Desenvolvedor_Access_Token_PJ TECH_V2.pdf`, nesta pasta). Prazo não respondido.
3. **O mesmo beneficiário é por CNAB ou por API, nunca os dois.** Para ter os dois, um beneficiário para cada. Efeito: o CNAB 240 de reserva (decisão de 21/12 e 23/12) exige **um segundo beneficiário por empresa** na cooperativa. Rever também a remessa só de baixas no convênio que passou do CNAB para a API (B7d). Bytes do nosso número: não respondido. Não ficou claro o que acontece com os boletos feitos no site no mesmo beneficiário.
4. **QR Code só até o vencimento; depois, só pelo código de barras.** Efeito: tirar o QR Code do PDF e o PIX copia e cola do e-mail do boleto vencido (segunda via, B6c); o parâmetro nº 214 (`COBR_API_QRCODE_DIAS`) perde a função.
5. **O webhook só informa o que é feito pela API**; para juntar CNAB e API, um beneficiário para cada. A pergunta era sobre a consulta de liquidados: conferir na homologação se ela traz os boletos do site.

## Andamento no portal do Sicredi
- **24/12/2026, 12h16**: aplicação da Opera criada e chamado **nº 259891** aberto (Solicitar Access Token, ambiente Sandbox), em `Solicitação Token.png`. No chamado, CNPJ do associado e código do beneficiário (77315) ficaram em branco: o banco pode pedir.
- Quando a chave chegar: B8 (abaixo). A chave nunca vai para esta pasta, que está no Google Drive e no GitHub.

## B8: homologação (divisão aprovada pelo Celso, 24/12/2026, 12h32)
**Sem boleto real de prova** (decisão do Celso): basta o teste de envio e resposta com o ambiente de testes. O primeiro boleto de cliente, em produção, serve de conferência no dia a dia.
| Módulo | O que entrega |
|---|---|
| **B8a** (feito, 24/12) | Teste com o ambiente de testes do Sicredi, no notebook |
| **B8b e B8c** (feitos, 24/12) | Teste com a chave da Opera e acerto do que veio diferente |

- **Como rodar**: `Documentos_SisCMJ\ATUAL\CELSO_03_Conferir_Sicredi.cmd` (notebook do Celso). Na primeira vez, colar a chave de testes; ela fica cifrada pelo Windows em `%LOCALAPPDATA%\SisCMJ\sicredi_testes.cofre`. Depois disso o Claude repete sozinho: `testes\telas\saida\homologar_sicredi.pedido` e `executor_sql\entrada\testar_telas.pedido` (apagar o primeiro no fim).
- **O que faz** (`testes/telas/HomologacaoSicredi.cs`, com o mesmo código do sistema): login, registro, consulta, baixa e pagos do dia, que precisam dar certo; e, só para conhecer a resposta, número repetido, boleto vencido, boleto que não existe e consulta depois da baixa. Pagador inventado; não usa o banco de dados.
- **Resultado**: `API_Sicredi\Homologacao_Resultado.txt`, sem chave nem token.
- **Travas**: `SicrediLogin.SomenteTestes` só alcança o ambiente de testes e recusa a produção; o sistema do notebook continua só no simulador.
- **O que o banco respondeu (24/12, 13h10)**: login, registro (201, com linha digitável e PIX), baixa (202) e pagos do dia, tudo entendido pelo sistema. As respostas são **prontas**: a consulta devolve sempre o mesmo boleto de 2021, o vencido e o número repetido são "registrados". Por isso o formato do erro e a recusa de número repetido **não foram provados**.
- **Acertado (B8c)**: a consulta do boleto pago traz a data com fuso (`2021-09-27T03:00:00.000+0000`); o sistema agora usa o dia de Brasília (`SicrediBoleto.Data`).
- **A olhar no primeiro pago com atraso**: no exemplo do banco, `dadosLiquidacao.valor` (80) não fecha com nominal, multa e juros. Se ele não for o total pago, o pagamento cai em Conferir, nos pendentes da janela Retorno (não baixa errado), e a regra é acertada.
- **Só se confere em produção, nos primeiros boletos de cliente**: tempo da baixa, previsão de crédito contra o extrato, QR Code com multa e juros, e se a lista de pagos traz os boletos do site.
- **Antes de ligar a API em produção** continua valendo: confirmar se os boletos feitos no site convivem com a API no mesmo beneficiário (item 8e da Renata).

## O que depende de fora (não trava B7a a B7f, que usam o simulador)
1. **Cooperativa** (itens 8d e 8f do painel da Renata): contratar a Cobrança na modalidade API para Orion, Opera e Music, assinar o termo e habilitar o boleto com PIX.
2. **Celso**: conta no Portal do Desenvolvedor do Sicredi, criar a aplicação (API de Cobrança e API de Autenticação de Parceiros) e abrir o chamado que libera a chave de testes e a de produção.
3. **Usuário master do Internet Banking**, em cada uma das três contas: Cobrança › Código de Acesso › Gerar. Quem gera passa direto ao Celso, sem escrever em documento nem na conversa.
4. **Respostas da Renata (26/12/2026)**: espécie **OS**; boleto impresso e entregue pela CMJ e boleto com PIX, OK; vencido é baixado à mão pela CMJ. Os dois boletos do site (Opera 26/100285-0 e Orion 26/100261-1) usam o **byte 1**, e a linha digitável calculada pelo sistema ficou igual à do banco nos dois. A chave PIX da conta (item 8l) só é usada na remessa CNAB 240: não é mais pedida.
5. **Confirmar com a cooperativa**: byte 3 do nosso número livre (item 8b; a documentação não fala de dois canais juntos), e se a consulta de pagos traz também os boletos feitos no site.

## B7g: ajustes depois das respostas do banco (APROVADO pelo Celso, 24/12/2026, 11h47; FEITO no LOCAL no mesmo dia)
### Como ficou
- **B7g1**: cada empresa tem a sua chave de testes, a sua chave de produção e o seu código de acesso, identificados por **cooperativa e beneficiário** (como o código já era; não precisou mudar o banco de dados). `SicrediConta.Dona` diz de quem é a chave: no ambiente de testes a conta é a do manual, mas a chave é a da empresa do convênio. No `configurar_sicredi.cmd`, as três credenciais pedem a empresa. Não há o que converter: o cofre antigo nunca foi usado.
- **B7g2**: a partir do dia seguinte ao vencimento, o PIX sai vazio na `vw_COBR_Boleto_Documento` (regra única: janela, PDF e e-mail leem dela); o código do banco continua em `COBR.Boleto`. No dia do vencimento ainda sai. Vencimento em dia sem expediente: o PIX também some no dia seguinte, e o cliente paga pelo código de barras até o próximo dia útil. O registro não manda mais `validadeAposVencimento`; o nº 214 foi aposentado. Texto do nº 208 mudado; o do nº 207 continua certo.
- **B7g3**: convênio novo já abre no canal API; ajuda e dica dizem que é um canal só por beneficiário; os pedidos sobre CNAB saíram do painel da Renata, e entrou a pergunta sobre os boletos do site.
- **B7g4**: parâmetro nº 219 (`ROTINA_HISTORICO_DIAS`, 90, mínimo 7); quem apaga é a rotina LOG_LIMPEZA, sem tocar na que está rodando.

### O que foi pedido
Decisão do Celso: **o CNAB 240 não fica mais de reserva**; a API é o único canal da CMJ. O que já foi feito do CNAB continua no programa, sem uso (pode servir a outra empresa), e não se pede segundo beneficiário à cooperativa.
1. **B7g1, chave por empresa**: o cofre (`Infra/CofreSicredi.cs`) guarda hoje a x-api-key por ambiente (`CHAVE|ambiente`); passa a guardar por empresa e ambiente. Mudar junto `Infra/SicrediLogin.cs`, `Ferramentas/CredenciaisSicredi.cs` e `.Menu.cs`, a ajuda da Configuração e os testes `testes/telas/CofreTestes.cs` e `SicrediTestes.cs`. Decidir a identificação da empresa (CNPJ da aplicação, ou cooperativa e beneficiário, como o código de acesso já faz).
2. **B7g2, boleto vencido sem PIX**: depois do vencimento, tirar o QR Code do PDF e o copia e cola da janela e do e-mail, com aviso curto de pagar pelo código de barras. Regra única no banco. Rever o parâmetro nº 214 (`COBR_API_QRCODE_DIAS`), que perde a função, os textos 207 e 208 e as ajudas.
3. **B7g3, canal da CMJ**: convênios da CMJ nascem no canal API (`sql/local/B1_Convenios_CMJ.sql`); textos e ajudas que falam do CNAB como reserva.
4. **B7g4, histórico das rotinas**: apagar as execuções com mais de 90 dias, em parâmetro (nº 219), junto da rotina LOG_LIMPEZA, sem apagar a que estiver rodando; acertar a descrição da rotina e a ajuda `77_rotinas.md`.
Ainda a confirmar na homologação: se a consulta de liquidados traz os boletos do site, e se eles podem conviver com a API no mesmo beneficiário (**conferir antes de ligar a API em produção**, porque hoje a CMJ emite pelo site).
