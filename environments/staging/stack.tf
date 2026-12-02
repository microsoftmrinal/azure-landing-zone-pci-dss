# Staging: prod-equivalent topology in one stack (both regions) so failover, dual tunnels, the
# cross-region relay and Front Door can be rehearsed before production. Reuses the prod modules;
# tenant-level governance (management groups, policy, Sentinel) is not repeated.

# --- North Europe ---

module "hub_neu" {
  source = "../../modules/connectivity/hub"

  providers = {
    azurerm = azurerm.connectivity
  }

  resource_group_name    = "rg-conn-${var.environment}-neu"
  location               = var.primary_location
  address_space          = var.hub_address_space_neu
  org_prefix             = var.org_prefix
  environment            = var.environment
  common_tags            = var.common_tags
  deploy_vpn_gateway     = true
  vpn_gateway_sku        = var.vpn_gateway_sku
  on_prem_gateway_ip     = var.client_vpn_gateway_ip_neu
  on_prem_address_spaces = var.client_vpn_address_spaces
  vpn_shared_key         = var.vpn_shared_key_neu
}

module "firewall_neu" {
  source = "../../modules/connectivity/firewall"

  providers = {
    azurerm = azurerm.connectivity
  }

  resource_group_name           = module.hub_neu.resource_group_name
  location                      = var.primary_location
  firewall_subnet_id            = module.hub_neu.firewall_subnet_id
  log_analytics_workspace_id    = var.log_analytics_workspace_id
  org_prefix                    = var.org_prefix
  environment                   = var.environment
  sku_tier                      = var.firewall_sku_tier
  common_tags                   = var.common_tags
  cde_address_prefixes          = var.spoke_cde_address_space_neu
  app_port                      = var.app_port
  client_b_inbound_prefixes     = var.client_b_inbound_prefixes
  client_a_destination_prefixes = var.client_a_destination_prefixes
  client_a_destination_ports    = var.client_a_destination_ports
  client_a_egress_public_ip_id  = var.client_a_egress_public_ip_id_neu
  peer_cde_prefixes             = var.spoke_cde_address_space_weu
}

module "spoke_cde_neu" {
  source = "../../modules/connectivity/spoke"

  providers = {
    azurerm = azurerm.cde
  }

  resource_group_name         = "rg-cde-${var.environment}-neu"
  location                    = var.primary_location
  address_space               = var.spoke_cde_address_space_neu
  hub_vnet_id                 = module.hub_neu.vnet_id
  firewall_private_ip         = module.firewall_neu.private_ip_address
  org_prefix                  = var.org_prefix
  environment                 = var.environment
  workload                    = "cde"
  use_remote_gateways         = true
  management_inbound_prefixes = var.hub_address_space_neu
  app_port                    = var.app_port
  app_inbound_prefixes        = concat(var.client_b_inbound_prefixes, var.spoke_cde_address_space_weu)
  peer_cde_prefixes           = var.spoke_cde_address_space_weu
  common_tags                 = var.common_tags

  depends_on = [module.hub_neu]
}

resource "azurerm_virtual_network_peering" "hub_to_spoke_cde_neu" {
  provider                     = azurerm.connectivity
  name                         = "peer-hub-to-cde"
  resource_group_name          = module.hub_neu.resource_group_name
  virtual_network_name         = module.hub_neu.vnet_name
  remote_virtual_network_id    = module.spoke_cde_neu.vnet_id
  allow_forwarded_traffic      = true
  allow_virtual_network_access = true
  allow_gateway_transit        = true
}

# Send VPN-originated traffic for the CDE through the firewall (keep BGP propagation on).
resource "azurerm_route_table" "gateway_neu" {
  provider                      = azurerm.connectivity
  name                          = "rt-gateway-${var.environment}-neu"
  location                      = var.primary_location
  resource_group_name           = module.hub_neu.resource_group_name
  disable_bgp_route_propagation = false
  tags                          = var.common_tags

  dynamic "route" {
    for_each = { for i, p in var.spoke_cde_address_space_neu : "cde-${i}" => p }
    content {
      name                   = route.key
      address_prefix         = route.value
      next_hop_type          = "VirtualAppliance"
      next_hop_in_ip_address = module.firewall_neu.private_ip_address
    }
  }
}

