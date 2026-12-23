# RotaLucro (protótipo)

Lê o card de oferta do iFood Entregador e mostra um semáforo de lucro estimado.
Somente leitura: não aceita pedidos, não altera GPS, não modifica o app do iFood.

## Estrutura
    rotalucro/
      core/   Kotlin puro, testável no PC
        OfferParser.kt  regex de R$, km, tempo, endereços
        Engine.kt       semáforo, anti-duplicação, frase de voz
        Reports.kt      resumo, CSV/JSON, conferência de repasse
      app/    Android
        service/  OfferAccessibilityService
        overlay/  OverlayService (semáforo + voz)
        data/     Room e preferências
        ui/       Início, Custos, Calibrar, Histórico, Repasse

## Gerar o APK
Cada envio a este branch roda o workflow "Gerar APK". Em **Actions**, abra a execução mais recente,
baixe `rotalucro-apk`, extraia o `app-debug.apk` e instale no celular Android (8+).
No computador: Android Studio, ou `gradle :core:test :app:assembleDebug`.

## O que foi verificado
- `core/`: 17 testes passando.
- `app/`: compila e gera APK no GitHub Actions. Ainda NÃO foi executado em um aparelho.
- Textos dos testes e do card simulado são inventados, não são capturas do iFood.
- Latência < 500 ms e consumo de bateria: não medidos.

## Antes de usar com ofertas reais
1. Confirme o pacote: `adb shell pm list packages | grep -i ifood` e ajuste na aba Calibrar.
2. Veja se os textos do card aparecem (Android Studio > Layout Inspector, ou `adb shell uiautomator dump`).
   Se o card não expuser texto, será preciso OCR.
3. Ajuste palavras-chave e regex na aba Calibrar.

## MVP sem permissões
As abas Custos, Calibrar (cole o texto da oferta), Histórico e Repasse não dependem de Acessibilidade.
Na calibração nada é salvo no histórico nem falado; isso fica para o próximo passo.

## Ainda não implementado
OCR, print da oferta, detecção automática de aceite/recusa (marque à mão), leitura de notificações, iOS.

## Decisões
- O anti-duplicação (600 ms) não atrasa o primeiro anúncio, para caber na meta de 500 ms.
- Vermelho: bairro bloqueado, valor abaixo do mínimo, líquido <= 0 ou R$/km abaixo do piso.
  Verde: atinge meta de R$/km e líquido mínimo. O resto é amarelo.
- Sem total no card, os trechos em km são somados e o overlay avisa.
- R$/h usa lucro líquido; sem tempo no card, usa velocidade média + 8 min de coleta.

## Alertas por bairro
Depois de "Iniciar rota" e "Finalizar rota" (aba Histórico), o entregador vota em ladeira, área de risco
ou assalto/perigo. Totais dos últimos 90 dias aparecem no semáforo e na votação.
O voto vale para o percurso (bairro da coleta > bairro da entrega) e para a rua de destino.
Durante a rota, o botão 📍 marca o ponto atual (arredondado a ~110 m); a localização é lida só no toque.
Os pontos aparecem para quem fizer o mesmo percurso. Sem votos não significa seguro.
O app não grava número nem complemento do endereço.
Vai ao servidor (Supabase do bike-waze, tabela `rl_votos`): cidade, bairros, rua sem número, alertas e um código do aparelho.
Limitação: sem login, um mal-intencionado pode inflar votos. Antes de divulgar, exigir conta.

## Versão 0.5
Tela com três botões (histórico, ligar/desligar, configurações). Na oferta aparecem só os três ícones com votos.
Aceite, recusa e fim da corrida são deduzidos da tela (`core/RideTracker.kt`) com frases ainda NÃO confirmadas
no iFood real. As abas Custos, Calibrar e Repasse e o histórico manual descritos acima saíram.

## Riscos
- Termos do iFood: não vi proibição expressa de leitura de tela nos termos de 2025 que consultei,
  mas eles permitem desativar a conta por uso indevido da plataforma.
- Google Play: exige divulgação em destaque, consentimento, declaração no Play Console e vídeo.
  A aprovação não é garantida. Também será preciso uma política de privacidade.
