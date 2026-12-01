#!/usr/bin/env bash
# make-inventory.sh - build the Ansible inventory from the OpenTofu outputs.
# YAML is a superset of JSON, so jq can write the inventory directly.
set -euo pipefail
cd "$(dirname "$0")"

CONTROL_NODE="${CONTROL_NODE:-control}"   # inventory name of this machine (syslog collector)
ROUTER_NAME="${ROUTER_NAME:-gw-router}"

tofu -chdir=../opentofu output -json | jq --arg ctl "$CONTROL_NODE" --arg rtr "$ROUTER_NAME" '{
  all: { children: {
    web:       { hosts: (.hosts.value | to_entries | map({key, value: {ansible_host: .value}}) | from_entries) },
    collector: { hosts: { ($ctl): { ansible_connection: "local" } } },
    routers:   { hosts: { ($rtr): { ansible_host: .router.value } } }
  } } }' > inventory.yml

echo "inventory.yml: $(jq -r '.all.children.web.hosts | keys | join(", ")' inventory.yml)"

# The servers were (re)created by OpenTofu: forget their old SSH host keys.
# Only for the addresses just built - for any other host, a changed key means
# "someone may be impersonating it" and must not be silenced.
for ip in $(jq -r '.all.children.web.hosts[].ansible_host' inventory.yml); do
  ssh-keygen -R "$ip" >/dev/null 2>&1 || true
done
