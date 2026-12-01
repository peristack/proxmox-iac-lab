# Proxmox IaC Lab — OpenTofu + Ansible + Elastic + RouterOS

[![CI](https://github.com/peristack/proxmox-iac-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/peristack/proxmox-iac-lab/actions/workflows/ci.yml)
![OpenTofu](https://img.shields.io/badge/OpenTofu-1.10%2B-FFDA18?logo=opentofu&logoColor=black)
![Ansible](https://img.shields.io/badge/Ansible-core%202.19%2B-EE0000?logo=ansible&logoColor=white)
![Proxmox](https://img.shields.io/badge/Proxmox%20VE-9-E57000?logo=proxmox&logoColor=white)
![Elastic](https://img.shields.io/badge/Elastic%20Agent-8.19-005571?logo=elastic&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-blue)

**Infrastructure *and* operations as code for a small monitored network.**
OpenTofu creates the servers on Proxmox VE, Ansible configures them, plugs them into the
logging and monitoring stack (rsyslog + Elastic Fleet) and keeps a shared MikroTik router in
its desired state. Every server can be destroyed and rebuilt from scratch — already monitored —
in **under 5 minutes**, with a single command.

---

## Architecture

```mermaid
flowchart LR
  subgraph CN["Control node"]
    T["OpenTofu"] -- "outputs" --> INV["make-inventory.sh"] --> A["Ansible"]
    C[("rsyslog<br/>collector")]
  end

  T -- "API token · TLS verified" --> PVE["Proxmox VE"]
  PVE --> W1["web-01 · LXC"]
  PVE --> W2["web-02 · LXC"]

  A -- "SSH (keys only)" --> W1 & W2
  A -- "local" --> C
  A -- "RouterOS api-ssl · own CA" --> R["MikroTik router"]

  W1 & W2 -- "syslog TCP · RFC 5424" --> C
  W1 & W2 -- "Elastic Agent" --> F["Fleet Server /<br/>Elasticsearch"]
  R -- "syslog · IPFIX" --> C & F
```

## What it does

| Step | Tool | Result |
|------|------|--------|
| 1. Provision | **OpenTofu** (`bpg/proxmox`) | Unprivileged Debian 13 LXC containers, static IPs, SSH key injected. Defined as a `map` with `for_each`, so servers are added/removed by name. |
| 2. Inventory | `make-inventory.sh` + `jq` | The Ansible inventory is **generated from the OpenTofu outputs** — no address is written twice. |
| 3. Collector | Ansible role `collector` | The central rsyslog server learns to accept the new hosts (`$AllowedSender`), config validated with `rsyslogd -N1` before restarting. |
| 4. Base config | Ansible role `base` | Time zone, packages, key-only SSH (validated with `sshd -t`), log forwarding over TCP with an in-memory queue (no loss while the collector restarts), MOTD. |
| 5. Monitoring | Ansible role `elastic_agent` | Elastic Agent pinned to the stack version (`dpkg hold`), enrolled in Fleet **only if not already enrolled**, token kept in Ansible Vault. |
| 6. Network | `router.yml` | Identity, SNMP, remote logging, IPFIX targets and service hardening on the router through the TLS API, reporting insecure services still on. |

## Highlights

- **Least privilege everywhere** — a Proxmox API token restricted to container management
  (plus `SDN.Use` on the bridge zone); a RouterOS user whose group only has `read,write,api`
  and that may only log in from the control node; api-ssl reachable from one IP only.
- **TLS verified end to end** — Proxmox CA trusted on the control node, own CA on the router
  (`validate_certs: true`), Fleet Server verified with the internal CA.
- **Idempotent** — a second `ansible-playbook site.yml` run reports `changed=0`; `--check --diff`
  is used before every real change.
- **Safe on shared equipment** — the router playbook uses `handle_absent_entries: ignore` and
  `handle_entries_content: ignore`, so it only manages its own entries and never deletes
  anything configured by others.
- **Drift detection** — a value changed by hand on the router is reported and reverted on the
  next run; a server changed by hand in Proxmox shows up in `tofu plan`.
- **No secrets in Git** — tokens and passwords live in Ansible Vault / environment variables;
  state, inventories, certificates and vault files are ignored (see `.gitignore`).
- **CI** — `tofu fmt` + `tofu validate`, `yamllint` and `ansible-lint` (*production* profile)
  on every push.

## Results (measured in the lab)

| Metric | Value |
|--------|-------|
| Full rebuild of 2 servers (destroy → create → configure → enrolled in Fleet) | **4 min 42 s** |
| OpenTofu destroy / create | ~5 s / ~35 s |
| Second Ansible run | `changed=0` |
| Logs reaching the collector with the right time zone | ✔ (RFC 5424 timestamps) |
| New servers flagged by the network "new device" detection rule | ✔ both, automatically |
| First run of `router.yml` on the already configured router | only 1 change (identity) |

Most of the rebuild time is package installation (apt + Elastic Agent); the infrastructure
itself is up in well under a minute.

## Repository layout

```
.
├── opentofu/
│   ├── versions.tf               # provider + version pinning
│   ├── variables.tf              # everything environment-specific
│   ├── main.tf                   # LXC containers (for_each)
│   ├── outputs.tf                # hosts + router -> Ansible inventory
│   └── terraform.tfvars.example
├── ansible/
│   ├── ansible.cfg
│   ├── make-inventory.sh         # inventory from `tofu output -json`
│   ├── site.yml                  # collector + servers
│   ├── router.yml                # MikroTik desired state
│   ├── group_vars/               # settings (+ vault.yml.example for secrets)
│   └── roles/
│       ├── base/                 # tz, packages, sshd hardening, rsyslog forwarding
│       ├── collector/            # rsyslog $AllowedSender on the central collector
│       └── elastic_agent/        # install, pin and enroll Elastic Agent
├── docs/router-bootstrap.md      # one-time router setup (user, CA, api-ssl, firewall)
├── Makefile
└── .github/workflows/ci.yml
```

## Getting started

**Requirements:** OpenTofu ≥ 1.8, Ansible core ≥ 2.19, `jq`; a Proxmox VE node with a Debian 13
LXC template; an Elastic Stack with Fleet Server; a MikroTik router (RouterOS 7).

```bash
# 1. Credentials (never committed)
export PROXMOX_VE_API_TOKEN="$(cat ~/.pve-token)"   # user@realm!token=secret
ssh-keygen -t ed25519 -f ~/.ssh/iac_lab -C "iac automation"
echo 'a-long-random-passphrase' > ~/.vault-pass && chmod 600 ~/.vault-pass

# 2. Settings
cp opentofu/terraform.tfvars.example opentofu/terraform.tfvars    # edit it
$EDITOR ansible/group_vars/all.yml ansible/group_vars/routers/main.yml
cd ansible
ansible-vault encrypt_string --name fleet_enrollment_token > group_vars/web/vault.yml
ansible-vault encrypt_string --name router_password       > group_vars/routers/vault.yml
cd ..

# 3. Run
make init
make up          # plan -> apply -> inventory -> configure
make router      # after docs/router-bootstrap.md
make rebuild     # destroy and recreate everything, timed
```

Run `make` to list every target.

## Lessons learned

Real problems found while building this, and how they were solved:

1. **A missing permission is the best documentation.** Removing `SDN.Use` from the token makes
   container creation fail with `403 Permission check failed (/sdn/zones/localnetwork/vmbr0, SDN.Use)`:
   on recent Proxmox VE versions even a plain Linux bridge needs it.
2. **Logs one hour off.** Classic BSD syslog (RFC 3164) timestamps carry no time zone. Switching
   the forwarder to `RSYSLOG_SyslogProtocol23Format` (RFC 5424) fixed it — and it is correct all year,
   not just in winter.
3. **Adapt the code to the real system, then prove it with `--diff`.** The collector's allow-list lived
   in a different file than expected; the role was parametrised and `--check --diff` confirmed that only
   the two new addresses would be added.
4. **`no_log` hides the reason for failures too.** Fleet enrollment failed silently: the vaulted token
   had been pasted wrong (94 chars instead of 60). Diagnosed *without printing the secret* — by checking
   its length and Fleet Server's `/api/status` — and fixed.
5. **A `when:` that skips silently is a bug waiting to happen.** On one host the freshly installed agent
   did not answer `status` yet, so `'Not enrolled' in stdout` was false and enrollment was skipped.
   The next run fixed it; the lesson is to check exactly what a condition tests.
6. **Firewall rule order matters.** The api-ssl exception was first added *after* the input chain's final
   drop, where it never matches. Moved above it and verified with `nc` and `openssl s_client`
   (`Verify return code: 0`).
7. **Rebuilding changes identities.** New MAC addresses (the network detection rule flagged them as new
   devices), new SSH host keys (the inventory script forgets *only* those), and new Fleet agent IDs —
   the old agents stay as offline ghosts until removed with `POST /api/fleet/agents/bulk_unenroll`
   (`revoke: true`). Destroying a server includes cleaning up its registrations.

## Possible improvements

- Remote state backend with locking (S3-compatible / HTTP) instead of local state.
- Retry the agent status check (`until:`) instead of relying on a single read.
- Automate the Fleet clean-up of destroyed hosts as a playbook.
- Molecule tests for the roles.

## Context

Built as a hands-on lab for a university network-management course, on top of an existing
environment (Proxmox VE, a shared MikroTik router, an Elastic Stack and an rsyslog collector).
Addresses, host names and identifiers in this repository are **examples**, not the real ones.

## License

[MIT](LICENSE)
