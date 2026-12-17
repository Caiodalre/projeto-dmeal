#!/usr/bin/env bash
# GRSA dMeal Universal Installer v1.0 - homologação
set -u -o pipefail
VERSION=0.1.11
ANYDESK_VERSION=8.0.4
REPO="Caiodalre/projeto-dmeal"
BASE_URL="${DMEAL_BASE_URL:-https://raw.githubusercontent.com/$REPO/main}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MODE="${1:-}"
if [[ -n "$MODE" && "$MODE" != "--check" && "$MODE" != "--install" ]]; then
  echo "Uso: bash install.sh [--check|--install]" >&2; exit 2
fi
ARCH="$(dpkg --print-architecture)" || exit 1
case "$ARCH" in amd64) DEVICE=MiniPC; HASH=2396728c7302004f6e3a80db4d6c977ea4735695f781ad4244efccfafce7e629;; arm64) DEVICE=Raspberry; HASH=d22988b84e588819826befdc2eb7ec42af622e66ca92472eb1ea3eda68710ed2;; *) echo "Arquitetura não homologada: $ARCH"; exit 2;; esac
DMEAL="dmeal-app-$VERSION-$ARCH.deb"
ANYDESK="anydesk_${ANYDESK_VERSION}_$ARCH.deb"
if [[ "$MODE" == "--check" ]]; then
  printf 'Perfil: %s\nArquitetura: %s\nPacote: %s\nAnyDesk: %s\n' "$DEVICE" "$ARCH" "$DMEAL" "$ANYDESK"
  if [[ -f "$SCRIPT_DIR/$DMEAL" ]]; then
    printf '%s  %s\n' "$HASH" "$SCRIPT_DIR/$DMEAL" | sha256sum -c || exit 1
    dpkg-deb -f "$SCRIPT_DIR/$DMEAL" Package Version Architecture Depends
  fi
  exit 0
