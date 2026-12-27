# ------------------------------------------------------------------------------
# Microsoft Teams API Connection (Standard Connector)
# Note: After first apply, authorize this connection once in Azure Portal.
# ------------------------------------------------------------------------------

resource "azapi_resource" "teams_connection" {
  type      = "Microsoft.Web/connections@2016-06-01"
  name      = local.teams_conn_name
  location  = local.location
  parent_id = local.resource_group_id
  tags      = var.tags

  body = {
    properties = {
      displayName = "Microsoft Teams (${var.name_prefix})"
      api = {
        id = "/subscriptions/${data.azurerm_client_config.current.subscription_id}/providers/Microsoft.Web/locations/${local.location}/managedApis/teams"
      }
    }
  }
}

# ------------------------------------------------------------------------------
# Logic App (Consumption): Event Grid Webhook -> Multi-Mention -> Adaptive Card
# ------------------------------------------------------------------------------

locals {
  logic_app_definition = {
    "$schema"      = "https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#"
    contentVersion = "1.0.0.0"
    parameters = {
      "$connections" = {
        defaultValue = {}
        type         = "Object"
      }
      teamsGroupId = {
        defaultValue = var.teams_group_id
        type         = "String"
      }
      teamsChannelId = {
        defaultValue = var.teams_channel_id
        type         = "String"
      }
      mentionUserUpns = {
        defaultValue = var.teams_mention_user_upns
        type         = "Array"
      }
    }
    triggers = {
      When_Event_Grid_event_arrives = {
        type = "Request"
        kind = "Http"
        inputs = {
          schema = {
            type = "array"
            items = {
              type = "object"
              properties = {
                id        = { type = "string" }
                eventType = { type = "string" }
                subject   = { type = "string" }
                eventTime = { type = "string" }
                data      = { type = "object" }
              }
            }
          }
        }
      }
    }
    actions = {
      # Handle Event Grid Webhook Subscription Validation handshake automatically
      Check_Subscription_Validation = {
        type = "If"
        expression = {
          and = [
            {
              equals = [
                "@triggerBody()?[0]?['eventType']",
                "Microsoft.EventGrid.SubscriptionValidationEvent"
              ]
            }
          ]
        }
        runAfter = {}
        actions = {
          Respond_Validation_Code = {
            type = "Response"
            kind = "Http"
            inputs = {
              statusCode = 200
              body = {
                validationResponse = "@triggerBody()?[0]?['data']?['validationCode']"
              }
            }
            runAfter = {}
          }
        }
        else = {
          actions = {
            Initialize_Mention_Tokens = {
              type = "InitializeVariable"
              inputs = {
                variables = [
                  {
                    name  = "mentionTokens"
                    type  = "string"
                    value = ""
                  }
                ]
              }
              runAfter = {}
            }
            Initialize_Added_Lines = {
              type = "InitializeVariable"
              inputs = {
                variables = [
                  {
                    name  = "addedLines"
                    type  = "string"
                    value = ""
                  }
                ]
              }
              runAfter = {
                Initialize_Mention_Tokens = ["Succeeded"]
              }
            }
            Initialize_Removed_Lines = {
              type = "InitializeVariable"
              inputs = {
                variables = [
                  {
                    name  = "removedLines"
                    type  = "string"
                    value = ""
                  }
                ]
              }
              runAfter = {
                Initialize_Added_Lines = ["Succeeded"]
              }
            }
            Initialize_Enabled_Lines = {
              type = "InitializeVariable"
              inputs = {
                variables = [
                  {
                    name  = "enabledLines"
                    type  = "string"
                    value = ""
                  }
                ]
              }
              runAfter = {
                Initialize_Removed_Lines = ["Succeeded"]
              }
            }
            Initialize_Disabled_Lines = {
              type = "InitializeVariable"
              inputs = {
                variables = [
                  {
                    name  = "disabledLines"
                    type  = "string"
                    value = ""
                  }
                ]
              }
              runAfter = {
                Initialize_Enabled_Lines = ["Succeeded"]
              }
            }
            # Resolve @mention tokens for all configured UPNs
            For_each_Mention_User = {
              type    = "Foreach"
              foreach = "@parameters('mentionUserUpns')"
              runtimeConfiguration = {
                concurrency = {
                  repetitions = 1
                }
              }
              runAfter = {
                Initialize_Disabled_Lines = ["Succeeded"]
              }
              actions = {
                Get_at_mention_token_for_a_user = {
                  type = "ApiConnection"
                  inputs = {
                    host = {
                      connection = {
                        name = "@parameters('$connections')['teams']['connectionId']"
                      }
                    }
                    method = "get"
                    path   = "/v1.0/beta/users/@{encodeURIComponent(item())}/getAtMentionToken"
                  }
                  runAfter = {}
                }
                Append_Mention_Token = {
                  type = "AppendToStringVariable"
                  inputs = {
                    name  = "mentionTokens"
                    value = "@{body('Get_at_mention_token_for_a_user')?['atMention']} "
                  }
                  runAfter = {
                    Get_at_mention_token_for_a_user = ["Succeeded"]
                  }
                }
              }
            }
            # Process each diff event in the Event Grid batch
            For_each_Diff_Event = {
              type    = "Foreach"
              foreach = "@triggerBody()"
              runtimeConfiguration = {
                concurrency = {
                  repetitions = 1
                }
              }
              runAfter = {
                For_each_Mention_User = ["Succeeded"]
              }
              actions = {
                Reset_Category_Strings = {
                  type = "SetVariable"
                  inputs = {
                    name  = "addedLines"
                    value = ""
                  }
                  runAfter = {}
                }
                Reset_Removed_String = {
                  type = "SetVariable"
                  inputs = {
                    name  = "removedLines"
                    value = ""
                  }
                  runAfter = {
                    Reset_Category_Strings = ["Succeeded"]
                  }
                }
                Reset_Enabled_String = {
                  type = "SetVariable"
                  inputs = {
                    name  = "enabledLines"
                    value = ""
                  }
                  runAfter = {
                    Reset_Removed_String = ["Succeeded"]
                  }
                }
                Reset_Disabled_String = {
                  type = "SetVariable"
                  inputs = {
                    name  = "disabledLines"
                    value = ""
                  }
                  runAfter = {
                    Reset_Enabled_String = ["Succeeded"]
                  }
                }
                Format_Added_Users = {
                  type    = "Foreach"
                  foreach = "@coalesce(items('For_each_Diff_Event')?['data']?['added'], json('[]'))"
                  runtimeConfiguration = {
                    concurrency = {
                      repetitions = 1
                    }
                  }
                  runAfter = {
                    Reset_Disabled_String = ["Succeeded"]
                  }
                  actions = {
                    Append_Added_Line = {
                      type = "AppendToStringVariable"
                      inputs = {
                        name  = "addedLines"
                        value = "- **@{coalesce(item()?['displayName'], '(No Name)')}** (`@{item()?['userPrincipalName']}`) | Type: @{coalesce(item()?['userType'], '-')} | Dept: @{coalesce(item()?['department'], '-')} | Title: @{coalesce(item()?['jobTitle'], '-')} | Enabled: @{coalesce(item()?['accountEnabled'], '-')} | Created: @{coalesce(item()?['createdDateTime'], '-')}\n"
                      }
                      runAfter = {}
                    }
                  }
                }
                Format_Removed_Users = {
                  type    = "Foreach"
                  foreach = "@coalesce(items('For_each_Diff_Event')?['data']?['removed'], json('[]'))"
                  runtimeConfiguration = {
                    concurrency = {
                      repetitions = 1
                    }
                  }
                  runAfter = {
                    Format_Added_Users = ["Succeeded"]
                  }
                  actions = {
                    Append_Removed_Line = {
                      type = "AppendToStringVariable"
                      inputs = {
                        name  = "removedLines"
                        value = "- **@{coalesce(item()?['displayName'], '(No Name)')}** (`@{item()?['userPrincipalName']}`) | Type: @{coalesce(item()?['userType'], '-')} | Dept: @{coalesce(item()?['department'], '-')} | Title: @{coalesce(item()?['jobTitle'], '-')}\n"
                      }
                      runAfter = {}
                    }
                  }
                }
                Format_Enabled_Users = {
                  type    = "Foreach"
                  foreach = "@coalesce(items('For_each_Diff_Event')?['data']?['enabled'], json('[]'))"
                  runtimeConfiguration = {
                    concurrency = {
                      repetitions = 1
                    }
                  }
                  runAfter = {
                    Format_Removed_Users = ["Succeeded"]
                  }
                  actions = {
                    Append_Enabled_Line = {
                      type = "AppendToStringVariable"
                      inputs = {
                        name  = "enabledLines"
                        value = "- **@{coalesce(item()?['displayName'], '(No Name)')}** (`@{item()?['userPrincipalName']}`) | Type: @{coalesce(item()?['userType'], '-')} | Dept: @{coalesce(item()?['department'], '-')} | Title: @{coalesce(item()?['jobTitle'], '-')}\n"
                      }
                      runAfter = {}
                    }
                  }
                }
                Format_Disabled_Users = {
                  type    = "Foreach"
                  foreach = "@coalesce(items('For_each_Diff_Event')?['data']?['disabled'], json('[]'))"
                  runtimeConfiguration = {
                    concurrency = {
                      repetitions = 1
                    }
                  }
                  runAfter = {
                    Format_Enabled_Users = ["Succeeded"]
                  }
                  actions = {
                    Append_Disabled_Line = {
                      type = "AppendToStringVariable"
                      inputs = {
                        name  = "disabledLines"
                        value = "- **@{coalesce(item()?['displayName'], '(No Name)')}** (`@{item()?['userPrincipalName']}`) | Type: @{coalesce(item()?['userType'], '-')} | Dept: @{coalesce(item()?['department'], '-')} | Title: @{coalesce(item()?['jobTitle'], '-')}\n"
                      }
                      runAfter = {}
                    }
                  }
                }
                Post_Adaptive_Card_to_Teams = {
                  type = "ApiConnection"
                  inputs = {
                    host = {
                      connection = {
                        name = "@parameters('$connections')['teams']['connectionId']"
                      }
                    }
                    method = "post"
                    path   = "/v1.0/beta/teams/conversation/message/poster/Flow bot/location/Channel"
                    body = {
                      recipient = {
                        groupId   = "@parameters('teamsGroupId')"
                        channelId = "@parameters('teamsChannelId')"
                      }
                      messageBody = jsonencode({
                        "$schema" = "http://adaptivecards.io/schemas/adaptive-card.json"
                        type      = "AdaptiveCard"
                        version   = "1.4"
                        body = [
                          {
                            type   = "TextBlock"
                            size   = "Large"
                            weight = "Bolder"
                            text   = "Entra ID ユーザー変更検知レポート"
                            wrap   = true
                          },
                          {
                            type     = "TextBlock"
                            text     = "@{if(empty(trim(variables('mentionTokens'))), '', concat('通知先: ', trim(variables('mentionTokens'))))}"
                            wrap     = true
                            isSubtle = true
                            spacing  = "Small"
                          },
                          {
                            type = "FactSet"
                            facts = [
                              {
                                title = "Tenant ID"
                                value = "@{items('For_each_Diff_Event')?['data']?['tenantId']}"
                              },
                              {
                                title = "検知日時 (UTC)"
                                value = "@{items('For_each_Diff_Event')?['data']?['checkedAt']}"
                              },
                              {
                                title = "総ユーザー数"
                                value = "@{string(items('For_each_Diff_Event')?['data']?['summary']?['totalUsers'])}"
                              },
                              {
                                title = "追加 / 削除"
                                value = "+@{string(items('For_each_Diff_Event')?['data']?['summary']?['addedCount'])} / -@{string(items('For_each_Diff_Event')?['data']?['summary']?['removedCount'])}"
                              },
                              {
                                title = "有効化 / 無効化"
                                value = "有効化 @{string(items('For_each_Diff_Event')?['data']?['summary']?['enabledCount'])} / 無効化 @{string(items('For_each_Diff_Event')?['data']?['summary']?['disabledCount'])}"
                              }
                            ]
                          },
                          {
                            type      = "TextBlock"
                            weight    = "Bolder"
                            color     = "Good"
                            text      = "追加されたユーザー (@{string(items('For_each_Diff_Event')?['data']?['summary']?['addedCount'])}件)"
                            wrap      = true
                            separator = true
                          },
                          {
                            type = "TextBlock"
                            text = "@{if(empty(variables('addedLines')), 'なし', variables('addedLines'))}"
                            wrap = true
                          },
                          {
                            type      = "TextBlock"
                            weight    = "Bolder"
                            color     = "Attention"
                            text      = "削除されたユーザー (@{string(items('For_each_Diff_Event')?['data']?['summary']?['removedCount'])}件)"
                            wrap      = true
                            separator = true
                          },
                          {
                            type = "TextBlock"
                            text = "@{if(empty(variables('removedLines')), 'なし', variables('removedLines'))}"
                            wrap = true
                          },
                          {
                            type      = "TextBlock"
                            weight    = "Bolder"
                            color     = "Accent"
                            text      = "有効化されたユーザー (@{string(items('For_each_Diff_Event')?['data']?['summary']?['enabledCount'])}件)"
                            wrap      = true
                            separator = true
                          },
                          {
                            type = "TextBlock"
                            text = "@{if(empty(variables('enabledLines')), 'なし', variables('enabledLines'))}"
                            wrap = true
                          },
                          {
                            type      = "TextBlock"
                            weight    = "Bolder"
                            color     = "Warning"
                            text      = "無効化されたユーザー (@{string(items('For_each_Diff_Event')?['data']?['summary']?['disabledCount'])}件)"
                            wrap      = true
                            separator = true
                          },
                          {
                            type = "TextBlock"
                            text = "@{if(empty(variables('disabledLines')), 'なし', variables('disabledLines'))}"
                            wrap = true
                          },
                          {
                            type     = "TextBlock"
                            isSubtle = true
                            size     = "Small"
                            text     = "@{if(equals(items('For_each_Diff_Event')?['data']?['summary']?['truncated'], true), '※ 件数が上限を超えたため一部省略されています。', '')}"
                            wrap     = true
                          }
                        ]
                      })
                    }
                  }
                  runAfter = {
                    Format_Disabled_Users = ["Succeeded"]
                  }
                }
              }
            }
            Respond_Accepted = {
              type = "Response"
              kind = "Http"
              inputs = {
                statusCode = 200
                body = {
                  status = "processed"
                }
              }
              runAfter = {
                For_each_Diff_Event = ["Succeeded"]
              }
            }
          }
        }
      }
    }
  }
}

