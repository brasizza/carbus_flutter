#!/usr/bin/env bash
# Cria emuladores (AVDs) com a tela das centrais Desay SV.
#
# Uso (de dentro de example/):
#   ./tool/create_avds.sh              # cria os dois presets (medidas ESTIMADAS)
#   ./tool/create_avds.sh --from-car   # mede a central conectada via adb e cria um AVD igual
#   ./tool/create_avds.sh --api 34     # outra versão do Android (padrão: 34)
#   ./tool/create_avds.sh --list       # mostra os AVDs existentes
#   ./tool/create_avds.sh --verbose    # mostra cada comando executado (set -x)
#
# Os presets são aproximações: a resolução real das centrais não é publicada.
# Para a tela exata, conecte a central (adb devices) e use --from-car.
set -Eeuo pipefail

START=$(date +%s)
STEP=0

# ---------- log ----------
if [[ -t 1 ]]; then
  C_BLUE=$'\e[34m'; C_GREEN=$'\e[32m'; C_YELLOW=$'\e[33m'; C_RED=$'\e[31m'; C_DIM=$'\e[2m'; C_OFF=$'\e[0m'
else
  C_BLUE=; C_GREEN=; C_YELLOW=; C_RED=; C_DIM=; C_OFF=
fi
ts()    { date +%H:%M:%S; }
step()  { STEP=$((STEP + 1)); echo; echo "${C_BLUE}[$(ts)] ($STEP) $*${C_OFF}"; }
info()  { echo "${C_DIM}[$(ts)]     $*${C_OFF}"; }
ok()    { echo "${C_GREEN}[$(ts)]     ✔ $*${C_OFF}"; }
warn()  { echo "${C_YELLOW}[$(ts)]     ⚠ $*${C_OFF}"; }
fail()  { echo "${C_RED}[$(ts)]     ✘ $*${C_OFF}" >&2; exit 1; }
trap 'echo "${C_RED}[$(ts)] erro na linha $LINENO: $BASH_COMMAND${C_OFF}" >&2' ERR

# Roda um comando mostrando a saída e quanto tempo levou.
run() {
  local t0=$(date +%s)
  info "\$ $*"
  "$@"
  info "levou $(( $(date +%s) - t0 ))s"
}

# ---------- argumentos ----------
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
TOOLS="$SDK/cmdline-tools/latest/bin"
SDKMANAGER="$TOOLS/sdkmanager"
AVDMANAGER="$TOOLS/avdmanager"
ADB="$SDK/platform-tools/adb"
EMULATOR="$SDK/emulator/emulator"
AVD_HOME="${ANDROID_AVD_HOME:-$HOME/.android/avd}"

API=34
TAG=google_apis
FROM_CAR=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --from-car) FROM_CAR=1 ;;
    --api) API="$2"; shift ;;
    --list) "$EMULATOR" -list-avds; exit 0 ;;
    --verbose) set -x ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "argumento desconhecido: $1" >&2; exit 2 ;;
  esac
  shift
done

case "$(uname -m)" in
  arm64|aarch64) ABI=arm64-v8a ;;
  *) ABI=x86_64 ;;
esac

# ---------- ambiente ----------
step "Verificando o ambiente"
info "SDK:        $SDK"
info "AVDs em:    $AVD_HOME"
info "arquitetura: $(uname -m) → imagem $ABI"

[[ -d "$SDK" ]] || fail "SDK não encontrado em $SDK (exporte ANDROID_HOME)"
if [[ ! -x "$SDKMANAGER" ]]; then
  fail "sdkmanager não encontrado em $TOOLS.
       No Android Studio: Settings > Languages & Frameworks > Android SDK > SDK Tools >
       marque \"Android SDK Command-line Tools (latest)\" e aplique. Depois rode de novo."
fi
ok "sdkmanager: $SDKMANAGER"

# cmdline-tools precisam de Java 17+: usa o do Android Studio se não houver outro.
# (No macOS /usr/bin/java sempre existe, mesmo sem JDK; quem diz se há Java é o java_home.)
has_java() {
  if [[ "$(uname)" == Darwin ]]; then /usr/libexec/java_home >/dev/null 2>&1; else command -v java >/dev/null 2>&1; fi
}
if [[ -z "${JAVA_HOME:-}" ]] && ! has_java; then
  JBR="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
  if [[ -d "$JBR" ]]; then
    export JAVA_HOME="$JBR"
    info "sem Java no sistema; usando o do Android Studio"
  else
    fail "Java não encontrado. Instale um JDK 17+ ou exporte JAVA_HOME."
  fi
fi
if [[ -n "${JAVA_HOME:-}" ]]; then
  JAVA_BIN="$JAVA_HOME/bin/java"
else
  JAVA_BIN=java
fi
ok "Java: $("$JAVA_BIN" -version 2>&1 | head -1)"

# ---------- funções ----------
# set_kv arquivo chave valor: troca ou acrescenta "chave=valor" (funciona no awk do macOS)
set_kv() {
  local file=$1 key=$2 value=$3
  if grep -q "^${key}=" "$file"; then
    awk -v k="$key" -v v="$value" 'index($0, k"=") == 1 { print k"="v; next } { print }' \
      "$file" > "$file.tmp" && mv "$file.tmp" "$file"
  else
    echo "${key}=${value}" >> "$file"
  fi
  info "$key=$value"
}

LICENSES_DONE=0
accept_licenses() {
  (( LICENSES_DONE )) && return 0
  step "Aceitando licenças do SDK"
  # `yes` encerra com SIGPIPE quando o sdkmanager termina: não é erro.
  yes 2>/dev/null | "$SDKMANAGER" --licenses > /tmp/carbus_sdk_licenses.log 2>&1 || true
  ok "licenças ok (log: /tmp/carbus_sdk_licenses.log)"
  LICENSES_DONE=1
}

