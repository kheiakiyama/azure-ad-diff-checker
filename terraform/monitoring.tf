# ------------------------------------------------------------------------------
# Observability with strict Daily Cap (stays within 5 GB/month free tier)
# ------------------------------------------------------------------------------

resource "azurerm_log_analytics_workspace" "this" {
  name                = local.log_analytics_name
  location            = local.location
  resource_group_name = local.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.1
  tags                = var.tags
}

resource "azurerm_application_insights" "this" {
  name                = local.app_insights_name
  location            = local.location
  resource_group_name = local.resource_group_name
  workspace_id        = azurerm_log_analytics_workspace.this.id
  application_type    = "Node.JS"
  tags                = var.tags
}

# ------------------------------------------------------------------------------
# Cost Management Budget Alert (default: 100 JPY/month)
# ------------------------------------------------------------------------------

resource "azurerm_consumption_budget_resource_group" "this" {
  count             = var.enable_budget_alert && length(var.budget_alert_emails) > 0 ? 1 : 0
  name              = "budget-${var.name_prefix}"
  resource_group_id = local.resource_group_id

  amount     = var.monthly_budget_amount
  time_grain = "Monthly"

  time_period {
    start_date = var.budget_start_date
  }

  notification {
    enabled        = true
    threshold      = 80.0
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_emails = var.budget_alert_emails
  }

  notification {
    enabled        = true
    threshold      = 100.0
    operator       = "GreaterThan"
    threshold_type = "Forecasted"
    contact_emails = var.budget_alert_emails
  }
}
