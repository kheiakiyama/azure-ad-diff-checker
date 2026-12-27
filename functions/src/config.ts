import { AppConfig } from "./types";

export function parseBooleanEnv(
  env: Record<string, string | undefined>,
  name: string,
  defaultValue: boolean
): boolean {
  const raw = env[name];
  if (raw === undefined || raw.trim() === "") {
    return defaultValue;
  }
  const normalized = raw.trim().toLowerCase();
  if (["true", "1", "yes", "on"].includes(normalized)) {
    return true;
  }
  if (["false", "0", "no", "off"].includes(normalized)) {
    return false;
  }
  throw new Error(
    `Invalid boolean value for environment variable ${name}: "${raw}"`
  );
}

export function parsePositiveIntEnv(
  env: Record<string, string | undefined>,
  name: string,
  defaultValue: number
): number {
  const raw = env[name];
  if (raw === undefined || raw.trim() === "") {
    return defaultValue;
  }
  const parsed = Number.parseInt(raw.trim(), 10);
  if (!Number.isFinite(parsed) || parsed <= 0) {
    throw new Error(
      `Invalid positive integer for environment variable ${name}: "${raw}"`
    );
  }
  return parsed;
}

function requireEnv(
  env: Record<string, string | undefined>,
  name: string
): string {
  const value = env[name]?.trim();
  if (!value) {
    throw new Error(`Required environment variable is missing: ${name}`);
  }
  return value;
}

export function loadConfig(
  env: Record<string, string | undefined> = process.env
): AppConfig {
  const snapshotStorageAccountName = requireEnv(
    env,
    "SNAPSHOT_STORAGE_ACCOUNT_NAME"
  );
  const eventGridTopicEndpoint = requireEnv(env, "EVENTGRID_TOPIC_ENDPOINT");

  const siteName = env["WEBSITE_SITE_NAME"]?.trim() || "entra-id-diff-checker";

  return {
    snapshotStorageAccountName,
    snapshotContainerName:
      env["SNAPSHOT_CONTAINER_NAME"]?.trim() || "user-snapshots",
    snapshotBlobName: env["SNAPSHOT_BLOB_NAME"]?.trim() || "latest-users.json",
    eventGridTopicEndpoint,
    eventGridEventType:
      env["EVENTGRID_EVENT_TYPE"]?.trim() ||
      "com.kheiakiyama.entraid.users.diff-detected",
    eventGridEventSource:
      env["EVENTGRID_EVENT_SOURCE"]?.trim() || `/azure-functions/${siteName}`,
    tenantId: env["AZURE_TENANT_ID"]?.trim() || "unknown",
    detectionOptions: {
      includeGuests: parseBooleanEnv(env, "DETECT_INCLUDE_GUESTS", true),
      detectAdded: parseBooleanEnv(env, "DETECT_ADDED", true),
      detectRemoved: parseBooleanEnv(env, "DETECT_REMOVED", true),
      detectAccountStatusChange: parseBooleanEnv(
        env,
        "DETECT_ACCOUNT_STATUS_CHANGE",
        true
      ),
      maxItemsPerCategory: parsePositiveIntEnv(
        env,
        "MAX_ITEMS_PER_CATEGORY",
        20
      ),
    },
  };
}
