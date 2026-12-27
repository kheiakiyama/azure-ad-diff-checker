import { describe, expect, it, vi } from "vitest";
import { runDiffCheck } from "../src/functions/checkUserDiff";
import { AppConfig, EntraUser, UserSnapshot } from "../src/types";

const baseConfig: AppConfig = {
  snapshotStorageAccountName: "sttest",
  snapshotContainerName: "user-snapshots",
  snapshotBlobName: "latest-users.json",
  eventGridTopicEndpoint: "https://example.eventgrid.azure.net/api/events",
  eventGridEventType: "com.kheiakiyama.entraid.users.diff-detected",
  eventGridEventSource: "/azure-functions/test",
  tenantId: "tenant-123",
  detectionOptions: {
    includeGuests: true,
    detectAdded: true,
    detectRemoved: true,
    detectAccountStatusChange: true,
    maxItemsPerCategory: 20,
  },
};

const sampleUser: EntraUser = {
  id: "u1",
  displayName: "Alice",
  userPrincipalName: "alice@example.com",
  mail: "alice@example.com",
  userType: "Member",
  accountEnabled: true,
  department: "Engineering",
  jobTitle: "SRE",
  createdDateTime: "2026-01-01T00:00:00Z",
};

const logger = {
  info: vi.fn(),
  warn: vi.fn(),
};

describe("runDiffCheck", () => {
  it("saves baseline without publishing on first run", async () => {
    const save = vi.fn().mockResolvedValue(undefined);
    const publish = vi.fn().mockResolvedValue(undefined);

    const outcome = await runDiffCheck(
      {
        config: baseConfig,
        graphClient: { listUsers: vi.fn().mockResolvedValue([sampleUser]) },
        snapshotStore: { load: vi.fn().mockResolvedValue(null), save },
        eventPublisher: { publish },
        now: () => new Date("2026-12-27T00:00:00Z"),
      },
      logger
    );

    expect(outcome.status).toBe("baseline_initialized");
    expect(save).toHaveBeenCalledTimes(1);
    expect(publish).not.toHaveBeenCalled();
  });

  it("publishes event BEFORE saving snapshot when changes are detected", async () => {
    const callOrder: string[] = [];
    const prevSnapshot: UserSnapshot = {
      version: 1,
      capturedAt: "2026-12-26T00:00:00Z",
      tenantId: "tenant-123",
      users: [],
    };

    const outcome = await runDiffCheck(
      {
        config: baseConfig,
        graphClient: { listUsers: vi.fn().mockResolvedValue([sampleUser]) },
        snapshotStore: {
          load: vi.fn().mockResolvedValue(prevSnapshot),
          save: vi.fn().mockImplementation(async () => {
            callOrder.push("save");
          }),
        },
        eventPublisher: {
          publish: vi.fn().mockImplementation(async () => {
            callOrder.push("publish");
          }),
        },
        now: () => new Date("2026-12-27T00:00:00Z"),
      },
      logger
    );

    expect(outcome.status).toBe("diff_published");
    expect(callOrder).toEqual(["publish", "save"]);
  });

  it("does NOT update snapshot if Event Grid publish fails", async () => {
    const save = vi.fn().mockResolvedValue(undefined);
    const prevSnapshot: UserSnapshot = {
      version: 1,
      capturedAt: "2026-12-26T00:00:00Z",
      tenantId: "tenant-123",
      users: [],
    };

    await expect(
      runDiffCheck(
        {
          config: baseConfig,
          graphClient: { listUsers: vi.fn().mockResolvedValue([sampleUser]) },
          snapshotStore: { load: vi.fn().mockResolvedValue(prevSnapshot), save },
          eventPublisher: {
            publish: vi.fn().mockRejectedValue(new Error("Event Grid down")),
          },
        },
        logger
      )
    ).rejects.toThrow("Event Grid down");

    expect(save).not.toHaveBeenCalled();
  });
});
