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
* **Security (NSG):** SSH access (port 22) is automatically restricted to the current public IP of the machine running Terraform.
* **Key Automation:** An SSH key pair is automatically generated during deployment (`ssh_key.pem`).

## Project Structure

```text
.
├── providers.tf   # Terraform and provider versions (azurerm ~> 4.0)
├── variables.tf   # Deployment parameters (region, VM size, prefix)
├── main.tf        # Resource Group, public IP detection, SSH key generation
├── hub.tf         # Hub VNet, NSG, and Linux NVA with cloud-init
├── spoke1.tf      # Spoke 1 VNet, Peering, UDR, NSG, and VM
├── spoke2.tf      # Spoke 2 VNet, Peering, UDR, NSG, and VM
└── outputs.tf     # Ready-to-use SSH commands and private IP addresses
```

## Prerequisites

* [Terraform](https://developer.hashicorp.com/terraform/downloads) >= 1.6.0
* [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli)
* Active Azure subscription

## Deployment

1. Clone the repository and navigate to the project directory:
   ```bash
   git clone <YOUR_REPOSITORY_URL>
   cd <DIRECTORY_NAME>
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

## Verifying Traffic Through the NVA
<img width="945" height="576" alt="image" src="https://github.com/user-attachments/assets/2cfd1bbd-c101-4b8c-a531-7ea4e5f3d040" />
<img width="945" height="593" alt="image" src="https://github.com/user-attachments/assets/9552b3d1-86dd-48a2-852f-9983316005d5" />

Once `terraform apply` finishes, the `Outputs` section provides ready-to-use SSH commands and private IP addresses.

1. In your first terminal window, SSH into `nva` and start capturing ICMP traffic:
   ```bash
   ssh -i ssh_key.pem azureuser@<PUBLIC_IP_NVA>
   sudo tcpdump -i eth0 icmp
   ```

2. In a second terminal window, SSH into `spoke1` and ping the private IP of `spoke2`:
   ```bash
   ssh -i ssh_key.pem azureuser@<PUBLIC_IP_SPOKE1>
   ping <PRIVATE_IP_SPOKE2>
   ```

Seeing `ICMP echo request` and `ICMP echo reply` packets in `tcpdump` confirms that traffic between Spoke 1 and Spoke 2 is routed through the NVA.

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
