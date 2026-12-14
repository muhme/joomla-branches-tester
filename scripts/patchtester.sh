#!/bin/bash
#
# patchtester.sh - Install or uninstall Joomla Patch Tester on all, one or multiple Docker containers, e.g.
#   scripts/patchtester ghp_42g8n8uCZtplQNnbNrEWsTrFfQgYAU4711Tc
#   scripts/patchtester 54 5.0.1
#
# Distributed under the GNU General Public License version 2 or later
# Copyright (c) 2024 - 2026 Heiko Lübbe and contributors
# https://github.com/muhme/joomla-branches-tester

# Change into the JBT directory, as all paths are relative to it. This allows calls from any directory.
if ! CDPATH='' cd "$(dirname "$0")/.." || [[ ! -f "scripts/helper.sh" ]]; then
  echo "Please run me as 'scripts/patchtester'. Thank you for your cooperation! :)"
  exit 1
fi

source scripts/helper.sh

function help {
    echo "
    patchtester – Installs Joomla Patch Tester on all, one or multiple Joomla web server Docker containers.
                  Requires a GitHub personal access token as an argument, or env var 'JBT_GITHUB_TOKEN', 'GH_TOKEN' or 'GITHUB_TOKEN' set.
                  The optional Joomla version can be one or more of: ${allInstalledInstances[*]} (default is all).
                  The optional Patchtester version, e.g. 4.3.0 (default is latest).
                  The optional 'uninstall' argument to delete a Patch Tester installation (default is 'install').
                  The optional argument 'help' displays this page. For full details see https://bit.ly/JBT--README.
    $(random_quote)"
}

function run_patchtester_install() {
  local instance="$1"
  local patchTesterVersion="$2"
  local token="$3"
  local url="$4"

  # Workaround to get all PR entries until
  # https://github.com/joomla-extensions/patchtester/issues/393 is fixed
  if [ -f "joomla-${instance}/configuration.php" ]; then

    log "jbt-${instance} – Set error_reporting none temporary to get all entries"

    # Since we get an access error when changing the ownership, even as root user,
    # we create configuration.php.new and rename it.
    docker exec "jbt-${instance}" bash -c "cp -p configuration.php /tmp/configuration.php && \
      sed -e \"s|\(public .error_reporting =\).*|\1 'none';|\" \
      configuration.php > configuration.php.new && \
      mv configuration.php.new configuration.php && \
      chown www-data:www-data configuration.php && \
      chmod 0444 configuration.php"
  fi

  log "jbt-${instance} – Installing Joomla Patch Tester version ${patchTesterVersion}"

  docker exec jbt-cypress sh -c "
    cd /jbt/installation/joomla-${instance} && \
    DISPLAY=jbt-novnc:0 \
    CYPRESS_specPattern='/jbt/installation/installPatchtester.cy.js' \
    cypress run --headed --env patchtester_url=${url},token=${token}"

  # Revert workaround
  if [ -f "joomla-${instance}/configuration.php" ]; then
    log "jbt-${instance} – Restore configuration.php"
    docker exec "jbt-${instance}" bash -c "chmod 644 configuration.php && \
      cp -p /tmp/configuration.php configuration.php && \
      chown www-data:www-data configuration.php && \
      chmod 0444 configuration.php"
  fi

}

# shellcheck disable=SC2207 # There are no spaces in version numbers
allInstalledInstances=($(getAllInstalledInstances))

