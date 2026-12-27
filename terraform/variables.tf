variable "name_prefix" {
  description = "Prefix used for naming Azure resources."
  type        = string
  default     = "entra-diff"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,20}$", var.name_prefix))
    error_message = "name_prefix must be 3-20 characters of lowercase letters, numbers, and hyphens."
  }
}

variable "resource_group_name" {
  description = "Name of the Azure Resource Group to create or use."
  type        = string
}

variable "create_resource_group" {
  description = "Whether to create the resource group. Set to false to use an existing one."
  type        = bool
  default     = true
}

variable "location" {
  description = "Azure region for all resources (e.g., japaneast)."
  type        = string
  default     = "japaneast"
}

variable "storage_account_name" {
  description = "Globally unique Storage Account name (3-24 lowercase alphanumeric chars). If null, derived from name_prefix and subscription."
  type        = string
  default     = null

  validation {
    condition     = var.storage_account_name == null || can(regex("^[a-z0-9]{3,24}$", var.storage_account_name))
    error_message = "storage_account_name must be 3-24 lowercase alphanumeric characters."
  }
}

variable "tags" {
  description = "Tags to apply to all resources."
  type        = map(string)
  default     = {}
}

# ------------------------------------------------------------------------------
# Detection Schedule & Options (injected as Azure Functions App Settings)
# ------------------------------------------------------------------------------

variable "timer_schedule" {
  description = "NCRONTAB schedule expression in UTC. Default '0 0 0 * * *' runs daily at 09:00 JST."
  type        = string
  default     = "0 0 0 * * *"
}

variable "detect_include_guests" {
  description = "Include Guest users (userType == 'Guest') in diff detection."
  type        = bool
  default     = true
}

variable "detect_added" {
  description = "Detect newly added Entra ID users."
  type        = bool
  default     = true
}

variable "detect_removed" {
  description = "Detect removed Entra ID users."
  type        = bool
  default     = true
}

variable "detect_account_status_change" {
  description = "Detect accountEnabled state changes (enabled/disabled) for existing users."
  type        = bool
  default     = true
}

variable "max_items_per_category" {
  description = "Maximum number of users included per category in a single notification payload."
  type        = number
  default     = 20

  validation {
    condition     = var.max_items_per_category >= 1 && var.max_items_per_category <= 100
    error_message = "max_items_per_category must be between 1 and 100."
  }
}

variable "event_type" {
  description = "CloudEvents event type emitted to Event Grid."
  type        = string
  default     = "com.kheiakiyama.entraid.users.diff-detected"
}

# ------------------------------------------------------------------------------
# Microsoft Teams Notification Settings (Logic App)
# ------------------------------------------------------------------------------

variable "teams_group_id" {
  description = "Microsoft Teams Team (Group) ID to post notifications to."
  type        = string
}

variable "teams_channel_id" {
  description = "Microsoft Teams Channel ID to post notifications to."
  type        = string
}

variable "teams_mention_user_upns" {
  description = "List of user UPNs (email addresses) to @mention in Teams notifications."
  type        = list(string)
  default     = []
}

# ------------------------------------------------------------------------------
# IAM & Cost Guardrails
# ------------------------------------------------------------------------------

variable "grant_graph_permissions" {
  description = "Automatically grant Microsoft Graph User.Read.All to the Function App Managed Identity. Requires Global Admin or Privileged Role Admin permissions."
  type        = bool
  default     = true
}

variable "enable_budget_alert" {
  description = "Create an Azure Cost Management budget alert on the Resource Group."
  type        = bool
  default     = true
}

variable "monthly_budget_amount" {
  description = "Monthly budget threshold in the subscription's billing currency (e.g. 100 JPY)."
  type        = number
  default     = 100
}

variable "budget_alert_emails" {
  description = "Email addresses to notify when the monthly budget threshold is approached. Required if enable_budget_alert is true."
  type        = list(string)
  default     = []
}

variable "budget_start_date" {
  description = "Start date for the monthly budget in YYYY-MM-01T00:00:00Z format."
  type        = string
  default     = "2026-12-01T00:00:00Z"
}
