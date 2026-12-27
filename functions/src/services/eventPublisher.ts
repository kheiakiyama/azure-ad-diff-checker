import { EventGridPublisherClient } from "@azure/eventgrid";
import { TokenCredential } from "@azure/identity";
import { UserDiffEventData } from "../types";

export interface DiffEventPublisher {
  publish(data: UserDiffEventData): Promise<void>;
}

export class EventGridDiffPublisher implements DiffEventPublisher {
  private readonly client: EventGridPublisherClient<"CloudEvent">;

  constructor(
    endpoint: string,
    credential: TokenCredential,
    private readonly eventType: string,
    private readonly eventSource: string
  ) {
    this.client = new EventGridPublisherClient(
      endpoint,
      "CloudEvent",
      credential
    );
  }

  async publish(data: UserDiffEventData): Promise<void> {
    await this.client.send([
      {
        type: this.eventType,
        source: this.eventSource,
        subject: `tenants/${data.tenantId}/users`,
        datacontenttype: "application/json",
        data,
      },
    ]);
  }
}
