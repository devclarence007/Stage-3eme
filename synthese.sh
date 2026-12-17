#!/usr/bin/env bash
#
# synthese.sh - Synthèse des commandes système du projet Stage-3eme
#
# Version : 1.0.0
#
# Changelog :
#   1.0.0 - Version initiale : synthèse Processeur / Mémoire vive / Modules mémoire
#
# Liste fixe des commandes exécutées (toute modification de la liste implique
# une nouvelle version du script) :
#   - lscpu
#   - free -h
#   - sudo dmidecode -t memory
#
# Les commandes sont exécutées en locale C (LC_ALL=C) afin que leur sortie soit
# analysable de façon identique quelle que soit la langue du système.

set -euo pipefail

readonly VERSION="1.0.0"
readonly SCRIPT_NOM="$(basename "${0}")"

# --- Liste fixe des commandes (une entrée par commande) ---------------------
COMMANDES=(
  "lscpu"
  "free -h"
  "sudo dmidecode -t memory"
)

NO_SUDO=0
RAW=0

# --- Couleurs (désactivées hors terminal ou si NO_COLOR est défini) ----------
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  BOLD=$'\033[1m'
  BLUE=$'\033[34m'
  GREEN=$'\033[32m'
  YELLOW=$'\033[33m'
  RED=$'\033[31m'
  RESET=$'\033[0m'
else
  BOLD='' BLUE='' GREEN='' YELLOW='' RED='' RESET=''
fi

# --- Aide -------------------------------------------------------------------
usage() {
  cat <<EOF
Usage : ${SCRIPT_NOM} [OPTIONS]

Exécute les commandes système du projet et affiche une synthèse dans le terminal.

Options :
  -h, --help     Affiche cette aide et quitte
  -V, --version  Affiche la version du script et quitte
  --no-sudo      Ignore dmidecode si sudo n'est pas disponible
  --raw          Affiche aussi les sorties complètes des commandes

Commandes exécutées :
$(printf '  - %s\n' "${COMMANDES[@]}")

Version : ${VERSION}
EOF
}

# --- Analyse des arguments --------------------------------------------------
while (($# > 0)); do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    -V|--version)
      echo "${SCRIPT_NOM} ${VERSION}"
      exit 0
      ;;
    --no-sudo)
      NO_SUDO=1
      ;;
    --raw)
      RAW=1
      ;;
    *)
      echo "${SCRIPT_NOM} : option inconnue : $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

section() {
  printf '\n%s\n' "${BOLD}${BLUE}── $1 ──${RESET}"
}

# Affiche "  Libellé           : valeur" en alignant sur les caractères
# (printf %-Ns compte les octets, ce qui décale les libellés accentués).
ligne() {
  local libelle="$1" valeur="$2" largeur=17 espaces
  espaces=$((largeur - ${#libelle}))
  ((espaces < 0)) && espaces=0
  printf '  %s%*s: %s\n' "${libelle}" "${espaces}" '' "${valeur}"
}

# --- Exécution des commandes ------------------------------------------------
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

declare -a FICHIERS=()
declare -a STATUT_LIBELLE=()
declare -a STATUT_COULEUR=()

ECHECS=0

for i in "${!COMMANDES[@]}"; do
  cmd="${COMMANDES[$i]}"
  fichier="${TMP_DIR}/${i}.txt"
  FICHIERS+=("${fichier}")

  code=0
  cmd_exec="${cmd}"
  binaire="${cmd%% *}"

  # Gestion de sudo : vérifie qu'il peut s'exécuter sans mot de passe.
  if [[ "${cmd}" == sudo\ * ]]; then
    binaire="$(awk '{print $2}' <<< "${cmd}")"
    if ((NO_SUDO)); then
      code=3
    elif ! command -v sudo >/dev/null 2>&1 || ! sudo -n true 2>/dev/null; then
      code=4
    else
      # -n : jamais de demande de mot de passe (le script ne doit pas bloquer).
      cmd_exec="${cmd/sudo /sudo -n }"
    fi
  elif ! command -v "${binaire}" >/dev/null 2>&1; then
    code=5
  fi

  if ((code == 0)); then
    set +e
    LC_ALL=C bash -c "${cmd_exec}" >"${fichier}" 2>&1
    code=$?
    set -e
  fi

  case "${code}" in
    0)
      libelle="✔ OK"
      couleur="${GREEN}"
      ;;
    3)
      libelle="– ignorée (--no-sudo)"
      couleur="${YELLOW}"
      ;;
    4)
      libelle="– non disponible (sudo indisponible)"
      couleur="${YELLOW}"
      ;;
    5|127)
      libelle="– non disponible (commande absente)"
      couleur="${YELLOW}"
      ;;
    *)
      libelle="✘ ÉCHEC (code ${code})"
      couleur="${RED}"
      ECHECS=$((ECHECS + 1))
      ;;
  esac

  STATUT_LIBELLE+=("${libelle}")
  STATUT_COULEUR+=("${couleur}")
done

# --- En-tête ----------------------------------------------------------------
printf '%s\n' "${BOLD}============================================================${RESET}"
printf '%s\n' "${BOLD} Synthèse système – v${VERSION}${RESET}"
printf ' Hôte : %s\n' "$(hostname)"
printf ' Date : %s\n' "$(date '+%d/%m/%Y %H:%M:%S')"
printf '%s\n' "${BOLD}============================================================${RESET}"

