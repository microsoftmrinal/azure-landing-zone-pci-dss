output "front_door_endpoint" {
  value = module.front_door.endpoint_hostname
}

output "private_link_service_ids" {
  description = "Approve the Front Door private endpoint connection on each."
  value = {
    neu = module.compute_neu.private_link_service_id
    weu = module.compute_weu.private_link_service_id
  }
}

output "app_load_balancer_private_ips" {
  description = "Regional ILB frontends: the private targets Verifone test traffic and the NEU/WEU relay use."
  value = {
    neu = module.compute_neu.load_balancer_frontend_ip_address
    weu = module.compute_weu.load_balancer_frontend_ip_address
  }
}

output "firewall_public_ips" {
  description = "Staging egress IPs the bank test endpoint must allow-list."
  value = {
    neu = module.firewall_neu.public_ip_address
    weu = module.firewall_weu.public_ip_address
  }
}

output "vpn_gateway_ids" {
  value = {
    neu = module.hub_neu.vpn_gateway_id
    weu = module.hub_weu.vpn_gateway_id
  }
}

output "sql_failover_group_fqdn" {
  value = try(module.sql[0].failover_group_fqdn, null)
}
