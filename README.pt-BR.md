# carbus_flutter

[🇺🇸 English](README.md) · 🇧🇷 **Português**

Plugin Flutter que lê dados ao vivo da **central multimídia Desay SV** usada nos carros do grupo
Chery (Jaecoo 7, Tiggo 7/8/9, Omoda 5/E5 e parentes): velocidade, marcha, bateria, autonomia,
modo de condução, fluxo de energia e climatização, como um stream tipado em Dart. Vem com um
**carro simulado (mock)** para você construir toda a interface no emulador do Android Studio.

É uma ponte fina sobre o [jconfig-carbus](https://github.com/filpgame/jconfig-carbus), a
biblioteca Kotlin que conhece o protocolo da central (VDBus + CAR_INFO). Os ids dos itens, os
decodificadores e o mock vêm todos dessa biblioteca.

> **Sem vínculo** com Desay SV, Chery, Jaecoo ou Omoda. Os nomes só identificam o hardware.
> **A versão 0.1 é somente leitura**: nada neste plugin escreve no carro de verdade.

## Recursos

- `Carbus.telemetry()`: um `Stream<CarTelemetry>` lido por polling numa thread em segundo plano.
- `Carbus.read()`: uma leitura avulsa. `Carbus.readItem()` / `readItems()`: leituras CAR_INFO
  brutas.
- Três modos: `auto` (a central, ou o mock no emulador ou quando a central não responde),
  `mock` e `headUnit`.
- `CarbusMock`: controla o carro simulado pelo Dart (marcha, velocidade, bateria, clima…).
- App de exemplo: um painel escuro com simulador de direção.

## Requisitos

| | |
|---|---|
| Flutter | 3.32 ou mais novo |
| `minSdk` do Android | 27 (jconfig-carbus) |
| `compileSdk` do Android | 36 |
| Kotlin Gradle plugin no app | **2.3.x** (o jconfig-carbus é compilado com Kotlin 2.3) |
| Plataformas | Só Android (a central roda Android) |

## Configuração

### 1. O jconfig-carbus vem do JitPack

O lado Android depende de `com.github.filpgame.jconfig-carbus:carbus`, servido pelo
[JitPack](https://jitpack.io/#filpgame/jconfig-carbus). Não há nada para instalar: o plugin
adiciona o JitPack ao build, restrito a esse grupo.

Se o seu app usa `dependencyResolutionManagement` com `FAIL_ON_PROJECT_REPOS`, o plugin não
consegue adicioná-lo: declare você mesmo em `android/settings.gradle.kts`.

```kotlin
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven("https://jitpack.io") {
            content { includeGroup("com.github.filpgame.jconfig-carbus") }
        }
    }
}
```

#### O cliente do fabricante vai dentro do seu APK

A central não oferece a sua biblioteca cliente aos apps: não há nada no carro para linkar, então
o APK precisa levar o `vdbus-client` com ele
([README do jconfig-carbus](https://github.com/filpgame/jconfig-carbus#the-vendor-client-goes-inside-your-apk)).
O plugin cuida disso:

- ele depende do `carbus` com `implementation`, e o `carbus` traz o `vdbus-client` como
  dependência `api`, então os dois vão parar no seu APK;
- as regras R8 do `vdbus-client` (`-keep class com.desaysv.** { *; }`) vêm no AAR dele, então
  os builds de release mantêm os nomes de classe pelos quais a central desserializa os dados;
- em tempo de execução o plugin procura a classe do fabricante: `CarbusStatus.vendorClientBundled`
  fica false quando ela falta, `auto` cai no mock e `headUnit` falha com
  `VENDOR_CLIENT_MISSING`, em vez de ler zeros em silêncio;
- o script de deploy ([Instalar na central](#instalar-na-central)) se recusa a instalar um APK
  sem ele.

O que você precisa fazer: manter a dependência Maven, e não trocá-la por um AAR do `carbus`
sozinho (uma dependência de arquivo não traz o `vdbus-client`). Para conferir um APK na mão:

```bash
unzip -p build/app/outputs/flutter-apk/app-release.apk 'classes*.dex' \
  | grep -a -c 'com/desaysv/ivi/extra/project/carinfo/proxy/CarInfoProxy'   # 0 = faltando
```

O plugin usa o jconfig-carbus **0.4.0**. Para usar outra
[versão](https://github.com/filpgame/jconfig-carbus/releases), defina no
`android/gradle.properties` do seu app:

```properties
carbus.version=0.4.0
```

### 2. Adicione o plugin

```bash
flutter pub add carbus_flutter
```

Para testar o código ainda não publicado, dependa do repositório
(`git: https://github.com/brasizza/carbus_flutter`); para trabalhar no próprio plugin, use
`path: ../carbus_flutter`.

### 3. Configuração Android do app

`android/app/build.gradle.kts`:

```kotlin
defaultConfig {
    minSdk = 27
}
```

`android/settings.gradle.kts`:

```kotlin
id("org.jetbrains.kotlin.android") version "2.3.20" apply false
```

## Uso

```dart
import 'package:carbus_flutter/carbus_flutter.dart';

final status = await Carbus.initialize();       // CarbusMode.auto
if (status.fellBackToMock) {
  // A central não respondeu: os números abaixo são falsos. Avise na interface.
}

Carbus.telemetry(interval: const Duration(milliseconds: 250)).listen((t) {
  print('${t.speedKmh} km/h, marcha ${t.gear.label}, bateria ${t.batterySoc}%');
});

// Uma leitura avulsa
final t = await Carbus.read();
if (t.isParked) { /* as coisas mais elaboradas, só em P */ }

// Leitura CAR_INFO bruta (ids: docs/carinfo-items.md no jconfig-carbus)
final soc = await Carbus.readItem(CarModules.newEnergy, NewEnergyItems.batterySoc);
```

### Modos

| Modo | Comportamento |
|---|---|
| `CarbusMode.auto` (padrão) | Emulador → mock. Aparelho real → espera `connectTimeout` (3 s) pelo serviço CAR_INFO da central; cai no mock se não conectar (`status.fellBackToMock`). |
| `CarbusMode.mock` | Sempre o mock: um PHEV estacionado (P, 0 km/h, 80 %, 22 °C). |
| `CarbusMode.headUnit` | Sempre o proxy real, mesmo antes de conectar (`status.connected`). |

### Simulando no emulador

```dart
await Carbus.initialize(mode: CarbusMode.mock);
await CarbusMock.setGear(Gear.d);
await CarbusMock.setSpeed(60);
await CarbusMock.setEnergyFlowMode(13);   // frenagem regenerativa
await CarbusMock.reset();                  // volta ao carro estacionado
```

Na central de verdade, toda chamada ao mock falha com `PlatformException(NOT_MOCK)`.

### Build de release nunca mostra dados simulados

Num build de release, o `auto` **não** cai no mock num aparelho real: se a central não
responder, o status diz `connected: false` e as leituras ficam vazias, em vez de mostrar
números falsos num carro de verdade. O emulador continua recebendo o mock. Para mudar isso, use
`Carbus.initialize(allowMockFallback: true)` (ou `false` em debug, para testar o comportamento
real).

Para a configuração mais rígida, peça a central explicitamente em release:

```dart
await Carbus.initialize(mode: kReleaseMode ? CarbusMode.headUnit : CarbusMode.auto);
```

### `CarTelemetry`

| Campo | Origem | Observações |
|---|---|---|
| `speedKmh` | READONLY_INFO 0 | leitura única; ficou em 0 num Jaecoo 7 em movimento, veja abaixo |
| `speedRaw`, `speedGaugeRaw`, `displaySpeedRaw` | READONLY_INFO 0, READONLY_INFO 119, NEW_ENERGY 9 | bytes brutos, para o `speedFrom` |
| `gear` | READONLY_INFO 26 | P e D confirmados no carro; R e N deduzidos |
| `powerMode` / `isPowerOn` | READONLY_INFO 13 | só o 4 (ligado) está confirmado |
| `handbrakeApplied` | READONLY_INFO 75 | |
| `engineRunning` | READONLY_INFO 74 | 1 = motor a combustão ligado; não verificado |
| `fuelRangeKm`, `fuelPercent`, `odometerKm` | READONLY_INFO 72, 68, 71 | arrays de bytes decodificados pelo jconfig-carbus |
| `batterySoc`, `batteryHealth` | NEW_ENERGY 10, 25 | o SoC que o motorista vê (não o item 44) |
| `electricRangeKm` | NEW_ENERGY 42 | |
| `driveMode` | NEW_ENERGY 4 | Eco / Normal / Sport |
| `energyFlowMode` | NEW_ENERGY 8 | 0..20, veja `EnergyFlowIds` |
| `regenLevel` | NEW_ENERGY 37 | |
| `cabinTempC`, `passengerTempC` | HVAC 10, 13 | 15 = LO, 31 = HI (`cabinTempLabel`) |
| `outsideTempC` | HVAC 19 | ainda não medido num carro |
| `fanLevel`, `climateOn`, `recirculation` | HVAC 12, 18, 8 | |
| `coolantTempRaw` / `coolantTempC()` | READONLY_INFO 100 | líquido de arrefecimento do motor, não documentado; veja abaixo |

`null` quer dizer que a leitura falhou ou que o carro não informa o item. O quanto cada
mapeamento é confiável está no `docs/carinfo-items.md` do jconfig-carbus.

#### Motorização

Um carro sem bateria de tração também responde aos itens `NEW_ENERGY`, com valores que não
significam nada: um Omoda só a combustão lê o modo de fluxo de energia 1 ("carregador
conectado") quando estacionado e SoC 255 na partida. O plugin ainda não consegue descobrir a
motorização pela configuração da central, então o `PowertrainGuess` trata um carro que informa
autonomia elétrica como plug-in e qualquer outro como combustão; um híbrido sem tomada não dá
para diferenciar daqui. Deixe o usuário corrigir:

```dart
final guess = PowertrainGuess();
final powertrain = userChoice ?? guess.feed(t); // Powertrain.combustion / hybrid / plugIn
if (powertrain.hasTractionBattery) { /* SoC, regeneração, fluxo de energia */ }
if (powertrain.canPlugIn) { /* recarga na tomada */ }
```

`batterySoc` e `batteryHealth` fora de 0..100 ficam `null`.

#### Temperatura do líquido de arrefecimento (experimental)

`READONLY_INFO / 100` (`ID_WATER_TEMPERATURE`) não é documentado. A central repassa a maioria
dos sinais CAN sem mudança, então o `coolantTempC()` assume a codificação usual de motor,
°C + 40. Outras candidatas estão em `CoolantDecoding`. Para conferir no carro: com o motor frio
(parado há horas), o líquido fica perto da temperatura externa; depois de uns 20 minutos com o
motor a combustão ligado, fica em torno de 85–100 °C. Num híbrido rodando em modo elétrico, o
motor pode continuar frio.

#### Velocidade (experimental)

Num Jaecoo 7 em movimento, a leitura única de `READONLY_INFO / 0` ficou em 0. Como nas
autonomias, o valor provavelmente vem em vários bytes, e uma leitura única só devolve o
primeiro. Até confirmar o item e a codificação certos, leia por um `SpeedSource`:

```dart
final kmh = t.speedFrom(SpeedSource.auto); // ou carSpeed16, gauge16, gauge16Tenths...
```

O `auto` pega o primeiro valor plausível (1–260 km/h) de `READONLY_INFO 119`
(`ID_SPEED_GAUGE_DISPLAY`, não documentado) e depois de `READONLY_INFO 0`, os dois lidos em
big-endian, e por último usa o `speedKmh`. Para descobrir o certo, mostre os arrays brutos e as
candidatas decodificadas enquanto um passageiro compara com a velocidade do próprio carro.

## Assistência ao motorista (ADAS)

`CarTelemetry` traz as **configurações** das funções de assistência (`aebOn`, `fcwLevel`,
`laneDepartureWarningOn`, `laneDeparturePreventionOn`, `emergencyLaneKeepingOn`, `autoHoldOn`),
não dados ADAS ao vivo, como um carro à frente. Um carro sem o pacote ADAS lê todas as chaves
como 0, que também é o valor de "desligado"; `adasDetected` é true quando pelo menos uma função
está ligada. Deixe o usuário forçar a seção ADAS ligada ou desligada quando isso importar.

## Painel de instrumentos (cluster)

Coloque uma tela do seu app na área de navegação do painel:

```kotlin
// android/app/src/main/kotlin/.../ClusterActivity.kt
class ClusterActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName() = "clusterMain"
}
```

```xml
<!-- AndroidManifest.xml -->
<activity android:name=".ClusterActivity" android:exported="false"
    android:launchMode="singleInstance" android:taskAffinity=".cluster"
    android:theme="@style/NormalTheme" android:resizeableActivity="true"
    android:configChanges="orientation|screenSize|smallestScreenSize|screenLayout|density|uiMode"
    android:hardwareAccelerated="true" />
```

```dart
// lib/main.dart
@pragma('vm:entry-point')
void clusterMain(List<String> args) => runApp(MyClusterScreen(args));

// a partir do app normal:
final displays = await CarbusCluster.displays();
await CarbusCluster.show(activity: 'com.example.app.ClusterActivity', args: ['dark']);
await CarbusCluster.hide();
```

O `show` envia o sinal `ClusterNavigation` na central e depois abre a activity no display do
painel (o primeiro display não padrão com nome de cluster, ou um que você escolher). No
emulador, adicione um display secundário em Extended controls > Displays. Ainda não verificado
num carro: se o display recusar a janela, você recebe `LAUNCH_DENIED`.

## Instalar na central

O adbd da central fecha qualquer linha de comando do adb que contenha a palavra `install`, então
`adb install`, `pm install`, `flutter run` e o botão **Run** do Android Studio falham com
`error: closed`. A saída é manter a palavra fora da linha de comando do adb:

1. `adb push` do APK para `/data/local/tmp`;
2. push de um script de uma linha que roda `pm install` nele (a palavra vai dentro do arquivo);
3. rodar esse script com `adb shell sh`.

O script abaixo faz tudo isso. Salve no seu app como `tool/deploy_headunit.sh`, ao lado do
`pubspec.yaml`, e dê permissão de execução (`chmod +x tool/deploy_headunit.sh`). É o mesmo
arquivo que [example/tool/deploy_headunit.sh](example/tool/deploy_headunit.sh), e precisa de
bash, `unzip` e `adb` no PATH.

<details>
<summary><code>tool/deploy_headunit.sh</code></summary>

```bash
#!/usr/bin/env bash
# Builds the app and installs it on the head unit over adb.
#
# The head unit's adbd (desaysv_adber) closes any adb command line that contains
# the word "install", so `adb install`, `pm install`, `flutter run` and Android
# Studio's Run button all fail with "error: closed". This script pushes the APK
# plus a tiny script and runs that script on the device instead.
#
# Keep it in the app's tool/ folder (next to pubspec.yaml) and run it from anywhere:
#   ./tool/deploy_headunit.sh [--release] [-s SERIAL] [--package APPLICATION_ID]
set -euo pipefail

cd "$(dirname "$0")/.."

MODE=debug
ADB=(adb)
PKG=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --release) MODE=release ;;
    -s) ADB+=(-s "$2"); shift ;;
    --package) PKG="$2"; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

# The package to launch: applicationId in android/app/build.gradle(.kts), unless --package.
if [[ -z "$PKG" ]]; then
  for f in android/app/build.gradle.kts android/app/build.gradle; do
    [[ -f "$f" ]] || continue
    PKG=$(sed -n -E "s/^[[:space:]]*applicationId[[:space:]]*=?[[:space:]]*[\"']([^\"']+)[\"'].*/\1/p" "$f" | head -n 1) || true
    break
  done
fi
if [[ -z "$PKG" ]]; then
  echo "ERROR: no applicationId found in android/app/build.gradle(.kts); pass --package." >&2
  exit 2
fi

APK="build/app/outputs/flutter-apk/app-$MODE.apk"
REMOTE_DIR="/data/local/tmp"

echo "==> flutter build apk --$MODE ($PKG)"
flutter build apk "--$MODE"

# The head unit has no copy of the vendor client: it must be inside the APK, or every
# read silently returns nothing (jconfig-carbus README, "The vendor client goes inside your APK").
echo "==> checking that vdbus-client is inside the APK"
count=$(unzip -p "$APK" 'classes*.dex' | grep -a -c 'com/desaysv/ivi/extra/project/carinfo/proxy/CarInfoProxy' || true)
if [[ "${count:-0}" == 0 ]]; then
  echo "ERROR: vdbus-client is missing from $APK." >&2
  echo "       The plugin must depend on com.github.filpgame.jconfig-carbus:carbus with" >&2
  echo "       'implementation' (it brings vdbus-client): no compileOnly, no lone carbus AAR." >&2
  echo "       With carbus.mavenLocal=true, publish BOTH :vdbus-client and :carbus locally." >&2
  exit 1
fi
echo "    ok ($count match)"

echo "==> devices"
"${ADB[@]}" devices

# The file name must not contain the blocked word either.
SETUP="$(mktemp)"
printf 'pm %s -r -g %s/carbus_app.apk\n' "inst""all" "$REMOTE_DIR" > "$SETUP"

echo "==> push"
"${ADB[@]}" push "$APK" "$REMOTE_DIR/carbus_app.apk"
"${ADB[@]}" push "$SETUP" "$REMOTE_DIR/carbus_setup.sh"
rm -f "$SETUP"

echo "==> setup on the head unit"
"${ADB[@]}" shell sh "$REMOTE_DIR/carbus_setup.sh"

echo "==> launch"
"${ADB[@]}" shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null
echo "done"
```

</details>

Ligue a central com um cabo USB-A de dados, aceite a depuração USB na tela dela e confira que o
adb a enxerga:

```bash
adb devices      # a central precisa aparecer como "device", não "unauthorized"
```

Depois, na pasta do app:

```bash
./tool/deploy_headunit.sh                  # build de debug
./tool/deploy_headunit.sh --release        # build de release
./tool/deploy_headunit.sh -s SERIAL        # escolhe a central quando há vários aparelhos ligados
./tool/deploy_headunit.sh --package ID     # quando o applicationId não está escrito no build.gradle(.kts)
```

Na ordem, ele:

1. roda `flutter build apk`;
2. confere que o `vdbus-client` está dentro do APK, e para se não estiver;
3. faz push do APK e do script de instalação para `/data/local/tmp`;
4. instala com `pm install -r -g` (`-r` mantém os dados do app, `-g` concede as permissões de
   execução);
5. abre o app.

O nome do pacote vem do `applicationId` em `android/app/build.gradle.kts` (ou `build.gradle`).
Flavors não são tratados: ajuste o `APK` e passe `--package`. O `print` do Dart aparece em
`adb logcat -s flutter`.

## Segurança

- Qualquer coisa que distraia (animações, jogos, telas de configuração) só deve rodar com
  `telemetry.isParked`.
- Esta versão nunca escreve no carro. Quando as escritas chegarem, por padrão vão depender da
  marcha e da velocidade; itens de climatização, EPB (freio de estacionamento eletrônico) e
  ADAS afetam o carro de verdade.

## Como funciona

```
Dart (Carbus) ──MethodChannel / EventChannel──> CarbusFlutterPlugin (Kotlin)
                                                  ├─ CarInfoProxy  (central, jconfig-carbus)
                                                  └─ MockCarBus    (emulador, jconfig-carbus)
```

O proxy do fabricante é inicializado na thread principal; cada leitura roda numa única thread
em segundo plano e os resultados voltam na thread principal. O proxy CAR_INFO não tem
subscribe, então a telemetria é feita por polling (padrão 500 ms, mínimo 100 ms).

## Desenvolvendo com um jconfig-carbus local

Para testar uma mudança no jconfig-carbus antes de ela ser lançada, publique no `~/.m2` com
uma versão que o JitPack não tenha (JDK 21, o build da biblioteca exige):

```bash
cd jconfig-carbus
./gradlew --no-parallel -PVERSION_NAME=0.5.0-local \
  :vdbus-client:publishToMavenLocal :carbus:publishToMavenLocal
```

e aponte o app para ela no `android/gradle.properties` (o do example é
`example/android/gradle.properties`):

```properties
carbus.version=0.5.0-local
carbus.mavenLocal=true
```

O `carbus.mavenLocal` coloca o `~/.m2` na frente de todos os repositórios, só para o grupo do
jconfig-carbus. Ele vem desligado, para que uma cópia local esquecida nunca passe na frente de
uma versão do JitPack. Desligue de novo, e volte para uma versão publicada, antes de fazer
commit.

## Licença

Apache License 2.0. Veja [LICENSE](LICENSE) e [NOTICE](NOTICE), que dá o crédito ao
jconfig-carbus, de Felipe Rodrigues.
