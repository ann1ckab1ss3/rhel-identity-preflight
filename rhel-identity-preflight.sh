#!/usr/bin/env bash

# Read-only readiness assessment for RHEL integration with Active Directory.

set -uo pipefail

VERSION="1.0.0"
DOMAIN=""
DC=""
LOOKUP_USER=""
OUTPUT="text"
TIME_OFFSET_WARN=300
OVERALL=0
RESULTS=""

usage() {
  cat <<'EOF'
Usage: rhel-identity-preflight.sh --domain DOMAIN --dc HOSTNAME [options]

Required:
  --domain DOMAIN        AD DNS domain, such as lab.example
  --dc HOSTNAME          Domain controller FQDN

Optional:
  --user PRINCIPAL       Test getent/id lookup for an existing joined host
  --json                 Emit JSON
  -h, --help             Show help
  -V, --version          Show version

The script is read-only and never joins or leaves a domain.
EOF
}

die() { printf 'ERROR: %s\n' "$*" >&2; exit 3; }
escape_json() { sed 's/\\/\\\\/g; s/"/\\"/g; s/\t/\\t/g' <<<"$1" | tr -d '\n'; }
cleanup() { [[ -n "$RESULTS" && -f "$RESULTS" ]] && rm -f -- "$RESULTS"; }
trap cleanup EXIT

record() {
  local name="$1" status="$2" detail="$3" code=0
  case "$status" in OK) code=0 ;; WARNING) code=1 ;; CRITICAL) code=2 ;; UNKNOWN) code=3 ;; esac
  ((code > OVERALL)) && OVERALL=$code
  printf '%s\t%s\t%s\n' "$name" "$status" "${detail//$'\t'/ }" >> "$RESULTS"
}

while (($#)); do
  case "$1" in
    --domain|--dc|--user)
      (($# >= 2)) || die "$1 requires a value"
      case "$1" in --domain) DOMAIN="${2,,}" ;; --dc) DC="${2,,}" ;; --user) LOOKUP_USER="$2" ;; esac
      shift 2 ;;
    --json) OUTPUT="json"; shift ;;
    -h|--help) usage; exit 0 ;;
    -V|--version) printf '%s\n' "$VERSION"; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
done

[[ -n "$DOMAIN" && -n "$DC" ]] || die "--domain and --dc are required"
[[ "$DOMAIN" =~ ^[a-z0-9.-]+$ && "$DC" =~ ^[a-z0-9.-]+$ ]] || die "domain and DC must be DNS names"
RESULTS=$(mktemp "${TMPDIR:-/tmp}/rhel-identity-preflight.XXXXXX") || die "cannot create temporary file"

check_hostname() {
  local static fqdn status="OK"
  static=$(hostnamectl --static 2>/dev/null || hostname)
  fqdn=$(hostname -f 2>/dev/null || true)
  [[ -n "$fqdn" && "$fqdn" == *.* ]] || status="CRITICAL"
  [[ "${fqdn,,}" == *."$DOMAIN" ]] || { [[ "$status" == "CRITICAL" ]] || status="WARNING"; }
  record "Host identity" "$status" "static=$static; fqdn=${fqdn:-unavailable}"
}

check_dns() {
  local addresses reverse failures=0
  addresses=$(getent ahostsv4 "$DC" 2>/dev/null | awk '{print $1}' | sort -u | paste -sd, -)
  [[ -n "$addresses" ]] || { record "DC forward DNS" "CRITICAL" "$DC did not resolve"; return; }
  record "DC forward DNS" "OK" "$DC -> $addresses"
  reverse=""
  first_ip=${addresses%%,*}
  reverse=$(getent hosts "$first_ip" 2>/dev/null | awk '{print $2}' | head -1)
  [[ -n "$reverse" ]] && record "DC reverse DNS" "OK" "$first_ip -> $reverse" || record "DC reverse DNS" "WARNING" "no PTR result for $first_ip"
}

check_srv() {
  command -v dig >/dev/null 2>&1 || { record "AD SRV records" "UNKNOWN" "dig unavailable; install bind-utils"; return; }
  local krb ldap
  krb=$(dig +short SRV "_kerberos._tcp.$DOMAIN" 2>/dev/null | paste -sd';' -)
  ldap=$(dig +short SRV "_ldap._tcp.$DOMAIN" 2>/dev/null | paste -sd';' -)
  [[ -n "$krb" && -n "$ldap" ]] && record "AD SRV records" "OK" "Kerberos and LDAP records found" || record "AD SRV records" "CRITICAL" "missing Kerberos or LDAP SRV records"
}

check_time() {
  command -v timedatectl >/dev/null 2>&1 || { record "Time sync" "UNKNOWN" "timedatectl unavailable"; return; }
  local sync timezone
  sync=$(timedatectl show -p NTPSynchronized --value 2>/dev/null | awk 'NF {print $1; exit}' || true)
  timezone=$(timedatectl show -p Timezone --value 2>/dev/null | awk 'NF {print $1; exit}' || true)
  [[ "$sync" == "yes" ]] && record "Time sync" "OK" "NTP synchronized; timezone=${timezone:-unknown}" || record "Time sync" "CRITICAL" "NTP synchronization not confirmed; timezone=${timezone:-unknown}"
}