resource "azurerm_subnet_route_table_association" "gateway_neu" {
  provider       = azurerm.connectivity
  subnet_id      = module.hub_neu.gateway_subnet_id
  route_table_id = azurerm_route_table.gateway_neu.id
}

module "hsm_neu" {
  source = "../../modules/data-platform/hsm"

  providers = {
    azurerm = azurerm.cde
  }

  resource_group_name        = module.spoke_cde_neu.resource_group_name
  location                   = var.primary_location
  org_prefix                 = var.org_prefix
  environment                = var.environment
  subnet_id                  = module.spoke_cde_neu.private_endpoints_subnet_id
  admin_object_ids           = var.hsm_admin_object_ids
  dns_zone_id                = module.dns.keyvault_dns_zone_id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  common_tags                = var.common_tags
}

module "compute_neu" {
  source = "../../modules/application-platform/compute"

  providers = {
    azurerm = azurerm.cde
  }

  resource_group_name         = module.spoke_cde_neu.resource_group_name
  location                    = var.primary_location
  org_prefix                  = var.org_prefix
  environment                 = var.environment
  subnet_id                   = module.spoke_cde_neu.compute_subnet_id
  private_link_nat_subnet_id  = module.spoke_cde_neu.private_link_service_subnet_id
  admin_password              = var.vm_admin_password
  disk_encryption_set_id      = module.hsm_neu.disk_encryption_set_id
  app_port                    = var.app_port
  app_allowed_source_prefixes = concat(module.spoke_cde_neu.private_link_service_subnet_prefixes, var.client_b_inbound_prefixes, var.spoke_cde_address_space_weu)
  log_analytics_workspace_id  = var.log_analytics_workspace_id
  common_tags                 = var.common_tags
}

# --- West Europe ---

module "hub_weu" {
  source = "../../modules/connectivity/hub"

  providers = {
    azurerm = azurerm.connectivity
  }

  resource_group_name    = "rg-conn-${var.environment}-weu"
  location               = var.dr_location
  address_space          = var.hub_address_space_weu
  org_prefix             = var.org_prefix
  environment            = var.environment
  common_tags            = var.common_tags
  deploy_vpn_gateway     = true
  vpn_gateway_sku        = var.vpn_gateway_sku
  on_prem_gateway_ip     = var.client_vpn_gateway_ip_weu
  on_prem_address_spaces = var.client_vpn_address_spaces
  vpn_shared_key         = var.vpn_shared_key_weu
}

module "firewall_weu" {
  source = "../../modules/connectivity/firewall"

  providers = {
    azurerm = azurerm.connectivity
  }

  resource_group_name           = module.hub_weu.resource_group_name
  location                      = var.dr_location
  firewall_subnet_id            = module.hub_weu.firewall_subnet_id
  log_analytics_workspace_id    = var.log_analytics_workspace_id
  org_prefix                    = var.org_prefix
  environment                   = var.environment
  sku_tier                      = var.firewall_sku_tier
  common_tags                   = var.common_tags
  cde_address_prefixes          = var.spoke_cde_address_space_weu
  app_port                      = var.app_port
  client_b_inbound_prefixes     = var.client_b_inbound_prefixes
  client_a_destination_prefixes = var.client_a_destination_prefixes
  client_a_destination_ports    = var.client_a_destination_ports
  client_a_egress_public_ip_id  = var.client_a_egress_public_ip_id_weu
  peer_cde_prefixes             = var.spoke_cde_address_space_neu
}

module "spoke_cde_weu" {
  source = "../../modules/connectivity/spoke"

  providers = {
    azurerm = azurerm.cde
  }

  resource_group_name         = "rg-cde-${var.environment}-weu"
  location                    = var.dr_location
  address_space               = var.spoke_cde_address_space_weu
  hub_vnet_id                 = module.hub_weu.vnet_id
  firewall_private_ip         = module.firewall_weu.private_ip_address
  org_prefix                  = var.org_prefix
  environment                 = var.environment
  workload                    = "cde"
  use_remote_gateways         = true
  management_inbound_prefixes = var.hub_address_space_weu
  app_port                    = var.app_port
  app_inbound_prefixes        = concat(var.client_b_inbound_prefixes, var.spoke_cde_address_space_neu)
  peer_cde_prefixes           = var.spoke_cde_address_space_neu
  common_tags                 = var.common_tags

