#!/bin/bash
#
# helper.sh - General-purpose helper functions for various tasks across all bash scripts.
#
# Distributed under the GNU General Public License version 2 or later
# Copyright (c) 2024 - 2026 Heiko Lübbe and contributors
# https://github.com/muhme/joomla-branches-tester

if [[ "${BASH_SOURCE[0]}" = "${0}" ]]; then
    echo "No, no, no. The script '$0' should only be sourced. cu :)"
    exit 1
fi

# Uniform error handling for all scripts sourcing this helper:
#   -e          exit on a failing command (see errorHandler and the ERR trap at the end of this file)
#   -E          functions, command substitutions and subshells inherit the ERR trap
#   -o pipefail a pipeline fails if any of its commands fails, not only the last one
# Failures that are acceptable have to be caught explicitly, e.g. "cmd || warning 'cmd failed, continuing'".
set -Eeo pipefail

# All relative 'cd' calls in the scripts are relative to the JBT directory
unset CDPATH

# Record the start time in seconds since 1.1.1970
start_time=$(date +%s)

# ${JBT_TMP_FILE} file can be used in the scripts without any worries
JBT_TMP_FILE=/tmp/$(basename "$0").$$

# Cypress version 15.7.1 now contains Firefox on ARM images
# Cypress version 15.10.0 contains Cypress.expose()
declare -r \
  JBT_INSTALLATION_CYPRESS_VERSION="15.10.0"

# Joomla Super User credentials for scripts and Cypress configs are the same as those used in the System Tests.
# Can be overridden via environment variables.
declare -r \
  JBT_SUPERUSER_USERNAME="${JBT_SUPERUSER_USERNAME:-ci-admin}" \
  JBT_SUPERUSER_PASSWORD="${JBT_SUPERUSER_PASSWORD:-joomla-17082005}"

# e.g. "Super User jbt-54"
function superUserName() {
  local instance="$1"
  echo "Super User jbt-${instance}"
}

# e.g. "jbt-54@test.com"
function superUserEmail() {
  local instance="$1"
  echo "jbt-${instance}@test.com"
}

# Database Unix socket paths into the '/var/run' directory
declare -r \
  JBT_S_MY="mysql-socket/mysqld.sock" \
  JBT_S_MA="mariadb-socket/mysqld.sock" \
  JBT_S_PG="postgresql-socket"

# The following five arrays are positionally mapped, avoiding associative arrays
# to ensure compatibility with macOS default Bash 3.2.
#
# Database and driver variants available for 'dbtype' in 'configuration.php'.
declare -ar \
  JBT_DB_VARIANTS=("mysqli" "mysql" "mariadbi" "mariadb" "pgsql")
# Internal database option values for the variants as in Web Installer 'database type'.
declare -ar \
  JBT_DB_TYPES=("mysqli" "mysql" "mysqli" "mysql" "pgsql")
# Database server mapping for the variants.
declare -ar \
  JBT_DB_HOSTS=("jbt-mysql" "jbt-mysql" "jbt-madb" "jbt-madb" "jbt-pg")
# Database port mapping for the variants.
declare -ar \
  JBT_DB_PORTS=("7011" "7011" "7012" "7012" "7013")
# Database Unix socket paths into the '/jbt/run' directory
declare -ar \
  JBT_DB_SOCKETS=("${JBT_S_MY}" "${JBT_S_MY}" "${JBT_S_MA}" "${JBT_S_MA}" "${JBT_S_PG}")

# Redis base container used as Joomla cache handler, see scripts/redis.
# shellcheck disable=SC2034 # It is used by other scripts after sourcing
declare -r \
  JBT_REDIS_HOST="jbt-redis" \
  JBT_REDIS_PORT="6379" \
  JBT_REDIS_SOCKET="/var/run/redis-socket/redis.sock"

# Memcached base container used as Joomla cache handler, see scripts/memcached.
# shellcheck disable=SC2034 # It is used by other scripts after sourcing
declare -r \
  JBT_MEMCACHED_HOST="jbt-memcached" \
  JBT_MEMCACHED_PORT="11211"

# Valid PHP versions.
# (not 5.6 - 7.3 as there are problems and for lowest supported Joomla 3.9.0 there is PHP 7.4 available and working)
declare -ar \
  JBT_VALID_PHP_VERSIONS=("php7.4" "php8.0" "php8.1" "php8.2" "php8.3" "php8.4" "php8.5" "php8.6" "highest")

# The highest PHP version usable for Joomla major-minor version (the two arrays correspond via the index).
# If a new Joomla version is created and not existing in this list, default is used in dockerImageName().
# 6 March 2026: Starting with Joomla 5.4 we are now using PHP 8.5
declare -ar \
  JBT_JOOMLA_VERSIONS=("39" "310" "40" "41" "42" "43" "44" "50" "51" "52" "53" "54" "60" "61" "62" "63" "70") \
  JBT_PHP_VERSIONS=("7.4" "8.0" "8.0" "8.0" "8.1" "8.2" "8.2" "8.2" "8.3" "8.3" "8.4" "8.5" "8.5" "8.5" "8.5" "8.5" "8.5")

# Base Docker containers (without the Joomla web server containers), eg
# ("jbt-pga" "jbt-mya" "jbt-mysql" "jbt-madb" "jbt-pg" "jbt-relay" "jbt-mail" "jbt-cypress" "jbt-novnc")
# Filled im the end.
declare -a \
  JBT_BASE_CONTAINERS=()
  while read -r line; do
    JBT_BASE_CONTAINERS+=("${line}")
  done < <(grep 'container_name:' 'configs/docker-compose.base.yml' | awk '{print $2}')

# If the 'unpatched' option is not set and no patch is provided, use the following list:
# As of early October 2024, the main functionality is now working without the need for patches as before.
# shellcheck disable=SC2034 # It is used by other scripts after sourcing
declare -a \
  JBT_DEFAULT_PATCHES=("unpatched")

