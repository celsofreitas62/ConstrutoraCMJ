# V2 – Módulo de Vendas (desenho, 26/12/2026)

**Situação: AGUARDA A APROVAÇÃO DO CELSO. Nada foi programado.** Base: lista da V1 aprovada em 26/12/2026 (`Comparacao_V1_Vendas_Mercado.md`), `Regras_Venda_Cobranca.md`, contrato-modelo da Opera e o módulo Imóveis pronto (I2 a I6). Documento do Celso: `Documentos_SisCMJ/ATUAL/CELSO_02_Vendas_Desenho_para_Aprovar.docx`. Folha da CMJ: `Documentos_SisCMJ/Imoveis/RENATA_IMOVEIS_05_Vendas_Quero_ou_Nao_Quero.docx`. Os dois saem de `docs/documentos/montar_v2_vendas.py`.

## O problema
Hoje a venda não existe no SisCMJ. Existem parcelas soltas no contas a receber, uma por lançamento, e a unidade aparece só no texto. Não se vê num lugar só quem comprou, por quanto, o que já pagou e o que falta.

## O que há para ligar (LOCAL, dados da virada, 26/12/2026)

| Obra | Unidades vendidas cadastradas | Contratos do Access | Contratos com parcela em aberto | Parcelas em aberto |
|---|---|---|---|---|
| Maui | 17 | 35 | 1 | 1 |
| Orion | 29 | 44 | 26 | 166 |
| Opera | 24 | 27 | 23 | 443 |
| Music | 4 | 4 | 3 | 117 |
| **Total** | **74** | **110** | **53** | **727** |

- Todas as 727 parcelas em aberto têm a referência do Access (`FIN.Lancamento_Venda_Access`) e os dados de reajuste.
- São mais contratos que unidades porque o Access criava outro imóvel a cada renegociação ou antecipação, e às vezes um por comprador. No Access cada código de imóvel tem um cliente só; por isso os sócios de uma unidade estão em códigos diferentes (pergunta B6).

## O caminho da venda
Reserva (opcional) → Proposta (opcional) → **Venda** → Contrato assinado → Chaves → Quitada. Só a venda é obrigatória. Saídas do caminho: cancelada (antes de efetivar) e distratada (depois).

| Registro | Situações |
|---|---|
| Reserva | Ativa, Vencida, Cancelada, Virou venda |
| Proposta | Rascunho, Esperando aprovação, Aprovada, Recusada, Vencida, Virou venda |
| Venda | Em preparação, Efetivada, Quitada, Distratada, Cancelada |

"Contrato assinado" é uma data na venda, não uma situação: a CMJ às vezes recebe antes de assinar.

## Telas (prefixo VEN; o número é dado quando cada uma nascer)

| Tela | Para quê | Módulo |
|---|---|---|
| Vendas (lista) | Todas as vendas, com filtros por obra, situação, comprador e corretor; Saídas | V3b |
| Venda (ficha) | Abas: Resumo, Compradores, Parcelas, Documentos e contrato, Comissão, Alterações, Entrega, Anexos, Histórico. Aba de item desligado não aparece | V3b em diante |
| Nova venda | Passo a passo: unidade, compradores, preço e plano, conferência, efetivar. Abre também pelo Espelho e pela ficha da unidade | V3c |
| Ligar vendas atuais | Sugestão do sistema de um lado, parcelas do outro; confirmar uma a uma | V4b |
| Reservas | Lista por vencimento, prorrogar, cancelar, virar venda | V5b |
| Propostas | Simulador, PDF para o cliente, fila de aprovação | V6 |
| Modelos de contrato | Enviar o modelo em Word por obra, ver os campos, versões | V7b |
| Comissões | Previstas, liberadas e pagas, por corretor | V8b |
| Permutas | Saldo e extrato de cada permutante | V9 |
| Relatórios de vendas | Resumo, DIMOB e dados para a nota | V12 |

