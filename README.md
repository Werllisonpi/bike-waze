# Bike Waze — versão de testes 0.1

## Situação desta entrega (leia primeiro)

| Item | Situação |
|---|---|
| Banco, regras de segurança e "resolvido" | **Testado**: 20 verificações em PostgreSQL 16 local, com o Supabase imitado |
| Código Flutter | Escrito, **nunca compilado nem executado** |
| Testes Dart (`test/`) | Escritos, **ainda não executados** |
| APK | **Não gerado**: não havia Flutter nem Android SDK no ambiente |
| Dois celulares trocando avisos | **Não demonstrado** |

Pelo critério do pedido original, o projeto **ainda não está concluído**. Podem aparecer erros de compilação na primeira geração; envie o log para correção.

## 1. Supabase (já configurado)

O projeto `bike-waze` (São Paulo) já existe com o `supabase/schema.sql` aplicado, e a URL e a chave pública já estão em `lib/main.dart`. Não execute o SQL de novo.

Falta só desligar **Confirm email**: no painel, **Authentication > Sign In / Providers > Email**.

## 2. Gerar o APK

### Opção A: pelo GitHub, sem instalar nada no computador

1. Crie um repositório e envie o conteúdo desta pasta, incluindo a pasta oculta `.github`.
2. Em **Actions > Gerar APK**, clique em **Run workflow**.
3. Ao terminar, baixe `bike-waze-apk` e extraia o `app-release.apk`.

### Opção B: no seu computador (Linux, macOS ou Git Bash no Windows)

Com Flutter estável e Android SDK instalados (`flutter doctor` sem erros):

    bash tool/preparar_android.sh
    flutter pub get
    flutter analyze
    flutter test
    flutter build apk --release

O APK fica em `build/app/outputs/flutter-apk/app-release.apk`. A pasta `android/` é criada pelo script.

## 3. Instalar em dois celulares (Android 10+)

1. Envie o `app-release.apk` para cada celular (WhatsApp como documento, Drive ou cabo USB).
2. Toque no arquivo e permita "Instalar apps desconhecidos" para o app que o abriu.
3. Toque em **Instalar** e, ao abrir, permita a localização.

O APK de teste é assinado com chave de depuração. Se um APK novo não instalar por cima, desinstale o anterior (avisos não enviados são perdidos).

## 4. Testar a comunicação (A e B)

1. Crie uma conta em cada celular.
2. A toca no botão amarelo, escolhe uma categoria e publica.
3. B vê o ícone no mapa, toca nele e em **Ainda existe**.
4. A liga **Comunidade > Compartilhar minha localização**; B vê o ciclista no mapa.
5. A publica em modo avião, reativa a internet e confere que B recebe o aviso.

## Funções

**Reais (no código, a validar no aparelho):** mapa OpenStreetMap, GPS, cadastro e login, avisos, confirmar/resolvido, lista, perfil, compartilhamento opcional, fila de envio sem internet.

**Demonstrativas:** tudo no "Modo demonstração" (avisos e ciclista fictícios na Av. Paulista, sem servidor, apagados ao sair). O mapa de fundo ainda precisa de internet.

## Limitações e decisões

- Na primeira abertura aparece o login; depois o app abre direto no mapa.
- Localização só é enviada com o app aberto na tela, começa desligada a cada abertura e some para os outros após 2 minutos sem atualização.
- Qualquer pessoa cadastrada vê avisos e posições compartilhadas; o cadastro é aberto. Antes de divulgar, restrinja quem pode entrar.
- Aviso encerra quando o autor informa que foi resolvido, ou quando duas outras pessoas informam.
- A lista mostra os últimos 7 dias (até 200 avisos).
- Só avisos novos entram na fila sem internet; confirmações exigem conexão.
- Não há mapa offline.
- O servidor de mapas do openstreetmap.org serve para testes leves. Para muitos usuários, contrate um provedor de mapas (política: https://operations.osmfoundation.org/policies/tiles/).
- PostGIS não foi necessário nesta versão.

## Design 0.3

Tela única com mapa, cabeçalho, botões laterais, painel inferior, navegação, perfil e configurações. Ainda não há: voz, notificações push, foto de perfil, respostas em comentários e ligar/desligar pontos de interesse.

## Chat de bairro (0.5)

Nome de cada bairro com um balão de chat ao lado (limites do OpenStreetMap; os da região do Rio vêm no app, gerados por `tool/gerar_bairros.py`). Só entra quem está dentro do bairro, e o chat fecha ao sair; a conferência é feita no celular, não no servidor. Chat público, mensagens dos últimos 7 dias, 1 a cada 2 segundos; 3 denúncias escondem uma mensagem. Ainda não há moderador.

## Votos (0.4)

Toque no ícone para votar 👍 ou 👎. Três votos de falso, em maioria, removem o alerta. O autor não vota no próprio alerta. Depois de 7 dias só continuam os ativos com 3 ou mais confirmações.

## Rotas (0.2)

- Botão de rota no mapa (**Para onde?**) ou endereço aberto por outro app (links `geo:` e `google.navigation:`).
- Rota de bicicleta desenhada no mapa, refeita ao sair do caminho. **Sem** voz nem instruções curva a curva.
- Para aparecer na lista do iFood, o iFood precisa usar o seletor do Android. **Ainda não verificado no aparelho.**
- O endereço é enviado ao Nominatim e à FOSSGIS (serviços do OpenStreetMap), que só permitem uso leve (até 1 pedido por segundo): troque de provedor antes de ter muitos usuários.

## 0.6: administrador, quilômetros e rotas

- Administradores ficam na tabela `admins` (só pelo banco). Podem marcar áreas de risco ou roubo, importar do Google My Maps e apagar avisos e mensagens.
- Rotas pelo Valhalla da FOSSGIS (reserva: OSRM), com até 3 opções. Desviam de áreas marcadas e de avisos de risco, assalto e ladeira quando há caminho; o servidor limita a 10 km a soma dos contornos evitados.
- Quilômetros contam com o app aberto e ficam no celular.
