output "instances" {
  description = "Key outputs per Cloud SQL instance managed by this factory."
  value = {
    for k, m in module.instances : k => {
      name                     = m.name
      connection_name          = m.connection_name
      private_ip_address       = m.private_ip_address
      root_password_secret_id  = try(m.root_password_secret_id, null)
      user_password_secret_ids = try(m.user_password_secret_ids, {})
    }
  }
}