  depends_on = [module.hub_weu]
}

resource "azurerm_virtual_network_peering" "hub_to_spoke_cde_weu" {
  provider                     = azurerm.connectivity
  name                         = "peer-hub-to-cde"
  resource_group_name          = module.hub_weu.resource_group_name
  virtual_network_name         = module.hub_weu.vnet_name
  remote_virtual_network_id    = module.spoke_cde_weu.vnet_id
  allow_forwarded_traffic      = true
  allow_virtual_network_access = true
  allow_gateway_transit        = true
}

resource "azurerm_route_table" "gateway_weu" {
  provider                      = azurerm.connectivity
  name                          = "rt-gateway-${var.environment}-weu"
  location                      = var.dr_location
  resource_group_name           = module.hub_weu.resource_group_name
  disable_bgp_route_propagation = false
  tags                          = var.common_tags

  dynamic "route" {
    for_each = { for i, p in var.spoke_cde_address_space_weu : "cde-${i}" => p }
    content {
      name                   = route.key
      address_prefix         = route.value
      next_hop_type          = "VirtualAppliance"
      next_hop_in_ip_address = module.firewall_weu.private_ip_address
    }
  }
}

resource "azurerm_subnet_route_table_association" "gateway_weu" {
  provider       = azurerm.connectivity
  subnet_id      = module.hub_weu.gateway_subnet_id
  route_table_id = azurerm_route_table.gateway_weu.id
}

module "hsm_weu" {
  source = "../../modules/data-platform/hsm"

  providers = {
    azurerm = azurerm.cde
  }

  resource_group_name        = module.spoke_cde_weu.resource_group_name
  location                   = var.dr_location
  org_prefix                 = var.org_prefix
  environment                = var.environment
  subnet_id                  = module.spoke_cde_weu.private_endpoints_subnet_id
  admin_object_ids           = var.hsm_admin_object_ids
  dns_zone_id                = module.dns.keyvault_dns_zone_id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  common_tags                = var.common_tags
}

module "compute_weu" {
  source = "../../modules/application-platform/compute"

  providers = {
    azurerm = azurerm.cde
  }

  resource_group_name         = module.spoke_cde_weu.resource_group_name
  location                    = var.dr_location
  org_prefix                  = var.org_prefix
  environment                 = var.environment
  subnet_id                   = module.spoke_cde_weu.compute_subnet_id
  private_link_nat_subnet_id  = module.spoke_cde_weu.private_link_service_subnet_id
  admin_password              = var.vm_admin_password
  disk_encryption_set_id      = module.hsm_weu.disk_encryption_set_id
  app_port                    = var.app_port
  app_allowed_source_prefixes = concat(module.spoke_cde_weu.private_link_service_subnet_prefixes, var.client_b_inbound_prefixes, var.spoke_cde_address_space_neu)
  log_analytics_workspace_id  = var.log_analytics_workspace_id
  common_tags                 = var.common_tags
}

# --- Cross-region private path (both halves live in this one stack) ---

module "cross_region_neu" {
  source = "../../modules/connectivity/cross-region-link"

  providers = {
    azurerm = azurerm.connectivity
  }

  resource_group_name      = module.hub_neu.resource_group_name
  location                 = var.primary_location
  org_prefix               = var.org_prefix
  environment              = var.environment
  hub_vnet_name            = module.hub_neu.vnet_name
  firewall_subnet_id       = module.hub_neu.firewall_subnet_id
  peer_hub_vnet_id         = module.hub_weu.vnet_id
  peer_firewall_private_ip = module.firewall_weu.private_ip_address
  peer_cde_prefixes        = var.spoke_cde_address_space_weu
  common_tags              = var.common_tags
}

module "cross_region_weu" {
  source = "../../modules/connectivity/cross-region-link"

