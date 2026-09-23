# lib/system_packages/placeholders.sh (fragment)

Fills the machine's own details into a third-party repo's URLs. Each repo setup
file expands every URL it reads out of a repo config, so a single config serves
every distro and architecture: {distro}, {arch}, {version} and {codename}
become what detection found.

  "https://dl.example.com/{distro}/{codename}"  ->  "https://dl.example.com/ubuntu/noble"

## Private functions

- `__system_packages__expand_placeholders`

