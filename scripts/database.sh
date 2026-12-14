#!/bin/bash
#
# database.sh - Change the database and database driver for all, one or multiple Joomla containers.
#   scripts/database mysqli socket
#   scripts/database 44 mariadb
#   scripts/database 53 60 postgres
#
# Creates three Cypress configuration files:
#   installation/joomla-${instance}/cypress.config.js
#   joomla-${instance}/cypress.config.[m]js
#   joomla-${instance}/cypress.config.local.[m]js
#
# Distributed under the GNU General Public License version 2 or later
# Copyright (c) 2024 - 2026 Heiko Lübbe and contributors
# https://github.com/muhme/joomla-branches-tester

# Change into the JBT directory, as all paths are relative to it. This allows calls from any directory.
if ! CDPATH='' cd "$(dirname "$0")/.." || [[ ! -f "scripts/helper.sh" ]]; then
  echo "Please run me as 'scripts/database'. Thank you for your cooperation! :)"
  exit 1
fi

source scripts/helper.sh

# Configure cypress.config.*js
#
# adopt e.g.:
#   db_type: 'pgsql',
#   db_name: 'test_joomla_54'
#   db_prefix: 'ajbt54_', # use of 'a' as initial letter for sorting before bak_-tables
#   db_host: 'jbt-pg',
#   db_port: '',
#   baseUrl: 'https://localhost:7154/',
#   db_password: 'root',
#   name: 'Super User jbt-54',
#   email: 'jbt-54@test.com',
#   smtp_host: 'host.docker.internal',
#   smtp_port: '7025',
#   instance: 54,
#   installationPath: '/jbt/joomla-54',
#
# Using database host and default port Docker-inside as performance issues are seen in using host.docker.internal
# Inserting line '/* eslint-disable */' as with 'cypress.config.local.js' we have a not ignored file name.
#
function configureCypressConfig {
  local from="${1}" to="${2}" instance="${3}" baseurl="${4}" dbtype="${5}" dbhost="${6}" dbport="${7}" 
  local smtphost="${8}" smtpport="${9}"
  local superuser_name superuser_email

  superuser_name="$(superUserName "${instance}")"
  superuser_email="$(superUserEmail "${instance}")"

  # Using '| name:|'' to exclude 'username:'
  docker exec "jbt-${instance}" bash -c "echo '/* eslint-disable */' | cat - '${from}' | sed \
    -e \"s|db_type: .*|db_type: '${dbtype}',|\" \
    -e \"s|db_name: .*|db_name: 'test_joomla_${instance}',|\" \
    -e \"s|db_prefix: .*|db_prefix: 'ajbt${instance}_',|\" \
    -e \"s|db_host: .*|db_host: '${dbhost}',|\" \
    -e \"s|db_port: .*|db_port: '${dbport}',|\" \
    -e \"s|baseUrl: .*|baseUrl: '${baseurl}',|\" \
    -e \"s|db_password: .*|db_password: 'root',|\" \
    -e \"s|username: .*|username: '${JBT_SUPERUSER_USERNAME}',|\" \
    -e \"s| password: .*| password: '${JBT_SUPERUSER_PASSWORD}',|\" \
    -e \"s| name: .*| name: '${superuser_name}',|\" \
    -e \"s|email: .*|email: '${superuser_email}',|\" \
    -e \"s|smtp_host: .*|smtp_host: '${smtphost}',|\" \
    -e \"s|smtp_port: .*|smtp_port: '${smtpport}',|\" \
    -e \"s|instance: .*|instance: '${instance}',|\" \
    -e \"s|installationPath: .*|installationPath: '/jbt/joomla-${instance}',|\" > '${to}'"
}

function help {
    echo "
    database – Changes the database and driver for all, one or multiple Joomla web server containers.
               The mandatory database variant must be one of: $(databaseVariantsForHelp).
               The optional 'socket' argument configures database access via Unix socket (default is TCP host).
               The optional 'empty' argument skips Cypress Joomla installation and configuration.
               Optional Joomla instances can include one or more of the installed: ${allInstalledInstances[*]} (default is all).
               The optional argument 'help' displays this page. For full details see https://bit.ly/JBT--README.
    $(random_quote)"
}

socket=false
empty=false
instancesToChange=()
# shellcheck disable=SC2207 # There are no spaces in version numbers
allInstalledInstances=($(getAllInstalledInstances))

