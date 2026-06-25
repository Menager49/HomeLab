#!/usr/bin/env bash
#
# test-connectivity.sh — Vérifie la connectivité et l'isolation DMZ/LAN
# décrites dans docs/11-tests-opnsense.md.
#
# Le script détecte automatiquement la zone de l'hôte sur lequel il tourne
# (LAN domestique ou DMZ) à partir de son adresse IP, puis exécute les tests
# de ping (et, en option, SSH) et compare CHAQUE résultat à la politique de
# cloisonnement attendue :
#
#   - Tout le monde -> Internet            : OK
#   - LAN           -> DMZ (services)       : OK
#   - DMZ           -> LAN (hôtes)          : BLOQUÉ (isolation)
#
# Il vérifie aussi la route par défaut des hôtes de la DMZ (détection de la
# collision réseau Docker <-> DMZ, cf. docs/01-prerequis.md — daemon.json).
#
# Usage :
#   ./test-connectivity.sh                 # tests ping, auto-détection de zone
#   ./test-connectivity.sh --ssh           # ajoute les tests SSH (LAN -> VM DMZ ; DMZ -> LAN bloqué)
#   ./test-connectivity.sh --zone dmz      # force la zone (lan|dmz)
#   ./test-connectivity.sh --help
#
# Adaptez le BLOC DE CONFIGURATION ci-dessous à votre réseau (ou exportez les
# variables d'environnement correspondantes).

set -u

# ----------------------------------------------------------------------------
# BLOC DE CONFIGURATION  (placeholders — à adapter, cf. docs/11-tests-opnsense.md)
# ----------------------------------------------------------------------------
# Sous-réseaux
LAN_SUBNET="${LAN_SUBNET:-192.168.0.0/24}"     # informatif
DMZ_SUBNET="${DMZ_SUBNET:-192.168.10.0/24}"    # informatif
LAN_PREFIX="${LAN_PREFIX:-192.168.0.}"         # préfixe LAN (3 premiers octets + .)
DMZ_PREFIX="${DMZ_PREFIX:-192.168.10.}"        # préfixe DMZ

# Hôtes (renseignez vos IP réelles ; laissez vide pour ignorer un hôte)
IP_INTERNET="${IP_INTERNET:-8.8.8.8}"          # cible Internet (DNS public)
IP_BOX="${IP_BOX:-192.168.0.254}"              # box / passerelle LAN
IP_OPNSENSE_WAN="${IP_OPNSENSE_WAN:-192.168.0.13}"   # OPNsense côté WAN (=LAN)
IP_OPNSENSE_DMZ="${IP_OPNSENSE_DMZ:-192.168.10.1}"   # OPNsense côté DMZ (passerelle DMZ)
IP_LAPTOP="${IP_LAPTOP:-192.168.0.26}"         # poste d'admin sur le LAN
IP_VM_NGINX="${IP_VM_NGINX:-192.168.10.197}"   # VM Nginx (DMZ)
IP_VM_TEST="${IP_VM_TEST:-192.168.10.123}"     # VM test (DMZ)

# Paramètres
PING_COUNT="${PING_COUNT:-3}"
PING_TIMEOUT="${PING_TIMEOUT:-3}"              # secondes par ping
SSH_TIMEOUT="${SSH_TIMEOUT:-5}"               # secondes pour le test SSH
SSH_USER_LAN="${SSH_USER_LAN:-user}"          # utilisateur SSH côté laptop
SSH_USER_DMZ="${SSH_USER_DMZ:-user}"          # utilisateur SSH des VM de la DMZ (Nginx, test)
SSH_USER_OPN="${SSH_USER_OPN:-root}"          # utilisateur SSH OPNsense (test d'isolation DMZ -> OPNsense)
# ----------------------------------------------------------------------------

# ---- options ----
DO_SSH=0
FORCE_ZONE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --ssh) DO_SSH=1 ;;
    --zone) shift; FORCE_ZONE="${1:-}" ;;
    --zone=*) FORCE_ZONE="${1#*=}" ;;
    -h|--help)
      sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) echo "Option inconnue : $1 (voir --help)" >&2; exit 2 ;;
  esac
  shift
done

# ---- couleurs (désactivées si pas un terminal) ----
if [ -t 1 ]; then
  C_OK=$'\e[32m'; C_FAIL=$'\e[31m'; C_WARN=$'\e[33m'; C_DIM=$'\e[2m'; C_B=$'\e[1m'; C_R=$'\e[0m'
else
  C_OK=""; C_FAIL=""; C_WARN=""; C_DIM=""; C_B=""; C_R=""
fi

PASS_COUNT=0
FAIL_COUNT=0
WARN_COUNT=0

note()  { printf '%s\n' "$*"; }
hr()    { printf '%s\n' "------------------------------------------------------------"; }

# ---- détection de la zone locale ----
local_ips() { ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | cut -d/ -f1; }

