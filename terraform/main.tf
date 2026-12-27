data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "this" {
  count    = var.create_resource_group ? 1 : 0
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

data "azurerm_resource_group" "existing" {
  count = var.create_resource_group ? 0 : 1
  name  = var.resource_group_name
}

locals {
  resource_group_name = var.create_resource_group ? azurerm_resource_group.this[0].name : data.azurerm_resource_group.existing[0].name
  resource_group_id   = var.create_resource_group ? azurerm_resource_group.this[0].id : data.azurerm_resource_group.existing[0].id
  location            = var.create_resource_group ? azurerm_resource_group.this[0].location : data.azurerm_resource_group.existing[0].location

  clean_prefix = replace(var.name_prefix, "-", "")
  sub_suffix   = substr(md5(data.azurerm_client_config.current.subscription_id), 0, 8)

  storage_account_name = coalesce(
    var.storage_account_name,
    substr("st${local.clean_prefix}${local.sub_suffix}", 0, 24)
  )

  function_app_name  = "func-${var.name_prefix}-${local.sub_suffix}"
  service_plan_name  = "asp-${var.name_prefix}-${local.sub_suffix}"
  eventgrid_name     = "evgt-${var.name_prefix}-${local.sub_suffix}"
  logic_app_name     = "logic-${var.name_prefix}-${local.sub_suffix}"
  teams_conn_name    = "teams-${var.name_prefix}"
  log_analytics_name = "log-${var.name_prefix}-${local.sub_suffix}"
  app_insights_name  = "appi-${var.name_prefix}-${local.sub_suffix}"

  snapshot_container_name = "user-snapshots"
  snapshot_blob_name      = "latest-users.json"
}

# ------------------------------------------------------------------------------
# Storage Account (shared for Functions runtime, deployments, and snapshots)
# ------------------------------------------------------------------------------

resource "azurerm_storage_account" "this" {
  name                            = local.storage_account_name
  resource_group_name             = local.resource_group_name
  location                        = local.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  account_kind                    = "StorageV2"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = var.tags
}

resource "azurerm_storage_container" "deployments" {
  name                  = "deployments"
  storage_account_id    = azurerm_storage_account.this.id
  container_access_type = "private"
}

resource "azurerm_storage_container" "snapshots" {
  name                  = local.snapshot_container_name
  storage_account_id    = azurerm_storage_account.this.id
  container_access_type = "private"
}

# ------------------------------------------------------------------------------
# Event Grid Custom Topic (Pub/Sub decoupling layer)
# ------------------------------------------------------------------------------

resource "azurerm_eventgrid_topic" "this" {
  name                = local.eventgrid_name
  location            = local.location
  resource_group_name = local.resource_group_name
  input_schema        = "EventGridSchema"
  local_auth_enabled  = false
  tags                = var.tags
}

# ------------------------------------------------------------------------------
# Azure Functions (Flex Consumption, Always Ready = 0 for free grant eligibility)
# ------------------------------------------------------------------------------

resource "azurerm_service_plan" "this" {
  name                = local.service_plan_name
  resource_group_name = local.resource_group_name
  location            = local.location
  os_type             = "Linux"
  sku_name            = "FC1"
  tags                = var.tags
}

resource "azurerm_function_app_flex_consumption" "this" {
  name                = local.function_app_name
  resource_group_name = local.resource_group_name
  location            = local.location
  service_plan_id     = azurerm_service_plan.this.id

  storage_container_type      = "blobContainer"
  storage_container_endpoint  = "${azurerm_storage_account.this.primary_blob_endpoint}${azurerm_storage_container.deployments.name}"
  storage_authentication_type = "SystemAssignedIdentity"

  runtime_name           = "node"
  runtime_version        = "24"
  instance_memory_in_mb  = 512
  maximum_instance_count = 40

  identity {
    type = "SystemAssigned"
  }

  site_config {
    application_insights_connection_string = azurerm_application_insights.this.connection_string
  }

  app_settings = {
    # Workaround for azurerm provider injecting an empty AccountKey connection string
    "AzureWebJobsStorage"                 = ""
    "AzureWebJobsStorage__accountName"    = azurerm_storage_account.this.name
    "AzureWebJobsStorage__blobServiceUri" = azurerm_storage_account.this.primary_blob_endpoint
    "AzureWebJobsStorage__credential"     = "managedidentity"

    "TIMER_SCHEDULE"                = var.timer_schedule
    "SNAPSHOT_STORAGE_ACCOUNT_NAME" = azurerm_storage_account.this.name
    "SNAPSHOT_CONTAINER_NAME"       = azurerm_storage_container.snapshots.name
    "SNAPSHOT_BLOB_NAME"            = local.snapshot_blob_name
    "EVENTGRID_TOPIC_ENDPOINT"      = azurerm_eventgrid_topic.this.endpoint
    "EVENTGRID_EVENT_TYPE"          = var.event_type
    "AZURE_TENANT_ID"               = data.azurerm_client_config.current.tenant_id
    "DETECT_INCLUDE_GUESTS"         = tostring(var.detect_include_guests)
    "DETECT_ADDED"                  = tostring(var.detect_added)
    "DETECT_REMOVED"                = tostring(var.detect_removed)
    "DETECT_ACCOUNT_STATUS_CHANGE"  = tostring(var.detect_account_status_change)
    "MAX_ITEMS_PER_CATEGORY"        = tostring(var.max_items_per_category)
  }

  tags = var.tags
}
