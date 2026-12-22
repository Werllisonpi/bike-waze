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

## Como rodar
Abra a pasta no Android Studio (JDK 17+) e sincronize; ele gera o que faltar do Gradle.
O zip não inclui o Gradle Wrapper. Testes: `gradle :core:test`.

## O que foi verificado
- `core/`: compilado e 17 testes passando (Kotlin 2.0.21).
- `app/`: NÃO compilado (sem Android SDK no ambiente de criação). Espere ajustes de versão.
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

## Riscos
- Termos do iFood: não vi proibição expressa de leitura de tela nos termos de 2025 que consultei,
  mas eles permitem desativar a conta por uso indevido da plataforma.
- Google Play: exige divulgação em destaque, consentimento, declaração no Play Console e vídeo.
  A aprovação não é garantida. Também será preciso uma política de privacidade.
