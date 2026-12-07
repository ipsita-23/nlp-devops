# NL2SQL DevOps lab

Terraform provisions two Ubuntu 24.04 VMs. Use `devops/terraform` for x86-64 Linux with KVM and `devops/terraform-macos` for Apple Silicon with Lima. Both use the same Puppet catalogs, Nginx proxy, and Nagios checks. Puppet reapplies the staged catalog every 30 minutes.

Each Terraform directory follows the report’s six-file layout. The files cover provider settings (`providers.tf`), inputs (`variables.tf`), networking (`network.tf`), VMs and disks (`compute.tf`), access rules (`security.tf`), and deployment outputs (`outputs.tf`).

## Apple Silicon macOS

Install Terraform 1.8+, Lima 2.2+, and Python 3. The Lima VMs use macOS Virtualization with 3 GiB RAM for the app and 1 GiB for ops. From the repository root, run:

```bash
terraform -chdir=devops/terraform-macos init
terraform -chdir=devops/terraform-macos plan -out=lab.tfplan
terraform -chdir=devops/terraform-macos apply lab.tfplan
NL2SQL_PLATFORM=macos devops/bin/deploy HEAD
NL2SQL_PLATFORM=macos devops/bin/verify
```

Lima connects the guests over its private `user-v2` network. Deployment installs Puppet if needed, reads the guest IPs, and configures Nagios and NRPE. Rerun deployment if Lima assigns either VM a new address.

To reuse a downloaded Ubuntu 24.04 ARM64 cloud image, set `ubuntu_image` to its absolute path in `devops/terraform-macos/terraform.tfvars`.

Terraform invokes Lima's CLI and tracks the VM definitions in the macOS root's state. VM definition changes replace the affected guest. Use the verification script to check that both guests and their services are running.

```bash
ssh -F "$(limactl list --format '{{.SSHConfigFile}}' nl2sql-ops-node)" \
  -N -L 8081:127.0.0.1:80 lima-nl2sql-ops-node
```

Open `http://127.0.0.1:8080` for the app. While the SSH tunnel is running, open `http://localhost:8081/nagios4/` for the dashboard.

## x86-64 Linux with KVM

| Node | IP | Resources | Services |
| --- | --- | --- | --- |
| app-node | 192.168.56.10 | 2 vCPU, 4 GiB RAM, 20 GiB disk | Nginx, Uvicorn, SQLite backup timer, NRPE |
| ops-node | 192.168.56.20 | 2 vCPU, 2 GiB RAM, 20 GiB disk | Nagios Core and its web UI |

The libvirt host uses 192.168.56.1. NAT gives both guests outbound access for packages and MiniLM. The guest firewall allows SSH from the libvirt host, app HTTP from the lab subnet, and NRPE from ops-node. Use an SSH tunnel for the Nagios dashboard.

### Provision and deploy

Run these commands on an x86-64 Linux workstation with KVM, libvirt, an active libvirt storage pool named `default`, Terraform 1.8+, Git, SSH, and Python 3. The operator needs access to `qemu:///system`. Check that `192.168.56.0/24` is free and that `~/.ssh/id_ed25519.pub` exists. Set `TF_VAR_ssh_public_key_file` for another public-key path and use the matching private key through your SSH configuration.

From the repository root, run:

```bash
terraform -chdir=devops/terraform init
terraform -chdir=devops/terraform fmt -check
terraform -chdir=devops/terraform validate
terraform -chdir=devops/terraform plan -out=lab.tfplan
terraform -chdir=devops/terraform apply lab.tfplan
terraform -chdir=devops/terraform output -json hosts > devops/lab_hosts.json
devops/bin/deploy HEAD
```

Verify the guest SSH host keys on first connection. If a guest is still booting, wait for SSH and rerun `deploy`. The deployment sends a Git archive over SSH and works with a private GitHub repository. Each VM stages the commit under `/opt/nl2sql/staged`. The app release lives in `/opt/nl2sql/releases/<commit>` and the active release is selected atomically through `/opt/nl2sql/current`.

The app node builds the existing frontend with Node.js 22 and installs the Python requirements with a CPU PyTorch wheel. Puppet seeds the shared SQLite database on first deploy and caches MiniLM for offline service starts. The optional neural classifier can be installed as `/opt/nl2sql/shared/models/intent_classifier.pt`. Make it readable by `nl2sql` and restart the service. With the bundled files, Nagios reports **WARNING** for rule-based intent detection while the app remains healthy.

### Verify

```bash
devops/bin/verify
```

The verification checks Terraform and Puppet for drift, validates Nagios, runs an NRPE check from ops-node, and exercises the frontend, health, schema and a five-row query. Nagios also runs the smoke check periodically. Its separate JSON health check returns **CRITICAL** when the request fails or the response is unhealthy.

Forward the dashboard's loopback-only HTTP port over SSH:

```bash
ssh -N -L 8081:127.0.0.1:80 ubuntu@192.168.56.20
```

Open `http://localhost:8081/nagios4/`. Nagios records state changes in the dashboard and log. Run `devops/bin/verify --restart-drill` to terminate the Uvicorn process and verify that systemd assigns a new PID and the query path recovers. A fast restart may complete before Nagios polls. For a sustained outage drill, temporarily stop Nginx through three failed checks, then start it and verify recovery.

## Roll back and recover

On macOS, prefix deploy and verify with `NL2SQL_PLATFORM=macos` and use `devops/terraform-macos` for Terraform commands. On either platform, deploy takes a Git commit as its release.

- **Application and Puppet** — Run `devops/bin/deploy <previous-commit>` for a previously deployed commit containing the wrapper. The deploy reuses the built release and pins that commit for subsequent Puppet runs. Shared SQLite data survives the switch.
- **SQLite** — The backup timer creates a verified daily snapshot under `/opt/nl2sql/backups` and retains roughly two weeks. Run `sudo systemctl start nl2sql-backup.service` for an on-demand snapshot. To restore on app-node, verify the chosen snapshot with `sqlite3 -readonly SNAPSHOT 'PRAGMA quick_check;'`, then stop `nl2sql`. Use `sudo install -o nl2sql -g nl2sql -m 0640 SNAPSHOT /opt/nl2sql/shared/academic.db.restore` and move that file over `academic.db` with `sudo mv`. Start `nl2sql` and rerun the smoke check.
- **Terraform** — Back up the local state and copy database snapshots off the VM before changing infrastructure. To revert an infrastructure change, plan from the previous Terraform configuration against the current state and review resource replacements before applying. Use the state backup to recover lost state for the same actual resources.
- **Teardown** — After exporting data and backups you want to keep, run `terraform -chdir=devops/terraform destroy` to remove the lab VMs, disks and network.