fi
umask 077
LOG_DIR="${HOME}/.local/state/grsa-dmeal"
mkdir -p "$LOG_DIR" || exit 1
LOG="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S)-$$.log"
exec > >(tee -a "$LOG") 2>&1
say(){ printf '[INFO] %s\n' "$*"; }
ok(){ printf '[OK] %s\n' "$*"; }
fail(){ printf '[ERRO] %s\nLog: %s\n' "$*" "$LOG" >&2; exit 1; }
ask(){ local answer; [[ -t 0 ]] || return 1; read -r -p "$1 [s/N] " answer; [[ "${answer,,}" == s || "${answer,,}" == sim ]]; }
run(){ printf '> '; printf '%q ' "$@"; printf '\n'; "$@"; }
download(){ local url=$1 dest=$2; rm -f -- "$dest.part"; run wget --tries=3 --timeout=30 -O "$dest.part" "$url" && mv -- "$dest.part" "$dest"; }
installed(){ [[ "$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null || true)" == "install ok installed" ]]; }
version(){ dpkg-query -W -f='${Version}' "$1" 2>/dev/null || true; }
verify_deb(){ [[ "$(dpkg-deb -f "$1" Package)" == "$2" && "$(dpkg-deb -f "$1" Architecture)" == "$ARCH" ]]; }
apt_install(){ run sudo apt install -y "$@"; }
MINISIGN_REPAIRED=0
repair_minipc(){
  say "MiniPC: aplicando rotina de minisign 0.11 do POP."
  (
    cd "$WORK" || exit 1
    download "https://github.com/jedisct1/minisign/releases/download/0.11/minisign-0.11-linux.tar.gz" minisign-0.11-linux.tar.gz || exit 1
    run tar -xzf minisign-0.11-linux.tar.gz || exit 1
    # Verificar que o binário realmente roda antes de declarar a dependência satisfeita.
    run minisign-linux/x86_64/minisign -v || exit 1
    run sudo mv minisign-linux/x86_64/minisign /usr/local/bin/ || exit 1
    run sudo chmod +x /usr/local/bin/minisign || exit 1
    run sudo apt install -y equivs || exit 1
    run equivs-control minisign.control || exit 1
    run sed -i 's/Package: <package name; defaults to equivs-dummy>/Package: minisign/' minisign.control || exit 1
    run sed -i 's/# Version: <enter version here; defaults to 1.0>/Version: 0.11/' minisign.control || exit 1
    grep -qx 'Package: minisign' minisign.control || exit 1
    grep -qx 'Version: 0.11' minisign.control || exit 1
    run equivs-build minisign.control || exit 1
    run sudo apt install -y ./minisign_0.11_all.deb || exit 1
  )
}
repair_raspberry(){
  say "Raspberry: atualizando dependências conforme POP."
  run sudo apt update || return 1
  # universe pertence ao Ubuntu, não ao Raspberry Pi OS/Debian.
  if [[ "$OS_ID" == ubuntu ]]; then
    command -v add-apt-repository >/dev/null || apt_install software-properties-common || return 1
    run sudo add-apt-repository -y universe || return 1
    run sudo apt update || return 1
  fi
  run apt-cache policy minisign
  if apt_install minisign; then return 0; fi
  if [[ "$OS_ID" != ubuntu ]]; then
    say "Sem minisign no repositório Debian; não misturaremos pacotes Ubuntu."
    return 1
  fi
  say "Pacote indisponível: tentativa com minisign 0.11-1 ARM64 (adaptação arquitetural do POP)."
  (
    cd "$WORK" || exit 1
    download "https://ports.ubuntu.com/ubuntu-ports/pool/universe/m/minisign/minisign_0.11-1_arm64.deb" minisign_0.11-1_arm64.deb || exit 1
    verify_deb ./minisign_0.11-1_arm64.deb minisign || exit 1
    run sudo apt install -y ./minisign_0.11-1_arm64.deb
  )
}
repair_minisign(){
  if (( MINISIGN_REPAIRED )); then return 1; fi
  MINISIGN_REPAIRED=1
  case "$ARCH" in
    amd64) repair_minipc ;;
    arm64) repair_raspberry ;;
  esac || return 1
  installed minisign || return 1
  command -v minisign >/dev/null && run minisign -v
}
check_id(){
  local id
  id="$(timeout 15 anydesk --get-id 2>/dev/null | tr -d '[:space:]' || true)"
  [[ "$id" =~ ^[0-9]{6,}$ ]]
}
check_anydesk(){
  if check_id; then ok "AnyDesk gerou um ID (não registrado no log)."; return 0; fi
  say "AnyDesk sem ID. Verifique rede e sessão gráfica."
  if command -v nmcli >/dev/null && nmcli connection show "Wired connection 1" >/dev/null 2>&1; then
    if ask "Aplicar o DNS do POP (Google DNS; pode interromper o acesso remoto)?"; then
      run sudo nmcli connection modify "Wired connection 1" ipv4.dns "8.8.8.8 8.8.4.4" ipv4.ignore-auto-dns yes &&
      run sudo nmcli connection up "Wired connection 1" || return 1
      sleep 5
      check_id && { ok "AnyDesk gerou um ID."; return 0; }
    fi
  fi
  say "AVISO: ID não confirmado. dMeal ainda pode ser instalado; acesso remoto requer validação."
  return 0
}
[[ $EUID != 0 ]] || fail "Execute como usuário normal; o script solicita sudo quando necessário."
command -v sudo >/dev/null && command -v wget >/dev/null || fail "sudo e wget são necessários."
OS_ID="$(. /etc/os-release; printf '%s' "${ID:-unknown}")"
case "$OS_ID" in ubuntu|debian|raspbian) ;; *) fail "Distribuição não homologada: $OS_ID";; esac
printf '\n=== GRSA - DMEAL UNIVERSAL INSTALLER v1.0 ===\n'
say "Perfil: $DEVICE ($ARCH) | SO: $OS_ID | dMeal: $VERSION"
say "Este instalador modifica pacotes do sistema; não configura senhas de acesso remoto automaticamente."
ask "Iniciar a instalação?" || exit 0
sudo -v || fail "Não foi possível obter autorização sudo."
# Gerenciamento da conta local de suporte. Nunca use senha em argumentos ou logs.
if grep -q '^suporte:' /etc/passwd; then
  if ask "Alterar agora a senha da conta local suporte?"; then
    [[ -t 0 && -r /dev/tty && -w /dev/tty ]] || fail "A troca de senha requer um terminal interativo."
    say "Informe a nova senha de suporte e confirme-a quando solicitado. A digitação fica oculta."
    sudo passwd suporte </dev/tty >/dev/tty 2>&1 || fail "Não foi possível atualizar a senha da conta suporte."
    ok "Senha da conta local suporte atualizada."
  else
    say "Troca de senha ignorada; mantenha a credencial vigente."
  fi
  if ! id -nG suporte | tr ' ' '\n' | grep -qx sudo; then
    if ask "A conta suporte não pertence ao grupo sudo. Conceder privilégios administrativos?"; then
      grep -q '^sudo:' /etc/group || fail "Grupo sudo local não encontrado; verifique a política administrativa da distribuição."
      run sudo usermod -aG sudo suporte || fail "Não foi possível conceder privilégios à conta suporte."
      id -nG suporte | tr ' ' '\n' | grep -qx sudo || fail "Grupo sudo não confirmado para suporte."
      run sudo -l -U suporte || fail "A política sudoers não autoriza suporte; verifique a configuração da distribuição."
      ok "Conta suporte incluída no grupo sudo."
    else
      say "Permissões administrativas da conta existente não foram alteradas."
    fi
  fi
