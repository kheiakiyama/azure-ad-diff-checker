import { app, InvocationContext, Timer } from "@azure/functions";
import { DefaultAzureCredential } from "@azure/identity";
import { loadConfig } from "../config";
import { computeUserDiff } from "../services/diffEngine";
import {
  DiffEventPublisher,
  EventGridDiffPublisher,
} from "../services/eventPublisher";
import { GraphClient, GraphUserClient } from "../services/graphClient";
import { BlobSnapshotStore, SnapshotStore } from "../services/snapshotStore";
import { AppConfig, UserSnapshot } from "../types";

export interface RunLogger {
  info(message: string): void;
  warn(message: string): void;
}

export interface DiffCheckDependencies {
  config: AppConfig;
  graphClient: GraphClient;
  snapshotStore: SnapshotStore;
  eventPublisher: DiffEventPublisher;
  now?: () => Date;
}

export interface DiffCheckOutcome {
  status: "baseline_initialized" | "no_changes" | "diff_published";
  totalUsers: number;
}

export async function runDiffCheck(
  deps: DiffCheckDependencies,
  logger: RunLogger
): Promise<DiffCheckOutcome> {
  const checkedAt = (deps.now ? deps.now() : new Date()).toISOString();

  logger.info("Fetching Entra ID users from Microsoft Graph...");
  const currentUsers = await deps.graphClient.listUsers();
  logger.info(`Fetched ${currentUsers.length} users from Entra ID.`);

  const nextSnapshot: UserSnapshot = {
    version: 1,
    capturedAt: checkedAt,
    tenantId: deps.config.tenantId,
    users: currentUsers,
  };

  const previousSnapshot = await deps.snapshotStore.load();
  if (!previousSnapshot) {
    await deps.snapshotStore.save(nextSnapshot);
    logger.info(
      "No previous snapshot found. Baseline snapshot saved; skipping notification."
    );
    return {
      status: "baseline_initialized",
      totalUsers: currentUsers.length,
    };
  }

  const diff = computeUserDiff(
    previousSnapshot.users,
    currentUsers,
    deps.config.detectionOptions,
    {
      tenantId: deps.config.tenantId,
      checkedAt,
    }
  );

  if (!diff.hasChanges) {
    await deps.snapshotStore.save(nextSnapshot);
    logger.info("No user changes detected. Snapshot refreshed.");
    return {
      status: "no_changes",
      totalUsers: currentUsers.length,
    };
  }

  const { summary } = diff.eventData;
  logger.info(
    `Changes detected (added=${summary.addedCount}, removed=${summary.removedCount}, enabled=${summary.enabledCount}, disabled=${summary.disabledCount}). Publishing event...`
  );

  // Publish to Event Grid BEFORE updating the snapshot to ensure at-least-once delivery on transient errors.
  await deps.eventPublisher.publish(diff.eventData);
  await deps.snapshotStore.save(nextSnapshot);

  logger.info("Diff event published and snapshot updated.");
  return {
    status: "diff_published",
    totalUsers: currentUsers.length,
  };
}

export async function checkUserDiffHandler(
  _timer: Timer,
  context: InvocationContext
): Promise<void> {
  const config = loadConfig();
  const credential = new DefaultAzureCredential();

  const graphClient = new GraphUserClient(credential);
  const snapshotStore = new BlobSnapshotStore(
    config.snapshotStorageAccountName,
    config.snapshotContainerName,
    config.snapshotBlobName,
    credential
  );
  const eventPublisher = new EventGridDiffPublisher(
    config.eventGridTopicEndpoint,
    credential,
    config.eventGridEventType,
    config.eventGridEventSource
  );

  await runDiffCheck(
    {
      config,
      graphClient,
      snapshotStore,
      eventPublisher,
    },
    {
      info: (msg) => context.log(msg),
      warn: (msg) => context.warn(msg),
    }
  );
}

app.timer("checkUserDiff", {
  schedule: "%TIMER_SCHEDULE%",
  handler: checkUserDiffHandler,
});
