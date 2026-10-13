#!/usr/bin/env bash
#
# ext-count.sh — SSH into a PBXware server and print how many extensions exist.
#
#   ./ext-count.sh              # prompts for host, user, port
#   ./ext-count.sh 1.2.3.4      # host as argument, prompts for the rest
#   ./ext-count.sh --csv ...    # either of the above, and also save a CSV
#
# On MT systems you get one line per tenant plus a total; on standalone, a
# single count. With --csv the same result is also saved to
# ext-count_<host>_<timestamp>.csv in the current directory, for sorting and
# filtering in Google Sheets.
#
# Authentication is left entirely to ssh: your key if you have one on the box,
# otherwise ssh's own password prompt. This script never reads, stores or
# forwards a password, and needs nothing installed beyond ssh itself.
#
set -euo pipefail

usage() { echo "usage: $0 [--csv] [host]" >&2; exit 1; }

HOST="" CSV=0
for arg in "$@"; do
  case "$arg" in
    --csv) CSV=1 ;;
    -*)    usage ;;
    *)     [[ -z "$HOST" ]] || usage; HOST="$arg" ;;
  esac
done
[[ -n "$HOST" ]] || read -rp "PBX host / IP: " HOST
[[ -n "$HOST" ]] || { echo "error: host is required" >&2; exit 1; }
read -rp "SSH user [root]: " RUSER; RUSER="${RUSER:-root}"
read -rp "SSH port [22]: "   PORT;  PORT="${PORT:-22}"

SSH_OPTS=(-p "$PORT" -o StrictHostKeyChecking=accept-new -o ConnectTimeout=10)

# The remote part: find mysql (PBXware lives in a chroot at /opt/pbxware/pw),
# detect MT vs standalone, count rows the same way the GUI/API do
# (service registry in admin_site, ref = sip:ext / iax:ext). It sends back raw
# data only (one "tenant<TAB>count<TAB>name" line per tenant on MT, a bare
# count on standalone); the table and the CSV are both built from it below.
#
# ssh prompts for the password on /dev/tty, so feeding the script in on stdin
# and capturing its output does not interfere with authentication.
DATA=$(ssh "${SSH_OPTS[@]}" "${RUSER}@${HOST}" sh -s <<'REMOTE'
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
  for t in $TENANT_TABLES; do
    code=${t%_pbxware}
    n=$($M -N admin_site -e "SELECT COUNT(*) FROM \`$t\` WHERE $EXT_FILTER")
    name=$(printf '%s\n' "$NAMES" | awk -F'\t' -v c="$code" '$1==c{print $2; exit}')
    printf '%s\t%s\t%s\n' "$code" "$n" "$name"
  done
else
  # Standalone
  $M -N admin_site -e "SELECT COUNT(*) FROM pbxware WHERE $EXT_FILTER"
fi
REMOTE
)

if [[ "$DATA" == *$'\t'* ]]; then
  # Multi-tenant. The name comes last because tab counts as whitespace to
  # read: an empty name in the middle would collapse and shift the columns.
  # The name column is at least 28 wide and grows to fit the longest name, so
  # the counts stay lined up under EXTENSIONS.
  W=28
  while IFS=$'\t' read -r _ _ name; do
    if (( ${#name} > W )); then W=${#name}; fi
  done <<<"$DATA"
  printf "%-12s %-${W}s %s\n" "TENANT" "NAME" "EXTENSIONS"
  TOTAL=0
  CSV_TEXT="tenant,name,extensions"$'\n'
  while IFS=$'\t' read -r code n name; do
    # n goes through $((...)), which would run code the server smuggled into it
    [[ "$n" =~ ^[0-9]+$ ]] || { echo "error: unexpected reply from server: $code $n" >&2; exit 4; }
    printf "%-12s %-${W}s %s\n" "$code" "${name:--}" "$n"
    TOTAL=$((TOTAL + n))
    CSV_TEXT+="$code,\"${name//\"/\"\"}\",$n"$'\n'
  done <<<"$DATA"
  printf '%*s\n' $((W + 21)) '' | tr ' ' '-'
  echo "TOTAL: $TOTAL extensions"
else
  # Standalone
  echo "Extensions: $DATA"
  CSV_TEXT="extensions"$'\n'"$DATA"$'\n'
fi

if (( CSV )); then
  FILE="ext-count_${HOST//[^A-Za-z0-9._-]/_}_$(date +%Y%m%d-%H%M%S).csv"
  printf '%s' "$CSV_TEXT" > "$FILE"
  echo "Saved to $FILE" >&2
fi