# install_pkg "pacote" "diretório que existe quando já está instalado" "descrição"
install_pkg() {
  local pkg=$1 dir=$2 what=$3
  if [[ -d "$dir" ]]; then
    ok "$what já instalado ($dir)"
    return 0
  fi
  accept_licenses
  step "Baixando $what"
  info "pacote: $pkg"
  [[ "$pkg" == system-images* ]] && info "é uma imagem grande (~1,5 GB): o progresso aparece abaixo"
  run "$SDKMANAGER" --install "$pkg"
  [[ -d "$dir" ]] || fail "instalação terminou mas $dir não existe"
  ok "$what instalado"
}

ensure_base_tools() {
  step "Conferindo emulator e platform-tools"
  install_pkg "emulator" "$SDK/emulator" "Android Emulator"
  install_pkg "platform-tools" "$SDK/platform-tools" "platform-tools (adb)"
}

image_name() { echo "system-images;android-$1;$TAG;$ABI"; }
image_dir()  { echo "$SDK/system-images/android-$1/$TAG/$ABI"; }

# create_avd nome largura altura densidade "nome de exibição" api
create_avd() {
  local name=$1 width=$2 height=$3 density=$4 display=$5 api=$6
  local image
  image=$(image_name "$api")

  step "AVD $name — $display"
  info "${width}x${height} @ ${density} dpi, API $api"
  install_pkg "$image" "$(image_dir "$api")" "imagem Android $api ($TAG, $ABI)"

  step "Criando o AVD $name"
  [[ -d "$AVD_HOME/$name.avd" ]] && warn "já existe; será recriado (--force)"
  echo "no" | run "$AVDMANAGER" create avd --force --name "$name" --package "$image"

  local config="$AVD_HOME/$name.avd/config.ini"
  [[ -f "$config" ]] || fail "avdmanager não criou $config"

  local orientation=landscape
  if (( height > width )); then orientation=portrait; fi

  step "Ajustando a tela em $config"
  set_kv "$config" avd.ini.displayname "$display"
  set_kv "$config" hw.lcd.width "$width"
  set_kv "$config" hw.lcd.height "$height"
  set_kv "$config" hw.lcd.density "$density"
  set_kv "$config" hw.initialOrientation "$orientation"
  set_kv "$config" skin.name "${width}x${height}"
  set_kv "$config" skin.path _no_skin
  set_kv "$config" skin.dynamic yes
  set_kv "$config" showDeviceFrame no
  set_kv "$config" hw.keyboard yes
  set_kv "$config" hw.mainKeys no
  set_kv "$config" hw.ramSize 4096
  set_kv "$config" disk.dataPartition.size 8G
  set_kv "$config" hw.gpu.enabled yes
  set_kv "$config" hw.gpu.mode auto
  set_kv "$config" fastboot.forceColdBoot no

  local dp_w=$(( width * 160 / density )) dp_h=$(( height * 160 / density ))
  ok "$name criado: ${width}x${height} px = ${dp_w}x${dp_h} dp ($orientation)"
  CREATED+=("$name")
}

# ---------- execução ----------
CREATED=()
ensure_base_tools

if (( FROM_CAR )); then
  step "Medindo a central conectada via adb"
  run "$ADB" devices
  "$ADB" get-state >/dev/null 2>&1 || fail "nenhum aparelho no adb. Conecte o cabo e autorize a depuração USB."

  size=$("$ADB" shell wm size | tr -d '\r' | awk -F': ' '/Physical size/ {print $2}')
  density=$("$ADB" shell wm density | tr -d '\r' | awk -F': ' '/Physical density/ {print $2}')
  car_api=$("$ADB" shell getprop ro.build.version.sdk | tr -d '\r')
  model=$("$ADB" shell getprop ro.product.model | tr -d '\r')
  [[ -n "$size" && -n "$density" ]] || fail "não consegui ler wm size / wm density"
  width=${size%x*}
  height=${size#*x}
  ok "$model: ${width}x${height} @ ${density} dpi, Android API $car_api"

  step "Procurando imagem $TAG/$ABI para a API $car_api"
  info "consultando a lista do sdkmanager (pode levar alguns segundos)"
  available=$("$SDKMANAGER" --list 2>/dev/null || true)
  api=$car_api
  if grep -q "$(image_name "$car_api")" <<<"$available"; then
    ok "existe imagem para a API $car_api"
  else
    warn "sem imagem $TAG/$ABI para a API $car_api; usando a API $API"
    api=$API
  fi
  create_avd "carbus_central_real" "$width" "$height" "$density" "Central ($model ${width}x${height})" "$api"
else
  info "sem --from-car: criando os presets (resolução ESTIMADA)"
  # Jaecoo 7: tela vertical de 13,2" / 14,8".
  create_avd "carbus_jaecoo7_vertical" 1440 1920 240 "Jaecoo 7 vertical (estimado)" "$API"
  # Tiggo / Omoda com central horizontal de 10,25"-12,3".
  create_avd "carbus_horizontal_1920x720" 1920 720 160 "Central horizontal 1920x720 (estimado)" "$API"
fi

step "Pronto em $(( $(date +%s) - START ))s"
for name in "${CREATED[@]}"; do ok "$name"; done
cat <<EOF

Para abrir:
  flutter emulators                                  # lista
  flutter emulators --launch ${CREATED[0]}
ou no Android Studio: Device Manager.

Depois, dentro de example/:  flutter run
EOF
