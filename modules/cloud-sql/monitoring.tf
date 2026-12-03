locals {
  # Cloud Monitoring's monitored-resource label that scopes an alert to this
  # one instance, rather than every Cloud SQL instance in the project.
  database_id = "${var.project_id}:${lower(var.name)}"

  utilization_metric_types = {
    cpu    = "cloudsql.googleapis.com/database/cpu/utilization"
    memory = "cloudsql.googleapis.com/database/memory/utilization"
    disk   = "cloudsql.googleapis.com/database/disk/utilization"
  }

  # Per-metric alert config, falling back to the IGB baseline (80%/90%) when
  # the consumer doesn't override - the doc explicitly treats these as a
  # starting point ("values can start with baseline and can be modified later
  # based on behaviour resource... depend on use case database"), not a fixed
  # rule. CPU critical defaults to a 600s (10 min) sustained duration per the
  # IGB decision; the other metrics default to 300s (5 min).
  # try() covers callers that pass null for monitoring (optional omit upstream).
  utilization_alert_config = {
    for name, metric_type in local.utilization_metric_types : name => {
      metric_type         = metric_type
      warning_threshold   = try(var.monitoring[name].warning_threshold_percent, 80) / 100
      critical_threshold  = try(var.monitoring[name].critical_threshold_percent, 90) / 100
      critical_duration_s = name == "cpu" ? 600 : 300
    }
    if try(var.monitoring[name].enabled, true)
  }

  # Active-connection count has no single GCP utilization metric and is engine-
  # dependent: MySQL/SQL Server expose a live connection-count gauge, while
  # PostgreSQL exposes current backend count under a different metric name.
  connections_metric_type = local.is_mysql ? "cloudsql.googleapis.com/database/network/connections" : "cloudsql.googleapis.com/database/postgresql/num_backends"

  connections_enabled   = try(var.monitoring.connections.enabled, false)
  connections_threshold = try(var.monitoring.connections.max_connections, null) != null ? var.monitoring.connections.max_connections * var.monitoring.connections.warning_threshold_percent / 100 : null
}

resource "google_monitoring_alert_policy" "utilization_warning" {
  for_each = local.utilization_alert_config

  project      = var.project_id
  display_name = "${lower(var.name)} - ${each.key} utilization - WARNING"
  combiner     = "OR"
  severity     = "WARNING"
  user_labels  = local.effective_labels

  conditions {
    display_name = "${each.key} utilization >= warning threshold"

    condition_threshold {
      filter          = "metric.type=\"${each.value.metric_type}\" AND resource.type=\"cloudsql_database\" AND resource.labels.database_id=\"${local.database_id}\""
      comparison      = "COMPARISON_GT"
      threshold_value = each.value.warning_threshold
      duration        = "300s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = var.notification_channels
}

resource "google_monitoring_alert_policy" "utilization_critical" {
  for_each = local.utilization_alert_config

  project      = var.project_id
  display_name = "${lower(var.name)} - ${each.key} utilization - CRITICAL"
  combiner     = "OR"
  severity     = "CRITICAL"
  user_labels  = local.effective_labels

  conditions {
    display_name = "${each.key} utilization >= critical threshold"

    condition_threshold {
      filter          = "metric.type=\"${each.value.metric_type}\" AND resource.type=\"cloudsql_database\" AND resource.labels.database_id=\"${local.database_id}\""
      comparison      = "COMPARISON_GT"
      threshold_value = each.value.critical_threshold
      duration        = "${each.value.critical_duration_s}s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = var.notification_channels
}

# Active connections: warning-only per the IGB decision (no critical tier
# specified). Disabled by default (unlike cpu/memory/disk) because computing
# "80% of max_connections" requires max_connections, which this module cannot
# infer - the consumer must supply it to turn this alert on.
resource "google_monitoring_alert_policy" "connections_warning" {
  count = local.connections_enabled ? 1 : 0

  project      = var.project_id
  display_name = "${lower(var.name)} - active connections - WARNING"
  combiner     = "OR"
  severity     = "WARNING"
  user_labels  = local.effective_labels

  conditions {
    display_name = "active connections >= warning threshold"

    condition_threshold {
      filter          = "metric.type=\"${local.connections_metric_type}\" AND resource.type=\"cloudsql_database\" AND resource.labels.database_id=\"${local.database_id}\""
      comparison      = "COMPARISON_GT"
      threshold_value = local.connections_threshold
      duration        = "300s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = var.notification_channels

  lifecycle {
    precondition {
      condition     = var.monitoring.connections.max_connections != null
      error_message = "monitoring.connections.max_connections must be set when monitoring.connections.enabled = true, to compute the warning threshold as a percentage of it."
    }
  }
}
