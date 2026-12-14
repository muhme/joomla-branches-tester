#!/bin/bash
#
# test.sh - Runs tests on one, multiple, or all branches, e.g.
#   scripts/test
#   scripts/test system novnc firefox
#   scripts/test 44 lint:testjs
#   scripts/test 52 53 system edge site/components/com_contact/Categories.cy.js
#   scripts/test system 'tests/System/integration/site/**/*.cy.{js,jsx,ts,tsx}'
#   ELECTRON_ENABLE_LOGGING=1 scripts/test system
#
# Distributed under the GNU General Public License version 2 or later
# Copyright (c) 2024 - 2026 Heiko Lübbe and contributors
# https://github.com/muhme/joomla-branches-tester

# Change into the JBT directory, as all paths are relative to it. This allows calls from any directory.
if ! CDPATH='' cd "$(dirname "$0")/.." || [[ ! -f "scripts/helper.sh" ]]; then
  echo "Please run me as 'scripts/test'. Thank you for your cooperation! :)"
  exit 1
fi

source scripts/helper.sh
# test script counts errors by own and should not stop on command failures,
# therefore the uniform error handling from helper.sh is switched off again
set +eE +o pipefail
trap - ERR

function help {
  echo "
    test – Runs tests on one, multiple or all installed Joomla instances.
           The optional Joomla version can be one or more of: ${allInstalledInstances[*]} (default is all).
           The optional 'novnc' argument sets DISPLAY to jbt-novnc:0 (default is headless).
           Optional browser can be 'chrome', 'chromium', 'edge' or 'firefox' (default is 'electron').
           Specify an optional kind of test from: ${ALL_TESTS[*]}
           (defaults to ${ALL_JOOMLA_TESTS[*]}).
           Optional test spec file pattern for Cypress tests (defaults to all, but for 'system' without the installation step).
           The optional 'count' argument (only valid with System Tests) counts database objects before and after tests.
           The optional argument 'help' displays this page. For full details see https://bit.ly/JBT--README.
    $(random_quote)"
}

# shellcheck disable=SC2207 # There are no spaces in version numbers
allInstalledInstances=($(getAllInstalledInstances))

