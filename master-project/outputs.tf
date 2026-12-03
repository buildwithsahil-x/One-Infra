output "finops_notification_channel_id" {
  description = "Full resource name for the central FinOps notification channel (pass into consumer LZ modules)."
  value       = google_monitoring_notification_channel.central_finops.id
}

output "finops_notification_channel_name" {
  description = "Display name of the central FinOps notification channel."
  value       = google_monitoring_notification_channel.central_finops.display_name
}

output "master_project_id" {
  description = "Master GCP project ID (also hosts factory CI service accounts created by landing-zone-factory module)."
  value       = var.master_project_id
}

output "control_plane_plan_service_accounts" {
  description = "Read-only plan service account per control-plane root (set as PLAN_SERVICE_ACCOUNT on that GitLab project)."
  value       = { for k, sa in google_service_account.control_plane_plan : k => sa.email }
}
