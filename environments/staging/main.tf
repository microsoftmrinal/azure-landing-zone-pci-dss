terraform {
  required_version = ">= 1.5.0, < 2.0.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 3.100.0, < 4.0.0"
    }
  }

  backend "azurerm" {
    resource_group_name  = "rg-tfstate-staging-neu"
    storage_account_name = "sttfstatestagingneu001"
    container_name       = "tfstate"
    key                  = "landing-zone-staging.tfstate"
    use_oidc             = true
  }
}

provider "azurerm" {
  features {}
  use_oidc = true
}

provider "azurerm" {
  alias           = "connectivity"
  subscription_id = var.connectivity_subscription_id
  use_oidc        = true
  features {}
}

provider "azurerm" {
  alias           = "cde"
  subscription_id = var.cde_subscription_id
  use_oidc        = true
  features {}
}

# --- Identity / naming ---
variable "connectivity_subscription_id" {
  type = string
}

variable "cde_subscription_id" {
  type = string
}

variable "environment" {
  type    = string
  default = "stg"
}

variable "org_prefix" {
  type    = string
  default = "org"
}

variable "primary_location" {
  type    = string
  default = "northeurope"
}

variable "dr_location" {
  type    = string
  default = "westeurope"
}

variable "common_tags" {
  type = map(string)
  default = {
    Environment        = "Staging"
    PCIScope           = "CDE"
    DataClassification = "Test"
    ManagedBy          = "Terraform"
    Workload           = "CDE-Workload"
  }
}

variable "log_analytics_workspace_id" {
  description = "Existing non-production Log Analytics workspace. Staging does not create tenant-level governance or Sentinel."
  type        = string
}

# --- Address plan (must not overlap prod 10.1/10.2/10.10/10.20 if the networks are ever connected) ---
variable "hub_address_space_neu" {
  type    = list(string)
  default = ["10.101.0.0/16"]
}

variable "hub_address_space_weu" {
  type    = list(string)
  default = ["10.102.0.0/16"]
}

variable "spoke_cde_address_space_neu" {
  type    = list(string)
  default = ["10.110.0.0/16"]
}

variable "spoke_cde_address_space_weu" {
  type    = list(string)
  default = ["10.120.0.0/16"]
}

# --- Prod parity ---
variable "firewall_sku_tier" {
  description = "Keep Premium so IDPS/TLS inspection behave as in prod."
  type        = string
  default     = "Premium"
}

variable "vpn_gateway_sku" {
  type    = string
  default = "VpnGw2AZ"
}

variable "deploy_data_platform" {
  description = "Azure SQL failover group + audit storage. On so staging exercises the same state-recovery path as prod."
  type        = bool
  default     = true
}

variable "app_port" {
  type    = number
  default = 8082
}

variable "app_origin_hostname" {
  description = "FQDN on the staging IIS certificate (SAN covers both regions)."
  type        = string
}

variable "custom_domain_name" {
  type    = string
  default = null
}

variable "vm_admin_password" {
  type      = string
  sensitive = true
}

variable "hsm_admin_object_ids" {
  type = list(string)
}

variable "sql_admin_object_id" {
  type = string
}

variable "sql_admin_login_name" {
  type    = string
  default = "sg-sql-admins-cde-stg"
}

# --- Dual tunnels: one per regional gateway, to the client (Verifone) test endpoint ---
variable "client_vpn_gateway_ip_neu" {
  description = "Client VPN device public IP for the North Europe tunnel. Null = gateway only."
  type        = string
  default     = null
}

variable "client_vpn_gateway_ip_weu" {
  description = "Client VPN device public IP for the West Europe tunnel. Null = gateway only."
  type        = string
  default     = null
}

variable "client_vpn_address_spaces" {
  type    = list(string)
  default = []
}

variable "vpn_shared_key_neu" {
  type      = string
  sensitive = true
  default   = null
}

variable "vpn_shared_key_weu" {
  type      = string
  sensitive = true
  default   = null
}

# --- Client B (Verifone, inbound) and Client A (bank, outbound) test endpoints ---
variable "client_b_inbound_prefixes" {
  type    = list(string)
  default = []
}

variable "client_a_destination_prefixes" {
  type    = list(string)
  default = []
}

variable "client_a_destination_ports" {
  type    = list(string)
  default = []
}

variable "client_a_egress_public_ip_id_neu" {
  type    = string
  default = null
}

variable "client_a_egress_public_ip_id_weu" {
  type    = string
  default = null
}