ALL_JOOMLA_TESTS=("php-cs-fixer" "phpcs" "phpstan" "unit" "lint:css" "lint:js" "lint:testjs" "system")
ALL_TESTS=("${ALL_JOOMLA_TESTS[@]}" "joomla-cypress")
testsToRun=()
novnc=false
browser=""
count_db=false
instancesToTest=()
while [ $# -ge 1 ]; do
  if [[ "$1" =~ ^(help|-h|--h|-help|--help|-\?)$ ]]; then
    help
    exit 0
  elif [ -d "joomla-$1" ]; then
    instancesToTest+=("$1")
    shift # Argument is eaten as one version number.
  elif [ "$1" = "novnc" ]; then
    novnc=true
    shift # Argument is eaten as using NoVNC.
  elif [ "$1" = "count" ]; then
    count_db=true
    shift # Argument is eaten as database counting flag.
  elif [[ "$1" =~ ^(chromium|chrome|edge|firefox|electron)$ ]]; then
    browser="--browser $1"
    shift # Argument is eaten as browser to use.
  elif isValidTestName "$1" "${ALL_TESTS[@]}"; then
    testsToRun+=("$1")
    shift # Argument is eaten as test name.
  # Check argument contains at least one slash to prevent typos, to be taken as the test pattern.
  elif [[ "$1" == */* ]]; then
    spec_argument="$1"
    shift # Argument is eaten as test spec pattern.
  else
    help
    error "Argument '$1' is not valid."
    exit 1
  fi
done

# If no version was given, use all.
if [ ${#instancesToTest[@]} -eq 0 ]; then
  instancesToTest=("${allInstalledInstances[@]}")
fi

if [ ${#testsToRun[@]} -gt 1 ]; then
  for test in "${testsToRun[@]}"; do
    if [ "${test}" = "joomla-cypress" ]; then
      error "The 'joomla-cypress' test cannot be combined with other tests."
      exit 1
    fi
  done
fi

# If no test name was given, use all.
if [ ${#testsToRun[@]} -eq 0 ]; then
  testsToRun=("${ALL_JOOMLA_TESTS[@]}")
fi

# Validate count argument - only valid with system tests
if [ "${count_db}" = true ]; then
  if ! isValidTestName "system" "${testsToRun[@]}"; then
    error "The 'count' argument is only valid with System Tests."
    exit 1
  fi
  # Source database counting script
  JBT_INTERNAL=42 source scripts/database-count.sh
fi

# Pass through the environment variable to show 'console.log()' messages
electron_enable_logging_env=""
if [ "${ELECTRON_ENABLE_LOGGING}" == "1" ]; then
  electron_enable_logging_env="ELECTRON_ENABLE_LOGGING=1"
fi

overallFailed=0
overallSkipped=0
overallSuccessful=0

for instance in "${instancesToTest[@]}"; do

  # Joomla major and minor version number for version-dependent decisions, e.g. 54 for b54
  major_minor=$(instanceMajorMinor "${instance}")

  failed=0
  skipped=0
  successful=0

  for actualTest in "${testsToRun[@]}"; do

    if [ "${actualTest}" = "php-cs-fixer" ]; then
      if ((major_minor == 310 || major_minor < 44)); then
        # In Finder.php line 592: The "/var/www/html/installation" directory does not exist.
        log "jbt-${instance} < 44 Skipping PHP Coding Standards Fixer – php-cs-fixer"
        skipped=$((skipped + 1))
        overallSkipped=$((overallSkipped + 1))
        continue
      fi
      log "jbt-${instance} – Initiating PHP Coding Standards Fixer – php-cs-fixer"
      # 1st To prevent failure, we fix the auto-generated file before
      docker exec "jbt-${instance}" bash -c \
        'file="administrator/cache/autoload_psr4.php"; [ -f "${file}" ] && PHP_CS_FIXER_IGNORE_ENV=true libraries/vendor/bin/php-cs-fixer fix "${file}"' || true
      # 2nd Ignore Joomla Patch Tester
      insert_file="joomla-${instance}/.php-cs-fixer.dist.php"
      insert_line="    ->notPath('/com_patchtester/')"
      if [ -d "joomla-${instance}/administrator/components/com_patchtester" ] &&
        [ -f "${insert_file}" ] && ! grep -qF "${insert_line}" "${insert_file}"; then
        log "jbt-${instance} – Patch Tester installation found, excluding from PHP-CS-Fixer"
        # file is owned by 'www-data' user on Linux
        chmod 666 "${insert_file}" 2>/dev/null || sudo chmod 666 "${insert_file}"
        csplit "${insert_file}" "/->notPath('/" &&
          cat xx00 >"${insert_file}" &&
          echo "${insert_line}" >>"${insert_file}" &&
          cat xx01 >>"${insert_file}" &&
          rm xx00 xx01
      fi
      if docker exec "jbt-${instance}" bash -c "PHP_CS_FIXER_IGNORE_ENV=true libraries/vendor/bin/php-cs-fixer fix -vvv --dry-run --diff"; then
        # Don't use ((successful++)) as it returns 1 and the script fails with -e on Windows WSL Ubuntu
        successful=$((successful + 1))
        overallSuccessful=$((overallSuccessful + 1))
        log "jbt-${instance} – php-cs-fixer passed successfully"
      else
        failed=$((failed + 1))
        overallFailed=$((overallFailed + 1))
        error "jbt-${instance} – php-cs-fixer failed."
      fi
    fi

    if [ "${actualTest}" = "phpcs" ]; then
      if ((major_minor == 310 || major_minor < 42)); then
        # ERROR: the "ruleset.xml" coding standard is not installed.
        log "jbt-${instance} < 42 Skipping PHP Coding Sniffer – phpcs"
        skipped=$((skipped + 1))
        overallSkipped=$((overallSkipped + 1))
        continue
      fi
      log "jbt-${instance} – Initiating PHP Coding Sniffer – phpcs"
      # Ignore errors from Joomla Patch Tester if installed
      insert_file="joomla-${instance}/ruleset.xml"
      insert_line='    <exclude-pattern type="relative">^administrator/components/com_patchtester/*</exclude-pattern>'
      if [ -d "joomla-${instance}/administrator/components/com_patchtester" ] &&
         [ -f "${insert_file}" ] && ! grep -qF "${insert_line}" "${insert_file}"; then
        csplit "${insert_file}" "/<exclude-pattern /" &&
          cat xx00 >"${insert_file}" &&
          echo "${insert_line}" >>"${insert_file}" &&
          cat xx01 >>"${insert_file}" &&
          rm xx00 xx01
      fi
      if docker exec "jbt-${instance}" bash -c "libraries/vendor/bin/phpcs --extensions=php -p --standard=ruleset.xml ."; then
        successful=$((successful + 1))
        overallSuccessful=$((overallSuccessful + 1))
        log "jbt-${instance} – phpcs passed successfully"
      else
        failed=$((failed + 1))
        overallFailed=$((overallFailed + 1))
        error "jbt-${instance} – phpcs failed."
      fi
    fi

    if [ "${actualTest}" = "phpstan" ]; then
      if [ ! -f "joomla-${instance}/phpstan.neon" ]; then
        # 'phpstan.neon' configuration file was introduced in Joomla 5.2
        log "jbt-${instance} Missing 'phpstan.neon' file – skipping PHPStan"
        skipped=$((skipped + 1))
        overallSkipped=$((overallSkipped + 1))
        continue
      fi
      if [ ! -d "joomla-${instance}/installation" ]; then
        # e.g. after patch level update from web
        log "jbt-${instance} Missing 'installation' directory – skipping PHPStan"
        skipped=$((skipped + 1))
        overallSkipped=$((overallSkipped + 1))
        continue
      fi
      # Ignore errors from Joomla Patch Tester, if installed
      insert_file="joomla-${instance}/phpstan.neon"
      insert_line=$'\t'$'\t'"- administrator/components/com_patchtester"
      if [ -d "joomla-${instance}/administrator/components/com_patchtester" ] &&
         [ -f "${insert_file}" ] && ! grep -qF "${insert_line}" "${insert_file}"; then
        # It's not ideal to modify the Git-managed file ‘phpstan.neon’, but there is no way to ignore additional paths
        # via the command line, and we want to prevent PHPStan from failing due to Joomla Patch Tester errors.
        log "jbt-${instance} – Patch Tester installation found, excluding from PHPStan"
        csplit "${insert_file}" '/[[:blank:]]excludePaths:/+1' &&
          cat xx00 >"${insert_file}" &&
          echo "${insert_line}" >>"${insert_file}" &&
          cat xx01 >>"${insert_file}" &&
          rm xx00 xx01
      fi
      if docker exec "jbt-${instance}" bash -c "libraries/vendor/bin/phpstan --error-format=github"; then
        successful=$((successful + 1))
        overallSuccessful=$((overallSuccessful + 1))
        log "jbt-${instance} – phpstan passed successfully"
      else
        failed=$((failed + 1))
        overallFailed=$((overallFailed + 1))
        error "jbt-${instance} – phpstan failed"
      fi
    fi

    # TODO phan

    if [ "${actualTest}" = "unit" ]; then
      if ((major_minor == 310 || major_minor < 42)); then
        # No tests executed! /  PHP Fatal error:  Uncaught Error: Call to undefined function
        log "jbt-${instance} < 42 Skipping PHP Testsuite Unit – unit"
        skipped=$((skipped + 1))
        overallSkipped=$((overallSkipped + 1))
        continue
      fi
      log "jbt-${instance} – Initiating PHP Testsuite Unit – unit"
      if docker exec "jbt-${instance}" bash -c "libraries/vendor/bin/phpunit --testsuite Unit"; then
        successful=$((successful + 1))
        overallSuccessful=$((overallSuccessful + 1))
        log "jbt-${instance} – unit passed successfully"
      else
        failed=$((failed + 1))
        overallFailed=$((overallFailed + 1))
        error "jbt-${instance} – unit failed."
      fi
    fi

    # TODO ?needs? LDAP
    # if [ "$actualTest" = "integration" ]; then
    #   log "jbt-${instance} – Initiating PHP Unit Testsuite Integration – integration"
    #   docker exec "jbt-${instance}" bash -c "libraries/vendor/bin/phpunit --testsuite Integration"
    #   if [ $? -eq 0 ]; then
    #     successful=$((successful + 1))
    #     overallSuccessful=$((overallSuccessful + 1))
    #     log "jbt-${instance} – integration passed successfully"
    #   else
    #     failed=$((failed + 1))
    #     overallFailed=$((overallFailed + 1))
    #     error "jbt-${instance} – integration failed."
    #   fi
    # fi

    # TODO integration-pg

    for lint in "css" "js" "testjs"; do
      if [ "$actualTest" = "lint:${lint}" ]; then
        if [[ "${major_minor}" -eq 310 || "${major_minor}" -lt 40 ||
              ("${actualTest}" == "lint:testjs" && "${major_minor}" -lt 44) ]]; then
          # No such file '/var/www/html/package.json' / Missing script: "lint:testjs"
          log "jbt-${instance} < 40 Skipping ${lint} Linter – lint:${lint}"
          skipped=$((skipped + 1))
          overallSkipped=$((overallSkipped + 1))
          continue
        fi
        log "jbt-${instance} – Initiating ${lint} Linter – lint:${lint}"
        if docker exec "jbt-${instance}" bash -c "npm run lint:${lint}"; then
          successful=$((successful + 1))
          overallSuccessful=$((overallSuccessful + 1))
          log "jbt-${instance} – lint:${lint} passed successfully"
        else
          failed=$((failed + 1))
          overallFailed=$((overallFailed + 1))
          error "jbt-${instance} – lint:${lint} failed."
        fi
      fi
    done

    # Cypress tests?
    if [[ "${actualTest}" =~ ^(system|joomla-cypress)$ ]]; then

      # We start System Tests with 4.4, as there are no Cypress system tests before 4.3 and the rudimentary tests fail in 4.3.
      if [ "${actualTest}" = "system" ] && ((major_minor == 310 || major_minor < 44)); then
        warning "jbt-${instance} < 44 Skipping Cypress ${actualTest} tests"
        skipped=$((skipped + 1))
        overallSkipped=$((overallSkipped + 1))
        continue
      fi

      spec="${spec_argument}"
      # joomla-cypress' installJoomlaMultilingualSite() test deletes installation directory – restore it
      restoreInstallationFolder "${instance}"
      # Set the secret etc. if needed
      adjustJoomlaConfigurationForJBT "${instance}"
      # Handle .js or .mjs from PR https://github.com/joomla/joomla-cms/pull/43676 – [4.4] Move the Cypress Tests to ESM
      if [ -f "joomla-${instance}/cypress.config.dist.js" ]; then
        extension="js"
      elif [ -f "joomla-${instance}/cypress.config.dist.mjs" ]; then
        extension="mjs"
      else
        error "No 'cypress.config.dist.*js' file found in 'joomla-${instance}' directory, please have a look."
        failed=$((failed + 1))
        overallFailed=$((overallFailed + 1))
        continue
      fi
      if [ "${actualTest}" = "system" ]; then
        # Is there one more argument with a test spec pattern?
        if [ -z "${spec_argument}" ]; then

          # It is a nice idea to create the test list from the system,
          # but currently (May 2025) the order of the tests is important as the System Tests are not independent.
          #
          # # Create spec pattern list without installation spec
          # all=$(grep "tests/System/integration/" "joomla-${instance}/cypress.config.${extension}" |
          #   grep -v "tests/System/integration/install/" |
          #   tr -d "' " |
          #   awk '{printf "%s", $0}' |
          #   sed 's/,$//')
          # spec="{${all}}"

          # Must take the order of the test specs from cypress.config.mjs.
          # Use .js and not *.cy.{js,jsx,ts,tsx}, as '--spec' option does not support a bracket extension.
          spec="['tests/System/integration/administrator/**/*.cy.js',\
'tests/System/integration/site/**/*.cy.js',\
'tests/System/integration/api/**/*.cy.js',\
'tests/System/integration/plugins/**/*.cy.js',\
'tests/System/integration/cli/**/*.cy.js']"

        else
          # Use the given test spec pattern and check if we can (no pattern) and must (missing path) insert path
          if [[ "${spec_argument}" != *","* && "${spec_argument}" != tests/System/integration/* ]]; then
            spec="tests/System/integration/${spec_argument}"
          fi
        fi
      fi

      if [ "${actualTest}" = "joomla-cypress" ]; then
        if [ -z "${spec_argument}" ]; then
          spec="['tests/e2e/joomla.cy.js','tests/e2e/*.cy.js']"
        fi
      fi

      if [[ "${actualTest}" = "system" ]]; then
        # Run relative path tests into Joomla instance /jbt/joomla-*
        config_file="/jbt/joomla-${instance}/cypress.config.${extension}"
        cypress_dir="/jbt/joomla-${instance}"
        # Use Cypress defaults for fixturesFolder and screenshotsFolder
        cypress_paths=""
      else
        # 'joomla-cypress'
        config_file="/jbt/installation/joomla-${instance}/cypress.config.js"
        cypress_dir="/jbt/installation/joomla-cypress"
        # Adopt Cypress fixturesFolder and screenshotsFolder to use tests/
        cypress_paths="JBT_FIXTURES_FOLDER='tests/fixtures' JBT_SCREENSHOTS_FOLDER='tests/screenshots'"
      fi

      # For joomla-cypress you can set CYPRESS_SKIP_INSTALL_LANGUAGES=1
      # to skip installLanguage() and installJoomlaMultilingual() tests. Default here to run the tests.
      CYPRESS_SKIP_INSTALL_LANGUAGES=${CYPRESS_SKIP_INSTALL_LANGUAGES:-0}

      # 16 September 2024 disabled, because Error: Unwanted PHP Deprecated
      # # Temporarily disable Joomla logging as System Tests are failing.
      # log "jbt-${instance} – Temporarily disable Joomla logging"
      # docker exec "jbt-${instance}" bash -c "cd /var/www/html && sed \
      #   -e 's/\$debug = .*/\$debug = false;/' \
      #   -e 's/\$log_everything = .*/\$log_everything = 0;/' \
      #   -e 's/\$log_deprecated = .*/\$log_deprecated = 0;/' \
      #   configuration.php > configuration.php.tmp && \
      #   mv configuration.php.tmp configuration.php"

      # With https://github.com/joomla/joomla-cms/pull/44253 Joomla command line client usage has been added
      # to the System Tests. Hopefully, this is only temporary and can be replaced to reduce complexity and dependency.
      # Joomla command line client inside Docker container needs to write the 'configuration.php' file.
      # shellcheck disable=SC2012 # We need to explicitly use the ls command to get the file mode
      if [ -f "joomla-${instance}/configuration.php" ]; then
        current_permissions=$(ls -l "joomla-${instance}/configuration.php" | awk '{print $1}' | sed 's/[@+]$//')
        if [ "${current_permissions}" != "-rw-r--r--" ]; then
          log "Chmod 644 'joomla-${instance}/configuration.php' for cli/joomla.php"
          chmod 644 "joomla-${instance}/configuration.php" 2>/dev/null ||
            sudo chmod 644 "joomla-${instance}/configuration.php"
        fi
      fi

      time_before_test=$(date '+%Y-%m-%dT%H:%M:%S')

      # Count database objects before System Tests if requested
      db_count_file=""
      if [ "${count_db}" = true ] && [ "${actualTest}" = "system" ]; then
        db_count_file=$(countBeforeTest "${instance}") || db_count_file=""
      fi

      if ${novnc}; then
        log "jbt-${instance} – Initiating ${actualTest} tests with NoVNC and ${spec}"
        # Currently (May 2025) the test order is important as the System Tests are not independent.
        # We can not use 'CYPRESS_specPattern' env var because it sorts the tests alphabetically.
        # We have to use --spec to execute the tests in the given order.
        docker exec jbt-cypress sh -c "cd '${cypress_dir}' && export DISPLAY=jbt-novnc:0 && \
          CYPRESS_SKIP_INSTALL_LANGUAGES=${CYPRESS_SKIP_INSTALL_LANGUAGES} \
          CYPRESS_CACHE_FOLDER=/jbt/cypress-cache \
          ${electron_enable_logging_env} ${cypress_paths} \
          npx cypress run --headed ${browser} --config-file '${config_file}' --spec '${spec}'"
      else
        log "jbt-${instance} – Initiating headless ${actualTest} tests with ${spec}"
        docker exec jbt-cypress sh -c "cd '${cypress_dir}' && unset DISPLAY && \
          CYPRESS_SKIP_INSTALL_LANGUAGES=${CYPRESS_SKIP_INSTALL_LANGUAGES} \
          CYPRESS_CACHE_FOLDER=/jbt/cypress-cache \
          ${electron_enable_logging_env} ${cypress_paths} \
          npx cypress run ${browser} --config-file '${config_file}' --spec '${spec}'"
      fi
      npx_status=$?
      # If System Tests running with 'install/Installation.cy.js' the smptpport is overwritten from Cypress configuration
      # and we need to adjust it to make mail work again.
      adjustJoomlaConfigurationForJBT "${instance}"
      # Check if there are any PHP Deprecated|Notice|Warning|Error in the logs
      if docker logs "jbt-${instance}" --since "${time_before_test}" 2>&1 | grep -Ei "PHP (Notice|Warning|Error|Deprecated)|\[php:(notice|warning|error|deprecated)\]"; then
        error "jbt-${instance} – PHP Deprecated|Notice|Warning|Error found in Joomla Backend"
        npx_status=42
      fi

      # Count database objects after System Tests if requested
      if [ "${count_db}" = true ] && [ "${actualTest}" = "system" ] && [ -n "${db_count_file}" ]; then
        countAfterTest "${instance}" "${db_count_file}"
      fi

      # shellcheck disable=SC2181 # Check either Cypress headed or headless status
      if [ ${npx_status} -eq 0 ]; then
        # Don't use ((successful++)) as it returns 1 and the script fails with -e on Windows WSL Ubuntu
        successful=$((successful + 1))
        overallSuccessful=$((overallSuccessful + 1))
        log "jbt-${instance} – ${actualTest} tests passed successfully"
      else
        failed=$((failed + 1))
        overallFailed=$((overallFailed + 1))
        error "jbt-${instance} – ${actualTest} tests failed."
      fi

      # 16 September 2024 disabled, because Error: Unwanted PHP Deprecated
      # Enable Joomla logging
      # log "jbt-${instance} – Re-enabling Joomla logging"
      # docker exec "jbt-${instance}" bash -c "cd /var/www/html && sed \
      #   -e 's/\$debug = .*/\$debug = true;/' \
      #   -e 's/\$log_everything = .*/\$log_everything = 1;/' \
      #   -e 's/\$log_deprecated = .*/\$log_deprecated = 1;/' \
      #   configuration.php > configuration.php.tmp && \
      #   mv configuration.php.tmp configuration.php"
    fi
  done

  if [ ${failed} -eq 0 ]; then
    log "jbt-${instance} – Test run completed: ${successful} test(s) passed ${spec} (${skipped} skipped)"
  else
    error "jbt-${instance} – Test run completed: ${failed} test(s) failed, ${successful} test(s) passed ${spec} (${skipped} skipped)."
  fi

done

if [ ${#instancesToTest[@]} -gt 1 ]; then
  if [ ${overallFailed} -eq 0 ]; then
    log "${instancesToTest[*]} – All tests completed: ${overallSuccessful} test(s) successful ${spec} (${overallSkipped} skipped)"
    exit 0
  else
    error "${instancesToTest[*]} – All tests completed: ${overallFailed} test(s) failed, ${overallSuccessful} test(s) passed ${spec} (${overallSkipped} skipped)."
    exit 1
  fi
fi