resource "azapi_resource" "logic_app" {
  type      = "Microsoft.Logic/workflows@2019-05-01"
  name      = local.logic_app_name
  location  = local.location
  parent_id = local.resource_group_id
  tags      = var.tags

  body = {
    properties = {
      state      = "Enabled"
      definition = local.logic_app_definition
      parameters = {
        "$connections" = {
          value = {
            teams = {
              connectionId   = azapi_resource.teams_connection.id
              connectionName = azapi_resource.teams_connection.name
              id             = "/subscriptions/${data.azurerm_client_config.current.subscription_id}/providers/Microsoft.Web/locations/${local.location}/managedApis/teams"
            }
          }
        }
        teamsGroupId = {
          value = var.teams_group_id
        }
        teamsChannelId = {
          value = var.teams_channel_id
        }
        mentionUserUpns = {
          value = var.teams_mention_user_upns
        }
      }
    }
  }
}

data "azapi_resource_action" "logic_app_callback" {
  type                   = "Microsoft.Logic/workflows/triggers@2019-05-01"
  resource_id            = "${azapi_resource.logic_app.id}/triggers/When_Event_Grid_event_arrives"
  action                 = "listCallbackUrl"
  response_export_values = ["value"]
}

resource "azurerm_eventgrid_event_subscription" "logic_app" {
  name                  = "evgs-teams-notifier"
  scope                 = azurerm_eventgrid_topic.this.id
  event_delivery_schema = "EventGridSchema"
  included_event_types  = [var.event_type]

  webhook_endpoint {
    url = data.azapi_resource_action.logic_app_callback.output.value
  }

  retry_policy {
    max_delivery_attempts = 5
    event_time_to_live    = 1440
  }
}
