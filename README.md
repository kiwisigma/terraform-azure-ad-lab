# Azure Active Directory Lab

![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.5-844FBA?logo=terraform&logoColor=white)
![Azure](https://img.shields.io/badge/Azure-azurerm_~%3E4.0-0078D4?logo=microsoftazure&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-AD_DS-5391FE?logo=powershell&logoColor=white)
![Status](https://img.shields.io/badge/status-active-brightgreen)

Infrastructure-as-code lab that provisions a Windows Server 2022 Domain Controller in Azure with Terraform, then uses PowerShell to promote it to Active Directory Domain Services (AD DS) and bulk-create domain users — end to end, with no manual clicking in the Azure Portal.

This project was built to demonstrate a repeatable, version-controlled workflow for standing up a Windows Server / Active Directory environment in the cloud, and to serve as a hands-on reference for core AD administration tasks (forest creation, OU structure, user provisioning).

## Overview

Running `terraform apply` provisions an isolated virtual network in Azure and a single Windows Server 2022 VM inside it, locked down so that RDP is only reachable from one allow-listed IP address. Once the VM is up, two PowerShell scripts take over:

1. **`Install-ADDS.ps1`** installs the AD DS Windows feature and promotes the server into the first domain controller of a brand-new forest (`lab.local` / `LAB`).
2. **`New-LabUsers.ps1`** reads a CSV of users, creates a dedicated organizational unit, and provisions each account in Active Directory — skipping anyone who already exists, so the script is safe to re-run.

A companion generator, **`New-SampleUsers.ps1`**, produces a randomized CSV of sample users so the lab can be exercised without needing a real HR export.

## Architecture

![Architecture Diagram](screenshots/architecture-diagram.png)

<details>
<summary>Mermaid source (renders directly on GitHub)</summary>

```mermaid
flowchart TB
    subgraph Azure["Azure Subscription: azure-lab"]
        subgraph RG["Resource Group: rg-ad-lab"]
            subgraph VNet["Virtual Network 10.0.0.0/16"]
                subgraph Subnet["Subnet 10.0.1.0/24"]
                    NIC["Network Interface\n10.0.1.4 (static)"]
                    VM["azurerm_windows_virtual_machine\nvm-dc-rg-ad-lab (DC01)\nWindows Server 2022"]
                    NIC --- VM
                end
                NSG["Network Security Group\nAllowRDP: TCP/3389 from admin IP only"]
                NSG -. associated with .- NIC
            end
            PIP["Public IP (Static, Standard SKU)"]
        end
    end

    Admin["Administrator\n(allow-listed public IP)"] -- "RDP :3389" --> PIP --> NIC

    VM --> ADDS["Install-ADDS.ps1\nPromotes VM to first DC of\nforest lab.local (NetBIOS: LAB)"]
    ADDS --> OU["OU: LabUsers"]
    CSV["users.csv\n(New-SampleUsers.ps1)"] --> Users["New-LabUsers.ps1\nBulk-creates AD users\n(idempotent)"]
    Users --> OU
```

</details>

## Tech Stack

| Layer | Tool |
|---|---|
| Infrastructure provisioning | Terraform `>= 1.5`, provider `hashicorp/azurerm ~> 4.0` |
| Cloud platform | Microsoft Azure (Resource Groups, Virtual Network, NSG, Public IP, Windows VM) |
| Operating system | Windows Server 2022 Datacenter: Azure Edition |
| Directory services | Active Directory Domain Services (AD DS), promoted via PowerShell |
| Automation / configuration | PowerShell (`ActiveDirectory` module, `Install-WindowsFeature`, `Install-ADDSForest`) |
| State management | Local Terraform state (`terraform.tfstate`) — no remote backend |
| Version control | Git / GitHub |

## Repository Structure

```
terraform-azure-ad-lab/
├── main.tf                     # Resource group
├── providers.tf                # Terraform + azurerm provider version pins
├── variables.tf                # Input variables (region, VM size, admin creds, RDP CIDR)
├── vm.tf                        # Networking (VNet/subnet/NSG/NIC/public IP) + the DC VM
├── outputs.tf                   # Resource group ID/location, VM public IP, ready-to-use RDP command
├── terraform.tfvars.example     # Template for local tfvars (copy -> terraform.tfvars)
├── .debug-dev.sh                 # Thin wrapper: terraform init + whatever args you pass (plan/apply/destroy)
├── scripts/
│   ├── Install-ADDS.ps1          # Promotes the VM to the first DC of a new forest
│   ├── New-LabUsers.ps1          # Idempotent bulk user creation from a CSV
│   └── New-SampleUsers.ps1       # Generates a randomized sample users.csv
├── users.csv                     # Sample user data (generated, not real PII)
└── screenshots/                  # Diagram + evidence of a working deployment
```

## Prerequisites

- An Azure subscription and the [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli), authenticated via `az login`
- [Terraform](https://developer.hashicorp.com/terraform/install) `>= 1.5`
- An RDP client (e.g., Windows' built-in Remote Desktop Connection / `mstsc`) to reach the VM
- Your current public IP address (`curl ifconfig.me`), so RDP can be locked down to it

## Getting Started

### 1. Clone and configure

```bash
git clone https://github.com/kiwisigma/terraform-azure-ad-lab.git
cd terraform-azure-ad-lab
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` and set `allowed_rdp_source_cidr` to your own public IP (as a `/32`). This file is gitignored, so your IP never ends up in source control.

### 2. Deploy the infrastructure

```bash
az login --tenant <your-tenant-id>
./.debug-dev.sh init
./.debug-dev.sh apply
```

Terraform will prompt for `admin_password` (it has no default, by design — the password is never hardcoded or committed). Provisioning takes a few minutes; the output includes a ready-to-paste `rdp_command`.

### 3. Connect to the VM

```bash
mstsc /v:<vm_public_ip>
```

Log in with the `admin_username` / `admin_password` set above.

### 4. Promote the VM to a Domain Controller

From an elevated PowerShell session on the VM:

```powershell
.\Install-ADDS.ps1
```

This installs the AD DS role, prompts for a DSRM (Directory Services Restore Mode) recovery password, and calls `Install-ADDSForest` to create a new forest (`lab.local` / `LAB`). The server reboots automatically to complete the promotion.

### 5. Bulk-create domain users

Generate a sample dataset (or supply your own CSV with `FirstName,LastName,Department` columns), then run the creation script:

```powershell
.\New-SampleUsers.ps1 -Count 100
.\New-LabUsers.ps1 -CsvPath .\users.csv -DefaultPassword (Read-Host -AsSecureString "Default password")
```

`New-LabUsers.ps1` creates a `LabUsers` OU (if it doesn't already exist) and provisions one AD account per CSV row, deriving a SAM account name from first-initial + last name (e.g., `John Doe` → `jdoe`). Every user is created with `ChangePasswordAtLogon`, and the script checks `Get-ADUser` before creating each account, so re-running it against the same CSV is a no-op for existing users.

## Security Considerations

- **RDP is not open to the internet.** The NSG's only inbound rule allows TCP/3389 from a single, explicitly configured CIDR — never `*` in practice (the `*` default in `variables.tf` exists only to force you to set a real value in `terraform.tfvars`).
- **No secrets in source control.** `admin_password` has no default and must be supplied at apply-time or via an environment variable; `terraform.tfvars` (which holds your real IP) is gitignored, with `terraform.tfvars.example` committed as a template.
- **Local Terraform state.** This is a single-operator lab, so state is kept on disk rather than in a remote backend (e.g., Azure Storage) — a deliberate scope decision, not an oversight. A team environment would move to remote state with locking.

## Cost Management

Every resource is tagged `managed_by = terraform` / `project = ad-lab` for easy identification in the Azure Portal or Cost Management. Since the VM is billed per second while running, the lab is designed to be torn down between sessions:

```bash
./.debug-dev.sh destroy
```

To pause without losing the deployment (and its Terraform state), deallocate the VM instead of destroying it:

```bash
az vm deallocate --name vm-dc-rg-ad-lab --resource-group rg-ad-lab
```

## Screenshots

Captured from a full end-to-end deployment:

**AD DS role installation & domain controller promotion** — running `Install-ADDS.ps1` over RDP; the AD DS Windows feature installs and the server is promoted to the first domain controller of the new `lab.local` forest.

![AD DS installation](screenshots/01-adds-install.png)

**Active Directory Users and Computers — `lab.local`** — the new forest with `DC01` registered under Domain Controllers and the `LabUsers` OU in place.

![Domain controller in ADUC](screenshots/02-domain-controller-aduc.png)

**Bulk-created domain users** — the `LabUsers` OU populated with accounts generated from `users.csv` by `New-LabUsers.ps1`.

![Bulk-created users](screenshots/03-labusers-bulk-created.png)

**Server roles verified on the DC** — Server Manager on `DC01` showing the AD DS, DNS, and File & Storage roles installed and healthy after promotion.

![Server Manager roles](screenshots/04-server-manager-roles.png)

## Lessons Learned

- `Standard_B2s` occasionally returns `SkuNotAvailable` in `eastus` depending on regional capacity; `variables.tf` documents `Standard_D2s_v3` as a fallback SKU.
- Windows Server's `Install-ADDSForest` requires a reboot to complete role installation before promotion can run — `Install-ADDS.ps1` checks `RestartNeeded` and stops cleanly rather than promoting on a dirty state.
- Idempotency matters even in a throwaway lab: `New-LabUsers.ps1` checks `Get-ADUser`/`Get-ADOrganizationalUnit` before creating anything, so the same CSV can be re-run safely after a partial failure.

## Why This Matters

This lab is a small-scale model of a problem every organization running Windows infrastructure eventually faces: standing up and staffing a directory service without it becoming a manual, error-prone chore.

- **Eliminates configuration drift.** Clicking through the Azure Portal to build a VNet, NSG, and VM produces a slightly different result every time — a missed tag, a forgotten firewall rule, an inconsistent naming convention. Defining the environment in Terraform means the infrastructure that gets deployed in a disaster-recovery scenario is provably identical to what's running today, because it's generated from the same source, not from memory.
- **Turns a security requirement into something enforced, not requested.** "Only allow RDP from known IPs" is easy to say in a policy document and easy to forget in practice. Here it's a variable with no safe default — `terraform plan` won't produce a deployment that's open to the internet, because the constraint lives in code that's reviewed like any other change.
- **Makes onboarding a data-entry problem, not an IT bottleneck.** Manually creating accounts for a new cohort of employees or students is repetitive and mistake-prone at any real scale. `New-LabUsers.ps1` reduces that to "supply a CSV" — the same pattern that underlies real HR-to-AD provisioning pipelines, just without the third-party identity governance product in front of it.
- **Controls cost by design, not by discipline.** Tagging every resource and defaulting to a teardown/deallocate workflow means the lab (or a low-traffic dev environment shaped like it) doesn't quietly accrue compute charges between uses — the cost model is part of the architecture, not an afterthought someone has to remember.
- **Is auditable and reviewable.** Every change to the environment — a new NSG rule, a different VM size, an added OU — is a diff in version control with a commit message, not an undocumented click in a portal that three people have access to. That's the difference between infrastructure someone can inherit and infrastructure only the original builder understands.

For a business, the payoff isn't the single domain controller this lab happens to build — it's that the same Terraform + PowerShell pattern scales to real environments: consistent, secure-by-default infrastructure that a team can hand off, audit, and rebuild on demand instead of babysitting by hand.
