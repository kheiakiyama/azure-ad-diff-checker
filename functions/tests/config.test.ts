import { describe, expect, it } from "vitest";
import { loadConfig, parseBooleanEnv, parsePositiveIntEnv } from "../src/config";

describe("config", () => {
  it("loads defaults when optional env vars are omitted", () => {
    const config = loadConfig({
      SNAPSHOT_STORAGE_ACCOUNT_NAME: "sttest",
      EVENTGRID_TOPIC_ENDPOINT: "https://example.eventgrid.azure.net/api/events",
    });

    expect(config.snapshotStorageAccountName).toBe("sttest");
    expect(config.snapshotContainerName).toBe("user-snapshots");
    expect(config.snapshotBlobName).toBe("latest-users.json");
    expect(config.detectionOptions).toEqual({
      includeGuests: true,
      detectAdded: true,
      detectRemoved: true,
      detectAccountStatusChange: true,
      maxItemsPerCategory: 20,
    });
  });

  it("parses custom detection option flags", () => {
    const config = loadConfig({
      SNAPSHOT_STORAGE_ACCOUNT_NAME: "sttest",
      EVENTGRID_TOPIC_ENDPOINT: "https://example.eventgrid.azure.net/api/events",
      DETECT_INCLUDE_GUESTS: "false",
      DETECT_ADDED: "1",
      DETECT_REMOVED: "no",
      DETECT_ACCOUNT_STATUS_CHANGE: "off",
      MAX_ITEMS_PER_CATEGORY: "5",
    });

    expect(config.detectionOptions).toEqual({
      includeGuests: false,
      detectAdded: true,
      detectRemoved: false,
      detectAccountStatusChange: false,
      maxItemsPerCategory: 5,
    });
  });

  it("throws on missing required variables or invalid values", () => {
    expect(() => loadConfig({})).toThrow(/SNAPSHOT_STORAGE_ACCOUNT_NAME/);
    expect(() => parseBooleanEnv({ FLAG: "maybe" }, "FLAG", true)).toThrow(
      /Invalid boolean/
    );
    expect(() => parsePositiveIntEnv({ NUM: "0" }, "NUM", 10)).toThrow(
      /Invalid positive integer/
    );
  });
});
