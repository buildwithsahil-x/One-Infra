resource "google_billing_budget" "env" {
  for_each = local.project_ids

  billing_account = var.billing_account
  display_name    = "budget-${each.value}"

  budget_filter {
    projects = ["projects/${google_project.env[each.key].number}"]
  }

  amount {
    specified_amount {
      currency_code = var.budget_currency_code
      units         = tostring(floor(var.budget_amount))
    }
  }

  dynamic "threshold_rules" {
    for_each = var.budget_alert_thresholds
    content {
      threshold_percent = threshold_rules.value
      spend_basis       = "CURRENT_SPEND"
    }
  }

  all_updates_rule {
    monitoring_notification_channels = [
      var.finops_notification_channel_id,
    ]
    disable_default_iam_recipients = true
  }

  depends_on = [google_project_service.apis]
}