  providers = {
    azurerm = azurerm.connectivity
  }

  resource_group_name      = module.hub_weu.resource_group_name
  location                 = var.dr_location
  org_prefix               = var.org_prefix
  environment              = var.environment
  hub_vnet_name            = module.hub_weu.vnet_name
  firewall_subnet_id       = module.hub_weu.firewall_subnet_id
  peer_hub_vnet_id         = module.hub_neu.vnet_id
  peer_firewall_private_ip = module.firewall_neu.private_ip_address
  peer_cde_prefixes        = var.spoke_cde_address_space_neu
  common_tags              = var.common_tags
}

# --- Private DNS (linked to both hubs so WEU resolves the same private endpoints) ---

module "dns" {
  source = "../../modules/connectivity/dns"

  providers = {
    azurerm = azurerm.connectivity
  }

  resource_group_name = module.hub_neu.resource_group_name
  hub_vnet_id         = module.hub_neu.vnet_id
  common_tags         = var.common_tags
}

locals {
  weu_linked_zones = toset([
    "privatelink.database.windows.net",
    "privatelink.blob.core.windows.net",
    "privatelink.vaultcore.azure.net",
    "privatelink.managedhsm.azure.net",
  ])
}

resource "azurerm_private_dns_zone_virtual_network_link" "weu_hub" {
  for_each              = local.weu_linked_zones
  provider              = azurerm.connectivity
  name                  = "link-hub-weu-${replace(each.key, ".", "-")}"
  resource_group_name   = module.hub_neu.resource_group_name
  private_dns_zone_name = each.key
  virtual_network_id    = module.hub_weu.vnet_id
  registration_enabled  = false
  tags                  = var.common_tags

  depends_on = [module.dns]
}

# --- Data platform (Azure SQL failover group + audit storage) ---

module "sql" {
  source = "../../modules/data-platform/sql"
  count  = var.deploy_data_platform ? 1 : 0

  providers = {
    azurerm = azurerm.cde
  }

  resource_group_name        = module.spoke_cde_neu.resource_group_name
  location                   = var.primary_location
  dr_location                = var.dr_location
  org_prefix                 = var.org_prefix
  environment                = var.environment
  subnet_id                  = module.spoke_cde_neu.private_endpoints_subnet_id
  dr_subnet_id               = module.spoke_cde_weu.private_endpoints_subnet_id
  admin_object_id            = var.sql_admin_object_id
  admin_login_name           = var.sql_admin_login_name
  key_vault_key_id           = module.hsm_neu.tde_key_id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  dns_zone_id                = module.dns.sql_dns_zone_id
  common_tags                = var.common_tags
}

module "storage" {
  source = "../../modules/data-platform/storage"
  count  = var.deploy_data_platform ? 1 : 0

  providers = {
    azurerm = azurerm.cde
  }

  resource_group_name        = module.spoke_cde_neu.resource_group_name
  location                   = var.primary_location
  org_prefix                 = var.org_prefix
  environment                = var.environment
  subnet_id                  = module.spoke_cde_neu.private_endpoints_subnet_id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  dns_zone_id                = module.dns.blob_dns_zone_id
  common_tags                = var.common_tags
}

# --- Front Door Premium + WAF, NEU priority 1 / WEU priority 2 ---
# Approve the Front Door private endpoint connection on each Private Link Service after apply.

module "front_door" {
  source = "../../modules/connectivity/front-door"

  providers = {
    azurerm = azurerm.connectivity
  }

  resource_group_name = module.hub_neu.resource_group_name
  org_prefix          = var.org_prefix
  environment         = var.environment
  origin_hostname     = var.app_origin_hostname
  origin_port         = var.app_port
  origins = [
    {
      name                    = "neu"
      private_link_service_id = module.compute_neu.private_link_service_id
      location                = var.primary_location
      priority                = 1
    },
    {
      name                    = "weu"
      private_link_service_id = module.compute_weu.private_link_service_id
      location                = var.dr_location
      priority                = 2
    },
  ]
  log_analytics_workspace_id = var.log_analytics_workspace_id
  custom_domain_name         = var.custom_domain_name
  common_tags                = var.common_tags
}