else
  # Não criar conta local que conflite com uma identidade de AD/LDAP.
  if getent passwd suporte >/dev/null; then
    fail "Identidade suporte encontrada fora das contas locais. Nenhuma conta foi criada."
  fi
  if ask "Conta suporte inexistente. Criar conta local com privilégios administrativos via sudo?"; then
    [[ -t 0 && -r /dev/tty && -w /dev/tty ]] || fail "A criação da conta requer um terminal interativo."
    grep -q '^sudo:' /etc/group || fail "Grupo sudo local não encontrado; verifique a política administrativa da distribuição."
    say "Criando a conta local suporte com diretório pessoal e Bash."
    run sudo useradd -m -s /bin/bash suporte || fail "Não foi possível criar a conta suporte."
    say "Defina a senha de suporte e confirme-a. A digitação fica oculta."
    if ! sudo passwd suporte </dev/tty >/dev/tty 2>&1; then
      fail "Não foi possível definir a senha. A conta foi criada, mas não recebeu permissões administrativas."
    fi
    run sudo usermod -aG sudo suporte || fail "Conta criada, mas não foi possível conceder privilégios de sudo."
    id -nG suporte | tr ' ' '\n' | grep -qx sudo || fail "Grupo sudo não confirmado para suporte."
    run sudo -l -U suporte || fail "A política sudoers não autoriza suporte; verifique a configuração da distribuição."
    ok "Conta local suporte criada e incluída no grupo sudo."
    say "O usuário deve abrir uma nova sessão para obter as permissões do grupo."
  else
    say "Criação de conta administrativa ignorada."
  fi
fi
if [[ "$(id -un)" == suporte ]]; then
  say "Nas próximas solicitações de sudo, utilize a senha vigente da conta suporte."
fi
WORK="$(mktemp -d)" || fail "Falha ao criar pasta temporária."
trap 'rm -rf -- "$WORK"' EXIT
run sudo apt update || fail "APT update falhou. Verifique rede/repositórios."
if ! installed anydesk; then
  say "Baixando AnyDesk $ANYDESK_VERSION para $ARCH."
  download "https://deb.anydesk.com/pool/main/a/anydesk/$ANYDESK" "$WORK/$ANYDESK" || fail "Falha no download do AnyDesk."
  verify_deb "$WORK/$ANYDESK" anydesk || fail "Pacote AnyDesk inválido."
  if ! apt_install "$WORK/$ANYDESK"; then
    run sudo apt --fix-broken install -y || fail "Falha ao reparar dependências do AnyDesk."
    apt_install "$WORK/$ANYDESK" || fail "Falha ao reinstalar AnyDesk."
  fi
fi
installed anydesk || fail "AnyDesk não está instalado."
ok "AnyDesk instalado."
check_anydesk || say "AVISO: correção de rede não concluída."
if installed d-meal && dpkg --compare-versions "$(version d-meal)" ge "$VERSION"; then
  ok "dMeal $(version d-meal) já instalado; nenhuma reinstalação necessária."
  echo "Log: $LOG"; exit 0
fi
say "Validando instalador dMeal para $ARCH."
if [[ -f "$SCRIPT_DIR/$DMEAL" ]]; then
  cp -- "$SCRIPT_DIR/$DMEAL" "$WORK/$DMEAL" || fail "Erro na cópia local."
else
  download "$BASE_URL/$DMEAL" "$WORK/$DMEAL" || fail "Falha ao baixar o dMeal."
fi
printf '%s  %s\n' "$HASH" "$WORK/$DMEAL" | sha256sum -c || fail "SHA-256 do dMeal inválido."
verify_deb "$WORK/$DMEAL" d-meal || fail "Pacote dMeal incompatível."
[[ "$(dpkg-deb -f "$WORK/$DMEAL" Version)" == "$VERSION" ]] || fail "Versão do pacote incorreta."
# Raspberry: atualizar e tentar resolver minisign antes da instalação, caso necessário.
if [[ "$ARCH" == arm64 ]] && ! installed minisign; then
  repair_minisign || fail "Não foi possível reparar minisign no Raspberry."
fi
say "Instalando dMeal $VERSION."
if ! apt_install "$WORK/$DMEAL" 2>&1 | tee "$WORK/dmeal-apt.log"; then
  if grep -qi minisign "$WORK/dmeal-apt.log" && ! installed minisign; then
    repair_minisign || fail "Correção de minisign falhou."
  else
    say "Erro de dependência não identificado como minisign; tentando reparação padrão do APT."
    run sudo apt --fix-broken install -y || fail "Reparação padrão falhou."
  fi
  apt_install "$WORK/$DMEAL" || fail "dMeal falhou após correção. Consulte o log."
fi
installed d-meal && [[ "$(version d-meal)" == "$VERSION" ]] || fail "Validação final do dMeal falhou."
ok "dMeal $VERSION instalado."
say "Valide a exibição do cardápio e configure as credenciais do AnyDesk pelo procedimento interno."
printf '=== INSTALAÇÃO CONCLUÍDA ===\nLog: %s\n' "$LOG"
