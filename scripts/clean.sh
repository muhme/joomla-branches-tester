#!/bin/bash
#
# clean.sh - Stopping and removing JBT Docker containers, associated Docker networks and volumes.
#            Also deletes files and directories created by JBT.
#            Works offline and for earlier JBT version created directories and containers.
#            With Joomla instances as arguments, only these web server containers are deleted.
#            There is no further question, without arguments everything is deleted immediately, e.g.
#   clean           # deletes everything
#   clean b54 c54   # deletes only the instances b54 and c54
#
# Distributed under the GNU General Public License version 2 or later
# Copyright (c) 2024 - 2026 Heiko Lübbe and contributors
# https://github.com/muhme/joomla-branches-tester

# Change into the JBT directory, as all paths are relative to it. This allows calls from any directory.
if ! CDPATH='' cd "$(dirname "$0")/.." || [[ ! -f "scripts/helper.sh" ]]; then
  echo "Please run me as 'scripts/clean'. Thank you for your cooperation! :)"
  exit 1
fi

source scripts/helper.sh

function help {
  echo "
    clean – Stops and removes all JBT Docker containers, associated Docker networks, and Docker volumes.
            Also deletes JBT directories, such as 'run' and all 'joomla-*' directories.
            Without arguments, everything is deleted immediately, without any further question.
            Optional Joomla instances delete only these Joomla web server containers, together with their
              'docker-compose.yml' entry, directories and database; the base containers remain.
              This is also done without any further question.
              Installed instances are: ${allInstalledInstances[*]:-none}.
            The optional argument 'help' displays this page. For full details see https://bit.ly/JBT--README.
    $(random_quote)"
}

# Check if there is anything to delete for an instance name, e.g. 'b54':
# The 'joomla-b54' directory, the 'jbt-b54' Docker container or the 'docker-compose.yml' entry.
# This also allows to delete a half-created instance.
#
function instanceExists() {
  local instance="$1"

  # Only instance names, e.g. not 'mysql' for the 'jbt-mysql' container
  [[ "${instance}" =~ ^${JBT_INSTANCE_SLOT_LETTERS}?[0-9]+$ ]] || return 1

  [[ -d "joomla-${instance}" || -d "installation/joomla-${instance}" ]] ||
    docker container inspect "jbt-${instance}" >/dev/null 2>&1 ||
    { [[ -f "docker-compose.yml" ]] && grep -q "^  jbt-${instance}:" "docker-compose.yml"; }
}

# Delete one Joomla web server instance with Docker container, 'docker-compose.yml' entry,
# 'test_joomla_<instance>' database and the 'joomla-<instance>' and 'installation/joomla-<instance>' directories.
#
function deleteInstance() {
  local instance="$1" database="test_joomla_$1" db_container dir

  if docker container inspect "jbt-${instance}" >/dev/null 2>&1; then
    log "jbt-${instance} – Stopping and removing Docker container"
    docker rm -f "jbt-${instance}"
  fi

  # With colon, as 'jbt-54' is also the beginning of e.g. 'jbt-540'
  if [[ -f "docker-compose.yml" ]] && grep -q "^  jbt-${instance}:" "docker-compose.yml"; then
    log "jbt-${instance} – Removing the entry from 'docker-compose.yml'"
    deleteService "jbt-${instance}" "docker-compose.yml"
  fi

  # The database variant can be changed with 'scripts/database', drop the database on all running database servers
  for db_container in "jbt-mysql" "jbt-madb" "jbt-pg"; do
    if [ "$(docker container inspect -f '{{.State.Running}}' "${db_container}" 2>/dev/null || true)" != "true" ]; then
      warning "jbt-${instance} – Docker container '${db_container}' is not running, database '${database}' is not dropped there"
    elif [ "${db_container}" = "jbt-pg" ]; then
      log "jbt-${instance} – Dropping PostgreSQL database '${database}' if exists"
      docker exec "${db_container}" psql -U postgres -c "DROP DATABASE IF EXISTS ${database} WITH (FORCE);" ||
        warning "jbt-${instance} – Ignoring failure to drop database '${database}' on '${db_container}'"
    else
      log "jbt-${instance} – Dropping database '${database}' on '${db_container}' if exists"
      docker exec "${db_container}" bash -c "mysql -u root -proot -e 'DROP DATABASE IF EXISTS ${database}'" ||
        warning "jbt-${instance} – Ignoring failure to drop database '${database}' on '${db_container}'"
    fi
  done

  for dir in "joomla-${instance}" "installation/joomla-${instance}"; do
    if [ -d "${dir}" ]; then
      log "jbt-${instance} – Removing directory '${dir}'"
      # sudo is needed on Windows WSL Ubuntu
      rm -rf "${dir}" 2>/dev/null || sudo rm -rf "${dir}"
    fi
  done
}

# shellcheck disable=SC2207 # There are no spaces in instance names
allInstalledInstances=($(getAllInstalledInstances))

