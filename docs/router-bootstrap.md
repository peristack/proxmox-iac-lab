# Router bootstrap (one-time, by hand)

`router.yml` talks to the MikroTik router through the **RouterOS API over TLS** (`api-ssl`, port 8729).
Before Ansible can connect, the router needs a dedicated user, a certificate and a firewall exception.
This is the only manual step of the project; it is run once over SSH from an admin host.

Example addresses: router `10.10.10.1`, control node `10.10.10.4`.

```routeros
# 1. A group with only the policies the API needs, and a user that may only log in from the control node
/user group add name=automation policy=read,write,api
/user add name=ansible group=automation address=10.10.10.4/32 password="<strong password>"

# 2. Own CA + server certificate for api-ssl (so Ansible can verify the router: validate_certs: true)
/certificate add name=lab-ca common-name=lab-ca key-usage=key-cert-sign,crl-sign days-valid=3650
/certificate sign lab-ca
/certificate add name=router-api common-name=10.10.10.1 subject-alt-name=IP:10.10.10.1 days-valid=825
/certificate sign router-api ca=lab-ca

# 3. api-ssl on, only reachable from the control node; plain-text api off
/ip service set api-ssl certificate=router-api address=10.10.10.4/32 disabled=no
/ip service set api disabled=yes

# 4. Firewall exception: it must sit ABOVE the final "drop everything else" rule of the input chain
/ip firewall filter add chain=input protocol=tcp dst-port=8729 src-address=10.10.10.4 \
    action=accept comment="Ansible api-ssl from the control node"
/ip firewall filter print where chain=input
/ip firewall filter move <number of the new rule> destination=<number of the final drop>

# 5. Export the CA certificate (public part only)
/certificate export-certificate lab-ca file-name=lab-ca
```

Copy the CA to the control node as `ansible/router-ca.crt` (ignored by Git), e.g. with
`scp admin@10.10.10.1:lab-ca.crt ansible/router-ca.crt`, or print it in the RouterOS CLI with
`:put [/file get lab-ca.crt contents]` and paste it.

Check from the control node before running Ansible:

```bash
nc -zv 10.10.10.1 8729
openssl s_client -connect 10.10.10.1:8729 -CAfile ansible/router-ca.crt </dev/null 2>/dev/null | grep 'Verify return code'
# Verify return code: 0 (ok)
```

> **Gotcha:** a rule added with a plain `add` lands at the end of the chain, *after* the final drop,
> so it never matches. `place-before=[find ...]` can fail with *"invalid internal item number"*;
> `move` with the numbers from `print` is reliable. Always re-check the order.