printf '\n%s\n' "${BOLD}Commandes exécutées${RESET}"
for i in "${!COMMANDES[@]}"; do
  printf '  [%d/%d] %-28s %s%s%s\n' \
    "$((i + 1))" "${#COMMANDES[@]}" "${COMMANDES[$i]}" \
    "${STATUT_COULEUR[$i]}" "${STATUT_LIBELLE[$i]}" "${RESET}"
done

# --- Processeur (lscpu) -----------------------------------------------------
FICHIER_LSCPU="${FICHIERS[0]}"
if [[ -s "${FICHIER_LSCPU}" ]]; then
  section "Processeur"
  champ_cpu() {
    grep -m1 "^$1:" "${FICHIER_LSCPU}" 2>/dev/null | sed 's/^[^:]*:[[:space:]]*//' || true
  }

  modele="$(champ_cpu 'Model name')"
  architecture="$(champ_cpu 'Architecture')"
  sockets="$(champ_cpu 'Socket(s)')"
  coeurs_par_socket="$(champ_cpu 'Core(s) per socket')"
  threads="$(champ_cpu 'CPU(s)')"
  freq_max="$(champ_cpu 'CPU max MHz')"
  [[ -z "${freq_max}" ]] && freq_max="$(champ_cpu 'CPU MHz')"

  coeurs_physiques=""
  if [[ "${sockets}" =~ ^[0-9]+$ && "${coeurs_par_socket}" =~ ^[0-9]+$ ]]; then
    coeurs_physiques="$((sockets * coeurs_par_socket))"
  fi

  [[ -n "${modele}" ]] && ligne "Modèle" "${modele}"
  [[ -n "${architecture}" ]] && ligne "Architecture" "${architecture}"
  [[ -n "${coeurs_physiques}" ]] && ligne "Cœurs physiques" "${coeurs_physiques}"
  [[ -n "${threads}" ]] && ligne "Threads" "${threads}"
  [[ -n "${freq_max}" ]] && ligne "Fréquence max" "${freq_max%%.*} MHz"
fi

# --- Mémoire vive (free -h) -------------------------------------------------
FICHIER_FREE="${FICHIERS[1]}"
if [[ -s "${FICHIER_FREE}" ]]; then
  section "Mémoire vive"
  ligne_mem="$(grep -m1 '^Mem:' "${FICHIER_FREE}" || true)"
  if [[ -n "${ligne_mem}" ]]; then
    read -r _ mem_total mem_utilisee mem_libre _ _ mem_dispo <<< "${ligne_mem}"
    ligne "Total" "${mem_total}"
    ligne "Utilisée" "${mem_utilisee}"
    ligne "Disponible" "${mem_dispo}"
  else
    ligne "Info" "non détectée"
  fi
fi

# --- Modules mémoire (dmidecode) --------------------------------------------
FICHIER_DMI="${FICHIERS[2]}"
if [[ -s "${FICHIER_DMI}" ]]; then
  section "Modules mémoire"
  capacite_max="$(grep -m1 'Maximum Capacity' "${FICHIER_DMI}" | sed 's/.*: //' || true)"
  [[ -n "${capacite_max}" ]] && ligne "Capacité max" "${capacite_max}"

  modules="$(awk '
    function afficher() {
      if (enbloc && taille != "" && taille !~ /No Module/) {
        details = taille
        if (type != "")     details = details ", " type
        if (vitesse != "")  details = details ", " vitesse
        printf "  %-17s: %s\n", (emplacement == "" ? "Module" : emplacement), details
      }
    }
    /^Memory Device$/ { enbloc = 1; emplacement = ""; taille = ""; type = ""; vitesse = ""; next }
    enbloc && /^[[:space:]]+Size: /    { taille = substr($0, index($0, ": ") + 2); next }
    enbloc && /^[[:space:]]+Type: /    { if (type == "") type = substr($0, index($0, ": ") + 2); next }
    enbloc && /^[[:space:]]+Speed: /   { if (vitesse == "") vitesse = substr($0, index($0, ": ") + 2); next }
    enbloc && /^[[:space:]]+Locator: / { if (emplacement == "") emplacement = substr($0, index($0, ": ") + 2); next }
    enbloc && /^$/                    { afficher(); enbloc = 0 }
    END { afficher() }
  ' "${FICHIER_DMI}")"

  if [[ -n "${modules}" ]]; then
    printf '%s\n' "${modules}"
  else
    ligne "Modules" "aucun détecté"
  fi
fi

# --- Sorties brutes (--raw) -------------------------------------------------
if ((RAW)); then
  section "Sorties brutes"
  for i in "${!COMMANDES[@]}"; do
    printf '%s\n' "${BOLD}--- ${COMMANDES[$i]} ---${RESET}"
    if [[ -s "${FICHIERS[$i]}" ]]; then
      cat "${FICHIERS[$i]}"
    else
      echo "(aucune sortie)"
    fi
    echo
  done
fi

# --- Bilan ------------------------------------------------------------------
echo
if ((ECHECS == 0)); then
  printf '%s\n' "${GREEN}Synthèse terminée : toutes les commandes disponibles ont été exécutées.${RESET}"
  exit 0
else
  printf '%s\n' "${RED}Synthèse terminée avec ${ECHECS} commande(s) en échec.${RESET}"
  exit 1
fi