## Regras propostas (o Celso responde por número)
1. **A venda é a dona das parcelas.** Ao efetivar, cria as parcelas no Contas a receber num lote só, com prévia. Baixa, boleto, reajuste e renegociação continuam onde estão. Valor, vencimento, comprador e cancelamento só mudam pela venda. As parcelas que vieram do Access continuam corrigíveis no Financeiro, com aviso.
2. **Uma unidade, uma venda ativa.** O banco impede a segunda, mesmo com duas pessoas gravando juntas.
3. **A situação da unidade passa a ser da venda**: reservar, vender, permutar e distratar mudam o Espelho sozinhos. "Fora de venda" continua manual. Com o módulo Vendas desligado, tudo segue manual como hoje.
4. **Reserva vence sozinha**, menos quando já houve pagamento: aí o sistema só avisa, e alguém decide. O valor pago na reserva entra como primeira parcela da venda, sem lançar de novo. Isso resolve o caso da Music (cliente pagou a reserva e assina depois): fica a reserva, sem parcelas para corrigir.
5. **Preço e condição são copiados da tabela em vigor** no dia. Tabela nova não muda venda feita. O plano tem de fechar com o preço; a última parcela absorve os centavos. O mês-base vem da tabela e pode ser trocado na venda.
6. **Aprovação**: dentro do limite passa direto; fora dele, espera. Quem pediu não aprova a própria proposta, a não ser que o parâmetro permita.
7. **Vários compradores**: um titular e a parte de cada um, somando 100%. Na venda se escolhe: cobrar tudo do titular, ou parcelas separadas para cada um.
8. **Contrato por modelo em Word.** A CMJ usa a minuta dela, com campos marcados (ex.: `{{COMPRADOR}}`), e o sistema devolve o Word preenchido. Cada geração é uma versão. O assinado entra como anexo. O servidor não precisa ter Word.
9. **Distrato, cessão, troca, aditivo e antecipação** funcionam igual: prévia com antes e depois, motivo, confirmação e Desfazer enquanto nada depender da mudança (pagamento, boleto, revenda).
10. **Boleto valendo trava a mudança da parcela**: primeiro cancela o boleto, como na renegociação.
11. **Comissão é previsão até ser liberada.** Só na liberação vira conta a pagar.
12. **Cada item com liga e desliga.** Desligado: some da tela, não trava a venda e não apaga o que já foi gravado. Nascem ligados só o 1, o 6 e o 17, que não mudam o modo de trabalhar; os outros nascem desligados, e a folha da CMJ decide.
13. **Permissões**: consulta para quem tem acesso ao módulo. Efetivar, aprovar, distratar, ceder, trocar e liberar comissão nascem só com os administradores. O módulo nasce desligado na CMJ.
14. **Ligar as vendas atuais não muda nenhum valor**, vencimento ou saldo. O sistema sugere, junta renegociações na mesma venda, e nada é ligado sem confirmação. Dá para desfazer.

## Os 17 itens, com parâmetros
Numeração a partir do nº 242, na ordem em que cada módulo criar os seus. "Fábrica" = valor inicial. Prazo, limite e percentual são ponto de partida: quem define é a CMJ (perguntas da parte D do `RENATA_IMOVEIS_00`).

| Item | Liga e desliga | Fábrica | Outros parâmetros |
|---|---|---|---|
| 1 Vários compradores | `VENDA_VARIOS_COMPRADORES` | S | `VENDA_COBRANCA_PADRAO` (TITULAR ou SEPARADA) |
| 2 Reserva | `VENDA_RESERVA` | N | prazo em dias, dias do aviso, máximo de prorrogações |
| 3 Simulador | `VENDA_PROPOSTA` | N | validade da proposta em dias |
| 4 Aprovação | `VENDA_APROVACAO` | N | desconto livre em %, quem pediu pode aprovar (S/N) |
| 5 Documentos | `VENDA_DOCUMENTOS` | N | faltando: AVISO, BLOQUEIO ou NAO |
| 6 Conferência do contrato | `VENDA_CONFERE_CONTRATO` | AVISO | AVISO, BLOQUEIO ou NAO |
| 7 Comissão | `VENDA_COMISSAO` | N | teto em %, liberação (ASSINATURA, RECEBIMENTO ou MANUAL), % recebido, trava com cliente em atraso |
| 8 Distrato | `VENDA_DISTRATO` | N | retenção com e sem afetação, fruição ao mês, dias de arrependimento, prazos de devolução |
| 9 Cessão | `VENDA_CESSAO` | N | taxa em %, exige estar em dia |
| 10 Troca e aditivo | `VENDA_ADITIVO` | N | – |
| 11 Antecipação | `VENDA_ANTECIPACAO` | N | desconto em % |
| 12 Financiamento | `VENDA_FINANCIAMENTO` | N | dias do aviso antes do prazo |
| 13 Vistoria e chaves | `VENDA_ENTREGA` | N | exige estar em dia: AVISO, BLOQUEIO ou NAO |
| 14 DIMOB | `VENDA_DIMOB` | N | – |
| 15 Dados para a nota | `VENDA_DADOS_NOTA` | N | – |
| 16 Resumo | `VENDA_RESUMO` | N | – |
| 17 Dois campos no cadastro | `IMOB_AFETACAO_INSCRICAO` | S | – |

O distrato com o item 8 desligado: a venda ainda pode ser encerrada à mão, com motivo, sem o cálculo. Do mesmo jeito, sem o item 13 a entrega é só uma data.