detect_zone() {
  local ip
  for ip in $(local_ips); do
    case "$ip" in
      "${DMZ_PREFIX}"*) echo "dmz"; return ;;
    esac
  done
  for ip in $(local_ips); do
    case "$ip" in
      "${LAN_PREFIX}"*) echo "lan"; return ;;
    esac
  done
  echo "unknown"
}

ZONE="${FORCE_ZONE:-$(detect_zone)}"

# ---- moteur de test ----
# do_ping <ip> -> 0 si au moins un paquet reçu, 1 sinon
do_ping() {
  local ip="$1"
  [ -z "$ip" ] && return 2
  ping -c "$PING_COUNT" -W "$PING_TIMEOUT" "$ip" >/dev/null 2>&1
}

# check <description> <ip> <expected: reach|block>
check() {
  local desc="$1" ip="$2" expected="$3"
  if [ -z "$ip" ]; then
    printf '  %s%-46s%s %sSKIP (non configuré)%s\n' "$C_DIM" "$desc" "$C_R" "$C_DIM" "$C_R"
    return
  fi
  local result
  if do_ping "$ip"; then result="reach"; else result="block"; fi

  local label
  if [ "$expected" = "$result" ]; then
    PASS_COUNT=$((PASS_COUNT+1))
    if [ "$expected" = "reach" ]; then label="${C_OK}PASS  joignable${C_R}"
    else                              label="${C_OK}PASS  bloqué (isolation OK)${C_R}"; fi
  else
    FAIL_COUNT=$((FAIL_COUNT+1))
    if [ "$expected" = "reach" ]; then label="${C_FAIL}FAIL  injoignable (attendu: joignable)${C_R}"
    else                              label="${C_FAIL}FAIL  joignable (attendu: BLOQUÉ !)${C_R}"; fi
  fi
  printf '  %-46s %s  %s(%s)%s\n' "$desc" "$label" "$C_DIM" "$ip" "$C_R"
}

# check_ssh <description> <user> <ip> <expected: reach|block>
check_ssh() {
  local desc="$1" user="$2" ip="$3" expected="$4"
  [ -z "$ip" ] && { printf '  %s%-46s SKIP%s\n' "$C_DIM" "$desc" "$C_R"; return; }
  local out rc result
  out="$(timeout "$SSH_TIMEOUT" ssh -o BatchMode=yes -o StrictHostKeyChecking=no \
        -o ConnectTimeout="$SSH_TIMEOUT" "$user@$ip" true 2>&1)"
  rc=$?
  # On ne peut PAS déduire la joignabilité du seul code retour : ssh renvoie 255
  # pour quasiment toutes les erreurs (auth refusée, MAIS AUSSI "No route to host",
  # "Network unreachable", "Connection refused"). On classe donc selon le message :
  #   - rc 0, ou message d'AUTH (permission denied / clé / mot de passe) => TCP+SSH
  #     réellement établi => "reach" (le port a bien été atteint) ;
  #   - tout le reste (timeout 124, no route to host, unreachable, refused) => "block".
  if [ "$rc" -eq 0 ] || printf '%s' "$out" | grep -qiE 'permission denied|verification failed|password|authenticat'; then
    result="reach"
  else
    result="block"
  fi
  local label
  if [ "$expected" = "$result" ]; then
    PASS_COUNT=$((PASS_COUNT+1)); label="${C_OK}PASS${C_R}"
  else
    FAIL_COUNT=$((FAIL_COUNT+1)); label="${C_FAIL}FAIL${C_R}"
  fi
  printf '  %-46s %s  %s(%s@%s, rc=%s)%s\n' "$desc" "$label" "$C_DIM" "$user" "$ip" "$rc" "$C_R"
}