patchTesterVersion=""
install=true
instancesToInstall=()
while [ $# -ge 1 ]; do
  if [[ "$1" =~ ^(help|-h|--h|-help|--help|-\?)$ ]]; then
    help
    exit 0
  elif [ -d "joomla-$1" ]; then
    instancesToInstall+=("$1")
    shift # Argument is eaten as one version number.
  elif [[ $1 = ghp_* ]]; then
    token="$1"
    shift # Argument is eaten as GitHub token.
  elif [[ "$1" = "install" ]]; then
    install=true
    shift # Argument is eaten up as (default) installation.
  elif [[ "$1" = "uninstall" ]]; then
    install=false
    shift # Argument is eaten up as uninstallation.
  elif [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    patchTesterVersion="$1"
    shift # Argument is eaten as Patch Tester version.
  else
    help
    error "Argument '$1' is not valid."
    exit 1
  fi
done

# If no version was given, use all.
if [ ${#instancesToInstall[@]} -eq 0 ]; then
  instancesToInstall=("${allInstalledInstances[@]}")
fi

if ${install}; then
  # Check if the given token looks like a GitHub personal access token
  if [ -z "${token}" ]; then
    if [[ "${JBT_GITHUB_TOKEN}" =~ ghp_* ]]; then
      token="${JBT_GITHUB_TOKEN}"
      log "Using GitHub token from the environment variable 'JBT_GITHUB_TOKEN'"
    elif [[ "${GH_TOKEN}" =~ ghp_* ]]; then
      token="${GH_TOKEN}"
      log "Using GitHub token from the environment variable 'GH_TOKEN'"
    elif [[ "${GITHUB_TOKEN}" =~ ghp_* ]]; then
      token="${GITHUB_TOKEN}"
      log "Using GitHub token from the environment variable 'GITHUB_TOKEN'"
    else
      help
      error "Please provide a valid GitHub personal access token starting with 'ghp_'."
      exit 1
    fi
  fi
  # Determine latest Patch Tester version from latest release link redirect.
  REPO="joomla-extensions/patchtester"
  if [ -z "${patchTesterVersion}" ]; then
    # Fetch the redirect URL for the latest release
    latest_tag_URL=$(curl -s -I https://github.com/${REPO}/releases/latest | grep -i Location | awk '{print $2}' | tr -d '\r' || true)
    if [ -z "${latest_tag_URL}" ]; then
      error "Unable to determine the latest Patch Tester release from 'https://github.com/${REPO}/releases/latest'."
      exit 1
    fi
    # e.g. 5.0.1 from https://github.com/joomla-extensions/patchtester/releases/tag/5.0.1
    patchTesterVersion=$(basename "${latest_tag_URL}")
    log "The latest patch tester release puzzled out as ${patchTesterVersion}"
  else
    log "Using Patch Tester version ${patchTesterVersion}"
  fi
fi

failed=0
skipped=0
successful=0
for instance in "${instancesToInstall[@]}"; do
  # Joomla major and minor version number for version-dependent decisions, e.g. 54 for b54
  major_minor=$(instanceMajorMinor "${instance}")

  if ! ${install}; then
    # Uninstall Patch Tester
    id=$(docker exec "jbt-${instance}" bash -c "php cli/joomla.php extension:list --type=component | awk '/com_patchtester/ {print \$2}'")
    if [ -z "${id}" ]; then
      warning "jbt-${instance} – Did not find com_patchtester installed, jumping over"
      skipped=$((skipped + 1))
      continue
    fi
    if docker exec "jbt-${instance}" bash -c "php cli/joomla.php extension:remove ${id} -n"; then
      log "jbt-${instance} – Patch Tester has been successfully removed"
      # Don't use ((successful++)) as it returns 1 and the script fails with -e on Windows WSL Ubuntu
      successful=$((successful + 1))
    else
      error "jbt-${instance} – Failed to remove the extension com_patchtester with id=${id}"
      failed=$((failed + 1))
    fi
    continue
  fi

  # Install Patch Tester
  if (( major_minor == 310 || major_minor < 50 )); then
    warning "jbt-${instance} – Joomla >= 5 needed, skip the installation of Patch Tester"
    skipped=$((skipped + 1))
    continue
  fi

  # e.g. https://github.com/joomla-extensions/patchtester/releases/download/4.3.3/com_patchtester_4.3.3.tar.bz2
  patchtester_url="https://github.com/${REPO}/releases/download/${patchTesterVersion}/com_patchtester_${patchTesterVersion}.tar.bz2"
  log "Using URL '${patchtester_url}'"
  if run_patchtester_install "${instance}" "${patchTesterVersion}" "${token}" "${patchtester_url}"; then
    log "jbt-${instance} – Patch Tester version ${patchTesterVersion} has been successfully installed"
    # Don't use ((successful++)) as it returns 1 and the script fails with -e on Windows WSL Ubuntu
    successful=$((successful + 1))
  else
    failed=$((failed + 1))
  fi

done

if [ ${failed} -eq 0 ] ; then
  log "Completed ${instancesToInstall[*]} with ${successful} successful (${skipped} skipped)"
else
  error "Completed ${instancesToInstall[*]} with ${failed} failed and ${successful} successful (${skipped} skipped)."
  if ${install}; then
    warning "Tip: You can watch the installation with http://host.docker.internal:7005/vnc.html?autoconnect=true&resize=scale"
  fi
fi
