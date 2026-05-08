/**
 * Local runner for email-notification lambda.
 * Polls Kinesis, sends emails via LocalStack SES,
 * and indexes events to OpenSearch for audit.
 */
import { KinesisClient, GetRecordsCommand, GetShardIteratorCommand, ShardIteratorType } from '@aws-sdk/client-kinesis';
import { SESClient, SendEmailCommand } from '@aws-sdk/client-ses';

const STREAM_NAME      = process.env['KINESIS_STREAM_NAME'] ?? 'ums-domain-events';
const SHARD_ID         = 'shardId-000000000000';
const AWS_ENDPOINT     = process.env['AWS_ENDPOINT_URL']   ?? 'http://localstack:4566';
const AWS_REGION       = process.env['AWS_REGION']         ?? 'us-east-1';
const SES_FROM         = process.env['SES_FROM_ADDRESS']   ?? 'noreply@ums.company.com';
const OPENSEARCH_URL   = process.env['OPENSEARCH_ENDPOINT'] ?? 'http://opensearch:9200';
const OPENSEARCH_INDEX = process.env['OPENSEARCH_INDEX']    ?? 'ums-audit';

const kinesis = new KinesisClient({
  region: AWS_REGION, endpoint: AWS_ENDPOINT,
  credentials: { accessKeyId: 'test', secretAccessKey: 'test' },
});
const ses = new SESClient({
  region: AWS_REGION, endpoint: AWS_ENDPOINT,
  credentials: { accessKeyId: 'test', secretAccessKey: 'test' },
});

let shardIterator: string | undefined;

async function getIterator() {
  const r = await kinesis.send(new GetShardIteratorCommand({
    StreamName: STREAM_NAME, ShardId: SHARD_ID,
    ShardIteratorType: ShardIteratorType.TRIM_HORIZON,
  }));
  return r.ShardIterator!;
}

async function indexToOpenSearch(event: any) {
  try {
    const doc = {
      eventType:      event.eventType,
      source:         event.source,
      version:        event.version,
      eventTimestamp: event.timestamp || new Date().toISOString(),
      payload:        event.payload,
    };
    const res = await fetch(`${OPENSEARCH_URL}/${OPENSEARCH_INDEX}/_doc`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(doc),
    });
    if (res.ok) {
      console.log(`[audit] Indexed ${event.eventType} to OpenSearch`);
    } else {
      console.error(`[audit] OpenSearch index failed: ${res.status}`);
    }
  } catch (e) {
    console.error('[audit] OpenSearch error:', e);
  }
}

async function sendWelcomeEmail(email: string, firstName: string) {
  try {
    await ses.send(new SendEmailCommand({
      Source: SES_FROM,
      Destination: { ToAddresses: [email] },
      Message: {
        Subject: { Data: 'Welcome to UMS!', Charset: 'UTF-8' },
        Body: { Text: { Data: `Hi ${firstName},\n\nWelcome! Your account is ready.\n\nBest,\nUMS Team`, Charset: 'UTF-8' } },
      },
    }));
    console.log(`[email] Welcome email sent to ${email}`);
  } catch (e: any) {
    console.error(`[email] SES error: ${e.message}`);
  }
}

async function processRecord(data: Uint8Array) {
  try {
    const event = JSON.parse(Buffer.from(data).toString('utf-8'));
    console.log(`[email-notification] Processing: ${event.eventType}`);

    // Always index to OpenSearch for audit trail
    await indexToOpenSearch(event);

    // Send emails for relevant events
    switch (event.eventType) {
      case 'USER_REGISTERED':
        await sendWelcomeEmail(event.payload.email, event.payload.firstName || 'User');
        break;
      default:
        console.log(`[email-notification] No email for ${event.eventType}`);
    }
  } catch (e) {
    console.error('[email-notification] Error:', e);
  }
}

async function poll() {
  try {
    if (!shardIterator) {
      shardIterator = await getIterator();
      console.log('[email-notification] Kinesis poller started (TRIM_HORIZON)');
    }
    const resp = await kinesis.send(new GetRecordsCommand({ ShardIterator: shardIterator, Limit: 100 }));
    if (resp.Records?.length) {
      console.log(`[email-notification] ${resp.Records.length} records`);
      for (const r of resp.Records) await processRecord(r.Data!);
    }
    shardIterator = resp.NextShardIterator;
  } catch (e: any) {
    if (e.message?.includes('ExpiredIteratorException')) {
      shardIterator = undefined;
    } else {
      console.error('[email-notification] Poll error:', e.message);
    }
  }
  setTimeout(poll, 1000);
}

console.log('[email-notification] Starting...');
poll();
