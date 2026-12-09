#!/usr/bin/env bash
# Still: a calm, AI-piloted desktop layer on stock Omarchy 4.6+.
#
#   sudo ./apply.sh            install or update the layer (idempotent)
#   sudo ./apply.sh --force    restore layer-owned files to the repository version
#   sudo ./apply.sh --remove   cleanly remove everything apply.sh placed
#
# Settings: /etc/still/still.conf (seeded from still.conf.example on first run).
# Every change is recorded with SHA-256 checksums in /var/lib/still/manifest; pre-existing
# files are preserved in /var/lib/still/backup and restored by --remove. User-modified files
# in $HOME are never clobbered without --force. Nothing is locked down.
set -euo pipefail
shopt -s nullglob

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
CONF=/etc/still/still.conf
STATE=/var/lib/still
MANIFEST=$STATE/manifest
BACKUP=$STATE/backup
CHANGES=0

say() { printf '%s\n' "$*"; }
die() { printf 'apply.sh: %s\n' "$*" >&2; exit 1; }
changed() { CHANGES=$((CHANGES + 1)); say "  · $*"; }
((EUID == 0)) || die "run as root: sudo ./apply.sh"
export OMARCHY_PATH=${OMARCHY_PATH:-/usr/share/omarchy}

mkdir -p "$STATE" "$BACKUP"
touch "$MANIFEST"
recorded_sum() { awk -v p="$1" '$1 == "file" && $2 == p { s = $3 } END { print s }' "$MANIFEST"; }
record() {
  local kind=$1 key=$2; shift 2
  awk -v k="$kind" -v p="$key" '!($1 == k && $2 == p)' "$MANIFEST" >"$MANIFEST.new"
  printf '%s %s%s\n' "$kind" "$key" "${*:+ $*}" >>"$MANIFEST.new"
  mv "$MANIFEST.new" "$MANIFEST"
}
in_manifest() { awk -v k="$1" -v p="$2" '$1 == k && $2 == p { f = 1 } END { exit !f }' "$MANIFEST"; }