instancesToDelete=()
while [ $# -ge 1 ]; do
  if [[ "$1" =~ ^(help|-h|--h|-help|--help|-\?)$ ]]; then
    help
    exit 0
  elif instanceExists "$1"; then
    # Each instance only once, e.g. for 'clean b54 b54'
    if [[ " ${instancesToDelete[*]} " != *" $1 "* ]]; then
      instancesToDelete+=("$1")
    fi
    shift # Argument is eaten as one instance.
  else
    help
    error "Argument '$1' is not valid."
    exit 1
  fi
done

# Delete only the given Joomla instances, the base containers and all other instances remain.
if [ ${#instancesToDelete[@]} -gt 0 ]; then
  for instance in "${instancesToDelete[@]}"; do
    deleteInstance "${instance}"
  done
  exit 0
fi

# Delete all docker containers. The PHP version and network do not affect the deletion process.
if [[ ! -f "docker-compose.yml" ]]; then
  log "Missing 'docker-compose.yml' file, create one with all major minor versions to remove Joomla Branches Tester overall"
  createDockerComposeFile "${JBT_JOOMLA_VERSIONS[*]}" "highest" "IPv4"
fi

log 'Stopping and removing JBT Docker containers, associated Docker networks and volumes'
# Also cleans up orphaned containers so mounts reset
docker compose down -v --remove-orphans

# Old containers existing?
log "Check for any other Docker containers with names starting with 'jbt-*'"
docker ps -a --format '{{.Names}}' | { grep "^jbt-" || true; } | while read -r container; do
  log "Removing non docker-compose container '${container}'"
  docker rm -f "${container}"
done

# Older containers with underscore hostnames existing?
log "Check for any other Docker containers with names starting with 'jbt_*'"
docker ps -a --format '{{.Names}}' | { grep "^jbt_" || true; } | while read -r container; do
  log "Removing non docker-compose container '${container}'"
  docker rm -f "${container}"
done

# Old network existing?
log "Checking for the existence of the 'jbt-network' Docker network'"
docker network ls --format '{{.Name}}' | { grep "^jbt-network$" || true; } | while read -r network; do
  log "Removing non docker-compose network '${network}'"
  docker network rm "${network}"
done

# Older network with underscore existing?
log "Checking for the existence of the 'jbt_network' Docker network'"
docker network ls --format '{{.Name}}' | { grep "^jbt_network$" || true; } | while read -r network; do
  log "Removing non docker-compose network '${network}'"
  docker network rm "${network}"
done

# Clean up joomla directories if existing
for dir in joomla-*; do
  if [ -d "${dir}" ]; then
    log "Removing directory '${dir}'"
    # sudo is needed on Windows WSL Ubuntu
    rm -rf "${dir}" 2>/dev/null || sudo rm -rf "${dir}"
  fi
done

# Branch directories with underscore, before JBT 2.0.5?
for dir in branch_*; do
  if [ -d "${dir}" ]; then
    log "Removing old directory '${dir}'"
    rm -rf "${dir}" 2>/dev/null || sudo rm -rf "${dir}"
  fi
done

# Delete all log files, except the actual one :)
if [ -d "logs" ]; then
  log "Removing all files in the 'logs' directory, except the most recent one"
  # remove log files with underscores before 2.0.12
  rm -f logs/*_*.txt 2>/dev/null || sudo rm -f logs/*_*.txt
  find logs -type f | sort -r | tail -n +2 >"${JBT_TMP_FILE}"
  xargs -r rm -f -- <"${JBT_TMP_FILE}" 2>/dev/null || sudo bash -c "xargs -r rm -f -- <\"${JBT_TMP_FILE}\""
fi

# Warn about the exports directory, it is not deleted
if [ -d "exports" ]; then
  warning "Folder 'exports' is existing with $(find exports -type f | wc -l | tr -d ' ') files and $(du -sm exports | cut -f1) MB, it is not deleted"
fi

# Checking Cypress global binary cache for macOS and Linux
for dir in "${HOME}/Library/Caches/Cypress" "${HOME}/.cache/Cypress"; do
  # $dir exists and contains at least one directory
  if [[ -d "${dir}" && "$(find "$dir" -mindepth 1 -type d | head -n 1)" ]]; then
    log "Cache for local Cypress runs has been found in the '${dir}' directory with the following sizes (in MB):"
    du -ms "${dir}"/* || true
    log "You can delete all outdated versions from your local Cypress cache using the list above"
  fi
done

# Deleting files listed in .gitignore, even though it's not required, to ensure cleanup.
for file in "docker-compose.yml" "docker-compose.new" "installation/package.json" "installation/package-lock.json"; do
  if [ -f "${file}" ]; then
    log "Deleting file '${file}' to ensure complete cleanup"
    rm -f "${file}" 2>/dev/null || sudo bash -c "rm -f \"${file}\""
  fi
done

# Deleting directories in .gitignore, even though it's not required, to ensure cleanup.
for directory in ".vscode" "run" "cypress-cache" installation/*; do
  if [ -d "${directory}" ]; then
    log "Deleting directory '${directory}' to ensure complete cleanup"
    rm -rf "${directory}" 2>/dev/null || sudo bash -c "rm -rf \"${directory}\""
  fi
done
