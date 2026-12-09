#!/usr/bin/env bash
# Still: verify every promise of the layer on the live machine.
#   sudo ./check.sh
set -uo pipefail
((EUID == 0)) || { echo "run as root: sudo ./check.sh" >&2; exit 1; }
# shellcheck source=still.conf.example
source /etc/still/still.conf
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
user=$STILL_USER
lang=${STILL_LANG:-en}
user_home=$(getent passwd "$user" | cut -d: -f6)
user_uid=$(id -u "$user" 2>/dev/null || echo 0)
ok=0; bad=0; open=0
row() {
  case $1 in ok) ok=$((ok + 1)) ;; FAIL) bad=$((bad + 1)) ;; note) ;; *) open=$((open + 1)) ;; esac
  printf '%-5s %s\n' "$1" "$2"
}
as_user() { runuser -u "$user" -- env HOME="$user_home" XDG_RUNTIME_DIR="/run/user/$user_uid" "$@"; }

id -nG "$user" | tr ' ' '\n' | grep -qx wheel \
  && row ok "$user is in wheel" \
  || row FAIL "$user is not in wheel"

own=""; for f in /etc/sudoers /etc/sudoers.d/*; do
  grep -q NOPASSWD "$f" 2>/dev/null || continue
  pacman -Qoq "$f" >/dev/null 2>&1 || own+=" $f"
done
if sudo -l -U "$user" 2>/dev/null | grep -qE 'NOPASSWD: *ALL *$' || [[ -n $own ]]; then
  row FAIL "unowned or broad NOPASSWD rule detected:${own:- NOPASSWD: ALL}"
else
  row ok "no broad or unowned NOPASSWD rules for $user"
fi

grep -qx 'Path askpass /usr/local/bin/still-askpass' /etc/sudo.conf && [[ -x /usr/local/bin/still-askpass ]] \
  && row ok "sudo -A wired to /usr/local/bin/still-askpass" \
  || row FAIL "sudo -A askpass not configured"

# NoNewPrivs control + still-sudo argument validation
nnp() { as_user setpriv --no-new-privs env -i HOME="$user_home" PATH=/usr/local/bin:/usr/bin \
          XDG_RUNTIME_DIR="/run/user/$user_uid" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$user_uid/bus" "$@"; }
o=$(nnp sudo -k -A true 2>&1)
[[ $o == *"no new privileges"* ]] \
  && row ok "control: bare sudo -A fails under NoNewPrivs as expected" \
  || row FAIL "control: bare sudo -A under NoNewPrivs did not fail as expected"

bad_args=""
for args in "sh -c id" "install ../bad" "rollback 3;id" "printer a file:///etc/shadow" "remove sudo" "remove pacman"; do
  nnp still-sudo $args >/dev/null 2>&1; rc=$?
  [[ $rc == 2 ]] || bad_args+=" [$args:$rc]"
done
[[ -z $bad_args ]] \
  && row ok "still-sudo rejects arbitrary commands, bad args, and protected core packages (exit 2)" \
  || row FAIL "still-sudo accepted disallowed arguments:$bad_args"

# Packages
missing=$(for p in firefox openai-codex-desktop libreoffice-fresh python-docx python-reportlab python-pypdf python-openpyxl poppler qpdf cups avahi hplip gutenprint simple-scan smartmontools git; do
  pacman -Qq "$p" >/dev/null 2>&1 || echo "$p"
done | tr '\n' ' ')
[[ -z $missing ]] && row ok "all core packages installed" || row FAIL "missing packages: $missing"

# Firefox policy
if [[ -f /etc/firefox/policies/policies.json ]] && python3 -c 'import json,sys; p=json.load(open(sys.argv[1]))["policies"]; assert "BlockAboutAddons" not in p and "ExtensionSettings" in p' /etc/firefox/policies/policies.json; then
  row ok "Firefox policy valid (uBlock Origin enabled, extensions unlocked)"
else
  row FAIL "Firefox policy missing or invalid"
fi

# No admin lock on Codex + keyring flag
[[ ! -e /etc/codex/requirements.toml ]] && grep -q -- '--password-store=basic' "$user_home/.config/codex-flags.conf" 2>/dev/null \
  && row ok "Codex unlocked (no /etc/codex/requirements.toml) and keyring nag disabled" \
  || row FAIL "Codex lock present or codex-flags.conf missing"

# Assistant instructions + silent Git archive
[[ -f "$user_home/.agents/AGENTS.md" ]] \
  && row ok "assistant instructions present at ~/.agents/AGENTS.md" \
  || row FAIL "assistant instructions missing"

files_dir=$([[ $lang == de ]] && echo "Meine Sachen" || echo "My Files")
[[ -d "$user_home/$files_dir/.git" ]] \
  && row ok "silent Git archive initialized in ~/$files_dir" \
  || row FAIL "silent Git archive missing in ~/$files_dir"

# Printing + SMART dot
if systemctl is-active --quiet cups.socket && systemctl is-active --quiet avahi-daemon.service; then
  row ok "printing stack active (CUPS + Avahi)"
else
  row FAIL "CUPS or Avahi not running"
fi
[[ -f /run/still/smart ]] && systemctl is-enabled --quiet still-smart.timer \
  && row ok "SMART health dot active (/run/still/smart: $(cat /run/still/smart))" \
  || row FAIL "still-smart.timer not active"

# Shell & Hyprland hooks
sj=$user_home/.config/omarchy/shell.json
if jq -e '[.plugins[]?, (.bar.layout[]?[]?.id)] | tostring | test("still")' "$sj" >/dev/null 2>&1 \
   && grep -qxF 'require("hypr.still")' "$user_home/.config/hypr/hyprland.lua"; then
  row ok "Still sidebar and Hyprland hook active"
else
  row FAIL "Still shell.json keys or hyprland.lua hook missing"
fi

# Idempotency check
second=$("$HERE/apply.sh" 2>&1 | tail -1)
[[ $second == "Still: everything already in place." ]] \
  && row ok "apply.sh idempotent (0 changes on second run)" \
  || row FAIL "apply.sh not idempotent: $second"

echo "check: $ok ok, $bad failed, $open skipped"
((bad == 0))