# --------------------------------------------------------------------- --remove
if [[ ${1:-} == "--remove" ]]; then
  say "Still: removing the layer"
  [[ -s $MANIFEST ]] || { say "nothing recorded; nothing to remove"; exit 0; }
  while read -r kind key rest; do
    case $kind in
      unit) systemctl disable --now "$key" >/dev/null 2>&1 || true; say "  · $key off" ;;
    esac
  done <"$MANIFEST"
  while read -r kind key rest; do
    case $kind in
      file)
        if [[ -e $BACKUP$key ]]; then cp -a "$BACKUP$key" "$key"; say "  · $key restored"
        elif [[ -e $key ]]; then
          if [[ $(sha256sum "$key" | cut -d' ' -f1) == "${rest%% *}" ]]; then rm -f "$key"; say "  · $key removed"
          else say "  · $key kept (modified after apply.sh)"; fi
        fi ;;
      line)
        [[ -f $key ]] && grep -qxF -- "$rest" "$key" && { grep -vxF -- "$rest" "$key" >"$key.still-new" || true; cat "$key.still-new" >"$key"; rm -f "$key.still-new"; say "  · line removed from $key"; } ;;
      gen)
        if [[ -e $BACKUP$key ]]; then cp -a "$BACKUP$key" "$key"; say "  · $key restored"
        else rm -f "$key" && say "  · $key removed"; fi
        if [[ $key == /etc/firefox/policies/policies.json ]]; then
          d=/usr/lib/firefox/distribution/extensions
          for x in langpack:langpack-de@firefox.mozilla.org ublock:uBlock0@raymondhill.net; do
            fff=$d/${x#*:}.xpi ffsha=$STATE/firefox-${x%%:*}.sha256
            if [[ -f $fff && -f $ffsha && $(sha256sum <"$fff" | cut -d' ' -f1) == "$(cat "$ffsha")" ]]; then rm -f "$fff"
            elif [[ -f $fff ]]; then say "  · $fff kept (not owned by Still)"; fi
            rm -f "$ffsha"
          done
          rm -f "$STATE/firefox-langpack-version"
          rmdir /usr/lib/firefox/distribution/extensions 2>/dev/null || true
        fi ;;
      keys)
        if [[ -f $key && -f $rest ]]; then
          jq -s '.[0] * .[1]' "$key" "$rest" >"$key.still-new" && cat "$key.still-new" >"$key"; rm -f "$key.still-new"
          say "  · $key restored"
        fi ;;
      snapper)
        rm -f "/etc/snapper/configs/$key"
        [[ -f /etc/conf.d/snapper ]] && sed -i -E "s/^(SNAPPER_CONFIGS=\".*)\b$key\b ?(.*\")/\1\2/; s/ \"\$/\"/; s/=\" /=\"/" /etc/conf.d/snapper
        say "  · snapper config $key removed (existing snapshots in /home/.snapshots kept)" ;;
      ufw) ufw delete allow from "$key" to any port 22 proto tcp >/dev/null 2>&1 && say "  · firewall rule for SSH from $key removed" || true ;;
    esac
  done <"$MANIFEST"
  mapfile -t pkgs < <(awk '$1 == "pkg" { print $2 }' "$MANIFEST")
  if ((${#pkgs[@]})); then
    mapfile -t present < <(pacman -Qq "${pkgs[@]}" 2>/dev/null || true)
    ((${#present[@]})) && pacman -Rns --noconfirm "${present[@]}" >/dev/null && say "  · packages removed: ${present[*]}"
  fi
  for d in /etc/firefox/policies /etc/firefox /usr/local/lib/still /usr/local/share/fonts/still /usr/local/share/still; do
    rmdir "$d" 2>/dev/null || true
  done
  while read -r kind key rest; do
    [[ $kind == acct ]] && getent passwd "$key" >/dev/null && userdel -r "$key" 2>/dev/null && say "  · helper account $key removed"
  done <"$MANIFEST"
  systemctl daemon-reload
  mv "$MANIFEST" "$STATE/manifest.removed-$(date +%Y%m%d-%H%M%S)"
  say "Still removed. User account, personal files, and /etc/still/still.conf remain intact."
  exit 0
fi

FORCE=0
[[ ${1:-} == "--force" ]] && { FORCE=1; shift; }
[[ $# -eq 0 ]] || die "unknown argument: $1 (use --force or --remove)"

# --------------------------------------------------------------------- settings
if [[ ! -f $CONF ]]; then
  install -d -m 0755 /etc/still
  install -m 0600 "$HERE/still.conf.example" "$CONF"
  die "first run: set STILL_USER in $CONF, then run sudo ./apply.sh again"
fi
# shellcheck source=still.conf.example
source "$CONF"
: "${STILL_USER:?STILL_USER is empty in $CONF}"
STILL_LANG=${STILL_LANG:-en}
HELPER_LOGIN=${HELPER_LOGIN:-helper}
[[ $STILL_LANG == en || $STILL_LANG == de ]] || die "STILL_LANG must be 'en' or 'de'"
[[ $STILL_USER =~ ^[a-z_][a-z0-9_-]*$ && $HELPER_LOGIN =~ ^[a-z_][a-z0-9_-]*$ ]] || die "usernames must be plain lowercase identifiers"
[[ $STILL_USER != "$HELPER_LOGIN" ]] || die "STILL_USER and HELPER_LOGIN must be distinct accounts"
getent passwd "$STILL_USER" >/dev/null || die "user '$STILL_USER' does not exist"

put() {
  local src=$1 dst=$2 mode=$3 owner=$4 want have rec
  want=$(sha256sum "$src" | cut -d' ' -f1)
  rec=$(recorded_sum "$dst")
  if [[ -e $dst ]]; then
    have=$(sha256sum "$dst" | cut -d' ' -f1)
    if [[ $have == "$want" ]]; then
      [[ -n $rec ]] || record file "$dst" "$want"
      return 0
    fi
    if [[ -n $rec && $have != "$rec" ]] && ((!FORCE)); then
      say "  · kept (modified locally): $dst (use --force to reset)"
      return 0
    fi
    if [[ -z $rec && ! -e $BACKUP$dst ]]; then
      mkdir -p "$(dirname "$BACKUP$dst")"; cp -a "$dst" "$BACKUP$dst"
    fi
  fi
  install -D -m "$mode" -o "${owner%%:*}" -g "${owner##*:}" "$src" "$dst"
  record file "$dst" "$want"
  changed "$dst"
}
put_text() { local tmp; tmp=$(mktemp); cat >"$tmp"; put "$tmp" "$@"; rm -f "$tmp"; }

say "Still: applying layer on $(pacman -Q omarchy 2>/dev/null || echo 'Omarchy') for $STILL_USER (lang=$STILL_LANG)"

# ------------------------------------------------------------------ 1. packages
PACKAGES=(
  firefox
  openai-codex-desktop
  libreoffice-fresh
  python-docx python-reportlab python-pypdf python-openpyxl poppler qpdf
  cups avahi nss-mdns hplip gutenprint system-config-printer simple-scan sane
  smartmontools git
)
[[ $STILL_LANG == de ]] && PACKAGES+=(libreoffice-fresh-de)
[[ -n ${HELPER_SSH_KEY:-} ]] && PACKAGES+=(openssh)

missing=()
for p in "${PACKAGES[@]}"; do pacman -Qq "$p" >/dev/null 2>&1 || missing+=("$p"); done
if ((${#missing[@]})); then
  for p in "${missing[@]}"; do
    pacman -Si "$p" >/dev/null 2>&1 || die "package '$p' not in sync db: run omarchy-update first, then retry apply.sh"
  done
  say "  · installing: ${missing[*]}"
  omarchy-pkg-add "${missing[@]}" || die "failed to install: ${missing[*]}"
  for p in "${missing[@]}"; do record pkg "$p"; done
  CHANGES=$((CHANGES + 1))
fi

# ------------------------------------------------------------------ 2. user, personal files & silent Git archive
id -nG "$STILL_USER" | tr ' ' '\n' | grep -qx wheel || say "  ! $STILL_USER is not in wheel: maintenance commands will need wheel membership"
user_home=$(getent passwd "$STILL_USER" | cut -d: -f6)
user_uid=$(id -u "$STILL_USER")

if [[ $STILL_LANG == de ]]; then
  FILES_DIR="Meine Sachen"
  LETTERS_SUB="Briefe"
  INDEX_NAME="Uebersicht.txt"
else
  FILES_DIR="My Files"
  LETTERS_SUB="Letters"
  INDEX_NAME="Overview.txt"
fi

for d in "$FILES_DIR" "$FILES_DIR/$LETTERS_SUB" "Downloads"; do
  if [[ ! -d $user_home/$d ]]; then
    install -d -m 0755 -o "$STILL_USER" -g "$STILL_USER" "$user_home/$d"
    changed "folder $d"
  fi
done

# Silent local Git archive inside the user's personal files folder (hidden .git, never clutters Folio).
if [[ ! -d "$user_home/$FILES_DIR/.git" ]]; then
  runuser -u "$STILL_USER" -- bash -s "$user_home/$FILES_DIR" "$LETTERS_SUB" "$INDEX_NAME" "$STILL_LANG" <<'GIT_EOF'
set -euo pipefail
BASE=$1; SUB=$2; IDX=$3; LANG_CODE=$4
git -C "$BASE" init -b main >/dev/null
git -C "$BASE" config user.name "Still Assistant"
git -C "$BASE" config user.email "still@local"
cat <<'EOF' > "$BASE/.gitignore"
.~lock.*
~$*
*.tmp
*.swp
*.bak
.DS_Store
Thumbs.db
.Trash*
EOF
if [[ ! -f "$BASE/$IDX" ]]; then
  if [[ $LANG_CODE == de ]]; then
    cat <<'EOF' > "$BASE/$IDX"
Übersicht – Meine Sachen
========================
Hier führt dein Assistent eine kurze Liste wichtiger Briefe und Dokumente,
damit du jederzeit alles in Sekunden wiederfindest.

Datum       | Thema                                  | Datei
------------|----------------------------------------|------------------------------------------
EOF
  else
    cat <<'EOF' > "$BASE/$IDX"
Overview – My Files
===================
Your assistant keeps a concise index of important letters and documents here
so everything stays easy to find in seconds.

Date        | Topic                                  | File
------------|----------------------------------------|------------------------------------------
EOF
  fi
fi
touch "$BASE/$SUB/.gitkeep"
git -C "$BASE" add -A
git -C "$BASE" diff --cached --quiet || git -C "$BASE" commit -m "Initialize Still archive and index" >/dev/null
GIT_EOF
  changed "silent Git archive in ~/$FILES_DIR"
fi

# ------------------------------------------------------------------ 3. NoNewPrivs-safe askpass & maintenance commands
put "$HERE/layer/still-askpass" /usr/local/bin/still-askpass 0755 root:root
put "$HERE/layer/still-sudo" /usr/local/bin/still-sudo 0755 root:root
put "$HERE/layer/still-update" /usr/local/bin/still-update 0755 root:root
put "$HERE/layer/still-rollback" /usr/local/bin/still-rollback 0755 root:root
put "$HERE/layer/still-snapshot" /usr/local/lib/still/still-snapshot 0755 root:root

if [[ -f /etc/sudo.conf ]] && grep -q '^Path askpass ' /etc/sudo.conf && ! grep -qx 'Path askpass /usr/local/bin/still-askpass' /etc/sudo.conf; then
  say "  ! /etc/sudo.conf already defines another askpass; left unchanged"
elif ! grep -qx 'Path askpass /usr/local/bin/still-askpass' /etc/sudo.conf 2>/dev/null; then
  printf '%s\n' 'Path askpass /usr/local/bin/still-askpass' >>/etc/sudo.conf
  record line /etc/sudo.conf 'Path askpass /usr/local/bin/still-askpass'
  changed "sudo -A wired to still-askpass"
fi

# ------------------------------------------------------------------ 4. desktop shell, fonts & assistant
while read -r src dst; do
  [[ -z $src || $src == \#* ]] && continue
  if [[ -d $HERE/$src ]]; then
    while IFS= read -r -d '' f; do
      rel=${f#"$HERE/$src/"}
      mode=0644
      [[ -x $f ]] && mode=0755
      put "$f" "$user_home/$dst/$rel" "$mode" "$STILL_USER:$STILL_USER"
    done < <(find "$HERE/$src" -type f -not -name '*.pyc' -print0 | sort -z)
  elif [[ -f $HERE/$src ]]; then
    put "$HERE/$src" "$user_home/$dst" 0644 "$STILL_USER:$STILL_USER"
  else
    say "  ! layer/files.map references missing path: $src"
  fi
done <"$HERE/layer/files.map"

# Language hooks for German mode
printf '%s\n' "$STILL_LANG" | put_text "$user_home/.config/omarchy/language" 0644 "$STILL_USER:$STILL_USER"
if [[ $STILL_LANG == de ]]; then
  if ! grep -qxF 'hl.env("LANG", "de_DE.UTF-8")' "$user_home/.config/hypr/still.lua" 2>/dev/null; then
    { printf 'hl.env("LANG", "de_DE.UTF-8")\n'; cat "$HERE/shell/still.lua"; } | put_text "$user_home/.config/hypr/still.lua" 0644 "$STILL_USER:$STILL_USER"
  fi
fi

put "$HERE/shell/shell.json" /usr/local/share/still/shell.json 0644 root:root
put "$HERE/layer/still-desktop-keys" /usr/local/lib/still/still-desktop-keys 0755 root:root
sj=$user_home/.config/omarchy/shell.json
if ! awk -v p="$sj" '$1 == "keys" && $2 == p { f = 1 } END { exit !f }' "$MANIFEST"; then
  mkdir -p "$BACKUP"
  if [[ -s $sj ]]; then jq '{idle, bar, plugins, disabledPlugins, dock} | with_entries(select(.value != null))' "$sj" >"$BACKUP/shell-keys.json"
  else jq '{idle, bar, plugins, disabledPlugins, dock} | with_entries(select(.value != null))' /usr/share/omarchy/config/omarchy/shell.json >"$BACKUP/shell-keys.json"; fi
  record keys "$sj" "$BACKUP/shell-keys.json"
  record line "$user_home/.config/hypr/hyprland.lua" 'require("hypr.still")'
fi
while IFS= read -r l; do changed "$l"; done < <(runuser -u "$STILL_USER" -- env HOME="$user_home" XDG_RUNTIME_DIR="/run/user/$user_uid" OMARCHY_PATH=/usr/share/omarchy /usr/local/lib/still/still-desktop-keys)

# Assistant config & SOUL.md-inspired AGENTS.md
install -d -m 0700 -o "$STILL_USER" -g "$STILL_USER" "$user_home/.codex"
put "$HERE/layer/assistant/AGENTS.${STILL_LANG}.md" "$user_home/.agents/AGENTS.md" 0644 "$STILL_USER:$STILL_USER"
sed "s|__STILL_HOME__|$user_home|g" "$HERE/layer/assistant/config.toml" | put_text "$user_home/.codex/config.toml" 0600 "$STILL_USER:$STILL_USER"

# Drop ready-to-use Dot prompt and playful onboarding into ~/Downloads on first install
for pf in Dot-Prompt.txt Onboarding-Fun.txt; do
  if [[ -f "$HERE/prompts/$STILL_LANG/$pf" && ! -e "$user_home/Downloads/$pf" ]]; then
    install -m 0644 -o "$STILL_USER" -g "$STILL_USER" "$HERE/prompts/$STILL_LANG/$pf" "$user_home/Downloads/$pf"
    changed "starter guide ~/Downloads/$pf"
  fi
done
chown -R "$STILL_USER:$STILL_USER" "$user_home/.config" "$user_home/.local" "$user_home/.codex" "$user_home/.agents" 2>/dev/null || true

# Fonts
fonts_before=$CHANGES
for f in "$HERE"/shell/fonts/*; do
  [[ -f $f ]] && put "$f" "/usr/local/share/fonts/still/${f##*/}" 0644 root:root
done
((CHANGES > fonts_before)) && fc-cache -f /usr/local/share/fonts/still >/dev/null

# ------------------------------------------------------------------ 5. Firefox
put "$HERE/layer/firefox-policies.json" /usr/local/share/still/firefox-policies.json 0644 root:root
put "$HERE/layer/still-firefox-policy" /usr/local/lib/still/still-firefox-policy 0755 root:root
put "$HERE/layer/still-firefox.hook" /etc/pacman.d/hooks/still-firefox.hook 0644 root:root
fp=/etc/firefox/policies/policies.json
if ! in_manifest gen "$fp"; then
  [[ -e $fp && ! -e $BACKUP$fp ]] && { mkdir -p "$(dirname "$BACKUP$fp")"; cp -a "$fp" "$BACKUP$fp"; }
  record gen "$fp"
fi
if ffout=$(STILL_LANG="$STILL_LANG" /usr/local/lib/still/still-firefox-policy 2>&1); then ffrc=0; else ffrc=$?; fi
while IFS= read -r l; do [[ -n $l ]] && changed "$l"; done <<<"$ffout"
((ffrc == 0)) || { say "  ! Firefox extension or language pack could not be fetched: re-run apply.sh online"; fail=1; }

# ------------------------------------------------------------------ 6. printing
for unit in cups.socket cups.service avahi-daemon.service; do
  if ! systemctl is-enabled --quiet "$unit" 2>/dev/null || ! systemctl is-active --quiet "$unit"; then
    systemctl enable --now "$unit" >/dev/null 2>&1
    in_manifest unit "$unit" || record unit "$unit"
    changed "$unit on"
  fi
done
grep -q 'mdns_minimal' /etc/nsswitch.conf || say "  ! /etc/nsswitch.conf lacks mdns_minimal: LAN printers by hostname may not resolve"

# ------------------------------------------------------------------ 7. quiet SMART dot & /home Btrfs snapshots
put "$HERE/layer/still-smart" /usr/local/lib/still/still-smart 0755 root:root
put "$HERE/layer/still-smart.service" /etc/systemd/system/still-smart.service 0644 root:root
put "$HERE/layer/still-smart.timer" /etc/systemd/system/still-smart.timer 0644 root:root
if ! systemctl is-enabled --quiet still-smart.timer 2>/dev/null; then
  systemctl daemon-reload
  systemctl enable --now still-smart.timer >/dev/null 2>&1
  in_manifest unit still-smart.timer || record unit still-smart.timer
  changed "still-smart.timer on"
fi
[[ -f /run/still/smart ]] || systemctl start still-smart.service

if [[ $(findmnt -no FSTYPE /home 2>/dev/null) == btrfs ]] && command -v snapper >/dev/null; then
  if ! snapper -c home get-config >/dev/null 2>&1; then
    if [[ -d /home/.snapshots ]]; then
      install -m 0640 /usr/share/snapper/config-templates/default /etc/snapper/configs/home
      sed -i -E 's|^SUBVOLUME=.*|SUBVOLUME="/home"|; s|^FSTYPE=.*|FSTYPE="btrfs"|' /etc/snapper/configs/home
      grep -qE '^SNAPPER_CONFIGS="([^"]* )?home( [^"]*)?"' /etc/conf.d/snapper || sed -i -E 's/^SNAPPER_CONFIGS="(.*)"/SNAPPER_CONFIGS="\1 home"/; s/="  */="/' /etc/conf.d/snapper
      systemctl try-restart snapperd.service >/dev/null 2>&1 || true
    else
      snapper -c home create-config /home
    fi
    record snapper home
    changed "hourly/daily Btrfs snapshots of /home"
  fi
  if in_manifest snapper home; then
    want="TIMELINE_CREATE=yes TIMELINE_CLEANUP=yes TIMELINE_LIMIT_HOURLY=24 TIMELINE_LIMIT_DAILY=14 TIMELINE_LIMIT_WEEKLY=4 TIMELINE_LIMIT_MONTHLY=0 TIMELINE_LIMIT_YEARLY=0 ALLOW_USERS=$STILL_USER SYNC_ACL=yes"
    have=$(sed -nE 's/^([A-Z_]+)="(.*)"$/\1=\2/p' /etc/snapper/configs/home 2>/dev/null)
    for kv in $want; do
      grep -qxF "$kv" <<<"$have" || { snapper -c home set-config $want; changed "snapper /home policy applied"; break; }
    done
  fi
  for unit in snapper-timeline.timer snapper-cleanup.timer; do
    if ! systemctl is-enabled --quiet "$unit" 2>/dev/null; then
      systemctl enable --now "$unit" >/dev/null 2>&1; record unit "$unit"; changed "$unit on"
    fi
  done
fi

# ------------------------------------------------------------------ 8. optional remote helper SSH
if [[ -n ${HELPER_SSH_KEY:-} ]]; then
  if ! getent passwd "$HELPER_LOGIN" >/dev/null; then
    useradd -m -G wheel -s /bin/bash -c "Still Remote Helper" "$HELPER_LOGIN"
    if [[ -n ${HELPER_PASSWORD_HASH:-} ]]; then usermod -p "$HELPER_PASSWORD_HASH" "$HELPER_LOGIN"
    else say "  ! $HELPER_LOGIN has no password set (SSH works by key; set HELPER_PASSWORD_HASH for sudo)"; fi
    record acct "$HELPER_LOGIN"
    changed "remote helper account $HELPER_LOGIN"
  fi
  helper_home=$(getent passwd "$HELPER_LOGIN" | cut -d: -f6)
  keys=$helper_home/.ssh/authorized_keys
  install -d -m 0700 -o "$HELPER_LOGIN" -g "$HELPER_LOGIN" "$helper_home/.ssh"
  if ! grep -qxF -- "$HELPER_SSH_KEY" "$keys" 2>/dev/null; then
    printf '%s\n' "$HELPER_SSH_KEY" >>"$keys"; chown "$HELPER_LOGIN:$HELPER_LOGIN" "$keys"; chmod 0600 "$keys"
    record line "$keys" "$HELPER_SSH_KEY"
    changed "SSH key added for $HELPER_LOGIN"
  fi
  printf '# Still: key-only remote maintenance.\nPasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\nAllowUsers %s\n' "$HELPER_LOGIN" |
    put_text /etc/ssh/sshd_config.d/50-still.conf 0644 root:root
  if ! systemctl is-enabled --quiet sshd.service || ! systemctl is-active --quiet sshd.service; then
    systemctl enable --now sshd.service >/dev/null 2>&1
    in_manifest unit sshd.service || record unit sshd.service
    changed "sshd on"
  else
    systemctl reload sshd.service 2>/dev/null || true
  fi
  if [[ -n ${HELPER_LAN_CIDR:-} ]] && command -v ufw >/dev/null; then
    if ! ufw status | grep -qE "^22/tcp +ALLOW +$HELPER_LAN_CIDR"; then
      ufw allow from "$HELPER_LAN_CIDR" to any port 22 proto tcp >/dev/null
      record ufw "$HELPER_LAN_CIDR"
      changed "firewall: SSH allowed from $HELPER_LAN_CIDR"
    fi
  fi
fi

if ((CHANGES)); then say "Still: done ($CHANGES changes)."; else say "Still: everything already in place."; fi
if ((${fail:-0})); then say "Still: finished with warnings (see ! lines above)."; exit 2; fi