# ---- vérification de la route par défaut (collision Docker <-> DMZ) ----
check_default_route() {
  hr
  note "${C_B}Route par défaut & collision Docker <-> DMZ${C_R}"
  # Affiche la table de routage complète (utile pour inspecter la passerelle DMZ
  # et repérer une route concurrente injectée par Docker).
  note "  ${C_DIM}table de routage (ip route show) :${C_R}"
  ip route show 2>/dev/null | while IFS= read -r _r; do
    printf '    %s%s%s\n' "$C_DIM" "$_r" "$C_R"
  done
  local def
  def="$(ip route show default 2>/dev/null | head -n1)"
  if [ -z "$def" ]; then
    WARN_COUNT=$((WARN_COUNT+1))
    note "  ${C_WARN}WARN  aucune route par défaut trouvée${C_R}"
  else
    note "  ${C_DIM}default: $def${C_R}"
    if printf '%s' "$def" | grep -q "via ${IP_OPNSENSE_DMZ} "; then
      PASS_COUNT=$((PASS_COUNT+1))
      note "  ${C_OK}PASS  passerelle par défaut = OPNsense (${IP_OPNSENSE_DMZ})${C_R}"
    else
      FAIL_COUNT=$((FAIL_COUNT+1))
      note "  ${C_FAIL}FAIL  passerelle par défaut != ${IP_OPNSENSE_DMZ} (routage suspect)${C_R}"
    fi
  fi

  # Route concurrente vers le subnet DMZ via un bridge Docker br-*
  local dmz_routes docker_route
  dmz_routes="$(ip route show 2>/dev/null | grep -E "^${DMZ_SUBNET//./\\.}" || true)"
  docker_route="$(printf '%s\n' "$dmz_routes" | grep -E 'dev (br-|docker)' || true)"
  if [ -n "$docker_route" ]; then
    FAIL_COUNT=$((FAIL_COUNT+1))
    note "  ${C_FAIL}FAIL  collision détectée : route DMZ via bridge Docker${C_R}"
    printf '        %s%s%s\n' "$C_DIM" "$docker_route" "$C_R"
    note "        -> voir docs/01-prerequis.md (daemon.json, plages Docker 172.30.x)"
  else
    PASS_COUNT=$((PASS_COUNT+1))
    note "  ${C_OK}PASS  aucune route DMZ via bridge Docker (pas de collision)${C_R}"
  fi
}

# ============================================================================
note ""
note "${C_B}=== Tests de connectivité & isolation (étape 11) ===${C_R}"
note "  Hôte local      : $(hostname 2>/dev/null) [$(local_ips | tr '\n' ' ')]"
note "  Zone détectée   : ${C_B}${ZONE}${C_R}   (LAN=${LAN_SUBNET}  DMZ=${DMZ_SUBNET})"
note "  ping -c ${PING_COUNT} -W ${PING_TIMEOUT}s   ssh=$([ $DO_SSH -eq 1 ] && echo activé || echo désactivé)"

case "$ZONE" in
  lan)
    hr
    note "${C_B}Depuis le LAN domestique — tout doit être joignable${C_R}"
    check "LAN -> Internet (${IP_INTERNET})"        "$IP_INTERNET"     reach
    check "LAN -> Box"                               "$IP_BOX"         reach
    check "LAN -> OPNsense WAN"                      "$IP_OPNSENSE_WAN" reach
    check "LAN -> OPNsense DMZ (passerelle)"         "$IP_OPNSENSE_DMZ" reach
    check "LAN -> VM Nginx (DMZ, service publié)"    "$IP_VM_NGINX"    reach
    check "LAN -> VM test (DMZ)"                     "$IP_VM_TEST"     reach
    if [ "$DO_SSH" -eq 1 ]; then
      hr
      note "${C_B}SSH depuis le LAN vers les VM de la DMZ (administration autorisée)${C_R}"
      check_ssh "LAN -> SSH VM Nginx (DMZ)"  "$SSH_USER_DMZ" "$IP_VM_NGINX" reach
      check_ssh "LAN -> SSH VM test (DMZ)"   "$SSH_USER_DMZ" "$IP_VM_TEST"  reach
    fi
    ;;

  dmz)
    hr
    note "${C_B}Depuis la DMZ — Internet OK, LAN BLOQUÉ (isolation)${C_R}"
    check "DMZ -> Internet (${IP_INTERNET})"         "$IP_INTERNET"     reach
    check "DMZ -> OPNsense DMZ (passerelle)"         "$IP_OPNSENSE_DMZ" reach
    check "DMZ -> OPNsense WAN  (doit être bloqué)"  "$IP_OPNSENSE_WAN" block
    check "DMZ -> Laptop LAN    (doit être bloqué)"  "$IP_LAPTOP"       block
    check "DMZ -> Box LAN       (durcissement opt.)" "$IP_BOX"          block
    if [ "$DO_SSH" -eq 1 ]; then
      hr
      note "${C_B}SSH depuis la DMZ vers le LAN / OPNsense (doit être bloqué)${C_R}"
      check_ssh "DMZ -> SSH OPNsense WAN (bloqué)" "$SSH_USER_OPN" "$IP_OPNSENSE_WAN" block
      check_ssh "DMZ -> SSH Laptop LAN   (bloqué)" "$SSH_USER_LAN" "$IP_LAPTOP"       block
    fi
    check_default_route
    ;;

  *)
    note ""
    note "${C_FAIL}Zone non reconnue.${C_R} Aucune IP locale dans ${LAN_PREFIX}x ou ${DMZ_PREFIX}x."
    note "Forcez-la : ${C_B}--zone lan${C_R} ou ${C_B}--zone dmz${C_R}, ou ajustez LAN_PREFIX/DMZ_PREFIX."
    exit 2
    ;;
esac

# ---- synthèse ----
hr
note "${C_B}Synthèse :${C_R} ${C_OK}${PASS_COUNT} PASS${C_R}  ${C_FAIL}${FAIL_COUNT} FAIL${C_R}  ${C_WARN}${WARN_COUNT} WARN${C_R}"
if [ "$FAIL_COUNT" -eq 0 ]; then
  note "${C_OK}${C_B}✅ Politique de cloisonnement respectée.${C_R}"
  exit 0
else
  note "${C_FAIL}${C_B}❌ Des écarts ont été détectés (voir FAIL ci-dessus).${C_R}"
  exit 1
fi
