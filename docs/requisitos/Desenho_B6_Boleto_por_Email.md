# B6 – Boleto por e-mail e segunda via atualizada (desenho aprovado)

23/12/2026. Situação: **APROVADO pelo Celso em 23/12/2026, 17h28** (as seis regras, a divisão e os textos). **B6a FEITO no LOCAL** (23/12/2026, 18h00); **B6b FEITO no LOCAL** (23/12/2026, 18h50); **B6c FEITO no LOCAL** (23/12/2026, 19h15); **B6d FEITO no LOCAL** (23/12/2026, 19h55). B6 fechado.

**Já decidido pelo Celso (23/12/2026, 17h25)**:
- incluir a segunda via atualizada, com juros e multa do dia (pedido P14);
- os textos são escritos pelo Claude, no padrão do mercado, diretos e curtos, e ficam em **parâmetros** para mudar depois. Não depende mais da Danielle (item 8k do painel da Renata: os textos do e-mail e do boleto).

## Divisão
| Módulo | O que entrega |
|---|---|
| **B6a** (feito) | Banco: parâmetros dos textos, montagem do e-mail, cálculo da multa e dos juros do dia; item 8k sai do painel da Renata |
| **B6b** (feito) | Enviar por e-mail pela janela do boleto e pelos marcados na lista: API, tela e registro na linha do tempo |
| **B6c** (feito) | Segunda via atualizada: na janela do boleto, no PDF e no e-mail do vencido |
| **B6d** (feito) | Enviar para vários clientes de uma vez, com prévia; ajudas e testes finais |

## Regras aprovadas
1. **Só sai o que o cliente pode pagar**: boleto registrado no banco, de produção e ainda não pago.
2. **Um e-mail por cliente e empresa**: se ele tem três boletos marcados, recebe um e-mail só, com os três num PDF.
3. **Para quem vai**: contatos marcados "Recebe cobrança"; sem eles, o principal (igual ao recibo). Cliente sem e-mail fica de fora, com aviso.
4. **Nada vai sozinho**: o e-mail só sai quando alguém clica em Enviar. Lembrete automático de vencimento fica para depois, se quiserem.
5. **Segunda via do vencido é o mesmo boleto**: mesmo código de barras, mesmo nosso número e mesmo vencimento. O PDF mostra a mais o quadro "Valor para pagar em dd/mm/aaaa", com valor, multa, juros e total. Quem cobra o valor certo é o banco, na hora do pagamento. Não se emite outro boleto, para o cliente não ter dois.
6. **Conta da segunda via**: percentuais gravados no boleto; multa uma vez e juros por dia corrido de atraso (mês de 30 dias). Vencimento em dia sem expediente pago no próximo dia útil: sem multa nem juros. A data é a de hoje, e dá para escolher outra.

## Textos (parâmetros novos, nº 204 a 208)
A barra | muda de linha. Trocados sozinhos: {CLIENTE}, {EMPRESA}, {VENCIMENTO}, {VALOR} e {BOLETOS}. {BOLETOS} vira, para cada boleto: referente, valor, vencimento, linha digitável e, quando houver, o PIX copia e cola.

**204 `COBR_EMAIL_ASSUNTO`**: `Boleto {EMPRESA} - vencimento {VENCIMENTO}`

**205 `COBR_EMAIL_TEXTO`**:
`Olá, {CLIENTE}.||Segue o seu boleto, também em PDF no anexo:||{BOLETOS}||Antes de pagar, confira se o beneficiário é {EMPRESA}.|Se já pagou, desconsidere este e-mail.`

**206 `COBR_EMAIL_VENCIDO_ASSUNTO`**: `Boleto vencido em {VENCIMENTO} - {EMPRESA}`

**207 `COBR_EMAIL_VENCIDO_TEXTO`**:
`Olá, {CLIENTE}.||Ainda não identificamos este pagamento:||{BOLETOS}||O boleto em anexo continua valendo. O banco soma a multa e os juros na hora do pagamento.|Se já pagou, desconsidere este e-mail.`

**208 `COBR_BOLETO_INSTRUCAO`** (sai impresso no boleto quando o convênio da empresa não tem instrução própria):
`Pague em qualquer banco ou aplicativo.|Depois do vencimento, use este mesmo boleto: o banco calcula a multa e os juros.`

As linhas de multa e juros e o aviso contra golpe (nº 199) já saem no boleto. Os contatos da empresa (P11) já saem no fim do e-mail.

## A confirmar com a cooperativa
- Item 8g do painel: depois de quantos dias o banco baixa sozinho o boleto vencido. Passado esse prazo, a segunda via não serve, e é preciso emitir outro.
- Na homologação: se o banco aceita o boleto vencido e soma os encargos, inclusive pelo QR Code PIX. Se não aceitar, mudar os textos 207 e 208.
