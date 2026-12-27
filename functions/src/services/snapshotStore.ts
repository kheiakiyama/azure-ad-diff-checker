import { TokenCredential } from "@azure/identity";
import { BlobServiceClient, RestError } from "@azure/storage-blob";
import { UserSnapshot } from "../types";

export interface SnapshotStore {
  load(): Promise<UserSnapshot | null>;
  save(snapshot: UserSnapshot): Promise<void>;
}

export class BlobSnapshotStore implements SnapshotStore {
  private readonly blobServiceClient: BlobServiceClient;

  constructor(
    storageAccountName: string,
    private readonly containerName: string,
    private readonly blobName: string,
    credential: TokenCredential
  ) {
    const accountUrl = `https://${storageAccountName}.blob.core.windows.net`;
    this.blobServiceClient = new BlobServiceClient(accountUrl, credential);
  }

  async load(): Promise<UserSnapshot | null> {
    const containerClient = this.blobServiceClient.getContainerClient(
      this.containerName
    );
    const blobClient = containerClient.getBlockBlobClient(this.blobName);

    try {
      const buffer = await blobClient.downloadToBuffer();
      const parsed = JSON.parse(buffer.toString("utf-8")) as UserSnapshot;
      if (!parsed || !Array.isArray(parsed.users)) {
        throw new Error("Invalid snapshot format in Blob Storage.");
      }
      return parsed;
    } catch (error) {
      if (error instanceof RestError && error.statusCode === 404) {
        return null;
      }
      throw error;
    }
  }

  async save(snapshot: UserSnapshot): Promise<void> {
    const containerClient = this.blobServiceClient.getContainerClient(
      this.containerName
    );
    await containerClient.createIfNotExists();
    const blobClient = containerClient.getBlockBlobClient(this.blobName);

    const payload = JSON.stringify(snapshot);
    await blobClient.upload(payload, Buffer.byteLength(payload, "utf-8"), {
      blobHTTPHeaders: {
        blobContentType: "application/json; charset=utf-8",
      },
    });
  }
}