while [ $# -ge 1 ]; do
  if [[ "$1" =~ ^(help|-h|--h|-help|--help|-\?)$ ]]; then
    help
    exit 0
  elif [ -d "joomla-$1" ]; then
    instancesToChange+=("$1")
    shift # Argument is eaten as one version number.
  elif [ "$1" = "socket" ]; then
    socket=true
    if [ -n "${dbvariant}" ] ; then
      # Database variant was already given, overwrite with Unix socket
      dbhost=$(dbSocketForVariant "${dbvariant}")
      dbport=""
    fi
    shift # Argument is eaten as use database vwith socket.
  elif [ "$1" = "empty" ]; then
    empty=true
    shift # Argument is eaten as option empty.
  elif isValidVariant "$1"; then
    dbvariant="$(canonicalDatabaseVariant "$1")"
    if ${socket}; then
      # Use Unix socket
      dbhost=$(dbSocketForVariant "${dbvariant}")
      dbport=""
    else
      # Use TCP host
      dbhost=$(dbHostForVariant "${dbvariant}")
      dbport=$(dbPortForVariant "${dbvariant}")
    fi
    shift # Argument is eaten as database variant.
  else
    help
    error "Argument '$1' is not valid."
    exit 1
  fi
done

if [ -z "${dbvariant}" ] ; then
  help
  error "Mandatory database variant is missing. Please use one of: $(databaseVariantsForHelp)."
  exit 1
fi

# If no version was given, use all.
if [ ${#instancesToChange[@]} -eq 0 ]; then
  instancesToChange=("${allInstalledInstances[@]}")
fi

for instance in "${instancesToChange[@]}"; do
  # Joomla major and minor version number for version-dependent decisions, e.g. 54 for b54
  major_minor=$(instanceMajorMinor "${instance}")
  dbtype=$(dbTypeForVariant "${dbvariant}")

  docker exec "jbt-${instance}" bash -c "mkdir -p '/jbt/installation/joomla-${instance}' && \
                                         rm -f '/jbt/joomla-${instance}/configuration.php'"

  log "jbt-${instance} – Configure Cypress for variant ${dbvariant} (driver '${dbtype}' host '${dbhost}')"
  log "jbt-${instance} – Create 'installation/joomla-${instance}/cypress.config[.local].js' files"

  # e.g. 7154 for 54 or 7354 for b54
  https_port=$(instanceHttpsPort "${instance}")
  # Cypress configs for JBT installation environment
  configureCypressConfig "/jbt/configs/cypress.config.js" \
                         "/jbt/installation/joomla-${instance}/cypress.config.js" \
                         "${instance}" \
                         "https://host.docker.internal:${https_port}/" \
                         "${dbtype}" \
                         "${dbhost}" \
                         "" \
                         "host.docker.internal" \
                         "7025"
  configureCypressConfig "/jbt/configs/cypress.config.js" \
                         "/jbt/installation/joomla-${instance}/cypress.config.local.js" \
                         "${instance}" \
                         "https://localhost:${https_port}/" \
                         "${dbtype}" \
                         "host.docker.internal" \
                         "${dbport}" \
                         "localhost" \
                         "7325"

  # Cypress config files for Joomla instance (if needed)
  if [[ -f "joomla-${instance}/cypress.config.dist.js" || -f "joomla-${instance}/cypress.config.dist.mjs" ]]; then
    if [ -f "joomla-${instance}/cypress.config.dist.mjs" ]; then
      extension="mjs"
    else
      extension="js"
    fi
    log "jbt-${instance} – Create 'joomla-${instance}/cypress.config[.local].${extension}' files"
    configureCypressConfig "cypress.config.dist.${extension}" \
                           "cypress.config.${extension}" \
                           "${instance}" \
                           "https://host.docker.internal:${https_port}/" \
                           "${dbtype}" \
                           "${dbhost}" \
                           "" \
                           "host.docker.internal" \
                           "7125"
    # Create second Cypress config file for running local
    # Using host.docker.internal to have it reachable from outside for Cypress and inside web server container
    configureCypressConfig "cypress.config.dist.${extension}" \
                           "cypress.config.local.${extension}" \
                           "${instance}" \
                           "https://localhost:${https_port}/" \
                           "${dbtype}" \
                           "host.docker.internal" \
                           "${dbport}" \
                           "localhost" \
                           "7325"
  fi

  if [ "${empty}" = true ]; then
    log "jbt-${instance} – Joomla installation and configuration skipped"
    continue
  fi

  # Since the database will be new, we clean up autoload classes cache file and
  # all com_patchtester directories to prevent the next installation to be fail.
  # Again in Docker container as www-data user.
  docker exec "jbt-${instance}" bash -c "
    cd /var/www/html
    rm -rf administrator/components/com_patchtester api/components/com_patchtester
    rm -rf media/com_patchtester administrator/cache/autoload_psr4.php"

  # Joomla installation directory if missing – restore it
  restoreInstallationFolder "${instance}"

  # With PHP 8.5 and many deprecation messages, the Cypress-based installation of Joomla sometimes fails.
  # Let's just try it three times.
  count=0
  while (( count < 3 )); do
    count=$((count + 1))
    log "jbt-${instance} – Cypress-based Joomla installation ($count attempt)"
    if docker exec jbt-cypress sh -c "cd /jbt/installation && \
        CYPRESS_CACHE_FOLDER=/jbt/cypress-cache \
        DISPLAY=jbt-novnc:0 \
        ELECTRON_ENABLE_LOGGING=1 \
        CYPRESS_specPattern='/jbt/installation/installJoomla.cy.js' \
        npx cypress run --headed \
                        --config-file '/jbt/installation/joomla-${instance}/cypress.config.js'"; then

      break
    else
      if (( count >= 3 )); then
        error "jbt-${instance} – Cypress-based Joomla installation failed $count times."
        exit 1
      fi
    fi
  done

  # Set 'tEstValue' as secret etc.
  adjustJoomlaConfigurationForJBT "${instance}"

  if (( major_minor != 310 && major_minor >= 41 )); then
    log "jbt-${instance} – Disable B/C plugin(s)"
    if ! docker exec jbt-cypress sh -c "cd /jbt/installation && \
          CYPRESS_CACHE_FOLDER=/jbt/cypress-cache \
          DISPLAY=jbt-novnc:0 \
          ELECTRON_ENABLE_LOGGING=1 \
          CYPRESS_specPattern='/jbt/installation/disableBC.cy.js' \
          npx cypress run --headed \
                          --config-file '/jbt/installation/joomla-${instance}/cypress.config.js'"; then
      error "jbt-${instance} – Ignoring failed step 'Disable B/C plugin'."
    fi
  fi

  # If you like to test by own use e.g.
  # CYPRESS_CACHE_FOLDER=cypress-cache CYPRESS_specPattern='installation/snoozeUpdateNotification.cy.js' \
  #   npx cypress open --config-file installation/joomla-54/cypress.config.js
  if (( major_minor == 53 || major_minor == 54 )); then
    log "jbt-${instance} – Snooze Joomla 6 notification if present"
    if ! docker exec jbt-cypress sh -c "cd /jbt/installation && \
          CYPRESS_CACHE_FOLDER=/jbt/cypress-cache \
          DISPLAY=jbt-novnc:0 \
          ELECTRON_ENABLE_LOGGING=1 \
          CYPRESS_specPattern='/jbt/installation/snoozeUpdateNotification.cy.js' \
          npx cypress run --headed \
                          --config-file '/jbt/installation/joomla-${instance}/cypress.config.js'"; then
      error "jbt-${instance} – Ignoring failed step 'Disable B/C plugin'."
    fi
  fi

  configureJoomlaDebugAndLog "${instance}"

  # Starting with Joomla 4.1 disable Lazy Scheduler
  if (( major_minor != 310 && major_minor >= 41 )); then
    log "jbt-${instance} – Disable Lazy Scheduler (as we are triggered with native cron)"
    if ! docker exec jbt-cypress sh -c "cd /jbt/installation && \
          CYPRESS_CACHE_FOLDER=/jbt/cypress-cache \
          DISPLAY=jbt-novnc:0 \
          ELECTRON_ENABLE_LOGGING=1 \
          CYPRESS_specPattern='/jbt/installation/disableLazyScheduler.cy.js' \
          npx cypress run --headed \
                          --config-file '/jbt/installation/joomla-${instance}/cypress.config.js'"; then
      error "jbt-${instance} – Ignoring the failed disabling of the lazy scheduler'."
    fi
  fi

  log "jbt-${instance} – Changing ownership to www-data for all files and directories (in background)"
  # Following error seen on macOS, we ignore it as it does not matter, these files are 444
  # chmod: changing permissions of '/var/www/html/.git/objects/pack/pack-b99d801ccf158bb80276c7a9cf3c15217dfaeb14.pack': Permission denied
  docker exec "jbt-${instance}" bash -c 'chown -R www-data:www-data /var/www/html >/dev/null 2>&1 || true &' &

  log "jbt-${instance} – Joomla has been new installed using the '${dbvariant}' database variant."
done