# Determine all Joomla usable version tags.
# Joomla version >= 3.9, as Joomla Docker images <= 3.8 cannot run 'apt-get update'.
# These are > 300 tags, e.g. ("3.9.0 3.9.0-alpha" ... "5.3.1-rc1" "5.4.0-alpha1" "6.0.0-alpha1")
# They are at least 4 chars (e.g. '1.7.3'), not using 'deprecate_eval', '11.2' etc.
declare -a \
  JBT_ALL_USABLE_TAGS=()
  # get tags | remove dereferenced annotated tag '^{}' lines | \
  #            remove commit hash and 'refs/tags/' in the lines | only 1-9.* | version sort | replace new line with space
  # shellcheck disable=SC2162 # Not set -r as 2nd option as it will not work for old Bashes and there are no backslashes here
  read -a JBT_ALL_USABLE_TAGS <<< "$(git ls-remote --tags https://github.com/joomla/joomla-cms | grep -v '\^{}' | \
                      sed 's/.*\///' | grep '^[1-9]\.' | sort -V | awk -F. '$1 > 3 || ($1 == 3 && $2 >= 9)' | tr '\n' ' ')"

# All currently used Joomla branches.
# eg. ("4.4-dev" "5.3-dev" "5.4-de"v "6.0-dev").
# We are using default, active and stale branches.
# With ugly screen-scraping, because no git command found and GitHub API with token looks too oversized.
# If we are offline, it returns an empty list!
declare -a \
  JBT_ALL_USED_BRANCHES=()
  # Get the JSON data from both the main branches and stale branches URLs
  json_data=$(curl -s "https://github.com/joomla/joomla-cms/branches" || true)
  stale_json_data=$(curl -s "https://github.com/joomla/joomla-cms/branches/stale" || true)
  # Extract the names of the branches, only with grep and sed, so as not to install any dependencies, e.g. jq
  # Use sed with -E flag to enable extended regular expressions, which is also working with macOS sed.
  branches=$(echo "${json_data}" "${stale_json_data}" | grep -o '"name":"[0-9]\+\.[0-9]\+-dev"' |
              sed -E 's/"name":"([0-9]+\.[0-9]+-dev)"/\1/' || true)
  # shellcheck disable=SC2162 # Not set -r as 2nd option as it will not work for old Bashes and there are no backslashes here
  read -a JBT_ALL_USED_BRANCHES <<< "$(echo "${branches}" | tr ' ' '\n' | sort -n | tr '\n' ' ')"

