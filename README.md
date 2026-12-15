[![Stand With Ukraine](https://raw.githubusercontent.com/vshymanskyy/StandWithUkraine/main/badges/StandWithUkraine.svg)](https://stand-with-ukraine.pp.ua)

# JBT – Joomla Branches Tester

<img align="right" src="images/magic_world.png">
Imagine a little slice of a parallel universe where testing different Joomla versions becomes a fluffy,
cosy and almost magical experience.
In this universe, you can effortlessly test with the Patch Tester, glide through the Cypress GUI,
or even enjoy the smooth efficiency of Cypress Headless.
Picture the warmth of being able to peer into any database table as if through a magical glass,
or seamlessly switch between ten different database variants with just a small wave of a magic wand.
Wouldn't that create a truly fluffy and cosy environment to work in?
<br /><br />
Alright, alright, apologies to those who enjoyed the whimsical writing style, but now it's time to dive into the technical depths.
Let's transition from the cozy, magical universe into the world of technical documentation,
where we'll explore the numerous options, parameters and configurations that power this experience ...

<br />:point_right: See a live demo in the [JoomlaDay DACH, September 2024 presentation](https://www.youtube.com/watch?v=jGi0InmjScM) (German with optional English subtitles).

## Software Architecture
Within [Docker](https://www.docker.com/) container environment you are able to:
* Choose from more than 400 different Joomla versions, based on the Git development branches or Git tags (Joomla 3.9.0 ... 7.0-dev).
* Working with one Joomla version or up to 16 Joomla versions in parallel.
* Manual testing, including database and network inspections.
* Switch between SMTP, Sendmail and PHP Mailer and read all collected emails in MailDev.
* Running [Joomla System Tests](https://github.com/joomla/joomla-cms//blob/HEAD/tests/System)
  with [Cypress](https://www.cypress.io/) in interactive mode (GUI) or automated mode (headless or with noVNC).
* Executing unit tests, verifying coding standards and checking CSS styles and JavaScript standards, just like Drone.
* Automated [Joomla Patch Tester](https://github.com/joomla-extensions/patchtester) installation and deinstallation.
* Apply pull requests (PR) from Git repositories `joomla-cms`, `joomla-cypress` and `joomla-framework/database`.
* Switching between 10 database variants (MySQL, MariaDB, or PostgreSQL and the two database drivers:
  MySQLi or PHP Data Objects and the option to use Unix sockets, instead of TCP host).
* Switching between PHP versions (PHP 7.4 ... 8.6).
* Installing Joomla from a cloned `joomla-cms` Git repository.
* Import from any Joomla instance with a ZIP package and an SQL dump.
* Export a JBT Joomla instance to save your configuration and time.
* Grafting a Joomla package.
* Using Xdebug for PHP debugging.
* Switching the Joomla cache handler between Redis, Memcached or back to file cache.
* Using HTTP and HTTPS.
* Using IPv4 and IPv6 network in dual-stack.
* Allows patching and testing of the `joomla-cypress` NPM module.

![Joomla Branches Software Architecture](images/joomla-branches-tester-54.svg)

The software architecture diagram shows the simplest JBT setup,
with a single Joomla 5.4 web server container plus the 12 base containers.

The orange Joomla 5.4 Web Server container is based on the `joomla-54` folder,
which is accessible from both inside and outside Docker.

On the right, three blue containers provide the supported databases: MySQL, MariaDB and PostgreSQL.
Two additional blue containers allow you to inspect these databases: phpMyAdmin for MySQL and MariaDB,
and pgAdmin for PostgreSQL.

A green Docker container runs the Cypress-based Joomla System Tests, either interactively with a GUI or in headless mode.
The green noVNC container allows you to watch automated Cypress System Tests in real time.
When investigating a failed test spec, you can easily switch to the interactive Cypress GUI.

The red Mail Relay container triplicates all emails sent during manual Joomla tests or automated System Tests.
A second red Mail Catcher container makes these emails accessible through a web interface for easy inspection.

The red Proxy container provides mitmproxy.
All Joomla containers are configured to use the proxy in PHP, with the required SSL/TLS certificate installed.
The web-based mitmproxy interface allows you to interactively inspect and modify HTTP network traffic.

Two further red containers provide Redis and Memcached,
meaning that for Joomla instances running Joomla 4.0 or later, one of the two cache back-ends can be enabled.

On the Docker host system, shown on the left, your web Browser runs natively.
On macOS and Ubuntu, the native Cypress GUI can also be used.

Everything is fully scripted and can be easily parameterised for maximum flexibility.
The `/scripts` folder contains the core JBT functionality.

:point_right: For the complete list of all scripts see [scripts/README.md](scripts/README.md).

:fairy: *"The scripts have a sprinkle of hacks and just a touch of magic to keep things fluffy.
        For those with a taste for the finer details, the comments are a gourmet treat."*

By default (without specifying a Joomla version number) `scripts/create` takes all **used** Joomla development branches.
**Used** Joomla development branches refer to the GitHub [joomla-cms](https://github.com/joomla/joomla-cms) repository,
including default, active and stale branches.
In October 2026, these are `5.4-dev`, `6.2-dev`, `6.3-dev` and `7.0-dev`.

:point_right: Since **used** branches are subject to frequent changes,
              the latest version numbers are always be retrieved directly from the `joomla-cms` repository.

For the web server containers, PHP-Apache Docker images (e.g., `php:8.4-apache`) are used as a starting point.
Within the container, the source code from the corresponding Joomla Git development branch or tag is copied and
the Cypress-based Joomla installation from the System Tests is run.
Refer to the [Versions](#versions) section for a list of all usable Joomla versions.

### JBT Parallel Installation Environment

JBT has its own Cypress installation environment located in the `installation` folder.
This environment includes Cypress, the latest main branch version of `joomla-cypress` and three Cypress scripts:
* Install Joomla
* Disable Joomla B/C plugins
* Install and configure Joomla Patch Tester

The scripts capture Joomla web application JavaScript errors to prevent Cypress from stopping unexpectedly.
The JavaScript errors are displayed, logged and can be verified using `scripts/check`.

The installation environment retains each Joomla release's `installation` folder
to preserve it for future use, allowing restoration when needed, such as switching databases after grafting.

The `installation/joomla-cypress` folder is also used to test the `joomla-cypress` NPM module itself.
For more details, see the [Testing NPM Module joomla-cypress](#testing-npm-module-joomla-cypress) section.

### Version Naming

When using `scripts/create`, Joomla versions are either a Git branch (e.g. `5.4-dev`) or a Git tag (e.g. `5.1.4-rc3`).

You can always provide the full name (e.g. `5.4.0-alpha1`) or simplify with only the major and minor version numbers.
If a development branch exists for that version (e.g. `5.4-dev` for `54`), it will be used.
Otherwise, the highest available patch version matching the major and minor will be selected (e.g. `3.9.28` for `39`).
There is one exception, for `50` the patch version `5.0.2` is used, because with `5.0.3` the `npm ci` fails due to
missing `maximebf/debugbar` package.
Once the Joomla instances are created, all other scripts refer to them using just the major and minor version (e.g.
`310` for `3.10.12`). For example, an instance created from the Git tag `3.10.12` will run as `jbt-310`,
and you can continue to refer to it simply as `310`.

#### Additional Instances

Up to three instances of the same major and minor version can run in parallel,
e.g. to compare a `5.4-dev` instance with an applied PR against an unchanged one,
or to run the patch versions `5.4.6`, `5.4.7` and `5.4.8` side by side.
The first instance is named as usual, e.g. `54`. For the second and third instance,
prefix the version with `b` or `c`, e.g. `b54` or `c5.4.0-rc1`:

```
scripts/create 54 b54                 # Two 5.4-dev instances
scripts/create 5.4.6 b5.4.7 c5.4.8    # Three patch versions
scripts/create recreate b5.4.0-rc1    # Add an instance or replace it
```

All other scripts then refer to the additional instances as `b54` and `c54`, e.g. `scripts/patchtester b54` or
`scripts/test b54 system`. They run as Docker containers `jbt-b54` and `jbt-c54` in the directories `joomla-b54` and
`joomla-c54`, using the databases `test_joomla_b54` and `test_joomla_c54`.
The ports and IP addresses are derived from the first instance:

|Instance|HTTP|HTTPS|Xdebug|IPv4|IPv6|
|--------|----|-----|------|----|----|
|`54`|7054|7154|7954|10.0.0.54|fd00::54|
|`b54`|7254|7354|7854|10.1.0.54|fd00::1:54|
|`c54`|7454|7554|7754|10.2.0.54|fd00::2:54|

:point_right: There are no additional instances for Joomla 3.10, as its port numbers would collide.

To delete instances no longer needed, give them as arguments to `scripts/clean`, see [Deleting Joomla Instances](#deleting-joomla-instances).

<details>
  <summary>See the detailed list of Docker containers.</summary>

---

The abbreviation `jbt` stands for Joomla Branches Tester.

|Name|Docker IPs|Host Port:<br />Container Inside|Directory :eight_spoked_asterisk: |Comment|
|----|----------|--------------------------------|----------------------------------|-------|
|jbt-mya| 10.0.0.2<br />fd00::2 | **[7002](http://host.docker.internal:7002)** | | Web App to manage MariaDB and MySQL<br />auto-login configured, root / root |
|jbt-pga| 10.0.0.3<br />fd00::3 | **[7003](http://host.docker.internal:7003)** | | Web App to manage PostgreSQL<br />auto-login configured, root / root, postgres / prostgres |
|jbt-mail| 10.0.0.4<br />fd00::4 | **[7004](http://host.docker.internal:7004)** <br /> SMTP **7225**:1025 | | Web interface to verify emails. |
|jbt-novnc| 10.0.0.5<br />fd00::5 | **[7005](http://host.docker.internal:7005/vnc.html?autoconnect=true&resize=scale)** | | If you run automated Cypress System Tests with the `novnc` option, you can watch them. |
|jbt-relay| 10.0.0.6<br />fd00::6 | SMTP **7025**:7025 | | SMTP relay triplicator |
|jbt-cypress| 10.0.0.7<br />fd00::7 | SMTP :7125 | | Cypress Headless Test Environment<br />SMTP server is only running during test execution<br />PHP 8.4 is installed for `cli/joomla.php` Joomla Command Line Interface, executed from Joomla System Tests |
|jbt-proxy| 10.0.0.8<br />fd00::8<br />10.0.0.9 | Web interface **[7009](http://host.docker.internal:7009?token=jbtpw)** | | Network traffic proxy |
|jbt-mysql| 10.0.0.11<br />fd00::11 :eight_pointed_black_star: | **7011**:3306 | | Database Server MySQL version 8.1 |
|jbt-madb| 10.0.0.12<br />fd00::12 | **7012**:3306 | | Database Server MariaDB version 10.4 |
|jbt-pg| 10.0.0.13<br />fd00::13 | **7013**:5432 | | Database Server PostgreSQL version 12.20 |
|jbt-redis| 10.0.0.14<br />fd00::14 | **7014**:6379 | | Redis Server, used as optional Joomla in-memory cache |
|jbt-memcached| 10.0.0.15<br />fd00::15 | **7015**:11211 | | Memcached Server, used as optional Joomla cache handler |
|jbt-39| 10.0.0.39<br />fd00::39 | **[7039](http://host.docker.internal:7039/administrator)**<br />**[7139](htts://host.docker.internal:7139/administrator)** | /joomla-39 | Web Server Joomla e.g. tag 3.9.28<br />user ci-admin / joomla-17082005 |
|jbt-310| 10.0.3.10<br />fd00::310 | **[7310](http://host.docker.internal:7310/administrator)**<br />**[7410](https://host.docker.internal:7410/administrator)** | /joomla-310 | Web Server Joomla e.g. tag 3.10.12<br />user ci-admin / joomla-17082005 |
| ... | | | | |
|jbt-54| 10.0.0.54<br />fd00::54 | **[7054](http://host.docker.internal:7054/administrator)**<br />**[7154](https://host.docker.internal:7154/administrator)** | /joomla-54 | Web Server Joomla e.g. 5.4-dev<br />user ci-admin / joomla-17082005 |
|jbt-b54| 10.1.0.54<br />fd00::1:54 | **[7254](http://host.docker.internal:7254/administrator)**<br />**[7354](https://host.docker.internal:7354/administrator)** | /joomla-b54 | Optional second Web Server Joomla 5.4, e.g. 5.4-dev<br />user ci-admin / joomla-17082005 |
|jbt-c54| 10.2.0.54<br />fd00::2:54 | **[7454](http://host.docker.internal:7454/administrator)**<br />**[7554](https://host.docker.internal:7554/administrator)** | /joomla-c54 | Optional third Web Server Joomla 5.4, e.g. 5.4.8<br />user ci-admin / joomla-17082005 |
| ... | | | | |
|jbt-70| 10.0.0.70<br />fd00::70 | **[7070](http://host.docker.internal:7070/administrator)**<br />**[7170](https://host.docker.internal:7170/administrator)** | /joomla-70 | Web Server Joomla e.g. 7.0-dev<br />user ci-admin / joomla-17082005 |

:eight_spoked_asterisk: The directories are available on the Docker host inside `/jbt` to:
* Inspect and change the configuration files (`configuration.php` or `cypress.config.mjs`),
* To edit the test specs below `tests/System` or
* To inspect screenshots from failed tests or
* To inspect and hack the Joomla sources from Docker host system.

:eight_pointed_black_star: Gnome: *"Yes, yes, I know that `11` in decimal is `B` in hex, but can you instantly recall that `44` is `2C`? That's why, for easier visual recognition, we're sticking with `11` — it just needs to be unique!"*

:point_right: Using `host.docker.internal` ensures consistent hostnames and URLs between containers and the Docker host machine.
              However, there are exclusions to note:

1. **Database Performance**: For database connections, the Docker container name and the default
    database port are used to avoid performance issues.
2. **Running Cypress GUI on the Docker host**: `localhost` and the mapped database port are used instead,
    as Docker container hostnames aren't accessible outside Docker,
    and no performance issues have been observed in this configuration.

    Therefore, there is a separate Cypress configuration file `cypress.config.local.mjs`
    for the local execution of Cypress GUI on the Docker host.

---

</details>

## Prerequisites

All you need is the ability to run Git, Docker and Bash scripts.
Thanks to Docker, it is not necessary to install one of the databases, the database management tools, PHP, Node or Composer.

[Git](https://git-scm.com/), [Docker](https://www.docker.com/) and a bash scripting environment are required and must be installed. The following `/etc/hosts` entry will be created:
```
127.0.0.1 host.docker.internal
```

<details>
  <summary>Setup Script for Ubuntu (Native and WSL 2 on Windows)</summary>

---

For setting up and configuring an Ubuntu Linux environment with required Git, Docker and firewall configuration,
one of the helpful gnomes has crafted the [ubuntu_setup.sh](scripts/ubuntu_setup.sh) script.
This script is designed to work on both a fresh Ubuntu desktop installation and Ubuntu running
on Windows Subsystem for Linux (WSL).

Download the script as raw file to any directory and run in terminal window with superuser privileges:
```
sudo bash ./ubuntu_setup.sh
```

After the script completes, please run `sudo reboot`.
Once your system has rebooted, verify the Docker installation by running `docker ps`.

---

</details>

## Installation

Last tested in October 2025 with:
* Intel chip macOS 15 Sequoia,
* Apple silicon macOS 15 Sequoia,
* Windows 11 Pro WSL 2 Ubuntu and
* Ubuntu 24 Noble Numbat (the absolute minimum, if you also wish to use the Cypress GUI, is a VPS with 2 shared vCPUs and 4 GB RAM).

You can create all base Docker containers and all the
Joomla dev-branch containers using `scripts/create` without any arguments:

```
git clone https://github.com/muhme/joomla-branches-tester
cd joomla-branches-tester
scripts/create
```
:point_right: The script can run without `sudo`,
but depending on the platform, it may ask you to enter your user password for individual sudo actions.

:point_right: It is recommended to set a GitHub token via the environment variables `JBT_GITHUB_TOKEN` (checked first)
              or `GH_TOKEN` or `GITHUB_TOKEN`. This token will be used in the Joomla web server container,
              for the `gh` command if you wish to use it, and for Patch Tester installation.

The initial `scripts/create` runs some time,
especially the very first time when the Docker images still need to be downloaded.
For this installation with five Joomla web server containers the
`joomla-branches-tester` folder requires about 2 GB of disc space.
Docker needs additionally about 20 GB for images and volumes.
If you are installing for the first time and downloading all the required Docker images,
you will need to download around 4 GB of data from the Internet.

<details>
  <summary>Optional <code>scripts/create</code> Parameters</summary>

---

<img align="right" src="images/joomla-branches-tester.svg" width="400">

* Install can use multiple Joomla versions, e.g. two tags and two dev-branches `3.9.28 3.10.12 60 61`
  (your system architecture will look like the picture on the right), defaults to all dev-branches.
  You can use `all` to create all possible 14+ Joomla web server containers.
  The highest minor and patch versions are used, with the exception of 5.0.2 for 5.0.3 and
  5.3.3 for 5.3.4, as npm issues occur during installation.
* The used database and database driver, e.g. `pgsql`, defaults to use MariaDB with MySQLi driver.
* The used PHP version. For available PHP versions see [Versions](#versions) section. Defaults to `highest`.
  See more details in [Switch PHP Version](#switch-php-version).
* Instead using `joomla-cms` repository, you can specify a different Git repository and branch.
  For example, using `https://github.com/Elfangor93/joomla-cms:mod_community_info`.
  In this case, exactly one version must be provided,
  and it should match the version of the given `joomla-cms` cloned repository.
* The optional `recreate` option is used to create or recreate one or multiple Joomla web server containers
  for the specified versions. Base containers and unnamed Joomla web server containers remain unchanged.
* To see all options and values, use `scripts/create help`.

---

</details>

:point_right: In case of trouble, see [Trouble-Shooting](#trouble-shooting).

For the different operating systems, there are more detailed descriptions available:

<details>
  <summary>Windows WSL2 Ubuntu Setup</summary>

---

1. Install Windows WSL 2 (if not already installed).
   Open PowerShell Window with administrator rights and run:
   ```
   wsl --install -d Ubuntu
   ```
   Restart your computer after the installation.
2. Install Ubuntu by creating a user and setting a password. Open PowerShell as a regular user and run:
   ```
   wsl --install Ubuntu
   ```
   :point_right:  In the future, simply type `wsl` to start WSL 2 with Ubuntu.
3. Install `git` inside WSL 2 Ubuntu:
   ```
   sudo apt-get update
   sudo apt-get -y upgrade
   sudo apt-get -y install git
   ```
4. Clone Joomla Branches Tester repository e.g. in your home directory:
   ```
   cd
   git clone https://github.com/muhme/joomla-branches-tester
   ```
5. Continue the installation with the Ubuntu setup script:
   ```
   cd ~/joomla-branches-tester
   sudo scripts/ubuntu_setup.sh
   ```
   To run Docker as regular user it is needed to restart Ubuntu:
   ```
   sudo reboot
   ```
6. Open WSL again and verify Docker is running and you have access without sudo:
   ```
   docker ps
   ```
   Should show no containers:
   ```
   CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES
   ```
   :point_right: It may take a moment for the Docker service to run.
   This can also be checked with `sudo service docker status` command.
7. Create a hosts entry on Windows to map `host.docker.internal` to `127.0.0.1`, follow these steps:
   * Open Notepad as Administrator
     * Press the Start button, type `Notepad`.
     * Right-click on Notepad and select Run as administrator.
   * Open the Hosts File:
     * In Notepad, click File -> Open.
     * Navigate to the hosts file location: `C:\Windows\System32\drivers\etc\`.
     * In the Open dialog, make sure to select All Files `(*.*)` in the file type dropdown
       at the bottom right (since the hosts file doesn't have a .txt extension).
       Select the `hosts` file and click Open.
   * Add the Host Entry:
     * At the end of the file, add a new line with the following entry:
       ```
       127.0.0.1 host.docker.internal
       ```
    * Save the Hosts File:
      * Click File -> Save to save your changes.
    * Test the New Hosts Entry:
      * Open Windows Command Prompt Terminal and ping the host.docker.internal to ensure it resolves to 127.0.0.1:
        ```bash
        ping host.docker.internal
        ```
        It should return responses from 127.0.0.1.
8. Now you are ready to create Joomla Branches Tester. Open WSL Ubuntu and run:
   ```
   cd ~/joomla-branches-tester
   scripts/create
   ```

:point_right: To run the interactive Cypress GUI from the Docker container `jbt-cypress`,
  Windows 11 (with included Windows Subsystem for Linux GUI – WSLg) is required.

---

</details>

<details>
  <summary>macOS Setup</summary>

---

To install the required Docker and Git, one possible approach is to follow these four steps:

1. [Install Docker Desktop on Mac](https://docs.docker.com/desktop/install/mac-install/) for either Apple silicon or Intel chip and then run it.
2. Verify Docker is running:
   ```
   docker ps
   ```
   Should show no containers:
   ```
   CONTAINER ID   IMAGE     COMMAND   CREATED   STATUS    PORTS     NAMES
   ```
3. Install [Homebrew](https://brew.sh/) and follow the instructions to
   add `/opt/homebrew/bin` to your `PATH`.
4. Install git
```
brew install git
```

Once Docker and Git are installed, open a terminal window, clone the repository and create
the Joomla Branches Tester:
```
git clone https://github.com/muhme/joomla-branches-tester
cd joomla-branches-tester
scripts/create
```

If you like to run Cypress GUI locally you have to install Node.js. Actual use LTS version 20 and follow the instructions to extend `PATH`:

```
brew install node@20
echo 'export PATH="/opt/homebrew/opt/node@20/bin:$PATH"' >> ~/.zshrc
```

You can now run System Tests using the Cypress GUI locally.
The script will automatically install the appropriate version specified
for each instance the first time you open it:
```
scripts/cypress 53 local
```

---

</details>

<details>
  <summary>Ubuntu Setup</summary>

---

Installing the Joomla Branches Tester on Ubuntu with a user that is able to run `sudo`.

1. To setup Git, Docker and firewall configuration download the [ubuntu_setup.sh](scripts/ubuntu_setup.sh) script as a raw file, run in terminal window with superuser privileges and reboot the system:
   ```
   sudo bash ./ubuntu_setup.sh
   sudo reboot
   ```
2. Clone Joomla Branches Tester repository e.g. in your home directory:
   ```
   cd
   git clone https://github.com/muhme/joomla-branches-tester
   ```
3. Now you are ready to create Joomla Branches Tester:
   ```
   cd ~/joomla-branches-tester
   scripts/create
   ```

---

</details>

## Usage

### Joomla Configuration

The Joomla version installed in the web server container is configured with the following settings:

- The `joomla-cms` Git repository is a shallow clone (`--depth 1`) for speed.
- Joomla Super User *ci-admin* and the password *joomla-17082005*
  (which includes Joomla!’s initial release date, its birthday) originate from the Continuous Integration (CI) Joomla System Tests.
- Used language Pack is English (United Kingdom) (`en-GB`).
- The `installation` folder remains intact after the installation.
  - Earlier Joomla versions delete the `installation` folder after setup.
    If the folder is missing, it is restored from JBT installation environment backup-copy.
  - Starting with Joomla version 5.0, a `DEV_STATUS = ‘Stable’` is changed to `DEV_STATUS = ‘JBT’`
    to avoid being forced to delete the `installation` folder.
- 'Error Reporting' is set to `Maximum` in `Global Configuration | Server`.
  'Debug System' is enabled in `Global Configuration | System` and 'Log Almost Everything'
  is enabled in `Global Configuration | Logging`. PHP log file is configured as `administration/log/php.log`.
- From Joomla 4.1 onwards, a cron job runs the Joomla Task Scheduler every minute and
  the Lazy Scheduler is disabled in Scheduled Tasks.
- The 'System - Joomla! Statistics' plugin is disabled to prevent prompting users on the backend Home Dashboard.
- All the 'Behaviour - Backward Compatibility' plugins are disabled to detect backward compatibility issues.
- Joomla 6 update notification is snoozed for all users, if present.
- The automatic run of the 'Welcome to Joomla!' guided tour is canceled from Joomla version 5.1 onwards.

### Manual Testing

From your Docker Host system you can test the Joomla Frontend e.g. for Joomla release 5.4
with [http://host.docker.internal:7054](http://host.docker.internal:7054) and the backend
[http://host.docker.internal:7054/administrator](http://host.docker.internal:7054/administrator).
The Joomla Super User is *ci-admin* with the password *joomla-17082005*.

For HTTPS add 100 to the port number,
e.g. for Joomla 5.4 use [https://host.docker.internal:7154](https://host.docker.internal:7154).
To eliminate repeated *unsecure connection* warnings, you can import the self-signed certificates
from the `certs` folder into your operating system and/or your host browsers (Firefox, Safari, Chrome, or Edge).

<details>
  <summary>Once imported, HTTPS connections to JBT are recognised as trusted.</summary>

---

**macOS Installation**

* For Safari, Chrome and Edge apps use the macOS key chain:
  ```bash
  sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain joomla-branches-tester/certs/jbt-ca.crt
  ```
* For Firefox trust the JBT Certificate Authority (CA):
  * Open *Preferences*
  * Goto *Privacy & Security*
  * Open *View Certificates*
  * Choose tab *Authorities* and click *Import*
  * Select `.../joomla-branches-tester/certs/jbt-ca.crt`
  * Choose: *Trust this CA to identify website*
  * Click *OK*

**Ubuntu Linux Installation**

* System-wide trust (all apps that use the OS store):
  ```bash
  # make sure ca-certificates is present
  sudo apt-get update && sudo apt-get install -y ca-certificates

  # copy your CA (not the server cert) with a .crt extension
  sudo install -m 0644 joomla-branches-tester/certs/jbt-ca.crt /usr/local/share/ca-certificates/jbt-ca.crt

  # update the trust store
  sudo update-ca-certificates
  ```
* For Chrome or Edge if they not pick up the OS trust via p11-kit after update-ca-certificates, import into the user NSS DB:
  ```bash
  sudo apt-get install -y libnss3-tools
  mkdir -p "$HOME/.pki/nssdb"
  certutil -d sql:"$HOME/.pki/nssdb" -A -t "C,," -n "JBT Local CA" -i /usr/local/share/ca-certificates/jbt-ca.crt
  ```
* For Firefox:
  * If you’re running the Snap version of Firefox, it confines access to most of $HOME,
    so Firefox can’t read files outside special locations (like ~/Downloads).
    ```bash
    cp joomla-branches-tester/certs/jbt-ca.crt $HOME/Downloads
    ```
  * Trust the JBT Certificate Authority (CA):
    * Open *Settings*
    * Goto *Privacy & Security*
    * Open *View Certificates*
    * Choose tab *Authorities* and click *Import*
    * Select `$HOME/Downloads/certs/jbt-ca.crt`
    * Choose: *Trust this CA to identify website*
    * Click *OK*

**Windows Installation**

* System-wide trust (all apps that use the OS store):
  * Double-click `jbt-ca.crt` in the `certs` folder (search in Linux > Ubuntu > home)
  * Choose: *Install Certificate* > *Local Machine* > *Next*  
  * Select: *Place all certificates in the following store* > *Trusted Root Certification Authorities* > *OK*  
  * Click *Next*, then Finish and restart your browser  
* For Firefox trust the JBT Certificate Authority (CA):
  * Open *Settings*
  * Goto *Privacy & Security*
  * Open *View Certificates*
  * Choose tab *Authorities* and click *Import*
    * Select `.../joomla-branches-tester/certs/jbt-ca.crt` (search in Linux > Ubuntu > home)
  * Choose: *Trust this CA to identify website*
  * Click *OK* and restart your browser  

:point_right: JBT CA certificate is created for 10 years.
  JBT server certificate is generated for one year,
  because modern browsers only accept shorter lifetimes for server (leaf) certificates.
  Certificates generated in the `certs` folder are not deleted when running `scripts/clean` or `scripts/create`.
  If the certificates already exist, they are re-used automatically to keep browser trust persistent.

---

</details>

In parallel you can inspect MariaDB and MySQL database with [phpMyAdmin](https://www.phpmyadmin.net/) on
[http://host.docker.internal:7002](http://host.docker.internal:7002) or PostgreSQL database with
[pgAdmin](https://www.pgadmin.org/) on [http://host.docker.internal:7003](http://host.docker.internal:7003).
And verify all emails from Joomla and the System Tests with
[MailDev](https://github.com/maildev/maildev/blob/master/docs/docker.md) on
[http://host.docker.internal:7004](http://host.docker.internal:7004).
Plus inspect the Joomla network traffic with
[http://host.docker.internal:7009?token=jbtpw](http://host.docker.internal:7009?token=jbtpw).

If you need to inspect files, they are available in the directory `joomla-54` for this Joomla release 5.4 sample.

### CI-like Tests

A subset of eight tests from the current Joomla
[GitHub](https://github.com/joomla/joomla-cms/blob/5.4-dev/.github/workflows/ci.yml) CI test suite,
as well as the previous [Drone](https://www.drone.io/) CI setup, has been implemented:

* `php-cs-fixer` – PHP Coding Standards Fixer (dry-run)
* `phpcs` – PHP Coding Sniffer
* `phpstan` – PHP Static Analysis Tool
* `unit` - PHP Testsuite Unit
* `lint:css` - CSS Linter
* `lint:js` - JS Linter
* `lint:testjs` – JS Linter for Tests
* `system` – System Tests

Running all eight tests on all instances is simple with the following command:
```
scripts/test
```

Some optional arguments are:

* Joomla version number(s): Choose one or multiple versions; all versions are tested by default.
* Test name(s): Choose one or multiple tests; all tests are executed by default.

For example run the linter tests on three Joomla instances:
```
scripts/test 54 60 61 lint:css lint:js lint:testjs
```

To avoid issues with running `php-cs-fixer`, the auto-generated file `administrator/cache/autoload_psr4.php` is corrected beforehand.
Additionally, the configurations for `php-cs-fixer`, `phpcs` and `phpstan` have been extended to exclude the `com_patchtester` component, if Patch Tester is installed.

:point_right: The PHP Unit Test Suite integration and the Phan static analyzer for PHP have not been implemented.
              Additionally, the tests are not configured to run on multiple PHP versions, as Drone typically does in the Joomla CI environment.

:point_right: Not all tests are available in every Joomla version.
              If a test is unavailable, it is counted as skipped.

### Cypress Automated System Tests

To simply run the Joomla System Tests with all specs - except for the installation step -
from the [Joomla System Tests](https://github.com/joomla/joomla-cms//blob/HEAD/tests/System) in all Joomla instances with headless Cypress:
```
scripts/test system
```

:warning: Currently (October 2026) the Joomla System Tests do not work independently.
          A Joomla installation is required before running the test suite again.
          Be aware the entire database content of the Joomla instance will be lost.
          See [Database and File System Consistency](#database-and-file-system-consistency) for more details.
```
scripts/test system install/Installation.cy.js
```

Some more optional arguments for System Tests are:

* Test spec pattern: All test specs (except the installation) are used by default.
* Browser to be used: Choose between electron (default), firefox, chrome, chromium or edge.
* `count`: Compare estimated database table row counts before and after the system tests.
  Action logs, history, sessions and finder tables are excluded; unchanged counts do not guarantee unchanged data.

:point_right: Which browser is available in the Cypress Docker container depends on your platform.
              You can check this with: `docker exec jbt-cypress cypress info`.

As an example, run all the test specs (except the installation) on 5.1 instance with Mozilla Firefox:
```
scripts/test 51 system firefox
```

Run one test spec with default Electron in all Joomla instances (of course, Cypress System Tests and the spec must exist):
```
scripts/test system administrator/components/com_users/Users.cy.js
```

:point_right: When specifying a single test spec file,
              you can omit the `tests/System/integration/` path at the beginning.

Test all `site` specs with Microsoft Edge in the Joomla instances 5.4, 6.3 and 7.0 using a pattern:
```
scripts/test 54 63 70 system edge 'tests/System/integration/site/**/*.cy.{js,jsx,ts,tsx}'
```

One more optional argument is `novnc`.
The `jbt-vnc` container allows to view the automated browser tests via the web-based VNC viewer [noVNC](https://github.com/novnc/noVNC).
This is useful for watching the automated Cypress System Tests in real-time, for example,
when the gnome is too impatient to wait for the 120-second timeout from `installJoomla` again.
In this case Cypress runs headed and uses `jbt-vnc` as DISPLAY and you can watch the
execution of the automated tests with the URL:
* [http://host.docker.internal:7005/vnc.html?autoconnect=true&resize=scale](http://host.docker.internal:7005/vnc.html?autoconnect=true&resize=scale)
```
scripts/test 53 system novnc administrator/components/com_users/Users.cy.js
```

To additional show `console.log` messages from Electron browser by setting environment variable:
```
export ELECTRON_ENABLE_LOGGING=1
scripts/test 44 system administrator/components/com_actionlogs/Actionlogs.cy.js
```

### Cypress Interactive System Tests

If a test spec fails, the screenshot is helpful. More enlightening is to execute the single failed test spec
with the Cypress GUI in interactive mode. You can see all the Cypress log messages, use the time-traveling debugger and
observe how the browser runs in parallel.

Cypress GUI can be started from Docker container `jbt-cypress` with X11 forwarding
(recommended for Windows 11 WSL 2 Ubuntu):
```
scripts/cypress 51
```

Or from locally installed Cypress (recommended for macOS and native Ubuntu) with additional argument `local`:
```
scripts/cypress 51 local
```

The script will automatically install the appropriate Cypress version locally
for each Joomla instance if it doesn't already exist.
Which browsers are available in the Cypress Docker container depends on your platform.
You can check this with: `docker exec jbt-cypress cypress info`.

If you run Cypress locally, only the browsers installed on your Docker host system will be available.

### Check Email

To check the emails sent by Joomla,
the [MailDev](https://hub.docker.com/r/maildev/maildev) container
provides you with a web interface at [http://host.docker.internal:7004](http://host.docker.internal:7004).
The Cypress based Joomla System Tests is using an own SMTP server `smtp-tester` to receive, check and delete emails.
Since we run Cypress locally or in a container,
it is necessary to triple the emails for the three potential recipients.
This is done by the SMTP relay triplicator `jbt-relay`.

:fairy: *"Oh, dear Gnome, now I can really read all the emails from the System Tests, thank you."*

<details>
  <summary>:imp: <i>"Postal dispatch nonsense picture? Don't open it, you'll get a triple headache!"</i> </summary>

---

:fairy: *"Shut up and listen. The email traffic is explained using a Joomla 5.1 instance with
        the use cases of password reset and System Tests."*

![Joomla Branches Tester – Email Traffic](images/email.svg)

1. A user (not in the Super User group) requests a password reset by clicking 'Forgot your Password?' in their web browser.
   This request is sent to the Joomla PHP code on the web server `jbt-51`.
2. An email is sent via SMTP from the web server `jbt-51` to the email relay `jbt-relay`.
   In the Joomla `configuration.php` file, the `smtpport` is configured as `7025`.
3. The email relay `jbt-relay` triplicates the email and sends the first email via SMTP to the email catcher `jbt-mail`.
4. The email relay `jbt-relay` tries to deliver the second email to `smtp-tester`.
   But no System Tests is running, the email cannot be delivered and is thrown away.
5. The email relay `jbt-relay` tries to deliver the third email to locally running Cypress GUI with `smtp-tester`.
   But no Cypress GUI is running, the email cannot be delivered and is thrown away.
6. System Test is started with `scripts/test` in the Cypress container `jbt-cypress`.
   In the Cypress `cypress.config.mjs` file, the `smtp_port` is configured as `7125`.
   While the System Tests is running `smtp-tester` is listening on port 7125.
7. One of the System Tests specs executes an action in Joomla PHP code that generates an email.
8. Again the email is sent via SMTP from the web server `jbt-51` to the email relay `jbt-relay`.
9. Again the email relay `jbt-relay` triplicates the email and
   sends the one email via SMTP to the `jbt-cypress` container with `smtp-tester` running in .
   The Cypress test can check and validate the email.
10. Again the email relay `jbt-relay` sents one copy via SMTP to the email catcher `jbt-mail`.
11. Again the email relay `jbt-relay` tries to deliver the third email to locally running Cypress GUI with
    `smtp-tester`. But no Cypress GUI is running, the email cannot be delivered and is thrown away.

Therefore, the `cypress.config.mjs` file uses a different SMTP port (7125) than the `configuration.php` file (7025).
Additionally, the `cypress.config.local.mjs` file is used with yet another SMTP port (7325)
for running the Cypress GUI locally.

---

</details>

### Inspect Network Traffic

To inspect, intercept, modify or replay Joomla PHP web traffic,
use the `jbt-proxy` Docker container with [mitmproxy](https://www.mitmproxy.org/).
You can access the web interface at
[http://host.docker.internal:7009?token=jbtpw](http://host.docker.internal:7009?token=jbtpw).

For example, you can check the Auto Update response:

![Joomla Branches Tester – mitmproxy sample](images/mitmproxy.png)

Tips:
* File > Clear All – Deletes all captured flows.
* Search > `~src 10.0.0.54` – Filters Joomla 5.4 IPv4 traffic (or use `~src fd00::54` for IPv6).

### Databases

The Joomla Branches Tester includes one container for each of the three supported databases (version numbers as of the beginning of October 2026):
* `jbt-mysql` – MySQL version 8.1 Community Server
* `jbt-madb` – MariaDB version 10.6
* `jbt-pg` – PostgreSQL version 15.8

You can set the desired database and database driver using `scripts/create` or switch them later with `scripts/database`.

#### Switch Database and Database Driver

You can simply switch between one of the three supported databases (MariaDB, PostgreSQL or MySQL) and
the database driver used (MySQL improved or PHP Data Objects).
Firstly, the settings for the database server with `db_host` and the database driver with `db_type`
are adjusted in the configuration file `Cypress.config.cy.mjs`.
Secondly, a Joomla installation is performed with the Joomla System Tests.

Five database and driver combinations are available:
* mariadbi – MariaDB with MySQLi (improved)
* mariadb – MariaDB with MySQL PDO (PHP Data Objects)
* postgres - PostgreSQL PDO (PHP Data Objects)
* mysqli – MySQL with MySQLi (improved)
* mysql – MySQL with MySQL PDO (PHP Data Objects)

:warning: The entire database content of the Joomla instance will be lost.
          See [Database and File System Consistency](#database-and-file-system-consistency) for more details.
          
:fairy: The good fairy waves her magic wand and says:
  *"When in doubt, it's wiser to use `scripts/create` to ensure a clean installation.
  With a sprinkle of stardust, you can specify the desired database variant,
  and with `recreate` option you're only installing one Joomla version, it will be done in the blink of an eye."*
          
Use MariaDB with driver MySQLi for Joomla 5.4 and Joomla 6.3:
```
scripts/database 54 63 mariadbi
```

Change all Joomla instances to use PostgreSQL:
```
scripts/database postgres
```

#### Database Unix Sockets

Database Unix sockets are available in the Cypress and Joomla Web Server containers:
```
/jbt/run/postgresql-socket
/jbt/run/mysql-socket/mysqld.sock
/jbt/run/mysql-socket/mysqlx.sock
/jbt/run/mariadb-socket/mysqld.sock
```
They are used in `scripts/create` and `scripts/database` with the `socket` option.
Without this option, the database connection defaults to using the TCP host.

```
scripts/database mysqli socket
```

Without using the Unix sockets for Joomla,
you can still take advantage of them with command-line client tools. For example:
```
docker exec -it jbt-pg bash -c "psql -h /var/run/postgresql -U root -d test_joomla_44"
docker exec -it jbt-madb bash -c "mariadb --socket=/var/run/mysqld/mysqld.sock -u root -proot"
docker exec -it jbt-mysql bash -c "mysql --socket=/var/run/mysqld/mysqld.sock -u root -proot"
```

### Switch PHP Version

You can choose the PHP version from 7.4 to 8.6 and you should choose a PHP version supported by your Joomla version.
You can use `highest` PHP version available for a Joomla version. For example PHP 8.4 for Joomla 5.3.
To check which PHP versions are available use `help` argument:
```
scripts/php help
```

You can switch the PHP version for all installed Joomla instances:
```
scripts/php highest
```
Or specify the desired Joomla instances:
```
scripts/php 54 60 php8.5
```

### Exporting a Joomla Instance

Do you want to take the data of a JBT Joomla instance with you, or hand it over for analysis?
Export it, the opposite of the import, with the Joomla instance as argument, e.g. `54` or `b54`:

```
scripts/export 54
```

The database dump (MySQL, MariaDB or PostgreSQL) and all files of the instance are written into
the `exports` directory, e.g. `exports/54-261014.sql` and `exports/54-261014.zip`.
The result can be imported again with `scripts/import`.

### Importing a Joomla Instance

Do you want to test a Joomla update using data from an existing Joomla site?
Export the database as a `.sql` file and package all site files as a `.zip`,
then import them with:

```
scripts/import site.sql site.zip
```

The Joomla version and database variant (MySQL, MariaDB or PostgreSQL) are detected automatically.
If a container for the detected Joomla major and minor version already exists,
it will be overwritten. Otherwise a new container will be created.

To import into an [additional instance](#additional-instances), give the instance as argument:

```
scripts/import b54 exports/54-initial.sql exports/54-initial.zip
```

The Cypress configuration files from a JBT export are adapted to the target instance (base URL, database name and paths).

After the import, you can use most JBT features, for example:

- Switch the PHP version
- Install the Patch Tester
- Inspect the database
- view captured emails
- Analyse network traffic
- Run Xdebug

If an `HTTP_HOST` `RewriteCond` is detected in the `.htaccess` file, it will automatically be commented out.
An Joomla Super User *ci-admin* with the password *joomla-17082005* is created automatically.

### Grafting a Joomla Package

Do you have a prebuilt Joomla package to test? From a PR prebuild, a released version or a nightly build? No problem!
Just like in plant grafting, where a scion is joined to a rootstock,
you can graft a Joomla package onto an existing JBT Joomla Docker container for testing.
Simply choose matching major and minor version numbers
and graft the full package for a seamless experience:

```
scripts/graft 54 Joomla_5.4.5-dev+pr.47448-Development-Full_Package.zip
scripts/graft 61 Joomla_6.1.0-Stable-Full_Package.zip
scripts/graft 62 Joomla_6.2.0-alpha1-dev-Development-Full_Package.zip
```

:warning: The content of the file system of the Joomla instance is overwritten.
          See [Database and File System Consistency](#database-and-file-system-consistency) for more details.

Mandatory arguments are the Joomla instance version and the local package file.
Supported file formats are .zip, .tar, .tar.zst, .tar.gz and .tar.bz2.
An optional argument is the database variant, such as PostgreSQL in the following example:
```
scripts/graft 51 postgres ~/Downloads/Joomla_5.1.3-Stable-Full_Package.zip
```

After grafting, you can still switch the database variant, change the PHP version,
install the Joomla Patch Tester, or run Joomla System Tests.
There is no Git repository, so you cannot run the other tests and `scripts/pull` will be skipped.
Grafting can also be done multiple times. :smile:

What distinguishes a JBT-grafted Joomla from a standard package-installed Joomla?
A JBT-grafted Joomla installation differs from a standard Joomla installation created from the full release package
in the same way that a Git-based Joomla installation does — with a few additional details specific to JBT.
* The “Testing Sample Data” option is not available during installation or from the administrator backend.
* The `tests` directory is generally absent,
  except for two subdirectories that are retained from the previous Git-based installation:
  * `node_modules`
  * `tests/System`
  * These allow running System Tests as needed for Joomla installation, while other test suites are not included.
* A JBT-grafted Joomla also includes additional configuration files copied from the previous Git-based installation:
  * `cypress.config.*`
  * `package*.json`

In short, a JBT-grafted Joomla behaves like a clean, package-based installation but retains just enough from the Git
source to run the system installation from Cypress Automated System Tests.

### Syncing from GitHub Repository

To avoid recreating Joomla dev-branch instances the next day, you can simply fetch and merge the latest changes from the
Joomla GitHub repository into your local dev-branch based instances.
This can be done for all installed Joomla instances without any arguments or for specific versions:
```
scripts/pull 53 60
```

If changes are pulled then:
* Just in case the command `composer install` is executed.
* If `package-lock.json` file has changed the command `npm ci` is executed.

Finally, the Git status is displayed.

👉 This works only for dev-branch based Joomla instances.
   If the instance was installed from a tag or is a grafted one, then `scripts/pull` skips over the instance.

<img align="right" src="images/phpMyAdmin.png">
<img align="right" src="images/pgAdmin.png" width="240px">

### :fairy: Gaze Into the Spellbook

In the mystical world of Joomla, the database is the enchanted tome where all the secrets are stored.
Sometimes, the wise must delve into this spellbook to uncover and weave new spells,
adjusting rows and columns with precision.

Fear not, for magical tools are at your disposal, each one a trusted companion.
They are so finely attuned to your needs that they require no login, no password — just a single click,
and the pages of the database open before you as if by magic:

* [http://host.docker.internal:7002](http://host.docker.internal:7002) phpMyAdmin – for MariaDB and MySQL
* [http://host.docker.internal:7003](http://host.docker.internal:7003) pgAdmin – for PostgreSQL

Simply approach these gateways and the secrets of the database will reveal themselves effortlessly,
ready for your exploration.

### Xdebug

<img align="right" src="images/Xdebug.png">

Joomla web server containers are ready with a second PHP installation for switching to
[Xdebug](https://github.com/xdebug/xdebug).
You can switch to the Xdebug-enabled PHP version for example:
```
scripts/xdebug 53 on
```

A `.vscode/launch.json` file is also prepared for all enabled instances.
In [Visual Studio Code](https://code.visualstudio.com/),
select 'Start Debugging' and choose the corresponding entry `Listen jbt-53`.
This requires at least PHP and Xdebug support, which must be installed as extensions in VS Code.

Finally, it may be reset again to improve performance:
```
scripts/xdebug off
```

Enabling Xdebug requires at least PHP 8.0. Used ports are 79xx, for the given example 7953 and for Joomla version 3.10 using port 7910.
[Additional instances](#additional-instances) use 78xx for `b` and 77xx for `c`, e.g. 7853 for `b53`.

### Redis Cache

JBT provides the `jbt-redis` base container ([Redis](https://redis.io/)) and installs the
`redis` PHP extension in every Joomla >= 4.0 web server container.
You can switch one or more Joomla instances to use Redis as the Joomla cache handler, for example:
```
scripts/redis 62 on
```

This enables caching and configures Joomla's `configuration.php` to use the `redis` cache handler with
host `jbt-redis`, port `6379` and the next free Redis database number by default.

You can use the shared Redis Unix socket instead of TCP, for example:
```
scripts/redis 62 on socket
```

This configures the Redis host as `/var/run/redis-socket/redis.sock` and port `0`.

Switch back to Joomla's default file-based cache for example:
```
scripts/redis 62 off
```

Without a Joomla instance given, all installed instances are changed:
```
scripts/redis on
```

👉 Switching Redis on or off only edits `configuration.php` and does not affect database or file system consistency.

### Memcached

JBT provides the `jbt-memcached` base container ([Memcached](https://memcached.org/)) and installs the
`memcached` PHP extension in every Joomla >= 4.0 web server container.
You can switch one or more Joomla instances to use Memcached as the Joomla cache handler, for example:
```
scripts/memcached 62 on
```

This enables caching and configures Joomla's `configuration.php` to use the `memcached` cache handler with
host `jbt-memcached` and port `11211`.

Switch back to Joomla's default file-based cache for example:
```
scripts/memcached 62 off
```

Without a Joomla instance given, all installed instances are changed:
```
scripts/memcached on
```

👉 Switching Memcached on or off only edits `configuration.php`, restarts Apache server and
   does not affect database or file system consistency.

### IPv6

JBT uses IPv4 and IPv6 dual-stack networking.
IPv4 addresses are fixed from the predefined private, non-routable subnet `10.0.0.0/8`.
IPv6 addresses are fixed from the predefined private, non-routable subnet `fd00::/64`.

You can use the IPv6 address (instead of the hostname) to open the PostgreSQL interactive terminal:
```
docker exec -it jbt-pg bash -c "PGPASSWORD=root psql -h fd00::13 -U root -d postgres"
```
:point_right: IPv6 networking is limited to within Docker.
              The `host.docker.internal` feature generally defaults to IPv4,
              and there is no built-in IPv6 equivalent.
              As `scripts/cypress local` works with `host.docker.internal`,
              the database custom commands executed by a local running Cypress GUI
              use the IPv4 address to access the database.

### Install Joomla Patch Tester

For your convenience, the [Joomla Patch Tester](https://github.com/joomla-extensions/patchtester)
can be installed on Joomla instances running version 5 or later.
The script also sets the GitHub token, fetches the data and activates the Advanced Mode.
This can be done without version number for all Joomla instances or for e.g. Joomla 5.4:

```
scripts/patchtester 54 install ghp_4711n8uCZtp17nbNrEWsTrFfQgYAU18N542
```

```
  Running:  patchtester.cy.js                             (1 of 1)
    Install 'Joomla! Patch Tester' with
    ✓ install component (7747ms)
    ✓ set GitHub token (2556ms)
    ✓ fetch data with retry (6254ms)
    ✓ enable Advanced option (ignore RTC) (1711ms)
```

:point_right: The GitHub token can also be provided via the environment variables `JBT_GITHUB_TOKEN` (checked first)
              or `GH_TOKEN` or `GITHUB_TOKEN`. This sample token, of course, will not work.

:warning: Since the `Apply` button is hidden by default for Pull Requests (PRs) labelled `Ready to Commit (RTC)`,
          the *Advanced mode* is enabled.<br />
          On the other hand, this also enables the `Apply` button for PRs that require
          additional steps (for example, running Composer or NPM builds).
          Please use with care and at your own responsibility.

:fairy: *"You will need to reinstall the Joomla Patch Tester if, for example, you switch the database.
        For more details, see [Database and File System Consistency](#database-and-file-system-consistency)."*

Other available options are:
* `uninstall` to remove Joomla Patch Tester from Joomla instance (default is `install`).
* Joomla Patch Tester version number (e.g. `5.0.1`), if you need to install a specific version.
  The default is the latest version.

:point_right: Alternatively, to apply pull requests (PRs) you can also use:
  * JBTs `scripts/patch` script on development (git cloned) containers,
    see [Back to the Future - Patch](#back-to-the-future---patch).
  * Or use PRs prebuild full packages with [Grafting a Joomla Package](#grafting-a-joomla-package).
    This has the advantage that you do not need to worry about executing `composer install` and/or `npm clean install`.
  * Or use GitHub command line `gh` command on development (git cloned) containers, e.g.
```
docker exec jbt-54 bash -lc 'gh pr checkout 46154'
```

### Back to the Future - Patch

As Doc Brown said: *"Roads? Where we're going, we don't need roads."*

JBT can install patches using Git merge from pull requests (PRs) with `scripts/patch` (or even with `scripts/create`),
applicable to the following repositories:
* joomla-cms - [joomla/joomla-cms](https://github.com/joomla/joomla-cms)
* joomla-cypress - [joomla-projects/joomla-cypress](https://github.com/joomla-projects/joomla-cypress)
* database - [joomla-framework/database](https://github.com/joomla-framework/database)

This can be done for all installed Joomla instances without any arguments, or for specific versions:
```
# Apply non-standard database port for Joomla 4.4 and 5.2 instances
scripts/patch 44 52 joomla-cypress-33 joomla-cms-43968

# Allow to specify port number or UNIX socket in Joomla 5.3 instance
scripts/patch 53 database-310
```

:warning: Be cautious when applying patches, as we perform a full merge, which could introduce additional changes beyond the original pull request.
          Always pay attention to the number of changed lines. If you encounter merge conflicts, you will need to resolve them or recreate the instance.

While there's no way to remove a patch, you can use the `scripts/create recreate` to *go back in time* and
restore the instance to the original state.

:point_right: Alternatively, to apply `joomla-cms` patches, you can use [Joomla Patch Tester](#install-joomla-patch-tester).

:point_right: All these patches are for the web server Docker containers running the Joomla instances.
              JBT uses its own Cypress installation environment with the latest `joomla-cypress` main branch clone.

### Testing NPM module joomla-cypress

The NPM module [joomla-cypress](https://github.com/joomla-projects/joomla-cypress)
has its own Cypress-based test suite. For more information
see [joomla-cypress/tests](https://github.com/joomla-projects/joomla-cypress/tree/main/tests).

The JBT `installation/joomla-cypress` directory contains the latest version of the `main` branch
for Cypress-based Joomla-installation. And this can also be used to test the NPM module itself.

👉 There are different installations of `installation/joomla-cypress` used for JBT installation and
  testing the module itself, and `node_modules/joomla-cypress`,
  which is installed in each Joomla instance for Joomla System Tests.

Patching `installation/joomla-cypress`:
```
scripts/patch installation joomla-cypress-37
```

Running `joomla-cypress` Cypress tests headlessly with Joomla version 5.4:
```
scripts/test 54 joomla-cypress
```

:warning: Using the `cypress/joomla.cy.js` test spec results in Joomla being installed multiple times and
          the entire database content of the Joomla instance will be lost.
          See [Database and File System Consistency](#database-and-file-system-consistency) for more details.

Skipping the Cypress tests `installLanguage` and `installJoomlaMultiLanguage` is required for
Joomla versions that are not released yet (for example, Joomla 7.0 in October 2026), as the
language packages are not yet available and the tests would fail with the error
`Unable to detect manifest file.` Set the environment variable `CYPRESS_SKIP_INSTALL_LANGUAGES=1`:
```
CYPRESS_SKIP_INSTALL_LANGUAGES=1 scripts/test 61 joomla-cypress
```

Running only the `user.cy.js` test spec file and watching the progress with NoVNC:
```
scripts/test 52 joomla-cypress tests/e2e/user.cy.js novnc
```

Running the tests with local Cypress GUI:
```
scripts/cypress 60 joomla-cypress local
```

JBT automatically restores the `installation` folder if it is missing and
runs `npm ci` if you use either `scripts/test` or `scripts/cypress`.

The environment variable `CYPRESS_SERVER_UPLOAD_FOLDER`, required for the `installExtensionFromFolder` test,
is set for you.

👉 Restoring the `installation` folder only works once per test run.
  You cannot open the GUI and run `joomla.cy.js` test spec twice.

👉 JBT's Joomla installation (using `scripts/create` or `scripts/database`) disables
  all the 'Behaviour - Backward Compatibility' plugins; see [installation/disableBC.cy.js](installation/disableBC.cy.js)).
  However, when running `joomla-cypress` tests, Joomla is reinstalled and the B/C plugins are not disabled.
  To have the B/C plugins disabled again, you will need to recreate the Joomla instance.

### Versions

Running `scripts/versions` will display all available branches and tags with Joomla versions.
These can be used as arguments for the `scripts/create` command:
```
scripts/versions
```
```
4 Usable Branches from the 'joomla-cms' Repository
    5.4-dev       6.2-dev       6.3-dev       7.0-dev

414 Usable Tags from the 'joomla-cms' Repository
    3.9.0         3.9.0-alpha   3.9.0-beta    3.9.0-beta2   3.9.0-beta3   3.9.0-beta4   3.9.0-rc      3.9.0-rc2
    ...
    6.2.0-alpha3  6.2.0-beta1   6.2.0-beta2   6.2.0-beta3   6.2.0-rc1     6.2.0-rc2
```

**Usable** Joomla development branches refer to the GitHub [joomla-cms](https://github.com/joomla/joomla-cms) repository, including default, active and stale branches in the format `number.number-dev`. See [joomla-cms/branches](https://github.com/joomla/joomla-cms/branches) for details.

### Info

You can retrieve some interesting Joomla Branches Tester status information.
If no argument is provided, all information will be displayed:
```
scripts/info
```
The following example illustrates an installation with three Joomla instances:
* `jbt-310` – Cloned from Joomla 3.10.12 tag, based on PHP 8.0, using MySQL with PDO driver
* `jbt-44` – Grafted 4.4.13 Full Joomla package, running PHP 8.2 with xdebug, using MariaDB with MySQLi driver
* `jbt-54` – Cloned from 5.4-dev branch with additional patches applied, running PHP 8.4 and using PostgreSQL socket
```
Joomla Branches Tester (JBT) version 2.3.1
  Docker version 28.3.2 is running with 18 containers and 52 images
  EnableIPv6: false
Base Containers
  jbt-mysql   is running, ports: 3306/tcp -> 0.0.0.0:7011
  jbt-madb    is running, ports: 3306/tcp -> 0.0.0.0:7012
  jbt-pg      is running, ports: 5432/tcp -> 0.0.0.0:7013
  jbt-mya     is running, ports: 80/tcp -> 0.0.0.0:7002
  jbt-pga     is running, ports: 80/tcp -> 0.0.0.0:7003
  jbt-mail    is running, ports: 1025/tcp -> 0.0.0.0:7225; 1080/tcp -> 0.0.0.0:7004
  jbt-novnc   is running, ports: 8080/tcp -> 0.0.0.0:7005
  jbt-relay   is running, ports: 7025/tcp -> 0.0.0.0:7025
  jbt-cypress is running, ports: 7125/tcp -> 0.0.0.0:7125
  jbt-proxy   is running, ports: 7008/tcp -> 0.0.0.0:7008; 7009/tcp -> 0.0.0.0:7009
jbt-310 Tag 3.10.12
  Container jbt-310 is running, ports: 80/tcp -> 0.0.0.0:7310
  Joomla Version: Joomla! 3.10.12 Stable
  PHP 8.0.30
  Database: Type 'pdomysql', Host 'jbt-mysql', Name 'test_joomla_310'
  /joomla-310: 87MB
  Git Repository joomla-310/
    Remote Origin: https://github.com/joomla/joomla-cms
    Tag: 3.10.12
    Status: 277 changes
jbt-44 ¿Grafted?
  Container jbt-44 is running, ports: 80/tcp -> 0.0.0.0:7044
  Joomla Version: Joomla! 4.4.13 Stable
  PHP 8.2.28
  Database: Type 'mysqli', Host 'jbt-madb', Name 'test_joomla_44'
  /joomla-44: 372MB
jbt-54 Tag 5.4.0-rc1
  Container jbt-54 is running, ports: 80/tcp -> 0.0.0.0:7054; 443/tcp -> 0.0.0.0:7154
  Joomla Version: Joomla! 5.4.0 Development
  PHP 8.4.7 with Xdebug
  Database: Type 'pgsql', Host 'unix:/var/run/postgresql-socket', Name 'test_joomla_54'
  /joomla-54: 872MB
  Git Repository joomla-54/
    Remote Origin: https://github.com/joomla/joomla-cms
JBT Instance History
*** 250516 10:03:04 >>> 'scripts/create.sh 3.10.12 44 54' started
*** 250516 10:14:42 <<< 'scripts/create.sh' finished in 11:38
 
*** 250516 10:20:30 >>> 'scripts/database.sh 310 mysql' started
*** 250516 10:20:44 <<< 'scripts/database.sh' finished in 14 seconds
 
*** 250516 10:44:42 >>> 'scripts/graft.sh 44 /Users/hlu/Downloads/Joomla_4.4.13-Stable-Full_Package.tar.gz' started
*** 250516 10:45:43 <<< 'scripts/graft.sh' finished in 1:01
 
*** 250516 10:47:27 >>> 'scripts/patch.sh 54 joomla-cms-44910' started
*** 250516 10:48:00 <<< 'scripts/patch.sh' finished in 33 seconds
 
*** 250516 10:48:11 >>> 'scripts/database.sh 54 pgsql socket' started
*** 250516 10:48:46 <<< 'scripts/database.sh' finished in 35 seconds
 
*** 250516 10:48:54 >>> 'scripts/xdebug.sh 54 on' started
*** 250516 10:48:55 <<< 'scripts/xdebug.sh' finished in 1 second
```

Optional arguments that can be combined as desired are:
* `instance` to display Joomla Branches Tester instance information only,
* `base` to display information about all base containers only,
* `history` to display JBT activities only,
* version number to display information about this version number web server container only.

For example, to check only JBT instance and `jbt-44` container information:
```
scripts/info instance 44
```

### Check & Logging

Most scripts automatically duplicate their output to a log file in the `logs` folder.
The `scripts/check` command supports searching JBT log files for critical issues or specific information.
You can run `scripts/check` without any arguments to check the latest log file,
or specify a log file name to review a particular log.

Optional Arguments:
* `scripts`: Show only the start and end lines of scripts.
* `jbt`: Show only JBT-specific log messages.

If no argument is provided, the log file will be checked for errors and critical messages by default.

Example to see last file JBT log messages only:
```
scripts/check jbt
```

Sometimes everything appears to be working fine, but errors may still occur.
For example, Joomla JavaScript exceptions might be caught during installation.
As there are numerous log messages, you might overlook them.
However, you can run `scripts/check` after running `scripts/create`,
`scripts/database`, `scripts/patchtester` or `scripts/graft` and you will see the error.
You can then investigate the JavaScript exception in the log file. For example:

```
[6927:1114/174511.623420:INFO:CONSOLE(1230)] "ERROR uncaught:exception err :TypeError: The following error originated from your application code, not from Cypress.
  > Cannot read properties of null (reading 'getAttribute')
```

:fairy: *"There is a second name for the script, which is provided with `scripts/log` if you wish."*

### Cleaning Up

#### Stopping JBT

If JBT is your only Docker workload, you can stop Docker entirely (or use Docker Desktop):
```
sudo service docker stop
```

If you only want to stop all the JBT containers, stop the `joomla-branches-tester` project in Docker Desktop or run:
```
docker compose -p joomla-branches-tester stop
```

#### Starting JBT

Start the `joomla-branches-tester` project in Docker Desktop or run:
```
docker compose -p joomla-branches-tester start
```

### Deleting JBT

To remove all JBT containers and free up gigabytes of disk space from `joomla-*` and related directories run:

```
scripts/clean
```

:warning: Without arguments, everything is deleted immediately, without any further question:
all JBT Docker containers, networks and volumes, all Joomla instances with their databases,
the `joomla-*` directories and all log files except the most recent one.

#### Deleting Joomla Instances

To delete only one or more Joomla instances, e.g. [additional instances](#additional-instances), give them as arguments:

```
scripts/clean b54 c54
```

For each given instance, the Docker container (e.g. `jbt-b54`), its entry in `docker-compose.yml`,
the database (e.g. `test_joomla_b54`) and the directories `joomla-b54` and `installation/joomla-b54` are deleted.
The base containers and all other Joomla instances remain.
This is also done without any further question.
An instance can be created again at any time, e.g. with `scripts/create recreate b5.4.8`.

## Database and File System Consistency

The entire database content of the Joomla instance will be lost during the Joomla installation,
including any customisations or extensions installed.
For example, if you have installed the Joomla Patch Tester or made specific configuration changes,
these will need to be reinstalled or reapplied afterwards.

The following operations will break database and file system consistency,
as the Joomla database will be recreated:
* `scripts/database`
* `scripts/create` and `scripts/create recreate`
* `scripts/import`
* `scripts/test` running `Installation.cy.js` from Joomla System tests or `joomla-cypress`
* `scripts/cypress` running `Installation.cy.js` from Joomla System tests or `joomla-cypress`

Grafting a Joomla package with `scripts/graft` will break database consistency with the file system.
You will lose all additionally installed extensions, as the files will be overwritten by those from the package.
This means that, in this case, consistency is broken from the file system.

Switching between PHP versions using `scripts/php` or
enabling/disabling Xdebug with `scripts/xdebug` does not affect consistency.
The Joomla files and the database remain unchanged.

If you've used `scripts/patchtester` to install the Joomla Patch Tester,
remember that it’s a Joomla extension.
To protect you, `scripts/database` (which is also used by `scripts/create`)
will clear the autoload classes cache file and remove all `com_patchtester`
directories to prevent issues during the next installation.
After that, you'll need to reinstall the Joomla Patch Tester using `scripts/patchtester`.

:fairy: *"The first step `Installation.cy.js` of the Cypress based Joomla System Tests is excluded if you run all `system` test specs.
          But currently (October 2026) the Joomla System Tests do not work independently.
          A Joomla installation step is required before running the Joomla System Tests a second time."*

## Trouble-Shooting

1. To fully grasp the process, it's helpful to both see the diagrams and read the explanations provided.
2. Simply try running it a second time. All scripts are designed to be run multiple times without issues.<br />
   On `scripts/create`, if you see the log message `Base installation is completed`,
   you can use the `recreate` option if one Joomla instance fails during installation.
3. One advantage of Docker and scripting: you can easily start fresh.
   As Roy from The IT Crowd says, *"Have you tried turning it off and on again?"*
   It takes just 6 minutes on a entry-level MacBook Air M3 to delete everything and
   create the 10 containers with Joomla 5.4-dev branch.
   ```
   scripts/create 54
   ```
4. Check the Docker container logs to monitor activity.
   For example, the `jbt-relay` container logs will display information about receiving and delivering emails.
   ```
   docker logs jbt-relay
   ```
   ```
   2024-08-22 10:09:34,082 - INFO - SMTP relay running on port 7025 and forwarding emails...
   2024-08-22 10:21:45,082 - INFO - ('192.168.65.1', 31625) >> b'MAIL FROM:<admin@example.com>'
   2024-08-22 10:21:45,083 - INFO - ('192.168.65.1', 31625) >> b'RCPT TO:<test@example.com>'
   2024-08-22 10:21:45,219 - INFO - Email forwarded to host.docker.internal:7125
   2024-08-22 10:21:45,345 - INFO - Email forwarded to host.docker.internal:7225
   2024-08-22 10:21:45,346 - ERROR - Failed to forward email to host.docker.internal:7325: [Errno 111] Connection refused
   ```
   An email is received by `jbt-relay:7025` and delivered to the Cypress container `smtp-tester` listening on
   `jbt-cypress:7125`, delivered to the mail catcher listening on `jbt-mail:7225`,
   and could not be delivered to the locally running Cypress GUI `smtp-tester` listening on `localhost:7325` (equivalent host names are used for clarity).
5. Run a script with the option `-x` to enable detailed debugging output that shows each command
   executed along with its arguments. You have to use the `.sh` variant, for example:
   ```
   bash -x scripts/pull.sh 53
   ```
6. It is generally recommended to use the latest patch level of a Joomla version and the highest compatible PHP version possible.
7. Always use the latest version of Docker software. And I mean it – do it, I’m not joking here!
8. And always keep JBT up to date. You’ll get a reminder when you run `scripts/info`, and you should run `git pull` to stay current.
9. If you need to cancel a running script, send an interrupt by pressing **\<Ctrl\> + \<C\>** together.
   You may need to press the keys multiple times to fully stop the process.

   Automated Cypress System Test runs may persist even after the `scripts/test` process is terminated.
   If you attempt to run another Cypress System Tests,
   you might encounter the: `Error: listen EADDRINUSE: address already in use :::7125`.
   To stop the still-running Cypress System Tests, use the command: `docker restart jbt-cypress`.
10. Open an [issue](../../issues).

## Limitations

* The different Joomla versions exist in parallel, but the test runs sequentially, as there is the one Cypress container used.
* Database server versions cannot be changed.
* Dual stack IPv6 networking is used only within Docker.
* The predefined port range run from 7000 to 7999. If another service is already using this range, it may cause a conflict. → [#3](https://github.com/muhme/joomla-branches-tester/issues/3)
* Usable Joomla Git tags start with `3.9.0` (for earlier versions `apt-get update` does not work so easily).
* Tests `phan` and `integration` are not implemented yet. → [#4](https://github.com/muhme/joomla-branches-tester/issues/4)

## More Information

* **Join the Discussion**: Connect with the community on Mattermost in the [joomla-branches-tester](https://joomlacommunity.cloud.mattermost.com/main/channels/joomla-branches-tester) channel.
* **Watch the presentation**: Learn about the architecture and see a live demo in the [JoomlaDay DACH, September 2024 presentation](https://www.joomla.de/wissen/joomla-event-videos/joomla-day-deutschland/jd24dach-joomla-branches-tester) (German with optional English subtitles on YouTube).

## License

Distributed under the GNU General Public License version 2 or later, see [LICENSE](LICENSE)

If it is used, I would like to pass it on to the Joomla! project.

## Acknowledgements

Many thanks to everyone who supports this project by contributing code, testing, reporting bugs,
suggesting improvements and providing valuable feedback. Your help makes JBT better for everyone.

Many thanks to all contributors, especially:
* [@brianteeman](https://github.com/brianteeman)
* [@alikon](https://github.com/alikon)

## Contact

Don't hesitate to ask if you have any questions or comments. If you encounter any problems or have suggestions for enhancements, please feel free to [open an issue](../../issues).

"A day without a smile is a wasted day." :smile:<br />
Charlie Chaplin
