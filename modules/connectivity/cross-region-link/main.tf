# Private NEU <-> WEU path between the two hubs. Lets the app in one region call the app in the
# other (egress relay to the bank, SQL, readiness checks) through both regional firewalls.
# Each region's stack instantiates this module with the other region's values.

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "org_prefix" {
  type = string
}

variable "environment" {
  type = string
}

variable "hub_vnet_name" {
  description = "Local hub VNet that is peered to the other region's hub."
  type        = string
}

variable "firewall_subnet_id" {
  description = "Local AzureFirewallSubnet; receives routes to the peer CDE via the peer firewall."
  type        = string
}

variable "peer_hub_vnet_id" {
  description = "Resource ID of the other region's hub VNet."
  type        = string
}

variable "peer_firewall_private_ip" {
  description = "Private IP of the other region's Azure Firewall (next hop for the peer CDE prefixes)."
  type        = string
  validation {
    condition     = length(var.peer_firewall_private_ip) > 0
    error_message = "peer_firewall_private_ip is required."
  }
}

variable "peer_cde_prefixes" {
  description = "CDE spoke prefixes in the other region."
  type        = list(string)
  validation {
    condition     = length(var.peer_cde_prefixes) > 0
    error_message = "peer_cde_prefixes must not be empty."
  }
}

variable "common_tags" {
  type = map(string)
}

locals {
  region_code = var.location == "northeurope" ? "neu" : "weu"
}

# Both stacks create their own half; each half must allow forwarded traffic so the peer firewall can relay.
resource "azurerm_virtual_network_peering" "hub_to_peer_hub" {
  name                         = "peer-hub-${local.region_code}-to-peer-hub"
  resource_group_name          = var.resource_group_name
  virtual_network_name         = var.hub_vnet_name
  remote_virtual_network_id    = var.peer_hub_vnet_id
  allow_forwarded_traffic      = true
  allow_virtual_network_access = true
  allow_gateway_transit        = false
}

# Peer CDE is not directly peered to this hub, so the firewall hands it to the peer firewall.
resource "azurerm_route_table" "firewall" {
  name                          = "rt-fw-${var.environment}-${local.region_code}"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  disable_bgp_route_propagation = false
  tags                          = var.common_tags

  dynamic "route" {
    for_each = { for i, p in var.peer_cde_prefixes : "peer-cde-${i}" => p }
    content {
      name                   = route.key
      address_prefix         = route.value
      next_hop_type          = "VirtualAppliance"
      next_hop_in_ip_address = var.peer_firewall_private_ip
    }
  }
}

resource "azurerm_subnet_route_table_association" "firewall" {
  subnet_id      = var.firewall_subnet_id
  route_table_id = azurerm_route_table.firewall.id
}