## Divisão, uma conversa e um commit para cada
- **V3a** banco da venda, compradores, plano e parcelas, com o item 17. **V3b** lista e ficha. **V3c** nova venda, passo a passo.
- **V4a** banco e sugestão da ligação das vendas atuais. **V4b** tela de conferência.
- **V5a** banco da reserva e rotina do vencimento. **V5b** tela.
- **V6a** simulador e PDF da proposta. **V6b** aprovação.
- **V7a** documentos do comprador e conferência. **V7b** modelo em Word e versões. **V7c** assinatura digital, só se a CMJ quiser (D6).
- **V8a** banco da comissão. **V8b** tela.
- **V9a** banco da permuta (P21). **V9b** telas e extrato.
- **V10a** distrato. **V10b** cessão. **V10c** troca e aditivo. **V10d** antecipação.
- **V11a** financiamento bancário. **V11b** vistoria e chaves.
- **V12a** resumo das vendas. **V12b** DIMOB e dados para a nota. **V12c** extrato do cliente, termo de quitação e declaração para o Imposto de Renda.
- **V13** reajuste depois da obra: troca do INCC-M pelo IGP-M e, se a CMJ cobrar, juros da cláusula 20. **Achado deste desenho**: não estava na ordem da V1. O reajuste de hoje usa um índice só por parcela. Precisa estar pronto antes do habite-se da primeira obra (Orion, entrega prevista para maio/2027). Depende das respostas D1 e D2.

A V12b ou a V12c pode passar para logo depois da V4 se a Renata precisar antes.

## Caso de conferência
Contrato-modelo da Opera (apto. 5), que já testa plano irregular: reserva de 10.000,00 + 36 mensais de 10.623,25 (382.437,00) + 1 semestral de 24.767,00 + 5 semestrais de 34.767,00 (173.835,00) + chaves de 94.301,00 = **685.340,00**, igual ao preço do contrato. Data-base julho/2024. Por isso o plano aceita séries com valor próprio, não só percentuais da condição da obra.

## Por dentro (para a V3a em diante)
- Schema `VENDA`: `Venda`, `Venda_Comprador`, `Venda_Plano` (séries), `Venda_Lancamento` (liga a venda ao `FIN.Lancamento` e ao comprador), `Venda_Evento` (tudo o que mudou, com antes e depois), `Reserva`, `Proposta`, `Documento_Tipo`, `Venda_Documento`, `Contrato_Modelo`, `Contrato_Versao`, `Comissao`, `Permuta`, `Permuta_Movimento`, `Distrato`, `Financiamento`, `Vistoria`, `Vistoria_Item`.
- **Fonte única da ligação: `VENDA.Venda_Lancamento`.** `FIN.Parcela_Reajuste.ID_VENDA` existe, está vazia e nenhuma rotina usa: na V3a, retirar ou deixar declarada sem uso, para não haver duas verdades.
- Um lançamento por venda e por comprador cobrado, `ORIGEM = 'VENDA'` (já aceita), com todas as parcelas e a `Parcela_Reajuste` gravada junto (R27). Conta do plano: parâmetro nº 203.
- `FIN_Lancamento_Gravar`, `FIN_Lancamento_Cancelar` e a lixeira passam a recusar mudança em lançamento `VENDA`, dizendo qual venda abrir.
- `FIN_Renegociacao_Gravar` e `_Desfazer` precisam ligar e desligar o lançamento `ACORDO` da venda, senão a parcela renegociada some da ficha.
- Unidade ocupada: índice único filtrado em `VENDA.Venda` (situações Em preparação, Efetivada e Quitada) + `UPDLOCK` na gravação. A situação da unidade muda por procedure interna, com `ORIGEM = 'VENDA'` em `IMOB.Unidade_Situacao` (já aceita).
- Ligação das vendas atuais: `IMOB.Unidade.CODIGO_ACCESS` guarda um código só; os códigos das renegociações da mesma unidade vêm do agrupamento usado em `montar_planilhas_unidades.py`.
- Word: campos trocados por ZipArchive + XML, como a planilha da I6b, sem biblioteca nova. Cuidado: o Word quebra `{{CAMPO}}` em vários pedaços (runs); juntar antes de trocar. Campo sem valor aparece na conferência, nunca em branco no contrato.
- PDF da proposta, do distrato, do termo de chaves e dos extratos: MigraDoc, com a logomarca da obra.
- Rotinas novas (vencimento da reserva, avisos) entram em Rotinas automáticas (SIS-0005) e em Grupos de e-mail (SIS-0012).
- Dependências do módulo já cadastradas: `VENDA` exige `IMOB` e `FIN`.
- Documentos de compradores têm dados pessoais: só no `SIS.Anexo`, nunca no Git.

## Fora desta entrega
Itens 18 a 21 (depois) e 22 a 24 (só com desenho novo, se a CMJ quiser).