# All highest minor tags, e.g. "3.9.28 3.10.12 4.0.6 ... 5.3.1 5.4.0-alpha1 6.0.0-alpha1"
# Skip pre-releases like -rc, -alpha or -beta if final release exist
# Skip automated updates test versions, e.g. 5.4.100, 5.4.101, ... as they are created from older versions and not the highest
#
declare -a \
  JBT_HIGHEST_MINOR_TAGS=()
  all_minor_versions=()
  for tag in "${JBT_ALL_USABLE_TAGS[@]}"; do
    minor=$(echo "${tag}" | sed -E 's/^([0-9]+\.[0-9]+)\..*/\1/')
    [[ -n "${minor}" ]] && all_minor_versions+=("${minor}")
  done
  # shellcheck disable=SC2207 # There are no spaces in versions for deduplicate and sort
  all_minor_versions=($(printf '%s\n' "${all_minor_versions[@]}" | sort -u -V))
  # Find best tag per minor
  for minor in "${all_minor_versions[@]}"; do
    matches=()
    for tag in "${JBT_ALL_USABLE_TAGS[@]}"; do
      if [[ "${tag}" == "${minor}."* ]]; then
        patch=$(echo "${tag}" | sed -E 's/^[0-9]+\.[0-9]+\.([0-9]+).*/\1/')
        # Ignore automated updates test versions, e.g. 5.4.100, 5.4.101, ...
        if [[ "${patch}" =~ ^[0-9]+$ ]] && (( patch >= 100 )); then
          continue
        fi
        matches+=("${tag}")
      fi
    done
    # Just in case, no usable tag left for this minor after filtering?
    [[ ${#matches[@]} -eq 0 ]] && continue

    stable=()
    for tag in "${matches[@]}"; do
      case "${tag}" in
        *-alpha*|*-beta*|*-rc*) ;;  # skip pre-releases
        *) stable+=("${tag}") ;;
      esac
    done
    if [[ ${#stable[@]} -gt 0 ]]; then
      best=$(printf '%s\n' "${stable[@]}" | sort -V | tail -n1)
    else
      best=$(printf '%s\n' "${matches[@]}" | sort -V | tail -n1)
    fi
    # npm ci in 5.0.3 and in 5.3.4 meantime has the problem:
    # ENOENT: no such file or directory, stat '/var/www/html/libraries/vendor/maximebf/debugbar/src/DebugBar/Resources
    if [[ "${best}" == "5.0.3" ]]; then
      # Simple use working 5.0.2
      best="5.0.2"
    fi
    if [[ "${best}" == "5.3.4" ]]; then
      # Simple use working 5.3.3
      best="5.3.3"
    fi
    JBT_HIGHEST_MINOR_TAGS+=("${best}")
  done

# Get all newest Joomla major.minor branch or patch versions.
# e.g. ("3.9.28" "3.10.12" "4.0.6" "4.1.5" "4.2.9" "4.3.4" "4.4-dev" "5.0.3" "5.1.4" "5.2.6" "5.3-dev" "5.4-dev" "6.0-dev" "6.1-dev")
#
declare -a \
  JBT_HIGHEST_VERSION=()
  # Get branch list: "4.4-dev" → key="4.4", value="4.4-dev"
  for branch in "${JBT_ALL_USED_BRANCHES[@]}"; do
    minor="${branch%-dev}"  # remove '-dev' suffix → "4.4-dev" → "4.4"
    branch_keys+=("${minor}")
    branch_values+=("${branch}")
  done
  for version in "${JBT_HIGHEST_MINOR_TAGS[@]}"; do
    minor=$(echo "${version}" | sed -E 's/^([0-9]+\.[0-9]+)\..*/\1/')
    # Check if minor exists in branch_keys
    found=false
    for ((i=0; i<${#branch_keys[@]}; i++)); do
      if [[ "${branch_keys[i]}" == "${minor}" ]]; then
        JBT_HIGHEST_VERSION+=("${branch_values[i]}")
        found=true
        break
      fi
    done
    # Fallback to the tag version if no branch override
    if [[ "${found}" == false ]]; then
      JBT_HIGHEST_VERSION+=("${version}")
    fi
  done
  # Final we have to check if we have a new branch without any tag so far
  for branch in "${JBT_ALL_USED_BRANCHES[@]}"; do
    # Check if branch exists already
    found=false
    for version in "${JBT_HIGHEST_VERSION[@]}"; do
      if [[ "${version}" == "${branch}" ]]; then
        found=true
        break
      fi
    done
    if [[ "${found}" == false ]]; then
      JBT_HIGHEST_VERSION+=("${branch}")
    fi
  done

# Joomla instance names.
#
# Each Joomla web server instance is named after its Joomla major and minor version, e.g. '54' or '310'.
# Additional instances of the same major and minor version have a slot letter as prefix, e.g. 'b54' and 'c54'.
# The instance name is used for the 'joomla-<instance>' directory, the 'jbt-<instance>' Docker container
# and the 'test_joomla_<instance>' database. Port numbers and IP addresses are derived from the instance name:
#
#   instance  HTTP  HTTPS  Xdebug  IPv4       IPv6
#   54        7054  7154   7954    10.0.0.54  fd00::54
#   b54       7254  7354   7854    10.1.0.54  fd00::1:54
#   c54       7454  7554   7754    10.2.0.54  fd00::2:54
#   310       7310  7410   7910    10.0.3.10  fd00::310
#
# There are no additional instances for Joomla 3.10, as its port numbers would collide.
#
# Slot letters for the instance name prefix, the index is the slot number (slot 0 is the first instance without prefix).
declare -ar \
  JBT_INSTANCE_SLOTS=("" "b" "c")
# Bracket expression of the slot letters for regular expressions, e.g. "[bc]".
JBT_INSTANCE_SLOT_LETTERS="[$(printf '%s' "${JBT_INSTANCE_SLOTS[@]}")]"
declare -r JBT_INSTANCE_SLOT_LETTERS

# Returns the slot number of an instance name or a version with slot prefix.
# e.g. instanceSlot "54" -> 0
# e.g. instanceSlot "b54" -> 1
# e.g. instanceSlot "c5.4.0-rc1" -> 2
#
function instanceSlot() {
  local slot

  for ((slot = 1; slot < ${#JBT_INSTANCE_SLOTS[@]}; slot++)); do
    if [[ "$1" == "${JBT_INSTANCE_SLOTS[slot]}"[0-9]* ]]; then
      echo "${slot}"
      return
    fi
  done
  echo 0
}

# Returns the instance name or version without slot prefix.
# e.g. withoutSlot "b54" -> "54"
# e.g. withoutSlot "b5.4.0-rc1" -> "5.4.0-rc1"
# e.g. withoutSlot "5.4-dev" -> "5.4-dev"
#
function withoutSlot() {
  if [ "$(instanceSlot "$1")" -gt 0 ]; then
    echo "${1:1}"
  else
    echo "$1"
  fi
}

# Returns the Joomla major and minor number of an instance name or version, without slot prefix.
# To be used for all version-dependent decisions, e.g. ((major_minor >= 44)).
# e.g. instanceMajorMinor "b54" -> "54"
# e.g. instanceMajorMinor "c5.4.0-rc1" -> "54"
# e.g. instanceMajorMinor "310" -> "310"
#
function instanceMajorMinor() {
  getMajorMinor "$(withoutSlot "$1")"
}

# Returns the HTTP port number of an instance.
# e.g. instanceHttpPort "54" -> 7054
# e.g. instanceHttpPort "b54" -> 7254
# e.g. instanceHttpPort "310" -> 7310
#
function instanceHttpPort() {
  local slot major_minor
  slot=$(instanceSlot "$1")
  major_minor=$(instanceMajorMinor "$1")
  echo $((7000 + 200 * slot + 10#${major_minor}))
}

# Returns the HTTPS port number of an instance, always HTTP port + 100.
# e.g. instanceHttpsPort "54" -> 7154
# e.g. instanceHttpsPort "b54" -> 7354
#
function instanceHttpsPort() {
  echo $(($(instanceHttpPort "$1") + 100))
}

# Returns the Xdebug client port number of an instance, the IDE is listening on it on the Docker host.
# e.g. instanceXdebugPort "54" -> 7954
# e.g. instanceXdebugPort "b54" -> 7854
# e.g. instanceXdebugPort "310" -> 7910
#
function instanceXdebugPort() {
  local slot major_minor
  slot=$(instanceSlot "$1")
  major_minor=$(instanceMajorMinor "$1")
  echo $((7900 - 100 * slot + 10#${major_minor: -2}))
}

# Returns the IPv4 address of an instance in the jbt-network.
# e.g. instanceIPv4 "54" -> 10.0.0.54
# e.g. instanceIPv4 "b54" -> 10.1.0.54
# e.g. instanceIPv4 "310" -> 10.0.3.10
#
function instanceIPv4() {
  local slot padded
  slot=$(instanceSlot "$1")
  padded=$(instanceMajorMinor "$1")
  [[ ${#padded} -eq 2 ]] && padded="0${padded}"
  echo "10.${slot}.${padded:0:1}.${padded: -2}"
}

# Returns the IPv6 address of an instance in the jbt-network, using decimal digits, even if the hex value differs.
# e.g. instanceIPv6 "54" -> fd00::54
# e.g. instanceIPv6 "b54" -> fd00::1:54
# e.g. instanceIPv6 "310" -> fd00::310
#
function instanceIPv6() {
  local slot major_minor
  slot=$(instanceSlot "$1")
  major_minor=$(instanceMajorMinor "$1")
  if [ "${slot}" -eq 0 ]; then
    echo "fd00::${major_minor}"
  else
    echo "fd00::${slot}:${major_minor}"
  fi
}

# List installed Joomla instances from 'joomla-*' directories.
# Returns space separated string, sorted by major and minor version and then by slot,
# e.g. "39 310 40 41 42 43 44 51 52 53 54 b54 c54 60"
#
getAllInstalledInstances() {
  local dir instance major_minor lines=()

  # Loop over directories that match the pattern joomla-*
  for dir in joomla-*; do
    instance="${dir#joomla-}"
    # Only instance directories, e.g. not 'joomla-54-TMP' while grafting
    if [[ -d "${dir}" && "${instance}" =~ ^${JBT_INSTANCE_SLOT_LETTERS}?[0-9]+$ ]]; then
      major_minor=$(instanceMajorMinor "${instance}")
      # Sort key e.g. "39" -> "309" to sort before "310"
      [[ ${#major_minor} -eq 2 ]] && major_minor="${major_minor:0:1}0${major_minor:1:1}"
      lines+=("${major_minor} $(instanceSlot "${instance}") ${instance}")
    fi
  done

  if [ ${#lines[@]} -gt 0 ]; then
    printf '%s\n' "${lines[@]}" | sort -k1,1n -k2,2n | awk '{print $3}' | paste -sd ' ' -
  fi
}

# Check if the given argument is a Joomla used branch, tag version or valid major minor.
# e.g. isValidVersion "310" -> 0
# e.g. isValidVersion "44" -> 0
# e.g. isValidVersion "5.2-0-alpha3" -> 0
# e.g. isValidVersion "b54" -> 0
# e.g. isValidVersion "c5.4.0-rc1" -> 0
# e.g. isValidVersion "b310" -> 1
#
function isValidVersion() {
  local version="$1" fullVersion branch versions=()

  if [ -z "$1" ]; then
    return 1 # Not a valid version
  fi

  # Additional instance with slot prefix? e.g. "b54" or "b5.4.0-rc1"
  if [ "$(instanceSlot "${version}")" -gt 0 ]; then
    version=$(withoutSlot "${version}")
    # There are no additional instances for Joomla 3.10, as its port numbers would collide.
    if [ "$(instanceMajorMinor "${version}")" = "310" ]; then
      return 1 # Not a valid version
    fi
  fi

  # shellcheck disable=SC2178,2006 # There are no spaces in branches, not doing sub-shell with $() to have global array set
  for branch in "${JBT_ALL_USED_BRANCHES[@]}"; do
    # 1. Full branch name? e.g. 5.3-dev
    if [[ "${branch}" == "${version}" ]]; then
      return 0 # success
    fi
    # 2. Abbreviated branch name? e.g. "60"
    if [[ `echo "{$branch}" | sed -E 's/([0-9])\.([0-9]+)-dev/\1\2/g'` == "${version}" ]]; then
      return 0 # success
    fi
  done

  # shellcheck disable=SC2178,2006 # There are no spaces in tags and not doing sub-shell with $() to have global array set
  for tag in "${JBT_ALL_USABLE_TAGS[@]}"; do
    # 3. Full Tag name? e.g. "5.2.0"
    if [[ "${tag}" == "${version}" ]]; then
      return 0 # success
    fi
  done

  # 4. Joomla major-minor? e.g. "310"
  for tag in "${JBT_JOOMLA_VERSIONS[@]}"; do
    if [[ "${tag}" == "${version}" || "${tag}" == "${fullVersion}" ]]; then
      return 0 # success
    fi
  done

  # Already installed? e.g. 4.3.0 as joomla-43
  if [ -d "joomla-$1" ]; then
    return 0 # success
  fi

  return 1 # Not a valid version
}

# Check if the given argument is a valid PHP version.
# e.g. isValidPHP "php7.4" -> 1
#
function isValidPHP() {
  local php_version="$1"

  if [ "${php_version}" = "highest" ]; then
    return 0 # is valid
  fi
  for p in "${JBT_VALID_PHP_VERSIONS[@]}"; do
    if [ "${p}" = "${php_version}" ]; then
      return 0 # is valid
    fi
  done
  return 1 # not valid
}

# Returns the full Git branch or tag name corresponding for the major minor.
# If an major minor is given without branch, the highest tag is used.
# Returns on space separated string, e.g.:
#   "5.4.0-alpha1" -> "5.4.0-alpha1"
#   "52"           -> "5.2.6"
#   "310"          -> "3.10.12"
#   "60"           -> "6.0-dev"
#   "b54"          -> "b5.4-dev"
#
function fullName() {
  local name="$1" tag full_name branch slot

  if [[ -z "${name}" ]]; then
    error "fullName(): missing version"
    return
  fi

  # Additional instance with slot prefix, keep the prefix, e.g. "b54" -> "b5.4-dev"
  slot=$(instanceSlot "${name}")
  if [ "${slot}" -gt 0 ]; then
    echo "${JBT_INSTANCE_SLOTS[slot]}$(fullName "$(withoutSlot "${name}")")"
    return
  fi

  # 1. It is already a tag name
  for tag in "${JBT_ALL_USABLE_TAGS[@]}"; do
    if [[ "${name}" == "${tag}" ]]; then
      echo "${name}"
      return
    fi
  done

  # 2. Current branch abbreviation, eg. "60" -> branch "6.0-dev"
  if [[ "${name}" =~ ^[0-9]{2}$ ]]; then
    # Two digits branch? e.g. "44" -> "4.4-dev"
    full_name="$(echo "${name}" | sed -E 's/([0-9])([0-9])/\1.\2-dev/')"
    for branch in "${JBT_ALL_USED_BRANCHES[@]}"; do
      if [[ "${branch}" == "${full_name}" ]]; then
        echo "${full_name}"
        return
      fi
    done
  fi

  # 3. major minor, e.g. "310" -> highest tag "3.10.12"
  for tag in "${JBT_HIGHEST_MINOR_TAGS[@]}"; do
    major_minor=$(echo "${tag}" | sed -E 's/^([0-9]+)\.([0-9]+)\..*/\1\2/')
    if [[ "${major_minor}" = "${name}" ]]; then
      echo "${tag}"
      return
    fi
  done

  # 4. Take the original, e.g. "5.3.1"
  echo "${name}"
}

# Returns major and minor number from version, used as instance name, keeping an optional slot prefix.
# An instance name is returned unchanged.
# e.g. getMajorMinor "5.2.0-beta3" -> '52'
# e.g. getMajorMinor "3.10.12" -> '310'
# e.g. getMajorMinor "b5.4.0-rc1" -> 'b54'
# e.g. getMajorMinor "b54" -> 'b54'
#
function getMajorMinor() {
  if [[ -z "$1" ]]; then
    error "getMajorMinor(): missing version"
    return 1
  else
    echo "${1}" | sed -E "s/^(${JBT_INSTANCE_SLOT_LETTERS}?)([0-9]+)\.([0-9]+).*/\1\2\3/"
  fi
}

# Returns the internal database option value for a given database variant.
# e.g. dbTypeForVariant "mysql" -> "mysql"
# e.g. dbTypeForVariant "mariadbi" -> "mysqli"
#
function dbTypeForVariant() {
  local variant=$1
  for i in "${!JBT_DB_VARIANTS[@]}"; do
    if [ "${JBT_DB_VARIANTS[$i]}" = "$variant" ]; then
      echo "${JBT_DB_TYPES[$i]}"
      return
    fi
  done
  error "No database type found for '$1' database variant."
}

# Returns the database host for a given database variant.
# e.g. dbHostForVariant "mysql" -> "jbt-mysql"
#
function dbHostForVariant() {
  local variant=$1
  for i in "${!JBT_DB_VARIANTS[@]}"; do
    if [ "${JBT_DB_VARIANTS[$i]}" = "$variant" ]; then
      echo "${JBT_DB_HOSTS[$i]}"
      return
    fi
  done
  error "No database host found for '$1' database variant."
}

# Returns the database Unix socket path for a given database variant.
# e.g. dbSocketForVariant "mysql" -> "unix:/var/run/mysql-socket/mysqld.sock"
#
function dbSocketForVariant() {
  local variant=$1
  for i in "${!JBT_DB_VARIANTS[@]}"; do
    if [ "${JBT_DB_VARIANTS[$i]}" = "$variant" ]; then
      echo "unix:/var/run/${JBT_DB_SOCKETS[$i]}"
      return
    fi
  done
  error "No database Unix socket found for '$1' database variant."
}

# Returns the host.docker.internal mapped database port for a given database variant.
# e.g. dbPortForVariant "mysql" -> "7011"
#
function dbPortForVariant() {
  local variant=$1
  for i in "${!JBT_DB_VARIANTS[@]}"; do
    if [ "${JBT_DB_VARIANTS[$i]}" = "$variant" ]; then
      echo "${JBT_DB_PORTS[$i]}"
      return
    fi
  done
  error "No database port found for '$1' database variant."
}

# Returns database variants for help text, using "postgres" as the preferred PostgreSQL name.
#
function databaseVariantsForHelp() {
  local variant variants=()

  for variant in "${JBT_DB_VARIANTS[@]}"; do
    if [[ "${variant}" == "pgsql" ]]; then
      variants+=("postgres")
    else
      variants+=("${variant}")
    fi
  done

  echo "${variants[*]}"
}

# Returns the canonical database variant.
# Ignores uppercase and lowercase.
# e.g. canonicalDatabaseVariant "PostgreSQL" -> "pgsql"
#
function canonicalDatabaseVariant() {
  local variant
  variant="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"

  case "${variant}" in
    mysqli|mysql|mariadbi|mariadb)
      printf '%s\n' "${variant}"
      ;;
    postgres|postgresql|pg|pgsql)
      printf '%s\n' "pgsql"
      ;;
    *)
      return 1
      ;;
  esac
}

# Check if the given argument is a valid database variant.
# e.g. isValidVariant "Ingres" -> 1
#
function isValidVariant() {
  canonicalDatabaseVariant "$1" >/dev/null
}

# Adjust 'configuration.php' for JBT, e.g. set 'tEstValue' as the secret.
# As Joomla System Tests do in 'tests/System/integration/install/Installation.cy.js'.
# Required after running
#   - JBT's Joomla installation,
#   - joomla-cypress Joomla installation tests or
#   - system tests in using install/Installation.cy.js (where smtpport is overwritten)
#
function adjustJoomlaConfigurationForJBT() {
  local instance="$1"

  if [ -f "joomla-${instance}/configuration.php" ]; then
    if ! grep -q 'tEstValue' "joomla-${instance}/configuration.php" || \
       ! grep -q 'smtpport = 7025' "joomla-${instance}/configuration.php"; then

      log "jbt-${instance} – Adopt configuration.php for JBT"

      # Since we get an access error when changing the ownership, even as root user,
      # we create configuration.php.new and rename it.
      docker exec "jbt-${instance}" bash -c "sed \
        -e \"s|\(public .secret =\).*|\1 'tEstValue';|\" \
        -e \"s|\(public .mailonline =\).*|\1 true;|\" \
        -e \"s|\(public .mailer =\).*|\1 'smtp';|\" \
        -e \"s|\(public .smtphost =\).*|\1 'host.docker.internal';|\" \
        -e \"s|\(public .smtpport =\).*|\1 7025;|\" \
        configuration.php > configuration.php.new && \
        mv configuration.php.new configuration.php && \
        chown www-data:www-data configuration.php && \
        chmod 0444 configuration.php"
    fi
  else
    log "jbt-${instance} – There is no file 'joomla-${instance}/configuration.php'"
    # Next step should be Joomla installation
  fi
}

# Enable Joomla logging and debug
#
function configureJoomlaDebugAndLog() {
  local instance="$1"

  log "jbt-${instance} – Configure Joomla with 'Debug System' and 'Log Almost Everything' (but not 'Log Deprecated API')"
  docker exec "jbt-${instance}" bash -c "cd /var/www/html && sed \
    -e 's/\$debug = .*/\$debug = true;/' \
    -e 's/\$log_everything = .*/\$log_everything = 1;/' \
    configuration.php > configuration.php.tmp && \
    mv configuration.php.tmp configuration.php"
  # Not configure Joomla 'Log Deprecated API' as running System Tests 5.4 in Sep 2025 with 574 tests results
  # in over one million log entries respective nearly 300 MB log file size.
  # log "jbt-${instance} – Configure Joomla with 'Debug System', 'Log Almost Everything' and 'Log Deprecated API'"
  # -e 's/\$log_deprecated = .*/\$log_deprecated = 1;/' \

  applyDebugPluginWorkaround "${instance}"
}

# Workaround for Joomla 6.1+ issue https://github.com/joomla/joomla-cms/issues/47596
#
# With PHP 8.4+ the 'System - Debug' plugin is a lazy proxy. If 'onAfterDisconnect' is the first event
# (e.g. session regeneration on login with database session handler), it removes the database query monitor
# before the first property access runs the constructor, which then captures null. Results in CRITICAL log
# entry "QueryCollector::__construct(): Argument #2 ($queryMonitor) must be of type DebugMonitor, null given".
# We insert one marked line to access a property before the monitor is removed.
# The line is reverted before 'git pull' and PR merges to keep the Git working tree clean for Git.
#
JBT_DEBUG_PLUGIN_MARKER="// JBT workaround joomla/joomla-cms#47596"

function applyDebugPluginWorkaround() {
  local instance="$1"
  local file="joomla-${instance}/plugins/system/debug/src/Extension/Debug.php"
  local provider="joomla-${instance}/plugins/system/debug/services/provider.php"

  # Only needed for the lazy proxy plugin (Joomla 6.1+), not yet applied, and old code still present
  if [ ! -f "${file}" ] || ! grep -q 'lazy(Debug::class' "${provider}" 2>/dev/null ||
     grep -qF "${JBT_DEBUG_PLUGIN_MARKER}" "${file}" ||
     ! grep -qxF "        \$db->setMonitor(null);" "${file}"; then
    return 0
  fi
  warning "jbt-${instance} – Applying workaround for Debug plugin issue joomla/joomla-cms#47596"
  awk -v marker="${JBT_DEBUG_PLUGIN_MARKER}" '
    /^        \$db->setMonitor\(null\);$/ { print "        $this->queryMonitor; " marker }
    { print }' "${file}" > "${JBT_TMP_FILE}" && cp "${JBT_TMP_FILE}" "${file}"
}

function revertDebugPluginWorkaround() {
  local instance="$1"
  local file="joomla-${instance}/plugins/system/debug/src/Extension/Debug.php"

  if [ -f "${file}" ] && grep -qF "${JBT_DEBUG_PLUGIN_MARKER}" "${file}"; then
    warning "jbt-${instance} – Reverting workaround for Debug plugin issue joomla/joomla-cms#47596"
    grep -vF "${JBT_DEBUG_PLUGIN_MARKER}" "${file}" > "${JBT_TMP_FILE}" && cp "${JBT_TMP_FILE}" "${file}"
  fi
}

# Deletes a service entry in a Docker compose file.
# Silently ignores if the service does not exist.
# 1st argument is service name, e.g. "5.4-dev"
# 2nd argument is composer file name
#
deleteService() {
  local svc="$1" file="$2"

  awk -v svc="${svc}" '
    BEGIN { del = 0 }
    $0 ~ "^  " svc ":[[:space:]]*$" { del = 1; next }
    del && $0 ~ /^(  [^[:space:]]+:[[:space:]]*$|[^[:space:]])/ { del = 0 }
    !del
  ' "${file}" > "${JBT_TMP_FILE}" || {
    error "${svc} – delete_service(): awk failed!"
    exit 1
  }
  mv "${JBT_TMP_FILE}" "${file}" || {
    error "${svc} – delete_service(): mv failed!"
    exit 1
  }
}

# Append a web server entry to Docker compose file, if not already existing
# 1st argument is e.g. "5.2-dev", "4.4.1-alpha4", "b5.4.8" or an instance name like "b54"
# 2nd argument is PHP version, e.g. "php8.5" or "highest"
# 3rd argument is Docker compose file name
#
function appendWebServer() {
  local version="$1" php_version="$2" file="$3" instance din
  instance=$(getMajorMinor "${version}")
  din=$(dockerImageName "${version}" "${php_version}")

  # With colon, as 'jbt-54' is also the beginning of e.g. 'jbt-540'
  if grep -q "^  jbt-${instance}:" "${file}"; then
    log "jbt-${instance} – An entry already exists in Docker compose; leave it unmodified"
  else
    # Add Joomla web server entry, e.g. for b54 with HTTP port 7254, HTTPS port 7354,
    # IPv4 address 10.1.0.54 and IPv6 address fd00::1:54
    log "jbt-${instance} – Adding a Docker compose entry using the '${din}' image"
    sed -e '/^#/d' \
        -e "s/JBT_INSTANCE/${instance}/g" \
        -e "s/JBT_IMAGE/${din}/g" \
        -e "s/JBT_HTTP_PORT/$(instanceHttpPort "${instance}")/g" \
        -e "s/JBT_HTTPS_PORT/$(instanceHttpsPort "${instance}")/g" \
        -e "s/JBT_IPV4/$(instanceIPv4 "${instance}")/g" \
        -e "s/JBT_IPV6/$(instanceIPv6 "${instance}")/g" 'configs/docker-compose.joomla.yml' >> "${file}"
  fi
}

# Create 'docker-compose.yml' file with one or multiple web servers.
# 1st argument is e.g. "5.2-dev" or "4.4.1-alpha4 5.1.0" or "5.4-dev b5.4.8"
# 2nd argument e.g. "php8.5" or "highest"
# 3rd optional argument is "recreate", which replaces or inserts the web server container.
#
function createDockerComposeFile() {
  local php_version="$2" working="$3" instance

  # Declare all local variables to prevent SC2155 - Declare and assign separately to avoid masking return values.
  local version versions=() din
  # shellcheck disable=SC2162 # Not set -r as 2nd option as it will not work for old Bashes and there are no backslashes here
  read -a versions <<< "$(echo "$1" | tr ' ' '\n' | sort -n | tr '\n' ' ')"

  if [ "${working}" = "recreate" ]; then
    # Cut named volumes, they are added always in the end.
    csplit 'docker-compose.yml' '/^volumes:/'
    for version in "${versions[@]}"; do
      instance=$(getMajorMinor "${version}")
      deleteService "jbt-${instance}" "xx00"
      appendWebServer "${version}" "${php_version}" xx00
    done
    cat xx00 xx01 > docker-compose.yml && rm xx00 xx01
  else
    sed -e "s/JBT_INSTALLATION_CYPRESS_VERSION/${JBT_INSTALLATION_CYPRESS_VERSION}/" \
           'configs/docker-compose.base.yml'  > 'docker-compose.yml'
    for version in "${versions[@]}"; do
      appendWebServer "${version}" "${php_version}" 'docker-compose.yml'
    done

    # Add named volumes definition.
    sed -e '/^#/d' 'configs/docker-compose.end.yml' >> 'docker-compose.yml'
  fi

}

# Returns existing Docker image name for given Joomla and PHP version.
#   e.g. dockerImageName "4.4-dev" "php8.1" -> "php:8.1-apache"
#   e.g. dockerImageName "3.9" "highest" -> "php:7.4-apache"
#   e.g. dockerImageName "b54" "highest" -> "php:8.5-apache"
#   exceptions/restrictions:
#   - Docker images starting with Joomla 3.4 (but as with not working npm we start with >= 3.9)
#
function dockerImageName() {
  local major_minor php_to_use php_version="$2"
  major_minor=$(instanceMajorMinor "$1")

  if [ -z "${php_version}" ] || [ "${php_version}" = "highest" ]; then
    for i in "${!JBT_JOOMLA_VERSIONS[@]}"; do
      if [ "${JBT_JOOMLA_VERSIONS[$i]}" = "${major_minor}" ]; then
        php_to_use="php:${JBT_PHP_VERSIONS[$i]}"
      fi
    done
    if [ -z "${php_to_use}" ]; then
      # Oops Joomla version not found, new release? Use default:
      php_to_use="php:8.4"
    fi
  else
    # e.g. from "php8.1" to "php:8.1"
    php_to_use="php:${php_version#php}"
  fi

  echo "${php_to_use}-apache"
}

# Force recreate Docker image if a newer version is pulled (e.g. for PHP8.5-rc or pgadmin)
#   e.g. updateContainerNeeded 54 php:8.4-apache jbt-54
#   e.g. updateContainerNeeded 54 dpage/pgadmin4:latest pgadmin
#
function recreateContainersWhenNecessary() {
  local instance="$1" din="$2" service="$3" old_digest new_digest

  # Get currently cached digest (if any)
  old_digest="$(docker image inspect --format='{{index .RepoDigests 0}}' "${din}" 2>/dev/null || true)"

  log "jbt-${instance} – Pulling ${din} (manual prepare update)"
  docker pull "${din}"

  # Get digest after pull
  new_digest="$(docker image inspect --format='{{index .RepoDigests 0}}' "${din}" 2>/dev/null || true)"

  if [ -z "${new_digest}" ]; then
    error "jbt-${instance} – ERROR: image '${din}' not present after pull"
    exit 1
  fi

  log "jbt-${instance} – Starting Docker container"

  if [ "${old_digest}" = "${new_digest}" ]; then
    log "jbt-${instance} – Image '${din}' unchanged; skipping recreate"
    docker compose up -d "${service}"
  else
    log "jbt-${instance} – Image '${din}' changed; recreating container"
    docker compose up -d --no-deps --force-recreate --remove-orphans --wait "${service}"
  fi
}

# Retrieve the installed Joomla major and minor version from the `libraries/src/Version.php` file in the specified branch directory.
# e.g. getJoomlaVersion "joomla-51" -> "51", getJoomlaVersion "joomla-310" -> "310"
#
function getJoomlaVersion() {
  local versions_file="$1/libraries/src/Version.php"

  if [ ! -f "${versions_file}" ]; then
    error "There is no file \"${versions_file}\"."
  fi

  # from file content:
  #     public const MAJOR_VERSION = 5;
  #     public const MINOR_VERSION = 1;
  version=$(grep -E 'const MAJOR_VERSION|const MINOR_VERSION' "${versions_file}" | sed -e 's/.*= //' | tr -d ';\n')

  # One or more digits (e.g. 51 or 310)
  if [[ ! ${version} =~ ^[0-9]+$ ]]; then
    error "Could not find Joomla major and minor number in file \"${versions_file}\"."
  fi

  echo "${version}"
}

# Check if a test name is valid.
# e.g. isValidTestName "system" "php-cs-fixer" "phpcs" "system"
#
isValidTestName() {
  local test="$1"
  shift                  # First argument is eaten as the test name
  local all_tests=("$@") # Remaining arguments are the ALL_TESTS array

  for valid_test in "${all_tests[@]}"; do
    if [[ "${test}" == "${valid_test}" ]]; then
      return 0 # Yes, test name is valid
    fi
  done
  return 1 # No
}

# The Cypress custom command installJoomlaMultilingualSite() deletes the Joomla installation folder.
# Restore the saved installation folder and set ownership to www-data:www-data.
#
restoreInstallationFolder() {
  local instance="$1"

  if [ ! -d "joomla-${instance}/installation" ]; then
    if [ -d "installation/joomla-${instance}/installation" ]; then
      log "jbt-${instance} – Restoring 'joomla-${instance}/installation' directory"
      cp -R "installation/joomla-${instance}/installation" "joomla-${instance}/installation" 2>/dev/null ||
        sudo cp -R "installation/joomla-${instance}/installation" "joomla-${instance}/installation"
      if [ -f "joomla-${instance}/package.json" ]; then
        log "jbt-${instance} – Running npm clean install"
        docker exec "jbt-${instance}" bash -c 'cd /var/www/html && npm ci'
      fi
      # Restored files are owned by root and next time installJoomlaMultilingualSite() will fail deleting them.
      docker exec "jbt-${instance}" bash -c 'chown -R www-data:www-data /var/www/html >/dev/null 2>&1 || true &' &
    else
      error "jbt-${instance} – Missing 'joomla-${instance}/installation' directory"
      # Proceed in the hope that it will not be needed
    fi
  fi
}

# Return script running time e.g. as "17 seconds" or as "3:18".
#
runningTime() {
  # Record the actual time in seconds since 1.1.1970
  actual_time=$(date +%s)

  # Calculate the elapsed time in minutes and seconds
  elapsed_time=$((actual_time - start_time))
  minutes=$((elapsed_time / 60))
  seconds=$((elapsed_time % 60))

  # Having seconds also formatted with a leading zero
  formatted_seconds=$(printf "%02d" ${seconds})

  # Human readable output
  if [ ${minutes} -gt 0 ]; then
    echo "${minutes}:${formatted_seconds}"
  else
    if [ ${seconds} -eq 1 ]; then
      echo "1 second"
    else
      echo "${seconds} seconds"
    fi
  fi
}

# Get random quote from api.zitat-service.de like Joomla module 'zitat-servive.de'
# https://extensions.joomla.org/extension/news-display/quotes/zitat-service-de/
#
# Sample with author and one more without:
# A day without a smile is a wasted day. Charlie Chaplin
# Shoot for the moon. Even if you miss, you'll land among the stars.
#
# Can be disable by env var JBT_SHOW_QUOTE=false
#
function random_quote() {

  if [ "${JBT_SHOW_QUOTE:-}" = "false" ] || [ "${JBT_SHOW_QUOTE:-}" = "0" ]; then
    return 0
  fi

  # Check the LANG environment variable
  lang_code=$(echo "${LANG:-}" | cut -c1-2 | tr '[:upper:]' '[:lower:]')

  # Use one of the supported languages or default to English
  case "${lang_code}" in
  de | es | ja | uk)
    language=${lang_code}
    ;;
  *)
    language="en"
    ;;
  esac

  # Fetch JSON from the quote API
  json=$(curl -s "https://api.zitat-service.de/v1/quote?language=${language}" || true)

  # Extract the quote
  # Sometimes \r and \n are included and deleted respective replaced
  quote=$(echo "${json}" | sed -n 's/.*"quote":"\([^"]*\)".*/\1/p' | sed 's/\\r//g' | sed 's/\\n/ /g')

  # Extract the author's name
  author=$(echo "${json}" | sed -n 's/.*"authorName":"\([^"]*\)".*/\1/p')
  authorID=$(echo "${json}" | sed -n 's/.*"authorId":\([0-9]*\).*/\1/p')

  # If we are offline, we have no quote :(
  if [ "${quote}" != "" ]; then
    # Print the author only if it's not "Unknown" with authorID 0
    if [ "${authorID}" != "0" ]; then
      printf "\\n    \"%s\", %s\\n \\n" "${quote}" "${author}"
    else
      printf "\\n    \"%s\"\\n \\n" "${quote}"
    fi
  fi
}

# Use ANSI escape sequences to colorize JBT log messages to differentiate them from others.
#
JBT_UNDERLINE="\033[4m"
JBT_GREEN_BG="\033[42m"
JBT_ORANGE="\033[38;5;130m"
JBT_RED="\033[0;31m"
JBT_BOLD="\033[1m"
JBT_RESET="\033[0m"

# Is the 'NO_COLOR' environment variable set and non-empty?
if [ -n "${NO_COLOR:-}" ]; then
  # Do not use color for log messages.
  JBT_UNDERLINE=""
  JBT_GREEN_BG=""
  JBT_ORANGE=""
  JBT_RED=""
  JBT_BOLD=""
  JBT_RESET=""
fi

# Log message with date and time in bold and green background on stdout.
#
# If '>>>' or '<<<' is provided as the first argument, it will replace second '***'' marker.
# The remaining arguments are treated as the log message.
#
log() {
  # Default second marker is '***''.
  local marker='***'
  # Check if the first argument is the starting or the ending marker.
  if [[ "$1" == '>>>' || "$1" == '<<<' ]]; then
    marker="$1"
    shift  # Argument is eaten as marker.
  fi

  # -e enables backslash escapes
  echo -e "${JBT_GREEN_BG}${JBT_BOLD}*** $(date '+%y%m%d %H:%M:%S') ${marker} $*${JBT_RESET}"
}

# Warning message with date and time in bold and orange on stderr.
#
warning() {
  # -e enables backslash escapes
  echo -e "${JBT_ORANGE}${JBT_BOLD}*** $(date '+%y%m%d %H:%M:%S') WRN $*${JBT_RESET}" >&2
}

# Error message with date and time in bold and dark red on stderr.
#
# If '<<<' is provided as the first argument, it will replace second '***'' marker.
# The remaining arguments are treated as the log message.
#
error() {
  # Default second marker is '***''.
  local marker='ERR'
  # Check if the first argument is the the ending marker.
  if [[ "$1" == '<<<' ]]; then
    marker="$1"
    shift  # Argument is eaten as marker.
  fi

  # -e enables backslash escapes
  echo -e "${JBT_RED}${JBT_BOLD}*** $(date '+%y%m%d %H:%M:%S') ${marker} $*${JBT_RESET}" >&2
}

# Output in bold and underlined.
#
header() {
  echo -e "${JBT_UNDERLINE}${JBT_BOLD}$*${JBT_RESET}"
}

# Output in red.
#
red() {
  echo -e "${JBT_RED}$*${JBT_RESET}"
}

# Remove the temporary files.
#
cleanupTemporaryFiles() {
  rm -rf "${JBT_TMP_FILE}" "${JBT_TMP_FILE}.db-count"
}

# With -e set, the script exits immediately on command failure.
# Show a red error message with the script name and line number.
#
errorHandler() {
  # With -E the ERR trap is also inherited by subshells, e.g. "$(cmd)" or pipeline parts.
  # Ignore it there, the parent shell decides with its own exit status check.
  if [ "${BASH_SUBSHELL}" -gt 0 ]; then
    return 0
  fi
  error "An error occurred, probably in script '$(basename "$0")' in line $1."
  error '<<<' "Script '$(basename "$0")' failed after $(runningTime)."
  trap - EXIT
  cleanupTemporaryFiles
  exit 1
}
trap 'errorHandler ${LINENO}' ERR

# This is the end.
#
theEnd() {
  # Preserve the original exit status
  local exit_status=$?

  # Clean up temporary files created by database counting feature
  cleanupTemporaryFiles

  if [ ${exit_status} -ne 0 ]; then
    error "'$0' failed after $(runningTime)."
  else
    log "<<<" "'$0' finished in $(runningTime)"
  fi
}
trap theEnd EXIT

# No, every end is a new beginning :)
#
log ">>>" "'$0${*:+ $*}' started"

# Instance is JBT version < 2.0.0 created and we are not running 'scripts/clean'?
if [ -f "docker-compose.yml" ] && [ "$(basename "$0")" != "clean.sh" ] && grep -q "jbt_cypress" "docker-compose.yml"; then
    error "Installation < 2.0.0 found, hostnames changed. You need first to run 'scripts/create'."
    # Give only warning, don't stop as we may running 'scripts/create'
elif [ -n "$(find . -maxdepth 1 -type d -name "branch_*")" ] && [ "$(basename "$0")" != "clean.sh" ]; then
    # Instance is JBT version < 2.0.8. created and we are not running 'scripts/clean'
    error "Installation < 2.0.8 found, branch directory names changed. You need first to run 'scripts/create'."
    # Give only warning, don't stop as we may running 'scripts/create'
fi
