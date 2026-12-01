# Requires PROXMOX_VE_API_TOKEN in the environment, e.g.
#   export PROXMOX_VE_API_TOKEN="$(cat ~/.pve-token)"
TOFU    := tofu -chdir=opentofu
ANSIBLE := cd ansible &&

.PHONY: help init plan apply inventory configure check router up rebuild destroy lint

help:          ## Show this help
	@grep -E '^[a-z]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-10s %s\n", $$1, $$2}'

init:          ## Download the provider and Ansible collections
	$(TOFU) init
	$(ANSIBLE) ansible-galaxy collection install -r requirements.yml

plan:          ## Show what OpenTofu would change
	$(TOFU) plan -out=web.tfplan

apply:         ## Apply the saved plan
	$(TOFU) apply web.tfplan

inventory:     ## Build the Ansible inventory from the OpenTofu outputs
	./ansible/make-inventory.sh

configure: inventory ## Configure collector + servers
	$(ANSIBLE) ansible-playbook site.yml

check: inventory ## Dry run with diff (no changes)
	$(ANSIBLE) ansible-playbook site.yml --check --diff

router:        ## Apply the router desired state
	$(ANSIBLE) ansible-playbook router.yml

up: plan apply configure ## Create and configure everything

rebuild:       ## Destroy and recreate the servers from scratch, timed
	time sh -c '$(TOFU) destroy -auto-approve && $(TOFU) apply -auto-approve && ./ansible/make-inventory.sh && cd ansible && ansible-playbook site.yml'

destroy:       ## Destroy the servers
	$(TOFU) destroy

lint:          ## Format and lint checks (same as CI)
	$(TOFU) fmt -check -recursive
	yamllint .
	$(ANSIBLE) ansible-lint
