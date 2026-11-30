# carbus_flutter_example

Painel de telemetria do `carbus_flutter`: velocidade, marcha, anel de bateria e cards de
autonomia, clima, energia e carro.

## Rodar no emulador

1. Publique a jconfig-carbus no Maven local (veja o README do plugin).
2. Crie um AVD (de preferência em paisagem, perto da tela da central, ex.: 1920×720).
3. `flutter run`

No emulador o plugin entra em modo **MOCK** sozinho. Os botões P/R/N/D e **Simular direção**
mexem no carro simulado (marcha D, velocidade subindo e descendo, regeneração ao frear e
bateria caindo).

## Rodar na central

O botão Run do Android Studio não funciona na central (o adbd dela bloqueia `install`).
Use o script:

```bash
./tool/deploy_headunit.sh            # debug
./tool/deploy_headunit.sh --release
```

Na central o selo vira **CENTRAL**. Se aparecer **MOCK (central não respondeu)**, o serviço
CAR_INFO não conectou em 3 s e os números são simulados.