check_chrony() {
  command -v chronyc >/dev/null 2>&1 || { record "Chrony sources" "UNKNOWN" "chronyc unavailable"; return; }
  local tracking
  tracking=$(chronyc tracking 2>/dev/null | awk -F: '/System time/ {gsub(/^[[:space:]]+/,"",$2); print $2}')
  [[ -n "$tracking" ]] && record "Chrony sources" "OK" "tracking data available: $tracking" || record "Chrony sources" "WARNING" "chronyd did not return tracking data"
}

tcp_check() {
  local port="$1" label="$2" failure_status="${3:-CRITICAL}"
  if timeout 4 bash -c "</dev/tcp/$DC/$port" 2>/dev/null; then record "$label TCP/$port" "OK" "reachable on $DC"
  else record "$label TCP/$port" "$failure_status" "not reachable on $DC"; fi
}

check_ports() {
  tcp_check 53 DNS
  tcp_check 88 Kerberos
  tcp_check 389 LDAP
  tcp_check 445 SMB
  tcp_check 464 kpasswd
  tcp_check 636 LDAPS WARNING
  tcp_check 3268 "Global Catalog" WARNING
}

check_packages() {
  command -v rpm >/dev/null 2>&1 || { record "Identity packages" "UNKNOWN" "rpm unavailable"; return; }
  local required=(realmd sssd adcli krb5-workstation oddjob oddjob-mkhomedir samba-common-tools) missing=() pkg
  for pkg in "${required[@]}"; do rpm -q "$pkg" >/dev/null 2>&1 || missing+=("$pkg"); done
  ((${#missing[@]}==0)) && record "Identity packages" "OK" "required packages installed" || record "Identity packages" "WARNING" "missing: ${missing[*]}"
}

check_existing_config() {
  if command -v realm >/dev/null 2>&1; then
    local realms; realms=$(realm list --name-only 2>/dev/null | paste -sd, -)
    [[ -n "$realms" ]] && record "Existing realm" "OK" "$realms" || record "Existing realm" "WARNING" "host is not currently enrolled or realm list is empty"
  else record "Existing realm" "UNKNOWN" "realm command unavailable"; fi
  if [[ -f /etc/sssd/sssd.conf ]]; then
    local mode; mode=$(stat -c '%a' /etc/sssd/sssd.conf 2>/dev/null || true)
    [[ "$mode" == "600" ]] && record "SSSD configuration" "OK" "/etc/sssd/sssd.conf mode=600" || record "SSSD configuration" "CRITICAL" "/etc/sssd/sssd.conf mode=${mode:-unknown}; expected 600"
  else record "SSSD configuration" "WARNING" "not present; expected before or after enrollment depending on workflow"; fi
}

check_sssd() {
  command -v systemctl >/dev/null 2>&1 || { record "SSSD service" "UNKNOWN" "systemctl unavailable"; return; }
  [[ -d /run/systemd/system ]] || { record "SSSD service" "UNKNOWN" "systemd manager unavailable"; return; }
  local state; state=$(systemctl is-active sssd 2>/dev/null || true)
  [[ "$state" == "active" ]] && record "SSSD service" "OK" "active" || record "SSSD service" "WARNING" "state=${state:-unknown}; may be expected before enrollment"
}

check_user() {
  [[ -n "$LOOKUP_USER" ]] || { record "Identity lookup" "UNKNOWN" "no --user supplied"; return; }
  if getent passwd "$LOOKUP_USER" >/dev/null 2>&1 && id "$LOOKUP_USER" >/dev/null 2>&1; then record "Identity lookup" "OK" "$LOOKUP_USER resolved through NSS"
  else record "Identity lookup" "CRITICAL" "$LOOKUP_USER did not resolve through NSS"; fi
}

check_hostname; check_dns; check_srv; check_time; check_chrony; check_ports; check_packages; check_existing_config; check_sssd; check_user

if [[ "$OUTPUT" == "json" ]]; then
  printf '{"tool":"rhel-identity-preflight","version":"%s","host":"%s","domain":"%s","dc":"%s","timestamp":"%s","overall_exit_code":%d,"checks":[' \
    "$VERSION" "$(escape_json "$(hostname -f 2>/dev/null || hostname)")" "$(escape_json "$DOMAIN")" "$(escape_json "$DC")" "$(date -u +%FT%TZ)" "$OVERALL"
  first=1
  while IFS=$'\t' read -r name status detail; do
    ((first)) || printf ','; first=0
    printf '{"check":"%s","status":"%s","detail":"%s"}' "$(escape_json "$name")" "$(escape_json "$status")" "$(escape_json "$detail")"
  done < "$RESULTS"
  printf ']}\n'
else
  printf 'RHEL Identity Preflight\nHost: %s\nDomain: %s\nDomain controller: %s\nTime: %s\n\n' "$(hostname -f 2>/dev/null || hostname)" "$DOMAIN" "$DC" "$(date -u '+%Y-%m-%d %H:%M:%S UTC')"
  printf '%-25s %-10s %s\n' CHECK STATUS DETAIL
  printf '%-25s %-10s %s\n' '-------------------------' '----------' '----------------------------------------'
  while IFS=$'\t' read -r name status detail; do printf '%-25s %-10s %s\n' "$name" "$status" "$detail"; done < "$RESULTS"
  printf '\nNote: port checks validate TCP only; required UDP flows must be tested separately.\nOverall exit code: %d\n' "$OVERALL"
fi

exit "$OVERALL"
