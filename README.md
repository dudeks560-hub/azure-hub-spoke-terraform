# Azure Hub-and-Spoke Architecture with Linux NVA (Terraform)

This project deploys a classic **Hub-and-Spoke** network topology in Azure using Terraform. Traffic between isolated Spoke VNets is routed exclusively through a central Linux NVA (Network Virtual Appliance) in the Hub using User Defined Routes (UDRs) and IP forwarding.

## Architecture

```mermaid
flowchart LR
    subgraph Spoke1["Spoke 1 VNet (10.1.0.0/16)"]
        VM1["spoke1-vm\n10.1.1.0/24"]
    end

    subgraph Hub["Hub VNet (10.0.0.0/16)"]
        NVA["nva-vm (Router)\n10.0.1.4\nIP Forwarding: ON"]
    end

    subgraph Spoke2["Spoke 2 VNet (10.2.0.0/16)"]
        VM2["spoke2-vm\n10.2.1.0/24"]
    end

    VM1 -- "UDR: 10.2.0.0/16 -> 10.0.1.4\n(VNet Peering)" --> NVA
    NVA -- "VNet Peering" --> VM2
    VM2 -. "UDR: 10.1.0.0/16 -> 10.0.1.4" .-> NVA
```

### Key Configuration Details

* **Region & Compute:** `polandcentral`, 3x Ubuntu 22.04 LTS (`Standard_B2als_v2`).
* **VNet Peering:** Hub is peered separately with Spoke 1 and Spoke 2 (`allow_forwarded_traffic = true`). There is no direct peering between Spokes (Azure VNet peering is non-transitive).
* **NVA (IP Forwarding):** Packet forwarding is enabled at two layers — on the Azure NIC (`ip_forwarding_enabled = true`) and in the Linux kernel via `cloud-init` (`net.ipv4.ip_forward=1`).
* **Routing (UDR):** Route tables attached to Spoke 1 and Spoke 2 subnets direct inter-spoke traffic to the NVA's private IP (`10.0.1.4`).
* **Key Automation:** An SSH key pair is automatically generated during deployment (`ssh_key.pem`).
* **Security (NSG):** SSH access (port 22) is automatically restricted to the current public IP of the machine running Terraform. Inter-spoke traffic is restricted strictly to ICMP between workload subnets (`10.1.1.0/24` and `10.2.1.0/24`), with an explicit `Deny` rule (priority `200`) overriding Azure's default `AllowVnetInBound` (`65000`) rule.

## Project Structure

```text
.
├── .github/workflows/terraform_ci.yml  # GitHub Actions CI (terraform fmt & validate)
├── images/                             # Traffic routing and NSG filtering verification screenshots
├── providers.tf                        # Terraform and provider versions (azurerm ~> 4.0)
├── variables.tf                        # Deployment parameters (region, VM size, admin username)
├── main.tf                             # Resource Group, public IP detection, SSH key generation
├── hub.tf                              # Hub VNet, NSG, and Linux NVA with cloud-init
├── spoke1.tf                           # Spoke 1 VNet, Peering, UDR, NSG, and VM
├── spoke2.tf                           # Spoke 2 VNet, Peering, UDR, NSG, and VM
└── outputs.tf                          # Ready-to-use SSH commands and private IP addresses
```

## Prerequisites

* [Terraform](https://developer.hashicorp.com/terraform/downloads) >= 1.6.0
* [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli)
* Active Azure subscription

## Deployment

1. Clone the repository and navigate to the project directory:
   ```bash
   git clone https://github.com/dudeks560-hub/azure-hub-spoke-terraform.git
   cd azure-hub-spoke-terraform
   ```

2. Log in to Azure and export your subscription ID:
   ```bash
   # Linux / macOS
   az login
   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
   ```
   ```powershell
   # Windows (PowerShell)
   az login
   $env:ARM_SUBSCRIPTION_ID = (az account show --query id -o tsv)
   ```

3. Initialize and deploy the infrastructure:
   ```bash
   terraform init
   terraform plan
   terraform apply
   ```

## Verification (Routing & NSG Filtering)

![Ping and NC test from Spoke 1 to Spoke 2](images/ping-spoke1-to-spoke2.png)

Ping from Spoke 1 (`10.1.1.4`) to Spoke 2 (`10.2.1.4`) succeeds with `ttl=63` (confirming routing through the NVA), while TCP traffic on port 22 (`nc -zv -w 3 10.2.1.4 22`) times out due to the explicit NSG `Deny` rule.

![Ping and NC test from Spoke 2 to Spoke 1](images/ping-spoke2-to-spoke1.png)

Ping from Spoke 2 (`10.2.1.4`) to Spoke 1 (`10.1.1.4`) succeeds with `ttl=63`, and TCP traffic on port 22 (`nc -zv -w 3 10.1.1.4 22`) times out, confirming symmetrical NSG filtering in both directions.

## Cleanup

Destroy all resources after testing to avoid unnecessary costs:

```bash
terraform destroy
```

## Intentional Simplifications (Lab vs. Production)

This repository is designed as a lightweight lab environment that can be deployed out of the box. In a production setup, the following improvements would be applied:
* **Remote Backend:** Azure Storage Account with state locking instead of a local `terraform.tfstate` file.
* **No Public IPs on Spokes:** Administrative access via Azure Bastion or NVA Jump Host, and outbound internet access through Azure Firewall or NAT Gateway.
* **Modularity & High Availability:** Refactoring repetitive Spoke resources into a reusable Terraform module and replacing the single NVA VM with a highly available setup (e.g., Azure Firewall or an active-active NVA pair behind an Internal Load Balancer).