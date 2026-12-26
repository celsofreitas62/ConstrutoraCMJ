# V1 – Vendas comparada com os softwares do mercado (pedido P54, 26/12/2026)

**Situação: lista APROVADA pelo Celso em 26/12/2026, 17h06, como sugerida** (1 a 17 entram, 18 a 21 depois, 22 a 24 não). Nada foi programado: falta o desenho (V2). Documento dele, arquivado: `Documentos_SisCMJ/Historico/2026-12/CELSO_02_Vendas_Lista_para_Aprovar_FEITO.docx`, gerado por `docs/documentos/montar_v1_vendas.py` (a lista numerada, a comparação ficam nesse script; a mensagem ao contador, no `montar_atual.py`, painel da Renata).

## Como foi feita
Só páginas e manuais abertos dos fabricantes, em 26/12/2026; nenhum sistema foi usado de verdade. "Não achei" não quer dizer que o sistema não tenha. Das páginas da TOTVS (TDN e produtos) só os trechos da busca foram lidos: elas recusaram a abertura.

## Regra do Celso: tudo com parâmetros, a CMJ decide depois de ver
Cada item da lista nasce com o seu parâmetro de liga e desliga, e as regras dele (prazos, limites, percentuais, quem aprova) também em parâmetro. A CMJ vê as possibilidades e escolhe o que usa.

**A propor na V2 (ideias do Claude, ainda não aprovadas)**: item desligado some da tela e não trava a venda; desligar não apaga o que já foi gravado; o valor de fábrica de cada item (ligado ou desligado); e o texto da folha da CMJ.

**Folha da CMJ (APROVADA pelo Celso em 26/12/2026, 18h03)**: folha simples para a CMJ marcar "quero" ou "não quero" depois de ver as telas, com **todos os 24 itens**, inclusive os 22 a 24. Os 22 a 24 não são programados agora; se a CMJ quiser algum, fazer o desenho e trazer ao Celso antes. A folha fica guardada em `Documentos_SisCMJ/Imoveis` até ele avisar.

## O que o mercado ensina e vale para o desenho (V2)
- **Reserva**: no CV CRM, o vencimento é definido por situação e por empreendimento; simular não prende a unidade. No portal da TOTVS, a unidade volta sozinha se o corretor não age no prazo.
- **Aprovação**: no CV CRM, proposta dentro da regra já nasce aprovada; no Mega há alçada por usuário.
- **Comissão (Sienge)**: teto da soma por contrato, vários corretores, liberação por percentual pago pelo cliente e trava se ele está em atraso; no distrato, escolha entre manter ou cancelar as parcelas em aberto.
- **Distrato (TOTVS)**: há uma etapa entre efetivar e cancelar as parcelas, para ainda poder desfazer.
- **Cessão (UAU)**: depois de aprovada, não volta. No SisCMJ, prever o desfazer enquanto não houver recebimento do novo comprador.
- **Juros depois das chaves (Senior Hypnobox)**: definidos na proposta. Ligado à pergunta D2 (cláusula 20 do contrato).

## Lei e contrato (não é parecer jurídico; a minuta é da CMJ e do advogado dela)
- Lei 13.786/2018: quadro-resumo no começo do contrato; retenção de até 50% com patrimônio de afetação e de até 25% sem ele, além da corretagem; devolução até 30 dias depois do habite-se (com afetação) ou em 180 dias do distrato (sem).
- O contrato-modelo da Opera usa 50% e declara a afetação. **Lacuna no que já está pronto**: `IMOB.Empreendimento` não guarda a afetação nem a data da averbação (item 17).

## Impostos de 2027 (CONFIRMAR COM O CONTADOR; lido em sites especializados, não no texto oficial)
- **NF-e ABI (modelo 77)**, nota da venda de imóvel: obrigatória em **01/03/2027** (Ato Conjunto RFB/CGIBS nº 7/2026). No regime regular, um evento por parcela recebida até o dia 5 do mês seguinte (Ato Conjunto nº 12/2026). Para vendas anteriores a 2027 nos regimes dos arts. 485 e 486 da LC 214/2025, nota de transição por receita mensal.
- **RET**: incorporação com afetação e opção efetivada antes de 01/01/2029 pode continuar em 4% da receita. Em 17/11/2026 a Renata informou que Orion e Music ainda não tinham RET.
- **CBS** desde 01/01/2027 no lugar de PIS e Cofins.
- **DIMOB** das vendas de 2026: até **26/02/2027**.
- O relatório de receitas recebidas (FIN-0014) já traz cliente, parcela, juros e total por empresa: é a base do item 15.

## Lacunas nas telas prontas (I2 a I6)
Patrimônio de afetação na obra e inscrição municipal na unidade (item 17). Fora isso, espelho, tabela de preços com histórico, reajuste com prévia e carga por planilha cobrem o que os fabricantes mostram.

## Fontes
- Sienge: ajuda.sienge.com.br, artigos 153000201193 (tabela de preço), 153000221320 (comissões), 153000249296 (distratados); sienge.com.br/solucoes-por-jornada-comercial; sienge.com.br/blog/ret-construcao-civil
- CV CRM: cvcrm.com.br/blog/gestao-de-unidades-imobiliarias-evite-conflitos-de-reserva; ajuda.cvcrm.com.br, artigos 157000357155, 157000357277, 157000357424
- Senior: documentacao.senior.com.br: erp-mega (contratos, proposta simples, alçada de aprovação, gerar dados DIMOB), erp-uau (gestão de contrato e venda, comissão), hypnobox (aprovação comercial, documentação); site.senior.com.br/construcao/funcionalidades-erp-uau
- TOTVS: tdn.totvs.com pageId 545245128 (visão geral) e x/v4HNLw (proposta); produtos.totvs.com (Gestão de Imóveis 12.1.2602, Portal de Imóveis)
- Lei: planalto.gov.br, Lei 13.786/2018. Impostos: radardareformatributaria.com (parceladas e transição), nfer.me/blog, oam.adv.br; DIMOB: contaja.com.br/blog/dimob
