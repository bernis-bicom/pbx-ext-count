#!/usr/bin/env bash
#
# ext-count.sh — SSH into a PBXware server and print how many extensions exist.
#
#   ./ext-count.sh              # prompts for host, user, port, password
#   ./ext-count.sh 1.2.3.4      # host as argument, prompts for the rest
#
# On MT systems you get one line per tenant plus a total; on standalone, a
# single count. The password is read hidden, used only for this connection,
# and never written anywhere.
#
set -euo pipefail

HOST="${1:-}"
[[ -n "$HOST" ]] || read -rp "PBX host / IP: " HOST
[[ -n "$HOST" ]] || { echo "error: host is required" >&2; exit 1; }
read -rp  "SSH user [root]: " RUSER; RUSER="${RUSER:-root}"
read -rp  "SSH port [22]: "   PORT;  PORT="${PORT:-22}"
read -rsp "Password for ${RUSER}@${HOST} (blank = use SSH key): " SSHPASS; echo

SSH_OPTS=(-p "$PORT" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10)

# The remote part: find mysql (PBXware lives in a chroot at /opt/pbxware/pw),
# detect MT vs standalone, count rows the same way the GUI/API do
# (service registry in admin_site, ref = sip:ext / iax:ext).
run_remote() {
  "$@" "${RUSER}@${HOST}" sh -s <<'REMOTE'
set -e
if [ -d /opt/pbxware/pw ]; then
  M="chroot /opt/pbxware/pw mysql"
elif command -v mysql >/dev/null 2>&1; then
  M="mysql"
else
  echo "error: no PBXware chroot and no mysql on this box" >&2; exit 2
fi

TENANT_TABLES=$($M -N admin_site -e "SHOW TABLES LIKE '%\\_pbxware'" 2>/dev/null) \
  || { echo "error: could not query admin_site — is this a PBXware server?" >&2; exit 3; }

EXT_FILTER="ref IN ('sip:ext','iax:ext')"

if [ -n "$TENANT_TABLES" ]; then
  # Multi-tenant: one <tenantcode>_pbxware table per tenant
  NAMES=$($M -N admin_site -e "SELECT tenantcode, server_name FROM pbxware_servers WHERE id > 1" 2>/dev/null || true)
  printf '%-12s %-28s %s\n' "TENANT" "NAME" "EXTENSIONS"
  TOTAL=0
  for t in $TENANT_TABLES; do
    code=${t%_pbxware}
    n=$($M -N admin_site -e "SELECT COUNT(*) FROM \`$t\` WHERE $EXT_FILTER")
    name=$(printf '%s\n' "$NAMES" | awk -F'\t' -v c="$code" '$1==c{print $2; exit}')
    printf '%-12s %-28s %s\n' "$code" "${name:--}" "$n"
    TOTAL=$((TOTAL + n))
  done
  echo "-------------------------------------------------"
  echo "TOTAL: $TOTAL extensions"
else
  # Standalone
  n=$($M -N admin_site -e "SELECT COUNT(*) FROM pbxware WHERE $EXT_FILTER")
  echo "Extensions: $n"
fi
REMOTE
}

if [[ -n "$SSHPASS" ]]; then
  export SSHPASS
  run_remote sshpass -e ssh "${SSH_OPTS[@]}"   # password via env, never on disk or in `ps`
else
  run_remote ssh "${SSH_OPTS[@]}"
fi
